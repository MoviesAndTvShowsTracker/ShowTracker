import { plain } from './words';
import { colourKey } from './colour';

export const LISTS = [['watching', 'Watching'], ['watchlist', 'Watchlist'], ['watched', 'Watched'], ['favourites', 'Favourites'], ['paused', 'Paused']];
export const SORTS = [['recent', 'Recent'], ['colour', 'Colour'], ['year', 'Year'], ['rating', 'Your rating'], ['title', 'A to Z']];
export const TYPES = [['all', 'All'], ['films', 'Films'], ['shows', 'Shows']];
/** Only shows can be on the go or on hold. */
export const showsOnly = (list) => list === 'watching' || list === 'paused';

export const itemKey = (item) => `${item.k}${item.id}`;
const titleKey = (title) => plain(title).replace(/^(the|an|a) (?=.)/, '');

/** Items arrive newest first, and equal ones stay that way. */
export function arrange(items, { list, type = 'all', sort = 'recent', colours = {} }) {
  const shown = items.filter((i) => i.l.includes(list) && (showsOnly(list) || type === 'all' || (i.k === 'movie') === (type === 'films')));
  const by = {
    colour: (i) => (colours[i.p] == null ? Infinity : colourKey(colours[i.p])),
    year: (i) => -(i.y || 0),
    rating: (i) => -(i.r || 0),
    title: (i) => titleKey(i.t),
  }[sort];
  if (!by) return shown;
  return shown.map((i) => [by(i), i]).sort(([a], [b]) => (typeof a === 'string' ? a.localeCompare(b) : a === b ? 0 : a < b ? -1 : 1)).map(([, i]) => i);
}

export const countIn = (items, list) => items.filter((i) => i.l.includes(list)).length;

/** Hearts, newest first, then your best rated of what you've seen. */
export function favourites(items) {
  const pictured = items.filter((i) => i.p);
  const loved = pictured.filter((i) => i.l.includes('favourites'));
  const best = pictured.filter((i) => !i.l.includes('favourites') && i.r >= 7 && !(i.l.length === 1 && i.l[0] === 'watchlist')).sort((a, b) => b.r - a.r);
  return { loved, best };
}
/** More than 44 and each stripe is too thin to read as a colour. */
export function handOf(items) {
  const { loved, best } = favourites(items);
  return (loved.length >= 12 ? loved : [...loved, ...best]).slice(0, 44);
}
