/**
 * The TV Time import adds to a diary and never erases it. Runs the real importer on a small
 * export, with the database and TMDB replaced by in-memory stand-ins.
 * Run: node backend-server/scripts/test-tvtime-merge.js
 */
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

const models = {
  Watch: require('../models/watch'),
  Favorite: require('../models/favorite'),
  Watchlist: require('../models/moviewatchlist'),
  FavoriteTv: require('../models/favoritefortv'),
  TvWatchlist: require('../models/tvwatchlist'),
  TvWatch: require('../models/tvwatch'),
  Episode: require('../models/tvEpisodeWatch'),
  Track: require('../models/tvShowTracking'),
  Session: require('../models/tvRewatchSession'),
  RewatchEpisode: require('../models/tvRewatchEpisode'),
};
const UNIQUE = {
  Episode: ['userFrom', 'tvId', 'seasonNumber', 'episodeNumber'],
  Track: ['userFrom', 'tvId'],
  Session: ['userFrom', 'tvId', 'sessionNumber'],
  RewatchEpisode: ['userFrom', 'sessionId', 'seasonNumber', 'episodeNumber'],
};

let ids = 0;
let writesLeft = Infinity;
const db = {};

function spend() {
  if (writesLeft <= 0) throw new Error('server stopped');
  writesLeft -= 1;
}

for (const [name, model] of Object.entries(models)) {
  db[name] = [];
  const match = (q) => db[name].filter((r) => Object.entries(q).every(([k, v]) => String(r[k]) === String(v)));
  const query = (result) => ({ select: () => query(result), sort: () => query(result), lean: () => query(result), then: (ok, no) => Promise.resolve(result).then(ok, no) });
  const insert = (doc) => {
    const key = UNIQUE[name];
    if (key && match(Object.fromEntries(key.map((k) => [k, doc[k]]))).length) {
      throw Object.assign(new Error(`duplicate ${name}`), { code: 11000 });
    }
    const row = { _id: `${name}${(ids += 1)}`, ...doc };
    db[name].push(row);
    return row;
  };
  // The daily tidy-up asks for stale shows with $or and saves each one; it checks the dates itself.
  model.find = (q) => query(q.$or
    ? match({ userFrom: q.userFrom, status: q.status }).map((r) => ({ ...r, async save() { Object.assign(r, { status: this.status }); } }))
    : match(q).map((r) => ({ ...r })));
  model.findOne = (q) => query(match(q).map((r) => ({ ...r }))[0] || null);
  model.create = async (doc) => { spend(); return insert(doc); };
  model.insertMany = async (docs) => { spend(); return docs.map(insert); };
  model.deleteMany = async (q) => { db[name] = db[name].filter((r) => !match(q).includes(r)); return {}; };
  model.updateOne = async (q, update, options = {}) => {
    spend();
    const [row] = match(q);
    if (row) Object.assign(row, update.$set);
    else if (options.upsert) insert({ ...q, ...update.$set, ...update.$setOnInsert });
  };
  model.bulkWrite = async (ops) => {
    for (const { updateOne } of ops) await model.updateOne(updateOne.filter, updateOne.update);
  };
}

// Silo: two seasons of three, all aired. Severance: on the watchlist only.
const SHOWS = {
  1: { id: 1, name: 'Silo', number_of_episodes: 6, seasons: [{ season_number: 1, episode_count: 3 }, { season_number: 2, episode_count: 3 }], last_episode_to_air: { season_number: 2, episode_number: 3 } },
  2: { id: 2, name: 'Severance', number_of_episodes: 9, seasons: [{ season_number: 1, episode_count: 9 }] },
};
const seasonOf = (n) => ({ episodes: [1, 2, 3].map((e) => ({ id: n * 100 + e, episode_number: e, name: `S${n}E${e}`, runtime: 50 })) });
require('../models/userStatsCache').updateOne = async () => {};
const tmdb = require('../lib/tmdb');
tmdb.getTvShow = async (id) => SHOWS[id];
tmdb.getTvSeason = async (id, n) => seasonOf(n);
const { TmdbMapper } = require('./tvtime-lib');
TmdbMapper.prototype.fetch = async (endpoint, params = {}) => {
  if (endpoint === '/find/901') return { tv_results: [SHOWS[1]] };
  if (endpoint === '/find/902') return { tv_results: [SHOWS[2]] };
  if (endpoint.startsWith('/find/')) return { tv_results: [] };
  if (endpoint === '/search/tv') return { results: [] };
  if (endpoint === '/search/movie') {
    const film = { Heat: 11, Arrival: 12, Mirror: 13 }[params.query];
    return { results: film ? [{ id: film, title: params.query, release_date: '1995-01-01' }] : [] };
  }
  const season = endpoint.match(/season\/(\d+)$/);
  return season ? seasonOf(Number(season[1])) : SHOWS[endpoint.split('/').pop()];
};

