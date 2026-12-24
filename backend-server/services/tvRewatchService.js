const TvShowTracking = require('../models/tvShowTracking');
const TvRewatchSession = require('../models/tvRewatchSession');
const TvRewatchEpisode = require('../models/tvRewatchEpisode');
const {
  findTracking,
  getWatchedEpisodesForShow,
  deleteWatchedEpisodes,
} = require('./tvTrackingService');
const { normTvId } = require('./tvWatchlistService');
const { resolveProgress } = require('./tvCatalog');

function episodeSort(a, b) {
  return a.seasonNumber - b.seasonNumber || a.episodeNumber - b.episodeNumber;
}

function episodeKey(seasonNumber, episodeNumber) {
  return `${seasonNumber}-${episodeNumber}`;
}

/** Full-show finishes only: first completion + completed sessions that covered the whole show. */
async function computeTimesCompleted(userId, tvId, tracking) {
  const id = String(tvId);
  const total =
    tracking?.totalEpisodes ||
    tracking?.airedEpisodeCount ||
    0;
  const firstDone =
    tracking?.status === 'completed' ||
    tracking?.status === 'rewatching' ||
    (total > 0 && (tracking?.watchedEpisodeCount || 0) >= total);

  const sessions = await TvRewatchSession.find({
    userFrom: userId,
    tvId: id,
    status: 'completed',
  })
    .select('watchedEpisodeCount totalEpisodes airedEpisodeCount')
    .lean();

  const fullRewatches = sessions.filter((s) => {
    const need = s.totalEpisodes || s.airedEpisodeCount || total || 0;
    return need > 0 && (s.watchedEpisodeCount || 0) >= need;
  }).length;

  if (!firstDone && fullRewatches === 0) return 0;
  return Math.max(1, (firstDone ? 1 : 0) + fullRewatches);
}

function toIso(value) {
  if (!value) return null;
  const d = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(d.getTime())) return null;
  return d.toISOString();
}

function pushPlayDate(playDates, key, value) {
  const iso = toIso(value);
  if (!iso) return;
  if (!playDates[key]) playDates[key] = [];
  playDates[key].push(iso);
}

/**
 * plays[S-E] = 1 if first-watched + count of rewatch episode marks.
 * playDates[S-E] = ISO timestamps for each play, oldest → newest.
 */
async function getEpisodePlayCounts(userId, tvId) {
  const id = String(tvId);
  const [canonical, rewatchRows] = await Promise.all([
    getWatchedEpisodesForShow(userId, id),
    TvRewatchEpisode.find({ userFrom: userId, tvId: id })
      .select('seasonNumber episodeNumber watchedAt')
      .lean(),
  ]);

  const plays = {};
  const playDates = {};
  for (const ep of canonical) {
    const key = episodeKey(ep.seasonNumber, ep.episodeNumber);
    plays[key] = 1;
    pushPlayDate(playDates, key, ep.watchedAt);
  }
  for (const ep of rewatchRows) {
    const key = episodeKey(ep.seasonNumber, ep.episodeNumber);
    plays[key] = (plays[key] || 0) + 1;
    pushPlayDate(playDates, key, ep.watchedAt);
  }

  for (const key of Object.keys(playDates)) {
    playDates[key].sort();
  }

  const rewatchPlayTotal = rewatchRows.length;
  return { plays, playDates, rewatchPlayTotal };
}

function sessionPayload(session, episodes = []) {
  if (!session) return null;
  const doc = session.toObject ? session.toObject() : session;
  return {
    ...doc,
    id: String(doc._id),
    _id: String(doc._id),
    episodeCount: episodes.length || doc.watchedEpisodeCount || 0,
    episodes,
  };
}

async function listSessions(userId, tvId) {
  return TvRewatchSession.find({ userFrom: userId, tvId: String(tvId) })
    .sort({ sessionNumber: -1 })
    .lean();
}

async function getActiveSession(userId, tvId) {
  return TvRewatchSession.findOne({
    userFrom: userId,
    tvId: String(tvId),
    status: 'active',
  });
}

