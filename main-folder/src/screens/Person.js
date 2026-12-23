import { useMemo, useState } from 'react';
import { useLocation, useParams } from 'react-router-dom';
import { tmdb, useLibrary } from '../data/api';
import { useData } from '../data/cache';
import { aboutPerson, works, worksLine } from '../lib/people';
import { Failed, Loading, Picture, Poster, PosterBones, useTitle } from '../house/parts';
import { Story } from './About';
import { Back } from './Show';

/** Someone, and how much of their work you've seen. */
export default function Person() {
  const { id } = useParams(), { state: known } = useLocation(), { items } = useLibrary();
  const { data, error, reload } = useData(`person:${id}`, () => tmdb(`person/${id}`, { append_to_response: 'combined_credits' }), { fresh: Infinity });
  const [count, setCount] = useState(36);
  useTitle(data?.name || known?.title);
  const work = useMemo(() => {
    const seen = new Set(items.filter((i) => i.l.some((l) => l !== 'watchlist' && l !== 'favourites')).map((i) => `${i.k}${i.id}`));
    return data && works(data.combined_credits || {}, data.known_for_department, seen);
  }, [data, items]);
  return (
    <div className="page wrap">
      <Back />
      <div className="person">
        <span className="portrait"><Picture path={data?.profile_path} size="h632" name="" eager /></span>
        <div>
          <h1>{data?.name || known?.title}</h1>
          {data && <p className="m" style={{ margin: '10px 0 14px' }}>{aboutPerson(data)}</p>}
          {data && <Story text={data.biography} />}
        </div>
      </div>
      {!work && (error ? <Failed retry={reload} /> : <Loading><PosterBones n={12} /></Loading>)}
      {work && (
        <section className="gap">
          <div className="between" style={{ marginBottom: 14 }}><h2 className="heading">{worksLine(work)}</h2></div>
          <ul className="few">
            {work.all.slice(0, count).map((c) => (
              <li key={c.key} style={c.seen || !work.seen ? undefined : { opacity: 0.62 }}>
                <Poster kind={c.kind} id={c.id} title={c.title} path={c.poster} />
                <span className="m s clip" style={{ marginTop: 6 }}>{c.role || c.date.slice(0, 4)}</span>
              </li>
            ))}
          </ul>
          {work.all.length > count && <button type="button" className="pill soft" style={{ marginTop: 24 }} onClick={() => setCount(count + 60)}>Show {Math.min(60, work.all.length - count)} more</button>}
        </section>
      )}
    </div>
  );
}
