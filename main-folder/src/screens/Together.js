import { useEffect, useRef, useState } from 'react';
import { useParams } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { pair as api, useLibrary, usePair, useProfile, wrong } from '../data/api';
import { outdate } from '../data/cache';
import { cleanCode, finding, seenTogether, sharedShows, showCode, standing } from '../lib/pair';
import { clamp, plain, plural } from '../lib/words';
import { useGo } from '../house/motion';
import { Bone, CloseButton, Confirm, Failed, Loading, Picture, Sheet, tell, titleLink, To, useCloseSheet, useTitle } from '../house/parts';
import { SeatPair } from '../house/Seats';
import { Field } from './Auth';
import { Back } from './Show';

const FEW = 12;
const startedShows = (items) => items.filter((i) => i.k === 'tv' && i.n > 0);
const progress = (i) => { const far = plural(i.n, 'episode'); return i.l.includes('paused') ? `On hold, ${far} in` : i.l.includes('watching') ? `${far} in` : 'Finished'; };

/** One thing at a time, and what the server said if it said no. */
function useAct() {
  const [busy, setBusy] = useState(false), [error, setError] = useState('');
  const act = async (work, fallback = "Couldn't reach Marquee. Try again.") => {
    setBusy(true);
    setError('');
    try { await work(); return true; } catch (err) { setError(wrong(err, fallback)); return false; } finally { setBusy(false); }
  };
  return { act, busy, error, setError, oops: error && <p className="oops" role="alert">{error}</p> };
}
/** The other person needs something to call you. */
function useName() {
  const { user, update } = useAuth(), { data: profile } = useProfile(user.id), [name, setName] = useState('');
  const missing = !(profile?.firstName || user.firstName || '').trim();
  return {
    ready: !missing || Boolean(name.trim()), body: missing ? { name: name.trim() } : {},
    done: () => { if (missing) { update({ firstName: name.trim() }); outdate('profile'); } },
    field: missing && <Field label="Your first name, so they know it's you" autoComplete="given-name" maxLength={40} value={name} onChange={(e) => setName(e.target.value)} />,
  };
}

const Offer = ({ show, detail, on, busy, onChange }) => (
  <label className="offer">
    <span className="pic"><Picture path={show.poster} size="w92" /></span>
    <span className="grow"><b className="b clip">{show.title}</b><span className="m c">{detail}</span></span>
    <input type="checkbox" role="switch" className="switch" checked={on} disabled={busy} onChange={(e) => onChange(e.target.checked)} />
  </label>
);

/** A long list starts short and can be searched. */
function Picker({ items, chosen, setChosen, detail }) {
  const [q, setQ] = useState(''), found = items.filter((i) => plain(i.t).includes(plain(q.trim()))).slice(0, FEW);
  return (
    <div>
      {items.length > FEW && <input className="box" type="search" aria-label="Find one of your shows" placeholder="Find one of your shows" value={q} onChange={(e) => setQ(e.target.value)} style={{ marginBottom: 6 }} />}
      {found.map((i) => <Offer key={i.id} show={{ title: i.t, poster: i.p }} detail={detail(i)} on={chosen.includes(String(i.id))} onChange={(on) => setChosen(on ? [...chosen, String(i.id)] : chosen.filter((id) => id !== String(i.id)))} />)}
      {!found.length && <p className="m" style={{ padding: '18px 0' }}>None of your shows are called that.</p>}
    </div>
  );
}

export default function Together() {
  useTitle('Watching together');
  const { data: pair, error, reload } = usePair();
  if (!pair) return <div className="page wrap column"><Back to="/you" />{error ? <Failed retry={reload} /> : <Loading><Bone h={280} r={26} /></Loading>}</div>;
  return <div className="page wrap column"><Back to="/you" />{pair.status === 'on' ? <Two pair={pair} /> : pair.status === 'waiting' ? <Waiting pair={pair} reload={reload} /> : <Invite />}</div>;
}

