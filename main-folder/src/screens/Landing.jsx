import { useEffect, useMemo, useRef, useState } from 'react';
import { Navigate } from 'react-router';
import { useAuth } from '../context/AuthContext';
import { SAMPLE, SAMPLE_SEASONS } from '../data/sample';
import { ShowModel } from '../data/showModel';
import { dayKey } from '../lib/dates';
import { buildHouse, reading } from '../lib/nights';
import { plural } from '../lib/words';
import { EpisodeList, SeasonStrip } from '../house/Episodes';
import { still, usePhone } from '../house/motion';
import { Picture, Segments, tell, To, useTitle } from '../house/parts';
import Room from '../house/Room';
import SeatHouse from '../house/SeatHouse';
import { Fan, Mark, SeatPair } from '../house/Seats';
import { Footer, OpenTop } from '../house/Shell';
import Tonight from '../house/Tonight';
import Wall, { Zoom } from '../house/Wall';

const by = (key) => SAMPLE.find((t) => t.key === key);
const PICKS = ['tv95396', 'tv1396', 'movie129', 'tv136315', 'movie666277', 'tv76331', 'tv67070', 'movie496243', 'tv87108'].map(by).filter(Boolean);

export default function Landing() {
  const { isAuthenticated } = useAuth();
  useTitle();
  if (isAuthenticated) return <Navigate to="/home" replace />;
  return (
    <>
      <OpenTop />
      <main id="main">
        <Hero />
        <Fits />
        <Everything />
        <section className="band tinted">
          <div className="wrap split">
            <div>
              <h2>Rate it in seats.</h2>
              <p className="say">Slide across. Half seats count. Leave a line about who you were with, and it&apos;ll still be there next time you watch it.</p>
            </div>
            <Rate />
          </div>
        </section>
        <NextOne />
        <Year />
        <Two />
        <section className="band">
          <div className="wrap split">
            <div>
              <h2>Log it on the sofa. Look back on the big screen.</h2>
              <p className="say">Your diary is the same on your iPhone and in your browser. Coming from Letterboxd, Trakt, Simkl, IMDb or TV Time? Bring your history with you. You can take it all out again whenever you like.</p>
            </div>
            <div className="phones">
              <img src="/images/phone/ph-home-light.jpg" width="520" height="1130" loading="lazy" alt="Marquee on iPhone, the Home screen by day" />
              <img src="/images/phone/ph-stats-dark.jpg" width="520" height="1130" loading="lazy" alt="Marquee on iPhone, Stats at night" />
            </div>
          </div>
        </section>
        <section className="band stage" style={{ textAlign: 'center' }}>
          <div className="wrap">
            <div style={{ width: 220, margin: '0 auto 26px' }}><Mark /></div>
            <h2 style={{ margin: '0 auto' }}>Your seat&apos;s free.</h2>
            <To to="/signup" className="pill" style={{ marginTop: 28 }}>Start your diary</To>
          </div>
        </section>
      </main>
      <Footer />
    </>
  );
}

function Hero() {
  const mid = useRef();
  const [on, setOn] = useState([]);
  const touched = useRef(false);
  const flip = (key) => setOn((now) => (now.includes(key) ? now.filter((k) => k !== key) : [...now, key]));
  // One is picked for you, so the room shows what it does.
  useEffect(() => {
    const wait = setTimeout(() => { if (!touched.current) setOn([PICKS[1].key]); }, still() ? 0 : 1300);
    return () => clearTimeout(wait);
  }, []);
  const picked = PICKS.filter((t) => on.includes(t.key)), seats = picked.reduce((n, t) => n + t.episodes, 0);
  const hours = Math.round(picked.reduce((n, t) => n + t.episodes * t.minutes, 0) / 60);
  return (
    <section className="hero stage">
      <Room lit={seats} around={mid} />
      <div className="mid" ref={mid}>
        <h1>Every film and show you watch, kept in one place.</h1>
        <p className="lead">A diary where every seat is something you&apos;ve seen.</p>
        <To to="/signup" className="pill">Start your diary</To>
        <p className="b" style={{ marginTop: 30 }}>Seen any of these? Take your seats.</p>
        <div className="picks">
          {PICKS.map((t) => (
            <button key={t.key} type="button" className="pick" aria-pressed={on.includes(t.key)} aria-label={t.title} onClick={() => { touched.current = true; flip(t.key); }}>
              <span className="poster"><Picture path={t.poster} size="w185" name={t.title} eager /></span>
              <i className="st" />
            </button>
          ))}
        </div>
        <p className="tally num" role="status">{seats ? `${plural(seats, 'seat')}, ${plural(hours, 'hour')}. That's a diary started.` : 'Each episode is a seat. So is each film.'}</p>
      </div>
    </section>
  );
}

