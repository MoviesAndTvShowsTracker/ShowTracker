/**
 * Finding the right film or show for a line in someone else's file. A wrong film is worse than a miss.
 * Run: node backend-server/scripts/test-import-finder.js
 */
const assert = require('assert');
const { TitleFinder, sameTitle, pickMatch, eachFew } = require('../services/importers/finder');

/** A finder whose TMDB is a table of answers. Remembers what it was asked. */
function finderWith(answers) {
  const finder = new TitleFinder('x');
  finder.asked = [];
  finder.fetch = async (endpoint, params = {}) => {
    const key = [endpoint, params.external_source, params.query, params.year || params.first_air_date_year].filter(Boolean).join(' ');
    finder.asked.push(key);
    return answers[key] ?? null;
  };
  return finder;
}
const film = (id, title, date, more) => ({ id, title, original_title: title, release_date: date, poster_path: `/${id}.jpg`, ...more });

const tests = {
  'titles match whatever their case, accents and punctuation': () => {
    assert.ok(sameTitle('Amélie', 'AMELIE'));
    assert.ok(sameTitle('WALL·E', 'WALL-E'));
    assert.ok(sameTitle('Fast & Furious', 'Fast and Furious'));
    assert.ok(!sameTitle('Alien', 'Aliens'));
  },
  'titles in other alphabets are real titles': () => {
    assert.ok(sameTitle('千と千尋の神隠し', '千と千尋の神隠し'));
    assert.ok(!sameTitle('千と千尋の神隠し', 'パラサイト'));
    assert.ok(!sameTitle('!!!', '???'), 'nothing left to compare is not a match');
  },
  'the same name in the right year beats the first result': () => {
    const results = [film(1, 'Dune', '1984-12-14'), film(2, 'Dune', '2021-09-15'), film(3, 'Dune: Part Two', '2024-02-27')];
    assert.strictEqual(pickMatch(results, { name: 'Dune', year: 2021 }).id, 2);
    assert.strictEqual(pickMatch(results, { name: 'Dune', year: 1985 }).id, 1, 'one year out is a release date, not another film');
  },
  'another name for the film is fine when the year agrees, and nothing else is': () => {
    const results = [film(671, "Harry Potter and the Philosopher's Stone", '2001-11-16')];
    assert.strictEqual(pickMatch(results, { name: "Harry Potter and the Sorcerer's Stone", year: 2001 }).id, 671);
    assert.strictEqual(pickMatch(results, { name: 'Something Else', year: 2014 }), null);
    assert.strictEqual(pickMatch(results, { name: 'Something Else' }), null);
  },
  'a film number is used as it is, without searching': async () => {
    const finder = finderWith({ '/movie/27205': film(27205, 'Inception', '2010-07-15', { runtime: 148 }) });
    const found = await finder.film({ ids: { tmdb: 27205 }, name: 'Inception' });
    assert.deepStrictEqual([found.tmdbId, found.title, found.runtime], ['27205', 'Inception', 148]);
    assert.deepStrictEqual(finder.asked, ['/movie/27205']);
  },
  'an IMDb number comes before the title': async () => {
    const finder = finderWith({
      '/find/tt1375666 imdb_id': { movie_results: [film(27205, 'Inception', '2010-07-15')] },
      '/movie/27205': film(27205, 'Inception', '2010-07-15', { runtime: 148 }),
    });
    assert.strictEqual((await finder.film({ ids: { imdb: 'tt1375666' }, name: 'Wrong' })).tmdbId, '27205');
  },
  "a film's TVDB number is never looked up: TMDB would answer with a show": async () => {
    const finder = finderWith({ '/search/movie The Godfather 1972': { results: [film(238, 'The Godfather', '1972-03-14')] } });
    assert.strictEqual((await finder.film({ ids: { tvdb: 275 }, name: 'The Godfather', year: 1972 })).tmdbId, '238');
    assert.ok(!finder.asked.some((a) => a.startsWith('/find')));
  },
  'a film with no match in its year is tried without one, but only by its exact name': async () => {
    const finder = finderWith({ '/search/movie Heat 1996': { results: [] }, '/search/movie Heat': { results: [film(9, 'Heat of the Night', '1996-01-01'), film(949, 'Heat', '1995-12-15')] } });
    assert.strictEqual((await finder.film({ ids: {}, name: 'Heat', year: 1996 })).tmdbId, '949');
  },
  'two films with Japanese names from one year stay apart': async () => {
    const finder = finderWith({
      '/search/movie 君の名は。 2016': { results: [film(372058, 'Your Name.', '2016-08-26', { original_title: '君の名は。' })] },
      '/search/movie 聲の形 2016': { results: [film(378064, 'A Silent Voice', '2016-09-17', { original_title: '聲の形' })] },
    });
    assert.strictEqual((await finder.film({ ids: {}, name: '君の名は。', year: 2016 })).tmdbId, '372058');
    assert.strictEqual((await finder.film({ ids: {}, name: '聲の形', year: 2016 })).tmdbId, '378064');
  },
  'a year in a show name is a year, not part of the name': async () => {
    const show = { id: 81847, name: 'Bodyguard', original_name: 'Bodyguard', first_air_date: '2018-08-26' };
    const finder = finderWith({ '/find/349310 tvdb_id': { tv_results: [] }, '/search/tv Bodyguard 2018': { results: [show] } });
    assert.strictEqual((await finder.show({ ids: { tvdb: 349310 }, name: 'Bodyguard (2018)' })).tmdbId, '81847');
  },
  'an episode number leads to its show': async () => {
    const finder = finderWith({ '/find/tt0959621 imdb_id': { tv_episode_results: [{ show_id: 1396, season_number: 1, episode_number: 1 }] } });
    assert.deepStrictEqual(await finder.episode({ imdb: 'tt0959621' }), { showId: '1396', seasonNumber: 1, episodeNumber: 1 });
    assert.strictEqual(await finder.episode({ imdb: 'tt0' }), null);
  },
  'aired episodes leave out specials and anything not out yet': async () => {
    const finder = finderWith({
      '/tv/5': { id: 5, name: 'New', seasons: [{ season_number: 0, episode_count: 1 }, { season_number: 1, episode_count: 3 }] },
      '/tv/5/season/1': { episodes: [{ id: 1, episode_number: 1, air_date: '2020-01-01' }, { id: 2, episode_number: 2, air_date: '2999-01-01' }, { id: 3, episode_number: 3, air_date: null }] },
    });
    assert.deepStrictEqual((await finder.airedEpisodes('5')).map((e) => e.episodeNumber), [1]);
  },
  'a few at a time, never more, and everything started is finished before an error comes out': async () => {
    let running = 0, most = 0, finished = 0;
    const work = async (n) => {
      running += 1; most = Math.max(most, running);
      await new Promise((r) => setTimeout(r, 2));
      running -= 1; finished += 1;
      if (n === 3) throw new Error('stop');
    };
    await assert.rejects(eachFew([1, 2, 3, 4, 5, 6, 7, 8, 9], 3, work), /stop/);
    assert.strictEqual(running, 0);
    assert.ok(most === 3 && finished < 9, `${most} at once, ${finished} finished`);
  },
};

(async () => {
  for (const [name, fn] of Object.entries(tests)) {
    try { await fn(); console.log(`ok — ${name}`); } catch (err) { console.error(`FAIL — ${name}`); throw err; }
  }
})().catch((err) => { console.error(err); process.exit(1); });
