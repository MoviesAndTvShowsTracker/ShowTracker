import { useEffect, useMemo, useState } from 'react';
import { ChevronRight, Settings as Gear, Share as ShareIcon } from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import { useLibrary, usePair, useProfile, useStats } from '../data/api';
import { badges, nextBadge } from '../lib/badges';
import { colourKey, findColours } from '../lib/colour';
import { format } from '../lib/dates';
import { countIn, handOf, itemKey } from '../lib/library';
import { buildHouse, reading, houseLine } from '../lib/nights';
import { doorTitle, enough, filmsWaiting, headline, openingRange, otherYears, watchlistEnd } from '../lib/stats';
import { countWord, plural, time } from '../lib/words';
import { Bars, Marking } from '../house/charts';
import Hand from '../house/Hand';
import { Bone, Failed, Loading, Picture, Segments, Stale, titleLink, To, useTitle } from '../house/parts';
import SeatHouse from '../house/SeatHouse';
import { Dial, SeatPair } from '../house/Seats';
import { finding, sharedShows, standing } from '../lib/pair';
import { ORDERS } from '../lib/stats';
import Share from './Share';

export function Line({ to, title, detail, lead, ...rest }) {
  const Tag = to ? To : 'button';
  return <Tag {...(to ? { to } : { type: 'button' })} className="line" {...rest}>{lead}<span className="grow"><b className="b" style={{ display: 'block' }}>{title}</b>{detail && <span className="m c">{detail}</span>}</span><ChevronRight aria-hidden="true" /></Tag>;
}

export default function You() {
  useTitle('You');
  const { user } = useAuth(), { data: profile } = useProfile(user.id);
  const { data: stats, error, reload } = useStats(), { items, data: library } = useLibrary();
  const [colours, setColours] = useState({}), [sharing, setSharing] = useState(false);
  const chosen = useMemo(() => handOf(items), [items]);
  useEffect(() => { let here = true; findColours(chosen.map((i) => i.p), (found) => here && setColours(found)); return () => { here = false; }; }, [chosen]);
  // Once every colour is known, so the cards sort themselves once.
  const known = chosen.every((i) => colours[i.p] != null);
  const cards = useMemo(() => {
    const all = chosen.map((i) => ({ key: itemKey(i), kind: i.k, id: i.id, title: i.t, year: i.y, poster: i.p, colour: colours[i.p] }));
    return known ? all.sort((a, b) => colourKey(a.colour) - colourKey(b.colour)) : all;
  }, [chosen, colours, known]);

  const name = [profile?.firstName ?? user.firstName, profile?.lastName].filter(Boolean).join(' ');
  const since = stats?.house?.months?.start?.slice(0, 4), empty = library && !library.length;
  const words = headline(stats, empty), seen = countIn(items, 'watched') + countIn(items, 'watching') + countIn(items, 'paused');
  if (!stats && error) return <div className="page wrap"><Failed retry={reload} /><Line to="/settings" title="Settings" /></div>;
  return (
    <>
      <section className="stage youtop">
        <div className="wrap">
          <div className="between" style={{ marginBottom: 34 }}>
            <To to="/settings" className="who">
              <span className="face1" aria-hidden="true">{(name || user.email || 'M')[0].toUpperCase()}</span>
              <span><b className="section" style={{ display: 'block' }}>{name || 'Add your name'}</b>{since && <span className="m c">Watching since {since}</span>}</span>
            </To>
            <span className="row" style={{ gap: 8 }}>
              {cards.length >= 5 && <button type="button" className="round" aria-label="Share your favourites" onClick={() => setSharing(true)}><ShareIcon aria-hidden="true" /></button>}
              <To to="/settings" className="round" aria-label="Settings"><Gear aria-hidden="true" /></To>
            </span>
          </div>
          <div style={{ textAlign: 'center' }}>
            {stats || empty ? <><h1 style={{ fontSize: 'clamp(34px, 4.6vw, 60px)', margin: '0 auto', maxWidth: '14em' }}>{words.text}</h1><p className="m" style={{ marginTop: 12 }}>{empty ? 'Log a film or an episode and this page fills up.' : words.detail}</p></> : <Loading><Bone w="min(520px, 80%)" h={56} style={{ margin: '0 auto' }} /></Loading>}
            {stats && error && <Stale retry={reload} />}
          </div>
        </div>
        {cards.length >= 3 ? <Hand key={known ? 'sorted' : 'waiting'} cards={cards} start={Math.max(0, cards.findIndex((c) => c.key === itemKey(chosen[0])))} /> : (
          <div className="row" style={{ justifyContent: 'center', flexWrap: 'wrap', padding: '30px 20px 64px' }}>
            <To to="/search" className="pill">Find something to watch</To>
            {empty && <To to="/import" className="pill soft">Coming from another app?</To>}
            {!empty && library && <p className="m c" style={{ width: '100%', textAlign: 'center' }}>Press the heart on three things and they fan out here.</p>}
          </div>
        )}
      </section>
      {stats && <Door stats={stats} />}
      <div className="wrap" style={{ padding: '72px 0 120px' }}>
        {stats && enough(stats) && <div className="split" style={{ alignItems: 'start' }}><Months stats={stats} /><Marking items={items} /></div>}
        <Others then={stats?.house?.then} />
        <div className="split youmore">
          <div>
            {stats && <NextBadge stats={stats} />}
            <End items={items} />
          </div>
          <div>
            <With />
            <Line to="/diary?view=notes" title="Notes" detail="Everything you've written" />
            <Line to="/library?list=watched" title="Everything you've watched" detail={seen > 0 ? plural(seen, 'title') : undefined} />
            <Line to="/settings" title="Settings" detail="Look, account, import and export" />
          </div>
        </div>
      </div>
      {sharing && <Share of={{ kind: 'favourites', cards }} onClose={() => setSharing(false)} />}
    </>
  );
}

