import { useCallback, useEffect, useRef, useSyncExternalStore } from 'react';

/**
 * One copy of everything the server told us, for whoever is signed in.
 * Shows the last copy at once, then refreshes it. `keep` copies survive closing the tab.
 */
const EMPTY = { data: undefined, error: null, loading: true, at: 0, stale: 0 };
const PREFIX = 'mq:';
const entries = new Map();
const watchers = new Map();
const running = new Map();

const owner = () => localStorage.getItem('userId') || 'guest';
const place = (key) => `${PREFIX}${owner()}:${key}`;

function put(key, change) {
  entries.set(key, { ...(entries.get(key) || EMPTY), ...change });
  (watchers.get(key) || []).forEach((fn) => fn());
}

function save(key, data) {
  try {
    localStorage.setItem(place(key), JSON.stringify(data));
  } catch {
    /* Full or blocked: the copy in memory still works. */
  }
}

function read(key, keep) {
  if (!entries.has(key)) {
    let data;
    try {
      if (keep) data = JSON.parse(localStorage.getItem(place(key))) ?? undefined;
    } catch {
      /* A broken copy is no copy. */
    }
    entries.set(key, { ...EMPTY, data });
  }
  return entries.get(key);
}

export const peek = (key) => entries.get(key)?.data;
export const problem = (key) => entries.get(key)?.error;

export function setData(key, next, { keep } = {}) {
  const data = typeof next === 'function' ? next(peek(key)) : next;
  put(key, { data });
  if (keep) save(key, data);
}

export function load(key, fetcher, { keep = false, fresh = 0 } = {}) {
  const now = read(key, keep);
  if (now.at && Date.now() - now.at < fresh) return Promise.resolve(now.data);
  if (running.has(key)) return running.get(key);
  put(key, { loading: true });
  // Overtaken by a change, or signed out while it was on its way: not the answer any more.
  const current = () => running.get(key) === task;
  const task = fetcher().then(
    (data) => {
      if (!current()) return undefined;
      put(key, { data, error: null, loading: false, at: Date.now() });
      if (keep) save(key, data);
      return data;
    },
    (error) => {
      if (current()) put(key, { error, loading: false });
      return undefined;
    }
  ).finally(() => { if (current()) running.delete(key); });
  running.set(key, task);
  return task;
}

/** The diary changed, so these are out of date. Anything on screen refreshes now. */
export function outdate(...prefixes) {
  [...entries.keys()].filter((key) => prefixes.some((p) => key.startsWith(p))).forEach((key) => {
    // One already on its way left before the change.
    running.delete(key);
    put(key, { at: 0, stale: entries.get(key).stale + 1 });
  });
}

/** Signed out: nothing of theirs stays on this computer. */
export function forgetEverything() {
  entries.clear();
  running.clear();
  Object.keys(localStorage).filter((k) => k.startsWith(PREFIX)).forEach((k) => localStorage.removeItem(k));
  watchers.forEach((fns) => fns.forEach((fn) => fn()));
}

export function useData(key, fetcher, { keep = false, fresh = 60000 } = {}) {
  const latest = useRef(fetcher);
  latest.current = fetcher;
  const subscribe = useCallback((fn) => {
    if (!watchers.has(key)) watchers.set(key, new Set());
    watchers.get(key).add(fn);
    return () => watchers.get(key).delete(fn);
  }, [key]);
  const entry = useSyncExternalStore(subscribe, () => (key ? read(key, keep) : EMPTY));
  useEffect(() => {
    if (key) load(key, () => latest.current(), { keep, fresh });
  }, [key, keep, fresh, entry.stale]);
  const reload = useCallback(() => load(key, () => latest.current(), { keep }), [key, keep]);
  return { ...entry, reload };
}
