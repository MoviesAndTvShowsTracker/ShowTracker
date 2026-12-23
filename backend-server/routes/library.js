const express = require('express');
const authenticate = require('../authenticate');
const { sendWithEtag } = require('../lib/etag');
const { buildLibrary } = require('../services/library');

const router = express.Router();

/** Every title in the diary in one list, for the poster wall. Unchanged data costs a 304. */
router.get('/', authenticate.verifyUser, async (req, res, next) => {
  try {
    sendWithEtag(req, res, { success: true, items: await buildLibrary(req.user._id) });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
