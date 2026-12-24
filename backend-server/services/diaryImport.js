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
const { buildEpisodeDocs, buildTrackingDoc, clusterRewatchSessions, buildRewatchEpisodeDocs } = require('../scripts/tvtime-lib');
const { TitleFinder, eachFew } = require('./importers/finder');
const { resolveProgress } = require('./tvCatalog');
const { syncRewatchFlags } = require('./filmWatchService');
const { autoPauseStaleTracks } = require('./tvTrackingMaintenance');
const {
  episodesToAdd, datesToFill, ratingsToFill, filmChanges, stillWatching, sameSession, lastInOrder, trackingToSave,
} = require('./tvtimeMerge');

/** Lookups and saves at once. The shared TMDB client allows 8, so people browsing still get a turn. */
const AT_ONCE = 5;

async function clearUserData(userId) {
  await Promise.all([
    TvRewatchEpisode, TvRewatchSession, TvEpisodeWatch, TvShowTracking, Watch,
    Favorite, Watchlist, FavoriteTv, TvWatch, TvWatchlist,
  ].map((Model) => Model.deleteMany({ userFrom: userId })));
}

const filmFields = (film) => ({
  movieTitle: film.title,
  movieImage: film.backdrop_path || '',
  moviePosterImage: film.poster_path || '',
  movieRuntime: film.runtime != null ? String(film.runtime) : '',
});
const showFields = (show) => ({ tvTitle: show.name, tvImage: show.backdrop_path || '', tvPosterImage: show.poster_path || '', tvRuntime: [] });

/** Two copies of one row can only meet if two imports overlap; the first one stands. */
async function insertMissing(Model, docs) {
  if (!docs.length) return;
  await Model.insertMany(docs, { ordered: false }).catch((err) => {
    if (err.code !== 11000) throw err;
  });
}

const groupBy = (items, keyOf) => {
  const groups = new Map();
  for (const item of items) {
    const key = keyOf(item);
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(item);
  }
  return groups;
};
const oldestFirst = (list) => [...list].sort((a, b) => (a.at || 0) - (b.at || 0));

/** One first watch per episode, the earliest one, when two entries turned out to be the same show. */
function firstWatches(plays) {
  const first = new Map();
  for (const play of plays) {
    const key = `${play.seasonNumber}-${play.episodeNumber}`;
    const other = first.get(key);
    if (!other || (play.watchedAt && (!other.watchedAt || play.watchedAt < other.watchedAt))) {
      first.set(key, { ...play, rating: play.rating || other?.rating || null });
    } else other.rating ||= play.rating;
  }
  return [...first.values()];
}

/**
 * Adds what a reader brought back (see importers/haul.js) to a diary. What is already there is never
 * changed or removed, only filled in where it's empty, so the same import can run twice, or again
 * after stopping half way. `replace` empties the diary first.
 */
