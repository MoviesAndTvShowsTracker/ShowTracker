/**
 * TV Time closed on 15 July 2026, so these are files people saved before then: the privacy zip,
 * the later "export my data" set, and what a few browser tools made.
 */
const { Haul, momentOf, score } = require('./haul');
const { loadGdprData } = require('../../scripts/tvtime-lib');

const PRIVACY = ['tracking-prod-records-v2.csv', 'tracking-prod-records.csv', 'user_tv_show_data.csv', 'lists-prod-lists.csv', 'tv_show_rate.csv'];

function kindOf(file) {
  if (PRIVACY.includes(file.base)) return 'privacy';
  if (file.has('series_tvdb_id', 'season')) return 'episodes';
  if (file.has('media_type', 'watched_at')) return 'extractor';
  if (file.has('is_watched', 'is_watchlisted')) return 'activity';
  if (file.has('show_name', 'episode_season_number')) return 'native';
  if (file.has('is_watched', 'title', 'year')) return 'films';
  if (file.has('tvdb_id', 'title', 'status')) return 'shows';
  const first = Array.isArray(file.json()) && file.json().find((e) => e?.id && 'tvdb' in Object(e.id));
  if (first) return Array.isArray(first.seasons) ? 'showsJson' : 'is_watched' in first ? 'filmsJson' : null;
  return null;
}

const text = (id) => (id == null || Number(id) <= 0 ? undefined : String(id));
const imdb = (id) => (id && id !== '-1' ? id : undefined);
const yes = (value) => value === true || value === 'true';

function read(files, { timeZone }) {
  const haul = new Haul('tvtime');
  const of = (kind) => files.filter((f) => kindOf(f) === kind);
  const rows = (kind) => of(kind).flatMap((f) => f.rows());
  const items = (kind) => of(kind).flatMap((f) => f.json()).filter((e) => e?.id);
  const at = (when) => momentOf(when, timeZone);

  if (of('privacy').length) return privacy(of('privacy'), haul, at);

  const showOf = ({ tvdb, imdb: imdbId, name, year }) => {
    const key = tvdb || imdbId || `${name}`.toLowerCase();
    haul.show(key, { ids: { tvdb, imdb: imdbId }, name, year });
    return key;
  };
  const addEpisode = (show, season, number, watchedAt) => {
    if (Number(season) > 0 && Number(number) > 0) haul.episodes.push({ show, seasonNumber: Number(season), episodeNumber: Number(number), watchedAt, rating: null });
  };
  const addFilm = ({ ids, name, year, watched, watchedAt, rating = null, wanted = !watched }) => {
    const key = ids.imdb || ids.tvdb || `${name}|${year}`.toLowerCase();
    if (!watched && !wanted) return;
    const film = haul.film(key, { ids, name, year });
    if (!watched) haul.filmWatchlist.push({ key, at: null });
    // The same file as a spreadsheet and as JSON is one watch.
    else if (!film.plays.length) film.plays.push({ watchedAt, rating });
  };
  const status = (key, value) => {
    if (value === 'not_started_yet') haul.showWatchlist.push({ key, at: null });
    if (value === 'stopped') haul.shows.get(key).stopped = true;
  };

  const placeOf = new Map(); // an episode's own number -> where it belongs
  for (const show of items('showsJson')) {
    const key = showOf({ tvdb: text(show.id.tvdb), imdb: imdb(show.id.imdb), name: show.title });
    status(key, show.status);
    for (const season of show.seasons || []) {
      for (const ep of season.episodes || []) {
        if (ep.id?.tvdb) placeOf.set(String(ep.id.tvdb), [key, season.number, ep.number]);
        if (yes(ep.is_watched)) addEpisode(key, season.number, ep.number, at(ep.watched_at));
      }
    }
  }
  for (const row of rows('episodes')) {
    if (yes(row.is_watched)) addEpisode(showOf({ tvdb: text(row.series_tvdb_id), imdb: imdb(row.series_imdb_id), name: row.title }), row.season, row.episode, at(row.watched_at));
  }
  for (const row of rows('native')) addEpisode(showOf({ name: row.show_name }), row.episode_season_number, row.episode_number, row.ts ? new Date(Number(row.ts) * 1000) : at(row.created_at));
  for (const row of rows('extractor')) {
    if (row.type !== 'watch') continue;
    if (row.media_type === 'episode') addEpisode(showOf({ name: row.title, year: row.year }), row.season, row.episode, at(row.watched_at));
    else addFilm({ ids: { tmdb: row.tmdb_id, imdb: imdb(row.imdb_id) }, name: row.title, year: row.year, watched: true, watchedAt: at(row.watched_at) });
  }
  for (const row of rows('activity')) {
    const watched = yes(row.is_watched);
    if (row.type === 'episode') {
      const place = placeOf.get(row.tvdb_id);
      if (!watched || !text(row.tvdb_id)) continue;
      if (place) addEpisode(...place, at(row.watched_at));
      else haul.looseEpisodes.push({ ids: { tvdb: row.tvdb_id }, name: row.title, watchedAt: at(row.watched_at), rating: null });
    } else if (row.type === 'movie') {
      addFilm({ ids: { imdb: imdb(row.imdb_id), tvdb: text(row.tvdb_id) }, name: row.title, watched, watchedAt: at(row.watched_at), rating: score(row.rating), wanted: yes(row.is_watchlisted) });
    } else if (yes(row.is_watchlisted)) {
      haul.showWatchlist.push({ key: showOf({ tvdb: text(row.tvdb_id), imdb: imdb(row.imdb_id), name: row.title }), at: null });
    }
  }
  for (const row of rows('films')) addFilm({ ids: { tvdb: text(row.tvdb_id), imdb: imdb(row.imdb_id) }, name: row.title, year: row.year, watched: yes(row.is_watched), watchedAt: at(row.watched_at) });
  for (const film of items('filmsJson')) addFilm({ ids: { tvdb: text(film.id.tvdb), imdb: imdb(film.id.imdb) }, name: film.title, year: film.year, watched: yes(film.is_watched), watchedAt: at(film.watched_at) });
  for (const row of rows('shows')) status(showOf({ tvdb: text(row.tvdb_id), imdb: imdb(row.imdb_id), name: row.title }), row.status);
  return haul.settle();
}

