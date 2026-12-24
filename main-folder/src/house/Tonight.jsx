import { useEffect, useRef, useState } from 'react';
import { peek, useData } from '../data/cache';
import { tmdb } from '../data/api';
import { NO_LIMIT, pick } from '../lib/tonight';
import { haveTime, spell } from '../lib/words';
import { Dial, SeatPair } from './Seats';
import { Check, Picture, titleLink, To } from './parts';

/** A title's wide picture. Asks for it when nobody told us, and falls back to its poster. */
export function Still({ kind, id, path, poster, name, size = 'w780', eager }) {
  const key = `art:${kind}${id}`;
  const { data } = useData(path || peek(key) ? null : key, () => tmdb(`${kind}/${id}`).then((d) => d.backdrop_path || ''), { keep: true, fresh: Infinity });
  return <Picture key={path || peek(key) || data || poster} className="fresh" path={path || peek(key) || data || poster} size={size} name={name} eager={eager} />;
}

/** Slide to the time you have; it says what fits. `both` logs it for two. */
export default function Tonight({ all, minutes, onMinutes, onLog, demo, both, them }) {
  const [done, setDone] = useState(null);
  const now = pick(minutes, all), { best, also, count, quickest } = done || now;
  const wait = useRef();
  useEffect(() => () => clearTimeout(wait.current), []);
  const link = (c) => (demo ? {} : titleLink(c.kind, c.id, { title: c.title, poster: c.poster, backdrop: c.backdrop || peek(`art:${c.kind}${c.id}`) }));
  const Card = demo ? 'div' : To;
  const log = () => {
    if (done) return;
    // Saved at once; the card stays a moment so you see it land.
    setDone(now);
    wait.current = setTimeout(() => setDone(null), 420);
    onLog(best);
  };
  return (
    <div>
      <div className="said">
        <b className="num">{haveTime(minutes)}</b>
        <span className="m num" role="status">{count ? `${count} ${count === 1 ? 'title fits' : 'titles fit'}${both ? ' you both' : ''}` : 'Nothing fits'}</span>
      </div>
      <Dial value={minutes} onChange={onMinutes} max={NO_LIMIT} label="Time you have" words={haveTime(minutes)} />
      {best ? (
        <div className="tonight">
          <div className="card">
            <Card {...link(best)} {...(!demo && { grow: true })} className="art" aria-label={demo ? undefined : best.title}>
              <span className="tag num">{best.minutes} min</span>
              <Still key={best.key} kind={best.kind} id={best.id} path={best.backdrop} poster={best.poster} name={best.title} size="w1280" eager />
            </Card>
            <div className="row" style={{ padding: '16px 18px 16px 22px', gap: 16 }}>
              <div className="grow">
                <b className="heading clip" style={{ lineHeight: 1.3 }}>{best.title}</b>
                <span className="m clip">{best.detail}</span>
              </div>
              {both
                ? <button type="button" className="pill" onClick={log} aria-label={`We watched ${best.title}`}><SeatPair you them={Boolean(done)} width={14} />We watched it</button>
                : <Check big on={Boolean(done)} label={`Mark ${best.title} watched`} onClick={log} />}
            </div>
          </div>
          <div className="also">
            {also.map((c) => (
              <Card key={c.key} {...link(c)} {...(!demo && { grow: true })}>
                <span className="art"><Still kind={c.kind} id={c.id} path={c.backdrop} poster={c.poster} name={c.title} size="w300" /></span>
                <b className="clip">{c.title}</b>
                <span className="m c num">{c.minutes} min</span>
              </Card>
            ))}
          </div>
        </div>
      ) : (
        <p style={{ marginTop: 22 }} className="m">
          Nothing that short. Your quickest is {quickest.title}, {spell(quickest.minutes)}.{' '}
          <button type="button" className="link" onClick={() => onMinutes(Math.min(NO_LIMIT, Math.max(30, Math.ceil(quickest.minutes / 5) * 5)))}>Make room for it</button>
        </p>
      )}
      {them}
    </div>
  );
}
