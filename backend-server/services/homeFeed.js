const TvShowTracking = require('../models/tvShowTracking');
const MovieWatchlist = require('../models/moviewatchlist');
const { getTvSeason, getTvShow, getMovieMetaBatch } = require('../lib/tmdb');
const { autoPauseStaleTracks } = require('./tvTrackingMaintenance');
const { IN_PROGRESS } = require('./tvTrackingService');
const { getQueuedTvWatchlist } = require('./tvWatchlistService');
const { buildActivity } = require('./diaryActivity');
const { buildWeekRecap } = require('./weekRecap');
const { filmRuntimeMinutes } = require('./mediaMeta');

const AIRING_DAYS = 7;
const RETURNING_DAYS = 30;
const MAX_UP_NEXT = 200;
const MAX_RUNTIME_LOOKUPS = 10;
const MAX_SCHEDULED = 16;
// Of each kind, so a long list of paused shows can't hide a finished one that's coming back.
const MAX_RETURNING = 8;

// Pure date helpers on 'YYYY-MM-DD' strings.

function dayKey(date, timeZone) {
  return new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(date);
}

function addDays(key, n) {
  const [y, m, d] = key.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}

function inWindow(airDate, todayKey, days) {
  return typeof airDate === 'string' && airDate.length >= 10
    && airDate >= todayKey && airDate <= addDays(todayKey, days);
}

function agendaEpisode(track, ep, season, kind, seasonJson) {
  return {
    tvId: Number(track.tvId),
    title: track.tvTitle || track.tvName || 'Show',
    posterPath: track.tvPosterImage || track.tvPost || null,
    season: ep.season_number ?? season,
    episode: ep.episode_number,
    episodeName: ep.name || null,
    airDate: ep.air_date.slice(0, 10),
    // Only the first of a day's episodes is sent, so say how many land with it.
    dayCount: seasonJson.episodes.filter((e) => e.air_date === ep.air_date).length,
    kind,
  };
}

function upcomingFromSeason(track, seasonJson, todayKey, windowDays = AIRING_DAYS) {
  const season = track.nextSeason || 1;
  return (seasonJson?.episodes || [])
    .filter((ep) => inWindow(ep.air_date, todayKey, windowDays))
    .map((ep) => agendaEpisode(track, ep, season, 'airing', seasonJson));
}

function firstReturnFromSeason(track, seasonJson, todayKey, windowDays = RETURNING_DAYS) {
  const first = (seasonJson?.episodes || []).find((ep) => (ep.air_date || '').length >= 10);
  if (!first || !inWindow(first.air_date, todayKey, windowDays)) return null;
  return agendaEpisode(track, first, seasonJson.season_number, 'returning', seasonJson);
}

function nextAirDateFor(track, agenda) {
  const hit = agenda.find((e) => e.kind === 'airing'
    && String(e.tvId) === String(track.tvId)
    && e.season === track.nextSeason
    && e.episode === track.nextEpisode);
  return hit ? hit.airDate : null;
}

/** Air date of the track's next episode from its season list, so far-off episodes still show a date. */
function nextEpisodeAirDate(track, seasonJson) {
  if (!track.nextSeason || !track.nextEpisode) return null;
  const ep = (seasonJson?.episodes || []).find((e) => e.episode_number === track.nextEpisode);
  return ep && (ep.air_date || '').length >= 10 ? ep.air_date.slice(0, 10) : null;
}

/** Minutes for the track's next episode: the stored length, then its season list. Null when unknown. */
function nextEpisodeRuntime(track, seasonJson) {
  if (!track.nextEpisode) return null;
  if (track.nextEpisodeRuntime > 0) return track.nextEpisodeRuntime;
  const ep = (seasonJson?.episodes || []).find((e) => e.episode_number === track.nextEpisode);
  return ep?.runtime > 0 ? ep.runtime : null;
}

/** Minutes for a watchlist film: the saved row, then TMDB's cached detail. Null when unknown. */
function filmRuntime(row, metaMap) {
  return filmRuntimeMinutes(row) || metaMap.get(String(row.movieId))?.runtime || null;
}

/** Keep lengths found on the way, so shows further down the list have them next time. */
function saveRuntimes(items) {
  const ops = items
    .filter(({ track, nextRuntime }) => nextRuntime && nextRuntime !== track.nextEpisodeRuntime)
    .map(({ track, nextRuntime }) => ({
      updateOne: {
        // The next episode may have moved on since we read it.
        filter: { _id: track._id, nextSeason: track.nextSeason, nextEpisode: track.nextEpisode },
        update: { $set: { nextEpisodeRuntime: nextRuntime } },
        timestamps: false,
      },
    }));
  if (ops.length) TvShowTracking.bulkWrite(ops).catch((err) => console.error('[home] runtimes', err.message));
}

