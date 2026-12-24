import { candidates, pick } from './tonight';
import { rowState, sortUpNext, week } from './home';
import { arrange, handOf } from './library';
import { dominant } from './colour';
import { inLibrary, rank } from './search';
import { monthDays, moveMonth } from './month';
import { buildHouse, houseLine, level, nearestSeat, reading, seatPlan } from './nights';
import { backToBack, doorTitle, headline, pageFor, theRoom, walkOuts, walkSeats, yearRace } from './stats';
import { badges, nextBadge, takeNew } from './badges';
import { cleanCode, finding, standing } from './pair';
import { nextEpisode, progressLine, readLog, showState } from './show';
import { haveTime, length, ratingWord, spell, time } from './words';
import { airsOn } from './dates';
import { providersIn, takeTurns } from './discover';
import { works, worksLine } from './people';
import { problemWith, result, SOURCES, usable } from './sources';

const NOW = new Date(2026, 11, 23, 20);
const tv = (id, minutes, more = {}, air = '2026-12-01') => ({ nextAirDate: air, nextRuntime: minutes, track: { tvId: id, tvTitle: id, nextSeason: 1, nextEpisode: 2, watchedEpisodeCount: 1, airedEpisodeCount: 10, ...more } });
const film = (id, runtime) => ({ movieId: id, movieTitle: id, runtime });

import { filmPicture, seasonPicture, shareSeats } from './share';

test('words for time', () => {
  expect([haveTime(45), haveTime(60), haveTime(95), haveTime(125), haveTime(180)]).toEqual(['45 minutes', '1 hour', '1 hour 35 min', '2 hours 5 min', 'As long as you like']);
  expect([spell(50), spell(180), spell(201)]).toEqual(['50 minutes', '3 hours', '3 hours 21 min']);
  expect([time(1), time(59), time(60), time(95), time(5640)]).toEqual(['1 minute', '59 minutes', '1 hour', '1.6 hours', '94 hours']);
  expect([length(60), length(125)]).toEqual(['1 h', '2 h 5 min']);
  expect([ratingWord(0), ratingWord(0.5), ratingWord(5)]).toEqual(['Tap a seat', 'Walked out', 'A favourite']);
  expect([airsOn('2026-12-24', NOW), airsOn('2026-12-26', NOW), airsOn('2027-01-03', NOW)]).toEqual(['Tomorrow', 'In 3 days', '3 Jan']);
});

describe('tonight', () => {
  const all = candidates({ upNext: [tv('Bear', 30), tv('Severance', 50), tv('Later', 50, {}, '2027-01-04'), tv('Again', 50, { status: 'rewatching' }), tv('Caught up', 50, { watchedEpisodeCount: 10 }, null)], watchlist: { films: [film('Aftersun', 101), film('Unknown', 0)] } }, NOW);
  test('leaves out what you cannot watch', () => expect(all.map((c) => c.id)).toEqual(['Bear', 'Severance', 'Aftersun']));
  test('a close show, then a close film, then the longest that fits', () => {
    expect(pick(60, all).best.id).toBe('Severance');
    expect(pick(105, all).best.id).toBe('Aftersun');
    expect(pick(80, all).best.id).toBe('Severance');
    expect(pick(180, all).count).toBe(3);
  });
  test('nothing that short still knows the quickest', () => { expect(pick(20, all).best).toBeNull(); expect(pick(20, all).quickest.id).toBe('Bear'); });
  test('an empty diary', () => expect(pick(60, candidates({}))).toEqual({ best: null, also: [], count: 0, quickest: null }));
});

test('home rows and the week', () => {
  expect(rowState(tv('a', 30, {}, '2026-12-25'), NOW)).toEqual({ airs: 'In 2 days' });
  const items = [tv('half', 1, { watchedEpisodeCount: 5 }), tv('none', 1, { airedEpisodeCount: 0 }), tv('most', 1, { watchedEpisodeCount: 9 })];
  expect(sortUpNext(items, 'nearly').map((i) => i.track.tvId)).toEqual(['most', 'half', 'none']);
  const days = week([{ tvId: '1', title: 'A', season: 2, episode: 1, airDate: '2026-12-24' }, { tvId: '1', title: 'A', season: 2, episode: 2, airDate: '2026-12-24' }], NOW);
  expect([days.length, days[0].short, days[1].shows[0].detail]).toEqual([7, 'Today', 'S2, 2 episodes']);
});

