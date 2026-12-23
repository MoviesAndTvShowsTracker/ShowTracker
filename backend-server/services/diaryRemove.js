const mongoose = require('mongoose');
const Watch = require('../models/watch');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const TvRewatchEpisode = require('../models/tvRewatchEpisode');
const { findTracking } = require('./tvTrackingService');
const { removePlay } = require('./filmWatchService');
const { removeFirstWatch, removeRewatch } = require('./tvRewatchService');

const REWATCH = 'rewatch-';

function notFound() {
  return Object.assign(new Error('That log is already gone.'), { status: 404 });
}

/** The user's own row with this id, or a 404. */
async function own(model, userId, id) {
  const row = typeof id === 'string' && mongoose.isValidObjectId(id) ? await model.findOne({ _id: id, userFrom: userId }).lean() : null;
  if (!row) throw notFound();
  return row;
}

/** Removes exactly the log you picked, by the id the diary gave it. Other watches of the same title stay. */
async function removeLog(userId, { kind, id }) {
  if (kind === 'film') {
    const play = await own(Watch, userId, id);
    return { movieId: play.movieId, ...(await removePlay(userId, play)) };
  }
  if (typeof id === 'string' && id.startsWith(REWATCH)) {
    const row = await own(TvRewatchEpisode, userId, id.slice(REWATCH.length));
    return { tracking: await removeRewatch(userId, await findTracking(userId, row.tvId), row) };
  }
  const row = await own(TvEpisodeWatch, userId, id);
  const tracking = await findTracking(userId, row.tvId);
  const { seasonNumber, episodeNumber } = row;
  const again = await TvRewatchEpisode.countDocuments({ userFrom: userId, tvId: String(row.tvId), seasonNumber, episodeNumber });
  if (again) {
    // Seen again since, so it still counts as seen. Only this night leaves the diary.
    await TvEpisodeWatch.updateOne({ _id: row._id, userFrom: userId }, { $set: { watchedAt: null, note: '', rating: null } });
    return { tracking };
  }
  return { tracking: await removeFirstWatch(userId, row.tvId, tracking, row) };
}

module.exports = { removeLog };
