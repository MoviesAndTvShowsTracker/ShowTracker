import { dayKey, format, monthKey } from './dates';
import { houseLine } from './nights';
import { number, plural } from './words';

/** What goes on a picture: words, and seats, nights or posters. Never a note. */
export function filmPicture(detail, watched, today = new Date()) {
  const title = detail.title, stars = (watched?.rating || 0) / 2, day = watched?.watchedAt && new Date(watched.watchedAt);
  const facts = [(detail.release_date || '').slice(0, 4), detail.credits?.crew?.find((c) => c.job === 'Director')?.name].filter(Boolean).join(', ');
  const line = day ? `Watched on ${format(dayKey(day), { day: 'numeric', month: 'long', ...(day.getFullYear() !== today.getFullYear() && { year: 'numeric' }) })}` : facts;
  // Not rated: one seat, yours.
  const lit = stars ? [0, 1, 2, 3, 4].map((i) => Math.min(1, Math.max(0, stars - i))) : watched ? [0, 0, 1, 0, 0] : [0, 0, 0, 0, 0];
  return { title, line, seats: lit.map((you) => ({ you })), still: detail.backdrop_path || detail.poster_path };
}

export function seasonPicture({ title, still, season, keys, watched, partner, theirs }) {
  const name = season ? `Season ${season}` : 'Specials', mine = new Set(watched), them = new Set(theirs), seen = keys.filter((k) => mine.has(k));
  const line = !seen.length ? name : seen.length < keys.length ? `${name}, ${seen.length} of ${keys.length} episodes` : keys.length === 1 ? `${name}, 1 episode` : `${name}, all ${keys.length} episodes`;
  return {
    title, line, still, partner, pairLine: partner && `${name} with ${partner}`, seats: keys.map((k) => ({ you: mine.has(k) ? 1 : 0, them: them.has(k) })),
    // Only offered switched on when they've seen everything you have.
    together: Boolean(partner) && seen.length > 0 && seen.every((k) => them.has(k)),
  };
}

export function statsPicture({ house, page, range }) {
  const title = { week: 'My week', month: `My ${format(`${monthKey()}-01`, { month: 'long' })}`, year: `My ${house?.year || new Date().getFullYear()}`, all: 'My watching' }[range];
  const nights = range === 'all' || !house ? 0 : Number(/over (\d+) night/.exec(houseLine(house, range, 'calendar'))?.[1] || 0);
  return { title, big: page.big, line: nights ? `over ${plural(nights, 'night')}` : house ? houseLine(house, range, 'calendar') : '', house, range, posters: house ? undefined : page.shows.map((s) => s.tvPosterImage).filter(Boolean).slice(0, 5) };
}

export function favouritesPicture(items, { loved, best }) {
  const five = (loved.length ? loved : best).slice(0, 5), seen = items.filter((i) => i.l.includes('watched')).length;
  return { title: loved.length ? 'My favourites' : 'My top rated', line: seen > five.length ? `Out of ${number(seen)} films and shows` : 'Films and shows I love', posters: five.map((i) => i.p) };
}

/** Rows of seats facing the screen, as large as they fit. The longer rows are at the back. */
export function shareSeats(count) {
  if (!count) return [];
  const room = { x: 22, y: 340, w: 316, h: 146 }, bend = 11, shape = 58 / 66, height = (count <= 60 ? 118 : room.h) - bend;
  let rows = 1, width = 0;
  for (let n = 1; n <= Math.min(count, 40); n += 1) {
    const fits = Math.min(54, room.w / (Math.ceil(count / n) * 1.2), (height / n) * shape * 0.88);
    if (fits > width * 1.12) [rows, width] = [n, fits];
  }
  const tall = width / shape, step = Math.min(tall / 0.88, height / rows), places = [];
  for (let row = 0; row < rows; row += 1) {
    const across = Math.floor(count / rows) + (row >= rows - (count % rows) ? 1 : 0), middle = room.y + room.h - tall / 2 - (rows - 1 - row) * step, apart = Math.min(width * 1.36, room.w / across);
    for (let i = 0; i < across; i += 1) {
      const away = i - (across - 1) / 2, u = across > 1 ? away / ((across - 1) / 2) : 0;
      places.push({ x: room.x + room.w / 2 + away * apart, y: middle - bend * u * u * Math.min(1, across / 5), w: width, h: tall, turn: -u * 5 });
    }
  }
  return places;
}
