/* "Up next" stays right, and a big diary stays cheap. Whole requests on in-memory data. */
process.env.TMDB_API_KEY = 'x';
const assert = require('assert');
const { Model } = require('mongoose');
const tmdb = require('../lib/tmdb');
let down = false;
const seasons = [1, 2, 3].map((n) => ({ season_number: n, episode_count: 3 }));
tmdb.getTvShow = async () => (down ? null : { seasons, last_episode_to_air: { season_number: 3, episode_number: 3 } });
tmdb.getTvSeason = async (id, n) => (down ? null : { season_number: n, episodes: [1, 2, 3].map((e) => ({ season_number: n, episode_number: e, name: `S${n}E${e}`, runtime: 40 })) });
const { start } = require('./local-app');
const Episode = require('../models/tvEpisodeWatch');
const Track = require('../models/tvShowTracking');
const Stats = require('../models/userStatsCache');
const { buildWeekRecap } = require('../services/weekRecap');
const { dateKeyInZone } = require('../services/statsCalendar');

const season = (n, list = [1, 2, 3]) => list.map((e) => ({ seasonNumber: n, episodeNumber: e, episodeName: `S${n}E${e}`, runtimeMinutes: 40 }));
const all = [...season(1), ...season(2), ...season(3)];
const at = (t) => t && [t.status, t.nextSeason ?? null, t.nextEpisode ?? null];

(async () => {
  Model.insertMany = async function insertMany(docs) { for (const d of docs) await this.create(d); };
  const { person, server, mongo } = await start();
  const me = await person('A');
  const state = async (id) => (await me.get(`/api/me/tv/${id}`)).body;
  const watch = (tvId, episodes) => me.post('/api/tv/episodes/mark-batch', { tvId, tvTitle: 'Silo', episodes });

  // Taking back a season puts its first episode up next, not its last.
  await watch('1', [...season(1), ...season(2)]);
  let res = await me.post('/api/tv/rewatch/undo-play-batch', { tvId: '1', episodes: season(2) });
  assert.deepStrictEqual(at(res.body.tracking), ['watching', 2, 1]);
  assert.strictEqual(res.body.tracking.watchedEpisodeCount, 3);

  // Taking one out of the middle of a finished show leaves that one to watch.
  await watch('2', all);
  assert.deepStrictEqual(at((await state('2')).tracking), ['completed', null, null]);
  res = await me.post('/api/tv/rewatch/undo-play', { tvId: '2', seasonNumber: 1, episodeNumber: 2 });
  assert.deepStrictEqual(at(res.body.tracking), ['watching', 1, 2]);

  // A rewatch keeps its place when the phone doesn't say what's next: at a season's end, and after a take back.
  await watch('3', all);
  await me.post('/api/tv/rewatch/start', { tvId: '3', totalEpisodes: 9, airedEpisodeCount: 9 });
  res = await me.post('/api/tv/rewatch/mark-batch', { tvId: '3', episodes: season(1) });
  assert.deepStrictEqual(at(res.body.tracking), ['rewatching', 2, 1]);
  res = await me.post('/api/tv/rewatch/unmark-batch', { tvId: '3', episodes: season(1, [3]) });
  assert.deepStrictEqual(at(res.body.tracking), ['rewatching', 1, 3]);
  down = true;
  res = await me.post('/api/tv/rewatch/unmark-batch', { tvId: '3', episodes: season(1, [2]) });
  assert.deepStrictEqual(at(res.body.tracking), ['rewatching', 1, 3], 'without TMDB it keeps what it had');
  down = false;

  // Logging a first watch, or pausing, doesn't end the rewatch.
  await me.post('/api/tv/episodes/mark', { tvId: '3', seasonNumber: 1, episodeNumber: 1 });
  assert.strictEqual((await state('3')).tracking.status, 'rewatching');
  await me.post('/api/tv/tracking/stop', { tvId: '3' });
  res = await me.post('/api/tv/tracking/resume', { tvId: '3' });
  assert.strictEqual(res.body.tracking.status, 'rewatching');
  assert.strictEqual((await me.post('/api/tv/tracking/stop', { tvId: '3', status: 'nonsense' })).status, 400);
  assert.strictEqual((await me.post('/api/tv/watchlist/addToWatchlist', { tvId: '3' })).status, 400, 'already in your library');

  // Without TMDB or a word from the phone, the episode just watched isn't still up next.
  await watch('4', season(1, [1]));
  down = true;
  res = await me.post('/api/tv/episodes/mark', { tvId: '4', seasonNumber: 1, episodeNumber: 2 });
  assert.deepStrictEqual(at(res.body.tracking), ['watching', null, null]);
  assert.strictEqual(res.body.tracking.totalEpisodes, 9, 'what we knew of its length stays');
  down = false;

  // Watching a show you'd dropped picks it up again.
  await me.post('/api/tv/tracking/stop', { tvId: '4', status: 'dropped' });
  res = await me.post('/api/tv/episodes/mark', { tvId: '4', seasonNumber: 1, episodeNumber: 3 });
  assert.deepStrictEqual(at(res.body.tracking), ['watching', 2, 1]);

  // A show saved long ago with a space in its id is still found, and its episodes can go.
  mongo.rowsOf(Track).push(new Track({ userFrom: me.id, tvId: ' 77 ', status: 'watching', watchedEpisodeCount: 1 }).toObject());
  mongo.rowsOf(Episode).push(new Episode({ userFrom: me.id, tvId: ' 77 ', seasonNumber: 1, episodeNumber: 1 }).toObject());
  assert.strictEqual((await state('77')).tracking.watchedEpisodeCount, 1);
  await me.post('/api/tv/episodes/unmark', { tvId: '77', seasonNumber: 1, episodeNumber: 1 });
  assert.strictEqual(mongo.rowsOf(Episode).some((r) => r.tvId === ' 77 '), false);

  // Opening a show you've never watched doesn't read the rest of your diary.
  let read = 0;
  const { find } = Model;
  Model.find = function counted(q) { const query = find.call(this, q), { run } = query; query.run = async () => { const out = await run(); read += out.length; return out; }; return query; };
  await state('999');
  Model.find = find;
  assert.strictEqual(read, 0, `read ${read} rows`);

  // On Monday, last week's saved numbers aren't this week's.
  const zone = 'UTC', now = new Date();
  const saved = (today) => ({ userFrom: me.id, builtAt: now, stats: { timeZone: zone, activity: { streak: 9 }, week: { episodeCount: 42 }, house: { today } } });
  Model.aggregate = async () => [];
  mongo.rowsOf(Stats).push({ ...saved(dateKeyInZone(now, zone)) });
  assert.strictEqual((await buildWeekRecap(me.id, { timeZone: zone })).episodesThisWeek, 42);
  mongo.rowsOf(Stats)[0] = { ...saved('2020-01-01') };
  assert.strictEqual((await buildWeekRecap(me.id, { timeZone: zone })).cached, false);

  server.close();
  console.log('up next: all passed');
  process.exit(0);
})().catch((err) => { console.error(err); process.exit(1); });
