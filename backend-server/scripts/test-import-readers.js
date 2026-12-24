/**
 * Files from other apps, read into one shape. The columns are the real ones; the people and dates are made up.
 * Run: node backend-server/scripts/test-import-readers.js
 */
const assert = require('assert');
const { readHaul, isWanted } = require('../services/importers');
const { momentOf } = require('../services/importers/haul');
const { fitNote } = require('../lib/diaryInput');

const file = (name, content) => ({ name, text: () => (typeof content === 'string' ? content : JSON.stringify(content)) });
const read = (files, timeZone = 'America/New_York') => readHaul(files, { timeZone });
const day = (date, timeZone = 'America/New_York') => date && new Intl.DateTimeFormat('en-CA', { timeZone }).format(date);
const plays = (haul, key) => haul.films.get(key).plays.map((p) => [day(p.watchedAt), p.rating ?? null, p.note || '']);
const names = (list, haul, map) => list.map(({ key }) => haul[map].get(key).name);

const LETTERBOXD = {
  'diary.csv': `Date,Name,Year,Letterboxd URI,Rating,Rewatch,Tags,Watched Date
2024-03-02,Heat,1995,https://boxd.it/a,4.5,,,2024-03-01
2025-06-10,Heat,1995,https://boxd.it/b,,Yes,,2025-06-09
2024-05-05,"Good, the Bad and the Ugly, The",1966,https://boxd.it/c,,,,2024-05-04
`,
  'watched.csv': `Date,Name,Year,Letterboxd URI
2023-01-01,Heat,1995,https://boxd.it/h
2023-01-02,Arrival,2016,https://boxd.it/r
`,
  'ratings.csv': `Date,Name,Year,Letterboxd URI,Rating
2025-06-10,Heat,1995,https://boxd.it/h,5
2023-01-02,Arrival,2016,https://boxd.it/r,0.5
`,
  'watchlist.csv': `Date,Name,Year,Letterboxd URI
2024-01-01,Mirror,1975,https://boxd.it/m
`,
  'reviews.csv': `Date,Name,Year,Letterboxd URI,Rating,Rewatch,Review,Tags,Watched Date
2024-03-02,Heat,1995,https://boxd.it/a,4.5,,"The <i>diner</i> scene.<br>Pacino &amp; De Niro.",,2024-03-01
2023-01-02,Arrival,2016,https://boxd.it/r,0.5,,Not for me,,
`,
  'likes/films.csv': `Date,Name,Year,Letterboxd URI
2024-03-02,Heat,1995,https://boxd.it/h
`,
};
const letterboxd = (root = '') => Object.entries(LETTERBOXD).map(([name, text]) => file(root + name, text));

const inception = { title: 'Inception', year: 2010, ids: { trakt: 16662, slug: 'inception-2010', imdb: 'tt1375666', tmdb: 27205 } };
const severance = { title: 'Severance', year: 2022, ids: { trakt: 1, imdb: 'tt11280740', tmdb: 95396, tvdb: 371980 } };
const episode = (season, number) => ({ season, number, title: 'x', ids: { trakt: season * 100 + number } });

