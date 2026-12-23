/**
 * What You and Stats draw: a seat for every night, the same night in other years,
 * genres year by year, and everyone else's score for what you rated.
 * Pure: works on rows the dashboard already loaded.
 */
const { addDaysToKey } = require('./statsCalendar');
const { filmRuntimeMinutes } = require('./mediaMeta');
const { makeStamper } = require('./statsRanges');
const { MAX_NIGHT_MINUTES, MAX_NIGHT_PLAYS } = require('./lobbyDiaryStats');

const NAMED_GENRES = 5;
const NAMES_A_DAY = 3;
const OTHER_YEARS = 6;

/** TMDB names the same genre differently for shows and films. */
const GENRE_NAMES = {
  'Science Fiction': 'Sci-Fi & Fantasy',
  Fantasy: 'Sci-Fi & Fantasy',
  Action: 'Action & Adventure',
  Adventure: 'Action & Adventure',
  War: 'War & Politics',
};

function monthsBetween(first, last) {
  return (Number(last.slice(0, 4)) - Number(first.slice(0, 4))) * 12 + Number(last.slice(5, 7)) - Number(first.slice(5, 7));
}

function buildHouse({ episodePlays, rawFilms, films, tracks, filmMetaMap, tvMetaMap, timeZone, bounds }) {
  const today = bounds.todayKey;
  const year = Number(today.slice(0, 4));
  const start = `${year - 1}-01-01`;
  const stamp = makeStamper(timeZone);
  const trackById = new Map(tracks.map((t) => [String(t.tvId), t]));

  // Every dated log as one shape. Undated ones and any dated tomorrow have no seat.
  const plays = [];
  for (const row of episodePlays) {
    const track = trackById.get(String(row.tvId));
    plays.push({
      day: stamp(row.watchedAt)?.key, kind: 'tv', id: String(row.tvId), mins: row.runtimeMinutes || 0,
      title: track?.tvTitle || null, poster: track?.tvPosterImage || null,
    });
  }
  for (const row of rawFilms) {
    plays.push({
      day: stamp(row.watchedAt)?.key, kind: 'movie', id: String(row.movieId), mins: filmRuntimeMinutes(row),
      title: row.movieTitle || null, poster: row.moviePosterImage || null,
    });
  }

  const byDay = new Map();
  let firstDay = null;
  for (const play of plays) {
    if (!play.day || play.day > today) continue;
    if (!firstDay || play.day < firstDay) firstDay = play.day;
    let day = byDay.get(play.day);
    if (!day) byDay.set(play.day, (day = { mins: 0, plays: 0, titles: new Map() }));
    day.mins += play.mins;
    day.plays += 1;
    const key = play.kind + play.id;
    const title = day.titles.get(key) || { ...play, mins: 0, episodes: 0 };
    title.mins += play.mins;
    title.episodes += play.kind === 'tv' ? 1 : 0;
    day.titles.set(key, title);
  }
  const longestFirst = (day) => [...day.titles.values()].filter((t) => t.title).sort((a, b) => b.mins - a.mins);

  const mins = [];
  const names = {};
  // In early January this week's seats still reach into December.
  const named = bounds.weekStart < bounds.yearStart ? bounds.weekStart : bounds.yearStart;
  for (let key = start; key <= today; key = addDaysToKey(key, 1)) {
    const day = byDay.get(key);
    mins.push(day?.mins || 0);
    if (day && key >= named) {
      const titles = longestFirst(day).slice(0, NAMES_A_DAY).map((t) => t.title);
      if (titles.length) names[key] = titles;
    }
  }

  let months = null;
  if (firstDay) {
    months = { start: firstDay.slice(0, 7), mins: new Array(monthsBetween(firstDay, today) + 1).fill(0) };
    for (const [key, day] of byDay) months.mins[monthsBetween(firstDay, key)] += day.mins;
  }

  const then = [];
  for (let y = year - 1; firstDay && y >= Number(firstDay.slice(0, 4)) && then.length < OTHER_YEARS; y -= 1) {
    const date = `${y}${today.slice(4)}`;
    const day = byDay.get(date);
    // Hundreds of logs on one day is an import, not a night anyone lived.
    if (!day || day.mins > MAX_NIGHT_MINUTES || day.plays > MAX_NIGHT_PLAYS) continue;
    const best = longestFirst(day)[0];
    if (best) then.push({ date, kind: best.kind, id: best.id, title: best.title, poster: best.poster, episodes: best.episodes, mins: best.mins });
  }

  const everyone = {};
  const score = (key, row, meta) => {
    const average = Number(meta?.voteAverage);
    if (Number(row.rating) > 0 && average > 0) everyone[key] = Math.round(average * 10) / 10;
  };
  for (const f of films) score(`movie${f.movieId}`, f, filmMetaMap.get(String(f.movieId)));
  for (const t of tracks) score(`tv${t.tvId}`, t, tvMetaMap.get(String(t.tvId)));

  return { today, days: { start, mins }, names, months, then, genres: genreYears(byDay, year, filmMetaMap, tvMetaMap), everyone };
}

function genreYears(byDay, thisYear, filmMetaMap, tvMetaMap) {
  const years = new Map();
  const overall = new Map();
  for (const [key, day] of byDay) {
    const y = Number(key.slice(0, 4));
    for (const title of day.titles.values()) {
      const meta = (title.kind === 'tv' ? tvMetaMap : filmMetaMap).get(title.id);
      const genres = [...new Set((meta?.genres || []).map((g) => GENRE_NAMES[g.name] || g.name).filter(Boolean))];
      if (!genres.length || !title.mins) continue;
      if (!years.has(y)) years.set(y, { year: y, mins: 0, by: {} });
      const row = years.get(y);
      row.mins += title.mins;
      for (const name of genres) {
        const share = title.mins / genres.length;
        row.by[name] = (row.by[name] || 0) + share;
        overall.set(name, (overall.get(name) || 0) + share);
      }
    }
  }
  if (!years.size) return [];
  const named = [...overall].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1)).slice(0, NAMED_GENRES).map(([name]) => name);
  const rows = [];
  for (let y = Math.min(...years.keys()); y <= thisYear; y += 1) {
    const row = years.get(y) || { year: y, mins: 0, by: {} };
    const by = {};
    for (const name of named) if (row.by[name]) by[name] = Math.round(row.by[name]);
    rows.push({ year: y, mins: row.mins, by });
  }
  return rows;
}

module.exports = { buildHouse };
