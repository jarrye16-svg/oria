self.addEventListener('push', (event) => {
  if (!event.data) return;
  let data = {};
  try { data = event.data.json(); } catch (_) { data = { body: event.data.text() }; }
  const title = data.title || 'Atividade da família';
  const options = {
    body: data.body || 'Uma pessoa da sua casa atualizou o Oria.',
    icon: '../apple-touch-icon.png',
    badge: '../favicon.png',
    data: { url: data.url || '/oria/' },
    tag: `oria-family-${data.eventId || Date.now()}`,
    renotify: true,
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const target = new URL(event.notification.data?.url || '/oria/', self.location.origin).href;
  event.waitUntil((async () => {
    const clients = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const client of clients) {
      if (client.url.startsWith(new URL('/oria/', self.location.origin).href)) {
        await client.focus();
        return;
      }
    }
    await self.clients.openWindow(target);
  })());
});
