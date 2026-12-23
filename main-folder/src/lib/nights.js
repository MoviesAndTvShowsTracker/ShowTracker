import { addDays, dayKey, daysBetween, format, longDay, toDate, weekday } from './dates';
import { length, plural, time } from './words';

/** More than this in a day is an import, not a night. The server draws the same line. */
export const LONGEST_NIGHT = 18 * 60;
const MAX_YEARS = 16;
const real = (m) => m > 0 && m <= LONGEST_NIGHT;

/** Every night of this year, and every month since your first, as seats in a house. */
export function buildHouse(house) {
  if (!house?.today || !house.days?.start) return null;
  const today = toDate(house.today), year = today.getFullYear(), month = today.getMonth() + 1;
  const monday = dayKey(addDays(today, -weekday(today))), sunday = dayKey(addDays(monday, 6));
  // This week can run into another year.
  const start = monday < `${year}-01-01` ? monday : `${year}-01-01`, end = sunday > `${year}-12-31` ? sunday : `${year}-12-31`;
  const offset = daysBetween(house.days.start, start);
  const nights = Array.from({ length: daysBetween(start, end) + 1 }, (_, i) => {
    const key = dayKey(addDays(start, i));
    return { key, minutes: house.days.mins[offset + i] || 0, future: key > house.today };
  });
  let months = [];
  if (house.months?.start) {
    const [fy, fm] = house.months.start.split('-').map(Number), first = fy * 12 + fm - 1, now = year * 12 + month - 1;
    // shortcut: sixteen years of rows fit; scroll the house if anyone's diary is longer.
    const from = Math.max(fy, year - MAX_YEARS + 1) * 12;
    months = Array.from({ length: (year + 1) * 12 - from }, (_, i) => ({
      year: Math.floor((from + i) / 12), month: ((from + i) % 12) + 1, minutes: house.months.mins[from + i - first] || 0, future: from + i > now,
    }));
  }
  const top = Math.max(0, ...nights.map((n) => n.minutes).filter(real));
  return { nights, months, year, month, monday, sunday, today: house.today, names: house.names || {}, top, topMonth: Math.max(0, ...months.map((m) => m.minutes)) };
}

export function inRange(house, night, range) {
  if (range === 'week') return night.key >= house.monday && night.key <= house.sunday;
  if (range === 'month') return night.key.startsWith(house.today.slice(0, 7));
  return range === 'year' && night.key.startsWith(String(house.year));
}
export const seatAt = (house, i) => house.nights[i] || house.months[i - house.nights.length] || null;

/** 0 to 4, brighter for longer. Null is an empty seat. */
export const level = (minutes, top) => (minutes <= 0 ? null : Math.min(4, Math.floor((minutes * 5) / Math.max(top, 1))));

/** What one seat says. */
export function reading(house, i) {
  const seat = seatAt(house, i);
  if (!seat) return null;
  if (seat.month) return { big: time(seat.minutes), line: `in ${format(new Date(seat.year, seat.month - 1, 1, 12), { month: 'long' })} ${seat.year}.` };
  const day = `${longDay(seat.key)}.`;
  if (seat.minutes > LONGEST_NIGHT) return { big: length(seat.minutes), line: `${day} Logged all at once.` };
  const [a, b, more] = house.names[seat.key] || [];
  const what = more ? `${a}, ${b} and more` : b ? `${a} and ${b}` : a;
  return { big: length(seat.minutes), line: what ? `${day} ${what}.` : day };
}

