/**
 * The whole library as one list (pure, no DB).
 * Run: node backend-server/scripts/test-library.js
 */
const assert = require('assert');
const { mergeLibrary } = require('../services/library');

function test(name, fn) {
  try {
    fn();
    console.log(`ok — ${name}`);
  } catch (err) {
    console.error(`FAIL — ${name}`);
    throw err;
  }
}

const none = {
  plays: [], tracks: [], filmWatchlist: [], tvWatchlist: [], filmFavourites: [], tvFavourites: [],
  meta: { movie: new Map(), tv: new Map() },
};
const merge = (some) => mergeLibrary({ ...none, ...some });
const day = (d) => new Date(`2026-12-${d}T20:00:00Z`);
const track = (tvId, status, more = {}) => ({ tvId, tvTitle: `Show ${tvId}`, status, lastWatchedAt: day('01'), ...more });

test('no diary is an empty list', () => assert.deepStrictEqual(merge({}), []));

test('a film watched twice, favourited and queued again is one item in three lists', () => {
  const items = merge({
    plays: [
      { movieId: '1', movieTitle: 'Heat', moviePosterImage: '/h.jpg', watchedAt: day('02'), rating: 8 },
      { movieId: '1', movieTitle: 'Heat', moviePosterImage: '/h.jpg', watchedAt: day('10'), rating: 9 },
    ],
    filmFavourites: [{ movieId: '1', movieTitle: 'Heat', favoritedAt: day('03') }],
    filmWatchlist: [{ movieId: ' 1', movieTitle: 'Heat', updatedAt: day('12') }],
    meta: { movie: new Map([['1', { releaseYear: 1995 }]]), tv: new Map() },
  });
  assert.deepStrictEqual(items, [{
    k: 'movie', id: '1', t: 'Heat', p: '/h.jpg', y: 1995, r: 9, n: 2,
    l: ['watchlist', 'watched', 'favourites'], at: day('12').toISOString(),
  }]);
});

test('show statuses map to lists', () => {
  const lists = Object.fromEntries(merge({
    tracks: ['watching', 'rewatching', 'completed', 'paused', 'dropped'].map((s, i) => track(String(i), s)),
  }).map((i) => [i.id, i.l]));
  assert.deepStrictEqual(lists, {
    0: ['watching'], 1: ['watching', 'watched'], 2: ['watched'], 3: ['paused'], 4: ['paused'],
  });
});

test('a tracked show leaves the watchlist, even with a stray space in its id', () => {
  const items = merge({
    tracks: [track('7', 'watching', { watchedEpisodeCount: 3, airedEpisodeCount: 10, totalEpisodes: 12, rating: 7 })],
    tvWatchlist: [{ tvId: ' 7 ', tvTitle: 'Show 7' }, { tvId: '8', tvTitle: 'Show 8', createdAt: day('05') }],
    tvFavourites: [{ tvId: '7 ', tvTitle: 'Show 7' }],
  });
  assert.strictEqual(items.length, 2);
  const seven = items.find((i) => i.id === '7');
  assert.deepStrictEqual([seven.l, seven.n, seven.of, seven.r], [['watching', 'favourites'], 3, 10, 7]);
  assert.deepStrictEqual(items.find((i) => i.id === '8').l, ['watchlist']);
});

test('unknown year and rating are null, and an unknown aired count falls back to the total', () => {
  const [item] = merge({ tracks: [track('9', 'watching', { totalEpisodes: 6 })] });
  assert.strictEqual(item.y, null);
  assert.strictEqual(item.r, null);
  assert.strictEqual(item.p, null);
  assert.deepStrictEqual([item.n, item.of], [0, 6]);
});

test('newest activity first, and rows without an id are skipped', () => {
  const items = merge({
    tracks: [track('1', 'watching', { lastWatchedAt: day('01') }), track('2', 'watching', { lastWatchedAt: day('09') }), track('', 'watching')],
    plays: [{ movieId: '3', movieTitle: 'A', watchedAt: day('05') }],
  });
  assert.deepStrictEqual(items.map((i) => i.id), ['2', '3', '1']);
});

test('2,000 titles merge quickly and stay under 400 KB', () => {
  const plays = Array.from({ length: 1400 }, (_, i) => ({ movieId: String(i), movieTitle: `A film with a fairly long title ${i}`, moviePosterImage: '/abcdefghijklmnopqrstuvwxyz1.jpg', watchedAt: day('05'), rating: 8 }));
  const tracks = Array.from({ length: 600 }, (_, i) => track(String(i), 'completed', { tvPosterImage: '/abcdefghijklmnopqrstuvwxyz1.jpg', watchedEpisodeCount: 60, airedEpisodeCount: 60 }));
  const start = process.hrtime.bigint();
  const items = merge({ plays, tracks });
  const ms = Number(process.hrtime.bigint() - start) / 1e6;
  const kb = JSON.stringify(items).length / 1024;
  console.log(`   ${ms.toFixed(1)} ms, ${kb.toFixed(0)} KB`);
  assert.strictEqual(items.length, 2000);
  assert.ok(ms < 100 && kb < 400);
});