function Invite() {
  const { items, data } = useLibrary(), shows = startedShows(items), [chosen, setChosen] = useState([]), [typing, setTyping] = useState(false), [code, setCode] = useState('');
  const { act, busy, oops, setError } = useAct(), name = useName(), go = useGo();
  const enter = (e) => { e.preventDefault(); const clean = cleanCode(code); if (clean) go(`/with/${clean}`); else setError("That isn't a full code. It looks like K7Q M2X."); };
  if (typing) {
    return (
      <form className="stack" style={{ gap: 16 }} onSubmit={enter}>
        <div><h1>What&apos;s the code?</h1><p className="m" style={{ marginTop: 10 }}>Six letters and numbers, from whoever you&apos;re watching with.</p></div>
        <input className="box" style={{ fontSize: 30, fontWeight: 800, height: 72, textTransform: 'uppercase' }} aria-label="Code" autoFocus autoComplete="one-time-code" autoCapitalize="characters" spellCheck="false" maxLength={9} value={code} onChange={(e) => { setCode(e.target.value); setError(''); }} />
        {oops}
        <button type="submit" className="pill">Next</button>
        <button type="button" className="link" onClick={() => { setTyping(false); setError(''); }}>Invite someone instead</button>
      </form>
    );
  }
  if (!data) return <Loading><Bone h={280} r={26} /></Loading>;
  const send = () => act(async () => { await api.send('invite', { tvIds: chosen, ...name.body }); name.done(); });
  return (
    <div className="stack" style={{ gap: 20 }}>
      <SeatPair you width={72} />
      <div><h1>{shows.length ? 'What will you share?' : 'Watch with someone'}</h1><p className="m" style={{ marginTop: 10 }}>{shows.length ? "They'd see how far you are in these. The rest of your diary stays yours." : 'Watch the first episode of something, then come back and invite them to it. If they sent you a code, use it now.'}</p></div>
      {shows.length > 0 && <Picker items={shows} chosen={chosen} setChosen={setChosen} detail={progress} />}
      {shows.length > 0 && name.field}
      {oops}
      <div className="row" style={{ flexWrap: 'wrap' }}>
        {shows.length ? <button type="button" className="pill" disabled={!chosen.length || busy || !name.ready} onClick={send}>{chosen.length ? `Invite someone to ${plural(chosen.length, 'show')}` : 'Choose a show to invite someone'}</button> : <To to="/search?type=shows" className="pill">Find a show</To>}
        <button type="button" className="pill soft" onClick={() => setTyping(true)}>I have a code</button>
      </div>
    </div>
  );
}

function Waiting({ pair, reload }) {
  const { act, busy, oops } = useAct(), code = showCode(pair.code), url = `${window.location.origin}/with/${pair.code}`;
  // They may say yes while you're both on the couch.
  useEffect(() => { const every = setInterval(() => { if (!document.hidden) reload(); }, 4000); return () => clearInterval(every); }, [reload]);
  const text = `Watch with me on Marquee. If the link doesn't open, the code is ${code}.`;
  const send = async () => {
    if (navigator.share && window.matchMedia('(pointer: coarse)').matches) { try { await navigator.share({ text, url }); } catch { /* They changed their mind. */ } return; }
    try { await navigator.clipboard.writeText(`${text} ${url}`); tell('Invite copied. Paste it to them.'); } catch { tell(`Send them this code: ${code}`); }
  };
  return (
    <div className="stack centred" style={{ gap: 20 }}>
      <SeatPair you width={92} />
      <div><h1>One seat saved</h1><p className="m" style={{ marginTop: 10 }}>Send them the invite. The code does the same job, once, for 24 hours.</p></div>
      <p className="code">{code}</p>
      {oops}
      <button type="button" className="pill" onClick={send}>Send the invite</button>
      <button type="button" className="link" disabled={busy} onClick={() => act(() => api.send('leave'))}>Take the invite back</button>
    </div>
  );
}

function Two({ pair }) {
  const { name, shows } = pair, together = sharedShows(pair).reduce((n, s) => n + seenTogether(s), 0);
  const [saving, setSaving] = useState({}), [open, setOpen] = useState(null);
  const set = async (tvId, on) => {
    setSaving((s) => ({ ...s, [tvId]: on }));
    try { await api.send('share', { tvId, on }); } catch (err) { tell(wrong(err, "Couldn't change that. Try again.")); }
    // The switch keeps its new place until the list has caught up.
    setTimeout(() => setSaving(({ [tvId]: _, ...rest }) => rest), 900);
  };
  const leave = async () => { try { await api.send('leave'); tell(`You've stopped sharing with ${name}`); } catch (err) { tell(wrong(err, "Couldn't stop sharing. Check your connection and try again.")); } };
  return (
    <div className="stack" style={{ gap: 20 }}>
      <SeatPair you them width={72} />
      <div><h1>You and {name}</h1><p className="m num" style={{ marginTop: 10 }}>{plural(together, 'episode')} seen by you both</p></div>
      <section>
        <h2 className="heading" style={{ marginBottom: 4 }}>Shows you share</h2>
        {!shows.length && <p className="m">None right now. Add one and {name} can say yes to it.</p>}
        {shows.map((s) => <Offer key={s.tvId} show={s} busy={s.tvId in saving} on={saving[s.tvId] ?? s.sharing !== 'them'} onChange={(on) => set(s.tvId, on)} detail={s.sharing === 'me' ? `Waiting for ${name} to say yes` : s.sharing === 'them' ? `${name} wants to share this` : finding(standing(s), name)} />)}
      </section>
      <div className="row" style={{ flexWrap: 'wrap' }}>
        {sharedShows(pair).length > 0 && <To to="/home?with=1" className="pill">What fits you both</To>}
        <button type="button" className="pill soft" onClick={() => setOpen('add')}>Share another show</button>
      </div>
      <p className="m c">{name} sees how far you are in these, and your rating once they&apos;ve watched. Never when you watched, and nothing else in your diary.</p>
      <button type="button" className="link c" style={{ justifySelf: 'start' }} onClick={() => setOpen('stop')}>Stop watching with {name}</button>
      {open === 'add' && <Sheet label="Share another show" onClose={() => setOpen(null)}><Add pair={pair} /></Sheet>}
      {open === 'stop' && <Confirm title={`Stop watching with ${name}?`} detail="You both keep everything you've logged. You'll stop seeing each other's progress straight away." yes="Stop sharing" no="Keep watching together" onYes={leave} onClose={() => setOpen(null)} />}
    </div>
  );
}

