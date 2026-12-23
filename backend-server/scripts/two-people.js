/**
 * Try "watching with" on your own: the real API on in-memory data, with two invented people.
 *
 *   node backend-server/scripts/two-people.js
 *
 * :5003 is the API. Sign the app in as alex@example.com (password below) with
 *   -apiBaseURL http://localhost:5003
 * :5004 lets you be Sam: POST /do?path=/api/pair/accept {"code":"K7QM2X"}, and
 *   /reset?joined=1 starts the evening again and /empty leaves both diaries blank. Nothing here touches a real database.
 */
process.env.RATE_LIMIT_DISABLED = '1'; // Starting again sends a new invite each time.
const http = require('http');
const { start } = require('./local-app');

const PASSWORD = 'invented-pass-1';
/** Show, season, and how many episodes Alex and Sam have each seen. */
const SHOWS = {
  83867: ['Andor', 1, 2, 0],
  125988: ['Silo', 1, 0, 3],
  250307: ['The Pitt', 1, 6, 6],
  95480: ['Slow Horses', 1, 3, 2],
  136315: ['The Bear', 1, 5, 7],
  95396: ['Severance', 2, 4, 4],
};
const TOGETHER = ['95396', '136315', '95480', '250307'];

(async () => {
  const { base, mongo } = await start(5003);
  let tokens = {};
  const ask = async (who, path, body) => {
    const res = await fetch(base + path, {
      method: body ? 'POST' : 'GET',
      headers: { 'content-type': 'application/json', ...(tokens[who] && { authorization: `Bearer ${tokens[who]}` }) },
      body: body && JSON.stringify(body),
    });
    return res.json();
  };

  // Accounts stay when the evening starts again, so the app stays signed in.
  for (const [who, firstName, lastName] of [['alex', 'Alex', 'Rivera'], ['sam', 'Sam', 'Okoro']]) {
    const email = `${who}@example.com`;
    await ask(who, '/users/signup', { email, password: PASSWORD });
    tokens[who] = (await ask(who, '/users/login', { email, password: PASSWORD })).token;
    await ask(who, '/users/updateProfile', { firstName, lastName, email });
  }
  const posters = Object.fromEntries(await Promise.all(Object.keys(SHOWS).map(async (id) => [id, (await ask('alex', `/api/tmdb/tv/${id}`)).poster_path])));

  async function reset(joined) {
    mongo.clearAllBut(['User', 'users', 'MediaMetaCache']);
    for (const [tvId, [tvTitle, seasonNumber, alex, sam]] of Object.entries(SHOWS)) {
      for (const [who, count] of [['alex', alex], ['sam', sam]]) {
        for (let episodeNumber = 1; episodeNumber <= count; episodeNumber += 1) {
          const rating = who === 'sam' ? [4, 3.5, 5, 4.5][episodeNumber % 4] : undefined;
          await ask(who, '/api/tv/episodes/mark', { tvId, tvTitle, tvPosterImage: posters[tvId], seasonNumber, episodeNumber, rating });
        }
      }
    }
    if (!joined) return { joined };
    const { code } = await ask('sam', '/api/pair/invite', { tvIds: TOGETHER });
    return ask('alex', '/api/pair/accept', { code });
  }

  await reset(true);
  http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://localhost');
    let body = '';
    for await (const part of req) body += part;
    if (url.pathname === '/empty') mongo.clearAllBut(['User', 'users', 'MediaMetaCache']);
    const answer = url.pathname === '/empty' ? {} : url.pathname === '/reset'
      ? await reset(url.searchParams.get('joined') === '1')
      : await ask(url.searchParams.get('who') || 'sam', url.searchParams.get('path'), body ? JSON.parse(body) : null);
    res.end(JSON.stringify(answer));
  }).listen(5004, '127.0.0.1', () => console.log(`ready: alex@example.com and sam@example.com, password ${PASSWORD}`));
})().catch((err) => { console.error(err); process.exit(1); });
