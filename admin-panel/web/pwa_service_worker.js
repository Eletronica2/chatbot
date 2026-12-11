'use strict';

// Shell-only SW: static assets for installability/offline shell.
// Never caches API, authenticated, or opaque cross-origin private responses.
const CACHE_VERSION = 'atende-pwa-v3-20261203';
const SHELL_CACHE = `shell-${CACHE_VERSION}`;
const PRECACHE = [
  './',
  './index.html',
  './manifest.json',
  './favicon.png',
  './version.json',
  './flutter_bootstrap.js',
  './flutter.js',
  './main.dart.js',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png',
  './icons/apple-touch-icon-180.png',
];

const API_HOST_HINTS = [
  'api.meuatendeai.com.br',
  'localhost:8000',
  '127.0.0.1:8000',
];

function isPrivateRequest(request, url) {
  if (request.method !== 'GET' && request.method !== 'HEAD') return true;
  if (request.headers.has('Authorization')) return true;
  if (request.headers.get('X-Atende-Auth') === '1') return true;
  const dest = request.destination;
  if (dest === 'document') return false;
  if (API_HOST_HINTS.some((h) => url.host.includes(h) || url.hostname === h)) return true;
  if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/v1/')) return true;
  if (url.searchParams.has('token') || url.searchParams.has('access_token')) return true;
  return false;
}

function isStaticAsset(url) {
  if (url.origin !== self.location.origin) return false;
  const path = url.pathname;
  return (
    path.endsWith('.js') ||
    path.endsWith('.css') ||
    path.endsWith('.png') ||
    path.endsWith('.jpg') ||
    path.endsWith('.jpeg') ||
    path.endsWith('.svg') ||
    path.endsWith('.webp') ||
    path.endsWith('.woff') ||
    path.endsWith('.woff2') ||
    path.endsWith('.ttf') ||
    path.endsWith('.wasm') ||
    path.endsWith('.json') ||
    path.endsWith('.html') ||
    path.endsWith('flutter.js') ||
    path.includes('/assets/') ||
    path.includes('/canvaskit/') ||
    path.includes('/icons/') ||
    path.endsWith('/manifest.json') ||
    path.endsWith('/favicon.png')
  );
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(SHELL_CACHE);
      await Promise.all(
        PRECACHE.map(async (entry) => {
          try {
            const req = new Request(entry, { cache: 'reload' });
            const res = await fetch(req);
            if (res && res.ok) await cache.put(req, res.clone());
          } catch (_) {}
        }),
      );
      await self.skipWaiting();
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(
        keys
          .filter((key) => key.startsWith('shell-') && key !== SHELL_CACHE)
          .map((key) => caches.delete(key)),
      );
      // Drop legacy Flutter/app caches that may hold stale icons or mixed responses.
      await Promise.all(
        keys
          .filter((key) => key.includes('flutter') || key.includes('content-') || key.includes('offline'))
          .map((key) => caches.delete(key)),
      );
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('message', (event) => {
  if (event.data === 'SKIP_WAITING') self.skipWaiting();
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  let url;
  try {
    url = new URL(request.url);
  } catch (_) {
    return;
  }

  if (isPrivateRequest(request, url)) {
    return; // network default — never touch cache
  }

  if (request.mode === 'navigate') {
    event.respondWith(
      (async () => {
        try {
          const fresh = await fetch(request);
          const cache = await caches.open(SHELL_CACHE);
          cache.put('./index.html', fresh.clone()).catch(() => {});
          return fresh;
        } catch (_) {
          const cached = await caches.match('./index.html');
          return cached || Response.error();
        }
      })(),
    );
    return;
  }

  if (!isStaticAsset(url)) {
    return;
  }

  event.respondWith(
    (async () => {
      const cache = await caches.open(SHELL_CACHE);
      const cached = await cache.match(request, { ignoreSearch: true });
      const networkPromise = fetch(request)
        .then((response) => {
          if (
            response &&
            response.ok &&
            response.type === 'basic' &&
            !response.headers.get('Authorization')
          ) {
            cache.put(request, response.clone()).catch(() => {});
          }
          return response;
        })
        .catch(() => null);
      if (cached) {
        networkPromise.catch(() => {});
        return cached;
      }
      const fresh = await networkPromise;
      return fresh || Response.error();
    })(),
  );
});