const QUEUE = [
  ['tv95396', 'S2 E5, Trojan\'s Horse'], ['tv136315', 'S3 E2, Next'], ['tv67070', 'S2 E1'], ['tv1396', 'S4 E11, Crawl Space'], ['tv100088', 'S2 E3, The Path'], ['tv95480', 'S4 E2'], ['tv76331', 'S3 E9'],
  ...['movie391713', 'movie666277', 'movie372058', 'movie348', 'movie329865', 'movie152601', 'movie496243', 'movie157336', 'movie693134'].map((key) => [key, 'Film, on your watchlist']),
].map(([key, detail]) => by(key) && { ...by(key), detail }).filter(Boolean);

function Fits() {
  const [minutes, setMinutes] = useState(60);
  const [gone, setGone] = useState([]);
  const log = (c) => {
    setGone((g) => [...g, c.key]);
    tell(`Logged ${c.title}`, { back: () => setGone((g) => g.filter((k) => k !== c.key)) });
  };
  const all = QUEUE.filter((c) => !gone.includes(c.key));
  return (
    <section className="band">
      <div className="wrap">
        <h2>An hour free? Here&apos;s what fits.</h2>
        <p className="say">Slide to the time you&apos;ve got. Marquee picks from the shows you&apos;re halfway through and the films you&apos;ve been meaning to get to.</p>
        <div style={{ marginTop: 34 }}><Tonight demo all={all.length ? all : QUEUE} minutes={minutes} onMinutes={setMinutes} onLog={log} /></div>
      </div>
    </section>
  );
}

const ORDER = { recent: null, colour: (a, b) => a.hue - b.hue, year: (a, b) => b.year - a.year, title: (a, b) => a.title.localeCompare(b.title) };
function Everything() {
  const phone = usePhone(), sizes = phone ? [8, 5, 3, 2] : [16, 11, 8, 5];
  const [size, setSize] = useState(1);
  const [sort, setSort] = useState('recent');
  const items = useMemo(() => (ORDER[sort] ? [...SAMPLE].sort(ORDER[sort]) : [...SAMPLE].sort((a, b) => ((a.id * 7919) % 997) - ((b.id * 7919) % 997))), [sort]);
  return (
    <section className="band velvet" style={{ paddingBottom: 0 }}>
      <div className="wrap">
        <h2>Everything you&apos;ve seen, on one wall.</h2>
        <div className="between" style={{ marginTop: 28 }}>
          <Segments value={sort} onChange={setSort} label="Order" options={[['recent', 'Recent'], ['colour', 'Colour'], ['year', 'Year'], ['title', 'A to Z']]} />
          <Zoom value={size} steps={sizes.length} onChange={setSize} />
        </div>
      </div>
      <div style={{ padding: '18px 8px 0', height: 'min(78vh, 760px)', overflow: 'hidden' }}><Wall whole inert items={items} cols={sizes[size]} /></div>
    </section>
  );
}

function Rate() {
  const [stars, setStars] = useState(4.5);
  return <Fan wide value={stars} onChange={setStars} />;
}

