/**
 * Bringing a history in from Letterboxd, Trakt, Simkl and IMDb: the real readers and importer, on
 * small made-up files, with the database and TMDB replaced by in-memory stand-ins.
 * Run: node backend-server/scripts/test-diary-import.js
 */
const assert = require('assert');
const { db, limit, reset, counts } = require('./fake-diary');

const show = (id, name, year, perSeason, more) => ({ id, name, original_name: name, first_air_date: `${year}-01-01`, number_of_episodes: perSeason.reduce((a, b) => a + b, 0), seasons: perSeason.map((n, i) => ({ season_number: i + 1, episode_count: n })), last_episode_to_air: { season_number: perSeason.length, episode_number: perSeason.at(-1) }, ...more });
const SHOWS = { 1: show(1, 'Silo', 2023, [3, 3]), 2: show(2, 'Lost', 2004, [3]), 3: show(3, 'Attack on Titan', 2013, [2, 2]) };
const season = (id, n) => ({ episodes: Array.from({ length: SHOWS[id].seasons[n - 1].episode_count }, (_, i) => ({ id: id * 1000 + n * 100 + i + 1, episode_number: i + 1, name: `S${n}E${i + 1}`, runtime: 50, air_date: '2020-01-01' })) });
const FILMS = { Heat: [11, 1995, 'tt11'], Arrival: [12, 2016, 'tt12'], Mirror: [13, 1975, 'tt13'] };
const film = ([title, [id, year]]) => ({ id, title, original_title: title, release_date: `${year}-01-01`, poster_path: '/p.jpg' });

const tmdb = require('../lib/tmdb');
tmdb.getTvShow = async (id) => SHOWS[id];
tmdb.getTvSeason = async (id, n) => season(id, n);
const { TitleFinder } = require('../services/importers/finder');
TitleFinder.prototype.fetch = async (endpoint, params = {}) => {
  const [, kind, id, , n] = endpoint.split('/');
  const films = Object.entries(FILMS);
  if (endpoint === '/search/movie') return { results: films.filter(([t]) => t === params.query).map(film) };
  if (endpoint === '/search/tv') return { results: Object.values(SHOWS).filter((s) => s.name === params.query) };
  if (kind === 'find' && id === 'tt9001') return { tv_episode_results: [{ show_id: 1, season_number: 2, episode_number: 2 }] };
  if (kind === 'find') return { movie_results: films.filter(([, f]) => f[2] === id).map(film), tv_results: Object.values(SHOWS).filter((s) => `tts${s.id}` === id) };
  if (kind === 'movie') return { ...film(films.find(([, f]) => String(f[0]) === id)), runtime: 100 };
  return n ? season(id, Number(n)) : SHOWS[id] || null;
};

const { runDiaryImport } = require('../services/diaryImport');
const { readHaul } = require('../services/importers');
const run = (files, more) => runDiaryImport({
  userId: 'me', apiKey: 'x', timeZone: 'America/New_York',
  haul: readHaul(Object.entries(files).map(([name, content]) => ({ name, text: () => (typeof content === 'string' ? content : JSON.stringify(content)) })), { timeZone: 'America/New_York' }),
  ...more,
});
const LONG = 'very '.repeat(150);

