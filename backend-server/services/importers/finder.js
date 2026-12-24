/**
 * Finds the TMDB title for a line in someone else's file: by its numbers first, then by name and
 * year. Anything unsure is null, so it's listed as not matched. A wrong film is worse than a miss.
 */
const { tmdbClient } = require('../../lib/tmdbClient');

const TMDB = 'https://api.themoviedb.org/3';
const TRIES = 3;
/** This many lookups in a row without an answer means TMDB is down, not that the titles are unknown. */
const GIVE_UP_AFTER = 8;
const DAY = 24 * 60 * 60;

const plain = (title) => String(title || '')
  .normalize('NFKD')
  .replace(/\p{M}/gu, '')
  .toLowerCase()
  .replace(/&/g, ' and ')
  .replace(/[^\p{L}\p{N}]+/gu, '');

/** The same name, give or take case, accents and punctuation. */
function sameTitle(a, b) {
  const name = plain(a);
  return name !== '' && name === plain(b);
}

const yearOf = (result) => Number(String(result.release_date || result.first_air_date || '').slice(0, 4)) || null;

/** The search result that is this title, or null. */
function pickMatch(results, { name, year }) {
  const near = (r) => Math.abs(yearOf(r) - year) <= 1;
  const named = (results || []).filter((r) => [r.title, r.original_title, r.name, r.original_name].some((t) => sameTitle(t, name)));
  if (!year) return named[0] || null;
  return named.find((r) => yearOf(r) === year) || named.find(near)
    // Known by another name: only TMDB's best answer, and only from the same year.
    || (results || []).slice(0, 1).find((r) => yearOf(r) === year) || null;
}

/** Runs `fn` over `items`, `size` at a time. After an error nothing new starts, and what's running finishes first. */
async function eachFew(items, size, fn) {
  const waiting = [...items];
  let failed = null;
  await Promise.all(Array.from({ length: size }, async () => {
    while (waiting.length && !failed) {
      try {
        await fn(waiting.shift());
      } catch (err) {
        failed ??= err;
      }
    }
  }));
  if (failed) throw failed;
}

const slimFilm = ({ id, title, original_title, poster_path, backdrop_path, runtime }) => ({ id, title, original_title, poster_path, backdrop_path, runtime });
const slimShow = ({ id, name, original_name, poster_path, backdrop_path, number_of_episodes, seasons }) => ({
  id, name, original_name, poster_path, backdrop_path, number_of_episodes,
  seasons: (seasons || []).map(({ season_number, episode_count }) => ({ season_number, episode_count })),
});
const slimSeason = ({ episodes }) => ({
  episodes: (episodes || []).map(({ id, episode_number, name, runtime, air_date }) => ({ id, episode_number, name, runtime, air_date })),
});

class TitleFinder {
  constructor(apiKey) {
    this.apiKey = apiKey;
    this.unanswered = 0;
  }

  /** TMDB's answer, or null when it has none. A busy or slow TMDB is asked again. */
  async fetch(endpoint, params = {}, slim = undefined) {
    const query = new URLSearchParams(Object.entries(params).filter(([, v]) => v != null && v !== ''));
    const cacheKey = `import:${endpoint}?${query}`;
    query.set('api_key', this.apiKey);
    for (let attempt = 1; ; attempt += 1) {
      const res = await tmdbClient().getText(`${TMDB}${endpoint}?${query}`, { cacheKey, ttlSeconds: DAY, slim }).catch(() => null);
      const answered = res && res.status !== 429 && res.status < 500;
      if (answered) this.unanswered = 0;
      if (answered) return res.status < 300 ? JSON.parse(res.body) : null;
      if (attempt === TRIES) {
        this.unanswered += 1;
        if (this.unanswered >= GIVE_UP_AFTER) throw Object.assign(new Error("The film database isn't answering right now. What came in so far is safe. Try the same file again later."), { status: 503 });
        return null;
      }
      await new Promise((resolve) => setTimeout(resolve, attempt * 1000));
    }
  }

