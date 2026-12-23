import { useRef, useState } from 'react';
import { pair as pairApi, usePair, wrong } from '../data/api';
import { airsOn } from '../lib/dates';
import { finding, firstNews, newsLine, same, sharedShow, standing } from '../lib/pair';
import { aired } from '../lib/show';
import { track } from './motion';
import { CloseButton, Sheet, tell, To, useCloseSheet } from './parts';
import { Seats, SeatPair } from './Seats';

/** One question before logging something you're both up to. */
export function Who({ title, name, onAnswer, onClose }) {
  return (
    <Sheet label={`Was ${name} there?`} onClose={onClose}>
      <div className="between" style={{ marginBottom: 20 }}><div><h2 className="heading">Was {name} there?</h2><p className="m">{title}</p></div><CloseButton /></div>
      <Choices name={name} onAnswer={onAnswer} />
    </Sheet>
  );
}
function Choices({ name, onAnswer }) {
  const close = useCloseSheet();
  return (
    <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
      {[[true, 'We both watched', 'Goes in both diaries'], [false, 'Just me', `${name} stays where they are`]].map(([both, title, detail]) => (
        <button key={title} type="button" className="choice" onClick={() => close(() => onAnswer(both))}>
          <SeatPair you them={both} width={40} /><b style={{ marginTop: 14 }}>{title}</b><span className="m c">{detail}</span>
        </button>
      ))}
    </div>
  );
}

/** They logged something for you both. Were you there? */
export function News() {
  const { data } = usePair(), items = firstNews(data);
  const [busy, setBusy] = useState(false);
  if (!items.length) return null;
  const answer = async (there) => {
    setBusy(true);
    try {
      const { kept } = await pairApi.send('news', { ids: items.map((n) => n.id), there });
      if (kept > 0) tell('You rated or wrote on it, so it stays in your diary.');
    } catch (err) {
      tell(wrong(err, "Couldn't save that. Try again."));
    }
    setBusy(false);
  };
  return (
    <section className="news" aria-label="From the person you watch with">
      <SeatPair you them width={24} />
      <b className="grow b" style={{ flexBasis: 220 }}>{newsLine(items, data.name)}</b>
      <span className="row" style={{ gap: 8 }}>
        <button type="button" className="pill small" disabled={busy} onClick={() => answer(true)}>That&apos;s right</button>
        <button type="button" className="pill small soft" disabled={busy} onClick={() => answer(false)}>I wasn&apos;t there</button>
      </span>
    </section>
  );
}

/** Turns sharing one show on or off. */
export async function setSharing(tvId, on, name) {
  try {
    await pairApi.send('share', { tvId: String(tvId), on });
    tell(on ? `${name} can say yes to this now` : 'Not sharing this any more');
  } catch (err) {
    tell(wrong(err, "Couldn't change that. Try again."));
  }
}

