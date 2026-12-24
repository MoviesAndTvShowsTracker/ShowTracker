/** Rules for what clients may log: real past dates and short text notes. */

const NOTE_MAX = 500;
const EARLIEST = Date.parse('1900-01-01T00:00:00Z');
// "Today" in the furthest-ahead time zone (UTC+14) can be ~a day and a half past UTC now.
const FUTURE_SLACK_MS = 36 * 60 * 60 * 1000;

function badRequest(message) {
  const err = new Error(message);
  err.status = 400;
  return err;
}

/** The moment a watch happened. Absent → now. Throws a 400 for anything invalid or in the future. */
function parseWatchedAt(raw, now = new Date()) {
  if (raw === undefined || raw === null || raw === '') return new Date(now.getTime());
  if (typeof raw !== 'string' && !(raw instanceof Date)) throw badRequest('Pick a valid date.');
  const at = new Date(raw);
  const t = at.getTime();
  if (!Number.isFinite(t) || t < EARLIEST) throw badRequest('Pick a valid date.');
  if (t > now.getTime() + FUTURE_SLACK_MS) throw badRequest('That date is in the future.');
  return at;
}

const segmenter = new Intl.Segmenter(undefined, { granularity: 'grapheme' });

function visibleLength(text) {
  let n = 0;
  for (const _ of segmenter.segment(text)) n += 1;
  return n;
}

/** A note: undefined = leave as is; null/'' = clear; otherwise trimmed text up to 500 characters. */
function parseNote(raw) {
  if (raw === undefined) return undefined;
  if (raw === null) return '';
  if (typeof raw !== 'string') throw badRequest('A note must be text.');
  // Drop control characters except line breaks and tabs.
  const cleaned = raw.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '').trim();
  // Count what people see (grapheme clusters), exactly as the app counts, not UTF-16 units.
  if (visibleLength(cleaned) > NOTE_MAX) throw badRequest(`Notes can be up to ${NOTE_MAX} characters.`);
  return cleaned;
}

const MARKS = { amp: '&', lt: '<', gt: '>', quot: '"', '#39': "'", nbsp: ' ' };

/** Text written somewhere else, as a note here: no page markup, and cut at a word when it's too long. */
function fitNote(raw) {
  const text = String(raw || '')
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<\/?[a-z][^>]*>/gi, '')
    .replace(/&(amp|lt|gt|quot|#39|nbsp);/g, (_, mark) => MARKS[mark])
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '')
    .trim();
  const letters = [...segmenter.segment(text)].map((s) => s.segment);
  if (letters.length <= NOTE_MAX) return { note: text, cut: false };
  const start = letters.slice(0, NOTE_MAX - 1).join('');
  return { note: `${start.replace(/\s+\S{0,40}$/, '')}…`, cut: true };
}

module.exports = { parseWatchedAt, parseNote, fitNote, NOTE_MAX };
