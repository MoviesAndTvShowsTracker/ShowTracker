import { useEffect, useMemo, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { tmdb, useLibrary } from '../data/api';
import { useData } from '../data/cache';
import { BROWSE_SORTS, browse, COLLECTIONS, GENRES, myServices, SERVICES, saveServices, shelves, takeTurns, trending } from '../lib/discover';
import { itemKey, TYPES } from '../lib/library';
import { inLibrary, nameOf, peopleNamed, rank } from '../lib/search';
import { plainDay } from '../lib/dates';
import { Bone, Chip, CloseButton, Empty, Failed, Loading, Picture, Poster, PosterBones, Segments, Sheet, titleLink, To, useTitle } from '../house/parts';
import { Seats } from '../house/Seats';
import { Still } from '../house/Tonight';

const RECENT = 'mq:searches';
const recent = () => { try { return JSON.parse(localStorage.getItem(RECENT)) || []; } catch { return []; } };
const keepSearch = (q) => { if (q.trim().length > 1) localStorage.setItem(RECENT, JSON.stringify([q.trim(), ...recent().filter((r) => r.toLowerCase() !== q.trim().toLowerCase())].slice(0, 8))); };
export const forgetSearches = () => localStorage.removeItem(RECENT);

const ofKind = (list, kind) => (list || []).map((i) => ({ ...i, media_type: i.media_type || kind }));
const askAll = ({ asks }) => Promise.all(asks.map((a) => tmdb(a.path, a.params).then((d) => ofKind(d.results, a.kind)))).then(takeTurns).then((l) => l.filter((i) => i.poster_path));
const poster = (i) => <Poster key={`${i.media_type}${i.id}`} kind={i.media_type} id={i.id} title={nameOf(i)} path={i.poster_path} />;

export default function Search() {
  useTitle('Search');
  const [params, setParams] = useSearchParams(), q = params.get('q') || '';
  const type = TYPES.some(([k]) => k === params.get('type')) ? params.get('type') : 'all';
  const [text, setText] = useState(q);
  const input = useRef(), wrote = useRef(q);
  const set = (change) => setParams((p) => { const next = new URLSearchParams(p); Object.entries(change).forEach(([k, v]) => (v && v !== 'all' ? next.set(k, v) : next.delete(k))); return next; }, { replace: true });

  // On a phone the keyboard would cover everything there is to browse.
  useEffect(() => { if (window.matchMedia('(pointer: fine)').matches) input.current.focus({ preventScroll: true }); }, []);
  useEffect(() => {
    if (text === wrote.current) return undefined;
    const wait = setTimeout(() => { wrote.current = text; set({ q: text.trim() }); }, 220);
    return () => clearTimeout(wait);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [text]);
  // Going back to an earlier search fills the box in too.
  useEffect(() => { if (q !== wrote.current.trim()) { wrote.current = q; setText(q); } }, [q]);

  const submit = (e) => {
    e.preventDefault();
    // What's on screen still answers the last words, so catch up before opening anything.
    if (text !== wrote.current) { wrote.current = text; set({ q: text.trim() }); } else document.querySelector('.res')?.click();
  };
  const arrow = (e) => {
    if (e.key === 'Escape' && text) { e.preventDefault(); setText(''); return; }
    const way = { ArrowDown: 1, ArrowUp: -1 }[e.key];
    if (!way) return;
    const rows = [...document.querySelectorAll('.res')], at = rows.indexOf(document.activeElement);
    if (!rows.length || (at < 0 && way < 0)) return;
    e.preventDefault();
    (rows[at + way] || (way < 0 ? input.current : rows[at])).focus();
  };
  return (
    <div className="page wrap" onKeyDown={arrow} role="presentation">
      <h1 className="hidden">Search</h1>
      <form role="search" onSubmit={submit}>
        <input ref={input} className="q" type="search" autoComplete="off" enterKeyHint="search" aria-label="Search" placeholder="Films, shows and people" value={text} onChange={(e) => setText(e.target.value)} />
      </form>
      <div className="chips" style={{ margin: '14px 0 26px' }}>{TYPES.map(([key, name]) => <Chip key={key} on={key === type} onClick={() => set({ type: key })}>{name}</Chip>)}</div>
      {text.trim() ? <Results q={q || text.trim()} type={type} /> : <Discover type={type} onSearch={setText} />}
    </div>
  );
}

function Results({ q, type }) {
  const { items } = useLibrary(), mine = useMemo(() => new Map(items.map((i) => [itemKey(i), i])), [items]);
  const { data, error, reload } = useData(`search:${q.toLowerCase()}`, () => tmdb('search/multi', { query: q, include_adult: 'false' }).then((d) => d.results || []), { fresh: 600000 });
  const right = (i) => type === 'all' || (i.media_type === 'movie') === (type === 'films');
  const yours = inLibrary(items, q).filter(right).slice(0, 6), had = new Set(yours.map((i) => `${i.media_type}${i.id}`));
  const rest = rank((data || []).filter((i) => ['movie', 'tv'].includes(i.media_type) && right(i) && !had.has(`${i.media_type}${i.id}`)), q, new Set(mine.keys()));
  const people = type === 'all' ? peopleNamed(data || [], q).slice(0, 8) : [];
  const row = (i) => {
    const own = mine.get(`${i.media_type}${i.id}`), year = (i.release_date || i.first_air_date || '').slice(0, 4), name = nameOf(i);
    return (
      <li key={`${i.media_type}${i.id}`}>
        <To {...titleLink(i.media_type, i.id, { title: name, poster: i.poster_path, backdrop: i.backdrop_path })} grow className="res" onClick={() => keepSearch(q)}>
          <span className="pic"><Picture path={i.poster_path} size="w92" /></span>
          <span><b className="b clip">{name}</b><span className="m c">{i.media_type === 'tv' ? 'Show' : 'Film'}{year && `, ${year}`}</span></span>
          {own && (own.r ? <Seats rating={own.r / 2} size={13} /> : <span className="m c">{own.l.includes('watched') ? 'Seen' : own.l.includes('watching') ? 'Watching' : own.l.includes('watchlist') ? 'On your watchlist' : own.l.includes('paused') ? 'Paused' : ''}</span>)}
        </To>
      </li>
    );
  };
  if (!data && error && !yours.length) return <Failed retry={reload} />;
  return (
    <div aria-live="polite">
      {people.length > 0 && <div className="shelf" style={{ '--each': '96px', marginBottom: 18 }}>{people.map((p) => <To key={p.id} to={`/person/${p.id}`} state={{ title: p.name }} className="cast" onClick={() => keepSearch(q)}><span className="face"><Picture path={p.profile_path} size="w185" name={p.name[0]} /></span><b className="b">{p.name}</b></To>)}</div>}
      <div className="found">
        {yours.length > 0 && <section><h2 className="section" style={{ margin: '0 0 6px 8px' }}>In your diary</h2><ul>{yours.map(row)}</ul></section>}
        <section>
          {yours.length > 0 && rest.length > 0 && <h2 className="section" style={{ margin: '0 0 6px 8px' }}>Everything else</h2>}
          <ul>{rest.slice(0, 20).map(row)}</ul>
          {!data && !error && [0, 1, 2, 3, 4].map((i) => <Bone key={i} h={69} style={{ margin: '8px 0' }} />)}
          {!data && error && <p className="m">The rest didn&apos;t load. <button type="button" className="link" onClick={reload}>Try again</button></p>}
        </section>
      </div>
      {data && !rest.length && !yours.length && !people.length && <Empty title="Nothing called that." detail="Check the spelling, or try one word." />}
    </div>
  );
}

/** Before you type: what's worth a look. */
function Discover({ type, onSearch }) {
  const [services, setServices] = useState(myServices), [choosing, setChoosing] = useState(false), [past, setPast] = useState(recent);
  return (
    <>
      {past.length > 0 && (
        <div className="row" style={{ flexWrap: 'wrap', gap: 8, marginBottom: 28 }}>
          {past.map((r) => <button key={r} type="button" className="pill soft small" onClick={() => onSearch(r)}>{r}</button>)}
          <button type="button" className="link c" onClick={() => { forgetSearches(); setPast([]); }}>Clear</button>
        </div>
      )}
      <Feature key={type} type={type} />
      {shelves(type, services).map((shelf) => <Shelf key={shelf.key} shelf={shelf} onEdit={shelf.key.includes('services-') ? () => setChoosing(true) : undefined} />)}
      {!services.length && <section className="two gap"><h2 className="heading">What do you have at home?</h2><p className="m" style={{ margin: '4px 0 14px' }}>Tell us your streaming services and we&apos;ll show what&apos;s on them.</p><button type="button" className="pill small" onClick={() => setChoosing(true)}>Choose services</button></section>}
      <section className="gap">
        <h2 className="heading" style={{ marginBottom: 14 }}>Not sure what you want?</h2>
        <div className="ideas">{COLLECTIONS.filter((c) => type === 'all' || c[type === 'films' ? 'movie' : 'tv']).map((c) => <Idea key={c.key} c={c} kind={type === 'shows' || !c.movie ? 'tv' : 'movie'} />)}</div>
      </section>
      <section className="gap">
        <h2 className="heading" style={{ marginBottom: 14 }}>By genre</h2>
        <div className="row" style={{ flexWrap: 'wrap', gap: 8 }}>{GENRES[type === 'shows' ? 'tv' : 'movie'].map(([id, name]) => <To key={id} to={`/browse?kind=${type === 'shows' ? 'tv' : 'movie'}&genre=${id}`} className="pill soft small">{name}</To>)}</div>
      </section>
      {choosing && (
        <Sheet label="Your streaming services" onClose={() => setChoosing(false)}>
          <div className="between" style={{ marginBottom: 14 }}><h2 className="heading">What do you have at home?</h2><CloseButton /></div>
          <Services value={services} onChange={(ids) => { setServices(ids); saveServices(ids); }} />
        </Sheet>
      )}
    </>
  );
}

export function Services({ value, onChange }) {
  return <div className="row" style={{ flexWrap: 'wrap', gap: 10 }}>{SERVICES.map((s) => <button key={s.id} type="button" className="svc" aria-pressed={value.includes(s.id)} onClick={() => onChange(value.includes(s.id) ? value.filter((i) => i !== s.id) : [...value, s.id])}><Picture path={s.logo} size="w92" />{s.name}</button>)}</div>;
}

function Feature({ type }) {
  const row = trending(type), { data } = useData(row.key, () => askAll(row), { fresh: 3600000 });
  const { items } = useLibrary(), mine = new Set(items.map(itemKey));
  if (!data) return <Bone h="auto" r={26} style={{ aspectRatio: 2.4 }} />;
  // Something you haven't got yet, if there is one.
  const i = data.find((x) => x.backdrop_path && !mine.has(`${x.media_type}${x.id}`)) || data.find((x) => x.backdrop_path);
  if (!i) return null;
  return (
    <To {...titleLink(i.media_type, i.id, { title: nameOf(i), poster: i.poster_path, backdrop: i.backdrop_path })} grow className="feature">
      <span className="art"><Picture path={i.backdrop_path} size="w1280" name={nameOf(i)} eager /></span>
      <span className="words" style={{ display: 'block' }}><span className="m c">Everyone&apos;s watching</span><b className="heading" style={{ display: 'block' }}>{nameOf(i)}</b><span className="m lines" style={{ '--n': 4, marginTop: 6 }}>{i.overview}</span></span>
    </To>
  );
}

function Shelf({ shelf, onEdit }) {
  const { data, error, reload } = useData(shelf.key, () => askAll(shelf), { fresh: 3600000 });
  if (data && !data.length) return null;
  return (
    <section className="gap">
      <div className="between" style={{ marginBottom: 14 }}><h2 className="heading">{shelf.title}</h2>{onEdit && <button type="button" className="link c" onClick={onEdit}>Change services</button>}</div>
      {!data && error && <p className="m">That didn&apos;t load. <button type="button" className="link" onClick={reload}>Try again</button></p>}
      <div className="shelf">
        {!data && !error && Array.from({ length: 9 }, (_, i) => <Bone key={i} h="auto" r={10} style={{ aspectRatio: '2 / 3' }} />)}
        {(data || []).slice(0, shelf.top ? 10 : 18).map((i, n) => (shelf.top ? <div key={i.id} className="place"><b className="num">{n + 1}</b>{poster(i)}</div> : (
          <div key={`${i.media_type}${i.id}`}>{poster(i)}{shelf.title.startsWith('Coming') && <span className="m c clip" style={{ marginTop: 6 }}>{plainDay(i.release_date || i.first_air_date)}</span>}</div>
        )))}
      </div>
    </section>
  );
}

function Idea({ c, kind }) {
  const { data } = useData(`idea:${kind}${c.key}`, () => { const a = browse({ kind, collection: c.key }); return tmdb(a.path, a.params).then((d) => (d.results || []).find((r) => r.backdrop_path) || null); }, { fresh: 3600000 });
  return (
    <To to={`/browse?kind=${kind}&idea=${c.key}`} className="idea">
      <span className="art">{data && <Still kind={kind} id={data.id} path={data.backdrop_path} name="" size="w780" />}</span>
      <b className="section">{c.title}</b>
    </To>
  );
}

/** A genre, or one of the ready-made ideas, page after page. */
export function Browse() {
  const [params, setParams] = useSearchParams(), idea = COLLECTIONS.find((c) => c.key === params.get('idea'));
  const kind = params.get('kind') === 'tv' ? 'tv' : 'movie', genre = Number(params.get('genre')) || undefined, sort = params.get('sort') || 'popular', only = params.get('on') === '1';
  const name = idea?.title || GENRES[kind].find(([id]) => id === genre)?.[1] || (kind === 'tv' ? 'Shows' : 'Films'), services = myServices();
  useTitle(name);
  const key = `browse:${kind}${idea?.key || ''}${genre || ''}${sort}${only}`;
  const ask = (page) => { const a = browse({ kind, sort, genre, collection: idea?.key, services: only ? services : [] }); return tmdb(a.path, { ...a.params, page }).then((d) => ({ list: ofKind(d.results, kind).filter((i) => i.poster_path), pages: Math.min(d.total_pages || 1, 25) })); };
  const { data, error, reload } = useData(key, () => ask(1), { fresh: 3600000 });
  const [more, setMore] = useState({ key, pages: [], busy: false });
  const extra = more.key === key ? more : { key, pages: [], busy: false };
  const items = takeTurns([[...(data?.list || []), ...extra.pages.flat()]]);
  const next = async () => {
    setMore({ ...extra, busy: true });
    try { const { list } = await ask(extra.pages.length + 2); setMore({ key, pages: [...extra.pages, list], busy: false }); } catch { setMore({ ...extra, busy: false }); }
  };
  const set = (k, v) => setParams((p) => { const n = new URLSearchParams(p); if (v) n.set(k, v); else n.delete(k); return n; }, { replace: true });
  const otherKind = idea ? idea.movie && idea.tv : true;
  return (
    <div className="page wrap">
      <h1>{name}</h1>
      <div className="tools" style={{ margin: '18px 0 22px' }}>
        {otherKind ? <Segments label="Films or shows" value={kind} options={[['movie', 'Films'], ['tv', 'Shows']]} onChange={(k) => setParams(idea ? { kind: k, idea: idea.key } : { kind: k, ...(GENRES[k].some(([id]) => id === genre) && { genre }) }, { replace: true })} /> : <span />}
        <div className="row" style={{ flexWrap: 'wrap' }}>
          {services.length > 0 && <Chip on={only} onClick={() => set('on', only ? '' : '1')}>On your services</Chip>}
          {!idea && <Segments label="Order" value={sort} options={BROWSE_SORTS} onChange={(s) => set('sort', s)} />}
        </div>
      </div>
      {!idea && <div className="chips" style={{ marginBottom: 20 }}>{GENRES[kind].map(([id, g]) => <Chip key={id} on={id === genre} onClick={() => set('genre', id === genre ? '' : String(id))}>{g}</Chip>)}</div>}
      {!data && (error ? <Failed retry={reload} /> : <Loading><PosterBones n={18} /></Loading>)}
      {data && !items.length && <Empty title="Nothing here." detail="Try another genre, or turn off your services." />}
      <div className="few">{items.map(poster)}</div>
      {data && extra.pages.length + 1 < data.pages && <button type="button" className="pill soft" style={{ marginTop: 28 }} disabled={extra.busy} onClick={next}>{extra.busy ? 'Getting more' : 'Show more'}</button>}
    </div>
  );
}
