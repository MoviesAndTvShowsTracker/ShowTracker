const MediaMetaCache = require('../models/mediaMetaCache');

const TMDB_BASE = 'https://api.themoviedb.org/3/';
const DEFAULT_MAX_FETCHES = 40;

const { tmdbClient } = require('./tmdbClient');

const DAY_SECONDS = 24 * 60 * 60;
// Air dates change, so seasons and show detail expire after 6 hours.
const SIX_HOURS_SECONDS = 6 * 60 * 60;

function apiKey() {
  return process.env.TMDB_API_KEY || '';
}

function rowToMovieMeta(row) {
  if (!row) return null;
  return {
    runtime: row.runtime || 0,
    genres: row.genres || [],
    releaseYear: row.releaseYear,
    voteAverage: row.voteAverage || 0,
  };
}

function rowToTvMeta(row) {
  if (!row) return null;
  return {
    genres: row.genres || [],
    releaseYear: row.releaseYear,
    voteAverage: row.voteAverage || 0,
  };
}

async function tmdbRequest(endpoint) {
  return fetchTmdb(endpoint, DAY_SECONDS);
}

/** Cache key per path AND lifetime, so a 24 h lookup never pins data a 6 h lookup needs fresh. */
function libCacheKey(endpoint, ttlSeconds) {
  return `lib:${ttlSeconds}:${endpoint.replace(/^\//, '')}`;
}

/** TMDB JSON through the shared client (cache, coalescing, timeout, concurrency cap); null on failure. */
async function fetchTmdb(endpoint, ttlSeconds = DAY_SECONDS, slim) {
  const key = apiKey();
  if (!key) return null;
  const path = endpoint.replace(/^\//, '');
  const url = `${TMDB_BASE}${path}?api_key=${key}&language=en-US`;
  return tmdbClient().getJson(url, { cacheKey: libCacheKey(path, ttlSeconds), ttlSeconds, slim });
}

function normalizeMovieMeta(data) {
  if (!data) return null;
  return {
    runtime: data.runtime || 0,
    genres: (data.genres || []).map((g) => ({ id: g.id, name: g.name })),
    releaseYear: data.release_date ? parseInt(data.release_date.slice(0, 4), 10) : null,
    voteAverage: data.vote_average || 0,
  };
}

function normalizeTvMeta(data) {
  if (!data) return null;
  const year = data.first_air_date ? parseInt(data.first_air_date.slice(0, 4), 10) : null;
  return {
    genres: (data.genres || []).map((g) => ({ id: g.id, name: g.name })),
    releaseYear: year,
    voteAverage: data.vote_average || 0,
  };
}

async function loadCachedMetaBatch(mediaType, ids) {
  const unique = [...new Set(ids.map(String))];
  const map = new Map();
  if (!unique.length) return map;

  const rows = await MediaMetaCache.find({
    mediaType,
    tmdbId: { $in: unique },
  }).lean();

  for (const row of rows) {
    map.set(
      row.tmdbId,
      mediaType === 'movie' ? rowToMovieMeta(row) : rowToTvMeta(row)
    );
  }
  return map;
}

async function saveCachedMeta(mediaType, tmdbId, meta) {
  if (!meta) return;
  await MediaMetaCache.findOneAndUpdate(
    { mediaType, tmdbId: String(tmdbId) },
    {
      mediaType,
      tmdbId: String(tmdbId),
      runtime: meta.runtime ?? null,
      genres: meta.genres || [],
      releaseYear: meta.releaseYear ?? null,
      voteAverage: meta.voteAverage ?? null,
    },
    { upsert: true, returnDocument: 'after' }
  );
}

async function fetchAndCacheMovie(id) {
  const data = await tmdbRequest(`movie/${id}`);
  const meta = normalizeMovieMeta(data);
  if (meta) await saveCachedMeta('movie', id, meta);
  return meta;
}

async function fetchAndCacheTv(id) {
  const data = await tmdbRequest(`tv/${id}`);
  const meta = normalizeTvMeta(data);
  if (meta) await saveCachedMeta('tv', id, meta);
  return meta;
}

async function getMovieMeta(movieId) {
  const id = String(movieId);
  const batch = await loadCachedMetaBatch('movie', [id]);
  if (batch.has(id)) return batch.get(id);
  return fetchAndCacheMovie(id);
}

async function getTvMeta(tvId) {
  const id = String(tvId);
  const batch = await loadCachedMetaBatch('tv', [id]);
  if (batch.has(id)) return batch.get(id);
  return fetchAndCacheTv(id);
}

/** Load metadata for many IDs: one DB query, then capped TMDB fetches for cache misses, side by side (the client caps how many). */
async function getMetaBatch(mediaType, fetchOne, ids, { maxFetches = DEFAULT_MAX_FETCHES, priorityIds = [] } = {}) {
  const unique = [...new Set(ids.map(String))];
  const map = await loadCachedMetaBatch(mediaType, unique);

  const first = new Set(priorityIds.map(String));
  const uncached = unique.filter((id) => !map.has(id)).sort((a, b) => first.has(b) - first.has(a));
  const asked = uncached.slice(0, maxFetches);
  await Promise.all(asked.map(async (id) => {
    const meta = await fetchOne(id);
    if (meta) map.set(id, meta);
  }));

  return { map, fetchesRemaining: uncached.length - asked.length };
}

const getMovieMetaBatch = (ids, options) => getMetaBatch('movie', fetchAndCacheMovie, ids, options);
const getTvMetaBatch = (ids, options) => getMetaBatch('tv', fetchAndCacheTv, ids, options);

// TMDB sends every episode's whole crew and guest list: about 38 KB a season, of which we read 1.
const slimSeason = (d) => ({
  season_number: d.season_number,
  episodes: (d.episodes || []).map(({ season_number, episode_number, name, air_date, runtime }) => ({ season_number, episode_number, name, air_date, runtime })),
});
const slimShow = (d) => ({
  seasons: (d.seasons || []).map(({ season_number, episode_count }) => ({ season_number, episode_count })),
  last_episode_to_air: d.last_episode_to_air && { season_number: d.last_episode_to_air.season_number, episode_number: d.last_episode_to_air.episode_number },
});

async function getTvSeason(tvId, season) {
  return fetchTmdb(`tv/${tvId}/season/${season}`, SIX_HOURS_SECONDS, slimSeason);
}

/** Full show detail (seasons, last aired episode). Expires like seasons, so new seasons appear. */
async function getTvShow(tvId) {
  return fetchTmdb(`tv/${tvId}`, SIX_HOURS_SECONDS, slimShow);
}

module.exports = {
  libCacheKey,
  slimSeason,
  slimShow,
  getTvSeason,
  getTvShow,
  getMovieMeta,
  getTvMeta,
  getMovieMetaBatch,
  getTvMetaBatch,
  DEFAULT_MAX_FETCHES,
};
