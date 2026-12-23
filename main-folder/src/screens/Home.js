import { useMemo, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { useHome } from '../data/api';
import { useLogging } from '../data/useLogging';
import { isNewDiary, nextOf, progress, rowState, sortUpNext, week } from '../lib/home';
import { inStep, sharedShows } from '../lib/pair';
import { candidates } from '../lib/tonight';
import { episodeLine } from '../lib/words';
import { Bone, Check, Empty, Failed, Loading, Poster, Segments, Stale, titleLink, To, useTitle } from '../house/parts';
import { News } from '../house/Together';
import Room from '../house/Room';
import Tonight, { Still } from '../house/Tonight';

/** One show on the go: open it, or tick what's next. */
export function UpRow({ item, onLog, saving }) {
  const { track } = item, next = nextOf(track), state = rowState(item), done = progress(track);
  const line = track.status === 'rewatching' ? 'Watching again' : next ? episodeLine(next) : 'All caught up';
  return (
    <li className="up">
      <To {...titleLink('tv', track.tvId, { title: track.tvTitle, poster: track.tvPosterImage })} grow className="art" aria-label={track.tvTitle}>
        <Still kind="tv" id={track.tvId} path={track.tvBackdropImage} poster={track.tvPosterImage} name={track.tvTitle} size="w300" />
      </To>
      <div>
        <To {...titleLink('tv', track.tvId, { title: track.tvTitle, poster: track.tvPosterImage })} tabIndex={-1}><b className="clip">{track.tvTitle}</b></To>
        <span className="m c clip" key={line}>{line}</span>
        {done !== null && <span className="prog"><i style={{ width: `${done * 100}%` }} /></span>}
      </div>
      {state.log && <Check on={saving} label={`Mark ${track.tvTitle}, ${episodeLine(next)} watched`} onClick={() => onLog(item)} />}
      {state.airs && <span className="m c">{state.airs}</span>}
    </li>
  );
}

/** Rows keep their place while you're looking, so ticking one never moves the next from under you. */
export function useSteady(items, key) {
  const order = useRef([]);
  const keys = items.map(key);
  if (order.current.length && keys.length) {
    order.current = [...keys.filter((k) => !order.current.includes(k)), ...order.current.filter((k) => keys.includes(k))];
  } else {
    order.current = keys;
  }
  return order.current.map((k) => items[keys.indexOf(k)]);
}

const saved = Number(localStorage.getItem('marquee-minutes')) || 60;

export default function Home() {
  useTitle('Home');
  const { data: feed, error, reload } = useHome();
  const { logShow, logFilm, saving, sheets, pair } = useLogging();
  const [params, setParams] = useSearchParams();
  const [minutes, setMinutes] = useState(saved);
  const both = params.get('with') === '1' && sharedShows(pair).length > 0;
  const upNext = useSteady(feed?.upNext || [], (i) => i.track.tvId);
  const all = useMemo(() => candidates(feed || {}).filter((c) => !both || (c.kind === 'tv' && inStep(pair, c.id, nextOf(c.item.track)))), [feed, both, pair]);
  const change = (m) => { setMinutes(m); localStorage.setItem('marquee-minutes', m); };

  if (!feed) return <div className="page wrap">{error ? <Failed retry={reload} /> : <Loading><HomeBones /></Loading>}</div>;
  if (isNewDiary(feed)) return <><Fresh />{sheets}</>;
  return (
    <div className="page wrap">
      <News />
      <div className="home">
        <section>
          <div className="between">
            <h1>What fits tonight?</h1>
            {sharedShows(pair).length > 0 && <Segments label="Who's watching" value={both} onChange={(b) => setParams(b ? { with: '1' } : {}, { replace: true })} options={[[false, 'Just me'], [true, `With ${pair.name}`]]} />}
          </div>
          {error && <Stale retry={reload} />}
          {all.length
            ? <Tonight all={all} minutes={minutes} onMinutes={change} both={both} onLog={(c) => (c.kind === 'tv' ? logShow(c.item, both || undefined) : logFilm(c.film))} />
            : <Empty title={both ? 'Nothing left in step tonight.' : 'Nothing ready to watch tonight.'} detail={both ? 'Once you\'re both on the same episode of something, it\'s here.' : 'Save something for a rainy night.'} to={both ? '/together' : '/search'} action={both ? 'Shows you share' : 'Find something'} />}
        </section>
        <section>
          <div className="between" style={{ margin: '9px 0 8px' }}>
            <h2 className="heading">Up next</h2>
            {upNext.length > 6 && <To to="/up-next" className="link num">All {upNext.length}</To>}
          </div>
          {upNext.length
            ? <ul>{upNext.slice(0, 6).map((item) => <UpRow key={item.track.tvId} item={item} saving={saving[`tv${item.track.tvId}`]} onLog={(i) => logShow(i)} />)}</ul>
            : <Empty title="Nothing on the go." detail={feed.pausedCount ? 'What you\'ve paused is waiting in your library.' : undefined} to="/search?type=shows" action="Find a show" />}
        </section>
      </div>
      <Week agenda={feed.thisWeek} />
      {sheets}
    </div>
  );
}

function Week({ agenda }) {
  return (
    <section className="gap" aria-labelledby="week">
      <h2 className="heading" id="week">This week</h2>
      <ol className="week">
        {week(agenda).map((day, i) => {
          const [first, ...rest] = day.shows;
          return (
            <li key={day.key} className={`day ${i ? '' : 'on'}`}>
              <span className="m c">{day.short}</span>
              <div className="n num">{day.number}</div>
              {first && <><Poster kind="tv" id={first.id} title={first.title} path={first.poster} /><b className="clip">{first.title}</b><span className="m s lines" style={{ '--n': 2 }}>{first.detail}</span></>}
              {rest.length > 0 && <span className="m s">and {rest.length === 1 ? rest[0].title : `${rest.length} more`}</span>}
              {!first && i === 0 && <p className="m c" style={{ marginTop: 12 }}>Nothing new. A good night for something you started.</p>}
            </li>
          );
        })}
      </ol>
    </section>
  );
}

/** The first evening: nothing logged, nothing saved. */
function Fresh() {
  return (
    <section className="hero stage">
      <Room />
      <div className="notice">
        <h1 style={{ fontSize: 'clamp(34px, 4vw, 46px)' }}>Your seats are waiting</h1>
        <p className="m" style={{ margin: '12px 0 22px' }}>Log something you&apos;ve seen, or start the show you&apos;re watching. What&apos;s next waits for you here.</p>
        <div className="stack">
          <To to="/search" className="pill">Find something you&apos;ve seen</To>
          <To to="/import" className="pill soft">Bring your TV Time diary</To>
        </div>
      </div>
    </section>
  );
}

function HomeBones() {
  return (
    <div className="home">
      <div><Bone w="60%" h={46} /><Bone h={56} r={99} style={{ margin: '34px 0 18px' }} /><Bone h={420} r={26} /></div>
      <div><Bone w={120} h={28} />{[0, 1, 2, 3, 4].map((i) => <Bone key={i} h={68} style={{ marginTop: 18 }} />)}</div>
    </div>
  );
}

const SORTS = [['recent', 'Recent'], ['nearly', 'Nearly done'], ['started', 'Just started']];
export function UpNext() {
  useTitle('Up next');
  const { data: feed, error, reload } = useHome();
  const { logShow, saving, sheets } = useLogging();
  const [sort, setSort] = useState(() => localStorage.getItem('marquee-upnext') || 'recent');
  const items = sortUpNext(useSteady(feed?.upNext || [], (i) => i.track.tvId), sort);
  return (
    <div className="page wrap">
      <div className="between" style={{ marginBottom: 20 }}>
        <h1>Up next</h1>
        {items.length > 1 && <Segments label="Order" value={sort} options={SORTS} onChange={(s) => { setSort(s); localStorage.setItem('marquee-upnext', s); }} />}
      </div>
      {feed && error && <Stale retry={reload} />}
      {!feed && (error ? <Failed retry={reload} /> : <Loading><div className="ups">{Array.from({ length: 8 }, (_, i) => <Bone key={i} h={68} style={{ margin: '11px 0' }} />)}</div></Loading>)}
      {feed && !items.length && <Empty title="Nothing on the go." to="/search?type=shows" action="Find a show" />}
      <ul className="ups">{items.map((item) => <UpRow key={item.track.tvId} item={item} saving={saving[`tv${item.track.tvId}`]} onLog={(i) => logShow(i)} />)}</ul>
      {sheets}
    </div>
  );
}
