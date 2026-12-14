// Offline cache for the golf assistant: app page, 3D library and aerial photo tiles.
const CACHE = 'golf-v1';
self.addEventListener('install', e => { self.skipWaiting(); e.waitUntil(caches.open(CACHE).then(c => c.addAll(['./', './index.html', './manifest.webmanifest']).catch(() => {}))); });
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', e => {
  const u = e.request.url;
  if (e.request.method !== 'GET' || /open-meteo/.test(u)) return;   // weather is always live
  const tile = /data\.geopf\.fr|cdnjs\.cloudflare\.com/.test(u);
  if (tile) {   // cache first: photos and the 3D library rarely change
    e.respondWith(caches.open(CACHE).then(c => c.match(u).then(hit => hit || fetch(e.request).then(r => { if (r.ok || r.type === 'opaque') c.put(u, r.clone()); return r; }))));
  } else if (new URL(u).origin === location.origin) {   // the app itself: network first, cache when offline
    e.respondWith(fetch(e.request).then(r => { const cp = r.clone(); caches.open(CACHE).then(c => c.put(e.request, cp)); return r; }).catch(() => caches.match(e.request).then(r => r || caches.match('./index.html'))));
  }
});
