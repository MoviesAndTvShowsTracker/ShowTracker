import { useEffect, useRef, useState } from 'react';
import { level, nearestSeat, reading, seatAt, seatPlan } from '../lib/nights';
import { block, prepare, runner, useRepaint } from './canvas';
import { arrows, spring, still } from './motion';

const RAMP = ['#9c3049', '#c23a45', '#ff5c43', '#ff9a80', '#ffd9cb'];

/** A seat for every night. Ask something else and the same seats walk to their new places. Sits on velvet. */
export default function SeatHouse({ house, range = 'year', order = 'calendar', touched = -1, onTouch, height = 420, label }) {
  const ref = useRef();
  const now = useRef({ from: null, to: null, start: -9 });
  const [hand, setHand] = useState(false);
  const latest = useRef();
  latest.current = { house, range, order, touched };
  const run = useRef();
  if (!run.current) run.current = runner((t) => draw(ref.current, now.current, latest.current, t));

  const plan = () => seatPlan(house, range, order, ref.current.clientWidth, height);
  useRepaint(ref, () => {
    const to = plan();
    now.current = { from: to.frames, to, start: -9 };
    run.current.go();
  });
  useEffect(() => {
    const s = now.current, to = plan(), t = performance.now() / 1000;
    const from = s.to && s.to.frames.length === to.frames.length && !still() ? to.frames.map((_, i) => between(s, i, t)) : to.frames;
    now.current = { from, to, start: from === to.frames ? -9 : t };
    run.current.go();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [house, range, order, height]);
  useEffect(() => { run.current.go(); }, [touched]);
  useEffect(() => () => run.current.stop(), []);

  const at = (e) => {
    const box = ref.current.getBoundingClientRect(), i = nearestSeat(house, now.current.to.frames, e.clientX - box.left, e.clientY - box.top);
    if (i !== touched && (i >= 0 || e.pointerType === 'mouse')) onTouch(i);
  };
  const step = (way) => {
    const { frames } = now.current.to, lit = frames.map((f, i) => i).filter((i) => frames[i].a && seatAt(house, i)?.minutes > 0);
    if (range !== 'all' && order !== 'calendar') lit.sort((a, b) => frames[a].x - frames[b].x || frames[b].y - frames[a].y);
    const here = lit.indexOf(touched);
    if (lit.length) onTouch(lit[here < 0 ? (way > 0 ? 0 : lit.length - 1) : Math.min(lit.length - 1, Math.max(0, here + way))]);
  };
  const seat = reading(house, touched);
  const active = onTouch && {
    role: 'slider', tabIndex: 0, 'aria-valuenow': Math.max(0, touched), 'aria-valuemin': 0, 'aria-valuemax': house.nights.length + house.months.length,
    'aria-valuetext': seat ? `${seat.big}, ${seat.line}` : 'Arrow keys read each seat', onKeyDown: arrows(step),
    onPointerDown: (e) => { setHand(true); at(e); }, onPointerMove: (e) => { if (e.pointerType === 'mouse' || hand) at(e); }, onPointerUp: () => setHand(false), onPointerCancel: () => setHand(false),
    onPointerLeave: (e) => { if (e.pointerType === 'mouse') onTouch(-1); }, onBlur: () => onTouch(-1),
  };
  return <canvas ref={ref} className="seats" style={{ height }} role="img" aria-label={label} {...active} />;
}

function between({ from, to, start }, i, t) {
  const a = from[i], b = to.frames[i], p = spring(t - start - ((i * 7919) % 100) / 700, 0.5, 0.78);
  if (a === b) return b;
  const mix = (k) => a[k] + (b[k] - a[k]) * p;
  return { x: mix('x'), y: mix('y'), w: Math.max(1, mix('w')), h: Math.max(1, mix('h')), a: Math.min(1, Math.max(0, mix('a'))) };
}

function draw(canvas, state, { house, range, touched }, ms) {
  if (!canvas || !state.to) return false;
  const { pen } = prepare(canvas), t = ms / 1000, busy = t - state.start < 1.6, days = house.nights.length;
  const best = range === 'week' || range === 'month' ? Math.max(1, ...house.nights.filter((n, i) => state.to.frames[i].a).map((n) => Math.min(n.minutes, 1080))) : house.top;
  state.to.frames.forEach((_, i) => {
    const f = busy ? between(state, i, t) : state.to.frames[i];
    if (f.a < 0.01) return;
    const seat = seatAt(house, i), lit = level(seat.minutes, i < days ? best : house.topMonth);
    pen.globalAlpha = seat.future ? f.a * 0.45 : f.a;
    pen.fillStyle = i === touched ? '#fff' : lit === null ? '#7d2341' : RAMP[lit];
    const r = Math.min(f.w * 0.42, f.h * 0.42);
    block(pen, f.x - f.w / 2, f.y - f.h / 2, f.w, f.h, [r, r, r * 0.6, r * 0.6]);
  });
  pen.globalAlpha = busy ? Math.min(1, (t - state.start) * 2) : 1;
  pen.fillStyle = '#f3c3b8';
  pen.font = '600 13px Figtree, sans-serif';
  pen.textAlign = 'center';
  pen.textBaseline = 'middle';
  state.to.labels.forEach((l) => pen.fillText(l.text, l.x, l.y));
  pen.globalAlpha = 1;
  return busy;
}