const DAYS = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];
/** What the whole picture says. */
export function houseLine(house, range, order) {
  if (range === 'all') {
    const years = new Map();
    house.months.forEach((m) => years.set(m.year, (years.get(m.year) || 0) + m.minutes));
    const first = [...years].find(([, m]) => m > 0)?.[0];
    if (!first) return 'in all';
    const best = [...years].reduce((a, b) => (b[1] > a[1] ? b : a))[0];
    return `since ${first}. A seat for every month${years.size > 1 ? `; ${best} was your fullest year` : ''}.`;
  }
  const lit = house.nights.filter((n) => inRange(house, n, range) && n.minutes > 0);
  if (range !== 'week' && order === 'weekdays' && lit.length) {
    const counts = Array(7).fill(0);
    lit.forEach((n) => { counts[weekday(n.key)] += 1; });
    const best = counts.indexOf(Math.max(...counts));
    return `${DAYS[best]} are your night: ${counts[best]} of ${lit.length}.`;
  }
  const longest = lit.filter((n) => real(n.minutes)).reduce((a, b) => (a && a.minutes >= b.minutes ? a : b), null);
  if (range !== 'week' && order === 'longest' && longest) return `Your longest was ${longDay(longest.key)}: ${length(longest.minutes)}.`;
  const when = { week: 'this week', month: `in ${format(house.today, { month: 'long' })}` }[range] || `in ${house.year}`;
  return lit.length ? `${when}, over ${plural(lit.length, 'night')}. A seat for each one.` : `${when}. A seat for each night.`;
}

/* Where every seat goes for one question. The list never changes order, so each seat can travel. */

const SHAPE = 1.16;
const initials = ['M', 'T', 'W', 'T', 'F', 'S', 'S'], names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

