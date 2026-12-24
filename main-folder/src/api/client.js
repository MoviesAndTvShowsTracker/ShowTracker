const BASE = (import.meta.env.REACT_APP_API_URL || 'http://localhost:5001').replace(/\/+$/, '');
// A 401 here means a wrong password, not a session that ended.
const SIGNING_IN = /^\/users\/(login|signup|google|forgot-password|reset-password)/;

const json = (text) => { try { return JSON.parse(text); } catch { return text; } };

/** Answers `{ data }`. Throws with `response: { status, data }`, or without one when nothing came back. */
async function send(method, path, body, { params = {}, responseType, timeout } = {}) {
  const url = new URL(BASE + path);
  Object.entries(params).forEach(([key, value]) => { if (value != null) url.searchParams.set(key, value); });
  const token = SIGNING_IN.test(path) ? null : localStorage.getItem('token');
  const form = body instanceof FormData;

  let res, data;
  try {
    res = await fetch(url, {
      method,
      headers: { ...(token && { Authorization: `Bearer ${token}` }), ...(body !== undefined && !form && { 'Content-Type': 'application/json' }) },
      body: body === undefined || form ? body : JSON.stringify(body),
      signal: timeout ? AbortSignal.timeout(timeout) : undefined,
    });
    data = res.ok && responseType === 'blob' ? await res.blob() : json(await res.text());
  } catch (cause) {
    throw new Error("Can't reach Marquee. Check your connection and try again.", { cause });
  }
  if (res.ok) return { data };

  // Only a 401 for the token we hold now ends the session; one for an older token
  // (a request in flight while the password changed) doesn't.
  if (res.status === 401 && token && token === localStorage.getItem('token')) window.dispatchEvent(new Event('auth:session-expired'));
  throw Object.assign(new Error('Marquee is having trouble. Try again in a moment.'), { response: { status: res.status, data } });
}

export default {
  get: (path, options) => send('GET', path, undefined, options),
  post: (path, body, options) => send('POST', path, body, options),
  delete: (path, options) => send('DELETE', path, undefined, options),
};
