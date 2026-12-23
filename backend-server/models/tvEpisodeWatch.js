const mongoose = require('mongoose');
const Schema = mongoose.Schema;

const TvEpisodeWatch = new Schema(
  {
    userFrom: { type: Schema.ObjectId, ref: 'User', required: true },
    tvId: { type: String, required: true },
    seasonNumber: { type: Number, required: true },
    episodeNumber: { type: Number, required: true },
    tmdbEpisodeId: String,
    episodeName: String,
    runtimeMinutes: { type: Number, default: 0 },
    watchedAt: { type: Date, default: Date.now },
    rating: { type: Number, min: 1, max: 10, default: null },
    /** The phone's own id for this log, so its undo never removes someone else's. */
    clientId: String,
    // The user's note about this episode (up to 500 characters).
    note: { type: String, maxlength: 4000, default: '' },
  },
  { timestamps: true }
);

TvEpisodeWatch.index(
  { userFrom: 1, tvId: 1, seasonNumber: 1, episodeNumber: 1 },
  { unique: true }
);
TvEpisodeWatch.index({ userFrom: 1, watchedAt: -1 });

module.exports = mongoose.model('TvEpisodeWatch', TvEpisodeWatch);
