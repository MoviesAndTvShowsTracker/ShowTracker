/** Newest watch first. One on no particular day is older than any day, however lately it was saved. */
function newestFirst(a, b) {
  const saved = (p) => new Date(p.updatedAt || p.createdAt || 0).getTime();
  return new Date(b.watchedAt || 0) - new Date(a.watchedAt || 0)
    || (a.watchedAt ? 0 : saved(b) - saved(a))
    || String(b._id).localeCompare(String(a._id));
}

/** Keep one Watch row per movieId: the newest. */
function dedupeFilms(films) {
  const byId = new Map();
  for (const film of films) {
    const prev = byId.get(String(film.movieId));
    if (!prev || newestFirst(film, prev) <= 0) byId.set(String(film.movieId), film);
  }
  return [...byId.values()];
}

module.exports = { dedupeFilms, newestFirst };
