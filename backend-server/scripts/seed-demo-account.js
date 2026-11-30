#!/usr/bin/env node
/**
 * Seed a demo account with a believable diary, for screenshots and demos.
 *
 *   DEMO_EMAIL=... DEMO_PASSWORD=... node scripts/seed-demo-account.js
 *   API=http://localhost:5001 (default) — any running Marquee API works.
 *
 * DEMO_EMAIL / DEMO_PASSWORD can also live in backend-server/.env.
 * Goes through the public HTTP routes, so stats and caches update like a real user's.
 * Safe to run again: films already logged are skipped, episode marks upsert.
 */
require('dotenv').config({ path: require('path').join(__dirname, '..', '.env') });

const API = (process.env.API || 'http://localhost:5001').replace(/\/$/, '');
const EMAIL = process.env.DEMO_EMAIL;
const PASSWORD = process.env.DEMO_PASSWORD;

if (!EMAIL || !PASSWORD) {
  console.error('Set DEMO_EMAIL and DEMO_PASSWORD (env or backend-server/.env).');
  process.exit(1);
}

const DAY = 24 * 60 * 60 * 1000;

// [tmdbId, daysAgo, rating 0.5–5, note]
const FILMS = [
  [1064213, 3, 4.5, 'Laughed, then didn\'t. That last scene in the car.'],
  [933260, 6, 3.5, ''],
  [693134, 11, 5, 'Saw it on the biggest screen I could find. Worth it.'],
  [666277, 15, 4.5, 'Quiet and devastating. Called my sister after.'],
  [792307, 19, 4, ''],
  [1022789, 24, 3.5, ''],
  [872585, 31, 4.5, 'Three hours went by fast.'],
  [569094, 38, 5, 'Every frame looks like a different comic.'],
  [965150, 44, 4.5, ''],
  [466420, 52, 4, ''],
  [346698, 60, 4, 'Better than it had any right to be.'],
  [545611, 71, 5, 'Rewatch soon. The rock scene.'],
  [496243, 83, 5, ''],
  [438631, 97, 4, ''],
  [335984, 110, 4.5, 'The sound design alone.'],
  [27205, 124, 4.5, ''],
  [157336, 131, 5, 'Cried at the docking scene again.'],
  [244786, 145, 4.5, ''],
  [313369, 160, 4, ''],
  [120467, 176, 4, 'Wes Anderson at his most Wes Anderson.'],
  [129, 190, 5, 'Rainy Sunday comfort watch.'],
  [4935, 204, 4.5, ''],
  [152601, 221, 4, ''],
  [419430, 239, 4.5, ''],
  [76341, 255, 4.5, ''],
  [37799, 270, 4, ''],
  [64690, 288, 3.5, ''],
  [391713, 302, 4, ''],
  [155, 318, 4.5, ''],
  [680, 335, 4, ''],
];

const FAVORITE_FILMS = [157336, 545611, 129, 569094];
const WATCHLIST_FILMS = [1184918, 603692, 359724];

// Shows: which episodes, and how many days ago the run started/ended.
const SHOWS = [
  { id: 1396, upTo: null, from: 330, to: 250, rating: 5, favorite: true },
  { id: 87108, upTo: null, from: 200, to: 196, rating: 5 },
  { id: 67070, upTo: null, from: 150, to: 140, rating: 4.5, favorite: true },
  { id: 100088, upTo: [1, 9], from: 120, to: 105, rating: 4.5 },
  { id: 136315, upTo: [2, 6], from: 60, to: 9, rating: 4.5 },
  { id: 95396, upTo: [2, 4], from: 40, to: 1, rating: 5 },
];
const WATCHLIST_SHOWS = [76479, 94997];

// A few episode ratings: [tvId, season, episode, rating, note]
const EPISODE_RATINGS = [
  [1396, 5, 14, 5, 'Ozymandias. I need a minute.'],
  [1396, 5, 16, 5, ''],
  [1396, 3, 10, 3.5, 'The fly episode. Weirdly great.'],
  [87108, 1, 5, 5, ''],
  [136315, 1, 7, 5, 'One take. Stressful in the best way.'],
  [136315, 2, 6, 5, 'Fishes. The whole family at the table.'],
  [95396, 1, 9, 5, ''],
  [100088, 1, 3, 5, 'Long, long time.'],
];

let token = null;

async function call(method, path, body) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const res = await fetch(API + path, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    if (res.status === 429) {
      await new Promise((r) => setTimeout(r, 5000 * (attempt + 1)));
      continue;
    }
    const json = await res.json().catch(() => ({}));
    return { status: res.status, json };
  }
  throw new Error(`Rate limited on ${path}`);
}

const get = (path) => call('GET', path);
const post = (path, body) => call('POST', path, body);

/** An evening time, `daysAgo` days back, nudged by `minutes`. */
function eveningAt(daysAgo, minutes = 0) {
  const d = new Date(Date.now() - daysAgo * DAY);
  d.setHours(20, 30, 0, 0);
  return new Date(Math.min(d.getTime() + minutes * 60 * 1000, Date.now() - 60 * 1000)).toISOString();
}

async function signIn() {
  let login = await post('/users/login', { email: EMAIL, password: PASSWORD });
  if (!login.json.token) {
    const signup = await post('/users/signup', { email: EMAIL, password: PASSWORD });
    if (!signup.json.success) throw new Error(`Signup failed: ${JSON.stringify(signup.json)}`);
    login = await post('/users/login', { email: EMAIL, password: PASSWORD });
  }
  if (!login.json.token) throw new Error(`Login failed: ${JSON.stringify(login.json)}`);
  token = login.json.token;
  await post('/users/updateProfile', { firstName: 'Alex', lastName: 'Rivera', email: EMAIL });
}

