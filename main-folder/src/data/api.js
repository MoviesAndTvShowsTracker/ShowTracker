import api from '../api/client';
import { timeZone } from '../lib/dates';
import { outdate, useData } from './cache';

const get = (path, params) => api.get(path, { params }).then((r) => r.data);
const post = (path, body) => api.post(path, body).then((r) => r.data);

/** A change to the diary, and what it puts out of date. */
const change = (path, body) => post(path, body).then((data) => {
  outdate('home', 'library', 'stats', 'diary', 'notes', 'pair', 'mine');
  return data;
});

/** The server's own words when it said no. Ours when it never answered. */
export function wrong(err, fallback) {
  const status = err?.response?.status;
  return (status >= 400 && status < 500 && err.response.data?.message) || fallback;
}
/** Nothing came back, so we can't say whether it was saved. */
export const unsure = (err) => !err?.response || err.response.status >= 500;

export const tmdb = (path, params) => get(`/api/tmdb/${path}`, params);
export const ratings = (kind, id) => get(`/api/ratings/${kind}/${id}`);

export const useHome = () => useData('home', () => get('/api/home', { tz: timeZone() }), { keep: true });
// One empty list, not a new one each time: pages work things out again whenever it changes.
const NONE = [];
export const useLibrary = () => {
  const answer = useData('library', () => get('/api/library').then((d) => d.items), { keep: true });
  return { ...answer, items: answer.data || NONE };
};
export const useStats = () => useData('stats', () => get('/api/stats/dashboard', { tz: timeZone() }).then((d) => d.stats), { keep: true });
export const usePair = () => useData('pair', pair.get, { keep: true });
export const useProfile = (id) => useData(id ? 'profile' : null, () => get(`/users/getUser/${id}`).then((d) => d.found), { keep: true });

export const diary = {
  month: (month) => get('/api/diary/activity', { month, tz: timeZone() }).then((d) => d.items),
  notes: () => get('/api/diary/notes', { limit: 500 }).then((d) => d.notes),
  remove: (item) => change('/api/diary/remove', { kind: item.kind, id: item.id }),
  file: (format) => api.get('/api/diary/export', { params: { format, tz: timeZone() }, responseType: 'blob' }).then((r) => r.data),
};

export const film = {
  mine: (id) => get(`/api/me/movie/${id}`),
  log: (body) => change('/api/watch/addToWatch', body),
  undo: (movieId, clientId) => change('/api/watch/removeFromWatched', { movieId, clientId }),
  editPlay: (body) => change('/api/watch/play/update', body),
  favourite: (body, on) => change(`/api/favorite/${on ? 'addToFavorite' : 'removeFromFavorite'}`, body),
  watchlist: (body, on) => change(`/api/watchlist/${on ? 'addToWatchlist' : 'removeFromWatchlist'}`, body),
};

export const show = {
  mine: (id) => get(`/api/me/tv/${id}`),
  season: (id, n) => tmdb(`tv/${id}/season/${n}`).then((d) => d.episodes || []),
  mark: (body) => change('/api/tv/episodes/mark', body),
  unmark: (body) => change('/api/tv/episodes/unmark', body),
  markBatch: (body) => change('/api/tv/episodes/mark-batch', body),
  unmarkBatch: (body) => change('/api/tv/episodes/unmark-batch', body),
  update: (body) => change('/api/tv/episodes/update', body),
  rate: (tvId, rating) => change('/api/tv/tracking/rate', { tvId, rating }),
  pause: (tvId, status = 'paused') => change('/api/tv/tracking/stop', { tvId, status }),
  resume: (tvId) => change('/api/tv/tracking/resume', { tvId }),
  favourite: (body, on) => change(`/api/tv/favorite/${on ? 'addToFavorite' : 'removeFromFavorite'}`, body),
  watchlist: (body, on) => change(`/api/tv/watchlist/${on ? 'addToWatchlist' : 'removeFromWatchlist'}`, body),
  /** start, cancel, mark-batch, unmark-batch, log, undo-play-batch */
  rewatch: (what, body) => change(`/api/tv/rewatch/${what}`, body),
};

export const pair = {
  get: () => get('/api/pair'),
  preview: (code) => get(`/api/pair/invite/${code}`),
  /** invite, accept, leave, share, watched, unwatched, news */
  send: (what, body = {}) => change(`/api/pair/${what}`, body),
};

export const account = {
  save: (body) => post('/users/updateProfile', body),
  password: (body) => post('/users/changePassword', body),
  remove: () => api.delete('/users/me').then((r) => r.data),
};
