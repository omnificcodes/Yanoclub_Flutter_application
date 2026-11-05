'use strict';
const MANIFEST = 'flutter-app-manifest';
const TEMP = 'flutter-temp-cache';
const CACHE_NAME = 'flutter-app-cache';

const RESOURCES = {"assets/AssetManifest.bin": "5d56cea67e06e016b4d829a1ffe72648",
"assets/AssetManifest.bin.json": "b3d02980f7f7801ab0bf9c5200eeaa21",
"assets/AssetManifest.json": "ffac2c0cc6efeef457129770b848bcd6",
"assets/assets/images/icon.png": "1f0928adf1f3bc066da6df21b2efda83",
"assets/assets/images/logo.png": "3725de98dfa2a41108f7e35a7cf29e20",
"assets/assets/images/logo_white.png": "cc18ef886248eafd13cb563cf18b14bf",
"assets/assets/images/mark.png": "e8d84b6d8e7496ae8703b060f3c53762",
"assets/assets/sounds/new_order.wav": "c12f17b44d77fb5bd88ea25357a1019d",
"assets/FontManifest.json": "b740a59a6b9ace361f84e9c31f28fce9",
"assets/fonts/MaterialIcons-Regular.otf": "064e3d8bbd6345d611d2442235bd429f",
"assets/NOTICES": "cfcd9263108abfee27fde97c3190f082",
"assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w100.ttf": "12b67c3419fdeffa25f304eb559d19b2",
"assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w200.ttf": "c4b9eed0fe2464818495d4fd8f418039",
"assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w300.ttf": "23a4fb38b49f69a84464b0b078741b39",
"assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w400.ttf": "6f82d3d444b79e62baffdcd230bbedef",
"assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w500.ttf": "e00607f9745d083ff75dc0b7ae438461",
"assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w600.ttf": "f981de846262d993335825e2ef9bdbae",
"assets/packages/lucide_icons_flutter/assets/lucide.ttf": "f86bdd10f81fa87b7f969e0bbdc60653",
"assets/shaders/ink_sparkle.frag": "ecc85a2e95f5e9f53123dcaf8cb9b6ce",
"canvaskit/canvaskit.js": "728b2d477d9b8c14593d4f9b82b484f3",
"canvaskit/canvaskit.js.symbols": "bdcd3835edf8586b6d6edfce8749fb77",
"canvaskit/canvaskit.wasm": "7a3f4ae7d65fc1de6a6e7ddd3224bc93",
"canvaskit/chromium/canvaskit.js": "8191e843020c832c9cf8852a4b909d4c",
"canvaskit/chromium/canvaskit.js.symbols": "b61b5f4673c9698029fa0a746a9ad581",
"canvaskit/chromium/canvaskit.wasm": "f504de372e31c8031018a9ec0a9ef5f0",
"canvaskit/skwasm.js": "ea559890a088fe28b4ddf70e17e60052",
"canvaskit/skwasm.js.symbols": "e72c79950c8a8483d826a7f0560573a1",
"canvaskit/skwasm.wasm": "39dd80367a4e71582d234948adc521c0",
"favicon.png": "5dcef449791fa27946b3d35ad8803796",
"flutter.js": "83d881c1dbb6d6bcd6b42e274605b69c",
"flutter_bootstrap.js": "b04e311a6864cf8e69d0c0917a6fbc6e",
"icons/Icon-192.png": "ac9a721a12bbc803b44f645561ecb1e1",
"icons/Icon-512.png": "96e752610906ba2a93c65f8abe1645f1",
"icons/Icon-maskable-192.png": "c457ef57daa1d16f64b27b786ec2ea3c",
"icons/Icon-maskable-512.png": "301a7604d45b3e739efc881eb04896ea",
"index.html": "e5d20f45f11724eded66b09102f470d8",
"/": "e5d20f45f11724eded66b09102f470d8",
"main.dart.js": "4ee0842b5ca9495ba09f1e55552d0238",
"manifest.json": "e9402fdf07987ffd155edc9b718a8193",
"v/a69da48c37cb/assets/AssetManifest.bin": "5d56cea67e06e016b4d829a1ffe72648",
"v/a69da48c37cb/assets/AssetManifest.bin.json": "b3d02980f7f7801ab0bf9c5200eeaa21",
"v/a69da48c37cb/assets/AssetManifest.json": "ffac2c0cc6efeef457129770b848bcd6",
"v/a69da48c37cb/assets/assets/images/icon.png": "1f0928adf1f3bc066da6df21b2efda83",
"v/a69da48c37cb/assets/assets/images/logo.png": "3725de98dfa2a41108f7e35a7cf29e20",
"v/a69da48c37cb/assets/assets/images/logo_white.png": "cc18ef886248eafd13cb563cf18b14bf",
"v/a69da48c37cb/assets/assets/images/mark.png": "e8d84b6d8e7496ae8703b060f3c53762",
"v/a69da48c37cb/assets/assets/sounds/new_order.wav": "c12f17b44d77fb5bd88ea25357a1019d",
"v/a69da48c37cb/assets/FontManifest.json": "b740a59a6b9ace361f84e9c31f28fce9",
"v/a69da48c37cb/assets/fonts/MaterialIcons-Regular.otf": "064e3d8bbd6345d611d2442235bd429f",
"v/a69da48c37cb/assets/NOTICES": "9c6448532afd6805a0271d8d7e129053",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w100.ttf": "12b67c3419fdeffa25f304eb559d19b2",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w200.ttf": "c4b9eed0fe2464818495d4fd8f418039",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w300.ttf": "23a4fb38b49f69a84464b0b078741b39",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w400.ttf": "6f82d3d444b79e62baffdcd230bbedef",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w500.ttf": "e00607f9745d083ff75dc0b7ae438461",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/build_font/LucideVariable-w600.ttf": "f981de846262d993335825e2ef9bdbae",
"v/a69da48c37cb/assets/packages/lucide_icons_flutter/assets/lucide.ttf": "f86bdd10f81fa87b7f969e0bbdc60653",
"v/a69da48c37cb/assets/shaders/ink_sparkle.frag": "ecc85a2e95f5e9f53123dcaf8cb9b6ce",
"version.json": "12154b143bf21f91cf62bd2d8e89bf97"};
// The application shell files that are downloaded before a service worker can
// start.
const CORE = ["main.dart.js",
"index.html",
"flutter_bootstrap.js",
"assets/AssetManifest.bin.json",
"assets/FontManifest.json"];

