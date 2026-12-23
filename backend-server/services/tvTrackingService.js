const TvShowTracking = require('../models/tvShowTracking');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const { normTvId } = require('./tvWatchlistService');
const { resolveProgress, statusPatch } = require('./tvCatalog');

/** Shows on the go: episodes watched, or one you said you're starting. */
const IN_PROGRESS = { $or: [{ watchedEpisodeCount: { $gt: 0 } }, { startedAt: { $ne: null } }] };
const TRACKED_STATUSES = ['watching', 'paused', 'completed', 'rewatching'];

function findTrackingInList(rows, tvId) {
  const target = normTvId(tvId);
  return rows.find((row) => normTvId(row.tvId) === target) || null;
}

// Indexed lookup first. The full scan only runs on a miss, for legacy rows whose tvId was saved with stray whitespace.
async function findTracking(userId, tvId) {
  const target = normTvId(tvId);
  if (!target) return null;
  const exact = await TvShowTracking.findOne({ userFrom: userId, tvId: target });
  if (exact) return exact;
  const rows = await TvShowTracking.find({ userFrom: userId });
  return findTrackingInList(rows, tvId);
}

function byEpisode(a, b) {
  return a.seasonNumber - b.seasonNumber || a.episodeNumber - b.episodeNumber;
}

async function getWatchedEpisodesForShow(userId, tvId) {
  const target = normTvId(tvId);
  if (!target) return [];
  const exact = await TvEpisodeWatch.find({ userFrom: userId, tvId: target });
  if (exact.length) return exact.sort(byEpisode);
  const rows = await TvEpisodeWatch.find({ userFrom: userId });
  return rows.filter((row) => normTvId(row.tvId) === target).sort(byEpisode);
}

/** With `clientId`, only the log a phone made with that id: undoing must never remove an older one. */
async function deleteWatchedEpisode(userId, tvId, seasonNumber, episodeNumber, clientId) {
  const target = normTvId(tvId);
  const rows = await TvEpisodeWatch.find({ userFrom: userId, seasonNumber, episodeNumber });
  const ids = rows
    .filter((row) => normTvId(row.tvId) === target && (!clientId || row.clientId === String(clientId).toLowerCase()))
    .map((row) => row._id);
  if (ids.length) await TvEpisodeWatch.deleteMany({ _id: { $in: ids } });
}

async function deleteWatchedEpisodes(userId, tvId, episodes) {
  await Promise.all(
    episodes.map((ep) =>
      deleteWatchedEpisode(userId, tvId, ep.seasonNumber, ep.episodeNumber)
    )
  );
}

/**
 * Update for one episode of a batch. A date is only ever set on a new row; `undated` means
 * watched before Marquee, on a day nobody remembers.
 */
function batchEpisodeUpdate(userId, tvId, ep, { undated = false, watchedAt = new Date() } = {}) {
  return {
    $set: {
      userFrom: userId,
      tvId,
      seasonNumber: ep.seasonNumber,
      episodeNumber: ep.episodeNumber,
      tmdbEpisodeId: ep.tmdbEpisodeId,
      episodeName: ep.episodeName,
      runtimeMinutes: ep.runtimeMinutes || 0,
    },
    $setOnInsert: { watchedAt: undated ? null : watchedAt },
  };
}

/** A show nobody has watched any of yet, waiting at its first episode. */
async function startedFields(tvId) {
  return { startedAt: new Date(), ...(await resolveProgress(tvId, null)) };
}

/** Return tracking for a show, or null if none / no watched episodes left. */
async function resolveShowTracking(userId, tvId) {
  const watched = await getWatchedEpisodesForShow(userId, tvId);
  const tracking = await findTracking(userId, tvId);

  if (!tracking) return null;

  if (watched.length === 0 && !tracking.startedAt) {
    await TvShowTracking.deleteOne({ _id: tracking._id });
    return null;
  }

  return tracking;
}

async function syncTrackingCounts(userId, tvId, extra = {}) {
  const watched = await getWatchedEpisodesForShow(userId, tvId);
  const last = watched[watched.length - 1];
  const count = watched.length;

  const tracking = await findTracking(userId, tvId);
  if (!tracking) {
    return null;
  }

  if (count === 0 && tracking.startedAt) {
    Object.assign(tracking, await startedFields(tvId), {
      status: 'watching', watchedEpisodeCount: 0, lastSeason: null, lastEpisode: null, lastWatchedAt: null,
    });
    await tracking.save();
    return tracking;
  }

  if (count === 0) {
    await TvShowTracking.deleteOne({ _id: tracking._id });
    return null;
  }

  // Never rewrite next / status while a rewatch session owns Up Next / episode checks.
  const rewatching = tracking.status === 'rewatching';

  // TMDB's catalog decides the next episode and totals; client values are only a fallback.
  const furthest = last ? { season: last.seasonNumber, episode: last.episodeNumber } : null;
  const truth = rewatching ? null : await resolveProgress(tvId, furthest);
  // Without it the length is unknown: the old one belongs to the episode just watched.
  const facts = truth ? { ...extra, ...truth } : { ...extra, nextEpisodeRuntime: null };

  const patch = {
    watchedEpisodeCount: count,
    lastWatchedAt: new Date(),
    ...facts,
  };

  if (last) {
    patch.lastSeason = last.seasonNumber;
    patch.lastEpisode = last.episodeNumber;
  }

  if (!rewatching) {
    Object.assign(patch, statusPatch({ tracking, facts, count, resolved: Boolean(truth) }));
  }

  Object.assign(tracking, patch);
  await tracking.save();
  return tracking;
}

module.exports = {
  syncTrackingCounts,
  IN_PROGRESS,
  startedFields,
  batchEpisodeUpdate,
  TRACKED_STATUSES,
  findTracking,
  getWatchedEpisodesForShow,
  deleteWatchedEpisode,
  deleteWatchedEpisodes,
  resolveShowTracking,
};
