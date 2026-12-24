/**
 * "Just starting" on day one: a show with nothing watched yet stays in the diary. No DB.
 * Run: node backend-server/scripts/test-just-started.js
 */
const assert = require('assert');
const TvShowTracking = require('../models/tvShowTracking');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const tmdb = require('../lib/tmdb');
tmdb.getTvShow = async () => ({ seasons: [{ season_number: 1, episode_count: 2 }], last_episode_to_air: { season_number: 1, episode_number: 2 } });
tmdb.getTvSeason = async () => ({ episodes: [{ episode_number: 1, name: 'Pilot', runtime: 58 }, { episode_number: 2, name: 'Two', runtime: 50 }] });
const { resolveShowTracking, startedFields, IN_PROGRESS } = require('../services/tvTrackingService');
const { syncTrackingCounts } = require('../routes/tvtracking');

let row, deleted;
TvEpisodeWatch.find = () => ({ lean: async () => [] });
TvEpisodeWatch.distinct = async () => [];
TvShowTracking.findOne = async () => row;
TvShowTracking.deleteOne = async () => { deleted = true; };
const show = (over) => { deleted = false; row = { _id: 'x', tvId: '1', status: 'watching', watchedEpisodeCount: 1, save: async () => {}, ...over }; };

(async () => {
  const fields = await startedFields('1');
  assert.ok(fields.startedAt instanceof Date);
  assert.deepStrictEqual([fields.nextSeason, fields.nextEpisode, fields.nextEpisodeName, fields.nextEpisodeRuntime, fields.totalEpisodes], [1, 1, 'Pilot', 58, 2]);

  // Opening the show's page must not throw it away.
  show({ startedAt: new Date() });
  assert.strictEqual(await resolveShowTracking('u', '1'), row);
  assert.strictEqual(deleted, false);
  show({});
  assert.strictEqual(await resolveShowTracking('u', '1'), null);
  assert.strictEqual(deleted, true, 'old empty rows are still cleaned up');

  // Neither does undoing its first episode.
  show({ startedAt: new Date(), lastWatchedAt: new Date(), lastSeason: 1, lastEpisode: 1, nextEpisode: 2 });
  assert.strictEqual(await syncTrackingCounts('u', '1'), row);
  assert.deepStrictEqual([deleted, row.watchedEpisodeCount, row.nextEpisode, row.lastSeason, row.lastWatchedAt, row.status], [false, 0, 1, null, null, 'watching']);
  show({});
  assert.strictEqual(await syncTrackingCounts('u', '1'), null);
  assert.strictEqual(deleted, true);

  // Home and Up next ask for shows with episodes, or ones you said you're starting.
  assert.deepStrictEqual(IN_PROGRESS, { $or: [{ watchedEpisodeCount: { $gt: 0 } }, { startedAt: { $ne: null } }] });
  console.log('ok just-started');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
