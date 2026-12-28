// 인터넷이 없어도 열리도록 저장해 둔다. 연결되면 항상 새 파일을 먼저 쓴다.
const files = ["./", "index.html", "style.css", "app.js", "store.js", "brain.js", "character.js",
  "vendor/anthropic.js", "manifest.webmanifest", "icons/icon-192.png"];
self.addEventListener("install", (e) => e.waitUntil(caches.open("v2").then((c) => c.addAll(files))));
self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET" || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith(fetch(e.request).then((response) => {
    if (response.ok) { const copy = response.clone(); caches.open("v2").then((c) => c.put(e.request, copy)); }
    return response;
  }).catch(() => caches.match(e.request)));
});
