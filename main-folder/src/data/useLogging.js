import { useRef, useState } from 'react';
import { film as filmApi, pair as pairApi, show as showApi, unsure, usePair, wrong } from './api';
import { peek, setData } from './cache';
import { v4 } from '../lib/id';
import { minutesOf, nextOf } from '../lib/home';
import { inStep } from '../lib/pair';
import { tell } from '../house/parts';
import LogSheet from '../house/LogSheet';
import { Who } from '../house/Together';

/** Logging straight from a list: what's next of a show, or a film. Give `sheets` a place on the page. */
export function useLogging() {
  const { data: pair } = usePair();
  const [asking, setAsking] = useState(null);
  const [rating, setRating] = useState(null);
  const [saving, setSaving] = useState({});
  const busy = useRef(new Set());

  /** A second press while the first is saving does nothing. */
  const once = async (key, work, fail) => {
    if (busy.current.has(key)) return;
    busy.current.add(key);
    setSaving((s) => ({ ...s, [key]: true }));
    try {
      await work();
    } catch (err) {
      tell(wrong(err, unsure(err) && err.response ? "We couldn't check that saved. Look again in a moment." : fail));
    }
    busy.current.delete(key);
    setSaving((s) => ({ ...s, [key]: false }));
  };

  const logShow = (item, both) => {
    const { track } = item, next = nextOf(track), title = track.tvTitle || 'that show', name = pair?.name;
    if (both === undefined && inStep(pair, track.tvId, next)) return setAsking(item);
    const where = { tvId: track.tvId, seasonNumber: next.season, episodeNumber: next.episode };
    const body = {
      ...where, episodeName: next.name || undefined, runtimeMinutes: minutesOf(item) || undefined, tvTitle: track.tvTitle, tvPosterImage: track.tvPosterImage, tvBackdropImage: track.tvBackdropImage,
      totalEpisodes: track.totalEpisodes, airedEpisodeCount: track.airedEpisodeCount, ...(both && { clientId: v4() }),
    };
    return once(`tv${track.tvId}`, async () => {
      const answer = both ? await pairApi.send('watched', body) : await showApi.mark(body);
      // The next one shows straight away; the fresh Home follows with the rest.
      if (answer.tracking) setData('home', (home) => home && { ...home, upNext: home.upNext.map((i) => (i.track.tvId === track.tvId ? { track: { ...i.track, ...answer.tracking }, nextAirDate: null, nextRuntime: null } : i)) });
      if (answer.added === false) return tell(`${title}, S${next.season} E${next.episode} was already in your diary`);
      const back = () => once(`tv${track.tvId}`, async () => {
        if (!both) return showApi.unmark(where);
        const undone = await pairApi.send('unwatched', { ...where, clientId: body.clientId });
        return undone.both || tell(`Taken out of yours. ${name}'s stays.`);
      }, "Couldn't undo that. Try again.");
      const rate = ['Rate it', () => setRating({ title, detail: `S${next.season} E${next.episode}${next.name ? `, ${next.name}` : ''}`, poster: track.tvPosterImage, save: ({ stars, ...rest }) => showApi.update({ ...where, ...rest, rating: stars || null }) })];
      return tell(both ? 'Logged for you both' : answer.tracking?.status === 'completed' ? `Finished ${title}` : `Logged ${title}, S${next.season} E${next.episode}`, { back, extra: rate });
    }, "Couldn't log that. Try again.");
  };

  const logFilm = (f) => once(`movie${f.movieId}`, async () => {
    const clientId = v4(), about = { movieId: String(f.movieId), movieTitle: f.movieTitle, moviePosterImage: f.moviePosterImage };
    const before = peek('home');
    setData('home', (home) => home && { ...home, watchlist: { ...home.watchlist, films: home.watchlist.films.filter((x) => String(x.movieId) !== about.movieId) } });
    let answer;
    try {
      answer = await filmApi.log({ ...about, movieRuntime: f.runtime, clientId });
    } catch (err) {
      setData('home', before);
      throw err;
    }
    tell(`Logged ${f.movieTitle || 'that film'}`, {
      back: () => once(`movie${f.movieId}`, async () => { await filmApi.undo(about.movieId, clientId); await filmApi.watchlist(about, true); }, "Couldn't undo that. Try again."),
      extra: answer.playId && ['Rate it', () => setRating({ title: f.movieTitle, detail: 'Film', poster: f.moviePosterImage, save: ({ stars, ...rest }) => filmApi.editPlay({ playId: answer.playId, ...rest, rating: stars || null }) })],
    });
  }, "Couldn't log that. Try again.");

  const next = asking && nextOf(asking.track);
  const sheets = (
    <>
      {asking && <Who name={pair.name} title={`${asking.track.tvTitle}, S${next.season} E${next.episode}`} onAnswer={(both) => logShow(asking, both)} onClose={() => setAsking(null)} />}
      {rating && <LogSheet title={rating.title} detail={rating.detail} poster={rating.poster} log={{ watchedAt: new Date().toISOString() }} onSave={rating.save} onClose={() => setRating(null)} />}
    </>
  );
  return { logShow, logFilm, saving, sheets, pair };
}
