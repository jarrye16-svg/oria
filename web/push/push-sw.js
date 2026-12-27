const oriaHome = new URL('../', self.registration.scope);
const oriaConsent = new URL('oria-push-consent', self.registration.scope);

self.addEventListener('install', (event) => event.waitUntil(self.skipWaiting()));

self.addEventListener('push', (event) => {
  if (!event.data) return;
  let data;
  try { data = event.data.json(); } catch (_) { return; }
  if (!data || typeof data.installationId !== 'string' ||
      typeof data.eventId !== 'string' || !/^\d+$/.test(data.eventId) ||
      typeof data.title !== 'string' || typeof data.body !== 'string') return;
  event.waitUntil((async () => {
    const consent = await (await caches.open('oria-push-device-consent-v1')).match(oriaConsent);
    if (!consent || await consent.text() !== data.installationId) return;
    await self.registration.showNotification(data.title, {
      body: data.body,
      icon: new URL('icons/Icon-192.png', oriaHome).href,
      badge: new URL('favicon.png', oriaHome).href,
      tag: 'oria-family-' + data.eventId,
      renotify: false,
    });
  })());
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const client of windows) {
      if (client.url === oriaHome.href || client.url.startsWith(oriaHome.href + '#')) {
        await client.focus();
        return;
      }
    }
    await self.clients.openWindow(oriaHome.href);
  })());
});
