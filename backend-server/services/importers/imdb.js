/** IMDb: Your ratings or Your watchlist, Export. One spreadsheet each, every line with its IMDb number. */
const { Haul, momentOf, score, rateFilm } = require('./haul');

const FILMS = new Set(['movie', 'tvmovie', 'video', 'short', 'tvshort', 'tvspecial', 'musicvideo']);
const SHOWS = new Set(['tvseries', 'tvminiseries']);

function read(files, { timeZone }) {
  const haul = new Haul('imdb');
  for (const file of files) {
    // Any IMDb list has these; the ratings file doesn't.
    const list = file.has('Position') || file.has('Created');
    for (const row of file.rows()) {
      const id = row.Const;
      const type = String(row['Title Type'] || 'movie').toLowerCase().replace(/[^a-z]/g, '');
      const rating = score(row['Your Rating']);
      if (!/^tt\d+$/.test(id) || (!list && !rating)) continue;
      const facts = { ids: { imdb: id }, name: row.Title, year: row.Year, runtime: row['Runtime (mins)'] };
      const ratedAt = momentOf(row['Date Rated'], timeZone);
      const at = momentOf(row.Created, timeZone);
      if (FILMS.has(type)) {
        const film = haul.film(id, facts);
        if (rating) rateFilm(film, rating, ratedAt);
        else haul.filmWatchlist.push({ key: id, at });
      } else if (SHOWS.has(type)) {
        const show = haul.show(id, facts);
        if (rating) show.rating = rating;
        else haul.showWatchlist.push({ key: id, at });
      } else if (type === 'tvepisode' && rating) {
        haul.looseEpisodes.push({ ids: { imdb: id }, name: row.Title, watchedAt: null, rating });
      }
    }
  }
  return haul;
}

module.exports = { matches: (file) => file.has('Const', 'Title'), read };