const LETTERBOXD = {
  'diary.csv': 'Date,Name,Year,Letterboxd URI,Rating,Rewatch,Tags,Watched Date\n2024-03-02,Heat,1995,x,4.5,,,2024-03-01\n2025-06-10,Heat,1995,x,,Yes,,2025-06-09\n',
  'watched.csv': 'Date,Name,Year,Letterboxd URI\n2023-01-01,Heat,1995,x\n2023-01-02,Arrival,2016,x\n2023-01-03,Home Video,2016,x\n',
  'ratings.csv': 'Date,Name,Year,Letterboxd URI,Rating\n2023-01-02,Arrival,2016,x,3\n',
  'reviews.csv': `Date,Name,Year,Letterboxd URI,Rating,Rewatch,Review,Tags,Watched Date\n2024-03-02,Heat,1995,x,4.5,,${LONG},,2024-03-01\n`,
  'watchlist.csv': 'Date,Name,Year,Letterboxd URI\n2024-01-01,Mirror,1975,x\n2024-01-01,Heat,1995,x\n',
  'likes/films.csv': 'Date,Name,Year,Letterboxd URI\n2024-03-02,Heat,1995,x\n',
};
const silo = { title: 'Silo', year: 2023, ids: { trakt: 5, tmdb: 1 } };
const watchedAt = (s, e, at) => ({ watched_at: at, type: 'episode', show: silo, episode: { season: s, number: e, ids: {} } });
const TRAKT = {
  'watched-history-1.json': [
    ...[1, 2, 3].map((e) => watchedAt(1, e, `2024-0${e}-01T20:00:00Z`)), watchedAt(1, 1, '2025-01-01T20:00:00Z'),
    { watched_at: '2024-05-01T20:00:00Z', type: 'movie', movie: { title: 'Heat', year: 1995, ids: { trakt: 1, tmdb: 11 } } },
  ],
  'ratings-shows.json': [{ rated_at: '2024-01-01T00:00:00Z', rating: 8, type: 'show', show: silo }, { rated_at: '2024-01-01T00:00:00Z', rating: 6, type: 'show', show: { title: 'Lost', year: 2004, ids: { trakt: 6, tmdb: 2 } } }],
  'ratings-episodes.json': [{ rated_at: '2024-01-01T00:00:00Z', rating: 10, type: 'episode', show: silo, episode: { season: 1, number: 2, ids: {} } }],
};
const simkl = (title, tmdbId, status, more) => ({ status, user_rating: null, last_watched_at: '2024-05-05T00:00:00Z', show: { title, year: 2013, ids: { simkl: title, tmdb: String(tmdbId) } }, ...more });

