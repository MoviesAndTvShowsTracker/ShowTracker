import { useCallback, useEffect, useState } from 'react';
import { flushSync } from 'react-dom';
import { useNavigate } from 'react-router-dom';

const quiet = window.matchMedia('(prefers-reduced-motion: reduce)');
export const still = () => quiet.matches;

/** How far a spring has got after `t` seconds: `response` is its pace, 1 for no bounce. */
export function spring(t, response = 0.42, damping = 1) {
  if (t <= 0) return 0;
  const w = (2 * Math.PI) / response;
  if (damping >= 1) return 1 - Math.exp(-w * t) * (1 + w * t);
  const d = w * Math.sqrt(1 - damping * damping);
  return 1 - Math.exp(-damping * w * t) * (Math.cos(d * t) + ((damping * w) / d) * Math.sin(d * t));
}

/**
 * Goes somewhere. Given the picture you pressed, it grows into the next page's screen.
 * Browsers without view transitions just change the page.
 */
export function useGo() {
  const navigate = useNavigate();
  return useCallback((to, { from, ...options } = {}) => {
    if (typeof to === 'number') return navigate(to);
    if (!document.startViewTransition || still()) return navigate(to, options);
    if (from) {
      // Only one thing on the page may be the one that grows.
      document.querySelectorAll('.screen img').forEach((img) => { img.style.viewTransitionName = 'none'; });
      from.style.viewTransitionName = 'art';
    }
    const move = document.startViewTransition(() => flushSync(() => navigate(to, options)));
    move.finished.finally(() => { if (from) from.style.viewTransitionName = ''; });
    return undefined;
  }, [navigate]);
}

/** Follows a pointer along an element: `along` gets 0 to 1. Up and down still scrolls the page. */
export function track(along, done) {
  const at = (e) => {
    const box = e.currentTarget.getBoundingClientRect();
    along(Math.min(1, Math.max(0, (e.clientX - box.left) / box.width)), e, box);
  };
  return {
    onPointerDown: (e) => { if (e.button) return; e.currentTarget.setPointerCapture(e.pointerId); at(e); },
    onPointerMove: (e) => { if (e.currentTarget.hasPointerCapture(e.pointerId)) at(e); },
    onPointerUp: done,
  };
}

/** Arrow keys for anything that slides. */
export const arrows = (step) => (e) => {
  const way = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[e.key];
  if (!way) return;
  e.preventDefault();
  step(way);
};

export function useMedia(query) {
  const [on, setOn] = useState(() => window.matchMedia(query).matches);
  useEffect(() => {
    const list = window.matchMedia(query), follow = () => setOn(list.matches);
    follow();
    list.addEventListener('change', follow);
    return () => list.removeEventListener('change', follow);
  }, [query]);
  return on;
}
export const usePhone = () => useMedia('(max-width: 760px)');
