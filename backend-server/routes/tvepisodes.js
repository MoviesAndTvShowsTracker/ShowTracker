var express = require('express');
var router = express.Router();
var TvEpisodeWatch = require('../models/tvEpisodeWatch');
var TvRewatchEpisode = require('../models/tvRewatchEpisode');
var authenticate = require('../authenticate');
const { clearWatchlistForShow } = require('../services/tvWatchlistService');
const {
  saveWatchedEpisodes,
  trackShow,
  findTracking,
  deleteWatchedEpisode,
  deleteWatchedEpisodes,
  syncTrackingCounts,
} = require('../services/tvTrackingService');
const { invalidateUserStats } = require('../services/statsCache');
const { normalizeRating } = require('../services/ratings');
const { parseWatchedAt, parseNote } = require('../lib/diaryInput');
const { mergeEpisodePlaysForTime } = require('../services/userStatsDashboard');
const { claim } = require('../services/pair');
const { isEpisode, logEpisode, notListedMessage, unknownEpisodes } = require('../services/episodeLog');

function notListed(res, ep) {
  return res.status(400).json({ success: false, message: notListedMessage(ep) });
}


router.get('/stats', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const [episodes, rewatches] = await Promise.all([
      TvEpisodeWatch.find({ userFrom: userId }).lean(),
      TvRewatchEpisode.find({ userFrom: userId }).lean(),
    ]);
    const plays = mergeEpisodePlaysForTime(episodes, rewatches);
    const tvMins = plays.reduce((sum, ep) => sum + (ep.runtimeMinutes || 0), 0);
    const tvShowIds = await TvEpisodeWatch.distinct('tvId', { userFrom: userId });
    res.status(200).json({
      success: true,
      episodeCount: episodes.length,
      episodePlayCount: plays.length,
      episodeRewatchPlays: rewatches.length,
      tvMins,
      tvShowCount: tvShowIds.length,
    });
  } catch (err) {
    next(err);
  }
});

router.get('/:tvId', authenticate.verifyUser, async (req, res, next) => {
  try {
    const episodes = await TvEpisodeWatch.find({
      userFrom: req.user._id,
      tvId: req.params.tvId,
    }).sort({ seasonNumber: 1, episodeNumber: 1 });

    res.status(200).json({ success: true, episodes });
  } catch (err) {
    next(err);
  }
});

router.post('/mark', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const { added, tracking } = await logEpisode(userId, req.body);
    await claim(userId, req.body.tvId, [req.body]);
    const episodes = await TvEpisodeWatch.find({ userFrom: userId, tvId: String(req.body.tvId) }).sort({
      seasonNumber: 1,
      episodeNumber: 1,
    });
    res.status(200).json({ success: true, added, tracking, episodes });
  } catch (err) {
    next(err);
  }
});

router.post('/mark-batch', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const tvId = String(req.body.tvId);
    const {
      episodes,
      totalEpisodes,
      airedEpisodeCount,
      nextSeason,
      nextEpisode,
      nextEpisodeName,
    } = req.body;

    if (!Array.isArray(episodes) || !episodes.length) {
      return res.status(400).json({ success: false, message: 'No episodes provided' });
    }

    if (!req.body.tvId || !episodes.every(isEpisode)) {
      return res.status(400).json({ success: false, message: 'Which episode?' });
    }

    const undated = req.body.undated === true;
    let watchedAt;
    try {
      watchedAt = parseWatchedAt(req.body.watchedAt);
    } catch (err) {
      return res.status(400).json({ success: false, message: err.message });
    }
    // Filling in the past isn't watching something today.
    const before = undated ? await findTracking(userId, tvId) : null;

    const missing = await unknownEpisodes(tvId, episodes);
    if (missing.length) return notListed(res, missing[0]);

    await saveWatchedEpisodes(userId, tvId, episodes, { undated, watchedAt });
    await trackShow(userId, tvId, req.body);
    await clearWatchlistForShow(userId, tvId);

    const tracking = await syncTrackingCounts(userId, tvId, {
      nextSeason,
      nextEpisode,
      nextEpisodeName,
      totalEpisodes,
      airedEpisodeCount,
      ...(undated && { lastWatchedAt: before?.lastWatchedAt ?? null }),
    });

    const allEpisodes = await TvEpisodeWatch.find({ userFrom: userId, tvId }).sort({
      seasonNumber: 1,
      episodeNumber: 1,
    });

    await Promise.all([invalidateUserStats(userId), claim(userId, tvId, episodes)]);
    res.status(200).json({ success: true, tracking, episodes: allEpisodes });
  } catch (err) {
    next(err);
  }
});

