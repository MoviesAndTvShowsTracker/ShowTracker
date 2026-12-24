var express = require('express');
const bodyParser = require('body-parser');
var router = express.Router();
var Favorite = require('../models/favorite');
var Watch = require('../models/watch');
const moviewatchlist = require('../models/moviewatchlist');
var authenticate = require('../authenticate');

router.use(bodyParser.json());

router.get('/', function (req, res) {
  res.send('respond with a resource');
});

router.post('/favorited', authenticate.verifyUser, async (req, res, next) => {
  try {
    const favorited = Boolean(await Favorite.exists({ movieId: String(req.body.movieId), userFrom: req.user._id }));
    res.status(200).json({ success: true, favorited });
  } catch (err) {
    next(err);
  }
});

router.post('/addToFavorite', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    if (!req.body.movieId) return res.status(400).json({ success: false, message: 'Which film?' });
    const key = { movieId: String(req.body.movieId), userFrom: userId };

    await Favorite.findOneAndUpdate(
      key,
      { ...req.body, ...key, favoritedAt: req.body.favoritedAt || new Date() },
      { upsert: true, new: true }
    );
    // Only once it's saved, or a failure would lose it from both.
    await moviewatchlist.deleteMany(key);

    res.status(200).json({ success: true });
  } catch (err) {
    next(err);
  }
});

router.post('/removeFromFavorite', authenticate.verifyUser, async (req, res, next) => {
  try {
    const userId = req.user._id;
    // Every copy: two quick taps could save it twice.
    await Favorite.deleteMany({ movieId: String(req.body.movieId), userFrom: userId });
    res.status(200).json({ success: true });
  } catch (err) {
    next(err);
  }
});

async function getFavoriteMovie(req, res, next) {
  try {
    const favorites = await Favorite.find({ userFrom: req.user._id })
      .sort({
        favoritedAt: -1,
        updatedAt: -1,
        createdAt: -1,
      })
      .lean();

    const movieIds = favorites.map((f) => f.movieId).filter(Boolean);
    const watches = movieIds.length
      ? await Watch.find({
          userFrom: req.user._id,
          movieId: { $in: movieIds },
        })
          .select('movieId rating watchedAt updatedAt createdAt')
          .lean()
      : [];
    const { ratingByMovieId } = require('../services/filmWatchService');
    const ratingById = ratingByMovieId(watches);

    res.status(200).json({
      success: true,
      favorites: favorites.map((f) => ({
        ...f,
        rating: ratingById.get(String(f.movieId)) ?? null,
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
