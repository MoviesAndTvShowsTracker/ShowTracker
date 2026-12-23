/**
 * Rules for adding a TV Time export to a diary that may already have things in it.
 * What the user logged in Marquee always wins; the import only fills in what is missing.
 */
const { dateKeyInZone } = require('./statsCalendar');
const { statusPatch } = require('./tvCatalog');
const { STALE_MS, isStale } = require('./tvTrackingMaintenance');

const episodeKey = (e) => `${e.seasonNumber}-${e.episodeNumber}`;
const time = (date) => (date ? new Date(date).getTime() || 0 : 0);

/** Imported episodes the diary doesn't have yet. */
function episodesToAdd(existing, imported) {
  const seen = new Set(existing.map(episodeKey));
  return imported.filter((e) => !seen.has(episodeKey(e)) && seen.add(episodeKey(e)));
}

/** Episodes marked as seen before Marquee, on a day nobody remembered, that the export has a day for. */
function datesToFill(existing, imported) {
  const known = new Map(imported.filter((e) => e.watchedAt).map((e) => [episodeKey(e), e.watchedAt]));
  return existing
    .filter((e) => !e.watchedAt && known.has(episodeKey(e)))
    .map((e) => ({ _id: e._id, watchedAt: known.get(episodeKey(e)) }));
}

/**
 * Whether an import should count as activity on this show. Measured from the last day the export
 * covers, because every date in it is old by now. What you picked in Marquee yourself counts too.
 */
function stillWatching({ existing, imported, exportEnd, now = Date.now() }) {
  if (existing) return existing.status === 'watching' && !isStale(existing, now);
  return time(imported.lastWatchedAt) >= Math.min(exportEnd, now) - STALE_MS;
}

/** True when the diary already has this film on the same calendar day. */
function hasPlayThatDay(plays, watchedAt, timeZone) {
  const day = dateKeyInZone(watchedAt, timeZone);
  return plays.some((p) => p.watchedAt && dateKeyInZone(p.watchedAt, timeZone) === day);
}

/** A rewatch is the same one when it started at the same moment. */
function sameSession(sessions, startedAt) {
  return sessions.find((s) => time(s.startedAt) === time(startedAt));
}

function lastInOrder(episodes) {
  return [...episodes].sort((a, b) => a.seasonNumber - b.seasonNumber || a.episodeNumber - b.episodeNumber).pop();
}

/**
 * Fields to save on the show. `imported` is the row the export alone would give, `episodes`
 * everything seen (diary and import together), `truth` TMDB's facts (null when unreachable).
 */
function trackingToSave({ existing, imported, episodes, truth }) {
  const lastWatchedAt = time(existing?.lastWatchedAt) > time(imported.lastWatchedAt)
    ? existing.lastWatchedAt : imported.lastWatchedAt;
  const timesCompleted = Math.max(existing?.timesCompleted || 0, imported.timesCompleted || 0);
  // Nothing new to count: only a later date or another finish can matter.
  if (existing && existing.watchedEpisodeCount === episodes.length) return { lastWatchedAt, timesCompleted };

  const last = lastInOrder(episodes);
  const patch = {
    lastWatchedAt,
    timesCompleted,
    watchedEpisodeCount: episodes.length,
    lastSeason: last?.seasonNumber ?? null,
    lastEpisode: last?.episodeNumber ?? null,
  };
  // A rewatch in progress owns the next episode and the status.
  if (existing?.status === 'rewatching') return patch;

  const facts = truth || {
    totalEpisodes: imported.totalEpisodes,
    nextSeason: imported.nextSeason,
    nextEpisode: imported.nextEpisode,
    nextEpisodeName: imported.nextEpisodeName,
    nextEpisodeRuntime: null,
  };
  const status = statusPatch({
    tracking: existing || { status: 'watching' },
    facts,
    count: episodes.length,
    resolved: Boolean(truth),
  });
  Object.assign(patch, facts, status, {
    timesCompleted: Math.max(timesCompleted, status.timesCompleted || 0),
  });
  // Old episodes arriving isn't a reason to pick a stopped show back up.
  if (existing && ['paused', 'dropped'].includes(existing.status) && patch.status !== 'completed') {
    patch.status = existing.status;
  }
  return patch;
}

module.exports = { episodesToAdd, datesToFill, stillWatching, hasPlayThatDay, sameSession, lastInOrder, trackingToSave };
