/** An in-memory diary for tests: the real models, with their database calls answered from arrays. */
const models = {
  Watch: require('../models/watch'),
  Favorite: require('../models/favorite'),
  Watchlist: require('../models/moviewatchlist'),
  FavoriteTv: require('../models/favoritefortv'),
  TvWatchlist: require('../models/tvwatchlist'),
  TvWatch: require('../models/tvwatch'),
  Episode: require('../models/tvEpisodeWatch'),
  Track: require('../models/tvShowTracking'),
  Session: require('../models/tvRewatchSession'),
  RewatchEpisode: require('../models/tvRewatchEpisode'),
};
const UNIQUE = {
  Episode: ['userFrom', 'tvId', 'seasonNumber', 'episodeNumber'],
  Track: ['userFrom', 'tvId'],
  Session: ['userFrom', 'tvId', 'sessionNumber'],
  RewatchEpisode: ['userFrom', 'sessionId', 'seasonNumber', 'episodeNumber'],
};

let ids = 0;
const limit = { writesLeft: Infinity };
const db = {};

function spend() {
  if (limit.writesLeft <= 0) throw new Error('server stopped');
  limit.writesLeft -= 1;
}

for (const [name, model] of Object.entries(models)) {
  db[name] = [];
  const match = (q) => db[name].filter((r) => Object.entries(q).every(([k, v]) => String(r[k] ?? null) === String(v)));
  const query = (result) => ({ select: () => query(result), sort: () => query(result), lean: () => query(result), then: (ok, no) => Promise.resolve(result).then(ok, no) });
  const insert = (doc) => {
    const key = UNIQUE[name];
    if (key && match(Object.fromEntries(key.map((k) => [k, doc[k]]))).length) {
      throw Object.assign(new Error(`duplicate ${name}`), { code: 11000 });
    }
    const row = { _id: `${name}${(ids += 1)}`, ...doc };
    db[name].push(row);
    return row;
  };
  // The daily tidy-up asks for stale shows with $or and saves each one; it checks the dates itself.
  model.find = (q) => query(q.$or
    ? match({ userFrom: q.userFrom, status: q.status }).map((r) => ({ ...r, async save() { Object.assign(r, { status: this.status }); } }))
    : match(q).map((r) => ({ ...r })));
  model.findOne = (q) => query(match(q).map((r) => ({ ...r }))[0] || null);
  model.create = async (doc) => { spend(); return insert(doc); };
  model.insertMany = async (docs) => { spend(); return docs.map(insert); };
  model.deleteMany = async (q) => { db[name] = db[name].filter((r) => !match(q).includes(r)); return {}; };
  model.updateOne = async (q, update, options = {}) => {
    spend();
    const [row] = match(q);
    if (row) Object.assign(row, update.$set);
    else if (options.upsert) insert({ ...q, ...update.$set, ...update.$setOnInsert });
  };
  model.bulkWrite = async (ops) => {
    for (const { updateOne } of ops) await model.updateOne(updateOne.filter, updateOne.update);
  };
}

require('../models/userStatsCache').updateOne = async () => {};

module.exports = {
  db,
  limit,
  reset: () => { for (const name of Object.keys(db)) db[name] = []; limit.writesLeft = Infinity; },
  counts: () => Object.fromEntries(Object.entries(db).map(([k, v]) => [k, v.length])),
};