test('the library sorts', () => {
  const items = [['The Bear', 2022, 8], ['Élite', 2018, null], ['Alien', 1979, 10], ['A', 2000, 2]].map(([t, y, r], i) => ({ k: i % 2 ? 'tv' : 'movie', id: String(i), t, y, r, p: `/${i}`, l: ['watched'] }));
  const names = (sort, type) => arrange(items, { list: 'watched', sort, type, colours: { '/0': 0xff0000 } }).map((i) => i.t);
  expect(names('title')).toEqual(['A', 'Alien', 'The Bear', 'Élite']);
  expect(names('year')[0]).toBe('The Bear');
  expect(names('rating')).toEqual(['Alien', 'The Bear', 'A', 'Élite']);
  expect(names('colour')).toEqual(['The Bear', 'Élite', 'Alien', 'A']);
  expect(names('recent', 'films')).toEqual(['The Bear', 'Alien']);
  expect(handOf(items).map((i) => i.t)).toEqual(['Alien', 'The Bear']);
  expect(dominant([200, 20, 20, 255, 128, 128, 128, 255])).toBe((200 << 16) | (20 << 8) | 20);
});

test('search puts the closest name first', () => {
  const found = [{ id: 1, media_type: 'movie', title: 'Alien Nation' }, { id: 2, media_type: 'movie', title: 'Aliens' }, { id: 3, media_type: 'movie', title: 'Alien' }];
  expect(rank(found, 'alien').map((i) => i.id)).toEqual([3, 1, 2]);
  expect(inLibrary([{ id: '1', k: 'movie', t: 'WALL·E', l: [] }, { id: '2', k: 'tv', t: 'The Wire', l: [] }], 'walle').map((i) => i.id)).toEqual(['1']);
  expect(inLibrary([{ id: '1', k: 'movie', t: 'A', l: [] }], '  ')).toEqual([]);
  expect(takeTurns([[{ media_type: 'a', id: 1 }, { media_type: 'a', id: 2 }], [{ media_type: 'b', id: 1 }]]).map((i) => i.media_type + i.id)).toEqual(['a1', 'b1', 'a2']);
});

test('a month starts on Monday', () => {
  const m = monthDays('2026-12', [{ watchedAt: new Date(2026, 11, 3, 23, 30).toISOString() }, { watchedAt: null }], NOW);
  expect([m.lead, m.days.length, m.days[2].logs.length, m.days[22].future, m.days[23].future]).toEqual([1, 31, 1, false, true]);
  expect([moveMonth('2026-12', 1), moveMonth('2026-01', -1)]).toEqual(['2027-01', '2025-12']);
});

describe('the year of seats', () => {
  const mins = Array(365 + 357).fill(0);
  mins[365] = 60; mins[366] = 1200; mins[370] = 240;
  const house = buildHouse({ today: '2026-12-23', days: { start: '2025-01-01', mins }, names: { '2026-01-06': ['Dune', 'The Bear', 'Alien'] }, months: { start: '2026-01', mins: [1500] } });
  test('everything logged in one day is not your longest night', () => {
    expect(house.top).toBe(240);
    expect(houseLine(house, 'year', 'longest')).toBe('Your longest was Tuesday 6 January: 4 h.');
    expect(reading(house, 1).line).toMatch(/Logged all at once/);
    expect(reading(house, 5).line).toMatch(/Dune, The Bear and more/);
  });
  test('every seat has a place in every arrangement, inside the picture', () => {
    for (const [w, h] of [[1200, 420], [350, 420]]) for (const range of ['week', 'month', 'year', 'all']) for (const order of ['calendar', 'weekdays', 'longest']) {
      const { frames } = seatPlan(house, range, order, w, h);
      expect(frames).toHaveLength(house.nights.length + house.months.length);
      frames.forEach((f) => {
        expect(Object.values(f).every(Number.isFinite)).toBe(true);
        if (f.a) expect(f.x > 0 && f.x < w && f.y > 0 && f.y < h && f.w > 0 && f.h > 0).toBe(true);
      });
    }
  });
  test('finds the seat under a finger, and only lit ones', () => {
    const { frames } = seatPlan(house, 'year', 'calendar', 1200, 420);
    expect(nearestSeat(house, frames, frames[5].x, frames[5].y)).toBe(5);
    expect(nearestSeat(house, frames, frames[200].x, frames[200].y)).toBe(-1);
  });
  test('brightness', () => expect([level(0, 240), level(1, 240), level(240, 240)]).toEqual([null, 0, 4]));
  test('the race needs last year', () => {
    expect(yearRace({ days: { start: '2025-01-01', mins } })).toBeNull();
    const busy = Array(365 + 20).fill(60);
    expect(yearRace({ days: { start: '2025-01-01', mins: busy } }).today).toBe(19);
  });
});

