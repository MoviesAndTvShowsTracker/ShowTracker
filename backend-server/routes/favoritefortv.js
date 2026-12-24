var express = require('express');
const bodyParser = require('body-parser');
var router = express.Router();
var FavoriteTv = require('../models/favoritefortv');
var TvShowTracking = require('../models/tvShowTracking');
const tvwatchlist = require('../models/tvwatchlist');
var authenticate = require('../authenticate');

router.use(bodyParser.json());

router.get('/', function (req, res) {
  res.send('respond with a resource');
});

router.post('/favorited', authenticate.verifyUser, async (req, res, next) => {
  try {
    const favorited = Boolean(await FavoriteTv.exists({ tvId: String(req.body.tvId), userFrom: req.user._id }));
    res.status(200).json({ success: true, favorited });
  } catch (err) {
    next(err);
  }
});

router.post('/addToFavorite', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    if (!req.body.tvId) return res.status(400).json({ success: false, message: 'Which show?' });
    const key = { tvId: String(req.body.tvId), userFrom: userId };

    await FavoriteTv.findOneAndUpdate(
      key,
      { ...req.body, ...key, favoritedAt: req.body.favoritedAt || new Date() },
      { upsert: true, new: true }
    );
    // Only once it's saved, or a failure would lose it from both.
    await tvwatchlist.deleteMany(key);

    res.status(200).json({ success: true });
  } catch (err) {
    next(err);
  }
});

router.post('/removeFromFavorite', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    // Every copy: two quick taps could save it twice.
    await FavoriteTv.deleteMany({ tvId: String(req.body.tvId), userFrom: userId });
    res.status(200).json({ success: true });
  } catch (err) {
    next(err);
  }
});

async function getFavoriteMovie(req, res, next) {
  try {
    const favorites = await FavoriteTv.find({ userFrom: req.user._id })
      .sort({
        favoritedAt: -1,
        updatedAt: -1,
        createdAt: -1,
      })
      .lean();

    const tvIds = favorites.map((f) => f.tvId).filter(Boolean);
    const tracks = tvIds.length
      ? await TvShowTracking.find({
          userFrom: req.user._id,
          tvId: { $in: tvIds },
        })
          .select('tvId rating')
          .lean()
      : [];
    const ratingById = new Map(
      tracks.map((t) => [String(t.tvId), t.rating ?? null])
    );

    res.status(200).json({
      success: true,
      favorites: favorites.map((f) => ({
        ...f,
        rating: ratingById.get(String(f.tvId)) ?? null,
      })),
    });
  } catch (err) {
    next(err);
  }
}

// Read with GET (cacheable, safe to retry); POST kept for older app builds.
router.get('/getFavoriteMovie', authenticate.verifyUser, getFavoriteMovie);
router.post('/getFavoriteMovie', authenticate.verifyUser, getFavoriteMovie);

module.exports = router;
