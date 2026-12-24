/* Account emails: stored lowercase, unique regardless of case, ownership tracked. No DB. */
const assert = require('assert');
require('./fake-mongo').install();
const User = require('../models/user');
const { normalizeEmail, emailTaken, findUserByEmail, uniqueUsername, profileEmailUpdate, validEmail } = require('../lib/userHelpers');

assert.strictEqual(normalizeEmail('  Victim@Gmail.COM '), 'victim@gmail.com');
assert.strictEqual(normalizeEmail({ $ne: null }), '[object object]', 'objects never become query operators');

// Changing the email stores it lowercase and drops the verified mark; keeping it keeps the mark.
assert.deepStrictEqual(profileEmailUpdate({ email: 'old@x.com', emailVerified: true }, 'New@X.com'), { email: 'new@x.com', emailVerified: false });
assert.deepStrictEqual(profileEmailUpdate({ email: 'old@x.com', emailVerified: true }, 'OLD@x.com '), { email: 'old@x.com' });

// Plain ASCII addresses only: no spaces, zero-width or look-alike characters.
assert.strictEqual(validEmail('jimil@example.com'), true);
assert.strictEqual(validEmail('first.last+tag@sub.example.co'), true);
assert.strictEqual(validEmail('no-at-sign.example.com'), false);
assert.strictEqual(validEmail('a@b'), false);
assert.strictEqual(validEmail('a b@example.com'), false);
assert.strictEqual(validEmail('vict\u200bim@example.com'), false, 'zero-width space');
assert.strictEqual(validEmail('viſtim@example.com'), false, 'long s folds to s in some regex engines');
assert.strictEqual(validEmail({ $ne: null }), false);

(async () => {
  const old = await User.create({ username: 'victim', email: 'Victim@Gmail.com' });
  assert.strictEqual(await emailTaken('victim@gmail.com', null), true, 'however it was typed');
  assert.strictEqual(await emailTaken('VICTIM@gmail.com', old._id), false, 'your own is not taken');
  assert.strictEqual(await emailTaken('xvictim@gmail.com', null), false);
  assert.strictEqual(await emailTaken('', null), false);
  assert.strictEqual(String((await findUserByEmail(' victim@GMAIL.com '))._id), String(old._id));
  assert.strictEqual(await findUserByEmail({ $ne: null }), null);
  // Two old accounts that differ only by case: the exact one signs in.
  const exact = await User.create({ username: 'victim1', email: 'victim@gmail.com' });
  assert.strictEqual(String((await findUserByEmail('victim@gmail.com'))._id), String(exact._id));

  assert.strictEqual(await uniqueUsername('Victim'), 'victim2');
  assert.strictEqual(await uniqueUsername('vic.tor'), 'victor');
  assert.strictEqual(await uniqueUsername('!!!'), 'user');
  console.log('email policy: all passed');
})().catch((err) => { console.error(err); process.exit(1); });