/** The year, as a house full of seats. */
function Door({ stats }) {
  const house = useMemo(() => buildHouse(stats.house), [stats]), title = doorTitle(stats), range = openingRange(stats);
  const [order, setOrder] = useState('calendar'), [touched, setTouched] = useState(-1);
  if (!house || !title) return null;
  const seat = reading(house, touched);
  return (
    <section className="band velvet" style={{ paddingBlock: 72 }}>
      <div className="wrap between" style={{ alignItems: 'end' }}>
        <div role="status"><h2 style={{ fontSize: 'clamp(32px, 4.6vw, 60px)' }}>{seat ? seat.big : title}</h2><p className="say num" style={{ marginTop: 10 }}>{seat ? seat.line : range === 'year' && order !== 'calendar' ? houseLine(house, range, order) : range === 'all' ? 'A seat for every month.' : 'One seat for every night. The brighter it is, the longer you stayed up.'}</p></div>
        <div className="row" style={{ flexWrap: 'wrap' }}>
          {range === 'year' && <Segments label="Arrange by" value={order} options={ORDERS} onChange={(o) => { setTouched(-1); setOrder(o); }} />}
          <To to="/you/stats" className="pill">All your stats</To>
        </div>
      </div>
      <div style={{ padding: '28px clamp(8px, 2vw, 28px) 0' }}><SeatHouse house={house} range={range} order={order} touched={touched} onTouch={setTouched} height={340} label="One seat for each night this year" /></div>
    </section>
  );
}

function Months({ stats }) {
  const house = useMemo(() => buildHouse(stats.house), [stats]), [picked, setPicked] = useState(null);
  const year = house?.months.filter((m) => m.year === house.year) || [], top = year.reduce((a, m, i) => (m.minutes > year[a].minutes ? i : a), 0);
  if (!year.length || !year[top].minutes) return null;
  const at = picked ?? top, name = (m) => format(new Date(m.year, m.month - 1, 1, 12), { month: 'long' });
  return (
    <section>
      <h2 className="heading" role="status">{picked === null ? `${name(year[top])} was the big one` : year[at].minutes ? `${time(year[at].minutes)} in ${name(year[at])}` : `Nothing in ${name(year[at])}`}</h2>
      <p className="m c" style={{ margin: '4px 0 22px' }}>Hours each month</p>
      <Bars label="Hours each month" picked={at} onPick={setPicked} bars={year.map((m) => ({ value: m.minutes, name: name(m)[0], label: `${name(m)}, ${time(m.minutes)}` }))} />
    </section>
  );
}

function Others({ then }) {
  const nights = otherYears(then);
  if (!nights.length) return null;
  return (
    <section className="gap">
      <h2 className="heading">Tonight, in other years</h2>
      <div className="others">{nights.map((t) => <To key={`${t.date}${t.id}`} {...titleLink(t.kind === 'film' || t.kind === 'movie' ? 'movie' : 'tv', t.id, { title: t.title, poster: t.poster })} grow><span className="pic"><Picture path={t.poster} size="w185" /></span><span><b className="b" style={{ display: 'block' }}>{t.title}</b><span className="m c">{t.line}</span></span></To>)}</div>
    </section>
  );
}

function NextBadge({ stats }) {
  const all = badges(stats), next = nextBadge(all), earned = all.filter((b) => b.earned);
  return (
    <To to="/you/badges" className="two" style={{ display: 'flex', alignItems: 'center', gap: 18 }}>
      {next && <span className="mark num" style={{ '--f': next.progress, margin: 0, flex: 'none' }}>{next.mark}</span>}
      <span className="grow"><b className="heading" style={{ display: 'block' }}>{next?.away || (earned.length === all.length ? 'Every badge earned' : 'Your first badge is one log away')}</b><span className="m c num">{earned.length ? `${earned.length} of ${all.length} earned` : 'See what there is'}</span></span>
      <ChevronRight className="chev" aria-hidden="true" />
    </To>
  );
}

/** The night your watchlist runs out. */
function End({ items }) {
  const films = filmsWaiting(items).length, [pace, setPace] = useState(() => Number(localStorage.getItem('marquee-pace')) || 2);
  if (films < 3) return null;
  const { title, line } = watchlistEnd(films, pace);
  return (
    <section className="two">
      <h2 className="heading" role="status">{title}</h2>
      <p className="m c" style={{ margin: '4px 0 14px' }}>{line}</p>
      <Dial value={pace} min={1} max={7} step={1} label="Films a week" words={`${countWord(pace)} a week`} onChange={(n) => { setPace(n); localStorage.setItem('marquee-pace', n); }} />
    </section>
  );
}

function With() {
  const { data: pair } = usePair();
  if (!pair) return null;
  const shared = sharedShows(pair), step = shared.filter((s) => standing(s).is === 'step').length, asking = pair.status === 'on' ? pair.shows.filter((s) => s.sharing === 'them') : [];
  const [title, detail] = pair.status === 'on'
    ? [`Watching with ${pair.name}`, asking.length ? (asking.length === 1 ? `Wants to share ${asking[0].title}` : `Wants to share ${asking.length} more shows`) : !shared.length ? 'No shows yet' : shared.length === 1 ? finding(standing(shared[0]), pair.name) : `${plural(shared.length, 'show')} together${step ? `, in step on ${step}` : ''}`]
    : pair.status === 'waiting' ? ['Waiting for a yes', 'Your invite is open for a day'] : ['Watch with someone', 'Stay on the same episode'];
  return <Line to="/together" title={title} detail={detail} lead={<SeatPair you them={pair.status === 'on'} width={20} />} />;
}
