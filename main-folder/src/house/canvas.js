import { useEffect, useRef } from 'react';

/** Sharp on every screen. Gives a pen in page pixels, and the size it has. */
export function prepare(canvas) {
  const w = canvas.clientWidth, h = canvas.clientHeight, d = window.devicePixelRatio || 1;
  if (canvas.width !== Math.round(w * d) || canvas.height !== Math.round(h * d)) {
    canvas.width = Math.round(w * d);
    canvas.height = Math.round(h * d);
  }
  const pen = canvas.getContext('2d');
  pen.setTransform(d, 0, 0, d, 0, 0);
  pen.clearRect(0, 0, w, h);
  return { pen, w, h };
}

export function block(pen, x, y, w, h, r) {
  pen.beginPath();
  if (pen.roundRect) pen.roundRect(x, y, w, h, r); else pen.rect(x, y, w, h);
  pen.fill();
}

/** Runs `frame(now)` until it says it's done. */
export function runner(frame) {
  let raf = 0;
  const step = (now) => { raf = 0; if (frame(now)) go(); };
  const go = () => { if (!raf) raf = requestAnimationFrame(step); };
  return { go, stop: () => { cancelAnimationFrame(raf); raf = 0; } };
}

/** Calls back when the element changes size, or the page changes between Day and Night. */
export function useRepaint(ref, fn) {
  const now = useRef(fn);
  now.current = fn;
  useEffect(() => {
    // The watchers can still fire just after the page has gone.
    const again = () => { if (ref.current) now.current(); };
    const size = new ResizeObserver(again), look = new MutationObserver(again);
    size.observe(ref.current);
    look.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] });
    document.fonts?.ready.then(again);
    return () => { size.disconnect(); look.disconnect(); };
  }, [ref]);
}