async function getSessionEpisodes(userId, sessionId) {
  return TvRewatchEpisode.find({ userFrom: userId, sessionId })
    .sort({ seasonNumber: 1, episodeNumber: 1 })
    .lean();
}

async function nextSessionNumber(userId, tvId) {
  const last = await TvRewatchSession.findOne({ userFrom: userId, tvId: String(tvId) })
    .sort({ sessionNumber: -1 })
    .select('sessionNumber')
    .lean();
  return (last?.sessionNumber || 0) + 1;
}

/**
 * Start a rewatch for a completed show. Canonical episode rows are never cleared.
 */
async function startRewatch(userId, tvId, meta = {}) {
  const id = String(tvId);
  const tracking = await findTracking(userId, id);
  if (!tracking) {
    const err = new Error('Show not found in your library.');
    err.status = 404;
    throw err;
  }
  if (tracking.status === 'rewatching' && tracking.activeRewatchSessionId) {
    const existing = await TvRewatchSession.findById(tracking.activeRewatchSessionId);
    if (existing && existing.status === 'active') {
      const episodes = await getSessionEpisodes(userId, existing._id);
      return { tracking, session: sessionPayload(existing, episodes), resumed: true };
    }
  }
  if (tracking.status !== 'completed' && tracking.status !== 'rewatching') {
    const err = new Error('Finish the show once before starting a rewatch.');
    err.status = 400;
    throw err;
  }

  const active = await getActiveSession(userId, id);
  if (active) {
    const episodes = await getSessionEpisodes(userId, active._id);
    tracking.status = 'rewatching';
    tracking.activeRewatchSessionId = active._id;
    await tracking.save();
    return { tracking, session: sessionPayload(active, episodes), resumed: true };
  }

  const sessionNumber = await nextSessionNumber(userId, id);
  const session = await TvRewatchSession.create({
    userFrom: userId,
    tvId: id,
    sessionNumber,
    status: 'active',
    startedAt: new Date(),
    totalEpisodes: meta.totalEpisodes ?? tracking.totalEpisodes ?? 0,
    airedEpisodeCount: meta.airedEpisodeCount ?? tracking.airedEpisodeCount ?? 0,
    nextSeason: meta.nextSeason ?? 1,
    nextEpisode: meta.nextEpisode ?? 1,
    nextEpisodeName: meta.nextEpisodeName || null,
    watchedEpisodeCount: 0,
  });

  if (!tracking.timesCompleted || tracking.timesCompleted < 1) {
    tracking.timesCompleted = 1;
  }
  tracking.status = 'rewatching';
  tracking.activeRewatchSessionId = session._id;
  // Up Next for Lobby comes from session next — mirror onto tracking for continue rails.
  tracking.nextSeason = session.nextSeason;
  tracking.nextEpisode = session.nextEpisode;
  tracking.nextEpisodeName = session.nextEpisodeName;
  tracking.nextEpisodeRuntime = null;
  await tracking.save();

  return { tracking, session: sessionPayload(session, []), resumed: false };
}

async function syncSessionProgress(userId, session, extra = {}) {
  const episodes = await getSessionEpisodes(userId, session._id);
  const last = episodes[episodes.length - 1];
  const count = episodes.length;
  const aired =
    extra.airedEpisodeCount ?? session.airedEpisodeCount ?? session.totalEpisodes ?? 0;
  const total = extra.totalEpisodes ?? session.totalEpisodes ?? 0;

  session.watchedEpisodeCount = count;
  if (extra.airedEpisodeCount != null) session.airedEpisodeCount = extra.airedEpisodeCount;
  if (extra.totalEpisodes != null) session.totalEpisodes = extra.totalEpisodes;
  if (last) {
    session.lastSeason = last.seasonNumber;
    session.lastEpisode = last.episodeNumber;
    session.lastWatchedAt = last.watchedAt || new Date();
  }

  const progressTotal = aired || total;
  const done = progressTotal > 0 && count >= progressTotal;

  // TMDB's catalog says what's next, as it does the first time round. Then the client, then what we had.
  const truth = done ? { nextSeason: null, nextEpisode: null, nextEpisodeName: null }
    : await resolveProgress(session.tvId, last ? { season: last.seasonNumber, episode: last.episodeNumber } : null);
  const next = truth || (extra.nextSeason !== undefined ? extra : session);
  session.nextSeason = next.nextSeason;
  session.nextEpisode = next.nextEpisode;
  session.nextEpisodeName = next.nextEpisodeName;

  if (done && session.status === 'active') {
    session.status = 'completed';
    session.completedAt = new Date();
  }

  await session.save();
  return { session, episodes, done };
}

