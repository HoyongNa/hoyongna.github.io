const CACHE_SHELL = 'groundtravel-svelte5-acados-v8.0.0';
const CACHE_DATA = 'groundtravel-data-v8.0.0';

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k !== CACHE_SHELL && k !== CACHE_DATA).map((k) => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.origin !== self.location.origin) return;

  // Immutable transit catalogs & Vite content-hashed React assets: Cache-First
  if (url.pathname.includes('/data/') || url.pathname.includes('/assets/groundtravel-')) {
    event.respondWith(
      caches.open(CACHE_DATA).then((cache) =>
        cache.match(event.request).then((hit) => {
          if (hit) return hit;
          return fetch(event.request).then((resp) => {
            if (resp && resp.status === 200) cache.put(event.request, resp.clone());
            return resp;
          });
        })
      )
    );
    return;
  }

  // App shell: Network-First (no-cache) so index.html never mismatches Vite bundle
  event.respondWith(
    fetch(event.request, { cache: 'no-cache' })
      .then((resp) => {
        if (resp && resp.status === 200) {
          const clone = resp.clone();
          caches.open(CACHE_SHELL).then((c) => c.put(event.request, clone));
        }
        return resp;
      })
      .catch(() => caches.match(event.request))
  );
});
