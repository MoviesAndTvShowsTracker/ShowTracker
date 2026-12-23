import { plain } from './words';

const words = (text) => plain(text).replace(/['’]/g, '').split(/[^\p{L}\p{N}]+/u).filter(Boolean);
const joined = (text) => words(text).join('');
export const nameOf = (item) => item.title || item.name || '';
const WORD_START = 2;

/** Spaces, accents, capitals and punctuation don't count. */
export function score(title, query) {
  const wanted = joined(query), all = words(title), whole = all.join('');
  if (!wanted) return 0;
  if (whole === wanted || (['the', 'a', 'an'].includes(all[0]) && all.slice(1).join('') === wanted)) return 4;
  if (whole.startsWith(wanted)) return 3;
  if (all.some((_, i) => i && all.slice(i).join('').startsWith(wanted))) return WORD_START;
  return whole.includes(wanted) ? 1 : 0;
}

/** Closest name first, then yours, then the order they came in. */
export function rank(items, query, mine = new Set()) {
  return items.map((item, i) => ({ item, i, score: score(nameOf(item), query), mine: mine.has(`${item.media_type}${item.id}`) }))
    .sort((a, b) => b.score - a.score || b.mine - a.mine || a.i - b.i).map((x) => x.item);
}

/** Your own titles, straight from your library. */
export function inLibrary(items, query) {
  if (!joined(query)) return [];
  const found = items.filter((i) => score(i.t, query) >= WORD_START)
    .map((i) => ({ id: i.id, media_type: i.k, title: i.t, poster_path: i.p, release_date: i.y ? String(i.y) : '', mine: i }));
  return rank(found, query).slice(0, 12);
}
export const peopleNamed = (items, query) => rank(items.filter((i) => i.media_type === 'person' && score(i.name, query) >= WORD_START), query);
