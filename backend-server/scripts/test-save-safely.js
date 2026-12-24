/**
 * What the save routes promise a phone: a fault is never called the phone's fault, a mark never
 * rewrites a log, and an undo only takes back its own. No DB.
 * Run: node backend-server/scripts/test-save-safely.js
 */
const assert = require('assert');
const http = require('http');
const express = require('express');
const authenticate = require('../authenticate');
authenticate.verifyUser = (req, res, next) => { req.user = { _id: 'u' }; next(); };
const Watch = require('../models/watch');
const FilmList = require('../models/moviewatchlist');
const ShowList = require('../models/tvwatchlist');
const Episode = require('../models/tvEpisodeWatch');
const Track = require('../models/tvShowTracking');
require('../services/statsCache').invalidateUserStats = async () => {};
require('../services/mediaMeta').ensureMovieRuntime = async () => 100;
const tmdb = require('../lib/tmdb');
tmdb.getTvShow = async () => null;
tmdb.getTvSeason = async () => ({ episodes: [{ episode_number: 5, runtime: 47, name: 'Five' }] });
const { errorResponse } = require('../lib/errors');

const query = (result) => ({ select: () => query(result), sort: () => query(result), lean: () => query(result), then: (ok, no) => Promise.resolve(result).then(ok, no) });
require('../models/pair').findOne = () => query(null);
const plain = (v) => JSON.parse(JSON.stringify(v));

