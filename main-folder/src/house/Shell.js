import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Outlet, useLocation } from 'react-router-dom';
import { Mark } from './Seats';
import { To } from './parts';
import { useGo } from './motion';

const TABS = [
  ['/home', 'Home', 'M12 3 2.5 11.2h2.7V20a1 1 0 0 0 1 1H10v-6h4v6h3.8a1 1 0 0 0 1-1v-8.8h2.7z'],
  ['/library', 'Library', 'M5 3h4a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2m10 0h4a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2h-4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2M5 13h4a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2m10 0h4a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2h-4a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2'],
  ['/diary', 'Diary', 'M7 2v2H6a3 3 0 0 0-3 3v11a3 3 0 0 0 3 3h12a3 3 0 0 0 3-3V7a3 3 0 0 0-3-3h-1V2h-2v2H9V2zM5 9.5h14V18a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1z'],
  ['/search', 'Search', 'M10.5 3a7.5 7.5 0 1 0 4.55 13.46l4.24 4.25 1.42-1.42-4.25-4.24A7.5 7.5 0 0 0 10.5 3m0 2.2a5.3 5.3 0 1 1 0 10.6 5.3 5.3 0 0 1 0-10.6'],
  ['/you', 'You', 'M12 3a4.5 4.5 0 1 0 0 9 4.5 4.5 0 0 0 0-9M3.5 21c0-4.7 3.8-7.5 8.5-7.5s8.5 2.8 8.5 7.5z'],
];
const HOME = { up: '/home', browse: '/search', person: '/search', settings: '/you', together: '/you', import: '/you', tv: '/library', movies: '/library' };

function Tabs() {
  const { pathname } = useLocation();
  const ref = useRef();
  const [thumb, setThumb] = useState(null);
  const top = pathname.split('/')[1];
  const current = HOME[top] || `/${top}`;
  useLayoutEffect(() => {
    const place = () => {
      const on = ref.current?.querySelector('[aria-current]');
      setThumb(on?.offsetWidth ? { transform: `translateX(${on.offsetLeft}px)`, width: on.offsetWidth } : null);
    };
    place();
    // Once more when the letters have arrived, and whenever there's more or less room.
    document.fonts?.ready.then(place);
    window.addEventListener('resize', place);
    return () => window.removeEventListener('resize', place);
  }, [current]);
  return (
    <nav className="tabs glass" aria-label="Main" ref={ref}>
      {thumb && <span className="thumb" style={thumb} />}
      {TABS.map(([to, name, path]) => (
        <To key={to} to={to} className={to === '/search' ? 'phone' : ''} aria-current={to === current ? 'page' : undefined}>
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d={path} /></svg>{name}
        </To>
      ))}
    </nav>
  );
}

export function Shell() {
  const go = useGo();
  useEffect(() => {
    const press = (e) => {
      if (!(e.metaKey || e.ctrlKey) || e.key.toLowerCase() !== 'k' || document.querySelector('dialog[open]')) return;
      e.preventDefault();
      go('/search');
    };
    window.addEventListener('keydown', press);
    return () => window.removeEventListener('keydown', press);
  }, [go]);
  const mac = /Mac/.test(navigator.platform);
  return (
    <>
      <a href="#main" className="pill skip">Skip to the page</a>
      <header className="top app">
        <To to="/home" className="brand glass" aria-label="Marquee, home"><Mark />Marquee</To>
        <Tabs />
        <To to="/search" className="find glass">
          <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5" /><path d="m20 20-4.8-4.800" /></svg>
          Find anything <span aria-hidden="true">{mac ? '⌘K' : 'Ctrl K'}</span>
        </To>
      </header>
      <main id="main" tabIndex={-1}><Outlet /></main>
    </>
  );
}

/** The top of pages for people who aren't signed in. */
export function OpenTop({ to = '/login', action = 'Sign in', room = 'stage', state }) {
  return (
    <header className={`top open ${room}`} style={{ background: 'none' }}>
      <To to="/" className="brand"><Mark />Marquee</To>
      <span />
      <To to={to} state={state} className="pill soft small" style={{ justifySelf: 'end' }}>{action}</To>
    </header>
  );
}

export function Footer() {
  return (
    <footer>
      <div className="wrap m c">
        <p>Film and TV information comes from TMDB. Marquee is not endorsed or certified by TMDB. Where to watch comes from JustWatch.</p>
        <To to="/privacy">Privacy</To><To to="/terms">Terms</To>
      </div>
    </footer>
  );
}
