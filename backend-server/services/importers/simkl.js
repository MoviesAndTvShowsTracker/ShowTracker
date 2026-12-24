/** Simkl: Apps, Export, the .zip with a .json file. Three lists: films, shows and anime. */
const { Haul, momentOf, score, rateFilm } = require('./haul');

const LISTS = ['movies', 'shows', 'anime'];
/** "Season 3", "Part 2", "2nd Season", "III": one entry for part of a show, numbered from 1 again. */
const LATER_PART = /\b(season|part|cour)\s*\d|\b\d(nd|rd|th)\s+season|\s(II|III|IV|V)$/i;

function matches(file) {
  const all = file.json();
  if (!all || typeof all !== 'object' || Array.isArray(all)) return false;
  const lists = LISTS.filter((name) => Array.isArray(all[name]));
  return lists.length > 0 && lists.every((name) => all[name].every((e) => e?.movie || e?.show));
}

function read(files, { timeZone }) {
  const haul = new Haul('simkl');
  const at = (text) => momentOf(text, timeZone);

  for (const file of files) {
    const all = file.json();
    for (const list of LISTS) for (const entry of all[list] || []) (entry.movie || entry.anime_type === 'movie' ? film : show)(entry, list === 'anime');
  }

  function film(entry) {
    const { title, year, ids = {} } = entry.movie || entry.show;
    const key = `film${ids.simkl || title}`;
    const rating = score(entry.user_rating);
    // Stopped part way and never rated: not seen, and not something to watch.
    if (entry.status === 'dropped' && !rating) return;
    const found = haul.film(key, { ids: { tmdb: ids.tmdb, imdb: ids.imdb }, name: title, year });
    if (entry.status === 'completed') found.plays.push({ watchedAt: at(entry.last_watched_at), addedAt: at(entry.added_to_watchlist_at), rating });
    else if (rating) rateFilm(found, rating, at(entry.user_rated_at));
    else haul.filmWatchlist.push({ key, at: at(entry.added_to_watchlist_at) });
  }

  function show(entry, anime) {
    const { title, year, ids = {} } = entry.show;
    const key = `show${ids.simkl || title}`;
    const listed = (entry.seasons || []).filter((s) => s.number > 0).flatMap((s) => (s.episodes || []).map((e) => ({ season: s.number, ...e })));
    const finished = entry.status === 'completed';
    const stopped = ['hold', 'dropped'].includes(entry.status);
    if (!listed.length && !finished && entry.status === 'dropped') return;
    if (anime && (listed.length || finished) && (LATER_PART.test(title) || !['tv', 'ona', undefined].includes(entry.anime_type))) {
      haul.missed.push(title);
      return;
    }
    const found = haul.show(key, { ids, name: title, year });
    if (score(entry.user_rating)) found.rating = score(entry.user_rating);
    // Simkl numbers anime straight through; TMDB splits it into seasons.
    if (anime) found.absolute = listed.every((e) => e.season === 1);
    const add = (season, number, watchedAt) => haul.episodes.push({ show: key, seasonNumber: season, episodeNumber: number, watchedAt, rating: null });
    for (const e of listed) if (e.number > 0) add(e.season, e.number, at(e.watched_at));
    if (finished && !listed.length) {
      // Finished shows come without their episodes.
      found.lastWatchedAt = at(entry.last_watched_at);
      if (anime) for (let n = 1; n <= Math.min(entry.watched_episodes_count || 0, 3000); n += 1) add(1, n, null);
      else found.seen = true;
    } else if (!listed.length) haul.showWatchlist.push({ key, at: at(entry.added_to_watchlist_at) });
    else if (stopped) found.stopped = true;
    else found.watching = true;
  }
  return haul.settle();
}

module.exports = { matches, read };
