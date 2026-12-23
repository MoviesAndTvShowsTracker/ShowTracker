import { forgetEverything, load, outdate, peek } from './cache';
import { ShowModel } from './showModel';

jest.mock('../api/axios', () => ({ __esModule: true, default: { get: jest.fn(), post: jest.fn() } }));

const signIn = (id) => localStorage.setItem('userId', id);
const later = () => { let done, fail; const wait = new Promise((a, b) => { done = a; fail = b; }); return { wait, done, fail }; };

describe('what the server told us', () => {
  beforeEach(() => { localStorage.clear(); signIn('alex'); forgetEverything(); });

  test('a failed refresh keeps the last copy', async () => {
    await load('home', async () => 'yours');
    await load('home', async () => { throw new Error('asleep'); });
    expect(peek('home')).toBe('yours');
  });

  test('signing out leaves nothing for the next person', async () => {
    await load('home', async () => 'yours', { keep: true });
    expect(Object.keys(localStorage)).toContain('mq:alex:home');
    const slow = later(), task = load('library', () => slow.wait, { keep: true });
    forgetEverything();
    signIn('sam');
    slow.done('also yours');
    await task;
    expect(peek('home')).toBeUndefined();
    expect(peek('library')).toBeUndefined();
    expect(Object.keys(localStorage).filter((k) => k.startsWith('mq:'))).toEqual([]);
  });

  test('an answer from before a change is thrown away', async () => {
    const old = later(), task = load('home', () => old.wait);
    outdate('home');
    await load('home', async () => 'new');
    old.done('old');
    await task;
    expect(peek('home')).toBe('new');
  });
});

describe('logging a show', () => {
  const episodes = (season) => [1, 2, 3].map((n) => ({ id: season * 10 + n, season_number: season, episode_number: n, name: `Ep ${n}`, air_date: '2020-01-01', runtime: 45 }));
  const detail = { name: 'Severance', number_of_episodes: 6, seasons: [{ season_number: 0, episode_count: 3 }, { season_number: 1, episode_count: 3 }, { season_number: 2, episode_count: 3 }] };

  async function open(server = {}, rows = []) {
    const calls = [], said = [];
    const model = new ShowModel(1, {
      pair: () => null, say: (text, extra) => said.push({ text, ...extra }),
      server: {
        detail: async () => detail, mine: async () => ({ episodes: rows, tracking: null }), season: async (_, n) => episodes(n),
        save: async (body) => { calls.push(['save', body.episodes.map((e) => `${e.seasonNumber}-${e.episodeNumber}`)]); return {}; },
        takeOut: async (body) => { calls.push(['out', body.episodes.map((e) => `${e.seasonNumber}-${e.episodeNumber}`)]); return {}; },
        ...server,
      },
    });
    await model.load();
    return { model, calls, said, seen: () => [...model.state.log.watched].sort() };
  }

  test('pressing ahead logs the ones before it, never specials', async () => {
    const { model, calls } = await open();
    await model.tap(episodes(2)[0]);
    expect(calls).toEqual([['save', ['1-1', '1-2', '1-3', '2-1']]]);
  });

  test('a special logs only itself', async () => {
    const { model, calls } = await open();
    await model.tap(episodes(0)[2]);
    expect(calls).toEqual([['save', ['0-3']]]);
  });

  test('undo takes back only what that press added', async () => {
    const { model, calls, said, seen } = await open({}, [{ seasonNumber: 1, episodeNumber: 2 }]);
    await model.add(episodes(1).filter((e) => e.episode_number !== 2));
    await said[0].back();
    expect(calls[1]).toEqual(['out', ['1-1', '1-3']]);
    expect(seen()).toEqual(['1-2']);
  });

  test('two quick presses save one after the other', async () => {
    const first = later(), order = [];
    const { model, seen } = await open({ save: async (b) => { const n = b.episodes[0].episodeNumber; order.push(`start ${n}`); if (n === 1) await first.wait; order.push(`end ${n}`); return {}; } });
    const a = model.tap(episodes(1)[0]), b = model.tap(episodes(1)[1]);
    await new Promise((r) => setTimeout(r, 5));
    expect(seen()).toEqual(['1-1', '1-2']);
    first.done();
    await Promise.all([a, b]);
    expect(order).toEqual(['start 1', 'end 1', 'start 2', 'end 2']);
  });

  test('pressing the same one twice logs it once', async () => {
    const { model, calls } = await open();
    await Promise.all([model.tap(episodes(1)[0]), model.tap(episodes(1)[0])]);
    expect(calls).toHaveLength(1);
  });

  test('a failed save is put back, and later ones stay', async () => {
    const { model, seen, said } = await open({ save: async (b) => { if (b.episodes[0].episodeNumber === 1) throw Object.assign(new Error(), { response: { status: 400, data: {} } }); return {}; } });
    await Promise.all([model.tap(episodes(1)[0]), model.tap(episodes(1)[1])]);
    expect(seen()).toEqual(['1-2']);
    expect(said.some((s) => s.text === "Couldn't log that. Try again.")).toBe(true);
  });

  test('earlier seasons that will not load are not guessed at', async () => {
    const { model, calls, said } = await open({ season: async (_, n) => { if (n === 1) throw new Error('asleep'); return episodes(n); } });
    await model.tap(episodes(2)[0]);
    expect(calls).toEqual([]);
    expect(said[0].text).toMatch(/earlier seasons/);
  });

  describe('watching it all again', () => {
    const everything = [1, 2].flatMap((s) => [1, 2, 3].map((e) => ({ seasonNumber: s, episodeNumber: e })));
    async function again(ticked, server = {}) {
      const bodies = [];
      const mine = async () => ({ episodes: everything, tracking: { status: 'rewatching', nextSeason: undefined }, rewatch: { activeSession: { sessionNumber: 1, episodes: ticked } } });
      const opened = await open({ mine, save: async (body) => { bodies.push(body); return {}; }, takeOut: async (body) => { bodies.push(body); return {}; }, ...server });
      return { ...opened, bodies };
    }
    const two = everything.slice(0, 2);

    test('the end of a season leads into the next one', async () => {
      const { model, bodies } = await again(two);
      await model.add([episodes(1)[2]]);
      expect(bodies[0]).toMatchObject({ nextSeason: 2, nextEpisode: 1 });
    });

    test('taking one back makes it next again', async () => {
      const { model, bodies } = await again(two);
      await model.takeBack([episodes(1)[1]]);
      expect(bodies[0]).toMatchObject({ nextSeason: 1, nextEpisode: 2 });
    });

    test('a rewatch that lost its place finds it again', async () => {
      const { model } = await again(everything.slice(0, 3));
      expect(model.next).toEqual({ season: 2, episode: 1 });
    });

    test('a note on an episode from the first run changes that one, and never logs it afresh', async () => {
      const calls = [];
      const { model } = await again(two, { mark: async () => calls.push('mark'), update: async () => calls.push('update') });
      await model.write(episodes(2)[0], { stars: 4, note: 'Still good.' });
      expect(calls).toEqual(['update']);
    });
  });
});
