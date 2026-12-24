/* The diary, a month at a time, and removing exactly the log you picked. No DB: models are stand-ins. */
const assert = require('assert');
const Watch = require('../models/watch');
const Episode = require('../models/tvEpisodeWatch');
const Rewatch = require('../models/tvRewatchEpisode');
const Session = require('../models/tvRewatchSession');
const Track = require('../models/tvShowTracking');

const id = (n) => String(n).padStart(24, '0');
const ME = id(900);
let rows;
const models = { Watch, Episode, Rewatch, Session, Track };

function matches(row, q) {
  return Object.entries(q).every(([k, want]) => {
    const have = row[k] ?? null;
    if (want && typeof want === 'object' && !(want instanceof Date) && !want._bsontype) {
      return Object.entries(want).every(([op, v]) => {
        if (op === '$gte') return have && new Date(have) >= v;
        if (op === '$lt') return have && new Date(have) < v;
        if (op === '$ne') return have !== v;
        if (op === '$in') return v.map(String).includes(String(have));
        throw new Error(`stand-in can't do ${op}`);
      });
    }
    return String(have) === String(want);
  });
}
for (const [name, model] of Object.entries(models)) {
  const doc = (row) => row && Object.assign(Object.create({ save: async () => Object.assign(rows[name].find((r) => r._id === row._id), row) }), row);
  const query = (list, one) => {
    const q = {
      sort: (by) => {
        const [[key, way]] = Object.entries(by);
        list.sort((a, b) => (new Date(a[key] || 0) - new Date(b[key] || 0)) * way);
        return q;
      },
      limit: (n) => { list = list.slice(0, n); return q; },
      select: () => q,
      lean: () => q,
      then: (ok, no) => Promise.resolve(one ? doc(list[0]) || null : list.map(doc)).then(ok, no),
    };
    return q;
  };
  const found = (q) => rows[name].filter((r) => matches(r, q));
  model.find = (q) => query(found(q));
  model.findOne = (q) => query(found(q), true);
  model.distinct = async (key, q) => [...new Set(found(q).map((r) => r[key]))];
  model.countDocuments = async (q) => found(q).length;
  model.deleteOne = async (q) => { const [hit] = found(q); rows[name] = rows[name].filter((r) => r !== hit); return { deletedCount: hit ? 1 : 0 }; };
  model.deleteMany = async (q) => { const hits = found(q); rows[name] = rows[name].filter((r) => !hits.includes(r)); return { deletedCount: hits.length }; };
  model.updateOne = async (q, u) => { const [hit] = found(q); if (hit) Object.assign(hit, u.$set); };
  model.bulkWrite = async (ops) => { for (const { updateOne: o } of ops) await model.updateOne(o.filter, o.update); };
}

const { buildActivity, monthRange } = require('../services/diaryActivity');
const { removeLog } = require('../services/diaryRemove');

const film = (n, at, extra = {}) => ({ _id: id(n), userFrom: ME, movieId: '13', movieTitle: 'Heat', watchedAt: at && new Date(at), isRewatch: false, ...extra });
const ep = (n, e, at, extra = {}) => ({ _id: id(n), userFrom: ME, tvId: '1', seasonNumber: 1, episodeNumber: e, episodeName: `Ep ${e}`, watchedAt: at && new Date(at), ...extra });
const reset = (data) => {
  rows = { Watch: [], Episode: [], Rewatch: [], Session: [], Track: [{ _id: id(800), userFrom: ME, tvId: '1', tvTitle: 'Silo', status: 'watching', watchedEpisodeCount: 0, totalEpisodes: 10 }], ...data };
};