// During install, the TEMP cache is populated with the application shell files.
self.addEventListener("install", (event) => {
  self.skipWaiting();
  return event.waitUntil(
    caches.open(TEMP).then((cache) => {
      return cache.addAll(
        CORE.map((value) => new Request(value, {'cache': 'reload'})));
    })
  );
});
// During activate, the cache is populated with the temp files downloaded in
// install. If this service worker is upgrading from one with a saved
// MANIFEST, then use this to retain unchanged resource files.
self.addEventListener("activate", function(event) {
  return event.waitUntil(async function() {
    try {
      var contentCache = await caches.open(CACHE_NAME);
      var tempCache = await caches.open(TEMP);
      var manifestCache = await caches.open(MANIFEST);
      var manifest = await manifestCache.match('manifest');
      // When there is no prior manifest, clear the entire cache.
      if (!manifest) {
        await caches.delete(CACHE_NAME);
        contentCache = await caches.open(CACHE_NAME);
        for (var request of await tempCache.keys()) {
          var response = await tempCache.match(request);
          await contentCache.put(request, response);
        }
        await caches.delete(TEMP);
        // Save the manifest to make future upgrades efficient.
        await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
        // Claim client to enable caching on first launch
        self.clients.claim();
        return;
      }
      var oldManifest = await manifest.json();
      var origin = self.location.origin;
      for (var request of await contentCache.keys()) {
        var key = request.url.substring(origin.length + 1);
        if (key == "") {
          key = "/";
        }
        // If a resource from the old manifest is not in the new cache, or if
        // the MD5 sum has changed, delete it. Otherwise the resource is left
        // in the cache and can be reused by the new service worker.
        if (!RESOURCES[key] || RESOURCES[key] != oldManifest[key]) {
          await contentCache.delete(request);
        }
      }
      // Populate the cache with the app shell TEMP files, potentially overwriting
      // cache files preserved above.
      for (var request of await tempCache.keys()) {
        var response = await tempCache.match(request);
        await contentCache.put(request, response);
      }
      await caches.delete(TEMP);
      // Save the manifest to make future upgrades efficient.
      await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
      // Claim client to enable caching on first launch
      self.clients.claim();
      return;
    } catch (err) {
      // On an unhandled exception the state of the cache cannot be guaranteed.
      console.error('Failed to upgrade service worker: ' + err);
      await caches.delete(CACHE_NAME);
      await caches.delete(TEMP);
      await caches.delete(MANIFEST);
    }
  }());
});
// The fetch handler redirects requests for RESOURCE files to the service
// worker cache.
self.addEventListener("fetch", (event) => {
  if (event.request.method !== 'GET') {
    return;
  }
  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);
  // Redirect URLs to the index.html
  if (key.indexOf('?v=') != -1) {
    key = key.split('?v=')[0];
  }
  if (event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {
    key = '/';
  }
  // If the URL is not the RESOURCE list then return to signal that the
  // browser should take over.
  if (!RESOURCES[key]) {
    return;
  }
  // If the URL is the index.html, perform an online-first request.
  if (key == '/') {
    return onlineFirst(event);
  }
  event.respondWith(caches.open(CACHE_NAME)
    .then((cache) =>  {
      return cache.match(event.request).then((response) => {
        // Either respond with the cached resource, or perform a fetch and
        // lazily populate the cache only if the resource was successfully fetched.
        return response || fetch(event.request).then((response) => {
          if (response && Boolean(response.ok)) {
            cache.put(event.request, response.clone());
          }
          return response;
        });
      })
    })
  );
});
self.addEventListener('message', (event) => {
  // SkipWaiting can be used to immediately activate a waiting service worker.
  // This will also require a page refresh triggered by the main worker.
  if (event.data === 'skipWaiting') {
    self.skipWaiting();
    return;
  }
  if (event.data === 'downloadOffline') {
    downloadOffline();
    return;
  }
});
// Download offline will check the RESOURCES for all files not in the cache
// and populate them.
async function downloadOffline() {
  var resources = [];
  var contentCache = await caches.open(CACHE_NAME);
  var currentContent = {};
  for (var request of await contentCache.keys()) {
    var key = request.url.substring(origin.length + 1);
    if (key == "") {
      key = "/";
    }
    currentContent[key] = true;
  }
  for (var resourceKey of Object.keys(RESOURCES)) {
    if (!currentContent[resourceKey]) {
      resources.push(resourceKey);
    }
  }
  return contentCache.addAll(resources);
}
// Attempt to download the resource online before falling back to
// the offline cache.
function onlineFirst(event) {
  return event.respondWith(
    fetch(event.request).then((response) => {
      return caches.open(CACHE_NAME).then((cache) => {
        cache.put(event.request, response.clone());
        return response;
      });
    }).catch((error) => {
      return caches.open(CACHE_NAME).then((cache) => {
        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          throw error;
        });
      });
    })
  );
}