async function mirrorSessionOntoTracking(tracking, session) {
  tracking.status = session.status === 'active' ? 'rewatching' : 'completed';
  tracking.activeRewatchSessionId =
    session.status === 'active' ? session._id : null;
  tracking.nextSeason = session.nextSeason;
  tracking.nextEpisode = session.nextEpisode;
  tracking.nextEpisodeName = session.nextEpisodeName;
  tracking.nextEpisodeRuntime = null;
  if (session.lastWatchedAt) tracking.lastWatchedAt = session.lastWatchedAt;
  if (session.status === 'completed' || session.status === 'active') {
    tracking.timesCompleted = await computeTimesCompleted(
      tracking.userFrom,
      tracking.tvId,
      tracking
    );
  }
  await tracking.save();
  return tracking;
}

/**
 * Casual rewatch play(s) without entering structured rewatching / Up Next mode.
 * Each call creates a completed mini-session so the same episode can be logged again later.
 */
async function logEpisodeRewatches(userId, tvId, episodeList, meta = {}) {
  const id = String(tvId);
  const tracking = await findTracking(userId, id);
  if (!tracking) {
    const err = new Error('Show not found in your library.');
    err.status = 404;
    throw err;
  }

  const list = (Array.isArray(episodeList) ? episodeList : [episodeList]).filter(
    (ep) => ep && Number.isFinite(ep.seasonNumber) && Number.isFinite(ep.episodeNumber)
  );
  if (!list.length) {
    const err = new Error('No episodes provided');
    err.status = 400;
    throw err;
  }

  // Structured active run: mark into that session instead.
  if (tracking.status === 'rewatching' && tracking.activeRewatchSessionId) {
    return markEpisodes(userId, id, list, meta);
  }

  const now = new Date();
  const sessionNumber = await nextSessionNumber(userId, id);
  const totalEpisodes = meta.totalEpisodes ?? tracking.totalEpisodes ?? 0;
  const session = await TvRewatchSession.create({
    userFrom: userId,
    tvId: id,
    sessionNumber,
    status: 'completed',
    startedAt: now,
    completedAt: now,
    watchedEpisodeCount: list.length,
    totalEpisodes,
    airedEpisodeCount: meta.airedEpisodeCount ?? tracking.airedEpisodeCount ?? totalEpisodes,
    nextSeason: null,
    nextEpisode: null,
    nextEpisodeName: null,
    lastSeason: list[list.length - 1].seasonNumber,
    lastEpisode: list[list.length - 1].episodeNumber,
    lastWatchedAt: now,
  });

  await TvRewatchEpisode.insertMany(
    list.map((ep) => ({
      userFrom: userId,
      tvId: id,
      sessionId: session._id,
      seasonNumber: ep.seasonNumber,
      episodeNumber: ep.episodeNumber,
      tmdbEpisodeId: ep.tmdbEpisodeId || '',
      episodeName: ep.episodeName || '',
      runtimeMinutes: ep.runtimeMinutes || 0,
      watchedAt: now,
    })),
    { ordered: false }
  ).catch((err) => {
    if (err.code !== 11000) throw err;
  });

  // Do not flip status to rewatching — casual plays only.
  if (tracking.status === 'completed' || (tracking.watchedEpisodeCount || 0) > 0) {
    tracking.lastWatchedAt = now;
  }
  tracking.timesCompleted = await computeTimesCompleted(userId, id, tracking);
  await tracking.save();

  const { plays, playDates, rewatchPlayTotal } = await getEpisodePlayCounts(userId, id);
  return {
    tracking,
    session: sessionPayload(session, list),
    playCounts: plays,
    playDates,
    rewatchPlayTotal,
    completed: false,
  };
}

