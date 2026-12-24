const mongoose = require('mongoose');
const Schema = mongoose.Schema;

const ImportJob = new Schema(
  {
    userFrom: { type: Schema.ObjectId, ref: 'User', required: true },
    status: {
      type: String,
      enum: ['queued', 'processing', 'completed', 'failed'],
      default: 'queued',
    },
    phase: { type: String, default: 'queued' },
    /** Which app the file came from: letterboxd, trakt, simkl, imdb or tvtime. */
    source: String,
    /** Across the whole import, so a bar only ever moves forward. */
    progress: {
      phase: String,
      done: { type: Number, default: 0 },
      total: { type: Number, default: 0 },
      titles: { type: Number, default: 0 },
    },
    summary: {
      type: { titles: Number, minutes: Number, earliestYear: Number, unmatched: [String], shortened: Number },
      default: undefined,
    },
    report: { type: Schema.Types.Mixed },
    errorMessage: { type: String },
    startedAt: { type: Date },
    finishedAt: { type: Date },
  },
  { timestamps: true }
);

ImportJob.index({ userFrom: 1, createdAt: -1 });

module.exports = mongoose.model('ImportJob', ImportJob);
