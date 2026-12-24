import { useState } from 'react';
import { useAuth } from '../context/AuthContext';
import { useTheme } from '../context/ThemeContext';
import { account, diary, useProfile, wrong } from '../data/api';
import { outdate, setData } from '../data/cache';
import { myServices, saveServices } from '../lib/discover';
import { dayKey } from '../lib/dates';
import { useGo } from '../house/motion';
import { Bone, CloseButton, Confirm, Failed, Loading, Segments, Sheet, tell, useCloseSheet, useTitle } from '../house/parts';
import { Field, isEmail } from './Auth';
import { forgetSearches, Services } from './Search';
import { Line } from './You';
import { Back } from './Show';

const Group = ({ title, children }) => <section><h2 className="section">{title}</h2><div className="group">{children}</div></section>;

export default function Settings() {
  useTitle('Settings');
  const { user, logout, clearSession } = useAuth(), { choice, setChoice } = useTheme(), { data: profile, error: lost, reload } = useProfile(user.id), go = useGo();
  const [open, setOpen] = useState(null), [services, setServices] = useState(myServices);
  const close = () => setOpen(null), name = [profile?.firstName, profile?.lastName].filter(Boolean).join(' ');
  const remove = async () => {
    try { await account.remove(); clearSession(); go('/'); tell('Your account is gone'); } catch (err) { tell(wrong(err, "Your account wasn't deleted. Try again.")); }
  };
  return (
    <div className="page wrap column settings">
      <Back to="/you" />
      <h1>Settings</h1>
      <section><h2 className="section" style={{ marginBottom: 10 }}>Look and feel</h2><Segments label="Look" value={choice} options={[['light', 'Light'], ['dark', 'Dark'], ['system', 'Same as this device']]} onChange={setChoice} /></section>
      <section><h2 className="section">Your streaming services</h2><p className="m c" style={{ margin: '4px 0 12px' }}>Pick what you pay for and Search shows what&apos;s on them.</p><Services value={services} onChange={(ids) => { setServices(ids); saveServices(ids); }} /></section>
      <Group title="Your diary">
        <Line to="/import" title="Bring your history" detail="From Letterboxd, Trakt, Simkl, IMDb or TV Time" />
        <Line title="Export everything" detail="Every date, rating and note, as a file" onClick={() => setOpen('export')} />
        <Line title="Clear your recent searches" onClick={() => { forgetSearches(); tell('Searches cleared'); }} />
      </Group>
      <Group title="Account">
        <Line title="Name and email" detail={[name, profile?.email || user.email].filter(Boolean).join(', ')} onClick={() => setOpen('details')} />
        <Line title="Password" onClick={() => setOpen('password')} />
        <Line to="/together" title="Watching with someone" />
      </Group>
      <Group title="Marquee">
        <a className="line" href="mailto:jprajapati2014@gmail.com?subject=Marquee"><b className="grow b">Send feedback</b></a>
        <Line to="/privacy" title="Privacy" /><Line to="/terms" title="Terms" />
      </Group>
      <p className="m c" style={{ margin: '22px 0' }}>Titles, pictures and episode dates come from TMDB. Marquee uses the TMDB API but is not endorsed or certified by TMDB. Where to watch comes from JustWatch, through TMDB. Set in <a className="link" href="/fonts/OFL.txt">Figtree</a>.</p>
      <div className="between"><button type="button" className="pill soft" onClick={() => setOpen('out')}>Sign out</button><button type="button" className="link c" onClick={() => setOpen('delete')}>Delete account</button></div>

      {open === 'details' && <Sheet label="Your details" onClose={close}><Head title="Your details" />{profile ? <Details profile={profile} /> : lost ? <Failed retry={reload} /> : <Loading><Bone h={280} /></Loading>}</Sheet>}
      {open === 'password' && <Sheet label="Password" onClose={close}><Head title="Password" /><Password /></Sheet>}
      {open === 'export' && <Sheet label="Export everything" onClose={close}><Head title="Export everything" /><Export /></Sheet>}
      {open === 'out' && <Confirm title="Sign out?" detail="Your diary stays safe in your account." yes="Sign out" no="Stay" onYes={() => { logout(); go('/'); }} onClose={close} />}
      {open === 'delete' && <Confirm key="1" title="Delete your account?" detail="Every film, episode, rating and note goes with it. You can export everything first." yes="Delete my account" no="Keep it" onYes={() => setOpen('sure')} onClose={() => setOpen((o) => (o === 'delete' ? null : o))} />}
      {open === 'sure' && <Confirm key="2" title="Are you sure?" detail="This can't be undone." yes="Delete for good" no="Keep it" onYes={remove} onClose={close} />}
    </div>
  );
}
export const Head = ({ title }) => <div className="between" style={{ marginBottom: 18 }}><h2 className="heading">{title}</h2><CloseButton /></div>;

