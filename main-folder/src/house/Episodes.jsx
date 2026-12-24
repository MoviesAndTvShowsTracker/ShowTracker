import { useRef } from 'react';
import { airsOn } from '../lib/dates';
import { aired, keyOf, realSeasons, watchedIn } from '../lib/show';
import { clamp } from '../lib/words';
import { track, still } from './motion';
import { Bone, Check, Failed } from './parts';
import { Seats } from './Seats';

/** One bar a season, as tall as it is long, filled as far as you've got. Slide along it. */
export function SeasonStrip({ model, state }) {
  const seasons = realSeasons(state.seasons), most = Math.max(...seasons.map((s) => s.count));
  const now = useRef();
  now.current = state.season;
  const choose = (n) => { if (n !== now.current) { now.current = n; model.choose(n); } };
  const special = state.seasons.find((s) => s.number === 0 && s.count);
  const done = seasons.findIndex((s) => s.number === state.finished?.season);
  if (seasons.length < 2 && !special) return null;
  return (
    <div>
      {seasons.length > 1 && (
        <div className="strip" style={{ maxWidth: seasons.length * 84 }} {...track((v) => choose(seasons[Math.min(seasons.length - 1, Math.floor(v * seasons.length))].number))}>
          {seasons.map((s, i) => {
            const seen = Math.min(s.count, watchedIn(state.log, s.number));
            return (
              <button key={s.number} type="button" aria-pressed={s.number === state.season} aria-label={`Season ${s.number}, ${seen} of ${s.count} watched`} onClick={() => choose(s.number)}>
                <span
                  key={state.finished?.at} className={`bone1 ${done >= 0 && !still() ? 'wave' : ''}`}
                  style={{ height: 30 + (58 * s.count) / most, '--f': seen / s.count, animationDelay: `${Math.abs(i - done) * 35}ms` }}
                />
                <u />
              </button>
            );
          })}
        </div>
      )}
      {special && (
        <button type="button" className="chip" style={{ marginLeft: -12 }} aria-pressed={state.season === 0} onClick={() => choose(state.season === 0 ? seasons[seasons.length - 1].number : 0)}>Specials</button>
      )}
    </div>
  );
}

/** The episodes of the season you've slid to. `limit` keeps a few round the next one. */
export function EpisodeList({ model, state, limit, seenBy, name }) {
  const { season, log, seasons } = state, all = state.episodes[season], info = seasons.find((s) => s.number === season), { next } = model;
  const title = season === 0 ? 'Specials' : (info?.name || `Season ${season}`);
  if (!all && state.missing.includes(season)) return <Failed title="Those episodes didn't load." retry={() => model.fetch(season)} />;
  const from = limit && all ? clamp(all.findIndex((e) => !log.watched.has(keyOf(e))) - 2, 0, Math.max(0, all.length - limit)) : 0;
  return (
    <div>
      <div className="between" style={{ padding: '14px 0 6px' }}>
        <h2 className="section">{title}</h2>
        <span className="m c num">{info ? `${Math.min(info.count, watchedIn(log, season))} of ${info.count}` : ''}</span>
      </div>
      {!all && Array.from({ length: 6 }, (_, i) => <Bone key={i} h={44} r={14} style={{ margin: '10px 0' }} />)}
      <ol>
        {(all || []).slice(from, limit ? from + limit : undefined).map((ep) => {
          const key = keyOf(ep), seen = log.watched.has(key), isNext = next && key === `${next.season}-${next.episode}`, out = aired(ep), stars = (log.ratings[key] || 0) / 2;
          const label = `Episode ${ep.episode_number}, ${ep.name}`, theirs = seenBy?.has(key) && !seen;
          return (
            <li key={key} className={`ep ${seen ? 'seen' : ''}`}>
              <span className="m num">{ep.episode_number}</span>
              <button type="button" className="name" onClick={() => model.set({ open: ep })} aria-label={`${label}. Rate and note`} disabled={Boolean(limit)} style={limit && { opacity: 1 }}>
                <b>{ep.name || `Episode ${ep.episode_number}`}</b>
                {(stars > 0 || log.notes[key] || log.plays[key] > 1 || theirs) && (
                  <span className="m c row" style={{ gap: 8 }}>
                    {stars > 0 && <Seats rating={stars} size={11} />}
                    {log.plays[key] > 1 && <span className="num">Seen {log.plays[key] === 2 ? 'twice' : `${log.plays[key]} times`}</span>}
                    {theirs && <span>{name}&apos;s seen it</span>}
                    {log.notes[key] && <span className="clip">{log.notes[key]}</span>}
                  </span>
                )}
              </button>
              {out
                ? <Check on={seen} next={isNext} label={seen ? `${label}, watched` : `Mark ${label} watched`} aria-pressed={seen} onClick={() => model.tap(ep)} />
                : <span className="m c">{ep.air_date ? airsOn(ep.air_date) : 'Soon'}</span>}
            </li>
          );
        })}
      </ol>
    </div>
  );
}