test('an empty diary has no zeros or NaN to show', () => {
  expect(doorTitle({})).toBeNull();
  expect(headline({}, true)).toEqual({ text: "You're just getting started", detail: null });
  expect(pageFor({}, 'year')).toMatchObject({ quiet: true, big: 'Nothing yet', shows: [], genres: [] });
  expect([theRoom([], {}), walkOuts([]), backToBack(0), buildHouse(null), nextBadge(badges({}))]).toEqual([null, null, null, null, null]);
  expect(JSON.stringify(badges({}))).not.toMatch(/NaN|undefined/);
});

test('badges', () => {
  localStorage.clear();
  const all = badges({ overview: { episodeCount: 499, filmCount: 1, tvMins: 90 } });
  expect(all.find((b) => b.id === 'ep-500').away).toBe('1 episode from your next badge');
  expect(all.find((b) => b.id === 'tv-24h').soFar).toBe('1 of 24 hours.');
  expect(nextBadge(all).id).toBe('ep-500');
  expect(takeNew(all, 'alex').size).toBe(3);
  expect(takeNew(all, 'alex').size).toBe(0);
  expect([walkSeats(3, 10), walkSeats(1, 200), walkSeats(199, 200)]).toEqual([[3, 10], [1, 24], [23, 24]]);
});

test('where the two of you are', () => {
  const at = (season, episode, seen = []) => ({ next: { season, episode }, seen });
  const say = (mine, theirs) => finding(standing({ mine, theirs }), 'Sam');
  expect(say(at(1, 3, ['1-1', '1-2']), at(1, 3, ['1-1', '1-2']))).toBe("You're in step");
  expect(say(at(1, 1), at(1, 3, ['1-1', '1-2']))).toBe('Sam is 2 ahead');
  expect(say(at(1, 3, ['1-1', '1-2', '0-4']), at(1, 1))).toBe("You're 2 ahead");
  expect(say({ next: null, seen: ['1-1'] }, { next: null, seen: ['1-1'] })).toBe("You're both up to date");
  expect(say({ ...at(1, 1), rewatching: true }, at(1, 1))).toBe("You're rewatching this");
  expect([cleanCode(' k7q-m2x '), cleanCode('K7QM2'), cleanCode('K7QM20')]).toEqual(['K7QM2X', null, null]);
});

test('how a show stands', () => {
  const seasons = [{ number: 1, count: 3 }, { number: 2, count: 3 }];
  const log = readLog({ episodes: [{ seasonNumber: 1, episodeNumber: 3 }], tracking: { status: 'watching', nextSeason: 1, nextEpisode: 3 } });
  expect(nextEpisode(log, seasons, { 1: [{ episode_number: 3 }] })).toEqual({ season: 2, episode: 1 });
  expect(progressLine(showState(log), { log, total: 6 })).toBe('1 of 6 episodes watched');
  const fresh = readLog({});
  expect([showState(fresh, {}), nextEpisode(fresh, seasons, {})]).toEqual(['new', { season: 1, episode: 1 }]);
});

