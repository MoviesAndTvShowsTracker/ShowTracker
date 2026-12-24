const TvShowTracking = require('../models/tvShowTracking');
const { invalidateUserStats } = require('./statsCache');

const STALE_DAYS = 90;
const STALE_MS = STALE_DAYS * 24 * 60 * 60 * 1000;

function isCaughtUpWaiting(track) {
  const aired = track.airedEpisodeCount || 0;
  const total = track.totalEpisodes || 0;
  const watched = track.watchedEpisodeCount || 0;
  return aired > 0 && watched >= aired && total > aired;
}

function isFullyFinished(track) {
  const total = track.totalEpisodes || 0;
  return (
    track.status === 'completed' ||
    track.status === 'rewatching' ||
    (total > 0 && track.watchedEpisodeCount >= total)
  );
}

const DAY_MS = 24 * 60 * 60 * 1000;
const lastRunByUser = new Map();

/** True at most once a day per user (per server process); records the run when true. */
function maintenanceDue(userId, now = Date.now()) {
  const key = String(userId);
  const last = lastRunByUser.get(key);
  if (last != null && now - last < DAY_MS) return false;
  lastRunByUser.delete(key);
  lastRunByUser.set(key, now);
  if (lastRunByUser.size > 10000) lastRunByUser.delete(lastRunByUser.keys().next().value);
  return true;
}

/**
 * Not touched for months. An import counts as touching what you were watching when you left
 * TV Time (`keptAt`): its dates are old because the app closed, not because you stopped.
 */
function isStale(track, now = Date.now()) {
  const cutoff = now - STALE_MS;
  if (track.keptAt && new Date(track.keptAt) >= cutoff) return false;
  const last = track.lastWatchedAt || track.updatedAt;
  return Boolean(last) && new Date(last) < cutoff;
}

/** Move inactive shows to paused (stopped) unless caught up, finished, or mid-rewatch. Once a day per user. */
async function autoPauseStaleTracks(userId, { force = false } = {}) {
  if (!maintenanceDue(userId) && !force) return 0;
  const cutoff = new Date(Date.now() - STALE_MS);
  const stale = await TvShowTracking.find({
    userFrom: userId,
    status: 'watching',
    $or: [
      { lastWatchedAt: { $ne: null, $lt: cutoff } },
      { lastWatchedAt: null, updatedAt: { $lt: cutoff } },
    ],
  });

  let paused = 0;
  for (const track of stale) {
    if (!isStale(track) || isCaughtUpWaiting(track) || isFullyFinished(track)) continue;
    track.status = 'paused';
    await track.save();
    paused += 1;
  }
  if (paused) await invalidateUserStats(userId);
  return paused;
}

async function getLibraryCounts(userId) {
  const [watching, rewatching, paused, completed] = await Promise.all([
    TvShowTracking.countDocuments({ userFrom: userId, status: 'watching' }),
    TvShowTracking.countDocuments({ userFrom: userId, status: 'rewatching' }),
    TvShowTracking.countDocuments({ userFrom: userId, status: 'paused' }),
    TvShowTracking.countDocuments({ userFrom: userId, status: 'completed' }),
  ]);
  return { watching: watching + rewatching, paused, completed, rewatching };
}

function mapTabToStatus(tab) {
  if (tab === 'stopped') return 'paused';
  if (tab === 'finished') return 'completed';
  return 'watching';
}

module.exports = {
  maintenanceDue,
  STALE_DAYS,
  STALE_MS,
  isStale,
  isCaughtUpWaiting,
  isFullyFinished,
  autoPauseStaleTracks,
  getLibraryCounts,
  mapTabToStatus,
};
