import { number } from './words';

/** id, title, what for, what's counted, how many it takes. */
const CATALOG = [
  ['ep-1', 'Lights down', 'First episode', 'episodes', 1], ['ep-100', 'Hundredth seat', '100 episodes', 'episodes', 100],
  ['ep-500', 'Season regular', '500 episodes', 'episodes', 500], ['ep-1000', 'Marathon member', '1,000 episodes', 'episodes', 1000],
  ['finish-1', 'Series closed', 'Finish a show', 'finished', 1], ['finish-10', 'Ten finales', '10 shows finished', 'finished', 10],
  ['tv-24h', 'A day of TV', '24 hours of episodes', 'tvMins', 24 * 60], ['tv-100h', 'TV resident', '100 hours of episodes', 'tvMins', 100 * 60],
  ['show-critic', 'Series critic', 'Rate 5 shows', 'showRatings', 5],
  ['film-1', 'First screening', 'First film', 'films', 1], ['film-25', 'Short stack', '25 films', 'films', 25], ['film-50', 'Half century', '50 films', 'films', 50],
  ['film-100', 'Century club', '100 films', 'films', 100], ['film-24h', 'A day of films', '24 hours of films', 'filmMins', 24 * 60],
  ['film-100h', 'Cinema regular', '100 hours of films', 'filmMins', 100 * 60], ['critic', 'House critic', 'Rate 10 films', 'filmRatings', 10],
  ['streak-7', 'Week in a row', '7-day streak', 'streak', 7], ['streak-30', 'Month in the dark', '30-day streak', 'streak', 30], ['binge', 'One more', '5 titles in a day', 'binge', 5],
];
const UNIT = { episodes: 'episodes', finished: 'shows', tvMins: 'hours', filmMins: 'hours', showRatings: 'ratings', filmRatings: 'ratings', films: 'films', streak: 'days', binge: 'titles' };

export function badges(stats) {
  const o = stats?.overview || {}, a = stats?.activity || {};
  const have = {
    episodes: o.episodeCount, films: o.filmCount, tvMins: o.tvMins, filmMins: o.filmMins, finished: stats?.library?.finished, binge: stats?.funFacts?.biggestBinge?.count,
    streak: Math.max(a.streak || 0, a.longestStreak || 0), filmRatings: stats?.ratings?.films?.count, showRatings: stats?.ratings?.shows?.count,
  };
  return CATALOG.map(([id, title, detail, what, target]) => {
    const now = have[what] || 0, unit = UNIT[what], hours = unit === 'hours', size = hours ? 60 : 1, done = Math.floor(now / size), all = target / size, gap = all - done;
    return {
      id, title, detail, earned: now >= target, progress: Math.min(1, now / target),
      mark: hours ? `${all}h` : target >= 1000 ? `${target / 1000}k` : String(target),
      soFar: `${number(done)} of ${number(all)} ${what === 'binge' ? 'in a day' : unit}.`,
      away: `${number(gap)} ${gap === 1 ? unit.slice(0, -1) : unit} from your next badge`,
    };
  });
}
/** The unfinished one you're nearest to. */
export const nextBadge = (all) => all.filter((b) => !b.earned && b.progress > 0).reduce((a, b) => (a && a.progress >= b.progress ? a : b), null);

/** Badges earned since you last looked. Asking marks them seen. */
export function takeNew(all, who) {
  const key = `marquee-badges:${who}`, earned = all.filter((b) => b.earned).map((b) => b.id);
  let seen = [];
  try { seen = JSON.parse(localStorage.getItem(key)) || []; } catch { /* Then they're all new. */ }
  localStorage.setItem(key, JSON.stringify([...new Set([...seen, ...earned])]));
  return new Set(earned.filter((id) => !seen.includes(id)));
}
