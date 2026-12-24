/** What a reader brings back: one plain shape for every app, ready for the importer. */
const { zonedMidnightUtc } = require('../statsCalendar');

const HALF_DAY = 12 * 60 * 60 * 1000;
/** Trakt and Simkl write 1 January 1970 for "I don't remember". */
const NO_DATE_BEFORE = Date.UTC(1971, 0, 1);

/** When something happened, or null. A day with no time is noon where the person lives, so it stays that day. */
function momentOf(text, timeZone) {
  const [, day, rest] = String(text || '').trim().match(/^(\d{4}-\d\d-\d\d)(.*)$/) || [];
  if (!day || Number.isNaN(Date.parse(day))) return null;
  let at;
  if (!rest) at = new Date(zonedMidnightUtc(day, timeZone).getTime() + HALF_DAY);
  else at = new Date(/(z|[+-]\d\d:?\d\d)$/i.test(rest) ? text : `${day}T${rest.trim().replace(/^t/i, '')}Z`);
  const time = at.getTime();
  return time >= NO_DATE_BEFORE && time <= Date.now() + 3 * HALF_DAY ? at : null;
}

/** 1 to 10, or null. */
function score(raw, times = 1) {
  const value = Math.round(Number(raw) * times);
  return value >= 1 && value <= 10 ? value : null;
}

/** Only the numbers TMDB can be asked about. */
function idsOf({ tmdb, imdb, tvdb } = {}) {
  const ids = {};
  if (Number(tmdb) > 0) ids.tmdb = tmdb;
  if (/^tt\d+$/.test(imdb)) ids.imdb = imdb;
  if (Number(tvdb) > 0) ids.tvdb = tvdb;
  return ids;
}

class Haul {
  constructor(source) {
    Object.assign(this, {
      source,
      shows: new Map(),
      episodes: [],
      looseEpisodes: [],
      films: new Map(),
      filmWatchlist: [],
      showWatchlist: [],
      filmFavourites: [],
      showFavourites: [],
      /** Names we could read but can't place. */
      missed: [],
      /** Notes cut to fit. */
      shortened: 0,
    });
  }

  film(key, { ids, name, year, runtime }) {
    if (!this.films.has(key)) this.films.set(key, { ids: idsOf(ids), name, year: Number(year) || null, runtime: Number(runtime) || null, plays: [] });
    return this.films.get(key);
  }

  show(key, { ids, name, year }) {
    if (!this.shows.has(key)) this.shows.set(key, { ids: idsOf(ids), name, year: Number(year) || null });
    return this.shows.get(key);
  }

  get isEmpty() {
    return !this.shows.size && !this.films.size && !this.looseEpisodes.length && !this.missed.length;
  }

  /** Puts repeats in order: the first play of an episode, then rewatches. Twice within half a day is once. */
  settle() {
    const plays = new Map();
    for (const play of this.episodes) {
      const key = `${play.show}\0${play.seasonNumber}\0${play.episodeNumber}`;
      if (!plays.has(key)) plays.set(key, []);
      plays.get(key).push(play);
    }
    this.episodes = [...plays.values()].flatMap((all) => {
      const dated = all.filter((p) => p.watchedAt).sort((a, b) => a.watchedAt - b.watchedAt);
      const kept = dated.filter((p, i) => i === 0 || p.watchedAt - dated[i - 1].watchedAt > HALF_DAY);
      if (!kept.length) kept.push(all[0]);
      kept[0].rating ??= all.find((p) => p.rating)?.rating ?? null;
      return kept.map((p, i) => ({ ...p, rewatch: i > 0 }));
    });
    return this;
  }
}

/** The latest play takes a rating given to the film as a whole. Rated and never marked is seen, on no particular day. */
function rateFilm(film, rating, addedAt) {
  if (!film.plays.length) film.plays.push({ watchedAt: null, addedAt, rating });
  else {
    const latest = film.plays.reduce((a, b) => ((b.watchedAt || 0) > (a.watchedAt || 0) ? b : a));
    latest.rating ??= rating;
  }
}

module.exports = { Haul, momentOf, score, rateFilm };
