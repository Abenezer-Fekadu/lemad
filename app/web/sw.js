// Takes everything from the network while there is one, so that the parts always belong together,
// and from what was kept when there is none or it is too slow.
const kept = 'lemad';

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

self.addEventListener('fetch', (e) => {
  const r = e.request;
  if (r.method !== 'GET' || new URL(r.url).origin !== location.origin) return;
  e.respondWith((async () => {
    const cache = await caches.open(kept);
    const old = await cache.match(r, { ignoreSearch: true });
    const net = fetch(r, { cache: 'no-cache' }).then((a) => {
      if (a.ok) cache.put(r, a.clone());
      return a;
    });
    if (!old) return net;
    const slow = new Promise((done) => setTimeout(() => done(old), 4000));
    return Promise.race([net.catch(() => old), slow]);
  })());
});
