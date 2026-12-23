import { daysBetween, format } from './dates';
import { plural } from './words';

export const keyOf = (ep) => `${ep.season_number}-${ep.episode_number}`;
export const aired = (ep, now = new Date()) => Boolean(ep.air_date) && daysBetween(ep.air_date, now) >= 0;
const after = (a, b) => a.season > b.season || (a.season === b.season && a.episode > b.episode);

/** Your side of a show, from what the server keeps. Episodes go by "season-episode". */
export function readLog(state) {
  const tracking = state.rewatch?.tracking || state.tracking || null;
  const rewatching = tracking?.status === 'rewatching';
  const rows = state.episodes || [];
  const by = (value) => Object.fromEntries(rows.map((r) => [`${r.seasonNumber}-${r.episodeNumber}`, value(r)]).filter(([, v]) => v));
  const session = state.rewatch?.activeSession;
  return {
    tracking, rewatching,
    watched: new Set((rewatching ? session?.episodes || [] : rows).map((r) => `${r.seasonNumber}-${r.episodeNumber}`)),
    plays: state.rewatch?.playCounts || {},
    ratings: by((r) => r.rating),
    notes: by((r) => (r.note || '').trim()),
    watchedAt: by((r) => r.watchedAt),
    names: by((r) => r.episodeName),
    favourite: Boolean(state.favorited),
    watchlist: Boolean(state.watchlisted),
    rewatchNumber: session?.sessionNumber || null,
  };
}

/** Specials never count. */
export const watchedCount = (log) => [...log.watched].filter((k) => !k.startsWith('0-')).length;
export const watchedIn = (log, season) => [...log.watched].filter((k) => k.startsWith(`${season}-`)).length;
export const realSeasons = (seasons) => seasons.filter((s) => s.number > 0 && s.count > 0).sort((a, b) => a.number - b.number);

/** What's next: the server's answer, until you've ticked it; then the first one after it we know of. A rewatch goes by its ticks. */
export function nextEpisode(log, seasons, loaded) {
  if (log.tracking?.status === 'completed') return null;
  const real = realSeasons(seasons), t = log.tracking;
  const told = !log.rewatching && t?.nextSeason && t.nextEpisode ? { season: t.nextSeason, episode: t.nextEpisode } : null;
  if (!told && !log.rewatching && watchedCount(log) > 0) return null;
  // Some shows keep counting from one season to the next.
  const start = (season) => ({ season, episode: loaded[season]?.[0]?.episode_number || 1 });
  let here = told || start(real[0]?.number || 1);
  while (log.watched.has(`${here.season}-${here.episode}`)) {
    const known = loaded[here.season], at = here.episode;
    const { season } = here, count = real.find((s) => s.number === season)?.count;
    if (known ? !known.some((e) => e.episode_number > at) : count && at >= count) {
      const later = real.find((s) => s.number > season);
      if (!later) return null;
      here = start(later.number);
    } else {
      here = { season: here.season, episode: here.episode + 1 };
    }
  }
  return here;
}

/** Specials aren't part of the run, so they're never ahead of you. */
export function isAhead(ep, next) {
  return Boolean(next) && ep.season_number > 0 && after({ season: ep.season_number, episode: ep.episode_number }, next);
}

/**
 * What pressing an episode does. Skipping ahead logs the ones before it too, so `catalog` must hold every
 * season up to here; null means one didn't load, and we don't guess.
 */
export function press(ep, { next, catalog, watched, rewatching }) {
  if (watched.has(keyOf(ep))) return rewatching ? { does: 'takeBack' } : { does: 'open' };
  if (!aired(ep)) return { does: 'wait' };
  if (!isAhead(ep, next)) return { does: 'log', episodes: [ep] };
  if (!catalog) return { does: 'unknown' };
  const here = { season: ep.season_number, episode: ep.episode_number };
  return {
    does: 'log',
    episodes: catalog
      .filter((e) => e.season_number > 0 && !after({ season: e.season_number, episode: e.episode_number }, here) && aired(e) && !watched.has(keyOf(e)))
      .sort((a, b) => a.season_number - b.season_number || a.episode_number - b.episode_number),
  };
}

export function showState(log, detail) {
  const status = log.tracking?.status;
  if (!status) {
    if (detail?.first_air_date && daysBetween(new Date(), detail.first_air_date) > 0) return 'premieres';
    return detail && !detail.first_air_date && ['Planned', 'In Production'].includes(detail.status) ? 'premieres' : 'new';
  }
  return { rewatching: 'rewatching', paused: 'paused', dropped: 'paused', completed: 'finished' }[status] || 'watching';
}

/** The one line under the title: how far you are. */
export function progressLine(state, { log, total, detail }) {
  const watched = watchedCount(log), far = total > 0 ? `${watched} of ${plural(total, 'episode')}` : plural(watched, 'episode');
  switch (state) {
    case 'premieres': return detail.first_air_date ? `Premieres ${format(detail.first_air_date, { day: 'numeric', month: 'long' })}` : 'Not aired yet';
    case 'watching': return `${far} watched`;
    case 'paused': return `${log.tracking.status === 'dropped' ? 'Stopped' : 'Paused'}, ${far} watched`;
    case 'rewatching': return `Rewatch ${log.rewatchNumber || 1}, ${far}`;
    case 'finished': {
      const times = log.tracking.timesCompleted;
      return `All ${plural(Math.max(watched, total), 'episode')} watched${times > 1 ? `, ${times} times` : ''}`;
    }
    default: return factsLine(detail);
  }
}

/** "5 seasons, 2008 to 2013" */
export function factsLine(detail) {
  const from = detail?.first_air_date?.slice(0, 4), to = detail?.last_air_date?.slice(0, 4);
  const years = from && (['Ended', 'Canceled'].includes(detail.status) ? (to && to !== from ? `${from} to ${to}` : from) : `since ${from}`);
  return [detail?.number_of_seasons && plural(detail.number_of_seasons, 'season'), years].filter(Boolean).join(', ');
}
