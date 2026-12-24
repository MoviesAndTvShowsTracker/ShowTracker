/**
 * An in-memory stand-in for the few Mongoose model calls our services make, so routes can be
 * tested end to end without a database. Not a database: it knows only the operators used here
 * and throws on any other, and it does enforce unique indexes.
 */
const mongoose = require('mongoose');

const { Model } = mongoose;
const rows = new Map(); // model name -> [plain document]
const table = (model) => rows.get(model.modelName) || rows.set(model.modelName, []).get(model.modelName);

const flat = (v) => (v instanceof Date ? v.getTime() : v instanceof mongoose.Types.ObjectId ? String(v) : v);
let anyCase = false; // while a query with a collation runs
const text = (v) => (anyCase ? String(flat(v)).toLowerCase() : String(flat(v)));
const same = (a, b) => (a == null && b == null) || text(a) === text(b);
const list = (v) => (Array.isArray(v) ? v : [v]);

/** Every value at a dotted path, looking inside arrays. A number reads one place in an array. */
function values(doc, path) {
  let here = [doc];
  for (const key of path.split('.')) {
    here = here.flatMap((v) => {
      if (v == null) return [undefined];
      if (Array.isArray(v) && !/^\d+$/.test(key)) return v.map((x) => x?.[key]);
      return [v[key]];
    });
  }
  return here;
}

const TESTS = {
  $eq: (v, want) => (Array.isArray(v) ? v.some((x) => same(x, want)) : same(v, want)),
  $ne: (v, want) => !TESTS.$eq(v, want),
  $in: (v, want) => want.some((x) => TESTS.$eq(v, x)),
  $nin: (v, want) => !TESTS.$in(v, want),
  $gt: (v, want) => v != null && flat(v) > flat(want),
  $gte: (v, want) => v != null && flat(v) >= flat(want),
  $lt: (v, want) => v != null && flat(v) < flat(want),
  $exists: (v, want) => (v !== undefined) === want,
  $size: (v, want) => Array.isArray(v) && v.length === want,
  $elemMatch: (v, want) => list(v || []).some((x) => matches(x, want)),
  $regex: (v, want) => typeof v === 'string' && new RegExp(want, 'i').test(v),
  $options: () => true,
  $all: (v, want) => want.every((x) => TESTS.$eq(v, x)),
};

function matches(doc, query) {
  return Object.entries(query || {}).every(([path, want]) => {
    if (path === '$or') return want.some((q) => matches(doc, q));
    if (path === '$and') return want.every((q) => matches(doc, q));
    const found = values(doc, path);
    const isTest = want && typeof want === 'object' && Object.keys(want).some((k) => k.startsWith('$'));
    if (!isTest) return found.some((v) => TESTS.$eq(v, want));
    return Object.entries(want).every(([op, arg]) => {
      if (!TESTS[op]) throw new Error(`fake-mongo doesn't know ${op}`);
      return ['$ne', '$nin'].includes(op) ? found.every((v) => TESTS[op](v, arg)) : found.some((v) => TESTS[op](v, arg));
    });
  });
}

function change(doc, update, { inserting = false, arrayFilters = [] } = {}) {
  const plain = Object.keys(update).filter((k) => !k.startsWith('$'));
  const ops = { ...update, $set: { ...Object.fromEntries(plain.map((k) => [k, update[k]])), ...update.$set } };
  for (const op of Object.keys(ops)) {
    if (!op.startsWith('$')) continue;
    for (const [path, arg] of Object.entries(ops[op] || {})) {
      if (arg === undefined) continue;
      const named = path.match(/^(\w+)\.\$\[(\w*)\]\.(\w+)$/);
      const targets = named
        ? (doc[named[1]] || []).filter((x) => !named[2] || arrayFilters.every((f) => matches({ [named[2]]: x }, f))).map((x) => [x, named[3]])
        : [[doc, path]];
      for (const [to, key] of targets) {
        if (key.includes('.')) throw new Error(`fake-mongo doesn't know the path ${path}`);
        if (op === '$set' || (op === '$setOnInsert' && inserting)) to[key] = arg;
        else if (op === '$unset') delete to[key];
        else if (op === '$addToSet') { if (!TESTS.$eq(to[key] || [], arg)) to[key] = [...(to[key] || []), arg]; }
        else if (op === '$push') {
          to[key] = [...(to[key] || []), ...(arg?.$each || [arg])];
          if (arg?.$slice) to[key] = to[key].slice(arg.$slice);
        } else if (op === '$pull') {
          to[key] = (to[key] || []).filter((x) => !(arg && typeof arg === 'object' && !(arg instanceof mongoose.Types.ObjectId) ? matches(x, arg) : same(x, arg)));
        } else if (op !== '$setOnInsert') throw new Error(`fake-mongo doesn't know ${op}`);
      }
    }
  }
}

