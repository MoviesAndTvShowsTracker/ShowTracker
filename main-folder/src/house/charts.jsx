import { useState } from 'react';
import { backToBack, marking, raceWords, tasteBands, tasteTitle, theRoom, walkSeats } from '../lib/stats';
import { clamp, plural } from '../lib/words';
import { arrows, track } from './motion';
import { Chip, Picture, titleLink, To } from './parts';
import { Seats } from './Seats';

/** Bars you can press or slide along. `bars` are { name, value, label }. */
export function Bars({ bars, picked, onPick, label }) {
  const most = Math.max(1, ...bars.map((b) => b.value));
  return (
    <div className="bars" role="group" aria-label={label} {...track((v) => onPick(Math.min(bars.length - 1, Math.floor(v * bars.length))))}>
      {bars.map((b, i) => <button key={i} type="button" aria-pressed={i === picked} aria-label={b.label} onClick={() => onPick(i)}><i style={{ height: Math.max(6, (b.value / most) * 190) }} />{b.name}</button>)}
    </div>
  );
}

/** How you mark, half a seat at a time. */
export function Marking({ items }) {
  const [picked, setPicked] = useState(null), mark = marking(items);
  if (!mark) return null;
  const top = mark.counts.indexOf(Math.max(...mark.counts)), at = picked ?? top;
  return (
    <section>
      <h2 className="heading">{mark.title}</h2>
      <p className="m c num" style={{ margin: '4px 0 22px' }} role="status">{picked === null ? <><Seats rating={Math.round(mark.average * 2) / 2} size={14} />&nbsp; {mark.average} on average</> : <><Seats rating={(at + 1) / 2} size={14} />&nbsp; {plural(mark.counts[at], 'title')}</>}</p>
      <Bars label="Your ratings" picked={at} onPick={setPicked} bars={mark.counts.map((n, i) => ({ value: n, name: i % 2 ? (i + 1) / 2 : '\u00a0', label: `${(i + 1) / 2} out of 5, ${plural(n, 'title')}` }))} />
    </section>
  );
}

const line = (values, days, most) => values.map((v, i) => `${i ? 'L' : 'M'}${((i / (days - 1)) * 1000).toFixed(1)} ${(250 - (v / most) * 240).toFixed(1)}`).join('');
/** Hours so far, this year against last. */
export function Race({ race }) {
  const [at, setAt] = useState(null), days = Math.max(race.last.length, race.mine.length), day = Math.min(at ?? race.today, race.today), words = raceWords(race, day);
  const x = `${(day / (days - 1)) * 100}%`, y = (v) => `${100 - (((v / race.most) * 240) / 260) * 100 - (10 / 260) * 100}%`;
  return (
    <section>
      <h2 className="heading">{words.title}</h2>
      <p className="m c num" role="status" style={{ margin: '4px 0 18px', minHeight: 44 }}>{words.line}</p>
      <div
        className="chart" style={{ position: 'relative', height: 230 }} role="slider" tabIndex={0} aria-label="Hours so far, this year and last" aria-valuemin={0} aria-valuemax={race.today} aria-valuenow={day} aria-valuetext={`${words.title}. ${words.line}`}
        onKeyDown={arrows((way) => setAt(clamp(day + way * 7, 0, race.today)))} {...track((v) => setAt(clamp(Math.round(v * (days - 1)), 0, race.today)), () => setAt(null))}
      >
        <svg viewBox="0 0 1000 260" preserveAspectRatio="none" style={{ width: '100%', height: '100%', overflow: 'visible' }} aria-hidden="true">
          <path d={line(race.last, days, race.most)} fill="none" stroke="var(--muted)" strokeOpacity=".5" strokeWidth="4" strokeLinecap="round" strokeLinejoin="round" vectorEffect="non-scaling-stroke" />
          <path d={line(race.mine, days, race.most)} fill="none" stroke="var(--seat)" strokeWidth="5" strokeLinecap="round" strokeLinejoin="round" vectorEffect="non-scaling-stroke" />
        </svg>
        <i className="st" style={{ '--f': 1, position: 'absolute', width: 18, left: x, top: y(race.mine[day]), translate: '-50% -50%', boxShadow: '0 0 0 4px var(--ground)' }} />
      </div>
      <p className="m s row" style={{ marginTop: 12 }}><i style={{ width: 18, height: 4, borderRadius: 9, background: 'var(--seat)' }} />{race.year}<i style={{ width: 18, height: 4, borderRadius: 9, background: 'var(--muted)', opacity: 0.5 }} />{race.year - 1}</p>
    </section>
  );
}