/** Deletes one rewatched episode. Returns the show's tracking. */
async function removeRewatch(userId, tracking, row) {
  if (tracking && tracking.activeRewatchSessionId && String(tracking.activeRewatchSessionId) === String(row.sessionId)) {
    return (await unmarkEpisodes(userId, row.tvId, [row])).tracking;
  }
  await TvRewatchEpisode.deleteOne({ _id: row._id, userFrom: userId });
  const left = await TvRewatchEpisode.countDocuments({ sessionId: row.sessionId });
  if (left === 0) {
    await TvRewatchSession.deleteOne({
      _id: row.sessionId,
      userFrom: userId,
      status: { $in: ['completed', 'cancelled'] },
    });
  } else {
    await TvRewatchSession.updateOne({ _id: row.sessionId }, { $set: { watchedEpisodeCount: left } });
  }
  if (tracking) {
    tracking.timesCompleted = await computeTimesCompleted(userId, row.tvId, tracking);
    await tracking.save();
  }
  return tracking;
}

/** Deletes the first watch of some episodes. If they were as far as you'd got, the earliest of them is up next again. */
async function removeFirstWatch(userId, tvId, tracking, episodes) {
  const gone = [].concat(episodes).sort(episodeSort);
  if (!gone.length) return tracking;
  await deleteWatchedEpisodes(userId, tvId, gone);
  // During a rewatch these numbers belong to the rewatch.
  if (!tracking || tracking.status === 'rewatching') return tracking;
  const remaining = await getWatchedEpisodesForShow(userId, tvId);
  tracking.watchedEpisodeCount = remaining.length;
  // A finished show has nothing next, so there a gap in the middle is what's left to watch.
  const next = gone.find((ep) => !tracking.nextSeason || remaining.every((r) => episodeSort(r, ep) < 0));
  if (next) {
    tracking.nextSeason = next.seasonNumber;
    tracking.nextEpisode = next.episodeNumber;
    tracking.nextEpisodeName = next.episodeName || null;
    tracking.nextEpisodeRuntime = next.runtimeMinutes || null;
  }
  if (remaining.length === 0) {
    tracking.status = 'watching';
    tracking.timesCompleted = 0;
  } else {
    const total = tracking.totalEpisodes || 0;
    if (total > 0 && remaining.length < total && tracking.status === 'completed') {
      tracking.status = 'watching';
    }
    tracking.timesCompleted = await computeTimesCompleted(userId, tvId, tracking);
  }
  await tracking.save();
  return tracking;
}

/**
 * Undo one play of each episode: latest rewatch mark first, then canonical first-watch.
 * Never deletes other shows' data; never clears whole diary.
 */
async function undoEpisodePlays(userId, tvId, episodeList, meta = {}) {
  const id = String(tvId);
  const list = [].concat(episodeList);
  const tracking = await findTracking(userId, id);
  if (!tracking) {
    const err = new Error('Show not found in your library.');
    err.status = 404;
    throw err;
  }

  // Active structured rewatch: unmark inside that session only.
  if (tracking.status === 'rewatching' && tracking.activeRewatchSessionId) {
    return unmarkEpisodes(userId, id, list, meta);
  }

  const latest = new Map();
  for (const row of await TvRewatchEpisode.find({ userFrom: userId, tvId: id }).sort({ watchedAt: -1, createdAt: -1 }).lean()) {
    const key = episodeKey(row.seasonNumber, row.episodeNumber);
    if (!latest.has(key)) latest.set(key, row);
  }
  const rewatchOf = (ep) => latest.get(episodeKey(ep.seasonNumber, ep.episodeNumber));
  const again = list.map(rewatchOf).filter(Boolean);
  // One at a time: they may share a session, which goes with its last episode.
  for (const row of again) await removeRewatch(userId, tracking, row);
  await removeFirstWatch(userId, id, tracking, list.filter((ep) => !rewatchOf(ep)));

  const { plays, playDates, rewatchPlayTotal } = await getEpisodePlayCounts(userId, id);
  return {
    tracking,
    playCounts: plays,
    playDates,
    rewatchPlayTotal,
    removedRewatch: again.length > 0,
  };
}