function mergeAgenda(airing, returning) {
  const airingIds = new Set(airing.map((e) => e.tvId));
  const seen = new Set();
  return [...airing, ...returning.filter((e) => !airingIds.has(e.tvId))]
    .filter((e) => {
      const k = `${e.tvId}-${e.airDate}`;
      if (seen.has(k)) return false;
      seen.add(k);
      return true;
    })
    .sort((a, b) => a.airDate.localeCompare(b.airDate));
}

async function returningFor(track, todayKey) {
  const base = (track.lastSeason || track.nextSeason || 1) + 1;
  const show = await getTvShow(track.tvId);
  for (const season of [base, base + 1]) {
    if (!show?.seasons?.some((s) => s.season_number === season)) continue;
    const hit = firstReturnFromSeason(track, await getTvSeason(track.tvId, season), todayKey);
    if (hit) return hit;
  }
  return null;
}

/** Everything the iOS Home tab shows, in one response. */
async function buildHomeFeed(userId, { timeZone }) {
  await autoPauseStaleTracks(userId);
  const todayKey = dayKey(new Date(), timeZone);

  const newestFirst = { lastWatchedAt: -1, updatedAt: -1 };
  const [watching, paused, pausedCount, finished, films, tv, recent, recap] = await Promise.all([
    TvShowTracking.find({
      userFrom: userId,
      status: { $in: ['watching', 'rewatching'] },
      ...IN_PROGRESS,
    }).sort(newestFirst).limit(MAX_UP_NEXT).lean(),
    TvShowTracking.find({ userFrom: userId, status: 'paused' }).sort(newestFirst).limit(MAX_SCHEDULED).lean(),
    TvShowTracking.countDocuments({ userFrom: userId, status: 'paused' }),
    TvShowTracking.find({ userFrom: userId, status: 'completed' }).sort(newestFirst).limit(MAX_RETURNING).lean(),
    MovieWatchlist.find({ userFrom: userId }).sort({ updatedAt: -1, createdAt: -1, _id: -1 }).lean(),
    getQueuedTvWatchlist(userId),
    buildActivity(userId, 10),
    buildWeekRecap(userId, { timeZone }).catch(() => null),
  ]);

  const scheduled = [...watching, ...paused].slice(0, MAX_SCHEDULED);
  const unknownFilms = films.filter((f) => !filmRuntimeMinutes(f)).map((f) => f.movieId);
  const [seasons, returning, filmMeta] = await Promise.all([
    Promise.all(scheduled.map((t) => getTvSeason(t.tvId, t.nextSeason || 1))),
    Promise.all([...paused.slice(0, MAX_RETURNING), ...finished].map((t) => returningFor(t, todayKey))),
    getMovieMetaBatch(unknownFilms, { maxFetches: 0 }).then((r) => r.map).catch(() => new Map()),
  ]);
  const airingLists = scheduled.map((t, i) => upcomingFromSeason(t, seasons[i], todayKey));
  const seasonByTrack = new Map(scheduled.map((t, i) => [t, seasons[i]]));

  const thisWeek = mergeAgenda(airingLists.flat(), returning.filter(Boolean));

  const upNext = watching.map((track) => ({
    track,
    nextAirDate: nextAirDateFor(track, thisWeek) || nextEpisodeAirDate(track, seasonByTrack.get(track)),
    nextRuntime: nextEpisodeRuntime(track, seasonByTrack.get(track)),
  }));
  saveRuntimes(upNext);
  // Look a few missing lengths up for next time; Home never waits for them.
  getMovieMetaBatch(unknownFilms, { maxFetches: MAX_RUNTIME_LOOKUPS }).catch(() => {});

  return {
    upNext,
    pausedCount,
    thisWeek,
    recent,
    recap,
    watchlist: { films: films.map((f) => ({ ...f, runtime: filmRuntime(f, filmMeta) })), tv },
  };
}

module.exports = {
  dayKey,
  addDays,
  upcomingFromSeason,
  firstReturnFromSeason,
  nextAirDateFor,
  nextEpisodeAirDate,
  nextEpisodeRuntime,
  filmRuntime,
  mergeAgenda,
  buildHomeFeed,
};
