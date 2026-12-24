/**
 * Pure unit checks for multi-play film watch helpers (no DB).
 * Run: node backend-server/scripts/test-film-watch-plays.js
 */
const assert = require('assert');
const Watch = require('../models/watch');
const {
  summarizePlays,
  libraryFilmsFromPlays,
  sortPlaysNewestFirst,
  isValidClientId,
  addFilmPlay,
  removeClientPlay,
  dedupeFilms,
} = require('../services/filmWatchService');

function test(name, fn) {
  try {
    fn();
    console.log(`ok — ${name}`);
  } catch (err) {
    console.error(`FAIL — ${name}`);
    throw err;
  }
}

test('a film seen on no particular day is the oldest play, however lately it was saved', () => {
  const undated = { _id: 'u', movieId: '1', watchedAt: null, rating: 4, updatedAt: new Date('2026-12-01'), createdAt: new Date('2026-12-01') };
  const dated = { _id: 'd', movieId: '1', watchedAt: new Date('2020-01-01'), rating: 9 };
  assert.deepStrictEqual(sortPlaysNewestFirst([undated, dated]).map((p) => p._id), ['d', 'u']);
  assert.strictEqual(summarizePlays([undated, dated]).rating, 9);
  assert.strictEqual(dedupeFilms([undated, dated])[0]._id, 'd');
});

test('summarizePlays keeps newest date without inventing data', () => {
  const first = {
    _id: 'a',
    movieId: '1',
    watchedAt: new Date('2024-01-10T12:00:00Z'),
    rating: 8,
    isRewatch: false,
  };
  const second = {
    _id: 'b',
    movieId: '1',
    watchedAt: new Date('2026-11-22T18:00:00Z'),
    rating: null,
    isRewatch: true,
  };
  const summary = summarizePlays([first, second]);
  assert.strictEqual(summary.watchCount, 2);
  assert.strictEqual(summary.watched, true);
  assert.strictEqual(summary.isRewatch, true);
  assert.strictEqual(new Date(summary.watchedAt).toISOString(), '2026-11-22T18:00:00.000Z');
  assert.strictEqual(summary.rating, null);
  assert.strictEqual(summary.latestPlayId, 'b');
});

test('removing newest conceptually leaves first date (sort order)', () => {
  const first = {
    _id: 'a',
    movieId: '1',
    watchedAt: new Date('2024-01-10T12:00:00Z'),
    isRewatch: false,
  };
  const second = {
    _id: 'b',
    movieId: '1',
    watchedAt: new Date('2026-11-22T18:00:00Z'),
    isRewatch: true,
  };
  const remaining = sortPlaysNewestFirst([first, second]).slice(1);
  const summary = summarizePlays(remaining);
  assert.strictEqual(summary.watchCount, 1);
  assert.strictEqual(summary.isRewatch, false);
  assert.strictEqual(new Date(summary.watchedAt).toISOString(), '2024-01-10T12:00:00.000Z');
  assert.strictEqual(summary.latestPlayId, 'a');
});

test('libraryFilmsFromPlays collapses to one row with watchCount', () => {
  const plays = [
    {
      _id: 'b',
      movieId: '1',
      movieTitle: 'Inception',
      watchedAt: new Date('2026-11-22'),
      isRewatch: true,
    },
    {
      _id: 'a',
      movieId: '1',
      movieTitle: 'Inception',
      watchedAt: new Date('2024-01-10'),
      isRewatch: false,
    },
    {
      _id: 'c',
      movieId: '2',
      movieTitle: 'Dune',
      watchedAt: new Date('2025-06-01'),
      isRewatch: false,
    },
  ];
  const library = libraryFilmsFromPlays(plays);
  assert.strictEqual(library.length, 2);
  const inception = library.find((f) => f.movieId === '1');
  assert.strictEqual(inception.watchCount, 2);
  assert.strictEqual(inception.isRewatch, true);
  assert.strictEqual(new Date(inception.watchedAt).toISOString().startsWith('2026-11-22'), true);
});