test("someone's work: yours first, never as themselves", () => {
  const cast = [{ id: 1, media_type: 'movie', title: 'Big', release_date: '2000-01-01', vote_count: 900, character: 'Ann' }, { id: 2, media_type: 'tv', name: 'Talk', first_air_date: '2001-01-01', character: 'Self - Guest' }, { id: 3, media_type: 'movie', title: 'Small', release_date: '2001-01-01', vote_count: 2 }, { id: 4, media_type: 'movie', title: 'Soon', release_date: '2030-01-01' }];
  const work = works({ cast }, 'Acting', new Set(['movie3']), '2026-12-23');
  expect([work.all.map((c) => c.id), worksLine(work)]).toEqual([[3, 1, 4], "You've seen 1 of the 2 films and shows here."]);
});

test('one name for each streaming service', () => {
  const flatrate = ['Paramount Plus', 'Paramount+ Amazon Channel', 'Paramount Plus Basic with Ads', 'Crave Amazon Channel', 'Netflix Standard with Ads'].map((provider_name, provider_id) => ({ provider_name, provider_id }));
  expect(providersIn({ CA: { flatrate } }, 'CA').map((p) => p.provider_name)).toEqual(['Paramount+', 'Crave', 'Netflix']);
  expect(providersIn(undefined, 'CA')).toEqual([]);
});

test('what goes on a shared picture', () => {
  const film = filmPicture({ title: 'Heat', release_date: '1995-12-15' }, { rating: 9, watchedAt: '2026-03-03T20:00:00', note: 'private' }, new Date('2026-12-23T12:00:00'));
  expect(film.line).toBe('Watched on 3 March');
  expect(film.seats.map((s) => s.you)).toEqual([1, 1, 1, 1, 0.5]);
  expect(JSON.stringify(film)).not.toContain('private');
  const season = { title: 'Andor', season: 1, keys: ['1-1', '1-2', '1-3'], partner: 'Sam' };
  expect(seasonPicture({ ...season, watched: ['1-1', '1-2', '1-3'], theirs: ['1-1', '1-2', '1-3'] })).toMatchObject({ line: 'Season 1, all 3 episodes', pairLine: 'Season 1 with Sam', together: true });
  expect(seasonPicture({ ...season, watched: ['1-1', '1-2'], theirs: ['1-1'] })).toMatchObject({ line: 'Season 1, 2 of 3 episodes', together: false });
  [1, 5, 10, 24, 120].forEach((n) => { const seats = shareSeats(n); expect(seats).toHaveLength(n); seats.forEach((s) => { expect(s.x - s.w / 2).toBeGreaterThan(15); expect(s.y + s.h / 2).toBeLessThan(487); }); });
});

test('files from another app', () => {
  const file = (name, size = 10) => ({ name, size });
  expect(problemWith([file('a.zip')])).toBe('');
  expect(problemWith([file('ratings.csv'), file('watchlist.CSV'), file('x.json')])).toBe('');
  expect(problemWith([])).toMatch(/couldn't read/);
  expect(problemWith([file('cat.png')])).toMatch(/couldn't read/);
  expect(problemWith([file('a.csv', 30e6), file('b.csv', 30e6)])).toMatch(/50 MB/);
  // A folder Safari unzipped: what they deleted over there stays deleted.
  expect(['lb/diary.csv', 'lb/likes/films.csv', 'lb/deleted/diary.csv', 'lb/orphaned/diary.csv', '__MACOSX/lb/._diary.csv', 'lb/readme.txt'].filter(usable)).toEqual(['lb/diary.csv', 'lb/likes/films.csv']);
  expect(result({ titles: 1248, minutes: 253140, earliestYear: 2017 })).toBe('1,248 titles and 4,219 hours are in your diary, going back to 2017.');
  expect(result({ titles: 1, minutes: 90, earliestYear: null, shortened: 1 })).toBe('1 title and 1 hour are in your diary. One long review was cut to 500 characters.');
  expect(result({ titles: 3, minutes: 0, earliestYear: null })).toBe('3 titles are in your diary.');
  expect(SOURCES.map((s) => s.id)).toEqual(['letterboxd', 'trakt', 'simkl', 'imdb', 'tvtime']);
});
