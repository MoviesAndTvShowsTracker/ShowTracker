/** Letterboxd: Settings, Data, Export your data. A zip of spreadsheets, films only, matched by name and year. */
const { Haul, momentOf, score, rateFilm } = require('./haul');
const { fitNote } = require('../../lib/diaryInput');

const keyOf = (row) => `${row.Name}|${row.Year}`.toLowerCase();

function kindOf(file) {
  if (!file.has('Letterboxd URI', 'Name')) return null;
  if (file.has('Review')) return 'reviews';
  if (file.has('Watched Date')) return 'diary';
  if (file.has('Rating')) return 'ratings';
  // The rest look the same inside, so their names decide.
  return ['watched', 'watchlist', 'films'].find((name) => file.base.startsWith(name)) || null;
}

function read(files, { timeZone }) {
  const haul = new Haul('letterboxd');
  const rows = (kind) => files.filter((f) => kindOf(f) === kind).flatMap((f) => f.rows()).filter((r) => r.Name);
  const filmOf = (row) => haul.film(keyOf(row), { name: row.Name, year: row.Year });
  const day = (text) => momentOf(text, timeZone);

  for (const row of rows('diary')) {
    filmOf(row).plays.push({ day: row['Watched Date'], watchedAt: day(row['Watched Date']), addedAt: day(row.Date), rating: score(row.Rating, 2) });
  }
  // Marked as seen, outside the diary: the date is when they marked it, not when they watched.
  for (const row of [...rows('watched'), ...rows('reviews')]) {
    const film = filmOf(row);
    if (!film.plays.length) film.plays.push({ day: row['Watched Date'], watchedAt: day(row['Watched Date']), addedAt: day(row.Date) });
  }
  for (const row of rows('ratings')) {
    const rating = score(row.Rating, 2);
    if (rating) rateFilm(filmOf(row), rating, day(row.Date));
  }
  for (const row of rows('reviews')) {
    const { plays } = filmOf(row);
    const play = plays.find((p) => p.day === row['Watched Date'] && !p.note) || plays.find((p) => !p.note);
    if (!play) continue;
    const { note, cut } = fitNote(row.Review);
    play.note = note;
    play.rating ??= score(row.Rating, 2);
    if (cut) haul.shortened += 1;
  }
  for (const row of rows('watchlist')) {
    filmOf(row);
    haul.filmWatchlist.push({ key: keyOf(row), at: day(row.Date) });
  }
  for (const row of rows('films')) {
    filmOf(row);
    haul.filmFavourites.push({ key: keyOf(row), at: day(row.Date) });
  }
  return haul;
}

module.exports = { matches: (file) => kindOf(file) !== null, read };
