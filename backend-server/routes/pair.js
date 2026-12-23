const express = require('express');
const authenticate = require('../authenticate');
const { createRateLimiter } = require('../lib/rateLimit');
const pair = require('../services/pair');

const router = express.Router();
router.use(authenticate.verifyUser);

// A code is one of a billion; ten tries a quarter of an hour keeps it that way.
const codeLimit = createRateLimiter({ name: 'invite', windowMs: 15 * 60 * 1000, max: 10, keyFn: (req) => `invite:${req.user._id}` });

/** Runs one action and answers with what it returned, plus the pair as it is now when `fresh`. */
const handle = (action, { fresh = true } = {}) => async (req, res, next) => {
  try {
    const result = await action(req);
    res.status(200).json({ success: true, ...(fresh && (await pair.describe(req.user._id))), ...result });
  } catch (err) {
    next(err);
  }
};

router.get('/', handle(() => ({})));
router.post('/invite', handle((req) => pair.invite(req.user, req.body)));
router.get('/invite/:code', codeLimit, handle((req) => pair.preview(req.user._id, req.params.code), { fresh: false }));
router.post('/accept', codeLimit, handle((req) => pair.accept(req.user, req.body)));
router.post('/leave', handle((req) => pair.leave(req.user._id)));
router.post('/share', handle((req) => pair.share(req.user._id, req.body)));
router.post('/watched', handle((req) => pair.watched(req.user._id, req.body), { fresh: false }));
router.post('/unwatched', handle((req) => pair.unwatched(req.user._id, req.body), { fresh: false }));
router.post('/news', handle((req) => pair.answer(req.user._id, req.body)));

module.exports = router;
