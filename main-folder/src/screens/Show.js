import { useEffect, useState } from 'react';
import { useLocation, useNavigate, useParams } from 'react-router-dom';
import { ArrowLeft, Bookmark, Check as Tick, CheckCheck, Heart, MoreHorizontal, Pause, Play, RotateCcw, Share as ShareIcon, Undo2, Users, X } from 'lucide-react';
import { usePair, useProfile } from '../data/api';
import { useShow } from '../data/showModel';
import { useAuth } from '../context/AuthContext';
import { plainDay } from '../lib/dates';
import { sharedShow } from '../lib/pair';
import { aired, factsLine, keyOf, progressLine, realSeasons, showState, watchedIn } from '../lib/show';
import { EpisodeList, SeasonStrip } from '../house/Episodes';
import LogSheet from '../house/LogSheet';
import { Bone, CloseButton, Confirm, ConfirmRemove, Failed, Loading, Sheet, Stale, losesWords, useCloseSheet, useTitle } from '../house/parts';
import { Seats } from '../house/Seats';
import { Panel, setSharing, Who } from '../house/Together';
import { Facts, MoreLike, People, Story, TitleScreen, Trailer } from './About';
import Share from './Share';

/** Back to where you were, or home if this is where you came in. */
export function Back({ to = '/home' }) {
  const navigate = useNavigate(), { key } = useLocation();
  return <button type="button" className="round glass back" aria-label="Back" onClick={() => (key === 'default' ? navigate(to) : navigate(-1))}><ArrowLeft size={20} strokeWidth={2.4} /></button>;
}

export default function Show() {
  const { id } = useParams(), { state: known } = useLocation(), { user } = useAuth();
  const { model, ...state } = useShow(id), { detail, log } = state;
  const { data: pair } = usePair();
  useProfile(user?.id);
  const [sheet, setSheet] = useState(null);
  const title = detail?.name || known?.title || '';
  useTitle(title);
  // Someone's kept you waiting on a different show: start its sheets afresh.
  useEffect(() => setSheet(null), [id]);

  if (state.error && !detail) return <div className="page wrap"><Back /><Failed title={state.error.response?.status === 404 ? "We can't find that show." : undefined} retry={() => model.load()} /></div>;
  const where = log && showState(log, detail), shared = sharedShow(pair, id);
  const stars = (log?.tracking?.rating || 0) / 2;
  const { open, ask, sharing } = state;

  return (
    <div style={{ paddingBottom: 110 }}>
      <Back />
      <TitleScreen kind="tv" id={id} known={known} detail={detail} />
      <div className="wrap">
        <div className="tt">
          <div>
            <h1>{title || <Bone w="60%" h={64} />}</h1>
            <p className="m" style={{ marginTop: 10 }} role="status">{log ? progressLine(where, { log, total: model.total, detail }) : '\u00a0'}</p>
          </div>
          {log?.tracking && (
            <button type="button" className="rt" onClick={() => setSheet('rate')} aria-label={stars ? `Your rating, ${stars}. Change it` : 'Rate this show'}>
              <Seats rating={stars} size={30} />{!stars && <span className="m c">Rate this show</span>}
            </button>
          )}
        </div>
        {!detail || !log ? <Loading><div className="tcols"><div><Bone h={120} /></div><div>{[0, 1, 2, 3, 4].map((i) => <Bone key={i} h={48} style={{ marginBottom: 14 }} />)}</div></div></Loading> : (
          <>
            {state.error && <Stale retry={() => model.load()} />}
            <div className="tcols">
              <div className="about">
                <Story text={detail.overview} />
                <Actions {...{ model, state, where }} onMore={() => setSheet('more')} />
                <Trailer detail={detail} />
              </div>
              <div>
                <Panel model={model} state={state} />
                <SeasonStrip model={model} state={state} />
                <EpisodeList model={model} state={state} seenBy={shared && new Set(shared.theirs?.seen)} name={pair?.name} />
              </div>
              <div className="about">
                {factsLine(detail) && where !== 'new' && <p className="m c" style={{ marginBottom: -12 }}>{factsLine(detail)}</p>}
                <Facts kind="tv" id={id} detail={detail} />
                <Best log={log} onOpen={(key) => { const [season_number, episode_number] = key.split('-').map(Number); model.set({ open: { season_number, episode_number, name: log.names[key], air_date: '1900-01-01' } }); }} />
              </div>
            </div>
            <People kind="tv" detail={detail} />
            <MoreLike kind="tv" detail={detail} />
          </>
        )}
      </div>

      {sheet === 'rate' && <LogSheet only title={title} detail="The whole show" poster={detail.poster_path} log={{ stars }} onSave={({ stars: s }) => model.rate(s)} onClose={() => setSheet(null)} />}
      {sheet === 'more' && <More {...{ model, state, where, pair }} onPick={setSheet} onClose={() => setSheet(null)} />}
      {sheet?.ask === 'season' && <Confirm title={`Take ${sheet.season ? `season ${sheet.season}` : 'the specials'} back?`} detail={log.rewatching ? "What you've ticked this time round goes. Your first run stays." : 'The latest watch of each episode goes, with its date, rating and note.'} yes="Take it back" no="Keep it" onYes={() => model.unmarkSeason(sheet.season)} onClose={() => setSheet(null)} />}
      {sheet?.ask === 'rewatch' && <Confirm title="Stop this rewatch?" detail="What you've ticked this time round goes. Your first run stays." yes="Stop the rewatch" no="Keep it" onYes={() => model.startRewatch(false)} onClose={() => setSheet(null)} />}
      {(sheet === 'share' || sharing) && <Share of={{ kind: 'season', model, season: sharing || state.season }} onClose={() => { setSheet(null); model.set({ sharing: null }); }} />}
      {ask && <Who name={pair.name} title={`${title}, episode ${ask.episode_number}`} onAnswer={(both) => model.add([ask], { both })} onClose={() => model.set({ ask: null })} />}
      {open && <EpisodeSheet key={keyOf(open)} {...{ model, log, title }} ep={open} poster={detail.poster_path} onClose={() => model.set({ open: null })} onAsk={(words) => setSheet({ words })} />}
      {sheet?.words && <ConfirmRemove log={sheet.words} onYes={sheet.words.yes} onClose={() => setSheet(null)} />}
    </div>
  );
}

