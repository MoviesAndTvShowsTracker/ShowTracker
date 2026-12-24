import { useState } from 'react';
import { ratings, tmdb } from '../data/api';
import { useData } from '../data/cache';
import { providersIn, region } from '../lib/discover';
import { makers } from '../lib/people';
import { CloseButton, Picture, Poster, Sheet, To } from '../house/parts';

/** Everything TMDB knows about a title. The server gives us only what was asked for, once. */
export const askTitle = (kind, id) => tmdb(`${kind}/${id}`, { append_to_response: 'credits,similar,videos,watch/providers' });

/** What it looks like while we wait: whatever the page before this one knew. */
export function TitleScreen({ kind, id, known, detail }) {
  const path = detail?.backdrop_path || known?.backdrop || detail?.poster_path || known?.poster;
  return <div className="screen"><Picture key={`${kind}${id}`} path={path} size="w1280" name="" eager /></div>;
}

export function Story({ text }) {
  const [open, setOpen] = useState(false);
  if (!text) return null;
  const long = text.length > 320;
  return (
    <div>
      <p className={open || !long ? '' : 'lines'}>{text}</p>
      {long && <button type="button" className="link" onClick={() => setOpen(!open)}>{open ? 'Less' : 'More'}</button>}
    </div>
  );
}

export function Trailer({ detail }) {
  const [open, setOpen] = useState(false);
  const clips = (detail.videos?.results || []).filter((v) => v.site === 'YouTube' && ['Trailer', 'Teaser'].includes(v.type));
  const clip = clips.find((v) => v.type === 'Trailer' && v.official) || clips.find((v) => v.type === 'Trailer') || clips[0];
  if (!clip) return null;
  return (
    <>
      <button type="button" className="pill soft small" onClick={() => setOpen(true)}><svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.700l-12-7.600A1 1 0 0 0 7 4.5" /></svg>Watch the trailer</button>
      {open && (
        <Sheet label="Trailer" wide onClose={() => setOpen(false)}>
          <div className="between" style={{ marginBottom: 14 }}><h2 className="section">Trailer</h2><CloseButton /></div>
          <iframe title={clip.name} src={`https://www.youtube-nocookie.com/embed/${clip.key}?autoplay=1`} allow="autoplay; encrypted-media; picture-in-picture; fullscreen" style={{ width: '100%', aspectRatio: '16 / 9', border: 0, borderRadius: 18, display: 'block' }} />
        </Sheet>
      )}
    </>
  );
}

/** Where it's on, and what the critics made of it. */
export function Facts({ kind, id, detail }) {
  const { data } = useData(`ratings:${kind}${id}`, () => ratings(kind, id), { fresh: Infinity });
  const where = region(), on = providersIn(detail['watch/providers']?.results, where);
  const scores = data && [
    data.imdb && ['IMDb', data.imdb.value.toFixed(1)], data.rottenTomatoes && ['Rotten Tomatoes', `${data.rottenTomatoes.value}%`],
    data.metacritic && ['Metacritic', data.metacritic.value], data.tmdb?.votes > 20 && ['TMDB', data.tmdb.value.toFixed(1)],
  ].filter(Boolean);
  return (
    <>
      {on.length > 0 && (
        <section>
          <h2 className="section" style={{ marginBottom: 12 }}>Where to watch</h2>
          <div className="row" style={{ flexWrap: 'wrap', gap: 8 }}>{on.map((p) => <span key={p.provider_id} className="svc"><Picture path={p.logo_path} size="w92" />{p.provider_name}</span>)}</div>
          <p className="m s" style={{ marginTop: 10 }}>From JustWatch, for {new Intl.DisplayNames(['en'], { type: 'region' }).of(where)}.</p>
        </section>
      )}
      {scores?.length > 0 && (
        <section>
          <h2 className="section">What everyone else says</h2>
          <dl className="scores">{scores.map(([name, value]) => <div key={name}><dd className="heading num" style={{ margin: 0 }}>{value}</dd><dt className="m c">{name}</dt></div>)}</dl>
          <p className="m s" style={{ marginTop: 10 }}>Scores via OMDb and TMDB.</p>
        </section>
      )}
    </>
  );
}

export function People({ kind, detail }) {
  const cast = (detail.credits?.cast || []).filter((c) => c.name).slice(0, 16), behind = makers(detail, kind);
  if (!cast.length && !behind.length) return null;
  return (
    <section className="gap">
      <h2 className="heading" style={{ marginBottom: 16 }}>Cast and makers</h2>
      <div className="shelf" style={{ '--each': '96px' }}>
        {[...cast.map((c) => ({ id: c.id, name: c.name, role: c.character?.replace(' (voice)', ''), path: c.profile_path })), ...behind.map((m) => ({ ...m, path: detail.created_by?.find((c) => c.id === m.id)?.profile_path || detail.credits?.crew.find((c) => c.id === m.id)?.profile_path }))].map((p) => (
          <To key={`${p.id}${p.role}`} to={`/person/${p.id}`} state={{ title: p.name }} className="cast">
            <span className="face"><Picture path={p.path} size="w185" name={p.name.split(' ').map((w) => w[0]).slice(0, 2).join('')} /></span>
            <b className="b">{p.name}</b><span className="m s lines" style={{ '--n': 2 }}>{p.role}</span>
          </To>
        ))}
      </div>
    </section>
  );
}

export function MoreLike({ kind, detail }) {
  const items = (detail.similar?.results || []).filter((i) => i.poster_path).slice(0, 14);
  if (!items.length) return null;
  return (
    <section className="gap">
      <h2 className="heading" style={{ marginBottom: 14 }}>More like this</h2>
      <div className="shelf">{items.map((i) => <Poster key={i.id} kind={kind} id={i.id} title={i.title || i.name} path={i.poster_path} />)}</div>
    </section>
  );
}
