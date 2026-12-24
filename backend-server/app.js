require('dotenv').config();

var createError = require('http-errors');
var express = require('express');
var path = require('path');
var logger = require('morgan');
const { requestTimer, startLoopMonitor } = require('./lib/metrics');
const { createRateLimiter, accountKey } = require('./lib/rateLimit');
const { errorResponse } = require('./lib/errors');
const { securityHeaders } = require('./lib/securityHeaders');
const { rejectOperators } = require('./lib/rejectOperators');
const config = require('./config/keys');
var indexRouter = require('./routes/index');
var usersRouter = require('./routes/users');
const mongoose = require('mongoose');
var passport = require('passport');
require('./authenticate');
const favorite = require('./routes/favorites');
const watch = require('./routes/watch');
const favoritefortv = require('./routes/favoritefortv');
const moviewatchlist = require('./routes/moviewatchlist');
const tvwatchlist = require('./routes/tvwatchlist');
const tvwatch = require('./routes/tvwatch');
const tvtracking = require('./routes/tvtracking');
const tvepisodes = require('./routes/tvepisodes');
const importRouter = require('./routes/import');
const statsRouter = require('./routes/stats');
const tmdbRouter = require('./routes/tmdb');
const ratingsRouter = require('./routes/ratings');
const devicesRouter = require('./routes/devices');
const diaryRouter = require('./routes/diary');

const url = config.mongoURL;
mongoose
  .connect(url)
  .then(() => console.log('mongo connection successful'))
  .catch((err) => {
    console.error('no connection to mongodb', err.message);
    // Mongoose doesn't retry the first connection. Stop, so the host starts us again.
    if (process.env.NODE_ENV === 'production') process.exit(1);
  });

var app = express();
// Render terminates TLS in front of us; trust its one hop for req.ip.
app.set('trust proxy', 1);
app.disable('x-powered-by');

app.use(securityHeaders);

var cors = require('cors');

function parseCorsOrigins() {
  const raw = process.env.CORS_ORIGINS || process.env.FRONTEND_URL || '';
  const fromEnv = raw
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  if (fromEnv.length) return fromEnv;
  return ['http://localhost:3000', 'http://127.0.0.1:3000'];
}

const corsOptions = {
  origin: parseCorsOrigins(),
  credentials: true,
  methods: ['GET', 'HEAD', 'PUT', 'PATCH', 'POST', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'Accept', 'Origin', 'X-Requested-With'],
  // Without this a browser asks permission again before nearly every call. Chrome keeps it 2 hours at most.
  maxAge: 24 * 60 * 60,
};

// CORS must run before any routes or body parsers so preflight OPTIONS succeeds
app.use(cors(corsOptions));

const loopMonitor = startLoopMonitor();
app.use(requestTimer({ slowMs: 500 }));
app.use(logger(process.env.NODE_ENV === 'production' ? 'tiny' : 'dev'));
// Logging a long show sends every episode at once: about 130 bytes each, so 1mb is some 7,000.
app.use(['/api/tv/episodes', '/api/tv/rewatch'], express.json({ limit: '1mb' }));
app.use(express.json());
app.use(express.urlencoded({ extended: false }));
// Express 5 leaves the body undefined when nothing was sent.
app.use((req, res, next) => { req.body ??= {}; next(); });
app.use(rejectOperators);

app.use(passport.initialize());

// Per client address. Sign-in endpoints are tight (password guessing); the TMDB proxy needs no
// login, so it gets its own budget; everything else gets a generous ceiling.
const authLimit = createRateLimiter({ name: 'auth', windowMs: 15 * 60 * 1000, max: 20 });
['/users/login', '/users/signup', '/users/google', '/users/apple', '/users/forgot-password', '/users/reset-password', '/users/changePassword']
  .forEach((path) => app.post(path, authLimit));
// Per account too, so spreading guesses across many addresses still runs out.
app.post('/users/login', createRateLimiter({ name: 'login-account', windowMs: 15 * 60 * 1000, max: 10, keyFn: accountKey('login') }));
// At most 3 reset emails an hour per address (no mail-bombing someone's inbox).
app.post('/users/forgot-password', createRateLimiter({ name: 'reset-account', windowMs: 60 * 60 * 1000, max: 3, keyFn: accountKey('reset') }));
app.use('/api/tmdb', createRateLimiter({ name: 'tmdb', windowMs: 60 * 1000, max: 300 }));
// Open to anyone, and each new title spends some of OMDb's daily allowance.
app.use('/api/ratings', createRateLimiter({ name: 'ratings', windowMs: 60 * 1000, max: 60 }));
app.use('/api', createRateLimiter({ name: 'api', windowMs: 60 * 1000, max: 600 }));

app.get('/health', (req, res) => {
  res.status(200).json({ ok: true, service: 'marquee-api', loop: loopMonitor.snapshot() });
});

app.use('/', indexRouter);
app.use('/users', usersRouter);
app.use('/api/tv/favorite', favoritefortv);
app.use('/api/tv/watchlist', tvwatchlist);
app.use('/api/tv/watch', tvwatch);
app.use('/api/tv/tracking', tvtracking);
app.use('/api/tv/episodes', tvepisodes);
app.use('/api/tv/rewatch', require('./routes/tvrewatch'));
app.use('/api/favorite', favorite);
app.use('/api/watch', watch);
app.use('/api/watchlist', moviewatchlist);
app.use('/api/import', importRouter);
app.use('/api/stats', statsRouter);
app.use('/api/tmdb', tmdbRouter);
app.use('/api/ratings', ratingsRouter);
app.use('/api/devices', devicesRouter);
app.use('/api/diary', diaryRouter);
app.use('/api/home', require('./routes/home'));
app.use('/api/library', require('./routes/library'));
app.use('/api/me', require('./routes/me'));
app.use('/api/pair', require('./routes/pair'));

app.use(express.static(path.join(__dirname, 'public')));

app.use(function (req, res, next) {
  next(createError(404));
});

app.use(function (err, req, res, next) {
  const { status, body } = errorResponse(err);
  if (status >= 500) console.error(`[error] ${req.method} ${req.path}`, err.stack || err.message);
  res.status(status).json(body);
});

module.exports = app;