const { runTvTimeImport, progressSaver } = require('../services/tvtimeImport');

const EXPORT = {
  'tracking-prod-records-v2.csv': `key,series_name,s_id,season_number,episode_number,created_at
watch-episode-1,Silo,901,1,1,2023-05-01T20:00:00Z
watch-episode-2,Silo,901,1,2,2023-05-02T20:00:00Z
watch-episode-3,Silo,901,1,3,2023-05-03T20:00:00Z
watch-episode-4,Gone Show,999,1,1,2019-02-01T20:00:00Z
rewatch-episode-1,Silo,901,1,1,2024-01-01T20:00:00Z
rewatch-episode-2,Silo,901,1,2,2024-01-02T20:00:00Z
`,
  'tracking-prod-records.csv': `entity_type,type,uuid,movie_name,release_date,runtime,created_at
movie,watch,a,Heat,1995-12-15,10200,2022-03-05T21:00:00Z
movie,watch,b,Arrival,2016-11-11,6960,2021-03-05T21:00:00Z
movie,towatch,b,Arrival,2016-11-11,6960,2020-01-01T00:00:00Z
movie,towatch,c,Mirror,1975-01-01,6420,2020-01-01T00:00:00Z
`,
  'user_tv_show_data.csv': `tv_show_id,tv_show_name,nb_episodes_seen,is_followed,is_favorited
901,Silo,3,1,1
902,Severance,0,1,0
`,
};
const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'tvtime-merge-'));
for (const [name, text] of Object.entries(EXPORT)) fs.writeFileSync(path.join(dataDir, name), text);
process.on('exit', () => fs.rmSync(dataDir, { recursive: true, force: true }));

const run = (more = {}) => runTvTimeImport({ userId: 'me', dataDir, apiKey: 'x', replace: false, timeZone: 'UTC', ...more });
const reset = () => { for (const name of Object.keys(db)) db[name] = []; writesLeft = Infinity; };
const content = () => JSON.stringify(db);
const counts = () => Object.fromEntries(Object.entries(db).map(([k, v]) => [k, v.length]));
const FULL = { Watch: 2, Favorite: 0, Watchlist: 1, FavoriteTv: 1, TvWatchlist: 1, TvWatch: 0, Episode: 3, Track: 1, Session: 1, RewatchEpisode: 2 };

async function test(name, fn) {
  reset();
  try {
    await fn();
    console.log(`ok — ${name}`);
  } catch (err) {
    console.error(`FAIL — ${name}`);
    throw err;
  }
}

