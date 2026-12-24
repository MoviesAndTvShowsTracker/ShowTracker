const express = require('express');
const fs = require('fs');
const path = require('path');
const { randomUUID } = require('crypto');
const multer = require('multer');
const { readImportZip } = require('../lib/safeZip');
const authenticate = require('../authenticate');
const ImportJob = require('../models/importJob');
const { readHaul, isWanted } = require('../services/importers');
const { runDiaryImport, progressSaver } = require('../services/diaryImport');
const { resolveTimeZone } = require('../services/statsCalendar');
const { invalidateUserStats } = require('../services/statsCache');

const router = express.Router();

const UPLOAD_ROOT = path.join(__dirname, '../tmp/imports');
// Nobody's history outlives a restart in the middle of an upload.
fs.rmSync(UPLOAD_ROOT, { recursive: true, force: true });

const MAX_FILE_BYTES = 50 * 1024 * 1024;
/** Unzipped by the browser, a long Trakt history is well over a hundred files. */
const MAX_FILES = 400;
/** A running import saves progress every few seconds. Silent this long means the server restarted; starting again is safe. */
const STALE_JOB_MS = 10 * 60 * 1000;

const TOO_LARGE = 'That file is too large. The most we can take is 50 MB.';
const PICK_UP_AGAIN = 'The import stopped part way. Choose the same file again and it picks up where it left off.';

const refuse = (message) => Object.assign(new Error(message), { status: 400 });

const upload = multer({
  storage: multer.diskStorage({
    // A folder per upload, under names we choose, so everything can be deleted in one go.
    destination: (req, file, cb) => {
      req.importDir ??= path.join(UPLOAD_ROOT, randomUUID());
      fs.mkdir(req.importDir, { recursive: true }, (err) => cb(err, req.importDir));
    },
    filename: (req, file, cb) => cb(null, `${randomUUID()}${path.extname(file.originalname).toLowerCase()}`),
  }),
  limits: { fileSize: MAX_FILE_BYTES, files: MAX_FILES },
  fileFilter: (req, file, cb) => {
    const ok = /\.(zip|csv|json)$/i.test(file.originalname);
    cb(ok ? null : refuse('Choose a .zip, .csv or .json file.'), ok);
  },
}).fields([{ name: 'file' }, { name: 'files' }]);

const deleteAll = (dir) => dir && fs.promises.rm(dir, { recursive: true, force: true }).catch((err) => console.error('[import] cleanup', err.message));

/** Turns what multer says into something a person can act on, and leaves nothing behind. */
function receive(req, res, next) {
  // All the files together, and a little for the form around them. No length at all is refused too.
  if (!(Number(req.headers['content-length']) <= MAX_FILE_BYTES + 1024 * 1024)) return next(refuse(TOO_LARGE));
  upload(req, res, async (err) => {
    if (!err) return next();
    await deleteAll(req.importDir);
    if (err.code === 'LIMIT_FILE_SIZE') return next(refuse(TOO_LARGE));
    if (err.code === 'LIMIT_FILE_COUNT') return next(refuse(`That's too many files at once. Choose up to ${MAX_FILES}.`));
    return next(err);
  });
}

/** The uploaded files, with any zip replaced by the files we read from it. */
async function unpack(uploads, dir) {
  const files = [];
  for (const { originalname, path: file } of uploads) {
    if (!/\.zip$/i.test(originalname)) files.push({ name: originalname, file });
    else {
      const out = await fs.promises.mkdtemp(path.join(dir, 'zip-'));
      files.push(...(await readImportZip(file, out, isWanted)));
    }
  }
  return files;
}

async function processImportJob(job, haul, options) {
  const update = (fields) => ImportJob.updateOne({ _id: job._id }, fields);
  try {
    const apiKey = process.env.TMDB_API_KEY;
    if (!apiKey) throw new Error('TMDB_API_KEY is not set');
    await update({ status: 'processing', startedAt: new Date(), phase: 'starting' });
    const report = await runDiaryImport({
      userId: job.userFrom,
      haul,
      apiKey,
      ...options,
      onProgress: progressSaver((progress) => {
        ImportJob.updateOne({ _id: job._id, status: 'processing' }, { phase: progress.phase, progress }).catch(() => {});
      }),
    });
    await update({ status: 'completed', phase: 'done', report, summary: report.summary, finishedAt: new Date() });
  } catch (err) {
    console.error('[import]', err.stack || err.message);
    await update({ status: 'failed', phase: 'failed', errorMessage: err.status ? err.message : PICK_UP_AGAIN, finishedAt: new Date() })
      .catch((e) => console.error('[import] job', e.message));
  } finally {
    // One that stopped part way still added to the diary.
    await invalidateUserStats(job.userFrom).catch((err) => console.error('[import] stats', err.message));
  }
}

async function runningJob(userFrom) {
  const active = await ImportJob.findOne({ userFrom, status: { $in: ['queued', 'processing'] } }).sort({ createdAt: -1 });
  if (!active || Date.now() - new Date(active.updatedAt).getTime() < STALE_JOB_MS) return active;
  await ImportJob.updateOne({ _id: active._id }, {
    status: 'failed',
    phase: 'failed',
    errorMessage: PICK_UP_AGAIN,
    finishedAt: new Date(),
  });
  return null;
}

// Copies of the app already on people's phones ask for the /tvtime addresses.
router.get(['/status', '/tvtime/status'], authenticate.verifyUser, async (req, res) => {
  const job = await ImportJob.findOne({ userFrom: req.user._id }).sort({ createdAt: -1 });
  res.status(200).json({ success: true, job: job || null });
});

router.post(['/', '/tvtime'], authenticate.verifyUser, receive, async (req, res) => {
  try {
    const uploads = Object.values(req.files || {}).flat();
    if (!uploads.length) throw refuse('Choose a file to bring in.');

    const running = await runningJob(req.user._id);
    if (running) {
      return res.status(409).json({ success: false, message: 'An import is already running. Check back here for progress.', job: running });
    }

    const timeZone = resolveTimeZone(req.query.tz || req.headers['x-timezone']);
    const haul = readHaul(await unpack(uploads, req.importDir), { timeZone });
    const job = await ImportJob.create({ userFrom: req.user._id, source: haul.source });
    res.status(202).json({ success: true, message: "It's coming in. You can leave this page and check back later.", job });

    // Adds to the diary unless a client asks for `replace` by name.
    setImmediate(() => processImportJob(job, haul, { timeZone, replace: req.body?.mode === 'replace' }));
  } finally {
    // Everything we need is in memory by now.
    await deleteAll(req.importDir);
  }
});

module.exports = router;