const SEASONS = SAMPLE_SEASONS.map((names, s) => names.map((name, i) => ({ id: s * 100 + i, season_number: s + 1, episode_number: i + 1, name, air_date: '2022-02-18' })));
function sampleShow() {
  const seen = SEASONS.flat().slice(0, 13).map((e) => ({ seasonNumber: e.season_number, episodeNumber: e.episode_number }));
  return new ShowModel(95396, {
    pair: () => null, say: (text, { back } = {}) => tell(text, { back }),
    server: {
      detail: async () => ({ name: 'Severance', seasons: SEASONS.map((s, i) => ({ season_number: i + 1, episode_count: s.length })) }),
      mine: async () => ({ episodes: seen, tracking: { status: 'watching', nextSeason: 2, nextEpisode: 5 } }),
      season: async (_, n) => SEASONS[n - 1], save: async () => ({}), takeOut: async () => ({}),
    },
  });
}
function NextOne() {
  const [model] = useState(sampleShow);
  const [state, setState] = useState(model.state);
  useEffect(() => {
    const stop = model.subscribe(() => setState(model.read()));
    model.load();
    return stop;
  }, [model]);
  return (
    <section className="band">
      <div className="wrap split">
        <div className="card art" style={{ aspectRatio: '1 / 1.02' }}><Picture path={by('tv95396').backdrop} size="w1280" name="Severance" /></div>
        <div>
          <h2 style={{ fontSize: 'clamp(34px, 4vw, 58px)' }}>Always know which episode is next.</h2>
          <p className="say" style={{ marginBottom: 14 }}>One tap logs it. Skip ahead and it fills in the ones before. Undo takes back exactly what you did.</p>
          {state.log && <><SeasonStrip model={model} state={state} /><EpisodeList model={model} state={state} limit={5} /></>}
        </div>
      </div>
    </section>
  );
}

/** A made-up year: more at weekends, more in winter. The same every time. */
function sampleYear() {
  let seed = 11;
  const random = () => { seed = (seed * 48271) % 2147483647; return seed / 2147483647; };
  const start = new Date(new Date().getFullYear(), 0, 1), length = Math.round((new Date(start.getFullYear() + 1, 0, 1) - start) / 864e5);
  const mins = Array.from({ length }, (_, i) => {
    const late = [5, 6].includes(new Date(start.getFullYear(), 0, 1 + i).getDay());
    if (random() > (late ? 0.72 : 0.5) + 0.16 * Math.sin((i / 365) * 6.3 + 1.9)) return 0;
    return Math.round((late ? 70 : 35) + random() * (late ? 190 : 85));
  });
  return buildHouse({ today: dayKey(new Date(start.getFullYear(), 11, 31)), days: { start: dayKey(start), mins }, names: {}, months: null });
}
function Year() {
  const [house] = useState(sampleYear);
  const [order, setOrder] = useState('calendar');
  const [touched, setTouched] = useState(-1);
  const seat = reading(house, touched);
  return (
    <section className="band velvet">
      <div className="wrap">
        <h2>See where all the hours went.</h2>
        <p className="say num">{seat ? `${seat.big}. ${seat.line}` : 'One seat for every night of the year. The brighter it is, the longer you stayed up.'}</p>
        <div style={{ margin: '26px 0 30px' }}><Segments value={order} onChange={(o) => { setTouched(-1); setOrder(o); }} label="Arrange by" options={[['calendar', 'Calendar'], ['weekdays', 'Weekdays'], ['longest', 'Longest']]} /></div>
      </div>
      <div style={{ padding: '0 clamp(8px, 2vw, 28px)' }}><SeatHouse house={house} order={order} touched={touched} onTouch={setTouched} height={330} label="A sample year, one seat for each night" /></div>
    </section>
  );
}

function Two() {
  const [both, setBoth] = useState(false);
  return (
    <section className="band tinted">
      <div className="wrap split">
        <div>
          <h2>Two seats, one show.</h2>
          <p className="say">Watch with someone and Marquee remembers where you both are. No more finding out they went ahead.</p>
          <button type="button" className="pill" style={{ marginTop: 26 }} onClick={() => setBoth(!both)}>{both ? 'Undo' : 'We watched it'}</button>
        </div>
        <div style={{ display: 'grid', justifyItems: 'center', gap: 26 }}>
          <SeatPair them you={both} width="clamp(110px, 13vw, 180px)" />
          <p className="word" role="status">{both ? "You're in step" : 'Sam is 1 ahead'}</p>
        </div>
      </div>
    </section>
  );
}
