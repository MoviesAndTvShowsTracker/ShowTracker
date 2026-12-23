const mongoose = require('mongoose');
const Schema = mongoose.Schema;

/** A show one or both have said yes to. Progress is only shown once both have. */
const PairShow = new Schema(
  {
    tvId: { type: String, required: true },
    title: String,
    poster: String,
    yes: [{ type: Schema.ObjectId, ref: 'User' }],
  },
  { _id: false }
);

/** One of you logged an episode in the other's diary. Kept until they've answered. */
const PairNews = new Schema({
  to: { type: Schema.ObjectId, required: true },
  by: { type: Schema.ObjectId, required: true },
  tvId: String,
  title: String,
  season: Number,
  episode: Number,
  clientId: String,
  /** What logging it changed for them, to put back if it's undone. */
  was: { status: String, queued: Schema.Types.Mixed },
  at: { type: Date, default: Date.now },
});

/**
 * Two people watching some shows together, or one waiting for the other to say yes.
 * Each keeps their own diary; this only says what they may see and write for each other.
 */
const Pair = new Schema(
  {
    people: [{ type: Schema.ObjectId, ref: 'User' }],
    /** Only while waiting. */
    code: String,
    expiresAt: Date,
    shows: [PairShow],
    news: [PairNews],
  },
  { timestamps: true }
);

// Unique across documents, so nobody can be in two pairs even when two requests race.
Pair.index({ people: 1 }, { unique: true });
Pair.index({ code: 1 }, { unique: true, partialFilterExpression: { code: { $type: 'string' } } });
// Invites nobody took clear themselves away. Joining removes the date.
Pair.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

module.exports = mongoose.model('Pair', Pair);
