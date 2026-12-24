/**
 * Marking an episode, over HTTP on in-memory data.
 * Run: node backend-server/scripts/test-episode-log.js
 */
const assert = require('assert');
const tmdb = require('../lib/tmdb');
tmdb.getTvShow = async () => ({ seasons: [{ season_number: 1, episode_count: 3 }], last_episode_to_air: { season_number: 1, episode_number: 3 } });
tmdb.getTvSeason = async () => ({ episodes: [1, 2, 3].map((n) => ({ episode_number: n, name: `Part ${n}`, runtime: 40 + n })) });
const { start } = require('./local-app');

(async () => {
  const { person } = await start();
  const me = await person('Alex');
  const mark = (episodeNumber, extra) => me.post('/api/tv/episodes/mark', { tvId: '7', tvTitle: 'Seven', seasonNumber: 1, episodeNumber, ...extra });

  const first = await mark(1, { clientId: '11111111-1111-4111-8111-111111111111' });
  assert.strictEqual(first.status, 200);
  assert.strictEqual(first.body.added, true);
  assert.deepStrictEqual([first.body.tracking.nextEpisode, first.body.tracking.nextEpisodeName, first.body.tracking.watchedEpisodeCount], [2, 'Part 2', 1]);
  assert.deepStrictEqual([first.body.episodes.length, first.body.episodes[0].episodeName, first.body.episodes[0].runtimeMinutes], [1, 'Part 1', 41]);

  const again = await mark(1, { clientId: '22222222-2222-4222-8222-222222222222' });
  assert.deepStrictEqual([again.body.added, again.body.episodes.length], [false, 1], 'already in the diary');

  const missing = await mark(9);
  assert.deepStrictEqual([missing.status, missing.body.message], [400, "S1E9 isn't listed for this show."]);
  assert.strictEqual((await mark(2, { rating: 99 })).status, 400);

  const before = (await me.get('/api/tv/episodes/7')).body.episodes.length;
  for (const [path, body] of [['mark', {}], ['mark', { tvId: '7', seasonNumber: 1 }], ['mark-batch', { tvId: '7', episodes: [{}] }]]) {
    assert.strictEqual((await me.post(`/api/tv/episodes/${path}`, body)).status, 400, 'no episode named');
  }
  assert.strictEqual((await me.get('/api/tv/episodes/7')).body.episodes.length, before, 'and nothing saved');

  await mark(2);
  assert.strictEqual((await mark(3)).body.tracking.status, 'completed');

  const undone = await me.post('/api/tv/episodes/unmark', { tvId: '7', seasonNumber: 1, episodeNumber: 3 });
  assert.deepStrictEqual([undone.body.tracking.status, undone.body.tracking.nextEpisode], ['watching', 3]);
  console.log('ok episode-log');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
