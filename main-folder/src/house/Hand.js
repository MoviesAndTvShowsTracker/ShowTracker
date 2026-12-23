import { useEffect, useMemo, useRef, useState } from 'react';
import { rgb } from '../lib/colour';
import { clamp } from '../lib/words';
import { prepare, runner, useRepaint } from './canvas';
import { arrows, still, track, useGo } from './motion';
import { Picture, titleLink } from './parts';

/**
 * Your favourites, held like cards and sorted by colour. Drag or throw them; the ribbon below is all of them at once.
 * `cards` are { key, kind, id, title, year, poster, colour }.
 */
export default function Hand({ cards, start = 0 }) {
  const box = useRef(), ribbon = useRef(), go = useGo();
  const [front, setFront] = useState(start);
  const move = useRef({ at: Math.max(0, start - 6), speed: 0, aim: start, held: false, last: 0 });

  const run = useMemo(() => runner((now) => {
    const m = move.current, dt = Math.min(0.032, (now - m.last) / 1000 || 0.016), els = box.current?.children;
    m.last = now;
    if (!els) return false;
    if (!m.held) {
      m.speed += ((m.aim - m.at) * 110 - m.speed * 19) * dt;
      m.at += m.speed * dt;
    }
    const busy = m.held || Math.abs(m.aim - m.at) > 0.002 || Math.abs(m.speed) > 0.01;
    if (still() || !busy) { if (!m.held) { m.at = m.aim; m.speed = 0; } }
    const wide = window.innerWidth > 760, most = wide ? 5.4 : 3.4;
    [...els].forEach((el, i) => {
      const a = i - m.at, lift = Math.max(0, 1 - Math.abs(a));
      el.style.visibility = Math.abs(a) < most ? '' : 'hidden';
      el.style.opacity = clamp((most - Math.abs(a)) * 2, 0, 1);
      el.style.zIndex = 50 - Math.round(Math.abs(a));
      el.style.transform = `rotate(${a * (wide ? 8.2 : 15.5)}deg) translateY(${-14 * lift}px) scale(${1 + 0.09 * lift - 0.02 * Math.abs(a)})`;
    });
    setFront(Math.round(clamp(m.at, 0, els.length - 1)));
    paint(ribbon.current, m);
    return busy && !still();
  }), []);

  const list = useRef();
  list.current = cards;
  function paint(canvas, m) {
    if (!canvas) return;
    const { pen, w, h } = prepare(canvas), all = list.current, each = w / all.length;
    all.forEach((c, i) => {
      const a = i - m.at, tall = h * (0.5 + 0.46 * Math.exp((-a * a) / (m.held ? 5 : 2.4)));
      pen.fillStyle = c.colour == null ? '#8a6a6f' : rgb(c.colour);
      pen.fillRect(i * each, h - tall, each + 0.6, tall);
    });
  }
  useRepaint(ribbon, () => run.go());
  // The colours arrive a little later, and the cards sort themselves round the one in front.
  useEffect(() => { move.current.aim = start; run.go(); }, [cards, start, run]);
  useEffect(() => () => run.stop(), [run]);

  const aim = (i) => { move.current.aim = clamp(i, 0, cards.length - 1); run.go(); };
  const open = (i) => { const c = cards[i], { to, state } = titleLink(c.kind, c.id, { title: c.title, poster: c.poster }); go(to, { state, from: box.current.children[i].querySelector('img') }); };
  const drag = useRef(null);
  const down = (e) => { if (!e.button) drag.current = { x: e.clientX, at: move.current.at, t: e.timeStamp, last: e.clientX, speed: 0, moved: false }; };
  const slide = (e) => {
    const g = drag.current, m = move.current;
    if (!g) return;
    if (!g.moved && Math.abs(e.clientX - g.x) > 6) { g.moved = true; m.held = true; box.current.setPointerCapture(e.pointerId); run.go(); }
    if (!g.moved) return;
    m.at = clamp(g.at - (e.clientX - g.x) / 104, -0.4, cards.length - 0.6);
    const dt = e.timeStamp - g.t;
    if (dt > 0) g.speed = 0.7 * ((-(e.clientX - g.last) / 104 / dt) * 1000) + 0.3 * g.speed;
    g.last = e.clientX;
    g.t = e.timeStamp;
  };
  const up = () => {
    const g = drag.current, m = move.current;
    if (g?.moved) { m.held = false; m.speed = g.speed; aim(Math.round(m.at + g.speed * 0.18)); setTimeout(() => { drag.current = null; }, 0); } else drag.current = null;
  };
  const card = cards[Math.min(front, cards.length - 1)];
  return (
    <>
      <div ref={box} className="hand" onDragStart={(e) => e.preventDefault()} onPointerDown={down} onPointerMove={slide} onPointerUp={up} onPointerCancel={up}>
        {cards.map((c, i) => (
          <a
            key={c.key} href={titleLink(c.kind, c.id).to} draggable="false" tabIndex={i === front ? 0 : -1} aria-hidden={i !== front} aria-label={c.title}
            onClick={(e) => {
              if (e.metaKey || e.ctrlKey) return;
              e.preventDefault();
              if (drag.current?.moved) return;
              if (i === front) open(i); else aim(i);
            }}
          >
            <span className="poster"><Picture path={c.poster} size="w500" name={c.title} eager={Math.abs(i - start) < 6} /></span>
          </a>
        ))}
      </div>
      <div style={{ textAlign: 'center', padding: '6px 20px 18px', position: 'relative', zIndex: 1 }}><b className="section" style={{ display: 'block' }}>{card.title}</b><span className="m c">{card.year || ''}{card.year ? ', ' : ''}{card.kind === 'tv' ? 'show' : 'film'}</span></div>
      <canvas
        ref={ribbon} className="ribbon" role="slider" tabIndex={0} aria-label="Your favourites by colour" aria-valuemin={1} aria-valuemax={cards.length} aria-valuenow={front + 1} aria-valuetext={card.title}
        onKeyDown={arrows((way) => aim(Math.round(move.current.aim) + way))} {...track((v) => aim(Math.min(cards.length - 1, Math.floor(v * cards.length))))}
      />
    </>
  );
}
