import { useEffect, useState, useSyncExternalStore } from 'react';
import { v4 } from '../lib/id';
import { aired, isAhead, keyOf, nextEpisode, press, readLog, realSeasons, watchedCount, watchedIn } from '../lib/show';
import { inStep } from '../lib/pair';
import { outdate, peek } from './cache';
import { pair as pairApi, show as showApi, tmdb, unsure, wrong } from './api';
import { tell } from '../house/parts';

const live = {
  detail: (id) => tmdb(`tv/${id}`, { append_to_response: 'credits,similar,videos,watch/providers' }),
  mine: showApi.mine,
  season: showApi.season,
  save: (body, rewatching) => (rewatching ? showApi.rewatch('mark-batch', body) : showApi.markBatch(body)),
  takeOut: (body, rewatching) => (rewatching ? showApi.rewatch('unmark-batch', body) : showApi.unmarkBatch(body)),
  mark: showApi.mark,
  update: showApi.update,
  together: (body) => pairApi.send('watched', body),
  apart: (body) => pairApi.send('unwatched', body),
};

/**
 * One show: what it is, what you've watched, and every change you can make.
 * Ticks land at once; saves go out one at a time, and a failed one is put back.
 */
export class ShowModel {
  constructor(id, { server = live, pair = () => peek('pair'), say = tell } = {}) {
    Object.assign(this, { id: String(id), server, pair, say });
    this.state = { detail: null, log: null, seasons: [], episodes: {}, missing: [], season: null, error: null, finished: null, ask: null, open: null };
    this.watchers = new Set();
    this.line = Promise.resolve();
    this.waiting = 0;
    this.celebrated = new Set();
  }

  subscribe = (fn) => { this.watchers.add(fn); return () => this.watchers.delete(fn); };
  read = () => this.state;
  set(change) { this.state = { ...this.state, ...change }; this.watchers.forEach((fn) => fn()); }
  setLog(change) { this.set({ log: { ...this.state.log, ...change } }); }

  get next() { const { log, seasons, episodes } = this.state; return log && nextEpisode(log, seasons, episodes); }
  get total() { return this.state.detail?.number_of_episodes || realSeasons(this.state.seasons).reduce((n, s) => n + s.count, 0); }
  isDone(number) { const s = this.state.seasons.find((x) => x.number === number); return Boolean(s?.count) && watchedIn(this.state.log, number) >= s.count; }
  isShared(ep) {
    return !this.state.log.rewatching && Boolean(this.next) && keyOf(ep) === `${this.next.season}-${this.next.episode}` && inStep(this.pair(), this.id, this.next);
  }

  /* Loading */

  async load() {
    this.set({ error: null });
    try {
      const [detail, mine] = await Promise.all([this.state.detail || this.server.detail(this.id), this.server.mine(this.id)]);
      const seasons = (detail.seasons || []).map((s) => ({ number: s.season_number, count: s.episode_count || 0, name: s.name }));
      // An episode logged while this was on its way is newer than the answer.
      this.set({ detail, seasons, log: this.waiting && this.state.log ? this.state.log : readLog(mine) });
      seasons.forEach((s) => { if (this.isDone(s.number)) this.celebrated.add(s.number); });
      if (this.state.season === null) {
        const real = realSeasons(seasons), last = real[real.length - 1]?.number, wanted = this.next?.season ?? this.state.log.tracking?.lastSeason ?? last;
        this.set({ season: (real.find((s) => s.number === wanted) || real[real.length - 1] || seasons[0])?.number ?? 1 });
      }
      this.choose(this.state.season);
    } catch (error) {
      this.set({ error });
    }
  }

  choose(season) {
    this.set({ season });
    // The ones either side too, so sliding never waits.
    return Promise.all([season, season - 1, season + 1].map((n) => this.fetch(n)));
  }

