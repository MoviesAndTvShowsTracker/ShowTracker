import { useState } from 'react';
import { Navigate, useLocation, useSearchParams } from 'react-router-dom';
import api from '../api/axios';
import { useAuth } from '../context/AuthContext';
import { wrong } from '../data/api';
import GoogleButton, { googleOn } from '../house/GoogleButton';
import { useGo } from '../house/motion';
import { To, useTitle } from '../house/parts';
import Room from '../house/Room';
import { OpenTop } from '../house/Shell';

export const isEmail = (text) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(text);
const AGAIN = 'That didn\'t go through. Check your connection and try again.';

/** The form on one side, the room on the other: a seat lights for each thing you've filled in. */
function Door({ title, lit = 0, to, action, children }) {
  // Where you were headed goes along, whichever way in you take.
  const { state } = useLocation();
  useTitle(title);
  return (
    <>
      <OpenTop to={to} action={action} state={state} room="" />
      <main id="main" className="door">
        <div className="in">{children}</div>
        <div className="view stage"><Room lit={lit} /></div>
      </main>
    </>
  );
}

export function Field({ label, side, ...rest }) {
  return (
    <label className="field">
      <span className="between" style={{ minHeight: 24 }}>{label}{side}</span>
      <input required {...rest} />
    </label>
  );
}

/** Where to go once you're in: the page you wanted, or Home. */
const useIn = () => { const { state } = useLocation(); return state?.from || '/home'; };

function useSend() {
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const send = async (work) => {
    setError('');
    setBusy(true);
    try {
      const message = await work();
      if (message) setError(message);
    } catch (err) {
      setError(wrong(err, AGAIN));
    } finally {
      setBusy(false);
    }
  };
  return { error, busy, send, setError };
}

export function SignIn() {
  const { login, loginWithGoogle, isAuthenticated } = useAuth();
  const { state } = useLocation(), after = useIn();
  const [email, setEmail] = useState(state?.email || '');
  const [password, setPassword] = useState('');
  const { error, busy, send, setError } = useSend();
  if (isAuthenticated) return <Navigate to={after} replace />;
  const submit = (e) => {
    e.preventDefault();
    send(async () => { const r = await login({ email: email.trim(), password }); return r.success ? '' : r.message || AGAIN; });
  };
  return (
    <Door title="Sign in" to="/signup" action="Start a diary" lit={(isEmail(email) ? 22 : 0) + Math.min(password.length, 10) * 6}>
      <form onSubmit={submit}>
        <h1>Welcome back</h1>
        {state?.passwordReset && <p className="oops" role="status">Password changed. Sign in with the new one.</p>}
        {googleOn && (
          <>
            <GoogleButton onToken={(token) => send(async () => { const r = await loginWithGoogle(token); return r.success ? '' : r.message || AGAIN; })} onError={() => setError('Google didn\'t answer. Try again.')} />
            <p className="or">or</p>
          </>
        )}
        <Field label="Email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} />
        <Field label="Password" type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} />
        {error && <p className="oops" role="alert">{error}</p>}
        <button type="submit" className="pill" disabled={busy}>{busy ? 'Signing in' : 'Sign in'}</button>
        <div className="between"><To to="/forgot-password" state={state} className="link">Forgot your password?</To><To to="/signup" state={state} className="link">Start a diary</To></div>
      </form>
    </Door>
  );
}