function checkUnique(model, doc) {
  for (const [fields, options] of model.schema.indexes()) {
    if (!options.unique) continue;
    const partial = options.partialFilterExpression;
    if (partial && !Object.entries(partial).every(([k, v]) => (v?.$type ? typeof doc[k] === v.$type : same(doc[k], v)))) continue;
    const clash = table(model).find((other) => !same(other._id, doc._id)
      && Object.keys(fields).every((k) => list(doc[k]).some((v) => v != null && TESTS.$eq(other[k], v))));
    if (clash) throw Object.assign(new Error('E11000 duplicate key'), { code: 11000 });
  }
}

const full = (model, raw) => new model(raw).toObject();
const copy = (model, raw) => model.hydrate(structuredCloneDoc(raw));
function structuredCloneDoc(v) {
  if (Array.isArray(v)) return v.map(structuredCloneDoc);
  if (v && Object.getPrototypeOf(v) === Object.prototype) return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, structuredCloneDoc(x)]));
  return v;
}

/** What Mongoose hands back before you await it. */
class Query {
  constructor(model, run) { Object.assign(this, { model, run, plain: false, steps: [] }); }
  lean() { this.plain = true; return this; }
  select() { return this; }
  sort(by) { this.steps.push((all) => [...all].sort((a, b) => { for (const [k, way] of Object.entries(by)) { const [x, y] = [flat(a[k]) ?? -Infinity, flat(b[k]) ?? -Infinity]; if (x !== y) return (x < y ? -1 : 1) * way; } return 0; })); return this; }
  collation() { const { run } = this; this.run = () => { anyCase = true; try { return run(); } finally { anyCase = false; } }; return this; }
  limit(n) { this.steps.push((all) => all.slice(0, n)); return this; }
  async exec() {
    const got = await this.run();
    const out = (raw) => (raw && (this.plain ? structuredCloneDoc(raw) : copy(this.model, raw)));
    return Array.isArray(got) ? this.steps.reduce((all, step) => step(all), got).map(out) : out(got) || null;
  }
  then(ok, no) { return this.exec().then(ok, no); }
  catch(no) { return this.exec().catch(no); }
}

const FAKES = {
  find(query) { return new Query(this, () => table(this).filter((d) => matches(d, query))); },
  findOne(query) { return new Query(this, () => table(this).find((d) => matches(d, query))); },
  findById(id) { return this.findOne({ _id: id }); },
  findOneAndUpdate(query, update, options = {}) {
    return new Query(this, () => {
      const all = table(this);
      const at = all.findIndex((d) => matches(d, query));
      if (at < 0 && !options.upsert) return null;
      const before = all[at];
      const next = structuredCloneDoc(before || full(this, Object.fromEntries(Object.entries(query).filter(([k]) => !k.startsWith('$')))));
      if (!before && update.$setOnInsert) for (const k of Object.keys(update.$setOnInsert)) delete next[k];
      change(next, update, { inserting: !before, arrayFilters: options.arrayFilters });
      const saved = structuredCloneDoc(full(this, next));
      checkUnique(this, saved);
      if (before) all[at] = saved; else all.push(saved);
      return options.returnDocument === 'after' ? saved : before;
    });
  },
  updateOne(query, update, options) { return new Query(this, async () => { await this.findOneAndUpdate(query, update, options); return null; }); },
  async create(raw) { const doc = full(this, raw); checkUnique(this, doc); table(this).push(doc); return copy(this, doc); },
  async deleteMany(query) { const all = table(this), keep = all.filter((d) => !matches(d, query)); rows.set(this.modelName, keep); return { deletedCount: all.length - keep.length }; },
  async deleteOne(query) { const all = table(this), at = all.findIndex((d) => matches(d, query)); if (at >= 0) all.splice(at, 1); return { deletedCount: at >= 0 ? 1 : 0 }; },
  async findByIdAndDelete(id) { return this.deleteOne({ _id: id }); },
  async exists(query) { return table(this).some((d) => matches(d, query)) || null; },
  async countDocuments(query) { return table(this).filter((d) => matches(d, query)).length; },
  async distinct(path, query) { return [...new Set(table(this).filter((d) => matches(d, query)).map((d) => d[path]))]; },
  async bulkWrite(ops) { for (const { updateOne: u } of ops) await this.updateOne(u.filter, u.update, { upsert: u.upsert }); return {}; },
};

function install() {
  Object.assign(Model, FAKES);
  // Anything else would wait ten seconds for a database that isn't there.
  for (const name of ['aggregate', 'updateMany', 'insertMany', 'findOneAndDelete', 'findOneAndReplace', 'replaceOne', 'estimatedDocumentCount', 'watch']) {
    Model[name] = () => { throw new Error(`fake-mongo doesn't know ${name}`); };
  }
  Model.prototype.save = async function save() {
    const all = table(this.constructor), doc = this.toObject(), at = all.findIndex((d) => same(d._id, doc._id));
    checkUnique(this.constructor, doc);
    if (at < 0) all.push(doc); else all[at] = doc;
    return this;
  };
}

module.exports = { install, rowsOf: (model) => table(model), clearAllBut: (keep) => { for (const name of [...rows.keys()]) if (!keep.includes(name)) rows.delete(name); } };
