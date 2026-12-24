/** Works out which app some files came from by looking inside them, and reads them. */
const fs = require('fs');
const { parseCsv } = require('../../scripts/tvtime-lib');
const { PRIVACY } = require('./tvtime');

// Simkl and TV Time first: their files can't be mistaken for anyone else's.
const READERS = ['simkl', 'tvtime', 'trakt', 'imdb', 'letterboxd'].map((name) => require(`./${name}`));

const UNKNOWN = "We couldn't read that file. Choose the one you got from Letterboxd, Trakt, Simkl, IMDb or TV Time, just as it came.";

/** "watchlist (1).csv" and "history-2.json" are still a watchlist and a history. */
const baseOf = (name) => name.toLowerCase().split('/').pop().replace(/([ _-]?\(\d+\)|[ _-]\d+)(?=\.\w+$)/, '');

const WANTED = [
  /^(diary|watched|ratings|watchlist|reviews)\.csv$/,
  /^likes\/films\.csv$/,
  // Trakt
  /^(watched|history|ratings|watchlist|favorites)[-\w]*\.json$/,
  /^(watched|ratings|lists)\/(history|movies|shows|episodes|watchlist|favorites)[-\w]*\.json$/,
  /^lists-(watchlist|favorites)[-\w]*\.json$/,
  /^simklbackup.*\.json$/,
  /^tvtime-(series|movies).*\.(csv|json)$/,
  /^(activity_history|tv-time-export)\.csv$/,
  /^shows\.json$/,
];

/** The only files ever taken out of a zip. */
function isWanted(path) {
  const parts = path.toLowerCase().split('/');
  const base = baseOf(path);
  const folder = parts.at(-2);
  if (!base || base.startsWith('._') || ['__macosx', 'deleted', 'orphaned'].includes(folder)) return false;
  if (PRIVACY.includes(base)) return true;
  if (folder && WANTED.some((name) => name.test(`${folder}/${base}`))) return true;
  return folder !== 'likes' && WANTED.some((name) => name.test(base));
}

/** One file, read once and only if someone asks. */
function openFile({ name, file, text = () => fs.readFileSync(file, 'utf8') }) {
  const once = (fn) => { let value, done = false; return () => { if (!done) { value = fn(); done = true; } return value; }; };
  const body = once(() => text().replace(/^\uFEFF/, ''));
  const isJson = once(() => /^\s*[[{]/.test(body()));
  const rows = once(() => (isJson() ? [] : parseCsv(body())));
  const columns = once(() => new Set(Object.keys(rows()[0] || {})));
  return {
    base: baseOf(name),
    rows,
    json: once(() => { try { return isJson() ? JSON.parse(body()) : null; } catch { return null; } }),
    has: (...wanted) => wanted.every((column) => columns().has(column)),
  };
}

/** Everything in these files, in one shape. Throws a 400 people can read when they aren't from an app we know. */
function readHaul(files, { timeZone }) {
  const opened = files.map(openFile);
  for (const reader of READERS) {
    const mine = opened.filter(reader.matches);
    if (!mine.length) continue;
    const haul = reader.read(mine, { timeZone });
    if (!haul.isEmpty) return haul;
  }
  throw Object.assign(new Error(UNKNOWN), { status: 400 });
}

module.exports = { readHaul, isWanted, UNKNOWN };
