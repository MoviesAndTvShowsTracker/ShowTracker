const fs = require('fs');
const path = require('path');
const Watch = require('../models/watch');
const Favorite = require('../models/favorite');
const Watchlist = require('../models/moviewatchlist');
const FavoriteTv = require('../models/favoritefortv');
const TvWatchlist = require('../models/tvwatchlist');
const TvWatch = require('../models/tvwatch');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const TvShowTracking = require('../models/tvShowTracking');
const TvRewatchSession = require('../models/tvRewatchSession');
const TvRewatchEpisode = require('../models/tvRewatchEpisode');
const {
  loadGdprData,
  TmdbMapper,
  buildEpisodeDocs,
  buildTrackingDoc,
  clusterRewatchSessions,
  buildRewatchEpisodeDocs,
} = require('../scripts/tvtime-lib');
const { resolveProgress } = require('./tvCatalog');
const { syncRewatchFlags } = require('./filmWatchService');
const { autoPauseStaleTracks } = require('./tvTrackingMaintenance');
const { episodesToAdd, datesToFill, stillWatching, hasPlayThatDay, sameSession, lastInOrder, trackingToSave } = require('./tvtimeMerge');

const REQUIRED_FILES = [
  'tracking-prod-records-v2.csv',
  'tracking-prod-records.csv',
  'user_tv_show_data.csv',
];

function validateGdprFolder(dataDir) {
  const missing = REQUIRED_FILES.filter((f) => !fs.existsSync(path.join(dataDir, f)));
  if (missing.length) {
    throw new Error(
      `This doesn't look like a TV Time export. Missing: ${missing.join(', ')}. Upload the full GDPR zip.`
    );
  }
}

async function clearUserData(userId) {
  await Promise.all([
    TvRewatchEpisode.deleteMany({ userFrom: userId }),
    TvRewatchSession.deleteMany({ userFrom: userId }),
    TvEpisodeWatch.deleteMany({ userFrom: userId }),
    TvShowTracking.deleteMany({ userFrom: userId }),
    Watch.deleteMany({ userFrom: userId }),
    Favorite.deleteMany({ userFrom: userId }),
    Watchlist.deleteMany({ userFrom: userId }),
    FavoriteTv.deleteMany({ userFrom: userId }),
    TvWatch.deleteMany({ userFrom: userId }),
    TvWatchlist.deleteMany({ userFrom: userId }),
  ]);
}

function moviePayload(userId, mapped, extra = {}) {
  return {
    userFrom: userId,
    movieId: mapped.tmdbId,
    movieTitle: mapped.title,
    movieImage: mapped.backdrop_path || '',
    moviePosterImage: mapped.poster_path || '',
    movieRuntime: mapped.runtime != null ? String(mapped.runtime) : '',
    ...extra,
  };
}

function tvPayload(userId, mapped, extra = {}) {
  return {
    userFrom: userId,
    tvId: mapped.tmdbId,
    tvTitle: mapped.name,
    tvImage: mapped.backdrop_path || '',
    tvPosterImage: mapped.poster_path || '',
    tvRuntime: [],
    ...extra,
  };
}

/** Two copies of one row can only meet if two imports overlap; the first one stands. */
async function insertMissing(Model, docs) {
  if (!docs.length) return;
  await Model.insertMany(docs, { ordered: false }).catch((err) => {
    if (err.code !== 11000) throw err;
  });
}

/**
 * Adds a TV Time export to the diary. What is already there is never changed or removed,
 * so the same import can run twice, or again after stopping half way. `replace` empties the
 * diary first.
 */
