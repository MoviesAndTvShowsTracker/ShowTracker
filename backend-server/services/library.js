const Watch = require('../models/watch');
const TvShowTracking = require('../models/tvShowTracking');
const MovieWatchlist = require('../models/moviewatchlist');
const TvWatchlist = require('../models/tvwatchlist');
const Favorite = require('../models/favorite');
const FavoriteTv = require('../models/favoritefortv');
const { getMovieMetaBatch, getTvMetaBatch } = require('../lib/tmdb');
const { libraryFilmsFromPlays } = require('./filmWatchService');
const { autoPauseStaleTracks } = require('./tvTrackingMaintenance');
const { normTvId, TRACKED_STATUSES } = require('./tvWatchlistService');

const MAX_YEAR_LOOKUPS = 25;
const LIST_ORDER = ['watching', 'watchlist', 'watched', 'favourites', 'paused'];
const LISTS_BY_STATUS = {
  watching: ['watching'],
  rewatching: ['watching', 'watched'],
  completed: ['watched'],
  paused: ['paused'],
  dropped: ['paused'],
};
const LEAVES_WATCHLIST = new Set([...TRACKED_STATUSES, 'rewatching']);

const time = (date) => (date ? new Date(date).getTime() || 0 : 0);

/** Every title in the diary once, with the lists it is in. Newest activity first. */
function mergeLibrary({ plays, tracks, filmWatchlist, tvWatchlist, filmFavourites, tvFavourites, meta }) {
  const items = new Map();

  function add(kind, rawId, { title, poster, lists, at, ...more }) {
    const id = normTvId(rawId);
    if (!id) return;
    const key = `${kind}${id}`;
    const item = items.get(key) || {
      k: kind, id, t: '', p: null, y: meta[kind].get(id)?.releaseYear || null, r: null, l: [], at: 0,
    };
    item.t = item.t || title || '';
    item.p = item.p || poster || null;
    item.l.push(...lists.filter((l) => !item.l.includes(l)));
    item.at = Math.max(item.at, time(at));
    items.set(key, Object.assign(item, more));
  }

  for (const f of libraryFilmsFromPlays(plays)) {
    add('movie', f.movieId, {
      title: f.movieTitle, poster: f.moviePosterImage, lists: ['watched'], at: f.watchedAt || f.createdAt, r: f.rating ?? null, n: f.watchCount,
    });
  }
  for (const t of tracks) {
    add('tv', t.tvId, {
      title: t.tvTitle,
      poster: t.tvPosterImage,
      lists: LISTS_BY_STATUS[t.status] || [],
      at: t.lastWatchedAt || t.createdAt,
      r: t.rating ?? null,
      n: t.watchedEpisodeCount || 0,
      of: t.airedEpisodeCount || t.totalEpisodes || 0,
    });
  }
  const tracked = new Set(tracks.filter((t) => LEAVES_WATCHLIST.has(t.status)).map((t) => normTvId(t.tvId)));
  for (const w of filmWatchlist) {
    add('movie', w.movieId, { title: w.movieTitle, poster: w.moviePosterImage, lists: ['watchlist'], at: w.updatedAt || w.createdAt });
  }
  for (const w of tvWatchlist) {
    if (tracked.has(normTvId(w.tvId))) continue;
    add('tv', w.tvId, { title: w.tvTitle, poster: w.tvPosterImage, lists: ['watchlist'], at: w.updatedAt || w.createdAt });
  }
  for (const f of filmFavourites) {
    add('movie', f.movieId, { title: f.movieTitle, poster: f.moviePosterImage, lists: ['favourites'], at: f.favoritedAt || f.createdAt });
  }
  for (const f of tvFavourites) {
    add('tv', f.tvId, { title: f.tvTitle, poster: f.tvPosterImage, lists: ['favourites'], at: f.favoritedAt || f.createdAt });
  }

  return [...items.values()]
    .sort((a, b) => b.at - a.at || a.t.localeCompare(b.t))
    .map((item) => ({
      ...item,
      l: LIST_ORDER.filter((l) => item.l.includes(l)),
      at: item.at ? new Date(item.at).toISOString() : null,
    }));
}

async function buildLibrary(userId) {
  await autoPauseStaleTracks(userId);
  const mine = { userFrom: userId };
  const film = 'movieId movieTitle moviePosterImage';
  const show = 'tvId tvTitle tvPosterImage';
  const [plays, tracks, filmWatchlist, tvWatchlist, filmFavourites, tvFavourites] = await Promise.all([
    Watch.find(mine).select(`${film} rating watchedAt isRewatch createdAt updatedAt`).lean(),
    TvShowTracking.find(mine)
      .select(`${show} status rating lastWatchedAt watchedEpisodeCount airedEpisodeCount totalEpisodes createdAt`).lean(),
    MovieWatchlist.find(mine).select(`${film} createdAt updatedAt`).lean(),
    TvWatchlist.find(mine).select(`${show} createdAt updatedAt`).lean(),
    Favorite.find(mine).select(`${film} favoritedAt createdAt`).lean(),
    FavoriteTv.find(mine).select(`${show} favoritedAt createdAt`).lean(),
  ]);

  const ids = (rows, key) => [...new Set(rows.map((row) => normTvId(row[key])).filter(Boolean))];
  const movieIds = ids([...plays, ...filmWatchlist, ...filmFavourites], 'movieId');
  const tvIds = ids([...tracks, ...tvWatchlist, ...tvFavourites], 'tvId');
  const [movie, tv] = await Promise.all([
    getMovieMetaBatch(movieIds, { maxFetches: 0 }),
    getTvMetaBatch(tvIds, { maxFetches: 0 }),
  ]);

  // Look a few missing years up for next time; the library never waits for them.
  const forTv = Math.min(tv.fetchesRemaining, MAX_YEAR_LOOKUPS);
  Promise.all([
    getTvMetaBatch(tvIds, { maxFetches: forTv }),
    getMovieMetaBatch(movieIds, { maxFetches: MAX_YEAR_LOOKUPS - forTv }),
  ]).catch(() => {});

  return mergeLibrary({
    plays, tracks, filmWatchlist, tvWatchlist, filmFavourites, tvFavourites, meta: { movie: movie.map, tv: tv.map },
  });
}

module.exports = { mergeLibrary, buildLibrary };