const tests = {
  'Letterboxd: two diary days are two plays, the rest is seen on no day': async () => {
    const report = await run(LETTERBOXD);
    const plays = db.Watch.map((w) => [w.movieTitle, w.watchedAt?.toISOString().slice(0, 10) ?? null, w.rating ?? null, Boolean(w.isRewatch), w.movieRuntime]).sort();
    assert.deepStrictEqual(plays, [['Arrival', null, 6, false, '100'], ['Heat', '2024-03-01', 9, false, '100'], ['Heat', '2025-06-09', null, true, '100']]);
    assert.strictEqual(db.Watch.find((w) => !w.watchedAt).createdAt.getUTCFullYear(), 2023, 'it keeps its place in the library');
    assert.deepStrictEqual([db.Watchlist.map((w) => w.movieTitle), db.Favorite.map((f) => f.movieTitle)], [['Mirror'], ['Heat']]);
    assert.deepStrictEqual(report.summary, { titles: 3, minutes: 300, earliestYear: 2024, unmatched: ['Home Video'], shortened: 1 });
  },
  'Trakt: episodes, a rewatch, ratings, and a show only rated waits under Stopped': async () => {
    await run(TRAKT);
    assert.deepStrictEqual(counts(), { Watch: 1, Favorite: 0, Watchlist: 0, FavoriteTv: 0, TvWatchlist: 0, TvWatch: 0, Episode: 3, Track: 2, Session: 1, RewatchEpisode: 1 });
    assert.deepStrictEqual(db.Episode.map((e) => e.rating ?? null), [null, 10, null]);
    const [s, l] = ['1', '2'].map((id) => db.Track.find((t) => t.tvId === id));
    assert.deepStrictEqual([s.rating, s.watchedEpisodeCount, s.nextSeason, s.nextEpisode], [8, 3, 2, 1]);
    assert.deepStrictEqual([l.rating, l.watchedEpisodeCount, l.status, Boolean(l.startedAt), l.tvTitle], [6, 0, 'paused', true, 'Lost']);
  },
  'Simkl: finished means every aired episode, on no day; stopped stays stopped; watching stays on the go': async () => {
    await run({ 'SimklBackup.json': { shows: [
      simkl('Silo', 1, 'watching', { seasons: [{ number: 1, episodes: [{ number: 1, watched_at: null }] }] }),
      simkl('Lost', 2, 'completed'),
      simkl('Attack on Titan', 3, 'hold', { seasons: [{ number: 1, episodes: [{ number: 1, watched_at: new Date().toISOString() }] }] }),
    ] } });
    const of = (id) => db.Track.find((t) => t.tvId === id);
    assert.deepStrictEqual(['1', '2', '3'].map((id) => [of(id).status, of(id).watchedEpisodeCount]), [['watching', 1], ['completed', 3], ['paused', 1]]);
    assert.ok(db.Episode.filter((e) => e.tvId === '2').every((e) => e.watchedAt === null));
    assert.strictEqual(of('2').timesCompleted, 1);
  },
  'Simkl: anime numbers run through the seasons, and a second part never lands on the first': async () => {
    const report = await run({ 'x.json': { anime: [
      simkl('Attack on Titan: Final', 3, 'watching', { show: { title: 'Attack on Titan: Final', year: 2020, ids: { simkl: 9, tmdb: '3' } }, seasons: [{ number: 1, episodes: [{ number: 1, watched_at: '2024-01-01T00:00:00Z' }] }] }),
      simkl('Attack on Titan', 3, 'watching', { seasons: [{ number: 1, episodes: [{ number: 3, watched_at: '2023-01-01T00:00:00Z' }] }] }),
    ] } });
    assert.deepStrictEqual(db.Episode.map((e) => [e.seasonNumber, e.episodeNumber, e.episodeName]), [[2, 1, 'S2E1']]);
    assert.deepStrictEqual(report.summary.unmatched, ['Attack on Titan: Final']);
  },
  'IMDb: a rated episode is seen, and does not put its show on Home': async () => {
    await run({ 'ratings.csv': 'Const,Your Rating,Date Rated,Title,Title Type,Year,Runtime (mins)\ntt9001,9,2019-04-02,Some Episode,TV Episode,2024,50\ntt11,10,2019-04-02,Heat,Movie,1995,170\n' });
    assert.deepStrictEqual(db.Episode.map((e) => [e.tvId, e.seasonNumber, e.episodeNumber, e.watchedAt, e.rating]), [['1', 2, 2, null, 9]]);
    assert.deepStrictEqual(db.Track.map((t) => t.status), ['paused']);
    assert.deepStrictEqual(db.Watch.map((w) => [w.watchedAt, w.rating]), [[null, 10]]);
  },
  'any file twice changes nothing': async () => {
    for (const files of [LETTERBOXD, TRAKT]) {
      reset();
      await run(files);
      const before = JSON.stringify(db);
      await run(files);
      assert.strictEqual(JSON.stringify(db), before);
    }
  },
  'stopped anywhere, a second import finishes the job': async () => {
    for (const files of [LETTERBOXD, TRAKT]) {
      reset();
      await run(files);
      const full = counts();
      for (let writes = 0; writes < 9; writes += 1) {
        reset();
        limit.writesLeft = writes;
        await run(files).catch((err) => assert.strictEqual(err.message, 'server stopped'));
        limit.writesLeft = Infinity;
        await run(files);
        assert.deepStrictEqual(counts(), full, `stopped after ${writes} writes`);
      }
    }
  },
  'what you wrote in Marquee is never replaced, only completed': async () => {
    db.Watch.push(
      { _id: 'mine', userFrom: 'me', movieId: '11', watchedAt: new Date('2024-03-01T23:00:00Z'), rating: 4, note: '' },
      { _id: 'before', userFrom: 'me', movieId: '12', watchedAt: null, rating: null, note: 'Loved it' }
    );
    db.Track.push({ _id: 't', userFrom: 'me', tvId: '1', status: 'watching', rating: 2, watchedEpisodeCount: 0 });
    await run(LETTERBOXD);
    await run(TRAKT);
    const mine = db.Watch.find((w) => w._id === 'mine');
    assert.deepStrictEqual([mine.rating, mine.note.startsWith('very very'), mine.watchedAt.toISOString()], [4, true, '2024-03-01T23:00:00.000Z']);
    const before = db.Watch.find((w) => w._id === 'before');
    assert.deepStrictEqual([before.rating, before.note, before.watchedAt], [6, 'Loved it', null]);
    assert.strictEqual(db.Track.find((t) => t._id === 't').rating, 2);
  },
  'a day from another app fills in a film that had none': async () => {
    await run({ 'ratings.csv': 'Const,Your Rating,Date Rated,Title,Title Type,Year\ntt11,10,2019-04-02,Heat,Movie,1995\n' });
    await run(LETTERBOXD);
    assert.deepStrictEqual(db.Watch.filter((w) => w.movieId === '11').map((w) => [w.watchedAt.toISOString().slice(0, 10), w.rating]), [['2024-03-01', 10], ['2025-06-09', null]]);
  },
};

(async () => {
  for (const [name, fn] of Object.entries(tests)) {
    reset();
    try { await fn(); console.log(`ok — ${name}`); } catch (err) { console.error(`FAIL — ${name}`); console.error(err); process.exitCode = 1; }
  }
})();
