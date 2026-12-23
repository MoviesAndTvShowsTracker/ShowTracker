import { dayKey, toDate, weekday } from './dates';

/** "2026-12" and a number of months along. */
export function moveMonth(month, n) {
  const [y, m] = month.split('-').map(Number), i = y * 12 + m - 1 + n;
  return `${Math.floor(i / 12)}-${String((i % 12) + 1).padStart(2, '0')}`;
}

/** One month of the diary: Monday first, each day with what you logged. Things with no day are left out. */
export function monthDays(month, items, now = new Date()) {
  const [y, m] = month.split('-').map(Number), byDay = new Map();
  for (const item of items || []) {
    if (!item.watchedAt) continue;
    const key = dayKey(toDate(item.watchedAt));
    byDay.set(key, [...(byDay.get(key) || []), item]);
  }
  const today = dayKey(now);
  return {
    lead: weekday(`${month}-01`),
    days: Array.from({ length: new Date(y, m, 0).getDate() }, (_, i) => {
      const key = `${month}-${String(i + 1).padStart(2, '0')}`;
      return { key, number: i + 1, future: key > today, logs: byDay.get(key) || [] };
    }),
  };
}

/** A binge is one line: "Severance, 4 episodes", opened to see each. */
export function byTitle(logs) {
  const groups = new Map();
  for (const log of logs) {
    const key = `${log.kind}${log.mediaId}`;
    groups.set(key, [...(groups.get(key) || []), log]);
  }
  return [...groups.values()];
}
