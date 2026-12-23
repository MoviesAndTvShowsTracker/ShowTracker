import { addDays, dayKey } from './dates';

export const SERVICES = [
  { id: 8, name: 'Netflix', logo: '/rK1KljqmbvO9HQa1PBFLILWah72.png', ids: [8] },
  { id: 119, name: 'Prime', logo: '/gMZdpavHmxFNnLpMHwVxfqeux2g.png', ids: [9, 10, 119, 2100, 582] },
  { id: 337, name: 'Disney+', logo: '/5eZ872CghnHFLB1j8grszbrx0dx.png', ids: [337] },
  { id: 1899, name: 'Max', logo: '/skypuy7SXuugIQeYg0IglmzoKaS.png', ids: [1899, 1825, 31] },
  { id: 15, name: 'Hulu', logo: '/44uAnmSqvA4yBOdbPWN8YgQHjWm.png', ids: [15] },
  { id: 350, name: 'Apple TV+', logo: '/v9SnyvYt0U3KGgBH3Sbh3z4yODe.png', ids: [350] },
  { id: 531, name: 'Paramount+', logo: '/4N4BMd0Mm0kHAmF7RZgL5lW3cwc.png', ids: [531, 2303, 2616, 633] },
];
const SAVED = 'marquee-services';
export const myServices = () => { try { return JSON.parse(localStorage.getItem(SAVED)) || []; } catch { return []; } };
export const saveServices = (ids) => localStorage.setItem(SAVED, JSON.stringify(ids));

const CANADA = /^America\/(Toronto|Vancouver|Edmonton|Winnipeg|Halifax|St_Johns|Regina|Whitehorse|Yellowknife|Moncton|Iqaluit)$/;
/** The country you're watching in. A Canadian clock beats a browser set to American English. */
export function region() {
  if (CANADA.test(Intl.DateTimeFormat().resolvedOptions().timeZone)) return 'CA';
  return (navigator.languages || [navigator.language]).map((l) => /-([A-Z]{2})\b/.exec(l || '')?.[1]).find(Boolean) || 'US';
}

/** Where it's included, free or with ads. Not rent or buy. */
export function providersIn(results, where = region()) {
  const here = results?.[where] || {};
  const all = [...(here.flatrate || []), ...(here.free || []), ...(here.ads || [])];
  // "Paramount Plus Premium" and "Paramount+ Amazon Channel" are one place to look.
  const found = new Map();
  all.forEach((p) => { const name = serviceName(p.provider_name); if (!found.has(name.toLowerCase())) found.set(name.toLowerCase(), { ...p, provider_name: name }); });
  return [...found.values()];
}
const serviceName = (name) => name.replace(/ (Amazon|Apple TV|Roku Premium) Channel$/i, '').replace(/ (Basic|Standard)? ?with Ads$/i, '').replace(/ (Premium|Basic|Essential)$/i, '').replace(/ Plus$/, '+').trim();

const on = (ids, where) => ({
  with_watch_providers: SERVICES.filter((s) => ids.includes(s.id)).flatMap((s) => s.ids).join('|'), watch_region: where, with_watch_monetization_types: 'flatrate|free|ads',
});
const POPULAR = { sort_by: 'popularity.desc' };
const DRAMA = { with_original_language: 'en|ko|ja|es|fr|de', without_genres: '10763,10767', ...POPULAR };
const ask = (kind, params) => ({ kind, path: `discover/${kind === 'movie' ? 'movie' : 'tv'}`, params: { include_adult: 'false', ...params } });

/** The rows on Search before you type. `type` is all, films or shows. */
export function shelves(type, services = [], where = region(), now = new Date()) {
  const day = (n) => dayKey(addDays(now, n)), films = type !== 'shows', shows = type !== 'films';
  const cinema = { with_release_type: '2|3', region: where, ...POPULAR };
  const rows = [
    { key: 'top', title: type === 'shows' ? 'Top 10 shows' : 'Top 10 films', top: true, asks: [type === 'shows' ? { kind: 'tv', path: 'trending/tv/week' } : { kind: 'movie', path: 'trending/movie/week' }] },
    services.length && { key: `services-${services.join()}`, title: 'On your services', asks: [
      films && ask('movie', { ...on(services, where), ...POPULAR, 'vote_count.gte': 50 }), shows && ask('tv', { ...on(services, where), ...DRAMA, 'vote_count.gte': 50 })] },
    films && { key: 'cinemas', title: 'In cinemas', asks: [ask('movie', { ...cinema, 'release_date.gte': day(-45), 'release_date.lte': day(0) })] },
    shows && { key: 'new', title: 'New shows', asks: [ask('tv', { ...DRAMA, 'first_air_date.gte': day(-60), 'first_air_date.lte': day(0) })] },
    { key: 'coming', title: 'Coming this week', asks: [
      films && ask('movie', { ...cinema, 'release_date.gte': day(1), 'release_date.lte': day(7) }), shows && ask('tv', { ...DRAMA, 'first_air_date.gte': day(1), 'first_air_date.lte': day(7) })] },
  ];
  return rows.filter(Boolean).map((r) => ({ ...r, key: `shelf-${type}-${r.key}`, asks: r.asks.filter(Boolean) }));
}
export const trending = (type) => ({ key: `shelf-${type}-feature`, asks: [{ kind: type === 'shows' ? 'tv' : 'movie', path: `trending/${{ films: 'movie', shows: 'tv' }[type] || 'all'}/week` }] });

