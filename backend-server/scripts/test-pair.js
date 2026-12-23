/**
 * Watching with someone: two people over HTTP on in-memory data.
 * Run: node backend-server/scripts/test-pair.js
 */
const assert = require('assert');
const tmdb = require('../lib/tmdb');
let tmdbDown = false;
tmdb.getTvShow = async () => (tmdbDown ? null : { seasons: [{ season_number: 1, episode_count: 4 }], last_episode_to_air: { season_number: 1, episode_number: 4 } });
tmdb.getTvSeason = async () => (tmdbDown ? null : { episodes: [1, 2, 3, 4].map((n) => ({ episode_number: n, name: `Part ${n}`, runtime: 40 })) });
const { start } = require('./local-app');
const Pair = require('../models/pair');
const Watch = require('../models/tvEpisodeWatch');
const Tracking = require('../models/tvShowTracking');

const eq = assert.deepStrictEqual;
let n = 0;
const uuid = () => `00000000-0000-4000-8000-${String(n += 1).padStart(12, '0')}`;

(async () => {
  const { base, person, mongo } = await start();
  const log = (who, tvId, episodeNumber, extra = {}) => who.post('/api/tv/episodes/mark', { tvId, tvTitle: `Show ${tvId}`, tvPosterImage: `/p${tvId}.jpg`, seasonNumber: 1, episodeNumber, ...extra });
  const pairOf = async (who) => (await who.get('/api/pair')).body;
  const showOf = async (who, tvId) => (await pairOf(who)).shows.find((s) => s.tvId === tvId);
  const rowsOf = (who, tvId) => mongo.rowsOf(Watch).filter((r) => String(r.userFrom) === String(who.id) && r.tvId === tvId);
  const together = async (names = ['Alex', 'Sam'], shows = ['1', '2']) => {
    const [a, b] = [await person(names[0]), await person(names[1])];
    for (const id of shows) await log(a, id, 1);
    const { body } = await a.post('/api/pair/invite', { tvIds: shows });
    eq((await b.post('/api/pair/accept', { code: body.code })).status, 200);
    return [a, b];
  };

  // --- Inviting and joining
  {
    const [alex, sam, kim] = [await person('Alex'), await person('Sam'), await person('Kim')];
    eq((await pairOf(alex)).status, 'none');
    eq((await alex.post('/api/pair/invite', { tvIds: [] })).status, 400);
    eq((await alex.post('/api/pair/invite', { tvIds: ['99'] })).status, 400, 'only shows in your diary');
    await log(alex, '1', 1, { rating: 4, note: 'a secret note' });
    await log(alex, '2', 1);
    const sent = await alex.post('/api/pair/invite', { tvIds: ['1', '2', '99'] });
    eq(sent.status, 200);
    assert.match(sent.body.code, /^[A-HJ-NP-Z2-9]{6}$/, 'no letters that look like numbers');
    eq([sent.body.status, sent.body.shows.map((s) => s.title)], ['waiting', ['Show 1', 'Show 2']]);
    const hours = (new Date(sent.body.expiresAt) - Date.now()) / 36e5;
    assert.ok(hours > 23.9 && hours <= 24);

    const typed = ` ${sent.body.code.slice(0, 3).toLowerCase()}-${sent.body.code.slice(3)} `;
    const seen = await sam.get(`/api/pair/invite/${encodeURIComponent(typed)}`);
    eq([seen.status, seen.body.name, seen.body.shows.length], [200, 'Alex', 2]);
    eq((await alex.post('/api/pair/accept', { code: sent.body.code })).status, 400, 'not your own');
    eq((await sam.post('/api/pair/accept', { code: 'ZZZZZZ' })).status, 404);

    // Sam has an invite of their own out, and takes Alex's instead.
    await log(sam, '1', 1);
    await sam.post('/api/pair/invite', { tvIds: ['1'] });
    const both = await Promise.all([sam, kim].map((p) => p.post('/api/pair/accept', { code: sent.body.code })));
    eq(both.map((r) => r.status).sort(), [200, 404], 'one seat, one person');
    eq(mongo.rowsOf(Pair).filter((p) => p.people.some((x) => String(x) === String(alex.id))).length, 1);
    const winner = both[0].status === 200 ? sam : kim, loser = winner === sam ? kim : sam;
    eq([(await pairOf(winner)).name, (await pairOf(alex)).status, (await pairOf(alex)).code], ['Alex', 'on', undefined]);
    eq((await alex.post('/api/pair/invite', { tvIds: ['1'] })).status, 409, 'one person at a time');
    await loser.post('/api/pair/leave');
    await log(loser, '1', 1);
    const other = (await loser.post('/api/pair/invite', { tvIds: ['1'] })).body.code;
    const taken = await winner.post('/api/pair/accept', { code: other });
    eq([taken.status, taken.body.message], [409, "You're already watching with Alex. Stop that first."]);

    // Nothing private crosses over.
    const wire = JSON.stringify(await pairOf(winner));
    for (const secret of ['secret note', 'watchedAt', 'email', 'example.com', String(alex.id)]) assert.ok(!wire.includes(secret), `${secret} stays home`);
  }

  // --- An invite runs out
  {
    const [alex, sam] = [await person('Alex'), await person('Sam')];
    await log(alex, '1', 1);
    const { code } = (await alex.post('/api/pair/invite', { tvIds: ['1'] })).body;
    mongo.rowsOf(Pair).find((p) => p.code === code).expiresAt = new Date(Date.now() - 1000);
    eq((await sam.get(`/api/pair/invite/${code}`)).status, 404);
    eq((await sam.post('/api/pair/accept', { code })).status, 404);
    eq((await pairOf(alex)).status, 'none');
    eq((await alex.post('/api/pair/invite', { tvIds: ['1'] })).status, 200, 'and you can send another');
  }

  // --- Names: asked for only when the account has none
  {
    const [nobody, sam] = [await person(''), await person('Sam')];
    await log(nobody, '1', 1);
    const { code } = (await nobody.post('/api/pair/invite', { tvIds: ['1'], name: `  ${'Robin'.padEnd(80, 'n')} ` })).body;
    eq((await sam.post('/api/pair/accept', { code, name: 'Other' })).body.name.length, 40);
    eq((await pairOf(nobody)).name, 'Sam', 'a name you have is never replaced');
  }

  // --- How far each of you is
  {
    const [alex, sam] = await together();
    await log(sam, '1', 1, { rating: 3 });
    await log(sam, '1', 2, { rating: 5 });
    const show = await showOf(alex, '1');
    eq([show.sharing, show.mine.seen, show.theirs.seen], ['both', ['1-1'], ['1-1', '1-2']]);
    eq([show.mine.next, show.theirs.next], [{ season: 1, episode: 2, name: 'Part 2' }, { season: 1, episode: 3, name: 'Part 3' }]);
    eq(show.theirs.ratings, { '1-1': 6 }, 'a rating waits until you have seen it');
    await log(alex, '1', 2);
    eq((await showOf(alex, '1')).theirs.ratings, { '1-1': 6, '1-2': 10 });
    eq((await showOf(sam, '2')).mine, { next: { season: 1, episode: 1, name: null }, rewatching: false, seen: [] }, "a show they haven't started");
    for (const e of [3, 4]) await log(alex, '1', e);
    eq((await showOf(alex, '1')).mine.next, null, 'finished');
  }

  // --- Sharing another show takes two
  {
    const [alex, sam] = await together();
    await log(sam, '3', 1);
    eq((await sam.post('/api/pair/share', { tvId: '9', on: true })).status, 400);
    await sam.post('/api/pair/share', { tvId: '3', on: true });
    const asked = await showOf(alex, '3');
    eq(asked, { tvId: '3', title: 'Show 3', poster: '/p3.jpg', sharing: 'them' }, 'no progress until both say yes');
    eq((await showOf(sam, '3')).sharing, 'me');
    eq((await alex.post('/api/pair/watched', { tvId: '3', seasonNumber: 1, episodeNumber: 1 })).status, 409);
    await alex.post('/api/pair/share', { tvId: '3', on: true });
    eq((await showOf(alex, '3')).sharing, 'both');
    await alex.post('/api/pair/share', { tvId: '3', on: false });
    eq([await showOf(alex, '3'), await showOf(sam, '3')], [undefined, undefined], 'either can stop it for both');
  }

  // --- One press, two diaries
  {
    const [alex, sam] = await together();
    await log(sam, '1', 1);
    const press = { tvId: '1', tvTitle: 'Not the real title', seasonNumber: 1, episodeNumber: 2, clientId: uuid(), rating: 5, note: 'mine only' };
    const done = await alex.post('/api/pair/watched', press);
    eq([done.status, done.body.tracking.nextEpisode], [200, 3]);
    const [row] = rowsOf(sam, '1').filter((r) => r.episodeNumber === 2);
    eq([row.rating, row.note, row.clientId, row.episodeName], [null, '', press.clientId, 'Part 2']);
    const track = mongo.rowsOf(Tracking).find((t) => String(t.userFrom) === String(sam.id) && t.tvId === '1');
    eq([track.tvTitle, track.nextEpisode], ['Show 1', 3], "words from someone else's phone don't get in");

    // The answer got lost and the phone asks again.
    eq((await alex.post('/api/pair/watched', press)).status, 200);
    const { news } = await pairOf(sam);
    eq(news.map((x) => [x.tvId, x.title, x.season, x.episode]), [['1', 'Show 1', 1, 2]]);
    eq((await pairOf(alex)).news, []);

    // "I wasn't there"
    await sam.post('/api/pair/news', { ids: [news[0].id], there: false });
    eq([rowsOf(sam, '1').length, rowsOf(alex, '1').length, (await pairOf(sam)).news], [1, 2, []]);
    eq((await showOf(sam, '1')).mine.next.episode, 2);

    // Sam isn't on that one, so nobody's diary changes.
    const early = await alex.post('/api/pair/watched', { ...press, episodeNumber: 3, clientId: uuid() });
    eq([early.status, early.body.message, rowsOf(alex, '1').length], [409, 'Sam is on S1 E2.', 2]);

    // Sam catches up: Alex has it already, so it's only Sam's news.
    eq((await sam.post('/api/pair/watched', { ...press, clientId: uuid() })).status, 200);
    eq((await pairOf(alex)).news, []);
  }

  // --- Taking it back
  {
    const [alex, sam] = await together();
    await log(sam, '1', 1);
    const press = (episodeNumber) => ({ tvId: '1', seasonNumber: 1, episodeNumber, clientId: uuid() });
    const two = press(2);
    await alex.post('/api/pair/watched', two);
    eq((await sam.post('/api/pair/unwatched', two)).body.both, false, 'only whoever pressed it');
    eq(rowsOf(alex, '1').length, 2);
    await sam.post('/api/pair/news', { ids: (await pairOf(sam)).news.map((x) => x.id), there: true });
    await log(sam, '1', 2);
    // Sam said they were there, so theirs stays.
    eq((await alex.post('/api/pair/unwatched', two)).body.both, false);
    eq([rowsOf(alex, '1').length, rowsOf(sam, '1').length], [1, 1 + 1]);
    await log(alex, '1', 2);

    const three = press(3);
    await alex.post('/api/pair/watched', three);
    eq((await alex.post('/api/pair/unwatched', three)).body.both, true);
    eq([rowsOf(alex, '1').length, rowsOf(sam, '1').length, (await pairOf(sam)).news], [2, 2, []]);

    const again = press(3);
    await alex.post('/api/pair/watched', again);
    await sam.post('/api/tv/episodes/rate-episode', { tvId: '1', seasonNumber: 1, episodeNumber: 3, rating: 5 });
    eq((await alex.post('/api/pair/unwatched', again)).body.both, false, "a rating is never deleted for you");
    eq(rowsOf(sam, '1').length, 3);

    await log(alex, '1', 3);
    const late = press(4);
    await alex.post('/api/pair/watched', late);
    mongo.rowsOf(Pair).flatMap((p) => p.news).find((x) => x.clientId === late.clientId).at = new Date(Date.now() - 11 * 60000);
    eq((await alex.post('/api/pair/unwatched', late)).body.both, false, 'ten minutes, then ask them');
  }

  // --- Both press at once
  {
    const [alex, sam] = await together();
    await log(sam, '1', 1);
    const res = await Promise.all([alex, sam].map((p) => p.post('/api/pair/watched', { tvId: '1', seasonNumber: 1, episodeNumber: 2, clientId: uuid() })));
    eq(res.map((r) => r.status), [200, 200]);
    eq([rowsOf(alex, '1').length, rowsOf(sam, '1').length], [2, 2]);
  }

  // --- Rewatching, and TMDB out of reach
  {
    const [alex, sam] = await together();
    await log(sam, '1', 1);
    tmdbDown = true;
    eq((await alex.post('/api/pair/watched', { tvId: '1', seasonNumber: 1, episodeNumber: 2, nextSeason: 1, nextEpisode: 3, clientId: uuid() })).status, 200);
    tmdbDown = false;
    const track = mongo.rowsOf(Tracking).find((t) => String(t.userFrom) === String(sam.id) && t.tvId === '1');
    eq([track.nextEpisode, track.totalEpisodes], [3, 4], 'keeps what it knew');
    track.status = 'rewatching';
    eq((await showOf(alex, '1')).theirs.rewatching, true);
    const no = await alex.post('/api/pair/watched', { tvId: '1', seasonNumber: 1, episodeNumber: 3, clientId: uuid() });
    eq([no.status, no.body.message, rowsOf(alex, '1').length], [409, 'Sam is rewatching this.', 2]);
  }

  // --- Parting
  {
    const [alex, sam] = await together();
    await sam.post('/api/pair/leave');
    eq([(await pairOf(alex)).status, (await pairOf(sam)).status], ['none', 'none']);
    eq((await alex.post('/api/pair/watched', { tvId: '1', seasonNumber: 1, episodeNumber: 2 })).status, 409);
    eq(rowsOf(alex, '1').length, 1, 'your diary stays');
    const [kim, lee] = await together(['Kim', 'Lee']);
    eq((await lee.del('/users/me')).status, 200);
    eq((await pairOf(kim)).status, 'none', 'a deleted account leaves nothing behind');
  }

  // --- Guessing codes, and the page a link opens
  {
    const guesser = await person('Pat');
    const tries = [];
    for (let i = 0; i < 11; i += 1) tries.push((await guesser.get('/api/pair/invite/AAAAAA')).status);
    eq([tries[9], tries[10]], [404, 429]);
    eq((await fetch(`${base}/api/pair`)).status, 401);
    const page = await fetch(`${base}/with/k7qm2x`), html = await page.text();
    eq(page.status, 200);
    assert.ok(html.includes('marquee://with/K7QM2X') && html.includes('K7Q M2X'));
    eq((await fetch(`${base}/with/%3Cscript%3E`)).status, 404);
  }
  console.log('ok pair');
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