const tests = {
  'a month runs midnight to midnight where you are': () => {
    const { from, to } = monthRange('2026-12', 'America/New_York');
    assert.strictEqual(from.toISOString(), '2026-12-01T05:00:00.000Z');
    assert.strictEqual(to.toISOString(), '2027-01-01T05:00:00.000Z');
    // The clocks change in March.
    assert.strictEqual(monthRange('2026-03', 'America/New_York').to.toISOString(), '2026-04-01T04:00:00.000Z');
  },
  'the web says where it is in the address, the app in a header': async () => {
    const { route } = require('../routes/diary').stack.find((l) => l.route?.path === '/activity');
    const ask = (query, headers = {}) => new Promise((done, fail) => {
      const res = { status: () => res, json: (body) => done(body.items.map((i) => i.id)) };
      route.stack[route.stack.length - 1].handle({ query: { month: '2026-12', ...query }, headers, user: { _id: ME } }, res, fail);
    });
    reset({ Watch: [film(1, '2027-01-01T04:30:00Z')] });
    assert.deepStrictEqual(await ask({}), []);
    assert.deepStrictEqual(await ask({ tz: 'America/New_York' }), [id(1)]);
    assert.deepStrictEqual(await ask({}, { 'x-timezone': 'America/New_York' }), [id(1)]);
  },
  'nonsense months are refused': () => {
    for (const bad of ['', '2026-13', '2026-00', '26-1', '2026-12-01', { $gt: '' }, undefined]) assert.strictEqual(monthRange(bad, 'UTC'), null);
  },
  'a month has all of its logs, the late ones too, and no undated ones': async () => {
    reset({
      Watch: [film(1, '2027-01-01T04:30:00Z'), film(2, '2027-01-01T05:30:00Z'), film(3, '2026-12-01T04:59:00Z')],
      Episode: [ep(4, 1, null), ...Array.from({ length: 150 }, (_, i) => ep(10 + i, i + 2, '2026-12-05T20:00:00Z'))],
      Rewatch: [ep(500, 1, '2026-12-06T20:00:00Z', { sessionId: id(700) })],
    });
    const items = await buildActivity(ME, 60, monthRange('2026-12', 'America/New_York'));
    assert.strictEqual(items.length, 152);
    assert.strictEqual(items[0].id, id(1), 'newest first: 11:30 pm on the 31st');
    assert.deepStrictEqual([items[1].id, items[1].seasonNumber, items[1].episodeNumber], [`rewatch-${id(500)}`, 1, 1]);
    assert.strictEqual((await buildActivity(ME, 60)).length, 60, 'without a month it is the newest 60, as before');
  },
  'removing an older film watch leaves the newer one': async () => {
    reset({ Watch: [film(1, '2020-01-01'), film(2, '2026-12-01', { isRewatch: true })] });
    await removeLog(ME, { kind: 'film', id: id(1) });
    assert.deepStrictEqual(rows.Watch.map((r) => [r._id, r.isRewatch]), [[id(2), false]]);
  },
  "someone else's log can't be removed": async () => {
    reset({ Watch: [film(1, '2020-01-01', { userFrom: id(901) })] });
    await assert.rejects(removeLog(ME, { kind: 'film', id: id(1) }), { status: 404 });
    await assert.rejects(removeLog(ME, { kind: 'film', id: { $ne: null } }), { status: 404 });
    await assert.rejects(removeLog(ME, { kind: 'episode', id: 'rewatch-nope' }), { status: 404 });
    assert.strictEqual(rows.Watch.length, 1);
  },
  'removing the episode you just saw puts it back up next': async () => {
    reset({ Episode: [ep(1, 1, '2026-12-01'), ep(2, 2, '2026-12-02')] });
    Object.assign(rows.Track[0], { nextSeason: 1, nextEpisode: 3, watchedEpisodeCount: 2 });
    const { tracking } = await removeLog(ME, { kind: 'episode', id: id(2) });
    assert.deepStrictEqual([tracking.watchedEpisodeCount, tracking.nextSeason, tracking.nextEpisode, tracking.nextEpisodeName], [1, 1, 2, 'Ep 2']);
  },
  'removing an old episode leaves your place alone': async () => {
    reset({ Episode: [ep(1, 1, '2026-12-01'), ep(2, 2, '2026-12-02')] });
    Object.assign(rows.Track[0], { nextSeason: 1, nextEpisode: 3 });
    const { tracking } = await removeLog(ME, { kind: 'episode', id: id(1) });
    assert.strictEqual(tracking.nextEpisode, 3);
  },
  'removing the only episode starts the show over': async () => {
    reset({ Episode: [ep(1, 1, '2026-12-01')] });
    Object.assign(rows.Track[0], { nextSeason: 1, nextEpisode: 2 });
    const { tracking } = await removeLog(ME, { kind: 'episode', id: id(1) });
    assert.deepStrictEqual([tracking.watchedEpisodeCount, tracking.nextEpisode], [0, 1]);
  },
  'removing a rewatch leaves the first watch, and the other way round': async () => {
    const both = () => reset({
      Episode: [ep(1, 1, '2020-01-01', { note: 'Hooked.', rating: 9 })],
      Rewatch: [ep(500, 1, '2026-12-01', { sessionId: id(700) })],
      Session: [{ _id: id(700), userFrom: ME, tvId: '1', status: 'completed' }],
    });
    both();
    await removeLog(ME, { kind: 'episode', id: `rewatch-${id(500)}` });
    assert.deepStrictEqual([rows.Episode.length, rows.Rewatch.length, rows.Session.length], [1, 0, 0]);
    both();
    await removeLog(ME, { kind: 'episode', id: id(1) });
    assert.strictEqual(rows.Rewatch.length, 1, 'the rewatch stays');
    assert.deepStrictEqual([rows.Episode[0].watchedAt, rows.Episode[0].note, rows.Episode[0].rating], [null, '', null], 'still seen, no longer dated');
  },
};

(async () => {
  for (const [name, run] of Object.entries(tests)) {
    await run();
    console.log(`ok — ${name}`);
  }
})().catch((err) => { console.error(err); process.exit(1); });
