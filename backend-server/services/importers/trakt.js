/** Trakt: Settings, Data, Export now. A zip of JSON lists, each entry with its own numbers. */
const { Haul, momentOf, score, rateFilm } = require('./haul');

const isEntry = (e) => Boolean(e && typeof e === 'object' && (e.movie?.ids || e.show?.ids));
const matches = (file) => Array.isArray(file.json()) && file.json().some(isEntry);

function read(files, { timeZone }) {
  const haul = new Haul('trakt');
  const entries = files.flatMap((file) => file.json().filter(isEntry).map((entry) => ({ ...entry, favourite: file.base.includes('favorites') })));
  const at = (text) => momentOf(text, timeZone);
  const keyOf = ({ ids, title, year }) => String(ids.trakt || ids.slug || ids.imdb || `${title}|${year}`);
  const facts = ({ ids, title, year }) => ({ ids, name: title, year });
  const filmOf = (movie) => haul.film(keyOf(movie), facts(movie));
  const showOf = (show) => { haul.show(keyOf(show), facts(show)); return keyOf(show); };
  const addEpisode = (show, season, number, more) => {
    if (season > 0 && number > 0) haul.episodes.push({ show: showOf(show), seasonNumber: season, episodeNumber: number, rating: null, ...more });
  };

  const history = entries.filter((e) => e.watched_at);
  for (const e of history) {
    if (e.movie) filmOf(e.movie).plays.push({ watchedAt: at(e.watched_at), addedAt: at(e.watched_at) });
    else if (e.episode) addEpisode(e.show, e.episode.season, e.episode.number, { watchedAt: at(e.watched_at) });
  }
  if (!history.length) {
    for (const e of entries.filter((x) => x.last_watched_at)) {
      if (e.movie) filmOf(e.movie).plays.push({ watchedAt: at(e.last_watched_at) });
      for (const season of e.seasons || []) {
        for (const ep of season.episodes || []) addEpisode(e.show, season.number, ep.number, { watchedAt: at(ep.last_watched_at) });
      }
    }
  }
  const placeOf = (e) => `${e.show}|${e.seasonNumber}|${e.episodeNumber}`;
  const seen = new Map(haul.episodes.map((e) => [placeOf(e), e]));
  for (const e of entries.filter((x) => x.rated_at || x.rating)) {
    const rating = score(e.rating);
    if (!rating) continue;
    if (e.movie) rateFilm(filmOf(e.movie), rating, at(e.rated_at));
    else if (e.episode) {
      const play = seen.get(placeOf({ show: keyOf(e.show), seasonNumber: e.episode.season, episodeNumber: e.episode.number }));
      if (play) play.rating = rating;
      else addEpisode(e.show, e.episode.season, e.episode.number, { watchedAt: null, rating });
    } else if (!e.season) haul.shows.get(showOf(e.show)).rating = rating;
  }

  for (const e of entries.filter((x) => x.listed_at)) {
    const listed = { at: at(e.listed_at) };
    if (e.movie) {
      filmOf(e.movie);
      haul[e.favourite ? 'filmFavourites' : 'filmWatchlist'].push({ key: keyOf(e.movie), ...listed });
    } else if (!e.episode && !e.season) {
      haul[e.favourite ? 'showFavourites' : 'showWatchlist'].push({ key: showOf(e.show), ...listed });
    }
  }
  return haul.settle();
}

module.exports = { matches, read };
