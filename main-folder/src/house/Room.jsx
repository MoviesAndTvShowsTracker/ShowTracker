import { useEffect, useRef } from 'react';
import { clamp } from '../lib/words';
import { block, prepare, runner, useRepaint } from './canvas';
import { still } from './motion';

/**
 * The room from the logo, as big as the window: curved rows of seats round a screen.
 * `lit` seats are taken, nearest the screen first. `around` is the block of words the rows go round.
 */
export default function Room({ lit = 0, around }) {
  const ref = useRef();
  const state = useRef({ seats: [], lit: 0, since: [], wave: -9e9 });
  const run = useRef();
  if (!run.current) run.current = runner((now) => draw(ref.current, state.current, now));

  useRepaint(ref, () => {
    lay(ref.current, around?.current, state.current);
    run.current.go();
  });

  useEffect(() => {
    const s = state.current, now = performance.now(), from = Math.min(lit, s.lit), to = Math.max(lit, s.lit), up = lit > s.lit;
    for (let i = from; i < to; i += 1) s.since[i] = still() ? -9e9 : now + (up ? i - from : to - 1 - i) * Math.min(14, 700 / (to - from));
    s.lit = lit;
    run.current.go();
  }, [lit]);

  // Once, as the doors open: the lights run back through the rows.
  useEffect(() => {
    const runs = run.current;
    const wait = setTimeout(() => { if (!still()) { state.current.wave = performance.now(); runs.go(); } }, 250);
    return () => { clearTimeout(wait); runs.stop(); };
  }, []);

  return <canvas ref={ref} aria-hidden="true" />;
}

function lay(canvas, box, state) {
  const w = canvas.clientWidth, h = canvas.clientHeight, phone = w <= 760, cx = w / 2, frame = canvas.getBoundingClientRect();
  let cy = h - 20, first = w * 0.24, seat = Math.max(26, w / 50), step = seat * 1.48;
  if (box && phone) {
    [seat, step, first] = [21, 31, 62];
    cy = box.getBoundingClientRect().top - frame.top - 6;
  } else if (box) {
    const words = document.createRange();
    words.selectNodeContents(box.querySelector('h1'));
    const line = words.getBoundingClientRect();
    first = Math.hypot(line.width / 2, cy - (line.top - frame.top)) + seat * 1.5;
  }
  const seats = [], spread = phone && box ? (62 * Math.PI) / 180 : Math.PI / 2;
  for (let row = 0; row < 40; row += 1) {
    const r = first + row * step, n = Math.round((r * spread * 2) / (seat * 1.32)), line = [];
    if (r - step > Math.hypot(cx, cy)) break;
    for (let k = 0; k < n; k += 1) {
      const a = -spread + (2 * spread * k) / (n - 1), x = cx + Math.sin(a) * r, y = cy - Math.cos(a) * r;
      if (x > -seat && x < w + seat && y > -seat) line.push({ x, y, a, row });
    }
    seats.push(...line.sort((p, q) => Math.abs(p.a) - Math.abs(q.a)));
  }
  Object.assign(state, { seats, size: seat });
}

function draw(canvas, { seats, size, lit, since, wave }, now) {
  if (!canvas) return false;
  const { pen } = prepare(canvas), look = getComputedStyle(canvas), off = look.getPropertyValue('--seatOff'), red = look.getPropertyValue('--seat'), tall = (size * 66) / 58;
  let busy = now - wave < 2600;
  seats.forEach((s, i) => {
    const want = i < lit, t = since[i] === undefined ? 9 : (now - since[i]) / 350;
    if (t < 1.3) busy = true;
    const e = clamp(t, 0, 1), ease = e * (2 - e), w = (now - wave - s.row * 70) / 500;
    let light = want ? ease : 1 - ease;
    if (w > 0 && w < 1) light = Math.max(light, Math.sin(w * Math.PI) * 0.85);
    const grow = want && t > 0 && t < 1.3 ? 1 + 0.22 * Math.exp(-4 * t) * Math.sin(t * 9) : 1;
    pen.save();
    pen.translate(s.x, s.y);
    pen.rotate(s.a);
    pen.scale(grow, grow);
    pen.fillStyle = off;
    block(pen, -size / 2, -tall / 2, size, tall, size * 0.448);
    if (light > 0.01) { pen.globalAlpha = light; pen.fillStyle = red; block(pen, -size / 2, -tall / 2, size, tall, size * 0.448); }
    pen.restore();
  });
  return busy;
}