async function runDiaryImport({ userId, haul, apiKey, replace = false, dryRun = false, timeZone = 'UTC', onProgress = () => {} }) {
  onProgress('parsing');
  const finder = new TitleFinder(apiKey);
  const mine = { userFrom: userId };
  const unmatched = [...haul.missed];
  const report = { source: haul.source, dryRun, replace, shows: 0, episodes: 0, rewatches: 0, films: 0, filmPlays: 0 };

  const titles = new Set();
  let done = 0;
  // Every title is found once and written once.
  const total = haul.looseEpisodes.length + 2 * (haul.shows.size + haul.films.size);
  const step = (phase, title) => {
    done += 1;
    if (title) titles.add(title);
    onProgress(phase, { done: Math.min(done, total), total, titles: titles.size });
  };

  // Which titles these are.
  const showOf = new Map();
  await eachFew(haul.shows, AT_ONCE, async ([key, show]) => {
    const found = await finder.show(show);
    if (found) showOf.set(key, found);
    else unmatched.push(show.name);
    step('mapping_tv', found && `tv${found.tmdbId}`);
  });
  const plays = [...haul.episodes];
  await eachFew(haul.looseEpisodes, AT_ONCE, async ({ ids, name, ...play }) => {
    const place = await finder.episode(ids);
    const key = place && `tmdb${place.showId}`;
    if (place && !showOf.has(key)) {
      const found = await finder.show({ ids: { tmdb: place.showId } });
      if (found) showOf.set(key, found);
    }
    if (!showOf.has(key)) unmatched.push(name);
    else if (place.seasonNumber > 0) plays.push({ ...play, ...place, show: key });
    step('mapping_tv', showOf.has(key) && `tv${place.showId}`);
  });
  const filmOf = new Map();
  await eachFew(haul.films, AT_ONCE, async ([key, film]) => {
    const found = await finder.film(film);
    if (found) filmOf.set(key, found);
    else unmatched.push(film.name);
    step('mapping_movies', found && `movie${found.tmdbId}`);
  });

  if (!dryRun && replace) {
    onProgress('clearing');
    await clearUserData(userId);
  }

  const exportEnd = plays.reduce((latest, e) => Math.max(latest, e.watchedAt?.getTime() || 0), 0);
  let minutes = 0;
  let earliest = Infinity;
  const count = (docs) => {
    for (const doc of docs) {
      minutes += Number(doc.runtimeMinutes ?? doc.movieRuntime) || 0;
      earliest = Math.min(earliest, doc.watchedAt?.getTime() || Infinity);
    }
  };

  const playsByShow = groupBy(plays, (e) => e.show);
  const entriesByShow = groupBy([...showOf.keys()], (key) => showOf.get(key).tmdbId);
  if (!dryRun) {
    await eachFew(entriesByShow, AT_ONCE, async ([tvId, keys]) => {
      await writeShow(tvId, keys);
      keys.forEach(() => step('writing_tv'));
    });
  }

  async function writeShow(tvId, keys) {
    let entries = keys.map((key) => ({ key, ...haul.shows.get(key) }));
    // Numbered from 1 in each part, two entries for one show would land on the same episodes.
    const parts = entries.filter((e) => e.absolute).sort((a, b) => (a.year || 9999) - (b.year || 9999)).slice(1);
    entries = entries.filter((e) => !parts.includes(e));
    unmatched.push(...parts.map((e) => e.name));

    let watched = entries.flatMap((e) => playsByShow.get(e.key) || []);
    const rating = entries.find((e) => e.rating)?.rating || null;
    const show = showOf.get(keys[0]);
    if (entries.some((e) => e.seen || e.absolute)) {
      const aired = await finder.airedEpisodes(tvId);
      const undated = (ep) => ({ seasonNumber: ep.seasonNumber, episodeNumber: ep.episodeNumber, watchedAt: null });
      watched = watched.flatMap((e) => {
        if (!haul.shows.get(e.show)?.absolute) return [e];
        const ep = aired[e.episodeNumber - 1];
        return ep ? [{ ...e, ...undated(ep), watchedAt: e.watchedAt }] : [];
      });
      if (entries.some((e) => e.seen)) watched.push(...aired.map(undated));
    }
    if (!watched.length) {
      if (rating) await keepRating(tvId, show, rating);
      return;
    }

    const progress = await finder.progress(tvId, watched);
    if (!progress) {
      unmatched.push(show.name);
      return;
    }
    const firsts = firstWatches(watched.filter((e) => !e.rewatch));
    const rewatches = watched.filter((e) => e.rewatch && e.watchedAt);
    const ratingOf = new Map(firsts.map((e) => [`${e.seasonNumber}-${e.episodeNumber}`, e.rating]));
    const docs = buildEpisodeDocs(userId, tvId, progress.show, progress.episodes, firsts)
      .map((doc) => ({ ...doc, rating: ratingOf.get(`${doc.seasonNumber}-${doc.episodeNumber}`) || null }));
    const inDiary = await TvEpisodeWatch.find({ ...mine, tvId }).lean();
    const added = episodesToAdd(inDiary, docs);
    await insertMissing(TvEpisodeWatch, added);
    const fills = [
      ...datesToFill(inDiary, docs).map(({ _id, watchedAt }) => [{ _id, watchedAt: null }, { watchedAt }]),
      ...ratingsToFill(inDiary, docs).map(({ _id, rating: stars }) => [{ _id, rating: null }, { rating: stars }]),
    ];
    if (fills.length) {
      await TvEpisodeWatch.bulkWrite(fills.map(([which, set]) => ({ updateOne: { filter: { ...mine, ...which }, update: { $set: set } } })));
    }
    count(docs);

    const imported = buildTrackingDoc(userId, tvId, progress.show, progress.episodes, firsts, progress.next);
    imported.lastWatchedAt ||= entries.find((e) => e.lastWatchedAt)?.lastWatchedAt || null;

    const savedSessions = await TvRewatchSession.find({ ...mine, tvId }).lean();
    let sessionNumber = Math.max(0, ...savedSessions.map((s) => s.sessionNumber));
    const totalEpisodes = progress.show.number_of_episodes || progress.episodes.length || 0;
    for (const sessionPlays of clusterRewatchSessions(rewatches)) {
      const startedAt = sessionPlays[0].watchedAt;
      const completedAt = sessionPlays[sessionPlays.length - 1].watchedAt;
      const lastPlay = lastInOrder(sessionPlays);

      // An import that stopped here left the session without all its episodes: fill it in.
      let session = sameSession(savedSessions, startedAt);
      if (!session) {
        sessionNumber += 1;
        session = await TvRewatchSession.create({
          userFrom: userId,
          tvId,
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

      const again = buildRewatchEpisodeDocs(userId, tvId, session._id, progress.episodes, sessionPlays);
      const savedPlays = await TvRewatchEpisode.find({ ...mine, sessionId: session._id }).lean();
      await insertMissing(TvRewatchEpisode, episodesToAdd(savedPlays, again));
      count(again);
      report.rewatches += again.length;
      if (!imported.lastWatchedAt || completedAt > imported.lastWatchedAt) imported.lastWatchedAt = completedAt;
      // Only full-show runs count as another finish; part of a show stays as plays.
      if (totalEpisodes > 0 && sessionPlays.length >= totalEpisodes) imported.timesCompleted += 1;
    }

    const existing = await TvShowTracking.findOne({ ...mine, tvId }).lean();
    const episodes = [...inDiary, ...added];
    const last = lastInOrder(episodes);
    const truth = await resolveProgress(tvId, last ? { season: last.seasonNumber, episode: last.episodeNumber } : null);
    const fields = trackingToSave({ existing, imported, episodes, truth });
    const watching = !entries.some((e) => e.stopped)
      && (stillWatching({ existing, imported, exportEnd }) || (!existing && entries.some((e) => e.watching)));
    // Stopped there, or no telling when: it waits under Stopped, not on Home.
    if (!existing && fields.status === 'watching' && !watching && (!imported.lastWatchedAt || entries.some((e) => e.stopped))) fields.status = 'paused';
    if (watching && !existing?.keptAt) fields.keptAt = new Date();
    if (rating && !existing?.rating) fields.rating = rating;
    await TvShowTracking.updateOne(
      { ...mine, tvId },
      {
        $set: fields,
        $setOnInsert: {
          tvTitle: imported.tvTitle,
          tvPosterImage: imported.tvPosterImage,
          tvBackdropImage: imported.tvBackdropImage,
          activeRewatchSessionId: null,
        },
      },
      { upsert: true }
    );
    report.episodes += docs.length;
    report.shows += 1;
  }

  /** A show they rated without saying which episodes they saw: kept as begun, under Stopped. */
  async function keepRating(tvId, show, rating) {
    const existing = await TvShowTracking.findOne({ ...mine, tvId }).lean();
    if (existing?.rating) return;
    await TvShowTracking.updateOne(
      { ...mine, tvId },
      existing ? { $set: { rating } } : {
        $set: { rating },
        $setOnInsert: {
          ...(await resolveProgress(tvId, null)),
          status: 'paused',
          startedAt: new Date(),
          watchedEpisodeCount: 0,
          tvTitle: show.name,
          tvPosterImage: show.poster_path || '',
          tvBackdropImage: show.backdrop_path || '',
        },
      },
      { upsert: true }
    );
    report.shows += 1;
  }

  const entriesByFilm = groupBy([...filmOf.keys()], (key) => filmOf.get(key).tmdbId);
  if (!dryRun) {
    await eachFew(entriesByFilm, AT_ONCE, async ([movieId, keys]) => {
      // Two entries matched to one film are one watch, not a rewatch.
      const seen = keys.map((key) => haul.films.get(key).plays).sort((a, b) => b.length - a.length)[0];
      if (seen.length) {
        const fields = filmFields(filmOf.get(keys[0]));
        const existing = await Watch.find({ ...mine, movieId }).lean();
        const { create, fills } = filmChanges(existing, seen, timeZone);
        for (const { addedAt, ...play } of create) {
          // Without a day, it keeps its place by when they saved it over there.
          await Watch.create({ ...mine, movieId, ...fields, ...play, note: play.note || '', ...(addedAt && { createdAt: addedAt }) });
        }
        for (const { _id, set } of fills) await Watch.updateOne({ ...mine, _id }, { $set: set });
        await syncRewatchFlags(userId, movieId);
        count(seen.map((play) => ({ watchedAt: play.watchedAt, movieRuntime: fields.movieRuntime })));
        report.films += 1;
        report.filmPlays += seen.length;
      }
      keys.forEach(() => step('writing_movies'));
    });

    // Oldest first, so the newest wish is on top.
    for (const { key, at } of oldestFirst(haul.filmFavourites)) {
      const film = filmOf.get(key);
      if (film) await Favorite.updateOne({ ...mine, movieId: film.tmdbId }, { $setOnInsert: { ...filmFields(film), favoritedAt: at || new Date() } }, { upsert: true });
    }
    for (const { key } of oldestFirst(haul.filmWatchlist)) {
      const film = filmOf.get(key);
      if (!film || (await Watch.findOne({ ...mine, movieId: film.tmdbId }).lean())) continue;
      await Watchlist.updateOne({ ...mine, movieId: film.tmdbId }, { $setOnInsert: filmFields(film) }, { upsert: true });
    }
    for (const { key, at } of oldestFirst(haul.showFavourites)) {
      const show = showOf.get(key);
      if (show) await FavoriteTv.updateOne({ ...mine, tvId: show.tmdbId }, { $setOnInsert: { ...showFields(show), favoritedAt: at || new Date() } }, { upsert: true });
    }
    for (const { key } of oldestFirst(haul.showWatchlist)) {
      const show = showOf.get(key);
      if (!show || (await TvShowTracking.findOne({ ...mine, tvId: show.tmdbId }).lean())) continue;
      await TvWatchlist.updateOne({ ...mine, tvId: show.tmdbId }, { $setOnInsert: showFields(show) }, { upsert: true });
    }

    // Years of old shows just arrived; the ones long untouched belong under Stopped, not on Home.
    await autoPauseStaleTracks(userId, { force: true });
    onProgress('writing_movies', { done: total, total, titles: titles.size });
  }

  report.summary = {
    titles: titles.size,
    minutes,
    earliestYear: Number.isFinite(earliest) ? new Date(earliest).getUTCFullYear() : null,
    unmatched: [...new Set(unmatched.filter(Boolean))],
    shortened: haul.shortened,
  };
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

module.exports = { progressSaver, runDiaryImport };
