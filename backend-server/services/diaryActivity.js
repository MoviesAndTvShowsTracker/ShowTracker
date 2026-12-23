const Watch = require('../models/watch');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const TvShowTracking = require('../models/tvShowTracking');
const { recentRewatchActivity } = require('./tvRewatchService');
const { zonedMidnightUtc } = require('./statsCalendar');

/** Enough for any real month, and a stop for a broken one. */
const MONTH_LIMIT = 2000;

/** The first and last moment of YYYY-MM in the user's timezone. Null when it isn't a month. */
function monthRange(raw, timeZone) {
  const match = typeof raw === 'string' && raw.match(/^(\d{4})-(0[1-9]|1[0-2])$/);
  if (!match) return null;
  const next = Number(match[2]) === 12 ? `${Number(match[1]) + 1}-01` : `${match[1]}-${String(Number(match[2]) + 1).padStart(2, '0')}`;
  return { from: zonedMidnightUtc(`${raw}-01`, timeZone), to: zonedMidnightUtc(`${next}-01`, timeZone) };
}

/** Films and episodes the user logged, newest first: the last few, or all of one month. */
async function buildActivity(userId, count, month = null) {
  const limit = month ? MONTH_LIMIT : count;
  // Episodes from before Marquee have no date, so they never happened "recently".
  const watchedAt = month ? { $gte: month.from, $lt: month.to } : { $ne: null };
  const [films, episodes, rewatchEpisodes] = await Promise.all([
    Watch.find(month ? { userFrom: userId, watchedAt } : { userFrom: userId })
      .sort({ watchedAt: -1, updatedAt: -1 })
      .limit(limit)
      .lean(),
    TvEpisodeWatch.find({ userFrom: userId, watchedAt })
      .sort({ watchedAt: -1, updatedAt: -1 })
      .limit(limit)
      .lean(),
    recentRewatchActivity(userId, limit, watchedAt),
  ]);

  const tvIds = [
    ...new Set(
      [...episodes, ...rewatchEpisodes].map((e) => e.tvId).filter(Boolean)
    ),
  ];
  const tracks = tvIds.length
    ? await TvShowTracking.find({ userFrom: userId, tvId: { $in: tvIds } }).lean()
    : [];
  const titleByTv = Object.fromEntries(
    tracks.map((t) => [String(t.tvId), t.tvTitle || t.tvName || null])
  );
  const posterByTv = Object.fromEntries(
    tracks.map((t) => [String(t.tvId), t.tvPosterImage || t.tvPost || null])
  );

  const items = [
    ...films.map((f) => ({
      kind: 'film',
      id: String(f._id),
      mediaId: f.movieId,
      title: f.movieTitle || 'Film',
      posterPath: f.moviePosterImage || f.movieImage || null,
      subtitle: f.isRewatch ? 'Rewatch' : null,
      isRewatch: Boolean(f.isRewatch),
      watchedAt: f.watchedAt || f.updatedAt || f.createdAt,
      rating: f.rating ?? null,
      note: f.note || null,
    })),
    ...episodes.map((e) => ({
      kind: 'episode',
      id: String(e._id),
      mediaId: e.tvId,
      title: titleByTv[String(e.tvId)] || 'Show',
      posterPath: posterByTv[String(e.tvId)] || null,
      subtitle: `S${e.seasonNumber}E${e.episodeNumber}${e.episodeName ? ` · ${e.episodeName}` : ''}`,
      seasonNumber: e.seasonNumber,
      episodeNumber: e.episodeNumber,
      episodeName: e.episodeName || null,
      isRewatch: false,
      watchedAt: e.watchedAt,
      rating: e.rating ?? null,
      note: e.note || null,
    })),
    ...rewatchEpisodes.map((e) => ({
      kind: 'episode',
      id: `rewatch-${String(e._id)}`,
      mediaId: e.tvId,
      title: titleByTv[String(e.tvId)] || 'Show',
      posterPath: posterByTv[String(e.tvId)] || null,
      subtitle: `Rewatch · S${e.seasonNumber}E${e.episodeNumber}${
        e.episodeName ? ` · ${e.episodeName}` : ''
      }`,
      seasonNumber: e.seasonNumber,
      episodeNumber: e.episodeNumber,
      episodeName: e.episodeName || null,
      isRewatch: true,
      watchedAt: e.watchedAt,
      rating: e.rating ?? null,
    })),
  ]
    .filter((item) => item.watchedAt)
    .sort((a, b) => new Date(b.watchedAt) - new Date(a.watchedAt))
    .slice(0, limit);
  return items;
}

module.exports = { buildActivity, monthRange };
