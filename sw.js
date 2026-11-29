/* KOSS : fonctionnement hors ligne. Réseau d'abord (3 s), sinon la copie gardée sur l'appareil. */
const CACHE = 'koss-shell-v1';
const SHELL = ['./app.html', './manifest.json', './icon-192.png', './icon-512.png', './icon-maskable-512.png', './apple-touch-icon.png'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => Promise.all(SHELL.map(u => c.add(u).catch(() => null)))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
function keyOf(req) { const u = new URL(req.url); u.search = ''; u.hash = ''; return u.toString(); }
function timeout(ms) { return new Promise((_, rej) => setTimeout(() => rej(new Error('timeout')), ms)); }
self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (url.searchParams.has('_')) return;
  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const key = keyOf(req);
    try {
      const resp = await Promise.race([fetch(req, { cache: 'no-store' }), timeout(3500)]);
      if (resp && resp.ok) cache.put(key, resp.clone());
      return resp;
    } catch (err) {
      const hit = await cache.match(key, { ignoreSearch: true });
      if (hit) return hit;
      if (req.mode === 'navigate') {
        const app = await cache.match('./app.html', { ignoreSearch: true });
        if (app) return app;
      }
      return new Response('Hors ligne et fichier non disponible.', { status: 503, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
    }
  })());
});
