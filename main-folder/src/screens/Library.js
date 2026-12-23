import { useEffect, useMemo, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { useLibrary } from '../data/api';
import { arrange, countIn, itemKey, LISTS, showsOnly, SORTS, TYPES } from '../lib/library';
import { findColours } from '../lib/colour';
import { usePhone } from '../house/motion';
import { Chip, Empty, Failed, Loading, PosterBones, Segments, Stale, useTitle } from '../house/parts';
import Wall, { Zoom } from '../house/Wall';

const NOTHING = {
  watching: ['Nothing on the go.', 'Mark an episode and the show waits for you here.', 'shows', 'Find a show'],
  watchlist: ['Nothing saved yet.', 'Save something for a rainy night.', 'all', 'Find something'],
  watched: ['Nothing here yet.', 'Log something you\'ve seen and it takes its place on the wall.', 'all', 'Find something you\'ve seen'],
  favourites: ['No favourites yet.', 'Press the heart on anything you\'d watch again.', 'all', 'Find a favourite'],
  paused: ['Nothing on hold.', 'Pause a show from its page and it keeps your place here.'],
};

/** Everything, on one wall. */
export default function Library() {
  useTitle('Library');
  const { items, data, error, reload } = useLibrary();
  const [params, setParams] = useSearchParams(), phone = usePhone();
  const sizes = phone ? [12, 8, 5, 3, 2] : [24, 16, 11, 8, 5];
  const [size, setSize] = useState(() => Number(localStorage.getItem('marquee-zoom') ?? (phone ? 3 : 3)));
  const [colours, setColours] = useState({});
  const list = LISTS.some(([k]) => k === params.get('list')) ? params.get('list') : countIn(items, 'watched') ? 'watched' : LISTS.find(([k]) => countIn(items, k))?.[0] || 'watched';
  const type = params.get('type') || 'all', sort = params.get('sort') || 'recent';
  const set = (change) => setParams((p) => { const next = new URLSearchParams(p); Object.entries(change).forEach(([k, v]) => next.set(k, v)); return next; }, { replace: true });
  const zoom = (n) => { setSize(n); localStorage.setItem('marquee-zoom', n); };

  useEffect(() => {
    if (sort !== 'colour') return undefined;
    let here = true;
    findColours(items.map((i) => i.p), (found) => { if (here) setColours(found); });
    return () => { here = false; };
  }, [sort, items]);

  const shown = useMemo(() => arrange(items, { list, type, sort, colours }).map((i) => ({ key: itemKey(i), kind: i.k, id: i.id, title: i.t, poster: i.p })), [items, list, type, sort, colours]);

  // Pinching a trackpad zooms the wall, not the page.
  const wall = useRef(), now = useRef();
  now.current = { size, zoom, steps: sizes.length };
  useEffect(() => {
    const el = wall.current;
    if (!el) return undefined;
    let moved = 0;
    const pinch = (e) => {
      if (!e.ctrlKey) return;
      e.preventDefault();
      moved += e.deltaY;
      if (Math.abs(moved) < 24) return;
      const { size: at, zoom: go, steps } = now.current;
      go(Math.min(steps - 1, Math.max(0, at - Math.sign(moved))));
      moved = 0;
    };
    el.addEventListener('wheel', pinch, { passive: false });
    return () => el.removeEventListener('wheel', pinch);
  }, []);

  const [title, detail, find, action] = NOTHING[list];
  return (
    <div className="page" style={{ paddingInline: 'max(20px, 2.2vw)' }}>
      <h1 style={{ marginBottom: 14 }}>Library</h1>
      <div className="lists" role="group" aria-label="List">
        {LISTS.map(([key, name]) => <button key={key} type="button" aria-pressed={key === list} onClick={() => set({ list: key })}>{name}<small className="num">{data ? countIn(items, key) : ''}</small></button>)}
      </div>
      <div className="tools">
        <div className="chips" style={{ visibility: showsOnly(list) ? 'hidden' : undefined }}>{TYPES.map(([key, name]) => <Chip key={key} on={key === type} onClick={() => set({ type: key })}>{name}</Chip>)}</div>
        <Segments label="Order" value={sort} options={SORTS} onChange={(s) => set({ sort: s })} />
      </div>
      {data && error && <Stale retry={reload} />}
      {!data && (error ? <Failed retry={reload} /> : <Loading><PosterBones n={24} /></Loading>)}
      <div ref={wall}>
        {data && (shown.length
          ? <Wall items={shown} cols={sizes[Math.min(size, sizes.length - 1)]} />
          : items.length && type !== 'all' && countIn(items, list)
            ? <Empty title={`No ${type} in here.`} action="Show everything" onClick={() => set({ type: 'all' })} />
            : <Empty title={title} detail={detail} to={find && `/search?type=${find}`} action={action} />)}
      </div>
      {shown.length > 0 && <div className="float"><Zoom value={size} steps={sizes.length} onChange={zoom} /></div>}
    </div>
  );
}
