/**
 * Films and episodes watched before Marquee have no date: they count, but never on a day. No DB.
 * Run: node backend-server/scripts/test-undated-episodes.js
 */
const assert = require('assert');
const Watch = require('../models/watch');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const TvShowTracking = require('../models/tvShowTracking');
const TvRewatchEpisode = require('../models/tvRewatchEpisode');
const setDefaultsOnInsert = require('mongoose/lib/helpers/setDefaultsOnInsert');
const { batchEpisodeUpdate } = require('../services/tvTrackingService');
const { buildActivity } = require('../services/diaryActivity');
const { getEpisodePlayCounts } = require('../services/tvRewatchService');
const { buildStatsRanges } = require('../services/statsRanges');
const { periodBounds } = require('../services/statsCalendar');

const createdAt = new Date('2026-12-20T10:00:00Z');
const dated = { _id: 'd', tvId: '1', seasonNumber: 1, episodeNumber: 2, runtimeMinutes: 50, watchedAt: new Date('2026-12-19T20:00:00Z'), createdAt, updatedAt: createdAt };
const undated = { _id: 'u', tvId: '1', seasonNumber: 1, episodeNumber: 1, runtimeMinutes: 40, watchedAt: null, createdAt, updatedAt: createdAt };

/** Honours the { watchedAt: { $ne: null } } filter, like the database. */
const rows = (all) => (q = {}) => {
  const found = all.filter((r) => !(q.watchedAt && '$ne' in q.watchedAt) || r.watchedAt);
  const chain = { select: () => chain, sort: () => chain, limit: () => chain, lean: async () => found, then: (ok) => Promise.resolve([...found]).then(ok) };
  return chain;
};
Watch.find = rows([{ _id: 'f', movieId: '9', movieTitle: 'Heat', watchedAt: null, createdAt, updatedAt: createdAt }]);
TvEpisodeWatch.find = rows([undated, dated]);
TvRewatchEpisode.find = rows([]);
TvShowTracking.find = rows([{ tvId: '1', tvTitle: 'Silo' }]);

(async () => {
  // Saving: null on new rows only, and an existing date is never touched.
  const ep = { seasonNumber: 1, episodeNumber: 1, episodeName: 'Freedom Day', runtimeMinutes: 60 };
  const update = batchEpisodeUpdate('u', '1', ep, { undated: true });
  assert.strictEqual(update.$setOnInsert.watchedAt, null);
  assert.ok(!('watchedAt' in update.$set));
  const saved = setDefaultsOnInsert({ tvId: '1' }, TvEpisodeWatch.schema, update, { upsert: true });
  assert.strictEqual(saved.$setOnInsert.watchedAt, null, 'the model default (now) must not replace it');
  assert.ok(batchEpisodeUpdate('u', '1', ep).$setOnInsert.watchedAt instanceof Date);

  // Recently logged
  const activity = await buildActivity('u', 10);
  assert.deepStrictEqual(activity.map((a) => a.id), ['d']);

  // Show page: seen once, with no date
  const { plays, playDates } = await getEpisodePlayCounts('u', '1');
  assert.deepStrictEqual(plays, { '1-1': 1, '1-2': 1 });
  assert.deepStrictEqual(Object.keys(playDates), ['1-2']);

  // Stats: in all-time totals, on no day
  const episodes = [undated, dated];
  const stats = buildStatsRanges({
    episodes, episodePlays: episodes, rawFilms: [], tracks: [], filmMetaMap: new Map(), tvMetaMap: new Map(),
    timeZone: 'UTC', bounds: periodBounds('UTC', new Date('2026-12-20T12:00:00Z')),
  });
  assert.deepStrictEqual([stats.all.totals.episodeCount, stats.all.totals.tvMins, stats.all.totals.activeDays], [2, 90, 1]);
  assert.strictEqual(stats.all.trend.buckets.reduce((n, b) => n + b.plays, 0), 1);
  for (const range of ['week', 'month', 'year']) assert.strictEqual(stats[range].totals.episodeCount, 1, range);

  // Only undated episodes: totals, and nothing breaks
  const only = buildStatsRanges({
    episodes: [undated], episodePlays: [undated], rawFilms: [], tracks: [], filmMetaMap: new Map(), tvMetaMap: new Map(),
    timeZone: 'UTC', bounds: periodBounds('UTC', new Date('2026-12-20T12:00:00Z')),
  });
  assert.deepStrictEqual([only.all.totals.episodeCount, only.all.totals.activeDays, only.all.biggestNight], [1, 0, null]);

  console.log('undated episodes: all passed');
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
