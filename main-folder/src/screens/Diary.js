import { useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { diary, film, show, wrong } from '../data/api';
import { useData } from '../data/cache';
import { dayKey, format, longDay, monthKey, plainDay } from '../lib/dates';
import { byTitle, monthDays, moveMonth } from '../lib/month';
import { episodeLine, plain, plural } from '../lib/words';
import LogSheet from '../house/LogSheet';
import { Bone, ConfirmRemove, Empty, Failed, Loading, Picture, Poster, Segments, Stale, To, losesWords, tell, titleLink, useTitle } from '../house/parts';
import { Seats } from '../house/Seats';

const what = (log) => (log.kind === 'film' ? 'Film' : episodeLine({ season: log.seasonNumber, episode: log.episodeNumber, name: log.episodeName }));
const kindOf = (log) => (log.kind === 'film' ? 'movie' : 'tv');

export default function Diary() {
  useTitle('Diary');
  const [params, setParams] = useSearchParams(), view = params.get('view') === 'notes' ? 'notes' : 'calendar';
  return (
    <div className="page wrap">
      {view === 'calendar' ? <Calendar tabs={<Tabs value={view} set={setParams} />} /> : <Notes tabs={<Tabs value={view} set={setParams} />} />}
    </div>
  );
}
const Tabs = ({ value, set }) => <Segments label="View" value={value} options={[['calendar', 'Calendar'], ['notes', 'Notes']]} onChange={(v) => set(v === 'notes' ? { view: v } : {}, { replace: true })} />;

function Calendar({ tabs }) {
  const thisMonth = monthKey(), today = dayKey();
  const [params, setParams] = useSearchParams();
  const month = /^\d{4}-\d{2}$/.test(params.get('month') || '') && params.get('month') <= thisMonth ? params.get('month') : thisMonth;
  const [picked, setPicked] = useState(params.get('day'));
  const { data, error, reload } = useData(`diary:${month}`, () => diary.month(month));
  const { lead, days } = monthDays(month, data);
  const last = [...days].reverse().find((d) => d.logs.length);
  const day = days.find((d) => d.key === picked) || (month === thisMonth ? days.find((d) => d.key === today) : last) || days[0];
  const move = (n) => { setPicked(null); const to = moveMonth(month, n); setParams(to === thisMonth ? {} : { month: to }, { replace: true }); };
  const nights = days.filter((d) => d.logs.length).length;
  const choose = (d) => {
    setPicked(d.key);
    if (window.innerWidth <= 1000) document.getElementById('day')?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  };
  return (
    <div className="di">
      <section>
        <div className="between" style={{ marginBottom: 20 }}>
          <div className="row" style={{ gap: 8 }}>
            <h1 style={{ marginRight: 6 }}>{format(`${month}-01`, { month: 'long', ...(month.slice(0, 4) !== thisMonth.slice(0, 4) && { year: 'numeric' }) })}</h1>
            <button type="button" className="round" aria-label="The month before" onClick={() => move(-1)}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m14.5 5-7 7 7 7" /></svg></button>
            <button type="button" className="round" aria-label="The month after" disabled={month >= thisMonth} onClick={() => move(1)}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m9.5 5 7 7-7 7" /></svg></button>
          </div>
          {tabs}
        </div>
        {error && (data ? <Stale retry={reload} /> : <Failed retry={reload} />)}
        <div className="month" aria-busy={!data}>
          {['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((d) => <span key={d} className="m s" style={{ textAlign: 'center' }}>{d}</span>)}
          {Array.from({ length: lead }, (_, i) => <span key={i} />)}
          {days.map((d) => (d.future ? <span key={d.key} className="dd off">{d.number}</span> : (
            <button key={d.key} type="button" className={`dd ${d.logs.length ? 'has' : ''}`} aria-pressed={d.key === day?.key} aria-label={`${longDay(d.key)}, ${d.logs.length ? `${d.logs.length} logged` : 'nothing logged'}`} onClick={() => choose(d)}>
              {d.logs.length > 0 && <Picture path={d.logs[0].posterPath} size="w185" name={d.logs[0].title} />}
              <span>{d.number}</span>
              {byTitle(d.logs).length > 1 && <i className="more num" style={{ fontStyle: 'normal' }}>+{byTitle(d.logs).length - 1}</i>}
            </button>
          )))}
        </div>
        {data && <p className="m c" style={{ marginTop: 16 }}>{nights ? `${plural(data.length, 'log')} over ${plural(nights, 'night')}` : 'Nothing logged this month.'}</p>}
      </section>
      <section id="day" className="panel" aria-live="polite">
        {day && <h2 className="heading" style={{ margin: '8px 0 14px' }}>{day.key === today ? 'Today' : longDay(day.key)}</h2>}
        {!data && !error && <Loading><Bone h={126} /></Loading>}
        {data && day && (day.logs.length ? byTitle(day.logs).map((logs) => <Logs key={logs[0].id} logs={logs} reload={reload} />) : <Quiet today={day.key === today} />)}
      </section>
    </div>
  );
}

const Quiet = ({ today }) => (today ? <Empty title="Nothing yet tonight." to="/home" action="See what fits" /> : <p className="m">Nothing logged that night.</p>);

/** One title in a day. A binge is one line until you open it. */
function Logs({ logs, reload }) {
  const [first] = logs, [open, setOpen] = useState(false), [editing, setEditing] = useState(null), [removing, setRemoving] = useState(null);
  const save = async (log, { stars, note, watchedAt }) => {
    const change = { note, watchedAt, rating: stars || null };
    if (log.kind === 'film') await film.editPlay({ playId: log.id, ...change });
    else await show.update({ tvId: log.mediaId, seasonNumber: log.seasonNumber, episodeNumber: log.episodeNumber, ...change });
    reload();
  };
  const remove = async (log) => {
    try { await diary.remove(log); tell('Taken out of your diary'); } catch (err) { tell(wrong(err, "Couldn't remove that. Try again.")); }
    reload();
  };
  const one = (log) => (
    <>
      {log.rating > 0 && <span style={{ display: 'block', marginTop: 8 }}><Seats rating={log.rating / 2} size={16} /></span>}
      {log.note && <p className="c note">{log.note}</p>}
      <span className="row" style={{ gap: 18 }}>
        {/* A rewatch has its day but no note of its own. */}
        {!(log.isRewatch && log.kind === 'episode') && <button type="button" className="link c" onClick={() => setEditing(log)}>{log.rating || log.note ? 'Edit' : 'Rate and note'}</button>}
        <button type="button" className="link c" onClick={() => (losesWords(log) ? setRemoving(log) : remove(log))}>Remove</button>
      </span>
    </>
  );
  return (
    <article className="log">
      <Poster kind={kindOf(first)} id={first.mediaId} title={first.title} path={first.posterPath} />
      <div>
        <To {...titleLink(kindOf(first), first.mediaId, { title: first.title, poster: first.posterPath })}><h3 style={{ fontSize: 17 }}>{first.title}</h3></To>
        {logs.length === 1 ? <><span className="m c">{what(first)}{first.isRewatch ? ', again' : ''}</span>{one(first)}</> : (
          <>
            <button type="button" className="link c" aria-expanded={open} onClick={() => setOpen(!open)}>{open ? 'Hide the episodes' : plural(logs.length, 'episode')}</button>
            {open && <ul>{logs.map((log) => <li key={log.id} style={{ padding: '8px 0', borderTop: '1px solid var(--line)' }}><span className="c b">{what(log)}</span>{one(log)}</li>)}</ul>}
          </>
        )}
      </div>
      {removing && <ConfirmRemove log={removing} onYes={() => remove(removing)} onClose={() => setRemoving(null)} />}
      {editing && <LogSheet title={editing.title} detail={what(editing)} poster={editing.posterPath} log={{ stars: (editing.rating || 0) / 2, note: editing.note, watchedAt: editing.watchedAt }} onSave={(d) => save(editing, d)} onClose={() => setEditing(null)} />}
    </article>
  );
}

function Notes({ tabs }) {
  const { data, error, reload } = useData('notes', diary.notes);
  const [q, setQ] = useState('');
  const shown = (data || []).filter((n) => plain(`${n.title} ${n.note}`).includes(plain(q.trim())));
  return (
    <section>
      <div className="between" style={{ marginBottom: 20 }}><h1>Notes</h1>{tabs}</div>
      {data?.length > 5 && <input className="box" type="search" aria-label="Search your notes" placeholder="Search your notes" value={q} onChange={(e) => setQ(e.target.value)} style={{ maxWidth: 480, marginBottom: 14 }} />}
      {data && error && <Stale retry={reload} />}
      {!data && (error ? <Failed retry={reload} /> : <Loading><Bone h={126} /></Loading>)}
      {data && !data.length && <Empty title="No notes yet." detail="Leave a line when you log something. Who you were with, what you thought. They gather here." />}
      {data?.length > 0 && !shown.length && <p className="m">Nothing in your notes says that.</p>}
      <div className="notes">
        {shown.map((n) => (
          <article key={n.id} className="log">
            <Poster kind={kindOf(n)} id={n.mediaId} title={n.title} path={n.posterPath} />
            <div>
              <h2 className="section" style={{ fontSize: 17 }}>{n.title}</h2>
              <span className="m c">{n.kind === 'film' ? '' : `S${n.seasonNumber} E${n.episodeNumber}, `}{n.watchedAt ? plainDay(n.watchedAt) : 'before Marquee'}</span>
              <p className="note">{n.note}</p>
              {n.rating > 0 && <span style={{ display: 'block', marginTop: 8 }}><Seats rating={n.rating / 2} size={14} /></span>}
            </div>
          </article>
        ))}
      </div>
    </section>
  );
}