  async film({ ids = {}, name, year, runtime }) {
    let hit = ids.tmdb ? await this.fetch(`/movie/${ids.tmdb}`, {}, slimFilm) : null;
    if (!hit && ids.imdb) hit = (await this.fetch(`/find/${ids.imdb}`, { external_source: 'imdb_id' }))?.movie_results?.[0];
    if (!hit && name) {
      hit = pickMatch((await this.fetch('/search/movie', { query: name, year }))?.results, { name, year });
      if (!hit && year) {
        const anyYear = (await this.fetch('/search/movie', { query: name }))?.results || [];
        hit = pickMatch(anyYear.filter((r) => [r.title, r.original_title].some((t) => sameTitle(t, name))), { name, year });
      }
    }
    if (!hit) return null;
    // Search answers don't say how long a film is.
    const minutes = hit.runtime || runtime || (await this.fetch(`/movie/${hit.id}`, {}, slimFilm))?.runtime || null;
    return {
      tmdbId: String(hit.id),
      title: hit.title || hit.original_title || name,
      poster_path: hit.poster_path || '',
      backdrop_path: hit.backdrop_path || '',
      runtime: minutes,
    };
  }

  async show({ ids = {}, name = '', year }) {
    let hit = ids.tmdb ? await this.fetch(`/tv/${ids.tmdb}`, {}, slimShow) : null;
    if (!hit && ids.tvdb) hit = (await this.fetch(`/find/${ids.tvdb}`, { external_source: 'tvdb_id' }))?.tv_results?.[0];
    if (!hit && ids.imdb) hit = (await this.fetch(`/find/${ids.imdb}`, { external_source: 'imdb_id' }))?.tv_results?.[0];
    if (!hit && name) {
      const [, bare, inName] = name.match(/^(.*\S)\s*\(((?:19|20)\d\d)\)$/) || [null, name, null];
      const want = { name: bare, year: Number(inName) || year || null };
      hit = pickMatch((await this.fetch('/search/tv', { query: bare, first_air_date_year: want.year }))?.results, want);
      if (!hit && want.year) hit = pickMatch((await this.fetch('/search/tv', { query: bare }))?.results, { name: bare });
    }
    return hit && {
      tmdbId: String(hit.id),
      name: hit.name || hit.original_name || name,
      poster_path: hit.poster_path || '',
      backdrop_path: hit.backdrop_path || '',
    };
  }

  /** The show and place of an episode known only by its own number. */
  async episode({ imdb, tvdb }) {
    const answer = await this.fetch(`/find/${imdb || tvdb}`, { external_source: imdb ? 'imdb_id' : 'tvdb_id' });
    const hit = answer?.tv_episode_results?.[0];
    return hit ? { showId: String(hit.show_id), seasonNumber: hit.season_number, episodeNumber: hit.episode_number } : null;
  }

  async showMeta(tmdbId) {
    const show = await this.fetch(`/tv/${tmdbId}`, {}, slimShow);
    if (!show) return null;
    return { ...show, seasons: (show.seasons || []).filter((s) => s.season_number > 0).sort((a, b) => a.season_number - b.season_number) };
  }

  async seasonEpisodes(tmdbId, seasonNumber) {
    const season = await this.fetch(`/tv/${tmdbId}/season/${seasonNumber}`, {}, slimSeason);
    return (season?.episodes || []).map((ep) => ({
      seasonNumber,
      episodeNumber: ep.episode_number,
      tmdbEpisodeId: String(ep.id),
      episodeName: ep.name,
      runtimeMinutes: ep.runtime || 0,
      airDate: ep.air_date || null,
    }));
  }

  /** Every regular episode that's out, in order. */
  async airedEpisodes(tmdbId, today = new Date().toISOString().slice(0, 10)) {
    const show = await this.showMeta(tmdbId);
    const all = [];
    for (const season of show?.seasons || []) all.push(...(await this.seasonEpisodes(tmdbId, season.season_number)));
    return all.filter((ep) => ep.airDate && ep.airDate <= today);
  }

  /** The show, the episodes of the seasons in `watched`, and the first one not in it. Null when TMDB can't say. */
  async progress(tmdbId, watched) {
    const show = await this.showMeta(tmdbId);
    if (!show) return null;
    const key = (e) => `${e.seasonNumber}-${e.episodeNumber}`;
    const seen = new Set(watched.map(key));
    const episodes = [];
    for (const n of [...new Set(watched.map((w) => w.seasonNumber))].sort((a, b) => a - b)) {
      episodes.push(...(await this.seasonEpisodes(tmdbId, n)));
    }
    for (const season of show.seasons) {
      const next = (await this.seasonEpisodes(tmdbId, season.season_number)).find((ep) => !seen.has(key(ep)));
      if (next) return { show, episodes, next };
    }
    return { show, episodes, next: null };
  }
}

module.exports = { TitleFinder, sameTitle, pickMatch, eachFew };
