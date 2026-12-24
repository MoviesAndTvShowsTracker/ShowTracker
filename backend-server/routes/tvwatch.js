var express = require('express');
const bodyParser = require('body-parser');
var router = express.Router();
var TvShowTracking = require('../models/tvShowTracking');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const TvRewatchEpisode = require('../models/tvRewatchEpisode');
const TvRewatchSession = require('../models/tvRewatchSession');
const { invalidateUserStats } = require('../services/statsCache');
var authenticate = require('../authenticate');

router.use(bodyParser.json());

router.post('/watched', authenticate.verifyUser, async (req, res, next) => {
  try {
    const tracking = await TvShowTracking.findOne({
      tvId: req.body.tvId,
      userFrom: req.user._id,
      watchedEpisodeCount: { $gt: 0 },
    });
    res.status(200).json({ success: true, watched: Boolean(tracking) });
  } catch (err) {
    next(err);
  }
});

async function getWatchTv(req, res, next) {
  try {
    const tracks = await TvShowTracking.find({
      userFrom: req.user._id,
      watchedEpisodeCount: { $gt: 0 },
    }).sort({ lastWatchedAt: -1, updatedAt: -1, createdAt: -1 });

    const watch = tracks.map((t) => ({
      tvId: t.tvId,
      tvTitle: t.tvTitle,
      tvPosterImage: t.tvPosterImage,
      tvImage: t.tvBackdropImage,
      tvRuntime: [],
      lastWatchedAt: t.lastWatchedAt,
      watchedEpisodeCount: t.watchedEpisodeCount,
      totalEpisodes: t.totalEpisodes,
      rating: t.rating ?? null,
    }));

    res.status(200).json({ success: true, watch });
  } catch (err) {
    next(err);
  }
}

// Read with GET (cacheable, safe to retry); POST kept for older app builds.
router.get('/getWatchTv', authenticate.verifyUser, getWatchTv);
router.post('/getWatchTv', authenticate.verifyUser, getWatchTv);

router.post('/removeFromWatched', authenticate.verifyUser, async (req, res, next) => {
  try {
    const show = { userFrom: req.user._id, tvId: String(req.body.tvId) };
    await Promise.all([TvEpisodeWatch, TvRewatchEpisode, TvRewatchSession, TvShowTracking].map((model) => model.deleteMany(show)));
    await invalidateUserStats(req.user._id);
    res.status(200).json({ success: true });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
