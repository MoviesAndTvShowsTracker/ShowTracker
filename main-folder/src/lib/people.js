import { dayKey, format } from './dates';

const SELF = /^(self|himself|herself|themself|themselves)\b/;
const playedSelf = (role) => String(role || '').toLowerCase().split(/[/|]/).some((part) => SELF.test(part.trim()));

/** Someone's films and shows: what you've seen, then the best known, then what isn't out yet. Turning up as themselves doesn't count. */
export function works({ cast = [], crew = [] }, department, mine, today = dayKey()) {
  const made = crew.filter((c) => ['Director', 'Creator'].includes(c.job) || (department && c.department === department));
  const found = new Set(), all = [];
  for (const c of [...cast, ...made]) {
    const key = `${c.media_type}${c.id}`, date = c.release_date || c.first_air_date || '';
    if (found.has(key) || c.adult || playedSelf(c.character)) continue;
    found.add(key);
    all.push({ key, kind: c.media_type, id: c.id, title: c.title || c.name, poster: c.poster_path, role: (c.character || c.job || '').replace(' (voice)', ''), date, votes: c.vote_count || 0, seen: mine.has(key), out: mine.has(key) || (Boolean(date) && date <= today) });
  }
  all.sort((a, b) => b.seen - a.seen || b.out - a.out || Boolean(b.poster) - Boolean(a.poster) || b.votes - a.votes || b.date.localeCompare(a.date));
  return { all, seen: all.filter((c) => c.seen).length, total: all.filter((c) => c.out).length };
}
export function worksLine({ seen, total }) {
  if (!total) return '';
  if (!seen) return 'None of these yet. Pick one for tonight.';
  return seen === total ? "You've seen everything here." : `You've seen ${seen} of the ${total} films and shows here.`;
}

const JOB = { Acting: 'Actor', Directing: 'Director', Writing: 'Writer', Production: 'Producer', Sound: 'Composer', Camera: 'Cinematographer', Editing: 'Editor' };
/** "Actor, born 7 March 1983 in Los Angeles" */
export function aboutPerson(p) {
  const role = JOB[p.known_for_department] || p.known_for_department;
  if (!role || !p.birthday) return role || '';
  if (p.deathday) return `${role}, ${p.birthday.slice(0, 4)} to ${p.deathday.slice(0, 4)}`;
  const city = p.place_of_birth?.split(',')[0];
  return `${role}, born ${format(p.birthday, { day: 'numeric', month: 'long', year: 'numeric' })}${city ? ` in ${city}` : ''}`;
}

/** The people behind it, each once, under the first thing they're credited for. */
export function makers(detail, kind) {
  const crew = detail.credits?.crew || [], done = new Set();
  const roles = kind === 'movie'
    ? [['Director', crew.filter((c) => c.job === 'Director')], ['Writer', crew.filter((c) => ['Writer', 'Screenplay', 'Story'].includes(c.job))]]
    : [['Creator', detail.created_by || []], ['Executive producer', crew.filter((c) => c.job === 'Executive Producer')]];
  return roles.flatMap(([role, people]) => people.filter((p) => !done.has(p.id) && done.add(p.id)).slice(0, kind === 'movie' ? 3 : 2).map((p) => ({ id: p.id, name: p.name, role })));
}
