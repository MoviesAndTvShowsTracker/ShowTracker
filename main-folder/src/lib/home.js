import { addDays, airsOn, dayKey, daysBetween, format } from './dates';
import { episodeLine, plural } from './words';

/** The next episode the server gave for a show, or null. */
export function nextOf(track) {
  if (!track?.nextSeason || !track.nextEpisode || track.status === 'completed') return null;
  return { season: track.nextSeason, episode: track.nextEpisode, name: track.nextEpisodeName || null };
}

export const minutesOf = (item) => [item.nextRuntime, item.track.nextEpisodeRuntime].find((m) => m > 0) || null;

/** What a row on Home can do: log it, wait for it, or only open. */
export function rowState(item, now = new Date()) {
  if (item.track.status === 'rewatching' || !nextOf(item.track)) return { open: true };
  if (!item.nextAirDate || daysBetween(now, item.nextAirDate.slice(0, 10)) <= 0) return { log: true };
  return { airs: airsOn(item.nextAirDate.slice(0, 10), now) };
}

export function progress(track) {
  const total = track.airedEpisodeCount || track.totalEpisodes || 0;
  return total > 0 ? Math.min(1, (track.watchedEpisodeCount || 0) / total) : null;
}

/** Shows we don't know the length of go last. */
export function sortUpNext(items, by) {
  if (by === 'recent') return items;
  const last = by === 'nearly' ? -1 : 2;
  const share = (item) => progress(item.track) ?? last;
  return [...items].sort((a, b) => (by === 'nearly' ? share(b) - share(a) : share(a) - share(b)));
}

/** The next seven days, and what lands on each. */
export function week(agenda, now = new Date()) {
  return Array.from({ length: 7 }, (_, i) => {
    const date = addDays(now, i), key = dayKey(date), shows = new Map();
    for (const ep of agenda || []) {
      if (String(ep.airDate).slice(0, 10) !== key) continue;
      const show = shows.get(ep.tvId) || { id: ep.tvId, title: ep.title, poster: ep.posterPath, first: ep, count: 0 };
      show.count = Math.max(show.count + 1, ep.dayCount || 1);
      shows.set(ep.tvId, show);
    }
    return {
      key, short: i ? format(date, { weekday: 'short' }) : 'Today', number: date.getDate(),
      shows: [...shows.values()].map((s) => ({ ...s, detail: s.count > 1 ? `S${s.first.season}, ${plural(s.count, 'episode')}` : episodeLine({ ...s.first, name: s.first.episodeName }) })),
    };
  });
}

export const isNewDiary = (feed) => !feed.upNext?.length && !feed.pausedCount && !feed.thisWeek?.length && !feed.recent?.length
  && !feed.watchlist?.films?.length && !feed.watchlist?.tv?.length;
