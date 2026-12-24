import { useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router';
import api from '../api/client';
import { wrong } from '../data/api';
import { outdate } from '../data/cache';
import { Sheet, To, useTitle } from '../house/parts';
import Room from '../house/Room';
import { timeZone } from '../lib/dates';
import { problemWith, result, SOURCES, usable } from '../lib/sources';
import { number } from '../lib/words';
import { Head } from './Settings';
import { Back } from './Show';
import { Line } from './You';

const DAY = 24 * 60 * 60 * 1000;
const isRunning = (job) => ['queued', 'processing'].includes(job?.status);
/** An import that ended a while ago isn't news any more. */
const isNews = (job) => isRunning(job) || Date.now() - new Date(job?.finishedAt || 0) < DAY;

/** Everything dropped, folders included: Safari unzips a download into one. */
async function dropped(transfer) {
  const walk = async (entry) => {
    if (entry.isFile) return usable(entry.fullPath) ? [await new Promise((ok, no) => entry.file(ok, no))] : [];
    const reader = entry.createReader(), inside = [];
    for (;;) {
      const some = await new Promise((ok, no) => reader.readEntries(ok, no));
      if (!some.length) return (await Promise.all(inside.map(walk))).flat();
      inside.push(...some);
    }
  };
  const loose = [...transfer.files], entries = [...transfer.items].map((item) => item.webkitGetAsEntry?.()).filter(Boolean);
  return entries.some((e) => e.isDirectory) ? (await Promise.all(entries.map(walk))).flat() : loose;
}

/** Bringing a history in from another app. The server does the work, so you can leave. */
export default function Import() {
  useTitle('Bring your history');
  const [params, setParams] = useSearchParams(), from = SOURCES.find((s) => s.id === params.get('from'));
  const [job, setJob] = useState(undefined), [sending, setSending] = useState(false), [error, setError] = useState('');
  const [open, setOpen] = useState(false), [visited, setVisited] = useState(false), [over, setOver] = useState(false), input = useRef();
  const working = isRunning(job), was = useRef(false), busy = working || sending;

  useEffect(() => {
    const ask = () => api.get('/api/import/status').then((r) => setJob(r.data.job && isNews(r.data.job) ? r.data.job : null)).catch(() => setJob((j) => j ?? null));
    if (job === undefined) ask();
    if (!working) return undefined;
    const every = setInterval(ask, 2000);
    return () => clearInterval(every);
  }, [job, working]);
  useEffect(() => { if (was.current && !working) outdate(''); was.current = working; }, [working]);

  const follow = (next) => { setJob(next); setParams({}, { replace: true }); };
  const send = async (files) => {
    if (busy) return;
    const problem = problemWith(files);
    setError(problem);
    if (problem) return;
    setSending(true);
    const body = new FormData();
    files.forEach((file) => body.append('file', file));
    try {
      const { data } = await api.post('/api/import', body, { params: { tz: timeZone() }, timeout: 300000 });
      follow(data.job);
    } catch (err) {
      const answer = err.response;
      if (answer?.data?.job) follow(answer.data.job);
      else setError((answer?.status === 400 && answer.data?.message) || wrong(err, "Couldn't send the file. Check your connection and try again."));
    }
    setSending(false);
  };
  const choose = () => input.current.click();
  const drop = async (e) => {
    e.preventDefault();
    setOver(false);
    const files = await dropped(e.dataTransfer).catch(() => []);
    send(files);
  };

  const { done = 0, total = 0, titles = 0 } = job?.progress || {}, lost = job?.summary?.unmatched || [];
  // A link to one app's steps shows them, whatever came in before.
  const state = sending ? 'sending' : working ? 'working' : from ? 'start' : job?.status || (job === undefined ? 'asking' : 'start');
  const lit = { sending: 20, working: 20 + (total ? Math.round((done / total) * 380) : 0), completed: 9999 }[state] || 0;
  return (
    <section
      className="hero stage bring" data-over={over}
      onDragOver={(e) => { e.preventDefault(); if (!busy) setOver(true); }}
      onDragLeave={(e) => { if (!e.currentTarget.contains(e.relatedTarget)) setOver(false); }}
      onDrop={drop}
    >
      <Room lit={lit} />
      <Back to="/settings" />
      <div className="notice">
        {state === 'start' && !from && (
          <>
            <Title>Bring your history</Title>
            <p style={{ margin: '8px 0 14px' }}>Where is it now?</p>
            {SOURCES.map((s) => <Line key={s.id} title={s.name} detail={s.brings} onClick={() => { setVisited(false); setError(''); setParams({ from: s.id }); }} />)}
          </>
        )}
        {state === 'start' && from && (
          <>
            <Title>From {from.name}</Title>
            <ol>{from.steps.map((step) => <li key={step}>{step}</li>)}</ol>
            <p className="c" style={{ marginBottom: 20, textAlign: 'left' }}>{from.note}</p>
          </>
        )}
        {state === 'sending' && <Words title="Sending your file">Keep this page open for this part.</Words>}
        {state === 'working' && <Words title={titles ? `${number(titles)} ${titles === 1 ? 'title' : 'titles'}` : 'Finding your seats'}>You can leave. We&apos;ll keep going.</Words>}
        {state === 'completed' && <Words title="Full house">{job.summary ? result(job.summary) : 'Your history is in your diary.'}</Words>}
        {state === 'failed' && <Words title="That didn't work">{job.errorMessage || 'It stopped part way. Choose the file again and it carries on from there.'}</Words>}

        {error && <p className="oops" role="alert" style={{ margin: '14px 0' }}>{error}</p>}
        <div className="stack" style={{ marginTop: 18 }}>
          {state === 'start' && from?.page && <a className={`pill ${visited ? 'soft' : ''}`} style={{ order: visited ? 2 : 0 }} href={from.page} target="_blank" rel="noreferrer" onClick={() => setVisited(true)}>Open {from.name}{visited && ' again'}</a>}
          {state === 'start' && <button type="button" className={`pill ${from?.page && !visited ? 'soft' : ''}`} style={{ order: 1 }} onClick={choose}>{from && (visited || !from.page) ? 'Choose the file' : 'I already have the file'}</button>}
          {state === 'failed' && <button type="button" className="pill" onClick={choose}>Choose the file again</button>}
          {['working', 'completed'].includes(state) && <To to="/home" className="pill">Go to Home</To>}
          {state === 'completed' && <button type="button" className="pill soft" onClick={() => follow(null)}>Bring in something else</button>}
        </div>
        {state === 'start' && <p className="c dropping" style={{ marginTop: 14 }}>Or drop it anywhere on this page.</p>}
        {state === 'completed' && lost.length > 0 && <button type="button" className="link" style={{ marginTop: 14 }} onClick={() => setOpen(true)}>{number(lost.length)} we couldn&apos;t match</button>}
      </div>
      <input ref={input} type="file" accept=".zip,.csv,.json" multiple hidden onChange={(e) => { const files = [...e.target.files]; e.target.value = ''; if (files.length) send(files); }} />
      {open && (
        <Sheet label="Not matched" onClose={() => setOpen(false)}>
          <Head title="Not matched" />
          <p className="m" style={{ marginBottom: 12 }}>These have no match in the film and TV database we use. You can look for them in Search under another name.</p>
          <ul>{lost.map((t, i) => <li key={i} className="line" style={{ minHeight: 46 }}>{t}</li>)}</ul>
        </Sheet>
      )}
    </section>
  );
}

const Title = ({ children, ...rest }) => <h1 style={{ fontSize: 'clamp(30px, 3.6vw, 42px)' }} {...rest}>{children}</h1>;
const Words = ({ title, children }) => <div role="status"><Title>{title}</Title><p style={{ marginTop: 12 }}>{children}</p></div>;
