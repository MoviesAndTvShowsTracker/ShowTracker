import { addDays, dayKey, daysBetween, longDay, plainDay } from './dates';
import { LONGEST_NIGHT } from './nights';
import { countWord, length, number, plural, time, wholeHours } from './words';

export const RANGES = [['week', 'Week'], ['month', 'Month'], ['year', 'Year'], ['all', 'All time']];
export const ORDERS = [['calendar', 'Calendar'], ['weekdays', 'Weekdays'], ['longest', 'Longest']];

const quiet = (range) => !((range?.totals?.episodePlays || 0) + (range?.totals?.filmPlays || 0));

/** Three logs make a page worth reading. */
export const enough = (stats) => (stats?.overview?.filmPlayCount || 0) + (stats?.overview?.episodePlayCount || 0) >= 3;
/** This year, or everything when this year has nothing yet. */
export const openingRange = (stats) => (quiet(stats.ranges?.year) ? 'all' : 'year');

export function pageFor(stats, key) {
  const range = stats.ranges?.[key], tv = range?.totals?.tvMins || 0, film = range?.totals?.filmMins || 0, shares = {};
  // The server splits TV and films; put them back together by how long you spent on each.
  [[range?.taste?.tv?.genreByEpisodes, tv], [range?.taste?.films?.genreByCount, film]].forEach(([list, weight]) => {
    (list || []).forEach((g) => { if (g.name && weight) shares[g.name] = (shares[g.name] || 0) + ((g.pct || 0) * weight) / (tv + film); });
  });
  return {
    key, quiet: quiet(range), minutes: range?.totals?.totalMins || 0, big: quiet(range) ? 'Nothing yet' : time(range.totals.totalMins),
    shows: (range?.topShows || []).slice(0, 6),
    genres: Object.entries(shares).map(([name, pct]) => ({ name, pct: Math.round(pct) })).filter((g) => g.pct > 0).sort((a, b) => b.pct - a.pct).slice(0, 5),
  };
}

/** The top of You: how you watch, and how much. */
export function headline(stats, empty) {
  const text = stats?.tasteHeadline || (empty ? "You're just getting started" : 'Your diary so far');
  const { episodeCount = 0, filmCount = 0 } = stats?.overview || {}, tracked = stats?.library?.totalTracked || 0;
  if (text === 'You finish what you start' && tracked) return { text, detail: `You've seen ${stats.library.finished || 0} of your ${plural(tracked, 'show')} to the end.` };
  const parts = [episodeCount && plural(episodeCount, 'episode'), filmCount && plural(filmCount, 'film')].filter(Boolean);
  return { text, detail: parts.length ? `${parts.join(' and ')} so far.` : null };
}

export function doorTitle(stats) {
  const year = stats?.year?.totalMins || 0, all = stats?.overview?.totalMins || 0;
  return year >= 30 ? `${wholeHours(year)} in the house this year` : all >= 30 ? `${wholeHours(all)} in the house so far` : null;
}

/** Hours so far, day by day: this year against last. Needs a last year to run against, and a week of this one. */
export function yearRace(house) {
  const start = house?.days?.start, mins = house?.days?.mins || [];
  if (!start) return null;
  const year = Number(start.slice(0, 4)), split = daysBetween(`${year}-01-01`, `${year + 1}-01-01`);
  if (mins.length < split + 7) return null;
  // An import dated to one day would be a cliff, not a year of watching.
  const real = mins.map((m) => (m > LONGEST_NIGHT ? 0 : m));
  const hours = (days) => { let total = 0; return days.map((m) => { total += m; return total / 60; }); };
  const last = hours(real.slice(0, split)), mine = hours(real.slice(split));
  if (last[last.length - 1] < 1 || !(mine[mine.length - 1] > 0)) return null;
  return { mine, last, year: year + 1, today: mine.length - 1, most: Math.max(mine[mine.length - 1], last[last.length - 1]), leftOut: real.some((m, i) => m !== mins[i]) };
}
export function raceWords(race, at) {
  const day = Math.min(Math.max(at, 0), race.today), now = race.mine[day], then = race.last[Math.min(day, race.last.length - 1)], gap = Math.round(Math.abs(now - then));
  const when = day === race.today ? 'Today' : plainDay(addDays(`${race.year}-01-01`, day), new Date(race.year, 6));
  return {
    title: gap ? `${plural(gap, 'hour')} ${now > then ? 'ahead of' : 'behind'} last year` : 'Neck and neck with last year',
    line: `${when}: ${wholeHours(now * 60)}, against ${number(Math.round(then))} by then last year.${race.leftOut && day === race.today ? ' Days logged all at once are left out.' : ''}`,
  };
}

