import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { IMAGE_URL } from '../config/keys';
import { still, useGo } from './motion';

export const art = (path, size = 'w342') => (path ? `${IMAGE_URL}${size}${path.startsWith('/') ? path : `/${path}`}` : null);

const TICK = <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m4.5 12.5 5 5 10-11" /></svg>;

/** A link that opens in a new tab when asked to, and moves like the app when not. */
export function To({ to, state, grow, children, onClick, ...rest }) {
  const go = useGo();
  const press = (e) => {
    onClick?.(e);
    if (e.defaultPrevented || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button) return;
    e.preventDefault();
    go(to, { state, from: grow ? e.currentTarget.querySelector('img') : undefined });
  };
  return <a href={to} onClick={press} {...rest}>{children}</a>;
}

/** Where a title lives, and what we already know of it, so its page has something to show at once. */
export const titleLink = (kind, id, known = {}) => ({ to: `/${kind === 'tv' ? 'tv' : 'movies'}/${id}`, state: known });

/** A picture that says its name until it arrives, and still does if it never does. */
export function Picture({ path, size, name = '', eager, className = '' }) {
  const [broken, setBroken] = useState(false);
  useEffect(() => setBroken(false), [path]);
  const src = art(path, size);
  if (!src || broken) return <span className={`noart ${className}`} aria-hidden="true">{name}</span>;
  return <img className={className} src={src} alt="" loading={eager ? undefined : 'lazy'} decoding="async" draggable="false" onError={() => setBroken(true)} />;
}

export function Poster({ kind, id, title, path, size, className = '', ...rest }) {
  return (
    <To {...titleLink(kind, id, { title, poster: path })} grow className={`poster ${className}`} aria-label={title} {...rest}>
      <Picture path={path} size={size} name={title} />
    </To>
  );
}

export function Check({ on, next, big, label, ...rest }) {
  const [pops, setPops] = useState(0);
  const was = useRef(on);
  useEffect(() => { if (on && !was.current) setPops((n) => n + 1); was.current = on; }, [on]);
  return (
    <button type="button" className={`check ${on ? 'on' : ''} ${next ? 'next' : ''} ${big ? 'big' : ''}`} aria-label={label} {...rest}>
      <span key={pops} className={pops ? 'pop' : ''}>{TICK}</span>
    </button>
  );
}

/** A few choices, one picked. */
export function Segments({ value, options, onChange, label }) {
  return (
    <div className="seg" role="group" aria-label={label}>
      {options.map(([key, name]) => (
        <button key={key} type="button" aria-pressed={key === value} onClick={() => onChange(key)}>{name}</button>
      ))}
    </div>
  );
}

export const Chip = ({ on, ...rest }) => <button type="button" className="chip" aria-pressed={on} {...rest} />;

/* Sheets */

const SheetClose = createContext(() => {});
export const useCloseSheet = () => useContext(SheetClose);

/** Slides up over the page. Escape, a press outside, or its own buttons put it away. */
export function Sheet({ label, onClose, children, wide }) {
  const ref = useRef();
  const pressed = useRef(false);
  const gone = useRef(onClose);
  gone.current = onClose;
  useEffect(() => {
    const el = ref.current;
    if (!el.open) el.showModal();
    document.documentElement.classList.add('held');
    return () => document.documentElement.classList.remove('held');
  }, []);
  const close = useCallback((then) => {
    const el = ref.current;
    if (!el || el.dataset.leaving) return;
    el.dataset.leaving = 'yes';
    setTimeout(() => { gone.current(); if (typeof then === 'function') then(); }, still() ? 0 : 180);
  }, []);
  const outside = (e) => e.target === ref.current;
  return (
    <dialog
      ref={ref} aria-label={label} className={wide ? 'wide' : ''} onCancel={(e) => { e.preventDefault(); close(); }}
      // Pressing inside and letting go outside (selecting a note) doesn't close it.
      onPointerDown={(e) => { pressed.current = outside(e); }} onClick={(e) => { if (outside(e) && pressed.current) close(); }}
    >
      <div className="sheet">
        <SheetClose.Provider value={close}>{children}</SheetClose.Provider>
      </div>
    </dialog>
  );
}

export function CloseButton() {
  const close = useCloseSheet();
  return <button type="button" className="round" aria-label="Close" onClick={() => close()}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12M18 6 6 18" /></svg></button>;
}

