/**
 * Rules for adding another app's history to a diary that may already have things in it.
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

/** Imported episode ratings for episodes the diary has without one. */
function ratingsToFill(existing, imported) {
  const known = new Map(imported.filter((e) => e.rating).map((e) => [episodeKey(e), e.rating]));
  return existing
    .filter((e) => !e.rating && known.has(episodeKey(e)))
    .map((e) => ({ _id: e._id, rating: known.get(episodeKey(e)) }));
}

/**
 * What a film's imported plays change. A play the diary has that day only gains a missing rating or
 * note, one with no day gains the day, and one with no day is only added to a film never logged.
 */
function filmChanges(existing, imported, timeZone) {
  const plays = existing.map((p) => ({ ...p }));
  const fills = new Map();
  const create = [];
  const fill = (play, fields) => {
    const missing = Object.fromEntries(Object.entries(fields).filter(([k, v]) => v && !play[k]));
    if (!Object.keys(missing).length) return;
    Object.assign(play, missing);
    if (play._id) fills.set(String(play._id), { ...fills.get(String(play._id)), ...missing });
  };
  const dated = imported.filter((p) => p.watchedAt).sort((a, b) => a.watchedAt - b.watchedAt);
  for (const { watchedAt, rating, note } of dated) {
    const play = plays.find((p) => hasPlayThatDay([p], watchedAt, timeZone)) || plays.find((p) => !p.watchedAt);
    if (play) fill(play, { watchedAt, rating, note });
    else plays.push(create[create.push({ watchedAt, rating, note }) - 1]);
  }
  for (const { rating, note, addedAt } of imported.filter((p) => !p.watchedAt)) {
    if (!plays.length) plays.push(create[create.push({ watchedAt: null, rating, note, addedAt }) - 1]);
    else {
      const latest = plays.reduce((a, b) => (time(b.watchedAt) > time(a.watchedAt) ? b : a));
      if (!plays.some((p) => p.rating)) fill(latest, { rating });
      if (!plays.some((p) => p.note)) fill(latest, { note });
    }
  }
  return { create, fills: [...fills].map(([_id, set]) => ({ _id, set })) };
}

/**
 * Whether an import should count as activity on this show. Measured from the last day the export
 * covers, because every date in it is old by now. What you picked in Marquee yourself counts too.
 */
function stillWatching({ existing, imported, exportEnd, now = Date.now() }) {
  if (existing) return existing.status === 'watching' && !isStale(existing, now);
  if (!imported.lastWatchedAt) return false;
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

module.exports = { episodesToAdd, datesToFill, ratingsToFill, filmChanges, stillWatching, sameSession, lastInOrder, trackingToSave };
