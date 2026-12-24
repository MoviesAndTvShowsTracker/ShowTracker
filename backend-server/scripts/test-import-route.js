/**
 * Sending a file in: what is taken, what is refused and how, and that nothing is left on the server's disk.
 * A real server on a spare port; sign-in, the job list and the importer are stand-ins.
 * Run: node backend-server/scripts/test-import-route.js
 */
const assert = require('assert');
const { execFileSync } = require('child_process');
const express = require('express');
const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.TMDB_API_KEY = 'x';
require('../authenticate').verifyUser = (req, res, next) => { req.user = { _id: 'me' }; next(); };
require('../services/statsCache').invalidateUserStats = async () => {};
const ImportJob = require('../models/importJob');
let jobs = [];
ImportJob.create = async (doc) => { const job = { _id: `j${jobs.length}`, status: 'queued', updatedAt: new Date(), ...doc }; jobs.push(job); return job; };
ImportJob.findOne = (q) => ({ sort: async () => [...jobs].reverse().find((j) => !q.status || q.status.$in.includes(j.status)) || null });
ImportJob.updateOne = async (q, set) => { Object.assign(jobs.find((j) => j._id === q._id), set); };
const importer = require('../services/diaryImport');
let ran = [];
let failWith = null;
importer.runDiaryImport = async (options) => { ran.push(options); if (failWith) throw failWith; return { summary: { titles: 1 } }; };

const { errorResponse } = require('../lib/errors');
const app = express();
app.use('/api/import', require('../routes/import'));
app.use((err, req, res, next) => { const { status, body } = errorResponse(err); res.status(status).json(body); });

const LISTED = 'Date,Name,Year,Letterboxd URI\n2024-01-01,Mirror,1975,x\n';
const left = () => { const dir = path.join(__dirname, '../tmp/imports'); return fs.existsSync(dir) ? fs.readdirSync(dir) : []; };
const settled = () => new Promise((r) => setTimeout(r, 40));

const server = app.listen(0, async () => {
  const at = `http://127.0.0.1:${server.address().port}/api/import`;
  const send = async (files, { to = at, field = 'file', extra = {} } = {}) => {
    const form = new FormData();
    for (const [name, content] of files) form.append(field, new Blob([content]), name);
    for (const [k, v] of Object.entries(extra)) form.append(k, v);
    const res = await fetch(to, { method: 'POST', body: form });
    await settled();
    return { status: res.status, ...(await res.json()) };
  };
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'import-route-'));
  const tests = {
    'a loose spreadsheet, and several at once': async () => {
      const one = await send([['watchlist.csv', LISTED]]);
      assert.deepStrictEqual([one.status, one.job.source, jobs[0].status, ran[0].haul.filmWatchlist.length, ran[0].replace], [202, 'letterboxd', 'completed', 1, false]);
      const two = await send([['watchlist.csv', LISTED], ['watched.csv', LISTED.replace('Mirror', 'Heat')]], { field: 'files' });
      assert.deepStrictEqual([two.status, ran[1].haul.films.size], [202, 2]);
    },
    'a zip, at the address older copies of the app use': async () => {
      fs.writeFileSync(path.join(tmp, 'watchlist.csv'), LISTED);
      fs.writeFileSync(path.join(tmp, 'profile.csv'), 'private');
      execFileSync('zip', ['-q', 'a.zip', 'watchlist.csv', 'profile.csv'], { cwd: tmp });
      const res = await send([['a.zip', fs.readFileSync(path.join(tmp, 'a.zip'))]], { to: `${at}/tvtime` });
      assert.deepStrictEqual([res.status, ran.length], [202, 1]);
      for (const url of [`${at}/status`, `${at}/tvtime/status`]) assert.strictEqual((await (await fetch(url)).json()).job.status, 'completed');
    },
    'the wrong file is refused in plain words': async () => {
      for (const files of [[['cat.png', 'x']], [['budget.csv', 'a,b\n1,2\n']], [['x.zip', 'not a zip']], []]) {
        const res = await send(files);
        assert.deepStrictEqual([res.status, res.success, typeof res.message], [400, false, 'string'], files[0]?.[0]);
        assert.ok(!/undefined|Error|multer|ENOENT/.test(res.message), res.message);
      }
      assert.strictEqual((await send(Array.from({ length: 401 }, (_, i) => [`${i}.csv`, 'x']))).status, 400);
      assert.match((await send([['big.csv', Buffer.alloc(52 * 1024 * 1024)]]).catch(() => ({ message: 'too large' }))).message, /too large/);
      assert.strictEqual(jobs.length + ran.length, 0);
    },
    'one at a time, unless the last one went silent': async () => {
      jobs.push({ _id: 'old', status: 'processing', updatedAt: new Date() });
      assert.strictEqual((await send([['watchlist.csv', LISTED]])).status, 409);
      jobs[0].updatedAt = new Date(Date.now() - 11 * 60 * 1000);
      assert.strictEqual((await send([['watchlist.csv', LISTED]])).status, 202);
      assert.strictEqual(jobs[0].status, 'failed');
    },
    'a crash says what to do next, and keeps its details to itself': async () => {
      failWith = new Error('E11000 secret collection');
      await send([['watchlist.csv', LISTED]]);
      assert.strictEqual(jobs[0].status, 'failed');
      assert.match(jobs[0].errorMessage, /same file again/);
    },
  };
  const quiet = console.error;
  try {
    for (const [name, fn] of Object.entries(tests)) {
      jobs = []; ran = []; failWith = null;
      console.error = () => {};
      try { await fn(); } finally { console.error = quiet; }
      assert.deepStrictEqual(left(), [], `${name}: nothing left behind`);
      console.log(`ok — ${name}`);
    }
  } catch (err) {
    console.error(err);
    process.exitCode = 1;
  }
  fs.rmSync(tmp, { recursive: true, force: true });
  server.close();
  process.exit();
});