/** Everything you rated, seated by how far you are from everyone else. */
export function Room({ items, everyone }) {
  const room = theRoom(items, everyone), [picked, setPicked] = useState(null);
  if (!room) return null;
  const at = picked ?? room.boldest, seat = room.seats[Math.min(at, room.seats.length - 1)], size = Math.min(30, 220 / room.deepest);
  const order = room.seats.map((s, i) => i).sort((a, b) => room.seats[a].column - room.seats[b].column || room.seats[a].row - room.seats[b].row);
  const near = (e, v, box) => {
    const x = v * 15 - 7.5, y = (box.bottom - e.clientY) / size;
    setPicked(room.seats.reduce((best, s, i) => (Math.hypot(s.column - x, (s.row + 0.5 - y) * 0.6) < Math.hypot(room.seats[best].column - x, (room.seats[best].row + 0.5 - y) * 0.6) ? i : best), 0));
  };
  return (
    <section>
      <h2 className="heading">{room.title}</h2>
      <p className="m c" style={{ margin: '4px 0 18px' }}>{room.line}</p>
      <div
        className="chart" style={{ position: 'relative', height: size * room.deepest + 6 }} role="slider" tabIndex={0} aria-label="Your ratings, from liked less than everyone to liked more" aria-valuemin={0} aria-valuemax={room.seats.length - 1} aria-valuenow={at}
        aria-valuetext={`${seat.item.t}. You gave it ${seat.mine}. Everyone gives it ${seat.theirs.toFixed(1)}`} onKeyDown={arrows((way) => setPicked(order[clamp(order.indexOf(at) + way, 0, order.length - 1)]))} {...track((v, e, box) => near(e, v, box))}
      >
        {room.seats.map((s, i) => <i key={`${s.item.k}${s.item.id}`} className="st" style={{ '--f': i === at ? 1 : 0, position: 'absolute', height: size - 3, left: `${((s.column + 7.5) / 15) * 100}%`, bottom: s.row * size, translate: '-50% 0', scale: i === at ? '1.16' : undefined, transition: 'scale .18s var(--press)' }} />)}
      </div>
      <div className="between m s" style={{ borderTop: '1px solid var(--line)', paddingTop: 8, marginTop: 6 }}><span>You liked it less</span><span>You liked it more</span></div>
      <To {...titleLink(seat.item.k, seat.item.id, { title: seat.item.t, poster: seat.item.p })} grow className="row" style={{ marginTop: 14, gap: 14 }}>
        <span className="poster" style={{ width: 44, borderRadius: 7, flex: 'none' }}><Picture path={seat.item.p} size="w185" /></span>
        <span><b className="b" style={{ display: 'block' }}>{seat.item.t}</b><span className="m c num">You gave it {seat.mine}. Everyone gives it {seat.theirs.toFixed(1)}.</span></span>
      </To>
    </section>
  );
}

/** What each year was made of. Pick a genre to follow it through. */
export function Taste({ taste }) {
  const [genre, setGenre] = useState(taste.genres[0]), bands = tasteBands(taste, 220), n = taste.years.length;
  const x = (i) => (i / (n - 1)) * 1000;
  const curve = (points, side) => points.map((p, i) => { if (!i) return `${x(0)} ${p[side]}`; const mid = (x(i - 1) + x(i)) / 2; return `C${mid} ${points[i - 1][side]} ${mid} ${p[side]} ${x(i)} ${p[side]}`; }).join(' ');
  const shape = (points) => { const back = [...points].reverse(), m = n - 1; return `M${curve(points, 0)} L${x(m)} ${back[0][1]} ${back.slice(1).map((p, k) => { const from = m - k, mid = (x(from) + x(from - 1)) / 2; return `C${mid} ${back[k][1]} ${mid} ${p[1]} ${x(from - 1)} ${p[1]}`; }).join(' ')}Z`; };
  return (
    <section>
      <h2 className="heading" role="status">{tasteTitle(taste, genre)}</h2>
      <svg viewBox="0 0 1000 220" preserveAspectRatio="none" style={{ width: '100%', height: 220, margin: '18px 0 6px' }} role="img" aria-label="Genres over the years">
        {bands.map((points, i) => <path key={taste.genres[i]} d={shape(points)} fill={taste.genres[i] === genre ? 'var(--seat)' : 'var(--seatOff)'} stroke="var(--ground)" strokeWidth="2" vectorEffect="non-scaling-stroke" style={{ transition: 'fill .2s', cursor: 'pointer' }} onClick={() => setGenre(taste.genres[i])} />)}
      </svg>
      <div className="between m s num" style={{ marginBottom: 14, flexWrap: 'nowrap' }}>{taste.years.filter((_, i) => n <= 8 || i % Math.ceil(n / 8) === 0).map((y) => <span key={y.year}>{y.year}</span>)}</div>
      <div className="chips">{taste.genres.slice(0, 8).map((g) => <Chip key={g} on={g === genre} onClick={() => setGenre(g)}>{g}</Chip>)}</div>
    </section>
  );
}

/** Shows you stopped, and the seat you left from. */
export function WalkOuts({ walk }) {
  return (
    <section>
      <h2 className="heading">{walk.title}</h2>
      <p className="m c" style={{ margin: '4px 0 12px' }}>Shows you walked out of, and where.</p>
      {walk.shows.map((s) => {
        const [lit, all] = walkSeats(s.n, s.of);
        return (
          <To key={s.id} {...titleLink('tv', s.id, { title: s.t, poster: s.p })} className="walk" aria-label={`${s.t}. You left after ${s.n} of ${s.of} episodes`}>
            <span className="pic"><Picture path={s.p} size="w92" /></span>
            <span><b className="c b clip">{s.t}</b><span className="row24">{Array.from({ length: all }, (_, i) => <i key={i} className={i < lit ? 'y' : ''} />)}</span></span>
          </To>
        );
      })}
    </section>
  );
}

export function BackToBack({ minutes }) {
  const all = backToBack(minutes);
  return all && <section><h2 style={{ fontSize: 'clamp(34px, 4.6vw, 60px)' }}>{all.big}</h2><p className="m" style={{ marginTop: 10, maxWidth: '34em' }}>{all.line}</p></section>;
}

export function Genres({ genres }) {
  const most = Math.max(...genres.map((g) => g.pct));
  return <ul className="stack">{genres.map((g) => <li key={g.name}><span className="between"><b className="b">{g.name}</b><span className="m c num">{g.pct}%</span></span><span className="prog" style={{ height: 12 }}><i style={{ width: `${(g.pct / most) * 100}%` }} /></span></li>)}</ul>;
}