router.post('/unmark-batch', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const tvId = String(req.body.tvId);
    const { episodes, nextSeason, nextEpisode, nextEpisodeName } = req.body;

    if (!Array.isArray(episodes) || !episodes.length) {
      return res.status(400).json({ success: false, message: 'No episodes provided' });
    }

    await deleteWatchedEpisodes(userId, tvId, episodes);

    const tracking = await syncTrackingCounts(userId, tvId, {
      nextSeason,
      nextEpisode,
      nextEpisodeName,
    });

    const allEpisodes = await TvEpisodeWatch.find({ userFrom: userId, tvId }).sort({
      seasonNumber: 1,
      episodeNumber: 1,
    });

    await invalidateUserStats(userId);
    res.status(200).json({ success: true, tracking, episodes: allEpisodes });
  } catch (err) {
    next(err);
  }
});

/** Change the date and/or note of an episode you logged. */
router.post('/update', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const tvId = String(req.body.tvId);
    const seasonNumber = Number(req.body.seasonNumber);
    const episodeNumber = Number(req.body.episodeNumber);
    if (!Number.isInteger(seasonNumber) || !Number.isInteger(episodeNumber)) {
      return res.status(400).json({ success: false, message: 'Unknown episode.' });
    }
    const set = {};
    try {
      if (req.body.watchedAt !== undefined) set.watchedAt = parseWatchedAt(req.body.watchedAt);
      const note = parseNote(req.body.note);
      if (note !== undefined) set.note = note;
      if (req.body.rating !== undefined) {
        // 0 or null clears; otherwise a half-star value (0.5–5).
        set.rating = req.body.rating === null || Number(req.body.rating) === 0 ? null : normalizeRating(req.body.rating);
      }
    } catch (err) {
      return res.status(400).json({ success: false, message: err.message });
    }
    if (!Object.keys(set).length) {
      return res.status(400).json({ success: false, message: 'Nothing to change.' });
    }
    const episode = await TvEpisodeWatch.findOneAndUpdate(
      { userFrom: userId, tvId, seasonNumber, episodeNumber },
      { $set: set },
      { returnDocument: 'after' }
    );
    if (!episode) {
      return res.status(404).json({ success: false, message: 'Log this episode first.' });
    }
    await invalidateUserStats(userId);
    res.status(200).json({ success: true, episode });
  } catch (err) {
    next(err);
  }
});

router.post('/rate-episode', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const tvId = String(req.body.tvId);
    const { seasonNumber, episodeNumber } = req.body;

    let rating;
    try {
      rating = normalizeRating(req.body.rating);
    } catch (err) {
      return res.status(400).json({ success: false, message: err.message });
    }

    const episode = await TvEpisodeWatch.findOneAndUpdate(
      { userFrom: userId, tvId, seasonNumber, episodeNumber },
      { $set: { rating } },
      { returnDocument: 'after' }
    );

    if (!episode) {
      return res
        .status(404)
        .json({ success: false, message: 'Mark this episode watched before rating it.' });
    }

    await invalidateUserStats(userId);
    res.status(200).json({ success: true, rating: episode.rating ?? null, episode });
  } catch (err) {
    next(err);
  }
});

router.post('/unmark', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    const tvId = String(req.body.tvId);
    const { seasonNumber, episodeNumber, nextSeason, nextEpisode, nextEpisodeName } =
      req.body;

    await deleteWatchedEpisode(userId, tvId, seasonNumber, episodeNumber, req.body.clientId);

    const tracking = await syncTrackingCounts(userId, tvId, {
      nextSeason,
      nextEpisode,
      nextEpisodeName,
    });

    const episodes = await TvEpisodeWatch.find({ userFrom: userId, tvId }).sort({
      seasonNumber: 1,
      episodeNumber: 1,
    });

    await invalidateUserStats(userId);
    res.status(200).json({ success: true, tracking, episodes });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