async function movie(id) {
  const { json } = await get(`/api/tmdb/movie/${id}`);
  if (!json.title) throw new Error(`TMDB movie ${id} not found`);
  return json;
}

async function seedFilms() {
  for (const [id, daysAgo, rating, note] of FILMS) {
    const m = await movie(id);
    const watched = await post('/api/watch/watched', { movieId: String(id) });
    if (watched.json.watched) {
      console.log(`  skip  ${m.title}`);
      continue;
    }
    const res = await post('/api/watch/addToWatch', {
      movieId: String(id),
      movieTitle: m.title,
      moviePosterImage: m.poster_path,
      movieImage: m.backdrop_path,
      movieRuntime: m.runtime ? String(m.runtime) : '',
      watchedAt: eveningAt(daysAgo),
      rating,
      ...(note ? { note } : {}),
    });
    console.log(`  ${res.json.success ? 'film ' : 'FAIL '} ${m.title}`);
  }

  for (const id of FAVORITE_FILMS) {
    const m = await movie(id);
    await post('/api/favorite/addToFavorite', {
      movieId: String(id),
      movieTitle: m.title,
      moviePosterImage: m.poster_path,
      movieRuntime: m.runtime ? String(m.runtime) : '',
    });
  }

  for (const id of WATCHLIST_FILMS) {
    const listed = await post('/api/watchlist/watchlisted', { movieId: String(id) });
    if (listed.json.watchlisted) continue;
    const m = await movie(id);
    await post('/api/watchlist/addToWatchlist', {
      movieId: String(id),
      movieTitle: m.title,
      moviePosterImage: m.poster_path,
      movieRuntime: m.runtime ? String(m.runtime) : '',
    });
    console.log(`  list  ${m.title}`);
  }
}

async function showEpisodes(show) {
  const seasons = show.seasons.filter((s) => s.season_number > 0);
  const out = [];
  for (const s of seasons) {
    const { json } = await get(`/api/tmdb/tv/${show.id}/season/${s.season_number}`);
    for (const ep of json.episodes || []) {
      if (!ep.air_date || new Date(ep.air_date) > new Date()) continue;
      out.push(ep);
    }
  }
  return out;
}

async function seedShow(cfg) {
  const { json: show } = await get(`/api/tmdb/tv/${cfg.id}`);
  if (!show.name) throw new Error(`TMDB show ${cfg.id} not found`);
  const aired = await showEpisodes(show);
  const watch = cfg.upTo
    ? aired.filter((ep) => ep.season_number < cfg.upTo[0]
      || (ep.season_number === cfg.upTo[0] && ep.episode_number <= cfg.upTo[1]))
    : aired;
  const next = aired[watch.length] || null;
  const notes = new Map(
    EPISODE_RATINGS.filter(([tv]) => tv === cfg.id).map(([, s, e, r, n]) => [`${s}x${e}`, { r, n }])
  );

  for (let i = 0; i < watch.length; i++) {
    const ep = watch[i];
    // Spread the run evenly from `from` to `to` days ago, a few episodes a night.
    const daysAgo = cfg.from - Math.floor(((cfg.from - cfg.to) * i) / Math.max(1, watch.length - 1));
    const extra = notes.get(`${ep.season_number}x${ep.episode_number}`);
    const res = await post('/api/tv/episodes/mark', {
      tvId: String(cfg.id),
      seasonNumber: ep.season_number,
      episodeNumber: ep.episode_number,
      tmdbEpisodeId: ep.id,
      episodeName: ep.name,
      runtimeMinutes: ep.runtime || show.episode_run_time?.[0] || 0,
      tvTitle: show.name,
      tvPosterImage: show.poster_path,
      tvBackdropImage: show.backdrop_path,
      totalEpisodes: show.number_of_episodes,
      airedEpisodeCount: aired.length,
      nextSeason: next ? next.season_number : undefined,
      nextEpisode: next ? next.episode_number : undefined,
      nextEpisodeName: next ? next.name : undefined,
      watchedAt: eveningAt(daysAgo, (i % 3) * 50),
      ...(extra ? { rating: extra.r } : {}),
      ...(extra && extra.n ? { note: extra.n } : {}),
    });
    if (!res.json.success) {
      console.log(`  FAIL  ${show.name} S${ep.season_number}E${ep.episode_number}: ${JSON.stringify(res.json)}`);
    }
  }

  if (cfg.rating) await post('/api/tv/tracking/rate', { tvId: String(cfg.id), rating: cfg.rating });
  if (cfg.favorite) {
    await post('/api/tv/favorite/addToFavorite', {
      tvId: String(cfg.id),
      tvTitle: show.name,
      tvPosterImage: show.poster_path,
    });
  }
  console.log(`  show  ${show.name}: ${watch.length}/${aired.length} episodes`);
}

async function seedShows() {
  for (const cfg of SHOWS) await seedShow(cfg);
  for (const id of WATCHLIST_SHOWS) {
    const listed = await post('/api/tv/watchlist/watchlisted', { tvId: String(id) });
    if (listed.json.watchlisted) continue;
    const { json: show } = await get(`/api/tmdb/tv/${id}`);
    await post('/api/tv/watchlist/addToWatchlist', {
      tvId: String(id),
      tvTitle: show.name,
      tvPosterImage: show.poster_path,
    });
    console.log(`  list  ${show.name}`);
  }
}

async function main() {
  console.log(`Seeding ${EMAIL} on ${API}`);
  await signIn();
  console.log('Films');
  await seedFilms();
  console.log('Shows');
  await seedShows();
  console.log('Done.');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
