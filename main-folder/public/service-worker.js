/* Marquee: the app itself, kept for when there's no connection. */
const CACHE = 'marquee-shell-v4';
const isCode = (request) => new URL(request.url).pathname.startsWith('/static/');

/** Keeps this page with the code it names, and lets go of older code. */
async function keep(page) {
  const cache = await caches.open(CACHE);
  const code = (await page.clone().text()).match(/\/static\/[^"']+/g) || [];
  // The code first: a page without its code would open blank.
  await Promise.all(code.map(async (path) => (await cache.match(path)) || cache.add(path)));
  await cache.put('/index.html', page);
  const old = (await cache.keys()).filter((request) => isCode(request) && !code.includes(new URL(request.url).pathname));
  await Promise.all(old.map((request) => cache.delete(request)));
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    Promise.all([
      caches.open(CACHE).then((cache) => cache.add('/manifest.json')),
      fetch('/index.html', { cache: 'no-cache' }).then((page) => {
        if (!page.ok) throw new Error(`index.html answered ${page.status}`);
        return keep(page);
      }),
    ]).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then((res) => {
          // Only the app itself: not an error page, and not a file someone opened.
          if (res.ok && (res.headers.get('content-type') || '').includes('text/html')) {
            event.waitUntil(keep(res.clone()).catch(() => {}));
          }
          return res;
        })
        .catch(() => caches.match('/index.html'))
    );
    return;
  }

  event.respondWith(caches.match(request).then((cached) => cached || fetch(request)));
});
