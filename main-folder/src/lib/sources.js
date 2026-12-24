import { number, plural } from './words';

/** The apps a history can come from. The server works out which one a file is from; this is only how to get it. */
export const SOURCES = [
  {
    id: 'letterboxd', name: 'Letterboxd', brings: 'Films, ratings, reviews, watchlist', page: 'https://letterboxd.com/settings/data/',
    steps: ['On Letterboxd, open Settings, then Data.', 'Choose Export your data. A .zip file downloads.', 'Come back here and choose that file.'],
    note: 'Diary entries keep their days. Films you only marked as watched come in without one. Lists and tags stay behind.',
  },
  {
    id: 'trakt', name: 'Trakt', brings: 'Shows, films, ratings, watchlist', page: 'https://trakt.tv/settings/data',
    steps: ['On Trakt, open Settings, then Data.', "Ask for an export. It's free, and comes as a .zip file.", 'Come back here and choose that file.'],
    note: 'Every play keeps its day, and repeats become rewatches. Lists and comments stay behind.',
  },
  {
    id: 'simkl', name: 'Simkl', brings: 'Shows, films, ratings, watchlist', page: 'https://simkl.com/apps/backup/',
    steps: ['On Simkl, open Apps, then Export.', 'Pick the .zip with a .json file inside. Free accounts get one every 30 days.', 'Come back here and choose that file.'],
    note: "Simkl doesn't say when you saw each episode of a finished show, so those come in without a day.",
  },
  {
    id: 'imdb', name: 'IMDb', brings: 'Ratings and watchlist', page: 'https://www.imdb.com/list/ratings',
    steps: ['On IMDb, open Your ratings.', 'Open the menu with three dots and choose Export. Do the same on your watchlist if you keep one.', 'Come back here and choose the files, both at once if you have two.'],
    note: 'IMDb knows when you rated something, not when you watched it, so these come in without a day.',
  },
  {
    id: 'tvtime', name: 'TV Time', brings: 'A file you saved before it closed',
    steps: ['Find the file you saved. It might be a .zip they emailed you, or .csv or .json files.', 'Choose it here. If there are several, choose them all at once.'],
    note: "TV Time closed in July 2026, so there's no way to ask for a new file now.",
  },
];

const MOST = 50 * 1024 * 1024;

/** Why these can't be sent, or nothing. The server looks inside; this only saves sending a photo. */
export function problemWith(files) {
  if (!files.length || !files.every((f) => /\.(zip|csv|json)$/i.test(f.name))) return "We couldn't read that file. Choose the one you got from Letterboxd, Trakt, Simkl, IMDb or TV Time, just as it came.";
  return files.reduce((sum, f) => sum + f.size, 0) > MOST ? "That's over 50 MB, which is more than we can take." : '';
}

/** Files worth sending from a folder a browser unzipped. */
export const usable = (path) => /\.(csv|json|zip)$/i.test(path) && !/(^|\/)(deleted|orphaned|__MACOSX)\//i.test(path);

/** What came in, in a sentence. */
export function result({ titles, minutes, earliestYear, shortened }) {
  const hours = Math.floor(minutes / 60), all = [plural(titles, 'title'), hours > 0 && plural(hours, 'hour')].filter(Boolean).join(' and ');
  const cut = shortened > 0 ? ` ${shortened === 1 ? 'One long review was' : `${number(shortened)} long reviews were`} cut to 500 characters.` : '';
  return `${all} ${titles === 1 && !hours ? 'is' : 'are'} in your diary${earliestYear ? `, going back to ${earliestYear}` : ''}.${cut}`;
}
