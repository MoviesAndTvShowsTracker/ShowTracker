/** A whole long show can be logged in one go; everything else keeps the small default. */
const assert = require('assert');
// app.js connects as it loads. Never let a test reach a real database.
process.env.MONGODB_URI = 'mongodb://127.0.0.1:1/none';
process.env.JWT_SECRET = process.env.JWT_SECRET || 'test-secret';
process.env.SECRET_KEY = process.env.SECRET_KEY || 'test-secret';
const app = require('../app');

const episodes = Array.from({ length: 2500 }, (_, i) => ({
  seasonNumber: 1 + Math.floor(i / 50), episodeNumber: 1 + (i % 50), runtimeMinutes: 24,
  episodeName: `Episode with a fairly long name number ${i}`, tmdbEpisodeId: String(1000000 + i),
}));

(async () => {
  const server = app.listen(0);
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = async (path, body) => (await fetch(base + path, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })).status;
  try {
    const big = { tvId: '1', episodes };
    assert.ok(JSON.stringify(big).length > 300 * 1024, 'bigger than the default limit');
    assert.strictEqual(await post('/api/tv/episodes/mark-batch', big), 401, 'read, then asked to sign in');
    assert.strictEqual(await post('/api/tv/rewatch/mark-batch', big), 401);
    assert.strictEqual(await post('/users/login', big), 413, 'too big for anything else');
    console.log('body size: ok');
    process.exit(0);
  } catch (err) {
    console.error(err.message);
    process.exit(1);
  }
})();
