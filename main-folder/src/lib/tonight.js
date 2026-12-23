import { episodeLine } from './words';
import { minutesOf, nextOf, rowState } from './home';

/** How close to the time you chose counts as a good fit. */
const BAND = 15;
export const NO_LIMIT = 180;

/** What you could finish tonight: shows by when you last watched, then films by when you saved them. */
export function candidates(feed, now = new Date()) {
  const shows = (feed.upNext || []).filter((item) => {
    const { watchedEpisodeCount: seen = 0, airedEpisodeCount: aired } = item.track;
    // With no date, and everything that's out already watched, the next one isn't out.
    return rowState(item, now).log && minutesOf(item) && (item.nextAirDate || !aired || seen < aired);
  }).map((item) => ({
    key: `tv${item.track.tvId}`, kind: 'tv', id: item.track.tvId, title: item.track.tvTitle || 'Show', poster: item.track.tvPosterImage,
    backdrop: item.track.tvBackdropImage, detail: episodeLine(nextOf(item.track)), minutes: minutesOf(item), item,
  }));
  const films = (feed.watchlist?.films || []).filter((f) => Number(f.runtime) > 0).map((f) => ({
    key: `movie${f.movieId}`, kind: 'movie', id: String(f.movieId), title: f.movieTitle || 'Film', poster: f.moviePosterImage,
    detail: 'Film, on your watchlist', minutes: Number(f.runtime), film: f,
  }));
  return [...shows, ...films];
}

/** A show that fits closely, then a film that does, then the longest thing that fits at all. */
export function pick(minutes, all) {
  const free = minutes >= NO_LIMIT;
  const fits = free ? all : all.filter((c) => c.minutes <= minutes);
  const close = free ? all : fits.filter((c) => c.minutes >= minutes - BAND);
  const longest = free ? fits : [...fits].sort((a, b) => b.minutes - a.minutes);
  const best = close.find((c) => c.kind === 'tv') || close[0] || longest[0] || null;
  return {
    best,
    also: longest.filter((c) => c !== best).slice(0, 3),
    count: fits.length,
    quickest: all.reduce((a, b) => (a && a.minutes <= b.minutes ? a : b), null),
  };
}