function privacy(files, haul, at) {
  const old = loadGdprData((name) => files.filter((f) => f.base === name).flatMap((f) => f.rows()));
  const nameOf = (id) => old.tvShowMeta.get(id)?.name;
  const showOf = (id, name, forced) => {
    const show = haul.show(id, { ids: { tvdb: String(id).split(':')[0] }, name: nameOf(id) || name || '' });
    // One TV Time show that is really two.
    if (forced) Object.assign(show, { ids: { tmdb: forced.tmdbId }, name: forced.name });
    return id;
  };
  const episodes = (plays, rewatch) => {
    for (const e of plays) {
      if (e.tvdbId) haul.episodes.push({ show: showOf(e.tvdbId, e.seriesName, e.forcedMapping), seasonNumber: e.seasonNumber, episodeNumber: e.episodeNumber, watchedAt: e.watchedAt, rating: null, rewatch });
    }
  };
  episodes(old.tvEpisodes, false);
  episodes(old.tvRewatchPlays, true);
  for (const s of old.tvFavorites) haul.showFavourites.push({ key: showOf(s.tvdbId, s.name), at: s.favoritedAt });
  for (const s of old.tvWatchlist) haul.showWatchlist.push({ key: showOf(s.tvdbId, s.name), at: null });
  const filmOf = (m) => haul.film(m.uuid, { name: m.name, year: m.year, runtime: m.runtime });
  for (const m of old.moviesWatched) filmOf(m).plays.push({ watchedAt: m.watchedAt });
  for (const m of old.moviesTowatch) { filmOf(m); haul.filmWatchlist.push({ key: m.uuid, at: null }); }
  for (const m of old.movieFavorites) { filmOf(m); haul.filmFavourites.push({ key: m.uuid, at: m.favoritedAt }); }
  for (const row of files.filter((f) => f.base === 'tv_show_rate.csv').flatMap((f) => f.rows())) {
    const show = haul.shows.get(row.tv_show_id);
    if (show && score(row.rating, 2)) show.rating = score(row.rating, 2);
  }
  return haul;
}

module.exports = { matches: (file) => kindOf(file) !== null, read, PRIVACY };