  async fetch(number) {
    const { episodes, seasons } = this.state;
    if (episodes[number] || !seasons.some((s) => s.number === number && s.count)) return;
    try {
      const found = await this.server.season(this.id, number);
      this.set({ episodes: { ...this.state.episodes, [number]: found }, missing: this.state.missing.filter((n) => n !== number) });
    } catch {
      this.set({ missing: [...new Set([...this.state.missing, number])] });
    }
  }

  /** Every episode in these seasons, or null if any of them won't load. */
  async catalog(numbers) {
    await Promise.all(numbers.map((n) => this.fetch(n)));
    const found = numbers.map((n) => this.state.episodes[n]);
    return found.every(Boolean) ? found.flat() : null;
  }

  /* Ticking episodes */

  async tap(ep) {
    const { log, seasons } = this.state;
    let catalog = null;
    if (aired(ep) && !log.watched.has(keyOf(ep)) && isAhead(ep, this.next)) {
      catalog = await this.catalog(seasons.map((s) => s.number).filter((n) => n > 0 && n <= ep.season_number && !this.isDone(n)));
    }
    const { does, episodes } = press(ep, { next: this.next, catalog, watched: this.state.log.watched, rewatching: this.state.log.rewatching });
    if (does === 'log') return episodes.length === 1 && this.isShared(ep) ? this.set({ ask: ep }) : this.add(episodes);
    if (does === 'open') return this.set({ open: ep });
    if (does === 'takeBack') return this.takeBack([ep]);
    if (does === 'unknown') this.say("Couldn't load the earlier seasons. Try again.");
    return undefined;
  }

  async tapNext() {
    const { next } = this;
    if (!next) return;
    await this.choose(next.season);
    const ep = this.state.episodes[next.season]?.find((e) => e.episode_number === next.episode);
    if (ep) await this.tap(ep); else this.say("Couldn't load that episode. Try again.");
  }

  async markSeason(number) {
    const all = await this.catalog([number]);
    if (!all) return this.say("Couldn't load that season. Try again.");
    return this.add(all.filter((e) => aired(e) && !this.state.log.watched.has(keyOf(e))));
  }

  async markShow() {
    const all = await this.catalog(realSeasons(this.state.seasons).map((s) => s.number).filter((n) => !this.isDone(n)));
    if (!all) return this.say("Couldn't load every season. Try again.");
    return this.add(all.filter((e) => aired(e) && !this.state.log.watched.has(keyOf(e))));
  }

  /** `both` puts it in the two diaries. */
  async add(episodes, { both = false } = {}) {
    if (!episodes.length) return;
    const before = this.state.log, keys = episodes.map(keyOf), now = new Date().toISOString();
    const merge = (map, value) => ({ ...map, ...Object.fromEntries(keys.map((k, i) => [k, value(k, episodes[i])])) });
    this.setLog({
      watched: new Set([...before.watched, ...keys]), watchlist: false,
      plays: merge(before.plays, (k) => before.plays[k] || 1), watchedAt: merge(before.watchedAt, (k) => before.watchedAt[k] || now), names: merge(before.names, (k, e) => e.name),
    });
    const done = Math.max(0, ...episodes.map((e) => e.season_number).filter((n) => n > 0 && this.isDone(n)));
    const finale = done && !this.celebrated.has(done);
    if (finale) { this.celebrated.add(done); this.set({ finished: { season: done, at: Date.now() } }); }

    const clientId = both ? v4() : undefined;
    const one = episodes[0], body = both ? { ...this.single(one), clientId } : this.batch(episodes, true);
    const change = { episodes, before, both, body, over: false };
    const text = both ? 'Logged for you both' : finale ? `Season ${done} finished` : episodes.length > 1 ? `${episodes.length} episodes logged` : `Episode ${one.episode_number} logged`;
    this.say(text, { back: () => this.undo(change), extra: finale ? ['Share', () => this.set({ sharing: done })] : ['Rate it', () => this.set({ open: episodes[episodes.length - 1] })] });

    await this.inLine(async () => {
      try {
        const answer = both ? await this.server.together(body) : await this.server.save(body, before.rewatching);
        this.apply(answer);
        if (answer?.completed && before.rewatching) { change.over = true; this.say('Rewatch finished'); }
        outdate('pair');
      } catch (err) {
        change.over = true;
        this.putBack(episodes, before);
        this.say(both ? wrong(err, unsure(err) && err.response ? "We couldn't check that saved. Look again in a moment." : "Couldn't log that for you both. Try again.") : wrong(err, "Couldn't log that. Try again."));
        // It may have saved after all.
        if (unsure(err)) this.load();
      }
    });
  }