export function SignUp() {
  const { register, login, loginWithGoogle, isAuthenticated } = useAuth();
  const go = useGo(), { state } = useLocation(), after = useIn();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const { error, busy, send, setError } = useSend();
  if (isAuthenticated) return <Navigate to={after} replace />;
  const submit = (e) => {
    e.preventDefault();
    if (password.length < 6) { setError('Your password needs at least 6 characters.'); return; }
    send(async () => {
      const made = await register({ email: email.trim(), password });
      if (!made.success) return made.message || AGAIN;
      const r = await login({ email: email.trim(), password });
      if (!r.success) go('/login', { state: { ...state, email: email.trim() } });
      return '';
    });
  };
  return (
    <Door title="Start your diary" to="/login" action="Sign in" lit={(isEmail(email) ? 22 : 0) + Math.min(password.length, 10) * 6}>
      <form onSubmit={submit}>
        <h1>Start your diary</h1>
        <p className="m">Films and shows, one seat at a time.</p>
        {googleOn && (
          <>
            <GoogleButton onToken={(token) => send(async () => { const r = await loginWithGoogle(token); return r.success ? '' : r.message || AGAIN; })} onError={() => setError('Google didn\'t answer. Try again.')} />
            <p className="or">or</p>
          </>
        )}
        <Field label="Email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} />
        <Field label="Password" type="password" autoComplete="new-password" placeholder="At least 6 characters" value={password} onChange={(e) => setPassword(e.target.value)} />
        {error && <p className="oops" role="alert">{error}</p>}
        <button type="submit" className="pill" disabled={busy}>{busy ? 'Making your diary' : 'Start your diary'}</button>
        <p className="m c">By starting a diary you agree to the <To to="/terms" className="link">terms</To> and the <To to="/privacy" className="link">privacy policy</To>.</p>
      </form>
    </Door>
  );
}

export function Forgot() {
  const [email, setEmail] = useState('');
  const [sent, setSent] = useState(false);
  const { error, busy, send } = useSend();
  const submit = (e) => {
    e.preventDefault();
    send(async () => { await api.post('/users/forgot-password', { email: email.trim() }); setSent(true); });
  };
  return (
    <Door title="Forgot your password" lit={sent ? 200 : isEmail(email) ? 40 : 0}>
      {sent ? (
        <div className="form">
          <h1>Check your email</h1>
          <p className="m">If {email.trim()} has a diary, a link to choose a new password is on its way. It works for an hour. Have a look in spam if it doesn&apos;t turn up.</p>
          <p className="m">Signed up with Google? The link lets you set a password too.</p>
          <To to="/login" className="pill">Back to sign in</To>
          <button type="button" className="pill soft" onClick={() => setSent(false)}>Try another email</button>
        </div>
      ) : (
        <form onSubmit={submit}>
          <h1>Forgot your password?</h1>
          <p className="m">We&apos;ll email you a link to choose a new one.</p>
          <Field label="Email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} />
          {error && <p className="oops" role="alert">{error}</p>}
          <button type="submit" className="pill" disabled={busy}>{busy ? 'Sending' : 'Send the link'}</button>
        </form>
      )}
    </Door>
  );
}

export function Reset() {
  const [params] = useSearchParams(), token = params.get('token'), go = useGo();
  const [password, setPassword] = useState('');
  const { error, busy, send, setError } = useSend();
  const submit = (e) => {
    e.preventDefault();
    if (password.length < 6) { setError('Your password needs at least 6 characters.'); return; }
    send(async () => { await api.post('/users/reset-password', { token, newPassword: password }); go('/login', { replace: true, state: { passwordReset: true } }); });
  };
  return (
    <Door title="Choose a new password" lit={Math.min(password.length, 10) * 8}>
      {token ? (
        <form onSubmit={submit}>
          <h1>Choose a new password</h1>
          <Field label="New password" type="password" autoComplete="new-password" placeholder="At least 6 characters" value={password} onChange={(e) => setPassword(e.target.value)} />
          {error && <p className="oops" role="alert">{error} <To to="/forgot-password" className="link">Get a new link</To></p>}
          <button type="submit" className="pill" disabled={busy}>{busy ? 'Saving' : 'Save password'}</button>
        </form>
      ) : (
        <div className="form">
          <h1>That link isn&apos;t complete</h1>
          <p className="m">Open it straight from the email, or ask for another.</p>
          <To to="/forgot-password" className="pill">Get a new link</To>
        </div>
      )}
    </Door>
  );
}
