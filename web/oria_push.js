(function () {
  function decodeKey(value) {
    const padding = '='.repeat((4 - value.length % 4) % 4);
    const base64 = (value + padding).replace(/-/g, '+').replace(/_/g, '/');
    const raw = atob(base64);
    return Uint8Array.from(raw, (char) => char.charCodeAt(0));
  }

  window.oriaPushRegister = async function (publicKey) {
    if (!('serviceWorker' in navigator) || !('PushManager' in window) || !('Notification' in window)) {
      throw new Error('Este navegador não oferece notificações push.');
    }
    const permission = await Notification.requestPermission();
    if (permission !== 'granted') throw new Error('A permissão para notificações não foi concedida.');
    const base = new URL(document.querySelector('base')?.href || '/', location.href);
    const workerUrl = new URL('push/push-sw.js', base);
    const scope = new URL('push/', base).pathname;
    const registration = await navigator.serviceWorker.register(workerUrl.href, { scope });
    const subscription = await registration.pushManager.getSubscription() ||
      await registration.pushManager.subscribe({
        userVisibleOnly: true,
        applicationServerKey: decodeKey(publicKey),
      });
    const json = subscription.toJSON();
    return JSON.stringify({
      endpoint: subscription.endpoint,
      p256dh: json.keys?.p256dh,
      auth: json.keys?.auth,
    });
  };

  window.oriaPushUnregister = async function () {
    if (!('serviceWorker' in navigator)) return null;
    const base = new URL(document.querySelector('base')?.href || '/', location.href);
    const registration = await navigator.serviceWorker.getRegistration(new URL('push/', base).href);
    if (!registration) return null;
    const subscription = await registration.pushManager.getSubscription();
    if (!subscription) return null;
    const endpoint = subscription.endpoint;
    await subscription.unsubscribe();
    await registration.unregister();
    return endpoint;
  };
})();
