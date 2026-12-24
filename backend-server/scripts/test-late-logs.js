/**
 * Logs sent late or twice by a phone that lost its signal. No DB.
 * Run: node backend-server/scripts/test-late-logs.js
 */
const assert = require('assert');
const http = require('http');
const express = require('express');
const authenticate = require('../authenticate');
authenticate.verifyUser = (req, res, next) => { req.user = { _id: 'u' }; next(); };
const Film = require('../models/moviewatchlist');
const Show = require('../models/tvwatchlist');
const Track = require('../models/tvShowTracking');
const { batchEpisodeUpdate } = require('../services/tvTrackingService');

const day = new Date('2026-12-01T20:00:00Z');
assert.strictEqual(batchEpisodeUpdate('u', '1', {}, { watchedAt: day }).$setOnInsert.watchedAt, day, 'the day it was watched, not sent');
assert.strictEqual(batchEpisodeUpdate('u', '1', {}, { watchedAt: day, undated: true }).$setOnInsert.watchedAt, null);

const rows = [];
for (const Model of [Film, Show]) {
  Model.findOneAndUpdate = async (key, data, options) => {
    assert.strictEqual(options.upsert, true);
    const found = rows.find((r) => Object.keys(key).every((k) => r[k] === key[k]));
    if (found) Object.assign(found, data); else rows.push({ ...key, ...data });
  };
  Model.prototype.save = async function save() { rows.push(this.toObject()); };
}
Track.findOne = async () => null;
Track.distinct = async () => [];

(async () => {
  const app = express();
  app.use(express.json());
  app.use('/films', require('../routes/moviewatchlist'));
  app.use('/shows', require('../routes/tvwatchlist'));
  const server = http.createServer(app).listen(0);
  const send = (path, body) => fetch(`http://localhost:${server.address().port}${path}/addToWatchlist`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  }).then((r) => r.status);
  for (let i = 0; i < 2; i += 1) {
    assert.strictEqual(await send('/films', { movieId: '7', movieTitle: 'Heat', userFrom: 'someone else' }), 200);
    assert.strictEqual(await send('/shows', { tvId: '8', tvTitle: 'Silo' }), 200);
  }
  assert.strictEqual(rows.length, 2, 'sent twice, saved once');
  assert.ok(rows.every((r) => r.userFrom === 'u'));
  assert.strictEqual(await send('/films', {}), 400, 'a title has to be named');
  assert.strictEqual(await send('/shows', {}), 400);
  assert.strictEqual(rows.length, 2);
  server.close();
  console.log('ok late-logs');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
