const CACHE_NAME = "green-bell-workspace-shell-v1";
const APP_SCOPE = "/workspace/";

self.addEventListener("install", event => {
  self.skipWaiting();
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(key => key.startsWith("green-bell-workspace-") && key !== CACHE_NAME).map(key => caches.delete(key)));
    await self.clients.claim();
  })());
});

// Keep authenticated workspace pages network-only. Do not cache member or admin data
// on a shared phone. Static/offline caching can be added later for non-sensitive assets.
self.addEventListener("fetch", event => {
  const request = event.request;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin || !url.pathname.startsWith(APP_SCOPE)) return;
  if (request.mode === "navigate") {
    event.respondWith(fetch(request));
  }
});

self.addEventListener("push", event => {
  let payload = {};
  try { payload = event.data ? event.data.json() : {}; }
  catch (_) { payload = { body: event.data ? event.data.text() : "" }; }
  const title = payload.title || "Green Bell Workspace";
  const options = {
    body: payload.body || "You have a new workspace update.",
    icon: "/workspace/app-icon.svg",
    badge: "/workspace/app-icon.svg",
    tag: payload.tag || "green-bell-update",
    data: { url: payload.url || "/workspace/" },
    renotify: Boolean(payload.renotify)
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", event => {
  event.notification.close();
  const target = new URL(event.notification.data?.url || "/workspace/", self.location.origin);
  if (!target.pathname.startsWith(APP_SCOPE)) target.pathname = APP_SCOPE;
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if (client.url.startsWith(self.location.origin + APP_SCOPE) && "focus" in client) {
        await client.focus();
        if ("navigate" in client) await client.navigate(target.href);
        return;
      }
    }
    await self.clients.openWindow(target.href);
  })());
});
