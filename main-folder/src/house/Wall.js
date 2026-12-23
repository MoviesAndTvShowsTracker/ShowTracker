import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Poster } from './parts';

const GAP = 8;

/**
 * Posters edge to edge. Change the order or the size and each one glides to its new place.
 * Only the rows near the window are on the page, so a few thousand is fine. `whole` draws them all.
 */
export default function Wall({ items, cols, whole, inert }) {
  const ref = useRef();
  const [width, setWidth] = useState(0);
  const [rows, setRows] = useState([0, 12]);
  const [ready, setReady] = useState(false);
  const w = (width - GAP * (cols - 1)) / cols, tall = w * 1.5 + GAP;

  useLayoutEffect(() => {
    const size = new ResizeObserver(() => setWidth(ref.current.clientWidth));
    setWidth(ref.current.clientWidth);
    size.observe(ref.current);
    return () => size.disconnect();
  }, []);

  useLayoutEffect(() => {
    if (whole || !width) return undefined;
    const look = () => {
      const top = -ref.current.getBoundingClientRect().top, screen = window.innerHeight;
      // In steps, so a scroll doesn't redraw for every pixel.
      const from = Math.max(0, Math.floor((top - screen) / tall / 2) * 2), to = Math.ceil((top + screen * 2) / tall / 2) * 2;
      setRows((r) => (r[0] === from && r[1] === to ? r : [from, to]));
    };
    look();
    window.addEventListener('scroll', look, { passive: true });
    window.addEventListener('resize', look);
    return () => { window.removeEventListener('scroll', look); window.removeEventListener('resize', look); };
  }, [whole, width, tall, items.length]);

  // Nothing glides in on arrival.
  useEffect(() => {
    if (!width) return undefined;
    const wait = setTimeout(() => setReady(true), 60);
    return () => clearTimeout(wait);
  }, [width]);

  const from = whole ? 0 : rows[0] * cols, shown = width ? items.slice(from, whole ? undefined : rows[1] * cols) : [];
  return (
    <div ref={ref} className="wall" style={{ height: Math.ceil(items.length / cols) * tall || 0, '--r': `${w < 70 ? 6 : w < 150 ? 10 : 14}px` }}>
      {shown.map((item, k) => {
        const i = from + k;
        return (
          <Poster
            key={item.key} kind={item.kind} id={item.id} title={item.title} path={item.poster} size={w > 200 ? 'w500' : w > 90 ? 'w342' : 'w185'} tabIndex={inert ? -1 : undefined}
            style={{
              width: w, transitionDuration: ready ? undefined : '0s', transitionDelay: ready ? `${(i * 37) % 110}ms` : '0s', pointerEvents: inert ? 'none' : undefined,
              transform: `translate(${(i % cols) * (w + GAP)}px, ${Math.floor(i / cols) * tall}px)`,
            }}
          />
        );
      })}
    </div>
  );
}

/** Slide to make the posters bigger. */
export function Zoom({ value, steps, onChange }) {
  return (
    <div className="glass zoom">
      <i style={{ width: 9, height: 13 }} />
      <input type="range" min={0} max={steps - 1} value={value} aria-label="Poster size" onChange={(e) => onChange(Number(e.target.value))} />
      <i style={{ width: 16, height: 24 }} />
    </div>
  );
}
