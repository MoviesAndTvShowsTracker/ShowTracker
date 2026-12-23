var express = require('express');
var router = express.Router();
const { cleanCode } = require('../services/pair');
const { invitePage } = require('../services/invitePage');

/* GET home page. */
router.get('/', function(req, res) {
  res.status(200).json({ ok: true, service: 'marquee-api' });
});

/** Where an invite sent in a message leads. Says nothing about who sent it. */
router.get('/with/:code', function(req, res, next) {
  const code = cleanCode(req.params.code);
  if (!code) return next();
  res.type('html').send(invitePage(code));
});

module.exports = router;
