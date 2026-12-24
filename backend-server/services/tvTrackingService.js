const TvShowTracking = require('../models/tvShowTracking');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const { normTvId, oldSpellings, TRACKED_STATUSES } = require('./tvWatchlistService');
const { resolveProgress, statusPatch } = require('./tvCatalog');

/** Shows on the go: episodes watched, or one you said you're starting. */
const IN_PROGRESS = { $or: [{ watchedEpisodeCount: { $gt: 0 } }, { startedAt: { $ne: null } }] };
const NEXT_FIELDS = ['nextSeason', 'nextEpisode', 'nextEpisodeName', 'nextEpisodeRuntime'];
const episodeKey = (ep) => `${Number(ep.seasonNumber)}-${Number(ep.episodeNumber)}`;

async function findTracking(userId, tvId) {
  const target = normTvId(tvId);
  if (!target) return null;
  const exact = await TvShowTracking.findOne({ userFrom: userId, tvId: target });
  if (exact) return exact;
  const old = await oldSpellings(TvShowTracking, userId, target);
  return old.length ? TvShowTracking.findOne({ userFrom: userId, tvId: { $in: old } }) : null;
}

function byEpisode(a, b) {
  return a.seasonNumber - b.seasonNumber || a.episodeNumber - b.episodeNumber;
}

async function getWatchedEpisodesForShow(userId, tvId) {
  const target = normTvId(tvId);
  if (!target) return [];
  let rows = await TvEpisodeWatch.find({ userFrom: userId, tvId: target }).lean();
  if (!rows.length) {
    const old = await oldSpellings(TvEpisodeWatch, userId, target);
    if (old.length) rows = await TvEpisodeWatch.find({ userFrom: userId, tvId: { $in: old } }).lean();
  }
  return rows.sort(byEpisode);
}

/** With `clientId`, only the log a phone made with that id: undoing must never remove an older one. */
async function deleteWatchedEpisodes(userId, tvId, episodes, clientId) {
  const gone = new Set(episodes.map(episodeKey));
  const ids = (await getWatchedEpisodesForShow(userId, tvId))
    .filter((row) => gone.has(episodeKey(row)) && (!clientId || row.clientId === String(clientId).toLowerCase()))
    .map((row) => row._id);
  if (ids.length) await TvEpisodeWatch.deleteMany({ _id: { $in: ids } });
}

const deleteWatchedEpisode = (userId, tvId, seasonNumber, episodeNumber, clientId) =>
  deleteWatchedEpisodes(userId, tvId, [{ seasonNumber, episodeNumber }], clientId);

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

/** Puts many episodes in the diary in one trip to the database. */
async function saveWatchedEpisodes(userId, tvId, episodes, options) {
  await TvEpisodeWatch.bulkWrite(episodes.map((ep) => ({
    updateOne: {
      filter: { userFrom: userId, tvId, seasonNumber: ep.seasonNumber, episodeNumber: ep.episodeNumber },
      update: batchEpisodeUpdate(userId, tvId, ep, options),
      upsert: true,
    },
  })), { ordered: false });
}

/**
 * Makes sure a show is being tracked before its counts are worked out. Only saves what the client
 * told us, and never the status: that is `syncTrackingCounts`' job, and a rewatch must stay one.
 */
async function trackShow(userId, tvId, { tvTitle, tvPosterImage, tvBackdropImage, totalEpisodes, airedEpisodeCount }) {
  const told = Object.entries({ tvTitle, tvPosterImage, tvBackdropImage, totalEpisodes, airedEpisodeCount }).filter(([, v]) => v);
  await TvShowTracking.updateOne(
    { userFrom: userId, tvId },
    { $set: Object.fromEntries(told), $setOnInsert: { status: 'watching' } },
    { upsert: true, setDefaultsOnInsert: true }
  );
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
  const said = Object.fromEntries(Object.entries(extra).filter(([key, v]) => v !== undefined && !(rewatching && NEXT_FIELDS.includes(key))));
  const facts = { ...said, ...truth };
  if (!truth && !rewatching) {
    // Without it the length is unknown: the old one belongs to the episode just watched.
    facts.nextEpisodeRuntime = null;
    const seen = watched.some((ep) => ep.seasonNumber === tracking.nextSeason && ep.episodeNumber === tracking.nextEpisode);
    if (!('nextSeason' in said) && seen) Object.assign(facts, { nextSeason: null, nextEpisode: null, nextEpisodeName: null });
  }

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
  saveWatchedEpisodes,
  trackShow,
  TRACKED_STATUSES,
  findTracking,
  getWatchedEpisodesForShow,
  deleteWatchedEpisode,
  deleteWatchedEpisodes,
  resolveShowTracking,
};
