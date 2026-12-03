'use strict';

// Stamped with the git SHA during CI builds so every deploy gets a fresh cache.
const CACHE_VERSION = '__BUILD_VERSION__';
const STATIC_CACHE = `bassdrive-static-${CACHE_VERSION}`;
const API_CACHE = 'bassdrive-api-v1';
const API_URL = 'https://bd.maido.io/api.json';

const PRECACHE_URLS = [
  './',
  'index.html',
  'flutter_bootstrap.js',
  'main.dart.js',
  'manifest.json',
  'favicon.png',
  'icons/Icon-192.png',
  'assets/AssetManifest.bin.json',
  'assets/FontManifest.json',
  'assets/assets/sync/english.txt',
  'assets/fonts/MaterialIcons-Regular.otf',
  'assets/assets/google_fonts/BigShoulders-Bold.ttf',
  'assets/assets/google_fonts/BigShoulders-ExtraBold.ttf',
  'assets/assets/google_fonts/BigShoulders-Black.ttf',
  'assets/assets/google_fonts/InstrumentSans-Regular.ttf',
  'assets/assets/google_fonts/InstrumentSans-Medium.ttf',
  'assets/assets/google_fonts/InstrumentSans-SemiBold.ttf',
  'assets/assets/google_fonts/InstrumentSans-Bold.ttf',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(STATIC_CACHE)
      .then((cache) =>
        Promise.allSettled(
          PRECACHE_URLS.map((url) =>
            cache.add(new Request(url, { cache: 'reload' })),
          ),
        ),
      )
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key !== STATIC_CACHE && key !== API_CACHE)
            .map((key) => caches.delete(key)),
        ),
      )
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  const { request } = event;

  // Never intercept non-GET or Range requests (audio streams use Range).
  if (request.method !== 'GET' || request.headers.has('range')) {
    return;
  }

  const url = new URL(request.url);

  // Stale-while-revalidate for the archive catalog JSON so repeat opens are instant.
  if (url.href === API_URL) {
    event.respondWith(staleWhileRevalidateApi(event, request));
    return;
  }

  // Only cache same-origin app shell & static assets.
  if (url.origin !== self.location.origin) {
    return;
  }

  // Never cache service worker scripts themselves.
  if (
    url.pathname.endsWith('/sw.js') ||
    url.pathname.endsWith('/flutter_service_worker.js')
  ) {
    return;
  }

  if (request.mode === 'navigate') {
    event.respondWith(handleNavigation(event, request));
    return;
  }

  event.respondWith(cacheFirstStatic(request));
});

async function staleWhileRevalidateApi(event, request) {
  const cache = await caches.open(API_CACHE);
  const cached = await cache.match(API_URL);

  const networkPromise = fetch(request)
    .then(async (response) => {
      if (response && response.ok) {
        await cache.put(API_URL, response.clone());
      }
      return response;
    })
    .catch((err) => {
      if (cached) {
        return cached;
      }
      throw err;
    });

  if (cached) {
    event.waitUntil(networkPromise.catch(() => {}));
    return cached;
  }

  return networkPromise;
}

async function handleNavigation(event, request) {
  const cache = await caches.open(STATIC_CACHE);
  const cached =
    (await cache.match('index.html')) || (await cache.match('./'));

  const networkPromise = fetch(request)
    .then(async (response) => {
      if (response && response.ok) {
        await cache.put('index.html', response.clone());
      }
      return response;
    })
    .catch((err) => {
      if (cached) {
        return cached;
      }
      throw err;
    });

  if (cached) {
    event.waitUntil(networkPromise.catch(() => {}));
    return cached;
  }

  return networkPromise;
}

async function cacheFirstStatic(request) {
  const cache = await caches.open(STATIC_CACHE);
  const cached = await cache.match(request);
  if (cached) {
    return cached;
  }

  const response = await fetch(request);
  if (response && response.status === 200 && response.type === 'basic') {
    await cache.put(request, response.clone());
  }
  return response;
}
