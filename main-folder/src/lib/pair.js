import { plural } from './words';

const parse = (key) => { const [season, episode] = key.split('-').map(Number); return { season, episode }; };
const before = (a, b) => a.season < b.season || (a.season === b.season && a.episode < b.episode);
export const same = (a, b) => Boolean(a && b) && a.season === b.season && a.episode === b.episode;

/** How many episodes one has seen past where the other has got to. Specials don't count. */
function past(one, other) {
  const seen = new Set(other.seen);
  const start = other.next || other.seen.map(parse).reduce((a, b) => (a && before(b, a) ? a : b), null);
  return one.seen.filter((key) => !seen.has(key)).map(parse).filter((ep) => ep.season > 0 && (!start || !before(ep, start))).length;
}

/** How the two of you stand on one show. */
export function standing({ mine, theirs }) {
  if (!mine || !theirs) return { is: 'done' };
  if (mine.rewatching || theirs.rewatching) return { is: 'apart', them: !mine.rewatching };
  if (same(mine.next, theirs.next)) return { is: 'step', next: mine.next };
  const them = past(theirs, mine), me = past(mine, theirs);
  if (mine.next && theirs.next) return before(mine.next, theirs.next) ? { is: 'ahead', by: Math.max(1, them) } : { is: 'behind', by: Math.max(1, me) };
  return them ? { is: 'ahead', by: them } : me ? { is: 'behind', by: me } : { is: 'done' };
}

export function finding(where, name) {
  switch (where.is) {
    case 'step': return "You're in step";
    case 'ahead': return `${name} is ${where.by} ahead`;
    case 'behind': return `You're ${where.by} ahead`;
    case 'apart': return where.them ? `${name} is rewatching this` : "You're rewatching this";
    default: return "You're both up to date";
  }
}

export const sharedShows = (pair) => (pair?.status === 'on' ? pair.shows.filter((s) => s.sharing === 'both') : []);
export const sharedShow = (pair, tvId) => sharedShows(pair).find((s) => String(s.tvId) === String(tvId)) || null;

/** You're both on this very episode. */
export function inStep(pair, tvId, next) {
  const theirs = sharedShow(pair, tvId)?.theirs;
  return Boolean(theirs) && !theirs.rewatching && same(next, theirs.next);
}
export const seenTogether = (show) => { const them = new Set(show.theirs?.seen); return (show.mine?.seen || []).filter((k) => them.has(k)).length; };

export const showCode = (code) => `${code.slice(0, 3)} ${code.slice(3)}`;
/** What was typed, or null when it can't be a code. */
export function cleanCode(raw) {
  const code = String(raw || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  return /^[A-HJ-NP-Z2-9]{6}$/.test(code) ? code : null;
}

/** Their news, one show's worth, so it can be said in a line. */
export const firstNews = (pair) => (pair?.news || []).filter((n) => n.tvId === pair.news[0].tvId);
export function newsLine(items, name) {
  const [first] = items;
  return `${name} logged ${items.length === 1 ? `${first.title}, S${first.season} E${first.episode}` : `${plural(items.length, 'episode')} of ${first.title}`} for you both`;
}
