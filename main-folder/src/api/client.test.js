import api from './client';

const reply = (status, body) => ({ ok: status < 400, status, text: async () => (typeof body === 'string' ? body : JSON.stringify(body)), blob: async () => 'blob' });
const last = () => { const [url, options] = fetch.mock.lastCall; return { url: String(url), ...options }; };
let ended;
const onEnd = () => { ended += 1; };

beforeEach(() => { ended = 0; localStorage.clear(); localStorage.setItem('token', 'a'); globalThis.fetch = vi.fn(async () => reply(200, { ok: 1 })); window.addEventListener('auth:session-expired', onEnd); });
afterEach(() => window.removeEventListener('auth:session-expired', onEnd));

test('sends what the server expects', async () => {
  expect(await api.get('/api/x', { params: { q: 'a b&c', none: undefined, zero: 0 } })).toEqual({ data: { ok: 1 } });
  expect(last()).toMatchObject({ method: 'GET', headers: { Authorization: 'Bearer a' }, body: undefined });
  expect(new URL(last().url).search).toBe('?q=a+b%26c&zero=0');
  await api.post('/api/x', { a: 1, b: undefined });
  expect(last()).toMatchObject({ body: '{"a":1}', headers: { 'Content-Type': 'application/json' } });
  const form = new FormData();
  await api.post('/api/x', form);
  expect(last().body).toBe(form);
  expect(last().headers['Content-Type']).toBeUndefined();
  await api.post('/users/login', {});
  expect(last().headers.Authorization).toBeUndefined();
  expect((await api.get('/api/x', { responseType: 'blob' })).data).toBe('blob');
});

test('only a refusal of the session you hold now signs you out', async () => {
  fetch.mockResolvedValue(reply(401, { message: 'No' }));
  await expect(api.post('/users/login', {})).rejects.toMatchObject({ response: { status: 401, data: { message: 'No' } } });
  expect(ended).toBe(0);
  fetch.mockImplementation(async () => { localStorage.setItem('token', 'b'); return reply(401, {}); });
  await expect(api.get('/api/x')).rejects.toBeDefined();
  expect(ended).toBe(0);
  await expect(api.get('/api/x')).rejects.toBeDefined();
  expect(ended).toBe(1);
});

test('no answer and a broken answer read like it', async () => {
  fetch.mockRejectedValue(new TypeError('Failed to fetch'));
  const lost = await api.get('/api/x').catch((err) => err);
  expect([lost.response, lost.message]).toEqual([undefined, "Can't reach Marquee. Check your connection and try again."]);
  fetch.mockResolvedValue(reply(502, '<html>'));
  await expect(api.get('/api/x')).rejects.toMatchObject({ response: { status: 502, data: '<html>' }, message: /having trouble/ });
});
