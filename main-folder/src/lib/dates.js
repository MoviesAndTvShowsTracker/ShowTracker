/** Days are "YYYY-MM-DD" keys where you are. Dates made from them sit at noon, clear of clock changes. */
const pad = (n) => String(n).padStart(2, '0');

export const timeZone = () => Intl.DateTimeFormat().resolvedOptions().timeZone;
export const dayKey = (d = new Date()) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const monthKey = (d = new Date()) => dayKey(d).slice(0, 7);

/** The local day of a moment, or of a key. */
export function toDate(value) {
  if (value instanceof Date) return value;
  if (/^\d{4}-\d{2}-\d{2}$/.test(value || '')) {
    const [y, m, d] = value.split('-').map(Number);
    return new Date(y, m - 1, d, 12);
  }
  return new Date(value);
}

export function addDays(value, n) {
  const d = new Date(toDate(value));
  d.setDate(d.getDate() + n);
  return d;
}

/** Whole days from one day to another. */
export function daysBetween(a, b) {
  const utc = (v) => { const d = toDate(v); return Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()); };
  return Math.round((utc(b) - utc(a)) / 86400000);
}

/** Monday is 0. */
export const weekday = (value) => (toDate(value).getDay() + 6) % 7;

export const format = (value, options) => toDate(value).toLocaleDateString('en-GB', options);

/** "Saturday 14 February", with the year when it isn't this one. */
export function longDay(value, now = new Date()) {
  const d = toDate(value);
  return format(d, { weekday: 'long', day: 'numeric', month: 'long', ...(d.getFullYear() !== now.getFullYear() && { year: 'numeric' }) });
}

/** "14 February", with the year when it isn't this one. */
export function plainDay(value, now = new Date()) {
  const d = toDate(value);
  return format(d, { day: 'numeric', month: 'long', ...(d.getFullYear() !== now.getFullYear() && { year: 'numeric' }) });
}

export function friendlyDay(value, now = new Date()) {
  if (!value) return 'Before Marquee';
  const away = daysBetween(value, now);
  return away === 0 ? 'Today' : away === 1 ? 'Yesterday' : plainDay(value, now);
}

/** When something airs: "Tonight", "Tomorrow", "In 3 days", "14 Mar". */
export function airsOn(value, now = new Date()) {
  const away = daysBetween(now, value);
  if (away <= 0) return 'Tonight';
  if (away === 1) return 'Tomorrow';
  return away < 7 ? `In ${away} days` : format(value, { day: 'numeric', month: 'short' });
}
