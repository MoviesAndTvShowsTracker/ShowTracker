const tvwatchlist = require('../models/tvwatchlist');
const TvShowTracking = require('../models/tvShowTracking');

const TRACKED_STATUSES = ['watching', 'paused', 'completed', 'rewatching'];

function normTvId(id) {
  return String(id ?? '').trim();
}

/**
 * Old rows may have a show's id saved with stray spaces. Finds those spellings from the index
 * alone: reading every row to compare them would read someone's whole diary.
 */
async function oldSpellings(model, userId, target) {
  return (await model.distinct('tvId', { userFrom: userId })).filter((id) => id !== target && normTvId(id) === target);
}

/** Remove watchlist row(s) for a show, however its id was saved. */
async function clearWatchlistForShow(userId, tvId) {
  const target = normTvId(tvId);
  if (!target) return;

  const exact = await tvwatchlist.deleteMany({ userFrom: userId, tvId: target });
  if (exact.deletedCount) return;
  const old = await oldSpellings(tvwatchlist, userId, target);
  if (old.length) await tvwatchlist.deleteMany({ userFrom: userId, tvId: { $in: old } });
}

/** tvIds for shows already in Watching / Stopped / Finished (not watchlist). */
async function getInLibraryTvIds(userId) {
  const tracked = await TvShowTracking.distinct('tvId', { userFrom: userId, status: { $in: TRACKED_STATUSES } });
  return [...new Set(tracked.map(normTvId).filter(Boolean))];
}

/** Watchlist = queued only. Purges rows that belong in the TV library. */
async function getQueuedTvWatchlist(userId) {
  const [watchlist, inLibrary] = await Promise.all([
    tvwatchlist.find({ userFrom: userId }).sort({ updatedAt: -1, createdAt: -1, _id: -1 }).lean(),
    getInLibraryTvIds(userId),
  ]);

  const inLibrarySet = new Set(inLibrary);
  const kept = [];
  const staleIds = [];

  for (const row of watchlist) {
    if (inLibrarySet.has(normTvId(row.tvId))) {
      staleIds.push(row._id);
    } else {
      kept.push(row);
    }
  }

  if (staleIds.length) {
    await tvwatchlist.deleteMany({ _id: { $in: staleIds } });
  }

  return kept;
}

module.exports = {
  TRACKED_STATUSES,
  normTvId,
  oldSpellings,
  clearWatchlistForShow,
  getInLibraryTvIds,
  getQueuedTvWatchlist,
};