const tests = {
  // Dates
  'a day with no time stays that day wherever you live': () => {
    for (const zone of ['America/Los_Angeles', 'UTC', 'Asia/Kolkata', 'Pacific/Auckland']) {
      assert.strictEqual(day(momentOf('2024-03-01', zone), zone), '2024-03-01', zone);
    }
  },
  'a moment is kept, one without a zone is UTC, and nonsense is no date': () => {
    assert.strictEqual(momentOf('2024-03-01T05:06:07Z', 'UTC').toISOString(), '2024-03-01T05:06:07.000Z');
    assert.strictEqual(momentOf('2019-10-04 03:43:42', 'Asia/Tokyo').toISOString(), '2019-10-04T03:43:42.000Z');
    for (const bad of ['', null, undefined, 'soon', '1970-01-01T00:00:01Z', '0001-01-01', '2999-01-01', '2024-13-45']) assert.strictEqual(momentOf(bad, 'UTC'), null, String(bad));
  },
  'a long note keeps its first 500 characters, cut at a word': () => {
    assert.deepStrictEqual(fitNote('  fine  '), { note: 'fine', cut: false });
    const { note, cut } = fitNote('word '.repeat(200));
    assert.ok(cut && note.length <= 500 && note.endsWith('word…'), note.slice(-10));
    assert.strictEqual([...new Intl.Segmenter().segment(fitNote('👩‍👩‍👧'.repeat(600)).note)].length, 500);
  },

  // Letterboxd
  'Letterboxd: every diary day, its rating and its review': () => {
    const haul = read(letterboxd());
    assert.strictEqual(haul.source, 'letterboxd');
    assert.deepStrictEqual(plays(haul, 'heat|1995'), [['2024-03-01', 9, 'The diner scene.\nPacino & De Niro.'], ['2025-06-09', 10, '']]);
    assert.deepStrictEqual(haul.films.get('good, the bad and the ugly, the|1966').plays.length, 1);
  },
  'Letterboxd: a film outside the diary is seen, with no day': () => {
    const haul = read(letterboxd());
    assert.deepStrictEqual(plays(haul, 'arrival|2016'), [[null, 1, 'Not for me']]);
    assert.strictEqual(day(haul.films.get('arrival|2016').plays[0].addedAt), '2023-01-02');
  },
  'Letterboxd: watchlist and likes, and nothing from deleted entries': () => {
    const haul = read([...letterboxd('letterboxd-sam-2026/'), file('letterboxd-sam-2026/deleted/diary.csv', LETTERBOXD['diary.csv'].replaceAll('Heat', 'Regret'))].filter((f) => isWanted(f.name)));
    assert.deepStrictEqual(names(haul.filmWatchlist, haul, 'films'), ['Mirror']);
    assert.deepStrictEqual(names(haul.filmFavourites, haul, 'films'), ['Heat']);
    assert.ok(![...haul.films.keys()].some((k) => k.includes('regret')));
  },
  'Letterboxd: loose files, renamed by a second download, with a byte order mark': () => {
    const haul = read([file('watchlist-1.csv', `\uFEFF${LETTERBOXD['watchlist.csv']}`), file('ratings (2).csv', LETTERBOXD['ratings.csv'])]);
    assert.strictEqual(haul.filmWatchlist.length, 1);
    assert.deepStrictEqual(plays(haul, 'heat|1995'), [[null, 10, '']]);
  },

  // Trakt
  'Trakt: plays, and a later one is a rewatch': () => {
    const haul = read([file('watched/history-1.json', [
      { id: 3, watched_at: '2024-02-01T20:00:00.000Z', action: 'watch', type: 'episode', episode: episode(1, 1), show: severance },
      { id: 2, watched_at: '2022-03-01T20:20:00.000Z', action: 'scrobble', type: 'episode', episode: episode(1, 1), show: severance },
      { id: 1, watched_at: '2022-03-01T20:00:00.000Z', action: 'watch', type: 'episode', episode: episode(1, 1), show: severance },
      { id: 4, watched_at: '2022-03-02T20:00:00.000Z', action: 'watch', type: 'episode', episode: episode(0, 1), show: severance },
      { id: 5, watched_at: '2020-01-05T20:00:00.000Z', action: 'watch', type: 'movie', movie: inception },
      { id: 6, watched_at: '1970-01-01T00:00:00.000Z', action: 'watch', type: 'movie', movie: { title: 'Old', year: 1950, ids: { trakt: 9 } } },
    ])]);
    assert.strictEqual(haul.source, 'trakt');
    assert.deepStrictEqual(haul.episodes.map((e) => [e.seasonNumber, e.episodeNumber, e.watchedAt.toISOString().slice(0, 16), Boolean(e.rewatch)]),
      [[1, 1, '2022-03-01T20:00', false], [1, 1, '2024-02-01T20:00', true]], 'twice in one evening is once, and specials are left out');
    assert.deepStrictEqual(haul.shows.get(haul.episodes[0].show).ids, { tmdb: 95396, imdb: 'tt11280740', tvdb: 371980 });
    assert.deepStrictEqual([...haul.films.values()].map((f) => [f.name, f.plays[0].watchedAt?.getUTCFullYear() ?? null]), [['Inception', 2020], ['Old', null]]);
  },
  'Trakt: ratings, and something rated but never marked is seen': () => {
    const haul = read([
      file('watched-history-1.json', [{ watched_at: '2020-01-05T20:00:00.000Z', type: 'movie', movie: inception }]),
      file('ratings-movies.json', [{ rated_at: '2020-01-06T00:00:00Z', rating: 9, type: 'movie', movie: inception }, { rated_at: '2020-01-06T00:00:00Z', rating: 4, type: 'movie', movie: { title: 'Cats', year: 2019, ids: { trakt: 5, tmdb: 536869 } } }]),
      file('ratings-episodes.json', [{ rated_at: '2022-03-01T00:00:00Z', rating: 10, type: 'episode', episode: episode(1, 9), show: severance }]),
      file('ratings-shows.json', [{ rated_at: '2022-03-01T00:00:00Z', rating: 8, type: 'show', show: severance }, { rated_at: '2022-03-01T00:00:00Z', rating: 7, type: 'show', show: { title: 'Lost', year: 2004, ids: { trakt: 73, tmdb: 4607 } } }]),
    ]);
    assert.deepStrictEqual([...haul.films.values()].map((f) => [f.name, f.plays.length, f.plays[0].rating, Boolean(f.plays[0].watchedAt)]), [['Inception', 1, 9, true], ['Cats', 1, 4, false]]);
    assert.deepStrictEqual(haul.episodes.map((e) => [e.episodeNumber, e.rating, e.watchedAt]), [[9, 10, null]]);
    assert.deepStrictEqual([...haul.shows.values()].map((s) => [s.name, s.rating, Boolean(s.seen)]), [['Severance', 8, false], ['Lost', 7, false]]);
  },
  'Trakt: watchlist and favourites, from either layout': () => {
    const haul = read([
      file('lists/watchlist.json', [{ rank: 1, listed_at: '2024-01-01T00:00:00Z', type: 'movie', movie: inception }, { rank: 2, listed_at: '2024-01-01T00:00:00Z', type: 'show', show: severance }]),
      file('lists-favorites.json', [{ rank: 1, listed_at: '2024-01-01T00:00:00Z', type: 'show', show: severance }]),
    ]);
    assert.deepStrictEqual([names(haul.filmWatchlist, haul, 'films'), names(haul.showWatchlist, haul, 'shows'), names(haul.showFavourites, haul, 'shows')], [['Inception'], ['Severance'], ['Severance']]);
  },
  'Trakt: the summary files are used only when there is no history': () => {
    const shows = file('watched-shows.json', [{ plays: 1, last_watched_at: '2022-03-02T00:00:00Z', show: severance, seasons: [{ number: 1, episodes: [{ number: 1, plays: 1, last_watched_at: '2022-03-01T00:00:00Z' }] }] }]);
    const films = file('watched-movies.json', [{ plays: 2, last_watched_at: '2021-03-02T00:00:00Z', movie: inception }]);
    const alone = read([shows, films]);
    assert.deepStrictEqual([alone.episodes.length, alone.films.size], [1, 1]);
    const withHistory = read([shows, films, file('watched-history-1.json', [{ watched_at: '2020-01-05T20:00:00.000Z', type: 'movie', movie: inception }])]);
    assert.deepStrictEqual([withHistory.episodes.length, [...withHistory.films.values()][0].plays.length], [0, 1]);
  },

  // Simkl
  'Simkl: films, shows part way, finished shows and stopped ones': () => {
    const show = (title, status, more = {}) => ({ status, user_rating: null, last_watched_at: '2024-05-05T00:00:00Z', watched_episodes_count: 0, show: { title, year: 2010, ids: { simkl: title, tmdb: '1', imdb: 'tt1' } }, ...more });
    const haul = read([file('SimklBackup.json', {
      movies: [
        { status: 'completed', last_watched_at: '1985-06-01T00:00:00Z', user_rating: 9, movie: { title: 'The Godfather', year: 1972, ids: { simkl: 1, tmdb: '238', tvdb: '275' } } },
        { status: 'plantowatch', last_watched_at: null, user_rating: null, movie: { title: 'Mirror', year: 1975, ids: { simkl: 2 } } },
        { status: 'dropped', last_watched_at: null, user_rating: null, movie: { title: 'Nope', year: 2022, ids: { simkl: 3 } } },
      ],
      shows: [
        show('Futurama', 'watching', { user_rating: 8, seasons: [{ number: 1, episodes: [{ number: 6, watched_at: '1970-01-01T00:00:01Z' }, { number: 8, watched_at: '1999-05-11T11:00:00Z' }] }] }),
        show('Breaking Bad', 'completed', { watched_episodes_count: 62 }),
        show('Lost', 'dropped', { seasons: [{ number: 1, episodes: [{ number: 1, watched_at: null }] }] }),
        show('Dark', 'watching'),
      ],
    })]);
    assert.strictEqual(haul.source, 'simkl');
    assert.deepStrictEqual([...haul.films.values()].map((f) => [f.name, f.plays.map((p) => [p.watchedAt?.getUTCFullYear(), p.rating])]), [['The Godfather', [[1985, 9]]], ['Mirror', []]]);
    assert.deepStrictEqual(haul.episodes.map((e) => [e.episodeNumber, e.watchedAt?.getUTCFullYear() ?? null]), [[6, null], [8, 1999], [1, null]]);
    assert.deepStrictEqual([...haul.shows.values()].map((s) => [s.name, s.rating ?? null, Boolean(s.seen), Boolean(s.stopped)]),
      [['Futurama', 8, false, false], ['Breaking Bad', null, true, false], ['Lost', null, false, true], ['Dark', null, false, false]]);
    assert.deepStrictEqual(names(haul.showWatchlist, haul, 'shows'), ['Dark'], 'watching with nothing watched is something to start');
  },
  'Simkl: anime counts through all seasons, and a later season we cannot place is listed': () => {
    const anime = (title, count, type = 'tv', ids = { tmdb: '37854' }) => ({ status: 'completed', anime_type: type, watched_episodes_count: count, last_watched_at: '2024-05-05T00:00:00Z', user_rating: null, show: { title, year: 1999, ids: { simkl: title, ...ids } } });
    const haul = read([file('backup.json', { anime: [anime('One Piece', 3), anime('Shingeki no Kyojin Season 3', 12), anime('Kimi no Na wa.', 1, 'movie', { tmdb: '372058' }), anime('Some OVA', 1, 'ova')] })]);
    assert.deepStrictEqual([...haul.shows.values()].map((s) => [s.name, s.absolute]), [['One Piece', true]]);
    assert.deepStrictEqual(haul.episodes.map((e) => e.episodeNumber), [1, 2, 3]);
    assert.deepStrictEqual([...haul.films.values()].map((f) => f.ids.tmdb), ['372058']);
    assert.deepStrictEqual(haul.missed, ['Shingeki no Kyojin Season 3', 'Some OVA']);
  },

  // IMDb
  'IMDb: a rating means seen, on no particular day': () => {
    const haul = read([file('a1b2c3.csv', `Const,Your Rating,Date Rated,Title,Original Title,URL,Title Type,IMDb Rating,Runtime (mins),Year,Genres,Num Votes,Release Date,Directors
tt0113277,10,2019-04-02,Heat,Heat,https://x,Movie,8.3,170,1995,"Action, Crime",1,1995-12-15,Michael Mann
tt0903747,9,2019-04-02,Breaking Bad,Breaking Bad,https://x,TV Series,9.5,45,2008,Drama,1,2008-01-20,
tt0959621,8,2019-04-02,Pilot,Pilot,https://x,TV Episode,9,58,2008,Drama,1,2008-01-20,
tt1,8,2019-04-02,Zelda,Zelda,https://x,Video Game,9,,2008,Drama,1,2008-01-20,
`)]);
    assert.strictEqual(haul.source, 'imdb');
    const [heat] = haul.films.values();
    assert.deepStrictEqual([haul.films.size, heat.ids, heat.runtime, heat.plays.map((p) => [p.watchedAt, p.rating, day(p.addedAt)])], [1, { imdb: 'tt0113277' }, 170, [[null, 10, '2019-04-02']]]);
    assert.deepStrictEqual([...haul.shows.values()].map((s) => [s.name, s.rating, Boolean(s.seen)]), [['Breaking Bad', 9, false]]);
    assert.deepStrictEqual(haul.looseEpisodes.map((e) => [e.ids, e.rating]), [[{ imdb: 'tt0959621' }, 8]]);
  },
  'IMDb: a watchlist is a watchlist, except for what is rated on it': () => {
    const haul = read([file('watchlist.csv', `Position,Const,Created,Modified,Description,Title,Original Title,URL,Title Type,IMDb Rating,Runtime (mins),Year,Genres,Num Votes,Release Date,Directors,Your Rating,Date Rated
1,tt0072443,2020-01-01,2020-01-01,,Mirror,Zerkalo,https://x,Movie,8,107,1975,Drama,1,1975-03-07,Andrei Tarkovsky,,
2,tt0113277,2020-01-01,2020-01-01,,Heat,Heat,https://x,Movie,8.3,170,1995,Crime,1,1995-12-15,Michael Mann,9,2020-02-02
3,tt11280740,2020-01-01,2020-01-01,,Severance,Severance,https://x,TV Series,8.7,50,2022,Drama,1,2022-02-18,,,
`)]);
    assert.deepStrictEqual([names(haul.filmWatchlist, haul, 'films'), names(haul.showWatchlist, haul, 'shows')], [['Mirror'], ['Severance']]);
    assert.strictEqual(haul.films.get('tt0113277').plays[0].rating, 9);
  },

  // TV Time
  'TV Time: the privacy file, with show ratings': () => {
    const haul = read([
      file('gdpr-data/tracking-prod-records-v2.csv', 'key,series_name,s_id,season_number,episode_number,created_at\nwatch-episode-1,Silo,901,1,1,2023-05-01 20:00:00\nrewatch-episode-1,Silo,901,1,1,2024-05-01 20:00:00\n'),
      file('gdpr-data/tracking-prod-records.csv', 'entity_type,type,uuid,movie_name,release_date,runtime,created_at\nmovie,watch,a,Heat,1995-12-15,10200,2022-03-05T21:00:00Z\nmovie,towatch,c,Mirror,1975-01-01,6420,2020-01-01T00:00:00Z\n'),
      file('gdpr-data/user_tv_show_data.csv', 'tv_show_id,tv_show_name,nb_episodes_seen,is_followed,is_favorited\n901,Silo,1,1,1\n902,Severance,0,1,0\n'),
      file('gdpr-data/tv_show_rate.csv', 'tv_show_id,tv_show_name,rating,created_at\n901,Silo,4,2023-05-01 20:00:00\n'),
    ]);
    assert.strictEqual(haul.source, 'tvtime');
    assert.deepStrictEqual(haul.episodes.map((e) => [e.watchedAt.toISOString(), Boolean(e.rewatch)]), [['2023-05-01T20:00:00.000Z', false], ['2024-05-01T20:00:00.000Z', true]]);
    assert.deepStrictEqual([haul.shows.get('901').rating, haul.shows.get('901').ids], [8, { tvdb: '901' }]);
    assert.deepStrictEqual([[...haul.films.values()].map((f) => [f.name, f.year, f.runtime, f.plays.length]), names(haul.showWatchlist, haul, 'shows'), names(haul.showFavourites, haul, 'shows')],
      [[['Heat', 1995, 170, 1], ['Mirror', 1975, 107, 0]], ['Severance'], ['Silo']]);
  },
  'TV Time: a line with no date has no date, and a known day beats it': () => {
    const haul = read([file('tracking-prod-records-v2.csv', 'key,series_name,s_id,season_number,episode_number,created_at\nwatch-episode-1,Silo,901,1,1,\nwatch-episode-2,Silo,901,1,2,2023-05-01 20:00:00\nwatch-episode-3,Silo,901,1,2,\n')]);
    assert.deepStrictEqual(haul.episodes.map((e) => day(e.watchedAt)), [null, '2023-05-01']);
  },
  'TV Time: the later export, as spreadsheets and as JSON together, counts once': () => {
    const haul = read([
      file('tvtime-series-episodes-2026-07-01.csv', 'series_tvdb_id,series_imdb_id,series_uuid,title,season,episode,tvdb_id,is_watched,watched_at,rewatch_count,special\n346328,,u,Elite,1,1,6671792,true,2019-10-04 03:43:42,0,false\n346328,,u,Elite,1,2,6671793,false,,0,false\n'),
      file('tvtime-movies-2026-07-01.csv', 'uuid,tvdb_id,imdb_id,title,year,created_at,watched_at,is_watched,rewatch_count\nu,1435,tt1396484,It,2017,2019-09-10T08:01:29Z,2019-09-10T08:01:29Z,true,0\nv,340491,-1,Grimcutty,2022,2022-10-18T22:12:05Z,,false,0\n'),
      file('tvtime-series-2026-07-01.csv', 'uuid,tvdb_id,imdb_id,title,status,created_at\nu,346328,,Elite,stopped,2018-12-18T12:39:15Z\nv,281485,,Agent Carter,not_started_yet,2018-09-08T10:16:19Z\n'),
      file('tvtime-series-2026-07-01.json', [{ id: { tvdb: 346328, imdb: null }, title: 'Elite', status: 'stopped', seasons: [{ number: 1, episodes: [{ id: { tvdb: 6671792 }, number: 1, is_watched: true, watched_at: '2019-10-04T03:43:42Z' }] }] }]),
      file('tvtime-movies-2026-07-01.json', [{ id: { tvdb: 1435, imdb: 'tt1396484' }, title: 'It', year: 2017, is_watched: true, watched_at: '2019-09-10T08:01:29Z' }]),
    ]);
    assert.strictEqual(haul.source, 'tvtime');
    assert.strictEqual(haul.episodes.length, 1);
    assert.deepStrictEqual([...haul.films.values()].map((f) => [f.name, f.ids, f.plays.length]), [['It', { tvdb: '1435', imdb: 'tt1396484' }, 1], ['Grimcutty', { tvdb: '340491' }, 0]]);
    assert.deepStrictEqual([names(haul.showWatchlist, haul, 'shows'), haul.shows.get('346328').stopped], [['Agent Carter'], true]);
    assert.deepStrictEqual(names(haul.filmWatchlist, haul, 'films'), ['Grimcutty']);
  },
  'TV Time: files saved by the browser tools': () => {
    const extractor = read([file('tv-time-export.csv', 'type,media_type,tmdb_id,imdb_id,tvdb_id,title,year,season,episode,watched_at,rating,review\nwatch,movie,,tt0163025,,Jurassic Park III,2001,,,2019-10-21T06:31:39Z,,\nwatch,episode,,,,Elite,,1,10,2016-11-06T18:52:32Z,,\n')]);
    assert.deepStrictEqual([extractor.source, extractor.films.size, extractor.episodes.map((e) => [extractor.shows.get(e.show).name, e.episodeNumber])], ['tvtime', 1, [['Elite', 10]]]);
    const liberator = read([
      file('activity_history.csv', 'imdb_id,tvdb_id,type,title,season,episode,is_special,is_watched,watched_at,status,is_watchlisted,rating\ntt1375666,113,movie,Inception,,,,true,2023-01-01T00:00:00Z,,false,9\n-1,6671792,episode,Bienvenidos,,,,true,2019-10-04T03:43:42Z,,false,\n-1,77,episode,Lost One,,,,true,2019-10-04T03:43:42Z,,false,\n'),
      file('shows.json', [{ id: { tvdb: 346328 }, title: 'Elite', seasons: [{ number: 1, episodes: [{ id: { tvdb: 6671792 }, number: 1, is_watched: true, watched_at: '2019-10-04T03:43:42Z' }] }] }]),
    ]);
    assert.deepStrictEqual([[...liberator.films.values()][0].plays[0].rating, liberator.episodes.length, liberator.looseEpisodes.map((e) => e.ids)], [9, 1, [{ tvdb: '77' }]]);
  },

  // Telling them apart
  'anything else is refused in plain words': () => {
    for (const files of [[], [file('budget.csv', 'Month,Rent\nMay,900\n')], [file('x.json', { hello: 1 })], [file('x.json', '{not json')], [file('empty.csv', '')], [file('auth-prod-login.csv', 'a,b\n1,2\n')]]) {
      assert.throws(() => read(files), (err) => err.status === 400 && /Letterboxd/.test(err.message), files[0]?.name);
    }
  },
  'only the files we read are ever taken out of a zip': () => {
    for (const yes of ['gdpr-data/tracking-prod-records-v2.csv', 'diary.csv', 'letterboxd-a/likes/films.csv', 'watched/history-12.json', 'ratings-episodes.json', 'lists/watchlist.json', 'SimklBackup.json', 'tvtime-series-2026-07-01.json', 'tv-time-export.csv']) assert.ok(isWanted(yes), yes);
    for (const no of ['profile.csv', 'comments.csv', 'likes/reviews.csv', 'deleted/diary.csv', 'orphaned/diary.csv', '__MACOSX/._diary.csv', '._diary.csv', 'auth-prod-login.csv', 'user-profile.json', 'lists-my-watchlist-of-shame.json', 'diary.csv/', 'evil.js']) assert.ok(!isWanted(no), no);
  },
};

for (const [name, fn] of Object.entries(tests)) {
  try { fn(); console.log(`ok — ${name}`); } catch (err) { console.error(`FAIL — ${name}`); console.error(err); process.exitCode = 1; }
}