async function markEpisodes(userId, tvId, episodeList, meta = {}) {
  const id = String(tvId);
  const tracking = await findTracking(userId, id);
  if (!tracking || tracking.status !== 'rewatching' || !tracking.activeRewatchSessionId) {
    const err = new Error('No active rewatch for this show.');
    err.status = 400;
    throw err;
  }
  const session = await TvRewatchSession.findOne({
    _id: tracking.activeRewatchSessionId,
    userFrom: userId,
    status: 'active',
  });
  if (!session) {
    const err = new Error('No active rewatch for this show.');
    err.status = 400;
    throw err;
  }

  const list = Array.isArray(episodeList) ? episodeList : [episodeList];
  if (!list.length) {
    const err = new Error('No episodes provided');
    err.status = 400;
    throw err;
  }

  await TvRewatchEpisode.bulkWrite(list.map((ep) => ({
    updateOne: {
      filter: { userFrom: userId, sessionId: session._id, seasonNumber: ep.seasonNumber, episodeNumber: ep.episodeNumber },
      update: {
        $set: { tvId: id, tmdbEpisodeId: ep.tmdbEpisodeId, episodeName: ep.episodeName, runtimeMinutes: ep.runtimeMinutes || 0 },
        $setOnInsert: { watchedAt: new Date() },
      },
      upsert: true,
    },
  })), { ordered: false });

  const { session: synced, episodes, done } = await syncSessionProgress(userId, session, {
    totalEpisodes: meta.totalEpisodes,
    airedEpisodeCount: meta.airedEpisodeCount,
    nextSeason: meta.nextSeason,
    nextEpisode: meta.nextEpisode,
    nextEpisodeName: meta.nextEpisodeName,
  });
  await mirrorSessionOntoTracking(tracking, synced);

  return {
    tracking,
    session: sessionPayload(synced, episodes),
    episodes,
    completed: done,
  };
}

async function unmarkEpisodes(userId, tvId, episodeList, meta = {}) {
  const id = String(tvId);
  const tracking = await findTracking(userId, id);
  if (!tracking || !tracking.activeRewatchSessionId) {
    const err = new Error('No active rewatch for this show.');
    err.status = 400;
    throw err;
  }
  const session = await TvRewatchSession.findOne({
    _id: tracking.activeRewatchSessionId,
    userFrom: userId,
    status: 'active',
  });
  if (!session) {
    const err = new Error('No active rewatch for this show.');
    err.status = 400;
    throw err;
  }

  const list = Array.isArray(episodeList) ? episodeList : [episodeList];
  if (list.length) await TvRewatchEpisode.deleteMany({
    userFrom: userId,
    sessionId: session._id,
    $or: list.map(({ seasonNumber, episodeNumber }) => ({ seasonNumber, episodeNumber })),
  });

  const { session: synced, episodes } = await syncSessionProgress(userId, session, {
    totalEpisodes: meta.totalEpisodes,
    airedEpisodeCount: meta.airedEpisodeCount,
    nextSeason: meta.nextSeason,
    nextEpisode: meta.nextEpisode,
    nextEpisodeName: meta.nextEpisodeName,
  });
  await mirrorSessionOntoTracking(tracking, synced);

  return {
    tracking,
    session: sessionPayload(synced, episodes),
    episodes,
    completed: false,
  };
}