export function seatPlan(house, range, order, w, h) {
  const { nights, months } = house, gone = { x: w / 2, y: h / 2, w: 2, h: 2, a: 0 }, labels = [];
  const frames = Array.from({ length: nights.length + months.length }, () => gone);
  if (w < 40 || h < 40) return { frames, labels };
  const label = (text, x, y) => labels.push({ text, x, y });
  const used = nights.map((_, i) => i).filter((i) => inRange(house, nights[i], range));
  const at = (i) => nights[i], longestFirst = (list) => [...list].sort((a, b) => at(b).minutes - at(a).minutes);

  if (range === 'all') {
    if (!months.length) return { frames, labels };
    const gutter = 32, column = (w - gutter - 14) / 12, rows = months.length / 12, row = Math.min((h - 12) / rows, 64), top = (h - row * rows) / 2 + 4;
    const width = Math.min(column - 4, (row - 4) / 1.05, 34);
    months.forEach((m, i) => {
      const u = ((i % 12) - 5.5) / 5.5, y = top + row * (Math.floor(i / 12) + 0.5);
      frames[nights.length + i] = { x: gutter + column * ((i % 12) + 0.5), y: y - 6 * u * u, w: width, h: Math.min(row - 4, width * SHAPE), a: 1 };
      if (i % 12 === 0) label(`’${String(m.year % 100).padStart(2, '0')}`, 17, y - 6);
    });
    // This year's nights fold into their months.
    nights.forEach((n, i) => {
      if (n.key.startsWith(String(house.year))) frames[i] = { ...frames[nights.length + months.length - 13 + Number(n.key.slice(5, 7))], a: 0 };
    });
  } else if (range === 'week') {
    const column = (w - 28) / 7, capped = (i) => Math.min(at(i).minutes, LONGEST_NIGHT), most = Math.max(1, ...used.map(capped)), small = h * 0.16, tall = h - 64;
    used.forEach((i, c) => {
      const u = (c - 3) / 3, height = small + (capped(i) / most) * (tall - small), x = 14 + column * (c + 0.5);
      frames[i] = { x, y: h - 44 - height / 2 - 14 * u * u, w: Math.min(column - 7, 90), h: height, a: 1 };
      label(names[c], x, h - 24 - 14 * u * u);
    });
  } else if (order === 'weekdays') {
    // A pile for each weekday, longest nights at the bottom.
    const column = (w - 28) / 7, floor = h - 28, piles = Array.from({ length: 7 }, () => []);
    longestFirst(used.filter((i) => at(i).minutes > 0)).forEach((i) => piles[weekday(at(i).key)].push(i));
    const deepest = Math.max(1, ...piles.map((p) => p.length));
    // As many abreast as makes the seats biggest.
    let abreast = 1, width = 0;
    for (let n = 1; n <= 14; n += 1) {
      const fits = Math.min((column - 6) / n - 1.5, ((floor - 6) / Math.ceil(deepest / n) - 2.5) / SHAPE, 30);
      if (fits > width) [abreast, width] = [n, fits];
    }
    piles.forEach((pile, c) => {
      label(names[c], 14 + column * (c + 0.5), h - 10);
      pile.forEach((i, p) => {
        frames[i] = {
          x: 14 + column * (c + 0.5) + ((p % abreast) - (abreast - 1) / 2) * (width + 1.5), y: floor - Math.floor(p / abreast) * (width * SHAPE + 2.5) - (width * SHAPE) / 2,
          w: width, h: width * SHAPE, a: 1,
        };
      });
    });
  } else if (order === 'longest') {
    const sorted = longestFirst(used.filter((i) => real(at(i).minutes)));
    const step = Math.min((w - 32) / Math.max(1, sorted.length), 34), start = (w - step * sorted.length) / 2;
    sorted.forEach((i, p) => {
      const height = Math.max(6, ((h - 40) * at(i).minutes) / at(sorted[0]).minutes);
      frames[i] = { x: start + step * (p + 0.5), y: h - 16 - height / 2, w: Math.max(step * 0.7, step - 3), h: height, a: 1 };
    });
  } else if (range === 'month') {
    const lead = used.length ? weekday(at(used[0]).key) : 0, rows = Math.ceil((used.length + lead) / 7);
    const across = Math.min(w, 760), inset = (w - across) / 2 + 16, column = (across - 32) / 7, row = (h - 36) / rows, width = Math.min(column - 8, (row - 6) / SHAPE);
    used.forEach((i, p) => {
      const c = (p + lead) % 7, u = (c - 3) / 3;
      frames[i] = { x: inset + column * (c + 0.5), y: 10 + row * (Math.floor((p + lead) / 7) + 0.5) - 8 * u * u, w: width, h: width * SHAPE, a: 1 };
    });
    initials.forEach((d, c) => label(d, inset + column * (c + 0.5), h - 9));
  } else if (w >= 700) {
    // Room for a week in each column: one long, curved block of seats.
    const lead = weekday(at(used[0]).key), columns = Math.ceil((used.length + lead) / 7), column = w / columns;
    const width = Math.min(column * 0.78, (h - 60) / 7 / SHAPE / 1.12), row = width * SHAPE * 1.16, top = Math.max(0, (h - 54 - row * 7) / 2);
    let shown = null;
    used.forEach((i, p) => {
      const c = Math.floor((p + lead) / 7), u = (c - (columns - 1) / 2) / ((columns - 1) / 2), x = column * (c + 0.5), dip = 26 * (1 - u * u);
      frames[i] = { x, y: top + row * (((p + lead) % 7) + 0.5) + dip, w: width, h: width * SHAPE, a: 1 };
      const m = at(i).key.slice(5, 7);
      if (m !== shown) { shown = m; label(format(at(i).key, { month: 'short' }), x + column, top + row * 7 + dip + 16); }
    });
  } else {
    // Twelve curved rows, January nearest the screen.
    const top = 22, row = (h - top - 4) / 12, half = w / 2 - 22;
    used.forEach((i) => {
      const [, m, d] = at(i).key.split('-').map(Number), scale = 0.86 + (0.14 * (m - 1)) / 11, u = (d - 16) / 15, step = (half / 15) * scale;
      frames[i] = { x: w / 2 + 8 + u * half * scale, y: top + row * (m - 0.5) - 14 * u * u, w: Math.min(step - 2, 16), h: Math.min(row - 5, 15) * scale, a: 1 };
      if (d === 1) label(format(at(i).key, { month: 'narrow' }), w / 2 + 8 - half * scale - step / 2 - 9, top + row * (m - 0.5) - 14);
    });
  }
  return { frames, labels };
}

/** The lit seat nearest a point, within a finger's width. */
export function nearestSeat(house, frames, x, y) {
  let best = -1, closest = 22;
  frames.forEach((f, i) => {
    if (f.a < 0.5 || !(seatAt(house, i)?.minutes > 0)) return;
    const away = Math.hypot(Math.max(0, Math.abs(f.x - x) - f.w / 2), Math.max(0, Math.abs(f.y - y) - f.h / 2));
    if (away < closest) [closest, best] = [away, i];
  });
  return best;
}

