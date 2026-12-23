/** The real API on in-memory data, for tests that need whole requests. Never touches a database. */
process.env.MONGODB_URI = 'mongodb://127.0.0.1:1/none';
process.env.JWT_SECRET = process.env.JWT_SECRET || 'only-for-tests-0123456789-0123456789';
require.cache[require.resolve('morgan')] = { exports: () => (req, res, next) => next() };
const mongoose = require('mongoose');
mongoose.set('autoIndex', false);
mongoose.set('autoCreate', false);
mongoose.connect = async () => {};
const mongo = require('./fake-mongo');
mongo.install();
const app = require('../app');
const User = require('../models/user');
const { getToken } = require('../authenticate');

async function start(port = 0) {
  const server = await new Promise((ok) => { const s = app.listen(port, '127.0.0.1', () => ok(s)); });
  const base = `http://127.0.0.1:${server.address().port}`;
  /** Someone signed in: `me.post('/api/...', body)` answers `{ status, body }`. */
  async function person(firstName, email = `${firstName || 'nobody'}-${Date.now()}@example.com`.toLowerCase()) {
    const user = await User.create({ username: email, email, firstName });
    const token = getToken({ _id: user._id });
    const send = async (method, path, body) => {
      const res = await fetch(base + path, {
        method, headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: body && JSON.stringify(body),
      });
      return { status: res.status, body: await res.json() };
    };
    return { id: user._id, token, get: (path) => send('GET', path), post: (path, body = {}) => send('POST', path, body), del: (path) => send('DELETE', path) };
  }
  return { base, person, server, mongo };
}

module.exports = { start };
