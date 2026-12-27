(function () {
  const base = new URL(document.querySelector('base')?.href || '/', location.href);
  const scope = new URL('push/', base);
  const consentUrl = new URL('oria-push-consent', scope);
  const cacheName = 'oria-push-device-consent-v1';
  const preferenceKey = 'oria.webPush.device.v1';
  let mutation = Promise.resolve();

  function changeDevice(work) {
    const pending = mutation.then(work);
    mutation = pending.catch(() => {});
    return pending;
  }

  function unsupported() {
    if (!window.isSecureContext) return 'unsupported';
    const ios = /iP(?:hone|ad|od)/.test(navigator.userAgent) ||
      (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    if (ios && !navigator.standalone && !matchMedia('(display-mode: standalone)').matches &&
      !matchMedia('(display-mode: fullscreen)').matches) return 'installRequired';
    return !('serviceWorker' in navigator) || !('PushManager' in window) ||
      !('Notification' in window) || !('caches' in window) ? 'unsupported' : null;
  }

  function preference() {
    return JSON.parse(localStorage.getItem(preferenceKey) || 'null');
  }

  function decodeKey(value) {
    const padding = '='.repeat((4 - value.length % 4) % 4);
    const raw = atob((value + padding).replace(/-/g, '+').replace(/_/g, '/'));
    return Uint8Array.from(raw, (char) => char.charCodeAt(0));
  }

  async function registration() {
    const current = await navigator.serviceWorker.getRegistration(scope.href);
    return current?.scope === scope.href ? current : null;
  }

  async function getConsent() {
    const response = await (await caches.open(cacheName)).match(consentUrl);
    return response ? await response.text() : null;
  }

  async function clearDevice() {
    const pref = preference();
    if (pref) localStorage.setItem(preferenceKey, JSON.stringify({ ...pref, enabled: false }));
    try {
      await (await caches.open(cacheName)).delete(consentUrl);
    } finally {
      const worker = await registration();
      const subscription = await worker?.pushManager.getSubscription();
      if (subscription) await subscription.unsubscribe();
      for (const notification of await worker?.getNotifications() || []) notification.close();
    }
  }

  async function activeRegistration() {
    const worker = await navigator.serviceWorker.register(new URL('push-sw.js', scope), {
      scope: scope.pathname,
    });
    for (let count = 0; count < 40; count++) {
      if (worker.active?.state === 'activated') return worker;
      await new Promise((resolve) => setTimeout(resolve, 250));
    }
    throw new Error('Push worker unavailable');
  }

  window.oriaPushInspect = async function () {
    const reason = unsupported();
    if (reason) return JSON.stringify({ permission: reason });
    await mutation;
    const pref = preference();
    const worker = await registration();
    const subscription = await worker?.pushManager.getSubscription();
    const expired = subscription?.expirationTime != null && subscription.expirationTime <= Date.now();
    return JSON.stringify({
      permission: Notification.permission,
      owner: pref?.owner,
      installationId: pref?.installationId,
      enabled: pref?.enabled === true,
      confirmed: await getConsent() === pref?.installationId,
      endpoint: !expired ? subscription?.endpoint : null,
    });
  };

  window.oriaPushRequestPermission = async function () {
    return unsupported() || Notification.requestPermission();
  };

  window.oriaPushRegister = (publicKey, owner, renew) => changeDevice(async () => {
    if (unsupported() || Notification.permission !== 'granted') throw new Error('Permission required');
    let pref = preference();
    // An installation ID never transfers from one account to another.
    if (pref?.owner && pref.owner !== owner) await clearDevice();
    if (pref?.owner !== owner) pref = { owner, installationId: crypto.randomUUID(), enabled: false };
    localStorage.setItem(preferenceKey, JSON.stringify(pref));
    const worker = await activeRegistration();
    const key = decodeKey(publicKey);
    let sub = await worker.pushManager.getSubscription();
    if (sub) {
      const subscribedKey = new Uint8Array(sub.options.applicationServerKey || []);
      const expired = sub.expirationTime != null && sub.expirationTime <= Date.now();
      if (renew || expired || key.length !== subscribedKey.length ||
          key.some((value, index) => value !== subscribedKey[index])) {
        await sub.unsubscribe();
        sub = null;
      }
    }
    sub ||= await worker.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key });
    const details = sub.toJSON();
    return JSON.stringify({
      installationId: pref.installationId,
      endpoint: sub.endpoint, p256dh: details.keys?.p256dh, auth: details.keys?.auth,
    });
  });

  window.oriaPushConfirm = (owner, installationId) => changeDevice(async () => {
    const pref = preference();
    if (pref?.owner !== owner || pref.installationId !== installationId) throw new Error('Account changed');
    const cache = await caches.open(cacheName);
    const live = preference();
    if (live?.owner !== owner || live.installationId !== installationId) throw new Error('Account changed');
    await cache.put(consentUrl, new Response(installationId));
    localStorage.setItem(preferenceKey, JSON.stringify({ ...live, enabled: true }));
    return true;
  });

  window.oriaPushStop = () => changeDevice(async () => {
    if (!unsupported()) await clearDevice();
    return true;
  });

  window.oriaPushSyncAccount = (owner) => changeDevice(async () => {
    if (!unsupported() && preference()?.owner !== owner) {
      const worker = await registration();
      if (worker || preference()) await clearDevice();
    }
    return true;
  });
})();
