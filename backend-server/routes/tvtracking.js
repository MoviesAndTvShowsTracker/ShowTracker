var express = require('express');
var router = express.Router();
var TvShowTracking = require('../models/tvShowTracking');
var TvEpisodeWatch = require('../models/tvEpisodeWatch');
const { clearWatchlistForShow, normTvId } = require('../services/tvWatchlistService');
const {
  IN_PROGRESS,
  startedFields,
  findTracking,
  getWatchedEpisodesForShow,
  resolveShowTracking,
  syncTrackingCounts,
} = require('../services/tvTrackingService');
var authenticate = require('../authenticate');
const {
  autoPauseStaleTracks,
  getLibraryCounts,
  mapTabToStatus,
  STALE_DAYS,
} = require('../services/tvTrackingMaintenance');
const { normalizeRating } = require('../services/ratings');
const { invalidateUserStats } = require('../services/statsCache');


router.post('/start', authenticate.verifyUser, async (req, res, next) => {
  try {
    if (!req.body.tvId) return res.status(400).json({ success: false, message: 'Which show?' });
    const userId = req.user._id;
    const tvId = String(req.body.tvId);
    const data = {
      userFrom: userId,
      tvId,
      tvTitle: req.body.tvTitle,
      tvPosterImage: req.body.tvPosterImage,
      tvBackdropImage: req.body.tvBackdropImage,
      totalEpisodes: req.body.totalEpisodes || 0,
      status: 'watching',
    };
    // Nothing watched yet: remember it's wanted, and where it begins.
    if (!(await getWatchedEpisodesForShow(userId, tvId)).length) Object.assign(data, await startedFields(tvId));

    const tracking = await TvShowTracking.findOneAndUpdate(
      { userFrom: userId, tvId },
      data,
      { upsert: true, returnDocument: 'after', setDefaultsOnInsert: true }
    );

    await Promise.all([clearWatchlistForShow(userId, tvId), invalidateUserStats(userId)]);

    res.status(200).json({ success: true, tracking });
  } catch (err) {
    next(err);
  }
});

router.get('/continue', authenticate.verifyUser, async (req, res, next) => {
  try {
    await autoPauseStaleTracks(req.user._id);

    const tracks = await TvShowTracking.find({
      userFrom: req.user._id,
      status: { $in: ['watching', 'rewatching'] },
      ...IN_PROGRESS,
    })
      .sort({ lastWatchedAt: -1, updatedAt: -1 })
      .limit(24);

    res.status(200).json({ success: true, tracks });
  } catch (err) {
    next(err);
  }
});

router.get('/library/summary', authenticate.verifyUser, async (req, res, next) => {
  try {
    await autoPauseStaleTracks(req.user._id);
    const counts = await getLibraryCounts(req.user._id);
    res.status(200).json({ success: true, counts, staleAfterDays: STALE_DAYS });
  } catch (err) {
    next(err);
  }
});

router.get('/library/:tab', authenticate.verifyUser, async (req, res, next) => {
  try {
    await autoPauseStaleTracks(req.user._id);
    const status = mapTabToStatus(req.params.tab);
    if (!['watching', 'paused', 'completed'].includes(status)) {
      return res.status(400).json({ success: false, message: 'Invalid library tab.' });
    }

    const statusFilter =
      status === 'watching' ? { $in: ['watching', 'rewatching'] } : status;

    const tracks = await TvShowTracking.find({
      userFrom: req.user._id,
      status: statusFilter,
    }).sort({ lastWatchedAt: -1, updatedAt: -1 });

    const counts = await getLibraryCounts(req.user._id);

    res.status(200).json({
      success: true,
      tab: req.params.tab,
      status,
      tracks,
      counts,
      staleAfterDays: STALE_DAYS,
    });
  } catch (err) {
    next(err);
  }
});

router.post('/resume', authenticate.verifyUser, async (req, res, next) => {
  try {
    const existing = await TvShowTracking.findOne({
      userFrom: req.user._id,
      tvId: req.body.tvId,
    });
    if (!existing) {
      return res.status(404).json({ success: false, message: 'Show not found in your library.' });
    }
    // Do not clobber an in-progress rewatch session.
    if (existing.status === 'rewatching') {
      return res.status(200).json({ success: true, tracking: existing });
    }
    // Paused part way through a rewatch: it's still that rewatch.
    existing.status = existing.activeRewatchSessionId ? 'rewatching' : 'watching';
    await existing.save();
    await invalidateUserStats(req.user._id);
    res.status(200).json({ success: true, tracking: existing });
  } catch (err) {
    next(err);
  }
});

router.get('/show/:tvId', authenticate.verifyUser, async (req, res, next) => {
  try {
    const tracking = await resolveShowTracking(req.user._id, req.params.tvId);
    res.status(200).json({ success: true, tracking });
  } catch (err) {
    next(err);
  }
});

router.post('/stop', authenticate.verifyUser, async (req, res, next) => {
  try {
    const status = req.body.status || 'paused';
    if (!['paused', 'dropped'].includes(status)) {
      return res.status(400).json({ success: false, message: 'Pause it or stop it.' });
    }
    const tracking = await TvShowTracking.findOneAndUpdate(
      { userFrom: req.user._id, tvId: req.body.tvId },
      { status },
      { returnDocument: 'after' }
    );
    if (!tracking) {
      return res.status(404).json({ success: false, message: 'Not tracking this show' });
    }
    await invalidateUserStats(req.user._id);
    res.status(200).json({ success: true, tracking });
  } catch (err) {
    next(err);
  }
});

router.post('/rate', authenticate.verifyUser, async (req, res, next) => {
  try {
    let rating;
    try {
      rating = normalizeRating(req.body.rating);
    } catch (err) {
      return res.status(400).json({ success: false, message: err.message });
    }

    const tracking = await findTracking(req.user._id, req.body.tvId);
    if (!tracking || (tracking.watchedEpisodeCount || 0) < 1) {
      return res
        .status(404)
        .json({ success: false, message: 'Mark at least one episode before rating this show.' });
    }

    tracking.rating = rating;
    await tracking.save();
    await invalidateUserStats(req.user._id);
    res.status(200).json({ success: true, rating: tracking.rating ?? null, tracking });
  } catch (err) {
    next(err);
  }
});

router.post('/update-next', authenticate.verifyUser, async (req, res, next) => {
  try {
    const tracking = await TvShowTracking.findOneAndUpdate(
      { userFrom: req.user._id, tvId: req.body.tvId },
      {
        nextSeason: req.body.nextSeason,
        nextEpisode: req.body.nextEpisode,
        nextEpisodeName: req.body.nextEpisodeName,
        nextEpisodeRuntime: null,
        totalEpisodes: req.body.totalEpisodes,
      },
      { returnDocument: 'after' }
    );
    res.status(200).json({ success: true, tracking });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
module.exports.syncTrackingCounts = syncTrackingCounts;
module.exports.clearWatchlistForShow = clearWatchlistForShow;
