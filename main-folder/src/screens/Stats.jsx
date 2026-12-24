import { useEffect, useMemo, useState } from 'react';
import { Share as ShareIcon } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import { useLibrary, useStats } from '../data/api';
import { badges, nextBadge, takeNew } from '../lib/badges';
import { buildHouse, houseLine, reading } from '../lib/nights';
import { enough, openingRange, ORDERS, pageFor, RANGES, tasteYears, walkOuts, yearRace } from '../lib/stats';
import { plural } from '../lib/words';
import { BackToBack, Genres, Marking, Race, Room, Taste, WalkOuts } from '../house/charts';
import { Bone, CloseButton, Empty, Failed, Loading, Poster, Segments, Sheet, Stale, useTitle } from '../house/parts';
import { usePhone } from '../house/motion';
import SeatHouse from '../house/SeatHouse';
import Share from './Share';
import { Back } from './Show';

export default function Stats() {
  useTitle('Stats');
  const { data: stats, error, reload } = useStats();
  if (!stats) return <div className="page wrap"><Back to="/you" />{error ? <Failed retry={reload} /> : <Loading><Bone h={420} r={26} /></Loading>}</div>;
  if (!enough(stats)) return <div className="page wrap"><Back to="/you" /><h1 style={{ marginBottom: 16 }}>Stats</h1><Empty title="Log three things and this fills up." to="/search" action="Find something you've seen" /></div>;
  return <Page stats={stats} stale={error && reload} />;
}

function Page({ stats, stale }) {
  const { items } = useLibrary(), phone = usePhone();
  const [range, setRange] = useState(() => openingRange(stats)), [order, setOrder] = useState('calendar'), [touched, setTouched] = useState(-1), [sharing, setSharing] = useState(false);
  const house = useMemo(() => buildHouse(stats.house), [stats]), race = useMemo(() => yearRace(stats.house), [stats]);
  const page = pageFor(stats, range), seat = house && reading(house, touched), sorts = range === 'year' || range === 'month';
  const taste = tasteYears(stats.house?.genres), walk = walkOuts(items);
  const change = (fn) => (v) => { setTouched(-1); fn(v); };
  return (
    <>
      <section className="velvet statstop">
        <Back to="/you" />
        <div className="wrap">
          <div className="between">
            <h1 className="hidden">Stats</h1>
            <Segments label="How far back" value={range} options={RANGES} onChange={change(setRange)} />
            <button type="button" className="round" aria-label="Share your stats" onClick={() => setSharing(true)}><ShareIcon aria-hidden="true" /></button>
          </div>
          {stale && <Stale retry={stale} />}
          <div role="status" style={{ minHeight: 132, marginTop: 34 }}>
            <p className="num" style={{ fontSize: 'clamp(46px, 7vw, 92px)', fontWeight: 800, letterSpacing: '-.05em', lineHeight: 1 }}>{seat ? seat.big : page.big}</p>
            <p className="m" style={{ fontSize: 19, marginTop: 10, maxWidth: '36em' }}>{seat ? seat.line : house ? houseLine(house, range, order) : ''}</p>
          </div>
        </div>
        {house && <div style={{ padding: '18px clamp(8px, 2vw, 28px) 0' }}><SeatHouse house={house} range={range} order={sorts ? order : 'calendar'} touched={touched} onTouch={setTouched} height={phone || range === 'all' || (sorts && order !== 'calendar') ? 420 : 360} label={range === 'all' ? 'A seat for every month' : 'A seat for every night'} /></div>}
        <div className="wrap" style={{ minHeight: 76, paddingTop: 18, visibility: sorts ? undefined : 'hidden' }}><Segments label="Arrange by" value={order} options={ORDERS} onChange={change(setOrder)} /></div>
      </section>
      <div className="wrap stories">
        {page.shows.length > 0 && (
          <section className="full"><h2 className="heading" style={{ marginBottom: 14 }}>Most watched</h2>
            <div className="few six">{page.shows.map((s) => <div key={s.tvId}><Poster kind="tv" id={s.tvId} title={s.tvTitle} path={s.tvPosterImage} /><b className="c b clip" style={{ marginTop: 7 }}>{s.tvTitle}</b><span className="m c num">{plural(s.plays, 'episode')}</span></div>)}</div>
          </section>
        )}
        {page.genres.length > 0 && <section><h2 className="heading" style={{ marginBottom: 14 }}>What you watch</h2><Genres genres={page.genres} /></section>}
        <Marking items={items} />
        {race && <Race race={race} />}
        <Room items={items} everyone={stats.house?.everyone} />
        {taste && <Taste taste={taste} />}
        {walk && <WalkOuts walk={walk} />}
        <BackToBack minutes={stats.overview?.totalMins} />
      </div>
      {sharing && <Share of={{ kind: 'stats', house, page, order: sorts ? order : 'calendar', range }} onClose={() => setSharing(false)} />}
    </>
  );
}

export function Badges() {
  useTitle('Badges');
  const { user } = useAuth(), { data: stats, error, reload } = useStats(), all = useMemo(() => badges(stats), [stats]);
  const [open, setOpen] = useState(null), [fresh, setFresh] = useState(new Set());
  useEffect(() => { if (stats) setFresh((now) => new Set([...now, ...takeNew(badges(stats), user.id)])); }, [stats, user.id]);
  const next = nextBadge(all), earned = all.filter((b) => b.earned).length;
  return (
    <div className="page wrap">
      <Back to="/you" />
      <h1>{next?.away || (earned === all.length && stats ? 'Every badge earned' : 'Badges')}</h1>
      {stats && <p className="m num" style={{ margin: '12px 0 28px' }}>{earned} of {all.length} earned</p>}
      {!stats && (error ? <Failed retry={reload} /> : <Loading><Bone h={200} r={26} style={{ marginTop: 24 }} /></Loading>)}
      {stats && (
        <ul className="badges">{all.map((b) => (
          <li key={b.id}><button type="button" className="badge" style={{ width: '100%' }} onClick={() => setOpen(b)}><span className={`mark num ${b.earned ? 'on' : ''} ${fresh.has(b.id) ? 'new' : ''}`} style={{ '--f': b.earned ? 1 : b.progress }}>{b.mark}</span><b className="c b">{b.title}</b><span className="m s">{b.detail}</span></button></li>
        ))}</ul>
      )}
      {open && (
        <Sheet label={open.title} onClose={() => setOpen(null)}>
          <div style={{ display: 'flex', justifyContent: 'flex-end' }}><CloseButton /></div>
          <div className="badge"><span className={`mark num ${open.earned ? 'on' : ''}`} style={{ '--f': open.earned ? 1 : open.progress, width: 120, fontSize: 32 }}>{open.mark}</span><h2 className="heading">{open.title}</h2><p className="m">{open.detail}. {open.earned ? 'Earned.' : open.soFar}</p></div>
        </Sheet>
      )}
    </div>
  );
}
