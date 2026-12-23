import { act } from 'react-dom/test-utils';
import { createRoot } from 'react-dom/client';
import api from '../api/axios';
import { AuthProvider, useAuth } from './AuthContext';

jest.mock('../api/axios', () => ({ __esModule: true, default: { get: jest.fn(), post: jest.fn() } }));

let auth;
const Peek = () => { auth = useAuth(); return null; };
const answer = (firstName) => ({ data: { success: true, found: { firstName, email: `${firstName}@example.com` } } });

beforeEach(() => { global.IS_REACT_ACT_ENVIRONMENT = true; localStorage.clear(); });

async function open() {
  let done;
  api.get.mockReturnValue(new Promise((ok) => { done = ok; }));
  localStorage.setItem('token', 'a-token');
  localStorage.setItem('userId', 'a');
  await act(async () => { createRoot(document.createElement('div')).render(<AuthProvider><Peek /></AuthProvider>); });
  return (name) => act(async () => { done(answer(name)); });
}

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