/** Everything you rated, piled up by how far you are from everyone else. A step is a fifth of a star. */
export function theRoom(items, everyone) {
  const rated = items.filter((i) => i.r > 0 && everyone?.[`${i.k}${i.id}`] > 0).map((i) => ({ item: i, mine: i.r / 2, theirs: everyone[`${i.k}${i.id}`] / 2 }));
  if (rated.length < 5) return null;
  const average = rated.reduce((sum, r) => sum + r.mine - r.theirs, 0) / rated.length, heights = {};
  const seats = rated.slice(0, 90).map((r) => {
    const column = Math.min(7, Math.max(-7, Math.round((r.mine - r.theirs) / 0.2))), row = heights[column] || 0;
    heights[column] = row + 1;
    return { ...r, column, row };
  });
  return {
    seats, deepest: Math.max(...Object.values(heights)),
    title: Math.abs(average) < 0.1 ? 'You agree with the room' : average > 0 ? "You're kinder than the room" : "You're tougher than the room",
    line: rated.length > 90 ? 'The last 90 you rated, against everyone else.' : "Everything you've rated, against everyone else.",
    boldest: seats.reduce((a, s, i) => (Math.abs(s.mine - s.theirs) > Math.abs(seats[a].mine - seats[a].theirs) ? i : a), 0),
  };
}

/** How much of each year went to each genre. Three years with something in them make a story. */
export function tasteYears(rows) {
  const years = (rows || []).slice(-16);
  if (years.filter((y) => y.mins > 0).length < 3) return null;
  const totals = {};
  years.forEach((y) => Object.entries(y.by || {}).forEach(([g, m]) => { totals[g] = (totals[g] || 0) + m; }));
  const genres = Object.keys(totals).sort((a, b) => totals[b] - totals[a]);
  return genres.length ? { years, genres } : null;
}
export function tasteTitle({ years }, genre) {
  const shares = years.map((y) => (y.mins ? (y.by?.[genre] || 0) / y.mins : 0)), peak = shares.indexOf(Math.max(...shares));
  return peak === years.length - 1 ? `${genre} has never been bigger: ${Math.round(shares[peak] * 100)}% this year` : `Your ${genre.toLowerCase()} years peaked in ${years[peak].year}`;
}
/** One band per genre, stacked round the middle. A busy year is thicker. */
export function tasteBands({ years, genres }, height) {
  const most = Math.max(1, ...years.map((y) => y.mins)), bands = genres.map(() => []);
  years.forEach((y) => {
    const named = genres.reduce((sum, g) => sum + (y.by?.[g] || 0), 0), thick = named ? height * (0.4 + (0.6 * y.mins) / most) : 0;
    let top = (height - thick) / 2;
    genres.forEach((g, i) => { const bottom = top + (named ? (thick * (y.by?.[g] || 0)) / named : 0); bands[i].push([top, bottom]); top = bottom; });
  });
  return bands;
}

/** Shows you stopped part way, and how far you got. */
export function walkOuts(items) {
  const left = items.filter((i) => i.k === 'tv' && i.l.includes('paused') && i.n > 0 && i.of > i.n);
  if (left.length < 3) return null;
  const seen = left.map((i) => i.n).sort((a, b) => a - b), usual = seen[Math.floor((seen.length - 1) / 2)];
  return { shows: left.slice(0, 6), title: `You usually leave after ${countWord(usual)} ${usual === 1 ? 'episode' : 'episodes'}` };
}
/** Up to 24 seats a show; longer ones share. Never all lit or all dark: you started, and you left. */
export const walkSeats = (seen, all) => (all <= 24 ? [seen, all] : [Math.min(23, Math.max(1, Math.round((seen / all) * 24))), 24]);

export function backToBack(minutes, now = new Date()) {
  if (!(minutes >= 60)) return null;
  const days = Math.floor(minutes / 1440), end = new Date(now.getTime() + minutes * 60000);
  return { big: days >= 2 ? plural(days, 'day') : wholeHours(minutes), line: `That's everything you've ever watched, back to back. Press play now and you'd stand up on ${longDay(end, now)}.` };
}

/** This night in earlier years. Yesterday's answer is no use today. */
export function otherYears(then, now = new Date()) {
  const tonight = dayKey(now).slice(4);
  return (then || []).filter((t) => t.date?.endsWith(tonight) && t.title).map((t) => {
    const ago = now.getFullYear() - Number(t.date.slice(0, 4));
    const what = t.episodes > 1 ? `${t.episodes} episodes in a row.` : t.episodes === 1 ? '1 episode.' : t.mins > 0 ? `${length(t.mins)}.` : '';
    return { ...t, line: `${plural(ago, 'year')} ago. ${what}`.trim() };
  });
}

/** The night your film watchlist runs out, if you keep this pace. */
export function watchlistEnd(films, perWeek, now = new Date()) {
  return { title: `Your watchlist ends on ${plainDay(addDays(now, Math.ceil((films / perWeek) * 7)), now)}`, line: `${plural(films, 'film')}, ${countWord(perWeek)} a week.` };
}
export const filmsWaiting = (items) => items.filter((i) => i.k === 'movie' && i.l.includes('watchlist') && !i.l.includes('watched'));

/** How you mark, from your ratings. */
export function marking(items) {
  const rated = items.filter((i) => i.r > 0);
  if (rated.length < 5) return null;
  const counts = Array(10).fill(0);
  rated.forEach((i) => { counts[Math.round(i.r) - 1] += 1; });
  const average = Math.round(rated.reduce((s, i) => s + i.r, 0) / rated.length * 5) / 10;
  return { counts, average, title: average >= 4 ? "You're a generous marker" : average >= 3 ? "You're a fair marker" : "You're hard to please" };
}
