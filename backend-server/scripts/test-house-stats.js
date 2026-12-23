/** The seats, other years, genre history and everyone's scores behind You and Stats. No DB. */
const assert = require('assert');
const { buildHouse } = require('../services/houseStats');
const { periodBounds } = require('../services/statsCalendar');

const tz = 'America/Toronto';
const build = (extra = {}, now = '2026-12-23T18:00:00Z') => buildHouse({
  episodePlays: [], rawFilms: [], films: [], tracks: [], filmMetaMap: new Map(), tvMetaMap: new Map(),
  timeZone: tz, bounds: periodBounds(tz, new Date(now)), ...extra,
});
const ep = (tvId, watchedAt, mins = 45) => ({ tvId, watchedAt: watchedAt && new Date(watchedAt), runtimeMinutes: mins });
const film = (movieId, watchedAt, mins = 120, rating = null) => ({
  movieId, movieTitle: `Film ${movieId}`, moviePosterImage: `/${movieId}.jpg`, movieRuntime: String(mins), rating, watchedAt: watchedAt && new Date(watchedAt),
});
const tracks = [{ tvId: 1, tvTitle: 'Chernobyl', tvPosterImage: '/c.jpg', rating: 9 }, { tvId: 2, tvTitle: 'The Office', tvPosterImage: '/o.jpg' }];

