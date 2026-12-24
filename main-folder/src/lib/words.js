const COUNTS = ['none', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];

export const number = (n) => Number(n || 0).toLocaleString('en-GB');
export const plural = (n, one, many = `${one}s`) => `${number(n)} ${n === 1 ? one : many}`;
export const countWord = (n) => COUNTS[n] || number(n);

/** Whole hours from ten up, one decimal below. */
const amount = (m) => (m / 60 >= 9.95 ? number(Math.round(m / 60)) : String(Math.round(m / 6) / 10));

/** "45 minutes", "1.5 hours", "94 hours". */
export function time(m) {
  if (m < 60) return plural(m, 'minute');
  const hours = amount(m);
  return `${hours} ${hours === '1' ? 'hour' : 'hours'}`;
}

/** "94 hours", for a headline. */
export const wholeHours = (m) => plural(Math.round(m / 60), 'hour');

/** One night or one film: "2 h 5 min". */
export function length(m) {
  const h = Math.floor(m / 60), rest = m % 60;
  return !h ? `${rest} min` : rest ? `${h} h ${rest} min` : `${h} h`;
}

/** "50 minutes", "1 hour 35 min". */
export function spell(m) {
  const h = Math.floor(m / 60), rest = m % 60;
  if (!h) return `${rest} minutes`;
  return `${plural(h, 'hour')}${rest ? ` ${rest} min` : ''}`;
}

/** The time you have. 180 is no limit. */
export const haveTime = (m) => (m >= 180 ? 'As long as you like' : spell(m));

export const RATING_WORDS = ['Tap a seat', 'Walked out', 'Not for me', 'Not for me', 'It was fine', 'It was fine', 'Liked it', 'Liked it', 'Loved it', 'Loved it', 'A favourite'];
export const ratingWord = (stars) => RATING_WORDS[Math.round((stars || 0) * 2)];

/** "The Élite" files under "elite". */
export const plain = (text) => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();

export const episodeLine = (ep) => (ep ? `S${ep.season} E${ep.episode}${ep.name ? `, ${ep.name}` : ''}` : '');
export const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