function Actions({ model, state, where, onMore }) {
  const { log } = state, { next } = model, ep = next && state.episodes[next.season]?.find((e) => e.episode_number === next.episode);
  const season = realSeasons(state.seasons);
  let main = null;
  if (where === 'paused') main = <button type="button" className="pill" onClick={() => model.pause(false)}><Play aria-hidden="true" />Pick it back up</button>;
  else if (next && (!ep || aired(ep))) main = <button type="button" className="pill" onClick={() => model.tapNext()}><Tick aria-hidden="true" />Watched {season.length > 1 ? `S${next.season} E${next.episode}` : `episode ${next.episode}`}</button>;
  else if (where === 'finished') main = <button type="button" className="pill" onClick={() => model.startRewatch(true)}><RotateCcw aria-hidden="true" />Watch it again</button>;
  return (
    <div className="acts">
      {main}
      <button type="button" className="pill soft icon" aria-pressed={log.favourite} aria-label="Favourite" onClick={() => model.favourite(!log.favourite)}><Heart aria-hidden="true" /></button>
      {!log.tracking && <button type="button" className="pill soft" aria-pressed={log.watchlist} onClick={() => model.watchlist(!log.watchlist)}><Bookmark aria-hidden="true" />{log.watchlist ? 'On your watchlist' : 'Watchlist'}</button>}
      <button type="button" className="pill soft icon" aria-label="More" onClick={onMore}><MoreHorizontal aria-hidden="true" /></button>
    </div>
  );
}

function Best({ log, onOpen }) {
  const best = Object.entries(log.ratings).filter(([, r]) => r >= 8).sort((a, b) => b[1] - a[1]).slice(0, 5);
  if (Object.keys(log.ratings).length < 3 || !best.length) return null;
  return (
    <section>
      <h2 className="section">Your best episodes</h2>
      <ul>{best.map(([key, r]) => (
        <li key={key}><button type="button" className="line" onClick={() => onOpen(key)}><span className="m c num" style={{ width: 54 }}>S{key.replace('-', ' E')}</span><span className="grow b clip">{log.names[key] || 'Episode'}</span><Seats rating={r / 2} size={13} /></button></li>
      ))}</ul>
    </section>
  );
}