const tests = {
  'an empty diary is empty'() {
    const house = build();
    assert.strictEqual(house.today, '2026-12-23');
    assert.strictEqual(house.months, null);
    assert.strictEqual(house.days.start, '2025-01-01');
    assert.strictEqual(house.days.mins.length, 365 + 357);
    assert.ok(house.days.mins.every((m) => m === 0));
    assert.deepStrictEqual([house.names, house.then, house.genres, house.everyone], [{}, [], [], {}]);
  },
  'a late night belongs to the local day'() {
    const house = build({ rawFilms: [film(1, '2026-12-21T04:30:00Z', 100)], episodePlays: [ep(1, '2026-12-20T15:00:00Z', 50)], tracks });
    const at = (key) => house.days.mins[(Date.parse(key) - Date.parse(house.days.start)) / 86400000];
    assert.strictEqual(at('2026-12-20'), 150);
    assert.strictEqual(at('2026-12-21'), 0);
    assert.deepStrictEqual(house.names, { '2026-12-20': ['Film 1', 'Chernobyl'] });
    assert.deepStrictEqual(house.months, { start: '2026-12', mins: [150] });
  },
  'a leap year has its extra day'() {
    const house = build({ rawFilms: [film(1, '2028-02-29T20:00:00Z', 90)] }, '2028-03-01T18:00:00Z');
    assert.strictEqual(house.days.mins.length, 365 + 61);
    assert.strictEqual(house.days.mins[365 + 59], 90);
  },
  'names are this year only, longest first, three at most, each once'() {
    const day = '2026-05-02T20:00:00Z';
    const house = build({ tracks, episodePlays: [ep(1, day, 30), ep(1, day, 30), ep(2, day, 20)], rawFilms: [film(1, day, 50), film(2, day, 140), film(3, '2025-05-02T20:00:00Z')] });
    assert.deepStrictEqual(house.names, { '2026-05-02': ['Film 2', 'Chernobyl', 'Film 1'] });
  },
  'a week that began last year keeps its names'() {
    const house = build({ rawFilms: [film(1, '2026-12-29T20:00:00Z'), film(2, '2026-12-20T20:00:00Z')] }, '2027-01-02T18:00:00Z');
    assert.deepStrictEqual(house.names, { '2026-12-29': ['Film 1'] });
  },
  'months run from the first to this one'() {
    const house = build({ rawFilms: [film(1, '2026-11-05T20:00:00Z', 100), film(2, null, 80)] });
    assert.deepStrictEqual(house.months, { start: '2026-11', mins: [100, 0] });
  },
  'tonight in other years: one a year, newest first, never today, never a bulk import'() {
    const bulk = Array.from({ length: 31 }, (_, i) => ep(2, '2023-12-23T20:00:00Z', 20 + (i % 2)));
    const house = build({
      tracks,
      episodePlays: [ep(1, '2025-12-23T20:00:00Z', 60), ep(1, '2025-12-23T21:00:00Z', 60), ...bulk, ep(1, '2026-12-23T15:00:00Z')],
      rawFilms: [film(7, '2025-12-23T18:00:00Z', 90), film(8, '2020-12-24T03:00:00Z', 125), film(9, '2020-12-22T18:00:00Z')],
    });
    assert.deepStrictEqual(house.then, [
      { date: '2025-12-23', kind: 'tv', id: '1', title: 'Chernobyl', poster: '/c.jpg', episodes: 2, mins: 120 },
      { date: '2020-12-23', kind: 'movie', id: '8', title: 'Film 8', poster: '/8.jpg', episodes: 0, mins: 125 },
    ]);
  },
  '29 February looks back to other leap days'() {
    const house = build({ rawFilms: [film(1, '2024-02-29T20:00:00Z'), film(2, '2027-02-28T20:00:00Z')] }, '2028-02-29T18:00:00Z');
    assert.deepStrictEqual(house.then.map((t) => t.date), ['2024-02-29']);
  },
  'genres join the TV and film names and share a title out between them'() {
    const g = (...names) => ({ genres: names.map((name) => ({ name })) });
    const house = build({
      tracks,
      episodePlays: [ep(1, '2024-03-01T20:00:00Z', 60)],
      rawFilms: [film(1, '2024-04-01T20:00:00Z', 90), film(2, '2026-04-01T20:00:00Z', 100), film(3, null, 100)],
      tvMetaMap: new Map([['1', g('Sci-Fi & Fantasy', 'Drama')]]),
      filmMetaMap: new Map([['1', g('Science Fiction', 'Fantasy')], ['2', g('Drama')], ['3', g('Drama')]]),
    });
    assert.deepStrictEqual(house.genres, [
      { year: 2024, mins: 150, by: { 'Sci-Fi & Fantasy': 120, Drama: 30 } },
      { year: 2025, mins: 0, by: {} },
      { year: 2026, mins: 100, by: { Drama: 100 } },
    ]);
  },
  'only the five biggest genres are named, and the total keeps the rest'() {
    const names = ['Drama', 'Comedy', 'Crime', 'Horror', 'Animation', 'Western'];
    const house = build({
      rawFilms: names.map((_, i) => film(i, '2026-04-01T20:00:00Z', 160 - i * 10)),
      filmMetaMap: new Map(names.map((name, i) => [String(i), { genres: [{ name }] }])),
    });
    assert.strictEqual(house.genres[0].mins, 810);
    assert.deepStrictEqual(Object.keys(house.genres[0].by), names.slice(0, 5));
  },
  "everyone's score, only for what you rated"() {
    const house = build({
      tracks, films: [film(1, null, 1, 8), film(2, null, 1), film(3, null, 1, 6)],
      filmMetaMap: new Map([['1', { voteAverage: 8.53 }], ['2', { voteAverage: 7 }], ['3', { voteAverage: 0 }]]),
      tvMetaMap: new Map([['1', { voteAverage: 8.7 }], ['2', { voteAverage: 8.6 }]]),
    });
    assert.deepStrictEqual(house.everyone, { movie1: 8.5, tv1: 8.7 });
  },
  'a diary of 5,000 logs is quick'() {
    const first = Date.parse('2017-01-01T20:00:00Z');
    const episodePlays = Array.from({ length: 4400 }, (_, i) => ep(1 + (i % 2), first + i * 7e7));
    const rawFilms = Array.from({ length: 600 }, (_, i) => film(i, first + i * 5e8));
    const started = process.hrtime.bigint();
    const house = build({ tracks, episodePlays, rawFilms });
    const ms = Number(process.hrtime.bigint() - started) / 1e6;
    assert.strictEqual(house.months.start, '2017-01');
    assert.ok(JSON.stringify(house).length < 60000, 'payload stays small');
    assert.ok(ms < 1000, `took ${ms} ms`);
    console.log(`   5,000 logs in ${Math.round(ms)} ms, ${Math.round(JSON.stringify(house).length / 1024)} KB`);
  },
};

for (const [name, run] of Object.entries(tests)) {
  run();
  console.log(`ok — ${name}`);
}
