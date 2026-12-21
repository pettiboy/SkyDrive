// Only the public demo shell. A waitlist submission never enters this cache.
const cacheName = "skydrive-demo-v10";
const assets = [
  "/", "/style.css", "/tour.css", "/site.js", "/tour.js", "/manifest.webmanifest",
  "/assets/mark.svg", "/assets/alpine.webp", "/assets/foothills.webp", "/assets/dock.svg",
  "/assets/instrument-italic.woff2", "/assets/manrope.woff2", "/assets/get-demo.png",
  "/assets/sky-180.png", "/assets/sky-192.png", "/assets/sky-512.png"
];
self.addEventListener("install", event => {
  event.waitUntil(caches.open(cacheName).then(cache => cache.addAll(assets)));
});
self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith("skydrive-demo-") && key !== cacheName) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});
self.addEventListener("fetch", event => {
  const req = event.request;
  const url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== self.location.origin || !assets.includes(url.pathname)) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    try {
      const response = await fetch(req);
      if (response.ok || response.status < 500) return response;
      return await cache.match(url.pathname) || response;
    } catch {
      return await cache.match(url.pathname) || Response.error();
    }
  })());
});