  /** Takes back exactly what that press added. */
  async undo(change) {
    if (change.over) return;
    change.over = true;
    const { episodes, before, both, body } = change;
    this.putBack(episodes, before);
    await this.inLine(async () => {
      try {
        if (both) {
          const answer = await this.server.apart(body);
          this.apply(answer, !before.watched.size);
          if (!answer.both) this.say(`Taken out of yours. ${this.pair()?.name || 'Their'}'s stays.`);
          outdate('pair');
        } else {
          this.apply(await this.server.takeOut(this.batch(episodes, false), before.rewatching), !before.watched.size);
        }
        // Logging took it off the watchlist and out of Paused.
        if (before.watchlist) await showApi.watchlist(this.idBody(), true);
        if (['paused', 'dropped'].includes(before.tracking?.status)) this.apply(await showApi.pause(this.id, before.tracking.status));
      } catch {
        this.failed("Couldn't undo that. Try again.");
      }
    });
  }

  async takeBack(episodes) {
    const { watched } = this.state.log;
    this.setLog({ watched: new Set([...watched].filter((k) => !episodes.some((e) => keyOf(e) === k))) });
    await this.inLine(async () => {
      try {
        this.apply(await this.server.takeOut(this.batch(episodes, false), true));
      } catch {
        this.setLog({ watched: new Set([...this.state.log.watched, ...episodes.map(keyOf).filter((k) => watched.has(k))]) });
        this.say("Couldn't change that. Try again.");
      }
    });
  }

  /** Only these episodes go back to how they were; anything logged since stays. */
  putBack(episodes, before) {
    const log = this.state.log, watched = new Set(log.watched);
    const maps = Object.fromEntries(['plays', 'watchedAt', 'names', 'ratings', 'notes'].map((m) => [m, { ...log[m] }]));
    episodes.map(keyOf).forEach((k) => {
      if (!before.watched.has(k)) watched.delete(k);
      Object.keys(maps).forEach((m) => { if (before[m][k] === undefined) delete maps[m][k]; else maps[m][k] = before[m][k]; });
    });
    this.setLog({ ...maps, watched, watchlist: before.watchlist });
    this.celebrated.forEach((n) => { if (!this.isDone(n)) this.celebrated.delete(n); });
  }

  /* Everything else: ask the server, then show what it says */

  async run(work, done, fail = "Couldn't change that. Try again.") {
    await this.inLine(async () => {
      try {
        await work();
        this.setLog(readLog(await this.server.mine(this.id)));
        if (done) this.say(done);
      } catch (err) {
        this.failed(wrong(err, fail));
      }
    });
  }

  favourite(on) { this.setLog({ favourite: on }); return this.run(() => showApi.favourite(this.idBody(), on), on ? 'Added to favourites' : 'Out of your favourites'); }
  watchlist(on) { this.setLog({ watchlist: on }); return this.run(() => showApi.watchlist(this.idBody(), on), on ? 'Saved to your watchlist' : 'Off your watchlist'); }
  pause(on) { return this.run(() => (on ? showApi.pause(this.id) : showApi.resume(this.id)), on ? 'Paused. Find it in Library.' : 'Back in Up next'); }
  rate(stars) { return this.run(() => showApi.rate(this.id, stars || null), 'Rating saved'); }
  watchAgain(ep) { return this.run(() => showApi.rewatch('log', { ...this.single(ep) }), `Episode ${ep.episode_number} logged again`); }
  /** Takes away the latest watch. The first one goes last, with its rating and note. */
  remove(episodes, done) { return this.state.log.rewatching ? this.takeBack(episodes) : this.run(() => showApi.rewatch('undo-play-batch', this.batch(episodes, false)), done); }
  async unmarkSeason(number) {
    const all = await this.catalog([number]);
    if (!all) return this.say("Couldn't load that season. Try again.");
    const old = all.filter((e) => this.state.log.watched.has(keyOf(e)));
    return this.state.log.rewatching ? this.takeBack(old) : this.remove(old, `Season ${number} taken back`);
  }
  async startRewatch(on) {
    await this.run(() => showApi.rewatch(on ? 'start' : 'cancel', { tvId: this.id, totalEpisodes: this.total, airedEpisodeCount: this.total }), on ? 'Rewatch started. Your first run is kept.' : 'Back to your first run');
    this.celebrated.clear();
    if (on && this.state.log.rewatching) this.choose(this.next?.season || 1);
  }

