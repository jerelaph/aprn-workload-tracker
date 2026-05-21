/* APRN Workload Tracker service worker
 * Strategy:
 *   - App shell (HTML + manifest + icons): cache-first, refreshed in background.
 *   - CDN deps (Chart.js, jsPDF, jspdf-autotable): cache-first with long TTL.
 *   - Everything else: network-first, cache fallback.
 *
 * Bump CACHE_VERSION whenever you ship a new index.html so old clients pick it up.
 */
const CACHE_VERSION = 'v1-2026-05-21';
const SHELL_CACHE = `aprn-shell-${CACHE_VERSION}`;
const RUNTIME_CACHE = `aprn-runtime-${CACHE_VERSION}`;

const SHELL_FILES = [
  './',
  './index.html',
  './manifest.webmanifest',
  './icon-192.png',
  './icon-512.png',
  './icon-maskable-512.png',
  './apple-touch-icon.png',
  './favicon-32.png'
];

const CDN_URLS = [
  'https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js',
  'https://cdn.jsdelivr.net/npm/jspdf@2.5.1/dist/jspdf.umd.min.js',
  'https://cdn.jsdelivr.net/npm/jspdf-autotable@3.8.2/dist/jspdf.plugin.autotable.min.js'
];

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const shell = await caches.open(SHELL_CACHE);
    await shell.addAll(SHELL_FILES);
    // Pre-cache CDN deps so the app works fully offline after first load.
    const runtime = await caches.open(RUNTIME_CACHE);
    await Promise.all(CDN_URLS.map(async (url) => {
      try {
        const resp = await fetch(url, { mode: 'no-cors' });
        await runtime.put(url, resp);
      } catch (e) {
        // Network may be down at install time — that's OK, runtime fetch will retry.
      }
    }));
    self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(
      keys
        .filter(k => k !== SHELL_CACHE && k !== RUNTIME_CACHE)
        .map(k => caches.delete(k))
    );
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);

  // App shell / same-origin: cache-first, update in background.
  if (url.origin === self.location.origin) {
    event.respondWith(cacheFirst(req, SHELL_CACHE));
    return;
  }

  // CDN deps: cache-first, fallback to network.
  if (CDN_URLS.includes(req.url)) {
    event.respondWith(cacheFirst(req, RUNTIME_CACHE));
    return;
  }

  // Other cross-origin GETs: network-first, fall back to cache.
  event.respondWith(networkFirst(req, RUNTIME_CACHE));
});

async function cacheFirst(req, cacheName) {
  const cache = await caches.open(cacheName);
  const cached = await cache.match(req);
  if (cached) {
    // Refresh in the background, but return the cached copy immediately.
    fetch(req).then(resp => {
      if (resp && resp.ok) cache.put(req, resp.clone());
    }).catch(() => {});
    return cached;
  }
  try {
    const resp = await fetch(req);
    if (resp && resp.ok) cache.put(req, resp.clone());
    return resp;
  } catch (e) {
    return new Response('Offline and not in cache.', { status: 503, statusText: 'Offline' });
  }
}

async function networkFirst(req, cacheName) {
  const cache = await caches.open(cacheName);
  try {
    const resp = await fetch(req);
    if (resp && resp.ok) cache.put(req, resp.clone());
    return resp;
  } catch (e) {
    const cached = await cache.match(req);
    if (cached) return cached;
    return new Response('Offline and not in cache.', { status: 503, statusText: 'Offline' });
  }
}

// Allow the page to force an update.
self.addEventListener('message', (event) => {
  if (event.data === 'skipWaiting') self.skipWaiting();
});
