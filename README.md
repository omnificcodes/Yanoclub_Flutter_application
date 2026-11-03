# YanoClub web build (branch `build`)

Compiled Flutter web app, ready to serve as a static site. `index.html` is at the root.

Built from `main` with:

```
./tool/build_web.sh
```

That runs `flutter build web --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=WEB_BASE_URL=https://yanoclub.com --dart-define=ENV=production`
and then stamps the build with a content hash (`flutter_bootstrap.js?v=…`, `main.dart.js?v=…`, assets under `v/<hash>/`).
nginx ignores `.htaccess` and sends no `Cache-Control`, so without the stamp browsers keep running the previous build.

Forge: create a static site, point its web directory at this branch's root, and add a rewrite so every path
serves `index.html` (the app uses hash URLs, so a plain static root also works). Nothing to build on the server.

Do not edit files here by hand; rebuild from `main` and recommit.
