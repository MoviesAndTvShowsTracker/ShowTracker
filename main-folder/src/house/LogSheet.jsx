import { useState } from 'react';
import { addDays, dayKey, plainDay, toDate } from '../lib/dates';
import { wrong } from '../data/api';
import { CloseButton, Picture, Sheet, useCloseSheet } from './parts';
import { Fan } from './Seats';

/** A day you picked, as a moment. Today is now; other days sit at noon, clear of time zones. */
export function momentOf(day, now = new Date()) {
  return day === dayKey(now) ? now.toISOString() : toDate(day).toISOString();
}

/**
 * Rate it, say when, leave a line. `log` is what's saved already, if anything: { stars, note, watchedAt }.
 * `only` keeps it to the rating. `more` are other things to do about it: [name, action].
 */
export default function LogSheet({ title, detail, poster, log, only, isNew, more = [], onSave, onClose }) {
  return (
    <Sheet label={`${title}, rate and note`} onClose={onClose}>
      <div className="row" style={{ marginBottom: 20, gap: 14 }}>
        <span className="poster" style={{ width: 48, borderRadius: 7, flex: 'none' }}><Picture path={poster} size="w185" /></span>
        <div className="grow"><h2 className="section">{title}</h2><span className="m c">{detail}</span></div>
        <CloseButton />
      </div>
      <Form {...{ log, only, isNew, more, onSave }} />
    </Sheet>
  );
}

function Form({ log = {}, only, isNew, more, onSave }) {
  const close = useCloseSheet(), today = dayKey(), yesterday = dayKey(addDays(new Date(), -1));
  const was = isNew ? today : log.watchedAt && dayKey(toDate(log.watchedAt));
  const [stars, setStars] = useState(log.stars || 0);
  const [note, setNote] = useState(log.note || '');
  const [day, setDay] = useState(was || '');
  const [state, setState] = useState({ busy: false, error: '' });
  const other = day && day !== today && day !== yesterday;

  const save = async () => {
    setState({ busy: true, error: '' });
    try {
      // The day is only sent when it's new or changed, so editing a note never moves the time.
      await onSave({ stars, note: note.trim(), watchedAt: day && (isNew || day !== was) ? momentOf(day) : undefined });
      close();
    } catch (err) {
      setState({ busy: false, error: wrong(err, "That didn't save. Try again.") });
    }
  };

  return (
    <>
      <Fan value={stars} onChange={setStars} />
      {!only && (
        <>
          <div className="row" style={{ gap: 8, margin: '22px 0 12px' }}>
            <button type="button" className={`pill small grow ${day === today ? '' : 'soft'}`} aria-pressed={day === today} onClick={() => setDay(today)}>Today</button>
            <button type="button" className={`pill small grow ${day === yesterday ? '' : 'soft'}`} aria-pressed={day === yesterday} onClick={() => setDay(yesterday)}>Yesterday</button>
            <label className={`pill small grow pickday ${other ? '' : 'soft'}`}>
              {other ? plainDay(day) : 'Pick a day'}
              <input
                type="date" max={today} value={day} aria-label="Pick a day" onChange={(e) => { if (e.target.value && e.target.value <= today) setDay(e.target.value); }}
                onClick={(e) => { try { e.currentTarget.showPicker(); } catch { /* It opens itself. */ } }}
              />
            </label>
          </div>
          <textarea className="box" aria-label="Note" placeholder="A line to remember it by" rows={3} maxLength={500} value={note} onChange={(e) => setNote(e.target.value)} />
        </>
      )}
      {state.error && <p className="oops" role="alert" style={{ marginTop: 12 }}>{state.error}</p>}
      <button type="button" className="pill wide" style={{ marginTop: 14 }} disabled={state.busy} onClick={save}>{state.busy ? 'Saving' : isNew ? 'Save to diary' : 'Save'}</button>
      {more.length > 0 && (
        <div className="row" style={{ justifyContent: 'center', gap: 22, marginTop: 14, flexWrap: 'wrap' }}>
          {more.map(([name, act]) => <button key={name} type="button" className="link" onClick={() => close(act)}>{name}</button>)}
        </div>
      )}
    </>
  );
}