(async () => {
  const app = express();
  app.use(express.json());
  app.use('/watch', require('../routes/watch'));
  app.use('/films', require('../routes/moviewatchlist'));
  app.use('/shows', require('../routes/tvwatchlist'));
  app.use('/favs', require('../routes/favorites'));
  app.use('/tvfavs', require('../routes/favoritefortv'));
  app.use('/episodes', require('../routes/tvepisodes'));
  app.use((err, req, res, next) => { const { status, body } = errorResponse(err); res.status(status).json(body); });
  const server = http.createServer(app).listen(0);
  const send = async (path, body) => {
    const r = await fetch(`http://localhost:${server.address().port}${path}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json() };
  };

  // 1. The database fails while saving a film.
  const down = async () => { throw new Error('database down'); };
  const removed = [];
  for (const Model of [FilmList, ShowList]) {
    Model.deleteMany = async (q) => { removed.push(q); return { deletedCount: 2 }; };
    Model.findOneAndDelete = async (q) => { removed.push(q); return {}; };
    Model.findOneAndUpdate = down;
  }
  for (const name of ['favorite', 'favoritefortv']) {
    const Model = require(`../models/${name}`);
    Model.findOneAndUpdate = down;
    Model.findOneAndDelete = down;
    Model.deleteMany = down;
  }
  Track.findOne = async () => null;
  for (const Model of [Track, Episode]) Model.distinct = async () => [];
  Watch.countDocuments = down;
  Watch.find = () => { throw new Error('database down'); };
  Watch.findOne = down;
  assert.strictEqual((await send('/watch/addToWatch', { movieId: '7' })).status, 500, 'a fault here is not a refusal');
  assert.strictEqual(removed.length, 0, 'still on the watchlist until it is logged');
  assert.strictEqual((await send('/watch/removeFromWatched', { movieId: '7' })).status, 500);
  assert.strictEqual((await send('/watch/addToWatch', { movieId: '7', rating: 99 })).status, 400, 'a bad rating is');
  assert.strictEqual((await send('/watch/addToWatch', {})).status, 400, 'a film has to be named');
  for (const [path, body] of [['/films', { movieId: '7' }], ['/shows', { tvId: '7' }]]) {
    assert.strictEqual((await send(`${path}/addToWatchlist`, body)).status, 500, path);
  }
  for (const [path, body] of [['/favs', { movieId: '7' }], ['/tvfavs', { tvId: '7' }]]) {
    assert.strictEqual((await send(`${path}/addToFavorite`, body)).status, 500, path);
    assert.strictEqual((await send(`${path}/removeFromFavorite`, body)).status, 500, path);
  }

  // 2. Every copy of a title leaves the watchlist.
  let gone = [];
  for (const Model of [FilmList, ShowList]) {
    Model.deleteMany = async (q) => { gone.push(q); return { deletedCount: 2 }; };
    Model.findOneAndDelete = down;
  }
  assert.strictEqual((await send('/films/removeFromWatchlist', { movieId: 7 })).status, 200);
  assert.strictEqual((await send('/shows/removeFromWatchlist', { tvId: 8 })).status, 200);
  assert.deepStrictEqual(gone, [{ movieId: '7', userFrom: 'u' }, { tvId: '8', userFrom: 'u' }]);

  // 3. Rating a film log by the id the phone gave it.
  const cid = '0b7a3f58-6f0c-4b52-9f3e-1c8f0a7f2d11';
  const play = { _id: 'p1', userFrom: 'u', movieId: '7', clientId: cid, watchedAt: new Date('2026-12-01'), async save() {} };
  Watch.findOne = async (q) => (q.clientId === cid && q.userFrom === 'u' ? play : null);
  Watch.find = () => query([play]);
  const rated = await send('/watch/play/update', { clientId: cid, rating: 4.5, note: 'Good' });
  assert.strictEqual(rated.status, 200);
  assert.deepStrictEqual([play.rating, play.note], [9, 'Good']);
  assert.strictEqual((await send('/watch/play/update', { clientId: 'nope', rating: 4 })).status, 400);

  // 4. Marking an episode never rewrites a log, and undoing takes back only what this phone added.
  const old = { userFrom: 'u', tvId: '9', seasonNumber: 1, episodeNumber: 5, watchedAt: '2026-01-01T00:00:00.000Z', rating: 9, note: 'Wow' };
  let rows = [{ ...old }];
  const hit = (q) => rows.filter((r) => Object.entries(q).every(([k, v]) => String(r[k]) === String(v)));
  Episode.findOneAndUpdate = async (q, u) => {
    let [row] = hit(q);
    if (!row) { row = { ...q, ...plain(u.$setOnInsert || {}) }; rows.push(row); }
    const { $set, $setOnInsert, ...rest } = u;
    return Object.assign(row, plain($set || {}), plain(rest));
  };
  Episode.find = (q) => query(hit(q).map((r) => ({ ...r, _id: rows.indexOf(r) })));
  Episode.deleteMany = async (q) => {
    const ids = q._id && q._id.$in;
    const doomed = ids ? rows.filter((r, i) => ids.includes(i)) : hit(q);
    rows = rows.filter((r) => !doomed.includes(r));
    return { deletedCount: doomed.length };
  };
  Track.updateOne = async () => ({});
  Track.findOne = async () => null;
  const mark = { tvId: '9', seasonNumber: 1, episodeNumber: 5, clientId: cid };
  const again = await send('/episodes/mark', mark);
  assert.strictEqual(again.status, 200, JSON.stringify(again.body));
  assert.strictEqual(again.body.added, false);
  assert.deepStrictEqual([rows[0].watchedAt, rows[0].rating, rows[0].note], [old.watchedAt, 9, 'Wow']);
  await send('/episodes/unmark', mark);
  assert.strictEqual(rows.length, 1, 'someone else logged that one');

  rows = [];
  assert.strictEqual((await send('/episodes/mark', mark)).body.added, true);
  assert.strictEqual((await send('/episodes/mark', mark)).body.added, true, 'sent twice, still ours');
  assert.deepStrictEqual([rows.length, rows[0].runtimeMinutes, rows[0].episodeName], [1, 47, 'Five'], 'the length is filled in here');
  await send('/episodes/unmark', mark);
  assert.strictEqual(rows.length, 0);

  rows = [{ ...old }];
  await send('/episodes/unmark', { tvId: '9', seasonNumber: 1, episodeNumber: 5 });
  assert.strictEqual(rows.length, 0, 'older apps still take back by number');

  server.close();
  console.log('ok save-safely');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