  /** Saves the day, note and rating of one episode, logging it first when it's new. */
  async write(ep, { stars, note, watchedAt }) {
    const where = { tvId: this.id, seasonNumber: ep.season_number, episodeNumber: ep.episode_number };
    // In a rewatch the note belongs to the first run, and logging afresh would end the rewatch.
    const isNew = !this.state.log.rewatching && !this.state.log.watched.has(keyOf(ep));
    await (isNew ? this.server.mark({ ...this.single(ep), note, rating: stars || undefined, watchedAt }) : this.server.update({ ...where, note, rating: stars || null, watchedAt }));
    this.setLog(readLog(await this.server.mine(this.id)));
  }

  /* Helpers */

  /** Saves run one after another, so two quick taps can't cross on the server. */
  inLine(work) {
    this.waiting += 1;
    this.line = this.line.then(work).finally(() => { this.waiting -= 1; });
    return this.line;
  }

  apply(answer, emptied) {
    if (answer?.tracking) this.setLog({ tracking: answer.tracking, rewatching: answer.tracking.status === 'rewatching' });
    else if (emptied) this.setLog({ tracking: null });
    // More taps on the way know better than this answer.
    if (this.waiting <= 1 && answer?.playCounts) this.setLog({ plays: answer.playCounts });
  }

  failed(message) {
    this.say(message);
    this.load();
  }

  idBody() { const { detail } = this.state; return { tvId: this.id, tvTitle: detail?.name, tvPosterImage: detail?.poster_path }; }
  after(ep) { return this.state.episodes[ep.season_number]?.find((e) => e.episode_number > ep.episode_number && !this.state.log.watched.has(keyOf(e))); }
  /** The server works out what's next from TMDB, so ours is only a fallback. Except in a rewatch, where it keeps what we say. */
  about(last) {
    const { next } = this, { log, episodes } = this.state;
    const later = log.rewatching
      ? next && { season_number: next.season, episode_number: next.episode, name: episodes[next.season]?.find((e) => e.episode_number === next.episode)?.name }
      : last && this.after(last);
    return {
      ...this.idBody(), tvBackdropImage: this.state.detail?.backdrop_path, totalEpisodes: this.total, airedEpisodeCount: this.total,
      ...(later && { nextSeason: later.season_number, nextEpisode: later.episode_number, nextEpisodeName: later.name }),
    };
  }
  row(ep) { return { seasonNumber: ep.season_number, episodeNumber: ep.episode_number, runtimeMinutes: ep.runtime || undefined, episodeName: ep.name, tmdbEpisodeId: String(ep.id || '') }; }
  single(ep) { return { ...this.about(ep), ...this.row(ep) }; }
  batch(episodes, logging) { return { ...this.about(logging && episodes[episodes.length - 1]), episodes: episodes.map((e) => this.row(e)) }; }
}

export function useShow(id) {
  const [model, setModel] = useState(() => new ShowModel(id));
  if (model.id !== String(id)) setModel(new ShowModel(id));
  const state = useSyncExternalStore(model.subscribe, model.read);
  useEffect(() => { model.load(); }, [model]);
  return { model, ...state, count: state.log ? watchedCount(state.log) : 0 };
}
