# YanoClub web build (branch `build`)

Compiled Flutter web app, ready to serve as a static site. `index.html` is at the root.

Built from `main` with:

```
flutter build web --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=WEB_BASE_URL=https://yanoclub.com --dart-define=ENV=production
```

Forge: create a static site, point its web directory at this branch's root, and add a rewrite so every path
serves `index.html` (the app uses hash URLs, so a plain static root also works). Nothing to build on the server.

Do not edit files here by hand; rebuild from `main` and recommit.
