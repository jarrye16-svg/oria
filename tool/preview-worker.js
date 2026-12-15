'use strict';
const prefix = 'oria-preview-';
const cacheName = '__PREVIEW_CACHE__';
const scope = new URL(self.registration.scope);
const index = new URL('index.html', scope);
const bootstrap = new URL('__PREVIEW_BOOTSTRAP__', scope);

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    await cache.addAll([index.href, bootstrap.href]);
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    await Promise.all((await caches.keys())
      .filter(name => name.startsWith(prefix) && name !== cacheName)
      .map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== 'GET' || url.origin !== scope.origin ||
      !url.pathname.startsWith(scope.pathname)) return;
  if (request.mode === 'navigate') {
    // Cache only the static shell, never a navigation URL bearing auth data.
    event.respondWith(fetch(request).catch(async () =>
      (await (await caches.open(cacheName)).match(index.href)) ?? Response.error()));
    return;
  }
  if (!/\.[a-f0-9]{16}\.js$/.test(url.pathname)) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    const cached = await cache.match(request);
    if (cached) return cached;
    const response = await fetch(request);
    if (response.ok) await cache.put(request, response.clone());
    return response;
  })());
});
