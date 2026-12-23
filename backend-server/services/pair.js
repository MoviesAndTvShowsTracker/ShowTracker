const { randomInt } = require('crypto');
const Pair = require('../models/pair');
const User = require('../models/user');
const TvShowTracking = require('../models/tvShowTracking');
const TvEpisodeWatch = require('../models/tvEpisodeWatch');
const { logEpisode } = require('./episodeLog');
const { deleteWatchedEpisode, syncTrackingCounts } = require('./tvTrackingService');
const { isValidClientId } = require('./filmWatchService');
const { invalidateUserStats } = require('./statsCache');

// No I, O, 0 or 1: they look alike.
const LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE = new RegExp(`^[${LETTERS}]{6}$`);
const INVITE_MS = 24 * 60 * 60 * 1000;
const UNDO_MS = 10 * 60 * 1000;
const MAX_SHOWS = 50;
const MAX_NEWS = 50;

const fail = (status, message) => Object.assign(new Error(message), { status });
const same = (a, b) => String(a) === String(b);
const GONE = "That invite isn't open any more. Ask for a new one.";

/** What someone typed or tapped, as we store it. Null when it can't be a code. */
function cleanCode(raw) {
  const code = String(raw || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  return CODE.test(code) ? code : null;
}

const newCode = () => Array.from({ length: 6 }, () => LETTERS[randomInt(LETTERS.length)]).join('');

const otherOf = (pair, userId) => pair.people.find((p) => !same(p, userId));
const isOpen = (pair) => pair.people.length === 1 && pair.expiresAt > new Date();

async function nameOf(userId) {
  const user = await User.findById(userId).select('firstName').lean();
  return user?.firstName?.trim() || 'Someone';
}

/** Email sign-ups have no name. One you already have is never replaced. */
async function keepName(user, raw) {
  const name = typeof raw === 'string' ? raw.trim().slice(0, 40) : '';
  if (name && !user.firstName?.trim()) await User.updateOne({ _id: user._id }, { $set: { firstName: name } });
}

async function findPair(userId) {
  const pair = await Pair.findOne({ people: userId }).lean();
  return pair && (pair.people.length === 2 || isOpen(pair)) ? pair : null;
}

const card = ({ tvId, title, poster }) => ({ tvId, title: title || 'Show', poster: poster || null });

/** Where someone is in a show. Nothing next means finished, or waiting for more. */
function place(track, rows) {
  let next = null;
  if (track?.nextSeason && track.nextEpisode && track.status !== 'completed') {
    next = { season: track.nextSeason, episode: track.nextEpisode, name: track.nextEpisodeName || null };
  } else if (!rows.length) {
    next = { season: 1, episode: 1, name: null };
  }
  return {
    next,
    rewatching: track?.status === 'rewatching',
    seen: rows.map((r) => `${r.seasonNumber}-${r.episodeNumber}`),
  };
}

/** Both people's rows for these shows: `at(userId, tvId)` gives one person's place in one. */
async function loadPlaces(people, tvIds) {
  const query = { userFrom: { $in: people }, tvId: { $in: tvIds } };
  const [tracks, rows] = await Promise.all([
    TvShowTracking.find(query).lean(),
    TvEpisodeWatch.find(query).select('userFrom tvId seasonNumber episodeNumber rating').sort({ seasonNumber: 1, episodeNumber: 1 }).lean(),
  ]);
  const key = (userId, tvId) => `${userId}/${tvId}`;
  const byTrack = new Map(tracks.map((t) => [key(t.userFrom, t.tvId), t]));
  const byRow = new Map();
  for (const row of rows) {
    const k = key(row.userFrom, row.tvId);
    if (!byRow.has(k)) byRow.set(k, []);
    byRow.get(k).push(row);
  }
  return {
    track: (userId, tvId) => byTrack.get(key(userId, tvId)) || null,
    rows: (userId, tvId) => byRow.get(key(userId, tvId)) || [],
    at: (userId, tvId) => place(byTrack.get(key(userId, tvId)), byRow.get(key(userId, tvId)) || []),
  };
}

/** Everything the phone may know: never a date, a note, an unshared show, or a rating too early. */
async function describe(userId) {
  const pair = await findPair(userId);
  if (!pair) return { status: 'none', shows: [], news: [] };
  if (pair.people.length === 1) {
    return { status: 'waiting', code: pair.code, expiresAt: pair.expiresAt, shows: pair.shows.map(card), news: [] };
  }
  const them = otherOf(pair, userId);
  const agreed = pair.shows.filter((s) => s.yes.length === 2);
  const [name, places] = await Promise.all([nameOf(them), loadPlaces(pair.people, agreed.map((s) => s.tvId))]);
  const shows = pair.shows.map((show) => {
    if (show.yes.length < 2) return { ...card(show), sharing: show.yes.some((p) => same(p, userId)) ? 'me' : 'them' };
    const mine = places.at(userId, show.tvId);
    const seen = new Set(mine.seen);
    const ratings = {};
    for (const row of places.rows(them, show.tvId)) {
      const key = `${row.seasonNumber}-${row.episodeNumber}`;
      if (row.rating && seen.has(key)) ratings[key] = row.rating;
    }
    return { ...card(show), sharing: 'both', mine, theirs: { ...places.at(them, show.tvId), ratings } };
  });
  const news = pair.news.filter((x) => same(x.to, userId))
    .map((x) => ({ id: String(x._id), tvId: x.tvId, title: x.title, season: x.season, episode: x.episode }));
  return { status: 'on', name, shows, news };
}

const showFrom = (track, userId) => ({
  tvId: track.tvId, title: track.tvTitle, poster: track.tvPosterImage, yes: [userId],
});

async function invite(user, { tvIds, name }) {
  const wanted = Array.isArray(tvIds) ? [...new Set(tvIds.map(String))].slice(0, MAX_SHOWS) : [];
  const tracks = await TvShowTracking.find({ userFrom: user._id, tvId: { $in: wanted } }).lean();
  if (!tracks.length) throw fail(400, 'Choose at least one show from your diary.');
  await keepName(user, name);
  // A new invite replaces the one still waiting.
  await Pair.deleteMany({ people: user._id, code: { $exists: true } });
  const shows = wanted.map((id) => tracks.find((t) => t.tvId === id)).filter(Boolean).map((t) => showFrom(t, user._id));
  try {
    await Pair.create({ people: [user._id], code: newCode(), expiresAt: new Date(Date.now() + INVITE_MS), shows });
  } catch (err) {
    if (err.code === 11000) throw fail(409, "You're already watching with someone. Stop that first.");
    throw err;
  }
}

async function openInvite(userId, raw) {
  const code = cleanCode(raw);
  const pair = code && (await Pair.findOne({ code }).lean());
  if (!pair || !isOpen(pair)) throw fail(404, GONE);
  if (same(pair.people[0], userId)) throw fail(400, "That's your own invite. Send it to whoever you're watching with.");
  const mine = await findPair(userId);
  if (mine?.people.length === 2) {
    throw fail(409, `You're already watching with ${await nameOf(otherOf(mine, userId))}. Stop that first.`);
  }
  return pair;
}

async function preview(userId, code) {
  const pair = await openInvite(userId, code);
  return { name: await nameOf(pair.people[0]), shows: pair.shows.map(card) };
}

async function accept(user, { code, name }) {
  const pair = await openInvite(user._id, code);
  await keepName(user, name);
  await Pair.deleteMany({ people: user._id, code: { $exists: true } });
  let joined;
  try {
    // One step, so two people with the same code can't both sit down.
    joined = await Pair.findOneAndUpdate(
      { _id: pair._id, code: pair.code, expiresAt: { $gt: new Date() }, people: { $size: 1 } },
      { $push: { people: user._id }, $addToSet: { 'shows.$[].yes': user._id }, $unset: { code: 1, expiresAt: 1 } },
      { new: true }
    );
  } catch (err) {
    if (err.code === 11000) throw fail(409, "You're already watching with someone. Stop that first.");
    throw err;
  }
  if (!joined) throw fail(404, GONE);
}

/** Stops sharing for both, or takes back an invite. Both diaries stay as they are. */
async function leave(userId) {
  await Pair.deleteMany({ people: userId });
}

async function sharedPair(userId) {
  const pair = await findPair(userId);
  if (pair?.people.length !== 2) throw fail(409, "You're not watching with anyone right now.");
  return pair;
}

async function share(userId, { tvId, on }) {
  const pair = await sharedPair(userId);
  const id = String(tvId);
  if (!on) {
    await Pair.updateOne({ _id: pair._id }, { $pull: { shows: { tvId: id } } });
    return;
  }
  if (pair.shows.some((s) => s.tvId === id)) {
    await Pair.updateOne({ _id: pair._id }, { $addToSet: { 'shows.$[show].yes': userId } }, { arrayFilters: [{ 'show.tvId': id }] });
    return;
  }
  const track = await TvShowTracking.findOne({ userFrom: userId, tvId: id }).lean();
  if (!track) throw fail(400, 'Start this show first.');
  if (pair.shows.length >= MAX_SHOWS) throw fail(400, `You can share up to ${MAX_SHOWS} shows.`);
  await Pair.updateOne({ _id: pair._id, 'shows.tvId': { $ne: id } }, { $push: { shows: showFrom(track, userId) } });
}

/** Logs one episode in both diaries: only a show you both share, and only the one they're on. */
async function watched(userId, body) {
  const pair = await sharedPair(userId);
  const tvId = String(body.tvId);
  const [season, episode] = [Number(body.seasonNumber), Number(body.episodeNumber)];
  const show = pair.shows.find((s) => s.tvId === tvId && s.yes.length === 2);
  if (!show) throw fail(409, "You're not sharing this show.");
  const them = otherOf(pair, userId);
  const places = await loadPlaces([them], [tvId]);
  const theirs = places.at(them, tvId);
  const seen = theirs.seen.includes(`${season}-${episode}`);
  if (!seen && theirs.rewatching) throw fail(409, `${await nameOf(them)} is rewatching this.`);
  if (!seen && !(theirs.next?.season === season && theirs.next.episode === episode)) {
    throw fail(409, theirs.next ? `${await nameOf(them)} is on S${theirs.next.season} E${theirs.next.episode}.` : `${await nameOf(them)} is up to date.`);
  }

  const clientId = isValidClientId(body.clientId) ? body.clientId.toLowerCase() : undefined;
  const mine = await logEpisode(userId, body);
  if (!seen) {
    const track = places.track(them, tvId);
    // Only which episode comes from this phone. Names and pictures are ours, not theirs to set.
    const log = await logEpisode(them, {
      tvId, seasonNumber: season, episodeNumber: episode, clientId,
      tvTitle: track?.tvTitle || show.title,
      tvPosterImage: track?.tvPosterImage || show.poster,
      tvBackdropImage: track?.tvBackdropImage,
      totalEpisodes: track?.totalEpisodes,
      airedEpisodeCount: track?.airedEpisodeCount,
      nextSeason: Number(body.nextSeason) || undefined,
      nextEpisode: Number(body.nextEpisode) || undefined,
    });
    if (log.added) {
      const news = { to: them, by: userId, tvId, title: show.title, season, episode, clientId, at: new Date() };
      await Pair.updateOne({ _id: pair._id }, { $push: { news: { $each: [news], $slice: -MAX_NEWS } } });
    }
  }
  return mine;
}

async function takeBack(userId, { tvId, season, episode, clientId }) {
  await deleteWatchedEpisode(userId, tvId, season, episode, clientId);
  const tracking = await syncTrackingCounts(userId, tvId);
  await invalidateUserStats(userId);
  return tracking;
}

/**
 * Undo for whoever pressed "We watched". The other log goes too, for ten minutes, unless its
 * owner has answered or written something on it.
 */
async function unwatched(userId, body) {
  if (!isValidClientId(body.clientId)) throw fail(400, 'Unknown log.');
  const what = { tvId: String(body.tvId), season: Number(body.seasonNumber), episode: Number(body.episodeNumber), clientId: body.clientId.toLowerCase() };
  const pair = await findPair(userId);
  const news = pair?.news.find((x) => x.clientId === what.clientId && same(x.by, userId) && Date.now() - x.at < UNDO_MS);
  let both = false;
  if (news) {
    const row = await TvEpisodeWatch.findOne({
      userFrom: news.to, tvId: news.tvId, seasonNumber: news.season, episodeNumber: news.episode, clientId: news.clientId,
    }).lean();
    if (row && !row.rating && !row.note) {
      await takeBack(news.to, news);
      both = true;
    }
    if (both || !row) await Pair.updateOne({ _id: pair._id }, { $pull: { news: { _id: news._id } } });
  }
  return { both, tracking: await takeBack(userId, what) };
}

/** Clears news you've read. `there: false` takes those episodes out of your diary again. */
async function answer(userId, { ids, there }) {
  const pair = await findPair(userId);
  const wanted = Array.isArray(ids) ? ids.map(String) : [];
  const mine = (pair?.news || []).filter((x) => same(x.to, userId) && wanted.includes(String(x._id)));
  if (there === false) for (const news of mine) await takeBack(userId, news);
  if (mine.length) await Pair.updateOne({ _id: pair._id }, { $pull: { news: { _id: { $in: mine.map((x) => x._id) } } } });
}

module.exports = { cleanCode, describe, invite, preview, accept, leave, share, watched, unwatched, answer };
