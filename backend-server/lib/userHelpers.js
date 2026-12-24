const User = require('../models/user');

function normalizeEmail(raw) {
  return String(raw || '').trim().toLowerCase();
}

/** Matches the `email_any_case` index, so finding an account never reads every account. */
const ANY_CASE = { locale: 'en', strength: 2 };

/** Every account with this address, ignoring case. The one stored exactly like it comes first. */
async function accountsWithEmail(rawEmail) {
  const email = normalizeEmail(rawEmail);
  if (!email) return [];
  const found = await User.find({ email }).collation(ANY_CASE);
  // The database's idea of "same" also skips invisible characters. Ours doesn't.
  return found.filter((u) => normalizeEmail(u.email) === email).sort((a, b) => (b.email === email) - (a.email === email));
}

const findUserByEmail = async (rawEmail) => (await accountsWithEmail(rawEmail))[0] || null;

/** Another account uses this email, ignoring case. */
const emailTaken = async (rawEmail, userId) => (await accountsWithEmail(rawEmail)).some((u) => String(u._id) !== String(userId));

async function uniqueUsername(base) {
  const root = String(base || 'user').toLowerCase().replace(/[^a-z0-9_]/g, '').slice(0, 20) || 'user';
  const taken = new Set(await User.distinct('username', { username: { $regex: `^${root}\\d*$` } }));
  let candidate = root;
  for (let n = 1; taken.has(candidate); n += 1) candidate = `${root}${n}`;
  return candidate;
}

/** A plain ASCII address (no spaces, zero-width or look-alike characters). */
function validEmail(raw) {
  if (typeof raw !== 'string') return false;
  const email = raw.trim();
  return email.length <= 254 && /^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$/.test(email);
}

/** Fields to save when a profile edit sets `rawEmail`; a different address is no longer proven. */
function profileEmailUpdate(user, rawEmail) {
  const email = normalizeEmail(rawEmail);
  if (email === normalizeEmail(user.email)) return { email };
  return { email, emailVerified: false };
}

/** Only the account owner may read their profile. */
function canReadProfile(requesterId, targetId) {
  return String(requesterId) === String(targetId);
}

const PROFILE_FIELDS = ['_id', 'email', 'username', 'firstName', 'lastName', 'phonenumber', 'emailVerified', 'createdAt', 'updatedAt'];

/** The profile fields clients use; never provider ids, flags or password internals. */
function publicProfile(user) {
  const src = user && typeof user.toObject === 'function' ? user.toObject() : user || {};
  return Object.fromEntries(PROFILE_FIELDS.filter((k) => src[k] !== undefined).map((k) => [k, src[k]]));
}

module.exports = {
  uniqueUsername,
  normalizeEmail,
  findUserByEmail,
  emailTaken,
  profileEmailUpdate,
  canReadProfile,
  publicProfile,
  validEmail,
};