test('isValidClientId takes a UUID and nothing else', () => {
  assert.strictEqual(isValidClientId('3F2504E0-4F89-41D3-9A0C-0305E82C3301'), true);
  for (const bad of [undefined, null, '', { $gt: '' }, ['3F2504E0-4F89-41D3-9A0C-0305E82C3301'], 'a'.repeat(200), 'hello']) {
    assert.strictEqual(isValidClientId(bad), false, JSON.stringify(bad));
  }
});

/** A stand-in for the collection, with the unique rule on (userFrom, clientId). */
function fakeWatch({ race = false } = {}) {
  const rows = [];
  const matches = (q) => rows.filter((r) => Object.entries(q).every(([k, v]) => String(r[k]) === String(v)));
  let hidden = race;
  const list = (found) => ({ select: () => list(found), lean: async () => found });
  return {
    rows,
    countDocuments: async (q) => matches(q).length,
    find: (q) => list(matches(q)),
    findOne: async (q) => {
      // The other request saved between our look-up and our insert.
      if (hidden) { hidden = false; return null; }
      return matches(q)[0] || null;
    },
    bulkWrite: async () => {},
    deleteOne: async (q) => { const at = rows.indexOf(matches(q)[0]); if (at >= 0) rows.splice(at, 1); },
    create: async (doc) => {
      if (doc.clientId && matches({ userFrom: doc.userFrom, clientId: doc.clientId }).length) {
        throw Object.assign(new Error('duplicate key'), { code: 11000 });
      }
      rows.push({ _id: String(rows.length + 1), ...doc });
      return rows[rows.length - 1];
    },
  };
}

/** Runs addFilmPlay against the stand-in. */
async function withFake(fake, run) {
  const names = ['countDocuments', 'find', 'findOne', 'bulkWrite', 'create', 'deleteOne'];
  const real = names.map((n) => Watch[n]);
  names.forEach((n) => { Watch[n] = fake[n]; });
  try { return await run(); } finally { names.forEach((n, i) => { Watch[n] = real[i]; }); }
}

(async () => {
  const id = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
  const film = { movieId: '1', movieTitle: 'Heat' };

  const twice = fakeWatch();
  await withFake(twice, async () => {
    const first = await addFilmPlay('u', { ...film, clientId: id });
    const again = await addFilmPlay('u', { ...film, clientId: id.toUpperCase() });
    assert.strictEqual(twice.rows.length, 1);
    assert.strictEqual(again.play._id, first.play._id);
    assert.strictEqual(again.summary.watchCount, 1);
    await addFilmPlay('someone else', { ...film, clientId: id });
    assert.strictEqual(twice.rows.length, 2, 'the id is only unique for one person');
  });
  console.log('ok — the same clientId logs once');

  const undone = fakeWatch();
  await withFake(undone, async () => {
    await addFilmPlay('u', { ...film, watchedAt: '2020-01-01T20:00:00Z' });
    await addFilmPlay('u', { ...film, clientId: id });
    const first = await removeClientPlay('u', '1', id);
    assert.strictEqual(first.summary.watchCount, 1);
    const again = await removeClientPlay('u', '1', id);
    assert.strictEqual(again.removed, null);
    assert.strictEqual(again.summary.watchCount, 1, 'taking it back twice leaves the older watch alone');
    await removeClientPlay('u', '1', 'nonsense');
    assert.strictEqual(undone.rows.length, 1);
  });
  console.log('ok — taking back a log twice removes only that log');

  const racing = fakeWatch({ race: true });
  racing.rows.push({ _id: 'x', userFrom: 'u', movieId: '1', clientId: id });
  await withFake(racing, async () => {
    const raced = await addFilmPlay('u', { ...film, clientId: id });
    assert.strictEqual(racing.rows.length, 1);
    assert.strictEqual(raced.play._id, 'x');
  });
  console.log('ok — two copies arriving together log once');

  const plain = fakeWatch();
  await withFake(plain, async () => {
    await addFilmPlay('u', film);
    await addFilmPlay('u', film);
    assert.strictEqual(plain.rows.length, 2);
  });
  console.log('ok — without a clientId every log counts, as before');

  console.log('All film watch play tests passed.');
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