function useForm() {
  const close = useCloseSheet(), [busy, setBusy] = useState(false), [error, setError] = useState('');
  const send = (work, done, fail) => async (e) => {
    e.preventDefault();
    setBusy(true);
    setError('');
    try { await work(); close(); tell(done); } catch (err) { setError(wrong(err, fail)); setBusy(false); }
  };
  return { busy, error: error && <p className="oops" role="alert">{error}</p>, send };
}

function Details({ profile }) {
  const { user, update } = useAuth(), { busy, error, send } = useForm();
  const [form, setForm] = useState({ firstName: profile?.firstName || '', lastName: profile?.lastName || '', email: profile?.email || user.email, password: '' });
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value })), email = form.email.trim(), moving = email.toLowerCase() !== (profile?.email || user.email || '').toLowerCase();
  const save = send(async () => {
    const mine = { firstName: form.firstName.trim(), lastName: form.lastName.trim(), email };
    await account.save({ ...mine, phonenumber: profile?.phonenumber || '', ...(moving && { currentPassword: form.password }) });
    update({ firstName: mine.firstName, email });
    setData('profile', (p) => ({ ...p, ...mine }), { keep: true });
    outdate('profile');
  }, 'Saved', "That didn't save. Try again.");
  return (
    <form className="stack" style={{ gap: 14 }} onSubmit={save}>
      <Field label="First name" autoComplete="given-name" maxLength={60} value={form.firstName} onChange={set('firstName')} required={false} />
      <Field label="Last name" autoComplete="family-name" maxLength={60} value={form.lastName} onChange={set('lastName')} required={false} />
      <Field label="Email" type="email" autoComplete="email" value={form.email} onChange={set('email')} />
      {moving && <><Field label="Your password, to change your email" type="password" autoComplete="current-password" value={form.password} onChange={set('password')} /><p className="m c">Signed up with Apple or Google? Use Forgot your password on the sign-in page to make one first.</p></>}
      {error}
      <button type="submit" className="pill" disabled={busy || !isEmail(email)}>{busy ? 'Saving' : 'Save'}</button>
    </form>
  );
}

function Password() {
  const { update } = useAuth(), { busy, error, send } = useForm(), [now, setNow] = useState(''), [next, setNext] = useState('');
  // Changing it signs out everywhere else, so this browser needs its new key.
  const save = send(async () => { const r = await account.password({ currentPassword: now, newPassword: next }); if (r.token) update({ token: r.token }); }, 'Password changed', "That didn't save. Try again.");
  return (
    <form className="stack" style={{ gap: 14 }} onSubmit={save}>
      <Field label="Password now" type="password" autoComplete="current-password" value={now} onChange={(e) => setNow(e.target.value)} />
      <Field label="New password" type="password" autoComplete="new-password" minLength={6} placeholder="At least 6 characters" value={next} onChange={(e) => setNext(e.target.value)} />
      <p className="m c">Signed up with Apple or Google? You don&apos;t need one. To make one, use Forgot your password on the sign-in page.</p>
      {error}
      <button type="submit" className="pill" disabled={busy || !now || next.length < 6}>{busy ? 'Saving' : 'Change password'}</button>
    </form>
  );
}

function Export() {
  const [kind, setKind] = useState('csv'), { busy, error, send } = useForm();
  const save = send(async () => {
    const url = URL.createObjectURL(await diary.file(kind));
    Object.assign(document.createElement('a'), { href: url, download: `marquee-${dayKey()}.${kind}` }).click();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
  }, 'Your diary is in your downloads', "Couldn't prepare your export. Try again.");
  return (
    <form className="stack" style={{ gap: 16 }} onSubmit={save}>
      <p className="m">Every film and episode you&apos;ve logged, with your dates, ratings and notes.</p>
      <Segments label="Kind of file" value={kind} options={[['csv', 'Spreadsheet'], ['json', 'JSON']]} onChange={setKind} />
      {error}
      <button type="submit" className="pill" disabled={busy}>{busy ? 'Making the file' : 'Make the file'}</button>
    </form>
  );
}
