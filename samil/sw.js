// Zero-Block PWA Service Worker (v3):
// Never intercepts HTML navigation or API/SSE streams so Samsung Internet / Chrome PWA splash dismisses immediately!
const CACHE_NAME = 'samil-sunday-school-v3';

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});
