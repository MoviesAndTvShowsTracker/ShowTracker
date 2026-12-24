import { act } from 'react';
import { createRoot } from 'react-dom/client';
import api from '../api/client';
import { useProfile } from '../data/api';
import { forgetEverything } from '../data/cache';
import { AuthProvider, useAuth } from './AuthContext';

vi.mock('../api/client', () => ({ default: { get: vi.fn(), post: vi.fn() } }));

let auth;
const Peek = () => { auth = useAuth(); useProfile(auth.user?.id); return null; };
const answer = (firstName) => ({ data: { success: true, found: { firstName, email: `${firstName}@example.com` } } });

// Closed after each test: one left open would go on answering as `auth`.
const roots = [];
const show = () => act(async () => { roots.push(createRoot(document.createElement('div'))); roots.at(-1).render(<AuthProvider><Peek /></AuthProvider>); });
const close = () => act(async () => { roots.splice(0).forEach((root) => root.unmount()); });
afterEach(close);

beforeEach(() => { global.IS_REACT_ACT_ENVIRONMENT = true; forgetEverything(); localStorage.clear(); vi.clearAllMocks(); });

async function open() {
  let done;
  api.get.mockReturnValue(new Promise((ok) => { done = ok; }));
  localStorage.setItem('token', 'a-token');
  localStorage.setItem('userId', 'a');
  await show();
  return (name) => act(async () => { done(answer(name)); });
}

test('opening the app asks who you are once', async () => {
  const late = await open();
  await late('Alex');
  expect(api.get).toHaveBeenCalledTimes(1);
  expect(auth.user).toMatchObject({ id: 'a', firstName: 'Alex' });
});

test('an account that has gone signs you out, a server that is down does not', async () => {
  const fail = async (status) => {
    localStorage.setItem('token', 'a-token');
    localStorage.setItem('userId', 'a');
    api.get.mockRejectedValue({ response: { status } });
    await show();
    return auth.isAuthenticated;
  };
  expect(await fail(503)).toBe(true);
  await close();
  forgetEverything();
  expect(await fail(404)).toBe(false);
});

test('a late answer never signs you back in', async () => {
  const late = await open();
  await act(async () => { auth.logout(); });
  await late('Alex');
  expect(auth.isAuthenticated).toBe(false);
  expect(localStorage.getItem('token')).toBeNull();
});

test("a late answer never puts one person's name on another's session", async () => {
  const late = await open();
  await act(async () => { auth.logout(); });
  api.post.mockResolvedValue({ data: { status: 200, token: 'b-token', userId: 'b', firstName: 'Sam' } });
  await act(async () => { await auth.login({ email: 'sam@example.com', password: 'x' }); });
  await late('Alex');
  expect(auth.user).toMatchObject({ id: 'b', token: 'b-token', firstName: 'Sam' });
  expect(localStorage.getItem('userId')).toBe('b');
});