/** On a show you share: who's where, and one button to get level. */
export function Panel({ model, state }) {
  const { data: pair } = usePair(), [picked, setPicked] = useState(null);
  const now = useRef();
  const entry = pair?.status === 'on' && pair.shows.find((s) => String(s.tvId) === model.id);
  if (!entry || entry.sharing === 'me') return null;
  const { name } = pair;
  if (entry.sharing === 'them') {
    return (
      <section className="two">
        <h2 className="heading">{name} wants to share this</h2>
        <p className="m" style={{ margin: '4px 0 14px' }}>You&apos;d see how far each other is, and either of you could log an episode for you both.</p>
        <button type="button" className="pill small" onClick={async () => { try { await pairApi.send('share', { tvId: model.id, on: true }); } catch (err) { tell(wrong(err, "Couldn't change that. Try again.")); } }}>Share it too</button>
      </section>
    );
  }
  // Your own ticks land here before the server has heard about them.
  const mine = state.log.rewatching ? entry.mine : { next: model.next && { ...model.next, name: nameOf(state, model.next) }, rewatching: false, seen: [...state.log.watched] };
  const show = sharedShow(pair, model.id), where = standing({ mine, theirs: show.theirs }), theirs = new Set(show.theirs?.seen);
  const all = state.episodes[state.season] || [], long = all.length > 26;
  const near = model.next?.season === state.season ? model.next.episode : 1, from = long ? Math.max(0, Math.min(all.length - 26, near - 13)) : 0, strip = all.slice(from, from + 26);
  const ep = strip.find((e) => e.episode_number === picked), key = ep && `${ep.season_number}-${ep.episode_number}`;
  const place = (next) => `${next.season === state.season ? `episode ${next.episode}` : `S${next.season} E${next.episode}`}${next.name ? `, ${next.name}` : ''}`;
  const nextUp = model.next && state.episodes[model.next.season]?.find((e) => e.episode_number === model.next.episode), out = nextUp && aired(nextUp);
  const detail = {
    step: () => (nextUp && !out ? `Next is ${place(where.next)}, ${nextUp.air_date ? airsOn(nextUp.air_date).toLowerCase() : 'soon'}.` : `Next is ${place(where.next)}.`),
    ahead: () => (mine.next ? `Next for you is ${place(mine.next)}.` : ''), behind: () => (show.theirs.next ? `${name}'s next is ${place(show.theirs.next)}.` : ''),
    done: () => 'Nothing left to watch for now.', apart: () => "You'll line up again once they're done.",
  }[where.is]();
  const pick = (v) => { const n = strip[Math.min(strip.length - 1, Math.floor(v * strip.length))]?.episode_number; if (n !== now.current) { now.current = n; setPicked(n); } };
  const read = () => {
    const you = state.log.watched.has(key), them = theirs.has(key), rating = show.theirs.ratings?.[key];
    if (you && them) return <>You&apos;ve both seen it.{rating && <> {name} gave it <Seats rating={rating / 2} size={13} /></>}</>;
    if (you) return `You've seen it. ${name} hasn't yet.`;
    if (them) return `${name} has seen it.`;
    return aired(ep) ? 'Neither of you yet.' : `Airs ${ep.air_date ? airsOn(ep.air_date).toLowerCase() : 'soon'}.`;
  };
  return (
    <section className="two" aria-label={`Watching with ${name}`}>
      <div role="status" style={{ minHeight: 56 }}>
        <h2 className="heading">{ep ? `${ep.episode_number}. ${ep.name}` : finding(where, name)}</h2>
        <p className="m">{ep ? read() : detail}</p>
      </div>
      {strip.length > 0 && (
        <div className="duo" aria-hidden="true" {...track(pick, () => { now.current = null; setPicked(null); })} onPointerCancel={() => { now.current = null; setPicked(null); }}>
          {strip.map((e) => {
            const k = `${e.season_number}-${e.episode_number}`, here = same(model.next, { season: e.season_number, episode: e.episode_number });
            return <span key={k} data-on={e.episode_number === picked} style={here ? { color: 'var(--ink)', fontWeight: 700 } : undefined}><i className={state.log.watched.has(k) ? 'y' : ''} /><i className={theirs.has(k) ? 't' : ''} />{strip.length <= 16 || e.episode_number % 5 === 0 ? e.episode_number : ''}</span>;
          })}
        </div>
      )}
      <div className="between" style={{ marginTop: 14 }}>
        <span className="m c row" style={{ gap: 7 }}><i className="st" style={{ width: 11, '--f': 1 }} />You<i className="st" style={{ width: 11, '--f': 1, '--seat': 'var(--fill)', marginLeft: 8 }} />{name}</span>
        {out && where.is === 'step' && <span className="row" style={{ gap: 8 }}><button type="button" className="pill small" onClick={() => model.add([nextUp], { both: true })}>We watched it</button><button type="button" className="pill small soft" onClick={() => model.add([nextUp])}>Just me</button></span>}
        {out && where.is === 'ahead' && <button type="button" className="pill small" onClick={() => model.add([nextUp])}>I watched episode {nextUp.episode_number}</button>}
        {(where.is === 'behind' || where.is === 'done') && <To to="/home?with=1" className="link c">What else fits you both</To>}
      </div>
    </section>
  );
}
const nameOf = (state, { season, episode }) => state.episodes[season]?.find((e) => e.episode_number === episode)?.name;