/** Asks before something that can't be undone. */
export function Confirm({ title, detail, yes, no = 'Never mind', onYes, onClose }) {
  return (
    <Sheet label={title} onClose={onClose}>
      <h2 className="heading">{title}</h2>
      {detail && <p className="m" style={{ marginTop: 6 }}>{detail}</p>}
      <ConfirmButtons yes={yes} no={no} onYes={onYes} />
    </Sheet>
  );
}
/** Only asked when there's a rating or a note to lose. */
export const losesWords = (log) => Boolean(log?.rating || log?.note);
export const ConfirmRemove = ({ log, ...rest }) => (
  <Confirm title="Remove this from your diary?" detail={!log.note ? 'Your rating goes with it.' : log.rating ? 'Your rating and your note go with it.' : 'Your note goes with it.'} yes="Remove" no="Keep it" {...rest} />
);
function ConfirmButtons({ yes, no, onYes }) {
  const close = useCloseSheet();
  return (
    <div className="stack" style={{ marginTop: 24 }}>
      <button type="button" className="pill" onClick={() => close(onYes)}>{yes}</button>
      <button type="button" className="pill soft" onClick={() => close()}>{no}</button>
    </div>
  );
}

/* The bar at the bottom: what just happened, and the way back */

let listener = () => {};
/** `back` undoes it. `extra` is one more thing to do about it: [name, action]. */
export const tell = (text, { back, extra } = {}) => listener({ text, back, extra, id: Math.random() });
export const hush = () => listener(null);

export function Bar() {
  const [now, setNow] = useState(null);
  const [shown, setShown] = useState(false);
  const timer = useRef();
  const wait = useCallback(() => {
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setShown(false), 6000);
  }, []);
  useEffect(() => {
    listener = (next) => { if (next) setNow(next); setShown(Boolean(next)); if (next) wait(); };
    return () => { listener = () => {}; clearTimeout(timer.current); };
  }, [wait]);
  const act = (fn) => { setShown(false); fn(); };
  return (
    <div
      className={`bar ${shown ? 'on' : ''}`} role="status" onPointerEnter={() => clearTimeout(timer.current)} onPointerLeave={wait}
      onFocus={() => clearTimeout(timer.current)} onBlur={wait}
    >
      {now && (
        <>
          <span>{now.text}</span>
          {now.extra && <button type="button" onClick={() => act(now.extra[1])}>{now.extra[0]}</button>}
          {now.back && <button type="button" onClick={() => act(now.back)}>Undo</button>}
        </>
      )}
    </div>
  );
}

/* What a screen says when there's nothing to show */

export function Empty({ title, detail, to, action, onClick }) {
  return (
    <div className="empty">
      <h2 className="heading">{title}</h2>
      {detail && <p className="m">{detail}</p>}
      {to && <To to={to} className="pill">{action}</To>}
      {onClick && <button type="button" className="pill" onClick={onClick}>{action}</button>}
    </div>
  );
}

export const Failed = ({ retry, title = 'That didn\'t load.' }) => (
  <Empty title={title} detail="Check your connection and try again." action="Try again" onClick={retry} />
);

export const Stale = ({ retry }) => (
  <p className="m c stale">Couldn&apos;t refresh. <button type="button" className="link" onClick={retry}>Try again</button></p>
);

/** The shape of what's coming, and a word about it when the server takes its time. */
export function Loading({ children }) {
  const [slow, setSlow] = useState(false);
  useEffect(() => {
    const wait = setTimeout(() => setSlow(true), 4000);
    return () => clearTimeout(wait);
  }, []);
  return (
    <div aria-busy="true">
      <span className="hidden" role="status">{slow ? 'Waking the server up. Nearly there.' : 'Loading'}</span>
      {slow && <p className="m" aria-hidden="true" style={{ marginBottom: 14 }}>Waking the server up. Nearly there.</p>}
      {children}
    </div>
  );
}
export const Bone = ({ w = '100%', h = 20, r = 12, style }) => <span className="bone" aria-hidden="true" style={{ width: w, height: h, borderRadius: r, ...style }} />;
export const PosterBones = ({ n = 8 }) => <div className="few">{Array.from({ length: n }, (_, i) => <Bone key={i} h="auto" r={10} style={{ aspectRatio: '2 / 3' }} />)}</div>;

/** Names the browser tab. */
export function useTitle(title) {
  useEffect(() => { document.title = title ? `${title}, Marquee` : 'Marquee, your film and TV diary'; }, [title]);
}
