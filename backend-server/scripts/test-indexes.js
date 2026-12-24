/* Per-user lists are indexed by user (and item), so a lookup never scans every user's rows. No DB. */
const assert = require('assert');

const cases = [
  ['../models/favorite', { userFrom: 1, movieId: 1 }],
  ['../models/favoritefortv', { userFrom: 1, tvId: 1 }],
  ['../models/moviewatchlist', { userFrom: 1, movieId: 1 }],
  ['../models/tvwatchlist', { userFrom: 1, tvId: 1 }],
];

for (const [path, key] of cases) {
  const model = require(path);
  const keys = model.schema.indexes().map(([fields]) => JSON.stringify(fields));
  assert.ok(keys.includes(JSON.stringify(key)), `${model.modelName} has ${JSON.stringify(key)}; has ${keys.join(' ')}`);
}

// Unique per person, and only for logs that carry an id, so older logs never clash.
const [, options] = require('../models/watch').schema.indexes().find(([f]) => 'clientId' in f) || [];
assert.deepStrictEqual(
  { unique: options?.unique, partial: options?.partialFilterExpression },
  { unique: true, partial: { clientId: { $type: 'string' } } }
);

// Marking an episode is an upsert on this key, so sending it twice leaves one row.
const episode = require('../models/tvEpisodeWatch').schema.indexes()
  .find(([f]) => 'episodeNumber' in f && 'userFrom' in f);
assert.deepStrictEqual(Object.keys(episode[0]), ['userFrom', 'tvId', 'seasonNumber', 'episodeNumber']);
assert.strictEqual(episode[1].unique, true);

// Nobody can be in two pairs, and an invite nobody took goes away by itself.
const pair = require('../models/pair').schema.indexes();
assert.strictEqual(pair.find(([f]) => 'people' in f)[1].unique, true);
assert.strictEqual(pair.find(([f]) => 'expiresAt' in f)[1].expireAfterSeconds, 0);

// One show's rewatches are read on every show page, and sign-in ignores case.
const has = (path, fields) => require(path).schema.indexes().find(([f]) => JSON.stringify(f) === JSON.stringify(fields));
assert.ok(has('../models/tvRewatchEpisode', { userFrom: 1, tvId: 1, seasonNumber: 1, episodeNumber: 1 }));
assert.strictEqual(require('../models/user').schema.indexes().find(([, o]) => o.name === 'email_any_case')[1].collation.strength, 2);

console.log('indexes: all passed');
