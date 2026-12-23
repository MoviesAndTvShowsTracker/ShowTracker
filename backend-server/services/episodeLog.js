const TvShowTracking = require('../models/tvShowTracking');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const { syncTrackingCounts } = require('./tvTrackingService');
const { clearWatchlistForShow } = require('./tvWatchlistService');
const { invalidateUserStats } = require('./statsCache');
const { normalizeRating } = require('./ratings');
const { isValidClientId } = require('./filmWatchService');
const { parseWatchedAt, parseNote } = require('../lib/diaryInput');
const { episodeExists, listedEpisode, loadCatalog } = require('./tvCatalog');

/** Episodes TMDB doesn't list (e.g. a season that doesn't exist). Specials and an unreachable TMDB pass. */
async function unknownEpisodes(tvId, episodes) {
  const catalog = await loadCatalog(tvId);
  if (!catalog) return [];
  const checks = await Promise.all(
    episodes.map(async (ep) => {
      if (Number(ep.seasonNumber) === 0) return null;
      const ok = await episodeExists(tvId, catalog, ep.seasonNumber, ep.episodeNumber);
      return ok ? null : ep;
    })
  );
  return checks.filter(Boolean);
}

function notListedMessage(ep) {
  return `S${ep.seasonNumber}E${ep.episodeNumber} isn't listed for this show.`;
}

function badRequest(message) {
  return Object.assign(new Error(message), { status: 400 });
}

/**
 * Puts one episode in someone's diary and works out what's next for them.
 * `added` is false when it was there already. Throws a 400 for input we can't use.
 */
async function logEpisode(userId, body) {
  const tvId = String(body.tvId);
  const {
    seasonNumber,
    episodeNumber,
    tmdbEpisodeId,
    episodeName,
    runtimeMinutes,
    tvTitle,
    tvPosterImage,
    tvBackdropImage,
    totalEpisodes,
    airedEpisodeCount,
    nextSeason,
    nextEpisode,
    nextEpisodeName,
  } = body;

  let rating;
  let watchedAt;
  let note;
  try {
    rating = normalizeRating(body.rating);
    watchedAt = parseWatchedAt(body.watchedAt);
    note = parseNote(body.note);
  } catch (err) {
    throw badRequest(err.message);
  }

  // The phone doesn't wait to look these up before it saves a log.
  const listed = runtimeMinutes ? null : await listedEpisode(tvId, seasonNumber, episodeNumber);
  const epSet = {
    userFrom: userId,
    tvId,
    seasonNumber,
    episodeNumber,
    tmdbEpisodeId,
    episodeName: episodeName || listed?.name,
    runtimeMinutes: runtimeMinutes || listed?.runtime || 0,
  };
  if (body.rating !== undefined) epSet.rating = rating;
  if (note !== undefined) epSet.note = note;

  const [missing] = await unknownEpisodes(tvId, [{ seasonNumber, episodeNumber }]);
  if (missing) throw badRequest(notListedMessage(missing));

  // Already in the diary (logged on another device, say)? Its day stays, and so does whose log it is.
  const clientId = isValidClientId(body.clientId) ? body.clientId.toLowerCase() : undefined;
  const row = await TvEpisodeWatch.findOneAndUpdate(
    { userFrom: userId, tvId, seasonNumber, episodeNumber },
    { $set: epSet, $setOnInsert: { watchedAt, ...(clientId && { clientId }) } },
    { upsert: true, new: true }
  );
  const added = !clientId || row.clientId === clientId;

  await TvShowTracking.findOneAndUpdate(
    { userFrom: userId, tvId },
    {
      userFrom: userId,
      tvId,
      tvTitle,
      tvPosterImage,
      tvBackdropImage,
      totalEpisodes: totalEpisodes || 0,
      airedEpisodeCount: airedEpisodeCount || 0,
      status: 'watching',
      nextSeason,
      nextEpisode,
      nextEpisodeName,
    },
    { upsert: true, new: true, setDefaultsOnInsert: true }
  );

  const [tracking] = await Promise.all([
    syncTrackingCounts(userId, tvId, {
      nextSeason,
      nextEpisode,
      nextEpisodeName,
      totalEpisodes,
      airedEpisodeCount,
    }),
    clearWatchlistForShow(userId, tvId),
    invalidateUserStats(userId),
  ]);
  return { added, tracking };
}

module.exports = { logEpisode, notListedMessage, unknownEpisodes };
