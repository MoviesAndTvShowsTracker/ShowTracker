var express = require('express');
const bodyParser = require('body-parser');
const moviewatchlist = require('../models/moviewatchlist');
var router = express.Router();
var authenticate = require('../authenticate');

router.use(bodyParser.json());

router.get('/', function (req, res) {
  res.send('respond with a resource');
});

router.post('/watchlisted', authenticate.verifyUser, async (req, res, next) => {
  try {
    const watch = await moviewatchlist.find({
      movieId: req.body.movieId,
      userFrom: req.user._id,
    });
    res.status(200).json({ success: true, watchlisted: watch.length !== 0 });
  } catch (err) {
    next(err);
  }
});

router.post('/addToWatchlist', authenticate.verifyUser, async (req, res, next) => {
  try {
    if (!req.body.movieId) return res.status(400).json({ success: false, message: 'Which film?' });
    // A phone that lost its signal may send this twice.
    const key = { userFrom: req.user._id, movieId: String(req.body.movieId) };
    await moviewatchlist.findOneAndUpdate(key, { ...req.body, ...key }, { upsert: true });
    res.status(200).json({ success: true });
  } catch (err) {
    res.status(400).json({ success: false, err });
  }
});

router.post('/removeFromWatchlist', authenticate.verifyUser, async (req, res, next) => {
  try {
    const doc = await moviewatchlist.findOneAndDelete({
      movieId: req.body.movieId,
      userFrom: req.user._id,
    });
    res.status(200).json({ success: true, doc });
  } catch (err) {
    res.status(400).json({ success: false, err });
  }
});

async function getMovieWatchlist(req, res, next) {
  try {
    const watchlist = await moviewatchlist.find({ userFrom: req.user._id }).sort({
      updatedAt: -1,
      createdAt: -1,
      _id: -1,
    });
    res.status(200).json({ success: true, watchlist });
  } catch (err) {
    next(err);
  }
}

// Read with GET (cacheable, safe to retry); POST kept for older app builds.
router.get('/getMovieWatchlist', authenticate.verifyUser, getMovieWatchlist);
router.post('/getMovieWatchlist', authenticate.verifyUser, getMovieWatchlist);

module.exports = router;