(async () => {
  await test('an empty diary gets everything', async () => {
    const report = await run();
    assert.deepStrictEqual(counts(), FULL);
    const [track] = db.Track;
    assert.deepStrictEqual(
      [track.status, track.watchedEpisodeCount, track.nextSeason, track.nextEpisode, track.nextEpisodeRuntime],
      ['watching', 3, 2, 1, 50]
    );
    assert.deepStrictEqual(report.summary, {
      titles: 5, minutes: 5 * 50 + 170 + 116, earliestYear: 2021, unmatched: ['Gone Show'],
    });
  });

  await test('importing again changes nothing', async () => {
    await run();
    const before = content();
    await run();
    assert.strictEqual(content(), before);
  });

  await test('an episode already logged keeps its date, rating and note', async () => {
    const mine = { _id: 'mine', userFrom: 'me', tvId: '1', seasonNumber: 1, episodeNumber: 2, watchedAt: new Date('2020-01-01'), rating: 9, note: 'wow' };
    db.Episode.push({ ...mine });
    await run();
    assert.strictEqual(db.Episode.length, 3);
    assert.deepStrictEqual(db.Episode.find((e) => e._id === 'mine'), mine);
  });

  await test('an episode marked as seen before Marquee gets its real day, and nothing else changes', async () => {
    db.Episode.push({ _id: 'mine', userFrom: 'me', tvId: '1', seasonNumber: 1, episodeNumber: 2, watchedAt: null, rating: 9 });
    await run();
    const row = db.Episode.find((e) => e._id === 'mine');
    assert.strictEqual(row.watchedAt.toISOString(), '2023-05-02T20:00:00.000Z');
    assert.strictEqual(row.rating, 9);
    assert.strictEqual(db.Episode.length, 3);
  });

  await test('what you were watching when TV Time ended is still on the go', async () => {
    const { autoPauseStaleTracks } = require('../services/tvTrackingMaintenance');
    await run();
    assert.strictEqual(db.Track[0].status, 'watching');
    await autoPauseStaleTracks('me', { force: true });
    assert.strictEqual(db.Track[0].status, 'watching', 'the daily tidy-up agrees');
    db.Track[0].keptAt = new Date('2024-05-01');
    await autoPauseStaleTracks('me', { force: true });
    assert.strictEqual(db.Track[0].status, 'paused', 'until you leave it for months');
  });

  await test('a show long untouched before TV Time ended is stopped, unless you picked it here', async () => {
    const file = path.join(dataDir, 'tracking-prod-records-v2.csv');
    const before = fs.readFileSync(file, 'utf8');
    fs.writeFileSync(file, `${before}watch-episode-9,Severance,902,1,1,2026-07-01T20:00:00Z\n`);
    try {
      await run();
      assert.deepStrictEqual(db.Track.map((t) => [t.tvId, t.status]), [['1', 'paused'], ['2', 'watching']]);
      reset();
      db.Track.push({ _id: 't', userFrom: 'me', tvId: '1', status: 'watching', watchedEpisodeCount: 0, lastWatchedAt: null });
      await run();
      assert.strictEqual(db.Track.find((t) => t.tvId === '1').status, 'watching');
    } finally {
      fs.writeFileSync(file, before);
    }
  });

  await test('a film on the same day is skipped, a different day is another watch', async () => {
    db.Watch.push(
      { _id: 'h', userFrom: 'me', movieId: '11', watchedAt: new Date('2022-03-05T08:00:00Z'), rating: 10 },
      { _id: 'a', userFrom: 'me', movieId: '12', watchedAt: new Date('2024-06-01T08:00:00Z'), rating: 8 }
    );
    await run();
    assert.strictEqual(db.Watch.filter((w) => w.movieId === '11').length, 1);
    const arrival = db.Watch.filter((w) => w.movieId === '12');
    assert.strictEqual(arrival.length, 2);
    // The older, imported one is the first watch.
    assert.strictEqual(arrival.find((w) => w._id === 'a').isRewatch, true);
    assert.strictEqual(arrival.find((w) => w._id === 'a').rating, 8);
  });

  await test('the show keeps its rating, and status follows all the episodes together', async () => {
    db.Track.push({ _id: 't', userFrom: 'me', tvId: '1', status: 'watching', rating: 7, watchedEpisodeCount: 3, timesCompleted: 0, lastWatchedAt: new Date('2025-01-01') });
    for (const e of [1, 2, 3]) db.Episode.push({ userFrom: 'me', tvId: '1', seasonNumber: 2, episodeNumber: e, watchedAt: new Date('2025-01-01') });
    await run();
    const [track] = db.Track;
    assert.deepStrictEqual(
      [track._id, track.rating, track.status, track.watchedEpisodeCount, track.nextSeason, track.timesCompleted],
      ['t', 7, 'completed', 6, null, 1]
    );
    assert.strictEqual(track.lastWatchedAt.toISOString().slice(0, 4), '2025');
  });

  await test('a stopped show stays stopped, and a rewatch in progress is left alone', async () => {
    db.Track.push({ _id: 't', userFrom: 'me', tvId: '1', status: 'dropped', watchedEpisodeCount: 0 });
    await run();
    assert.strictEqual(db.Track[0].status, 'dropped');
    reset();
    db.Track.push({ _id: 't', userFrom: 'me', tvId: '1', status: 'rewatching', activeRewatchSessionId: 's', nextSeason: 1, nextEpisode: 3, watchedEpisodeCount: 0 });
    await run();
    assert.deepStrictEqual(
      [db.Track[0].status, db.Track[0].activeRewatchSessionId, db.Track[0].nextSeason, db.Track[0].nextEpisode],
      ['rewatching', 's', 1, 3]
    );
  });

  await test('favourites and watchlist combine, and nothing seen goes back on the watchlist', async () => {
    db.FavoriteTv.push({ _id: 'f', userFrom: 'me', tvId: '1', favoritedAt: new Date('2020-01-01') });
    db.Watchlist.push({ _id: 'w', userFrom: 'me', movieId: '77' });
    db.Track.push({ _id: 't', userFrom: 'me', tvId: '2', status: 'watching', watchedEpisodeCount: 1 });
    await run();
    assert.strictEqual(db.FavoriteTv.length, 1);
    assert.strictEqual(db.FavoriteTv[0].favoritedAt.getFullYear() <= 2020, true);
    assert.deepStrictEqual(db.Watchlist.map((w) => w.movieId), ['77', '13']);
    assert.strictEqual(db.TvWatchlist.length, 0);
  });

  await test('stopped anywhere half way, a second import finishes the job', async () => {
    for (let stopAfter = 0; stopAfter < 10; stopAfter += 1) {
      reset();
      db.Watch.push({ _id: 'old', userFrom: 'me', movieId: '500', watchedAt: new Date('2020-01-01') });
      writesLeft = stopAfter;
      await run().catch((err) => assert.strictEqual(err.message, 'server stopped'));
      writesLeft = Infinity;
      await run();
      assert.deepStrictEqual(counts(), { ...FULL, Watch: 3 }, `stopped after ${stopAfter} writes`);
      assert.strictEqual(db.Track[0].watchedEpisodeCount, 3);
      assert.ok(db.Watch.some((w) => w._id === 'old'));
    }
  });

  await test('replace, asked for by name, still starts over', async () => {
    db.Watch.push({ _id: 'old', userFrom: 'me', movieId: '500' });
    db.Watch.push({ _id: 'theirs', userFrom: 'someone else', movieId: '500' });
    await run({ replace: true });
    assert.ok(!db.Watch.some((w) => w._id === 'old'));
    assert.ok(db.Watch.some((w) => w._id === 'theirs'));
  });

  await test('progress only goes forward and ends full', async () => {
    const seen = [];
    await run({ onProgress: (phase, p) => p && seen.push({ phase, ...p }) });
    seen.reduce((a, b) => { assert.ok(b.done >= a.done && b.titles >= a.titles, JSON.stringify([a, b])); return b; });
    const last = seen[seen.length - 1];
    assert.strictEqual(last.done, last.total);
    assert.strictEqual(last.titles, 5);
  });

  await test('progress is saved at most once a second, and at every new phase', async () => {
    let now = 0;
    const saved = [];
    const save = progressSaver((p) => saved.push(p), () => now);
    save('mapping_tv', { done: 1, total: 9, titles: 1 });
    now = 500; save('mapping_tv', { done: 2, total: 9, titles: 2 });
    now = 1100; save('mapping_tv', { done: 3, total: 9, titles: 3 });
    now = 1200; save('writing_tv', { done: 4, total: 9, titles: 3 });
    assert.deepStrictEqual(saved.map((p) => p.done), [1, 3, 4]);
    save('parsing');
    assert.deepStrictEqual(saved[3], { phase: 'parsing', done: 4, total: 9, titles: 3 });
  });

  console.log('All TV Time merge tests passed.');
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