function Add({ pair }) {
  const { items } = useLibrary(), already = new Set(pair.shows.map((s) => String(s.tvId))), shows = startedShows(items).filter((i) => !already.has(String(i.id)));
  const [chosen, setChosen] = useState([]), { act, busy, oops } = useAct(), close = useCloseSheet();
  const offer = () => act(async () => { for (const tvId of chosen) await api.send('share', { tvId, on: true }); close(); }); // eslint-disable-line no-await-in-loop
  return (
    <div className="stack" style={{ gap: 14 }}>
      <div className="between"><h2 className="heading">Share another show</h2><CloseButton /></div>
      <p className="m">{shows.length ? `It starts once ${pair.name} says yes too.` : "You're already sharing every show you've started."}</p>
      {shows.length > 0 && <Picker items={shows} chosen={chosen} setChosen={setChosen} detail={() => 'Only in your diary'} />}
      {oops}
      {shows.length > 0 && <button type="button" className="pill" disabled={!chosen.length || busy} onClick={offer}>{chosen.length ? `Offer ${plural(chosen.length, 'show')}` : 'Choose at least one'}</button>}
    </div>
  );
}

/** Someone saved you a seat: what you'd each see, and a yes or a not now. */
export function Accept() {
  useTitle("There's a seat saved for you");
  const { code: raw } = useParams(), code = cleanCode(raw), { items } = useLibrary(), { act, busy, error, oops } = useAct(), name = useName();
  const [offer, setOffer] = useState(null), [joined, setJoined] = useState(false), asked = useRef(false);
  useEffect(() => {
    // Once only: the server counts how often a code is tried.
    if (asked.current) return;
    asked.current = true;
    act(async () => { if (!code) throw Object.assign(new Error(), { response: { status: 400, data: { message: "That isn't a full code. It looks like K7Q M2X." } } }); setOffer(await api.preview(code)); });
  }); // eslint-disable-line react-hooks/exhaustive-deps
  const take = () => act(async () => { await api.send('accept', { code, ...name.body }); name.done(); setJoined(true); });
  const mine = (show) => { const n = items.find((i) => i.k === 'tv' && String(i.id) === String(show.tvId))?.n || 0; return n ? `You're ${plural(n, 'episode')} in` : 'New to you'; };
  if (joined) {
    return (
      <div className="page wrap column stack centred" style={{ gap: 20 }}>
        <SeatPair you them width={92} />
        <div role="status"><h1>You&apos;re watching with {offer.name}</h1><p className="m" style={{ marginTop: 10 }}>{plural(offer.shows.length, 'show')} together. Start with what fits tonight.</p></div>
        <To to="/home?with=1" className="pill">What fits you both</To>
      </div>
    );
  }
  if (!offer) {
    return (
      <div className="page wrap column stack centred" style={{ gap: 20 }}>
        <SeatPair width={92} />
        <div role="status"><h1>{error ? "That didn't work" : 'Finding your seat'}</h1><p className="m" style={{ marginTop: 10 }}>{error || 'One moment.'}</p></div>
        {error && <To to="/together" className="pill">Try a code</To>}
      </div>
    );
  }
  const n = clamp(offer.shows.length, 1, 999);
  return (
    <div className="page wrap column stack centred" style={{ gap: 20 }}>
      <SeatPair them width={92} />
      <div><h1>{offer.name} saved you a seat</h1><p className="m" style={{ marginTop: 10 }}>You&apos;d each see how far the other is in {n === 1 ? 'this show' : `these ${n} shows`}, and their ratings once you&apos;ve watched. Either of you can log an episode for you both.</p></div>
      <ul style={{ width: '100%', textAlign: 'left' }}>{offer.shows.map((s) => <li key={s.tvId}><To {...titleLink('tv', s.tvId, { title: s.title, poster: s.poster })} className="offer"><span className="pic"><Picture path={s.poster} size="w92" /></span><span className="grow"><b className="b clip">{s.title}</b><span className="m c">{mine(s)}</span></span></To></li>)}</ul>
      <p className="m c">Your notes, the days you watched and everything else stay yours. You can stop any time.</p>
      {name.field && <div style={{ width: '100%', textAlign: 'left' }}>{name.field}</div>}
      {oops}
      <button type="button" className="pill" disabled={busy || !name.ready} onClick={take}>Take the seat</button>
      <To to="/home" className="link">Not now</To>
    </div>
  );
}
