import { useEffect, useState } from 'react';
import { useLocation, useParams } from 'react-router-dom';
import { Bookmark, Check as Tick, Heart, Share as ShareIcon } from 'lucide-react';
import { diary, film as api, usePair, wrong } from '../data/api';
import { setData, useData } from '../data/cache';
import { v4 } from '../lib/id';
import { daysBetween, friendlyDay, plainDay } from '../lib/dates';
import { countWord, haveTime } from '../lib/words';
import LogSheet from '../house/LogSheet';
import { Bone, ConfirmRemove, Failed, Loading, Stale, losesWords, tell, useTitle } from '../house/parts';
import { Seats } from '../house/Seats';
import { askTitle, Facts, MoreLike, People, Story, TitleScreen, Trailer } from './About';
import Share from './Share';
import { Back } from './Show';

const seenLine = (n) => (n === 1 ? "You've seen it once" : n === 2 ? "You've seen it twice" : `You've seen it ${countWord(n)} times`);
const idOf = (play) => play.id || play.playId || play._id;

export default function Film() {
  const { id } = useParams(), { state: known } = useLocation(), key = `mine:movie${id}`;
  const { data: detail, error: lost, reload: again } = useData(`title:movie${id}`, () => askTitle('movie', id), { fresh: Infinity });
  const { data: mine, error, reload } = useData(key, () => api.mine(id));
  usePair();
  const [sheet, setSheet] = useState(null);
  const [saving, setSaving] = useState(false);
  const [all, setAll] = useState(false);
  const title = detail?.title || known?.title || '';
  useTitle(title);
  useEffect(() => { setSheet(null); setAll(false); }, [id]);

  if (lost && !detail) return <div className="page wrap"><Back /><Failed title={lost.response?.status === 404 ? "We can't find that film." : undefined} retry={again} /></div>;
  const plays = mine?.watched.plays || [], count = mine?.watched.watchCount || 0, last = plays[0], stars = (last?.rating || 0) / 2;
  const about = { movieId: String(id), movieTitle: detail?.title, moviePosterImage: detail?.poster_path };
  const waiting = detail?.release_date ? daysBetween(new Date(), detail.release_date) > 0 : detail?.status && detail.status !== 'Released';
  const year = detail?.release_date?.slice(0, 4), director = detail?.credits?.crew.find((c) => c.job === 'Director')?.name;
  const facts = detail && [waiting ? (detail.release_date ? `Out ${plainDay(detail.release_date)}` : 'Not out yet') : year, detail.runtime > 0 && haveTime(Math.min(detail.runtime, 179)).replace(' minutes', ' min'), director].filter(Boolean).join(', ');

  /** Shows it now, saves it, and puts it back if that fails. */
  const change = async (patch, work, { done, fail, back } = {}) => {
    const before = mine;
    setData(key, (m) => ({ ...m, ...patch }));
    try {
      await work();
      if (done) tell(done, { back });
      reload();
      return true;
    } catch (err) {
      setData(key, before);
      tell(wrong(err, fail || "Couldn't change that. Try again."));
      return false;
    }
  };
  const favourite = () => change({ favorited: !mine.favorited }, () => api.favourite(about, !mine.favorited));
  const watchlist = () => change({ watchlisted: !mine.watchlisted }, () => api.watchlist(about, !mine.watchlisted), { done: mine.watchlisted ? 'Off your watchlist' : 'Saved to your watchlist' });

  const log = async (draft = {}) => {
    const clientId = v4(), saved = mine.watchlisted;
    const answer = await api.log({ ...about, movieRuntime: detail.runtime || undefined, clientId, ...draft, rating: draft.stars || undefined, stars: undefined });
    await reload();
    tell(draft.watchedAt ? 'Saved to your diary' : 'Logged today', {
      back: async () => {
        try {
          await api.undo(about.movieId, clientId);
          if (saved) await api.watchlist(about, true);
        } catch (err) {
          tell(wrong(err, "Couldn't undo that. Try again."));
        }
        reload();
      },
      extra: answer.playId && ['Rate it', () => setSheet({ play: { id: answer.playId, watchedAt: new Date().toISOString() } })],
    });
  };
  const press = async () => {
    if (saving) return;
    setSaving(true);
    try { await log(); } catch (err) { tell(wrong(err, "Couldn't log that. Try again.")); }
    setSaving(false);
  };
  const remove = async (play) => {
    try { await diary.remove({ kind: 'film', id: idOf(play) }); tell('Taken out of your diary'); } catch (err) { tell(wrong(err, "Couldn't remove that. Try again.")); }
    reload();
  };

  return (
    <div style={{ paddingBottom: 110 }}>
      <Back />
      <TitleScreen kind="movie" id={id} known={known} detail={detail} />
      <div className="wrap">
        <div className="tt">
          <div><h1>{title || <Bone w="60%" h={64} />}</h1><p className="m" style={{ marginTop: 10 }}>{facts || '\u00a0'}</p></div>
          {count > 0 && last && (
            <button type="button" className="rt" onClick={() => setSheet({ play: last })} aria-label={stars ? `Your rating, ${stars}. Change it` : 'Rate this film'}>
              <Seats rating={stars} size={30} />{!stars && <span className="m c">Rate it</span>}
            </button>
          )}
        </div>
        {!detail || !mine ? (error && detail ? <Failed retry={reload} /> : <Loading><div className="tcols"><Bone h={140} /><Bone h={180} /></div></Loading>) : (
          <>
            {error && <Stale retry={reload} />}
            <div className="tcols">
              <div className="about">
                <Story text={detail.overview} />
                <div className="acts">
                  {!waiting && <button type="button" className="pill" disabled={saving} onClick={press}><Tick aria-hidden="true" />{count ? 'Watched again' : 'Watched'}</button>}
                  <button type="button" className="pill soft icon" aria-pressed={mine.favorited} aria-label="Favourite" onClick={favourite}><Heart aria-hidden="true" /></button>
                  <button type="button" className="pill soft" aria-pressed={mine.watchlisted} onClick={watchlist}><Bookmark aria-hidden="true" />{mine.watchlisted ? 'On your watchlist' : 'Watchlist'}</button>
                  <button type="button" className="pill soft icon" aria-label="Share" onClick={() => setSheet('share')}><ShareIcon aria-hidden="true" /></button>
                </div>
                <Trailer detail={detail} />
              </div>
              <div>
                {count > 0 ? (
                  <section>
                    <h2 className="heading" style={{ marginBottom: 6 }}>{seenLine(count)}</h2>
                    <ul>
                      {(all ? plays : plays.slice(0, 4)).map((play) => (
                        <li key={idOf(play)}>
                          <button type="button" className="line" style={{ alignItems: 'flex-start' }} onClick={() => setSheet({ play })}>
                            <span className="grow"><b className="b">{friendlyDay(play.watchedAt)}</b><span className="m c note" style={{ display: 'block', marginTop: 2 }}>{play.note || (play.isRewatch ? 'Add a note' : 'First time')}</span></span>
                            {play.rating ? <Seats rating={play.rating / 2} size={15} /> : <span className="link c">Rate it</span>}
                          </button>
                        </li>
                      ))}
                    </ul>
                    {plays.length > 4 && !all && <button type="button" className="link" style={{ marginTop: 10 }} onClick={() => setAll(true)}>Show all {plays.length}</button>}
                  </section>
                ) : !waiting && (
                  <section className="two">
                    <h2 className="heading">Seen it before?</h2>
                    <p className="m" style={{ margin: '4px 0 14px' }}>Pick the day, rate it, and leave a line to remember it by.</p>
                    <button type="button" className="pill small soft" style={{ background: 'var(--ground)' }} onClick={() => setSheet('new')}>Rate and note</button>
                  </section>
                )}
                <div className="about"><Facts kind="movie" id={id} detail={detail} /></div>
              </div>
            </div>
            <People kind="movie" detail={detail} />
            <MoreLike kind="movie" detail={detail} />
          </>
        )}
      </div>
      {sheet === 'new' && <LogSheet isNew title={title} detail={year} poster={detail.poster_path} onSave={log} onClose={() => setSheet(null)} />}
      {sheet === 'share' && <Share of={{ kind: 'film', detail, watched: last }} onClose={() => setSheet(null)} />}
      {sheet?.remove && <ConfirmRemove log={sheet.remove} onYes={() => remove(sheet.remove)} onClose={() => setSheet(null)} />}
      {sheet?.play && (
        <LogSheet
          key={idOf(sheet.play)} title={title} detail={sheet.play.watchedAt ? `Watched ${friendlyDay(sheet.play.watchedAt).replace(/^[TY]/, (c) => c.toLowerCase())}` : 'Before Marquee'} poster={detail.poster_path}
          log={{ stars: (sheet.play.rating || 0) / 2, note: sheet.play.note, watchedAt: sheet.play.watchedAt }}
          onSave={async ({ stars: s, ...rest }) => { await api.editPlay({ playId: idOf(sheet.play), ...rest, rating: s || null }); await reload(); }}
          more={[['Take it out of your diary', () => (losesWords(sheet.play) ? setSheet({ remove: sheet.play }) : remove(sheet.play))]]} onClose={() => setSheet(null)}
        />
      )}
    </div>
  );
}