/** One from each list in turn, each title once. */
export function takeTurns(lists) {
  const seen = new Set(), out = [];
  for (let i = 0; i < Math.max(0, ...lists.map((l) => l.length)); i += 1) {
    for (const list of lists) {
      const item = list[i], key = item && `${item.media_type}${item.id}`;
      if (item && !seen.has(key)) { seen.add(key); out.push(item); }
    }
  }
  return out;
}

/** Ready-made ways in, for when you don't know what you want. */
export const COLLECTIONS = [
  { key: 'short', title: 'Under 95 minutes', movie: { ...POPULAR, 'with_runtime.gte': 60, 'with_runtime.lte': 95, 'vote_average.gte': 7.2, 'vote_count.gte': 1500 } },
  {
    key: 'gems', title: 'Hidden gems',
    // Loved by hundreds, not thousands.
    movie: { ...POPULAR, 'vote_average.gte': 7.3, 'vote_count.gte': 300, 'vote_count.lte': 2500, 'primary_release_date.gte': '1990-01-01', without_genres: '99,10402' },
    tv: { sort_by: 'vote_average.desc', 'vote_average.gte': 7.8, 'vote_count.gte': 250, 'vote_count.lte': 900, 'first_air_date.gte': '2008-01-01', with_genres: '18|80|9648|10765', without_genres: '16,10762,10764,10767,10763,10766,99' },
  },
  { key: 'one-season', title: 'One season only', tv: { ...POPULAR, with_type: 2, 'vote_average.gte': 7.5, 'vote_count.gte': 300 } },
  {
    key: 'rainy', title: 'Rainy night',
    movie: { ...POPULAR, with_genres: '9648,53', 'vote_average.gte': 7.4, 'vote_count.gte': 3000 }, tv: { ...POPULAR, with_genres: '9648,18', 'vote_average.gte': 7.6, 'vote_count.gte': 500 },
  },
];

export const GENRES = {
  movie: [[28, 'Action'], [12, 'Adventure'], [16, 'Animation'], [35, 'Comedy'], [80, 'Crime'], [99, 'Documentary'], [18, 'Drama'], [10751, 'Family'], [14, 'Fantasy'], [27, 'Horror'], [9648, 'Mystery'], [10749, 'Romance'], [878, 'Sci-Fi'], [53, 'Thriller'], [37, 'Western']],
  tv: [[10759, 'Action'], [16, 'Animation'], [35, 'Comedy'], [80, 'Crime'], [99, 'Documentary'], [18, 'Drama'], [10751, 'Family'], [10762, 'Kids'], [9648, 'Mystery'], [10764, 'Reality'], [10765, 'Sci-Fi'], [37, 'Western']],
};
export const BROWSE_SORTS = [['popular', 'Popular'], ['best', 'Best rated'], ['newest', 'Newest']];

export function browse({ kind, sort = 'popular', genre, collection, services = [] }, where = region(), now = new Date()) {
  const date = kind === 'movie' ? 'primary_release_date' : 'first_air_date';
  const ready = COLLECTIONS.find((c) => c.key === collection)?.[kind];
  const params = ready ? { ...ready } : {
    popular: { ...POPULAR },
    // One person's 10 isn't the best there is.
    best: { sort_by: 'vote_average.desc', 'vote_count.gte': 300 },
    newest: { sort_by: `${date}.desc`, 'vote_count.gte': 5, [`${date}.lte`]: dayKey(now) },
  }[sort];
  if (!ready && genre) params.with_genres = genre;
  if (services.length) Object.assign(params, on(services, where));
  return ask(kind, params);
}