/**
 * Cancel active rewatch. Deletes session episode marks; canonical history stays.
 */
async function cancelRewatch(userId, tvId) {
  const id = String(tvId);
  const tracking = await findTracking(userId, id);
  if (!tracking) {
    const err = new Error('Show not found in your library.');
    err.status = 404;
    throw err;
  }

  const session =
    (tracking.activeRewatchSessionId &&
      (await TvRewatchSession.findOne({
        _id: tracking.activeRewatchSessionId,
        userFrom: userId,
      }))) ||
    (await getActiveSession(userId, id));

  if (session && session.status === 'active') {
    await TvRewatchEpisode.deleteMany({ userFrom: userId, sessionId: session._id });
    session.status = 'cancelled';
    session.cancelledAt = new Date();
    session.watchedEpisodeCount = 0;
    session.nextSeason = null;
    session.nextEpisode = null;
    session.nextEpisodeName = null;
    await session.save();
  }

  tracking.status = 'completed';
  tracking.activeRewatchSessionId = null;
  tracking.nextSeason = null;
  tracking.nextEpisode = null;
  tracking.nextEpisodeName = null;
  tracking.nextEpisodeRuntime = null;
  if (!tracking.timesCompleted || tracking.timesCompleted < 1) {
    tracking.timesCompleted = 1;
  }
  await tracking.save();

  return { tracking, session: session ? sessionPayload(session, []) : null };
}

async function getRewatchState(userId, tvId) {
  const id = String(tvId);
  const tracking = await findTracking(userId, id);
  const sessions = await listSessions(userId, id);
  const active = sessions.find((s) => s.status === 'active') || null;
  let episodes = [];
  if (active) {
    episodes = await getSessionEpisodes(userId, active._id);
  }
  const { plays, playDates, rewatchPlayTotal } = await getEpisodePlayCounts(userId, id);
  const timesCompleted = tracking
    ? await computeTimesCompleted(userId, id, tracking)
    : 0;
  const fullRewatchSessions = sessions.filter((s) => {
    if (s.status !== 'completed') return false;
    const need = s.totalEpisodes || s.airedEpisodeCount || tracking?.totalEpisodes || 0;
    return need > 0 && (s.watchedEpisodeCount || 0) >= need;
  }).length;
  return {
    tracking,
    activeSession: active ? sessionPayload(active, episodes) : null,
    sessions,
    timesCompleted,
    completedRewatches: fullRewatchSessions,
    playCounts: plays,
    playDates,
    rewatchPlayTotal,
  };
}

/** Safe: only rewrites timesCompleted on tracking docs. Never deletes watches. */
async function repairTimesCompletedForUser(userId) {
  const tracks = await TvShowTracking.find({ userFrom: userId });
  let updated = 0;
  for (const tracking of tracks) {
    const next = await computeTimesCompleted(userId, tracking.tvId, tracking);
    if ((tracking.timesCompleted || 0) !== next) {
      tracking.timesCompleted = next;
      await tracking.save();
      updated += 1;
    }
  }
  return { scanned: tracks.length, updated };
}

/** Recent rewatch episode activity for diary. */
async function recentRewatchActivity(userId, limit = 60, watchedAt = { $ne: null }) {
  const rows = await TvRewatchEpisode.find({ userFrom: userId, watchedAt })
    .sort({ watchedAt: -1, updatedAt: -1 })
    .limit(limit)
    .lean();
  return rows;
}

module.exports = {
  episodeSort,
  sessionPayload,
  listSessions,
  getActiveSession,
  getSessionEpisodes,
  startRewatch,
  markEpisodes,
  unmarkEpisodes,
  cancelRewatch,
  getRewatchState,
  recentRewatchActivity,
  syncSessionProgress,
  getWatchedEpisodesForShow,
  getEpisodePlayCounts,
  computeTimesCompleted,
  logEpisodeRewatches,
  removeRewatch,
  removeFirstWatch,
  undoEpisodePlays,
  repairTimesCompletedForUser,
  normTvId,
};