function More({ model, state, where, pair, onPick, onClose }) {
  const { log, season, seasons, detail } = state, info = seasons.find((s) => s.number === season), seen = watchedIn(log, season), name = season === 0 ? 'the specials' : `season ${season}`;
  const shared = pair?.status === 'on' && pair.shows.find((s) => String(s.tvId) === model.id && s.sharing !== 'them');
  const all = [
    info && seen < info.count && where !== 'premieres' && [Tick, `Mark ${name} watched`, () => model.markSeason(season)],
    where !== 'finished' && where !== 'premieres' && realSeasons(seasons).length > 1 && [CheckCheck, 'Mark the whole show watched', () => model.markShow()],
    seen > 0 && [Undo2, `Take ${name} back`, () => onPick({ ask: 'season', season })],
    (where === 'finished' || where === 'watching') && !log.rewatching && [RotateCcw, 'Start a rewatch', () => model.startRewatch(true)],
    log.rewatching && [X, 'Stop this rewatch', () => onPick({ ask: 'rewatch' })],
    where === 'watching' && [Pause, 'Pause this show', () => model.pause(true)],
    log.tracking && [Bookmark, log.watchlist ? 'Take it off your watchlist' : 'Add to watchlist', () => model.watchlist(!log.watchlist)],
    pair?.status === 'on' && log.tracking && [Users, shared ? `Stop sharing with ${pair.name}` : `Watch this with ${pair.name}`, () => setSharing(model.id, !shared, pair.name)],
    seen > 0 && season > 0 && [ShareIcon, 'Share', () => onPick('share')],
  ].filter(Boolean);
  return (
    <Sheet label={`More for ${detail.name}`} onClose={onClose}>
      <div className="between" style={{ marginBottom: 6 }}><h2 className="heading">{detail.name}</h2><CloseButton /></div>
      <MoreList all={all} />
    </Sheet>
  );
}
function MoreList({ all }) {
  const close = useCloseSheet();
  return <div className="does">{all.map(([Icon, name, act]) => <button key={name} type="button" onClick={() => close(act)}><Icon aria-hidden="true" />{name}</button>)}</div>;
}

function EpisodeSheet({ model, log, title, ep, poster, onClose, onAsk }) {
  const key = keyOf(ep), seen = log.watched.has(key) || Boolean(log.watchedAt[key]) || log.plays[key] > 0, stars = (log.ratings[key] || 0) / 2, plays = log.plays[key] || 1;
  const again = log.rewatching || plays > 1, words = { rating: log.ratings[key], note: log.notes[key] }, remove = () => model.remove([ep], `Episode ${ep.episode_number} taken back`);
  if (!aired(ep)) {
    return <Sheet label={ep.name} onClose={onClose}><div className="between"><div className="grow"><h2 className="heading">{ep.name}</h2><p className="m">{ep.air_date ? `Airs ${plainDay(ep.air_date)}` : 'No date yet'}</p></div><CloseButton /></div>{ep.overview && <p style={{ marginTop: 14 }}>{ep.overview}</p>}</Sheet>;
  }
  return (
    <LogSheet
      title={`${ep.episode_number}. ${ep.name || `Episode ${ep.episode_number}`}`} detail={`${title}, season ${ep.season_number}`} poster={poster} isNew={!seen}
      log={{ stars, note: log.notes[key], watchedAt: log.watchedAt[key] }} onSave={(draft) => model.write(ep, draft)} onClose={onClose}
      more={seen ? [['Watched it again', () => model.watchAgain(ep)], ...(!log.rewatching || log.watched.has(key) ? [[again ? 'Take back the last watch' : 'Take it out of your diary', () => (!again && losesWords(words) ? onAsk({ ...words, yes: remove }) : remove())]] : [])] : []}
    />
  );
}