async function runTvTimeImport({
  userId,
  dataDir,
  apiKey,
  cachePath,
  replace = true,
  dryRun = false,
  timeZone = 'UTC',
  onProgress = () => {},
}) {
  validateGdprFolder(dataDir);

  onProgress('parsing');
  const gdpr = loadGdprData(dataDir);
  const mapper = new TmdbMapper(apiKey, cachePath);

  const report = {
    generatedAt: new Date().toISOString(),
    dryRun,
    replace,
    userId: String(userId),
    parsed: gdpr.stats,
    tv: {
      mapped: 0,
      unmapped: [],
      episodesImported: 0,
      shows: 0,
      favorites: 0,
      watchlist: 0,
      rewatchPlays: 0,
      rewatchSessions: 0,
      rewatchEpisodesImported: 0,
    },
    movies: {
      watchedMapped: 0,
      watchedUnmapped: [],
      favoritesMapped: 0,
      favoritesUnmapped: [],
      towatchMapped: 0,
      towatchUnmapped: [],
    },
  };

  const episodesByTvdb = new Map();
  for (const ep of gdpr.tvEpisodes) {
    if (!ep.tvdbId) continue;
    if (!episodesByTvdb.has(ep.tvdbId)) episodesByTvdb.set(ep.tvdbId, []);
    episodesByTvdb.get(ep.tvdbId).push(ep);
  }

  const rewatchesByTvdb = new Map();
  for (const play of gdpr.tvRewatchPlays || []) {
    if (!play.tvdbId) continue;
    if (!rewatchesByTvdb.has(play.tvdbId)) rewatchesByTvdb.set(play.tvdbId, []);
    rewatchesByTvdb.get(play.tvdbId).push(play);
  }

  const uniqueTvdbIds = new Set([
    ...episodesByTvdb.keys(),
    ...rewatchesByTvdb.keys(),
    ...gdpr.tvFavorites.map((s) => s.tvdbId),
    ...gdpr.tvWatchlist.map((s) => s.tvdbId),
  ]);

  const filmLists = [gdpr.moviesWatched, gdpr.moviesTowatch, gdpr.movieFavorites];
  const tvdbIdsToWrite = new Set([...episodesByTvdb.keys(), ...rewatchesByTvdb.keys()]);
  const found = new Set();
  const total = uniqueTvdbIds.size + filmLists.flat().length + tvdbIdsToWrite.size + gdpr.moviesWatched.length;
  let done = 0;
  const step = (phase, titleKey) => {
    done += 1;
    if (titleKey) found.add(titleKey);
    onProgress(phase, { done, total, titles: found.size });
  };

  const tvMapped = new Map();
  for (const tvdbId of uniqueTvdbIds) {
    const sampleEp =
      episodesByTvdb.get(tvdbId)?.[0] || rewatchesByTvdb.get(tvdbId)?.[0] || null;
    if (sampleEp?.forcedMapping?.tmdbId) {
      let mapped = { ...sampleEp.forcedMapping };
      // Fill art from TMDB when possible.
      try {
        const detail = await mapper.fetch(`/tv/${mapped.tmdbId}`);
        mapped = {
          ...mapped,
          name: detail.name || mapped.name,
          poster_path: detail.poster_path || mapped.poster_path || '',
          backdrop_path: detail.backdrop_path || mapped.backdrop_path || '',
        };
      } catch {
        /* keep forced mapping */
      }
      tvMapped.set(tvdbId, mapped);
      report.tv.mapped += 1;
      step('mapping_tv', `tv${mapped.tmdbId}`);
      continue;
    }

    const sample =
      gdpr.tvShowMeta.get(tvdbId)?.name ||
      sampleEp?.seriesName ||
      gdpr.tvFavorites.find((s) => s.tvdbId === tvdbId)?.name ||
      gdpr.tvWatchlist.find((s) => s.tvdbId === tvdbId)?.name ||
      '';

    // Anthology parents may still appear on favorites/watchlist under the raw id.
    const rawId = String(tvdbId).split(':')[0];
    const mapped = await mapper.mapTvdbToTmdb(rawId === String(tvdbId) ? tvdbId : rawId, sample);
    if (mapped) {
      tvMapped.set(tvdbId, mapped);
      report.tv.mapped += 1;
    } else {
      report.tv.unmapped.push({ tvdbId, name: sample });
    }
    step('mapping_tv', mapped && `tv${mapped.tmdbId}`);
  }

  const watchedMapped = new Map();
  for (const movie of gdpr.moviesWatched) {
    const mapped = await mapper.mapMovie(movie.uuid, movie.name, movie.year);
    if (mapped) watchedMapped.set(movie.uuid, mapped);
    else report.movies.watchedUnmapped.push({ uuid: movie.uuid, name: movie.name, year: movie.year });
    step('mapping_movies', mapped && `movie${mapped.tmdbId}`);
  }
  report.movies.watchedMapped = watchedMapped.size;

  const towatchMapped = new Map();
  for (const movie of gdpr.moviesTowatch) {
    const mapped = await mapper.mapMovie(movie.uuid, movie.name, movie.year);
    if (mapped) towatchMapped.set(movie.uuid, mapped);
    else report.movies.towatchUnmapped.push({ uuid: movie.uuid, name: movie.name, year: movie.year });
    step('mapping_movies', mapped && `movie${mapped.tmdbId}`);
  }
  report.movies.towatchMapped = towatchMapped.size;

  const favoriteMoviesMapped = new Map();
  for (const movie of gdpr.movieFavorites) {
    const mapped = await mapper.mapMovie(movie.uuid, movie.name, movie.year);
    if (mapped) favoriteMoviesMapped.set(movie.uuid, { mapped, favoritedAt: movie.favoritedAt });
    else report.movies.favoritesUnmapped.push({ uuid: movie.uuid, name: movie.name, year: movie.year });
    step('mapping_movies', mapped && `movie${mapped.tmdbId}`);
  }
  report.movies.favoritesMapped = favoriteMoviesMapped.size;

  mapper.saveCache();

  if (dryRun) {
    report.tv.episodesImported = gdpr.tvEpisodes.length;
    report.tv.shows = episodesByTvdb.size;
    report.tv.rewatchPlays = (gdpr.tvRewatchPlays || []).length;
    let drySessions = 0;
    for (const plays of rewatchesByTvdb.values()) {
      drySessions += clusterRewatchSessions(plays).length;
    }
    report.tv.rewatchSessions = drySessions;
    report.tv.favorites = gdpr.tvFavorites.filter((s) => tvMapped.has(s.tvdbId)).length;
    report.tv.watchlist = gdpr.tvWatchlist.filter((s) => tvMapped.has(s.tvdbId)).length;
    return report;
  }

  if (replace) {
    onProgress('clearing');
    await clearUserData(userId);
  }

  const mine = { userFrom: userId };
  const exportEnd = [...gdpr.tvEpisodes, ...(gdpr.tvRewatchPlays || [])]
    .reduce((latest, e) => Math.max(latest, new Date(e.watchedAt).getTime() || 0), 0);
  let minutes = 0;
  let earliest = Infinity;
  const count = (docs) => {
    for (const doc of docs) {
      minutes += Number(doc.runtimeMinutes ?? doc.movieRuntime) || 0;
      earliest = Math.min(earliest, new Date(doc.watchedAt).getTime() || Infinity);
    }
  };

  for (const tvdbId of tvdbIdsToWrite) {
    const show = tvMapped.get(tvdbId);
    if (!show) {
      step('writing_tv');
      continue;
    }

    const watchedEps = episodesByTvdb.get(tvdbId) || [];
    const rewatchPlays = rewatchesByTvdb.get(tvdbId) || [];
    const progress = await mapper.resolveShowProgress(show.tmdbId, [...watchedEps, ...rewatchPlays]);
    const docs = buildEpisodeDocs(userId, show.tmdbId, progress.show, progress.episodes, watchedEps);
    const inDiary = await TvEpisodeWatch.find({ ...mine, tvId: show.tmdbId }).lean();
    const added = episodesToAdd(inDiary, docs);
    await insertMissing(TvEpisodeWatch, added);
    const dates = datesToFill(inDiary, docs);
    if (dates.length) {
      await TvEpisodeWatch.bulkWrite(dates.map(({ _id, watchedAt }) => ({
        updateOne: { filter: { ...mine, _id, watchedAt: null }, update: { $set: { watchedAt } } },
      })));
    }
    count(docs);

    const imported = buildTrackingDoc(
      userId, show.tmdbId, progress.show, progress.episodes, watchedEps, progress.next
    );

    const savedSessions = await TvRewatchSession.find({ ...mine, tvId: show.tmdbId }).lean();
    let sessionNumber = Math.max(0, ...savedSessions.map((s) => s.sessionNumber));
    const totalEpisodes = progress.show.number_of_episodes || progress.episodes.length || 0;
    let fullRewatchCompletions = 0;

    for (const sessionPlays of clusterRewatchSessions(rewatchPlays)) {
      const startedAt = sessionPlays[0].watchedAt;
      const completedAt = sessionPlays[sessionPlays.length - 1].watchedAt;
      const lastPlay = lastInOrder(sessionPlays);

      // An import that stopped here left the session without all its episodes: fill it in.
      let session = sameSession(savedSessions, startedAt);
      if (!session) {
        sessionNumber += 1;
        session = await TvRewatchSession.create({
          userFrom: userId,
          tvId: show.tmdbId,
          sessionNumber,
          status: 'completed',
          startedAt,
          completedAt,
          watchedEpisodeCount: sessionPlays.length,
          totalEpisodes,
          airedEpisodeCount: totalEpisodes,
          nextSeason: null,
          nextEpisode: null,
          nextEpisodeName: null,
          lastSeason: lastPlay.seasonNumber,
          lastEpisode: lastPlay.episodeNumber,
          lastWatchedAt: completedAt,
        });
      }

      const plays = buildRewatchEpisodeDocs(userId, show.tmdbId, session._id, progress.episodes, sessionPlays);
      const savedPlays = await TvRewatchEpisode.find({ ...mine, sessionId: session._id }).lean();
      await insertMissing(TvRewatchEpisode, episodesToAdd(savedPlays, plays));
      count(plays);

      report.tv.rewatchEpisodesImported += plays.length;
      report.tv.rewatchSessions += 1;
      report.tv.rewatchPlays += sessionPlays.length;
      if (!imported.lastWatchedAt || completedAt > imported.lastWatchedAt) imported.lastWatchedAt = completedAt;
      // Only full-show runs count as another finish; part of a show stays as plays.
      if (totalEpisodes > 0 && sessionPlays.length >= totalEpisodes) fullRewatchCompletions += 1;
    }
    imported.timesCompleted += fullRewatchCompletions;

    const existing = await TvShowTracking.findOne({ ...mine, tvId: show.tmdbId }).lean();
    const episodes = [...inDiary, ...added];
    const last = lastInOrder(episodes);
    const truth = await resolveProgress(
      show.tmdbId, last ? { season: last.seasonNumber, episode: last.episodeNumber } : null
    );
    await TvShowTracking.updateOne(
      { ...mine, tvId: show.tmdbId },
      {
        $set: {
          ...trackingToSave({ existing, imported, episodes, truth }),
          ...(stillWatching({ existing, imported, exportEnd }) && !existing?.keptAt && { keptAt: new Date() }),
        },
        $setOnInsert: {
          tvTitle: imported.tvTitle,
          tvPosterImage: imported.tvPosterImage,
          tvBackdropImage: imported.tvBackdropImage,
          activeRewatchSessionId: null,
        },
      },
      { upsert: true }
    );
    report.tv.episodesImported += docs.length;
    report.tv.shows += 1;
    step('writing_tv');
  }
  mapper.saveCache();

  const importedFilms = new Set();
  for (const source of gdpr.moviesWatched) {
    const mapped = watchedMapped.get(source.uuid);
    // Two entries matched to one film are one watch, not a rewatch.
    if (mapped && !importedFilms.has(mapped.tmdbId)) {
      importedFilms.add(mapped.tmdbId);
      const data = moviePayload(userId, { ...mapped, runtime: mapped.runtime ?? source.runtime }, { watchedAt: source.watchedAt });
      const plays = await Watch.find({ ...mine, movieId: data.movieId }).lean();
      if (!hasPlayThatDay(plays, data.watchedAt, timeZone)) await Watch.create(data);
      await syncRewatchFlags(userId, data.movieId);
      count([data]);
    }
    step('writing_movies');
  }

  for (const [, { mapped, favoritedAt }] of favoriteMoviesMapped) {
    const { userFrom, movieId, ...data } = moviePayload(userId, mapped, { favoritedAt: favoritedAt || new Date() });
    await Favorite.updateOne({ userFrom, movieId }, { $setOnInsert: data }, { upsert: true });
  }

  for (const [, mapped] of towatchMapped) {
    const { userFrom, movieId, ...data } = moviePayload(userId, mapped);
    if (await Watch.findOne({ userFrom, movieId }).lean()) continue;
    await Watchlist.updateOne({ userFrom, movieId }, { $setOnInsert: data }, { upsert: true });
  }

  for (const fav of gdpr.tvFavorites) {
    const mapped = tvMapped.get(fav.tvdbId);
    if (!mapped) continue;
    const { userFrom, tvId, ...data } = tvPayload(userId, mapped, { favoritedAt: fav.favoritedAt || new Date() });
    await FavoriteTv.updateOne({ userFrom, tvId }, { $setOnInsert: data }, { upsert: true });
    report.tv.favorites += 1;
  }

  for (const item of gdpr.tvWatchlist) {
    const mapped = tvMapped.get(item.tvdbId);
    if (!mapped) continue;
    const { userFrom, tvId, ...data } = tvPayload(userId, mapped);
    if (await TvShowTracking.findOne({ userFrom, tvId }).lean()) continue;
    await TvWatchlist.updateOne({ userFrom, tvId }, { $setOnInsert: data }, { upsert: true });
    report.tv.watchlist += 1;
  }

  // Years of old shows just arrived; the ones long untouched belong under Stopped, not on Home.
  await autoPauseStaleTracks(userId, { force: true });

  const skipped = [...report.tv.unmapped, ...report.movies.watchedUnmapped, ...report.movies.towatchUnmapped];
  report.summary = {
    titles: found.size,
    minutes,
    earliestYear: Number.isFinite(earliest) ? new Date(earliest).getUTCFullYear() : null,
    unmatched: [...new Set(skipped.map((t) => t.name).filter(Boolean))],
  };

  mapper.saveCache();
  return report;
}

/** Passes progress on at most once a second, and always when the phase changes. */
function progressSaver(save, now = Date.now) {
  let last = { at: -Infinity };
  let detail = { done: 0, total: 0, titles: 0 };
  return (phase, more) => {
    detail = { ...detail, ...more };
    if (phase === last.phase && now() - last.at < 1000) return;
    last = { phase, at: now() };
    save({ phase, ...detail });
  };
}

module.exports = {
  progressSaver,
  runTvTimeImport,
  validateGdprFolder,
  REQUIRED_FILES,
};
