#!/usr/bin/env bash
# Builds the production web app into build/web, ready to commit to the `build` branch.
#
# app.yanoclub.com is served by nginx, which ignores the .htaccess cache headers and sends no
# Cache-Control at all, so browsers keep main.dart.js and fonts for hours after a deploy. This
# script stamps every build with its own URLs so each deploy is downloaded fresh:
#   - index.html loads flutter_bootstrap.js?v=<id>
#   - flutter_bootstrap.js loads main.dart.js?v=<id>
#   - fonts/images are served from v/<id>/assets/ (root assets/ is kept for tabs still on an old build)
# CanvasKit already comes from gstatic.com under the engine revision, so it is versioned by Flutter.
set -euo pipefail
cd "$(dirname "$0")/.."

# --pwa-strategy=none: no service worker. With one, a phone keeps running the previous build until a later
# launch and a new deploy "does not show up"; the URL stamps below already make every deploy load fresh.
flutter build web --release \
  --pwa-strategy=none \
  --dart-define=API_BASE_URL=https://yanoclub.com \
  --dart-define=WEB_BASE_URL=https://yanoclub.com \
  --dart-define=ENV=production

cd build/web
# Content hash, so the URLs change exactly when the code or assets change.
id="$( (sha256sum main.dart.js; find assets -type f -exec sha256sum {} + | sort) | sha256sum | head -c 12)"
rm -rf v && mkdir -p "v/$id"
cp -a assets "v/$id/assets"

# Same three patches in Python or, where only PHP exists (Windows/XAMPP: `python3` there is
# often just the Microsoft Store shortcut), in PHP. Both fail loudly if Flutter's output changed.
if python3 -c 'import sys' >/dev/null 2>&1; then
python3 - "$id" <<'PY'
import sys
v = sys.argv[1]

def patch(path, old, new, count=None):
    s = open(path, encoding='utf-8').read()
    n = s.count(old)
    if n == 0 or (count is not None and n != count):
        sys.exit(f'{path}: expected {count or "some"} x {old!r}, found {n}; Flutter output changed, update tool/build_web.sh')
    open(path, 'w', encoding='utf-8').write(s.replace(old, new))

patch('index.html', 'src="flutter_bootstrap.js"', f'src="flutter_bootstrap.js?v={v}"', 1)
patch('flutter_bootstrap.js', '"main.dart.js"', f'"main.dart.js?v={v}"')
# Older Flutter writes `_flutter.loader.load({ serviceWorkerSettings: … })`; since 3.4x it writes `_flutter.loader.load();`.
if '_flutter.loader.load({' in open('flutter_bootstrap.js', encoding='utf-8').read():
    patch('flutter_bootstrap.js', '_flutter.loader.load({', f'_flutter.loader.load({{\n  config: {{ assetBase: "v/{v}/" }},', 1)
else:
    patch('flutter_bootstrap.js', '_flutter.loader.load();', f'_flutter.loader.load({{\n  config: {{ assetBase: "v/{v}/" }},\n}});', 1)
# No service worker at all: --pwa-strategy=none still registers an empty one, which would fight the
# unregister in index.html on every launch. Drop the registration and the file.
import re, os
s = open('flutter_bootstrap.js', encoding='utf-8').read()
s2 = re.sub(r'\s*serviceWorkerSettings:\s*\{[^}]*\},?', '', s, count=1)
# Newer Flutter passes no serviceWorkerSettings at all: then there is nothing to remove.
if s2 == s and re.search(r'serviceWorkerSettings:\s*\{', s):
    sys.exit('flutter_bootstrap.js: the serviceWorkerSettings block could not be removed; Flutter output changed, update tool/build_web.sh')
open('flutter_bootstrap.js', 'w', encoding='utf-8').write(s2)
if os.path.exists('flutter_service_worker.js'):
    os.remove('flutter_service_worker.js')
PY
elif command -v php >/dev/null 2>&1; then
php -r '
$v = $argv[1];
function patch($path, $old, $new, $count = null) {
    $s = file_get_contents($path);
    $n = substr_count($s, $old);
    if ($n === 0 || ($count !== null && $n !== $count)) {
        fwrite(STDERR, "$path: expected " . ($count ?? "some") . " x $old, found $n; Flutter output changed, update tool/build_web.sh\n");
        exit(1);
    }
    file_put_contents($path, str_replace($old, $new, $s));
}
patch("index.html", "src=\"flutter_bootstrap.js\"", "src=\"flutter_bootstrap.js?v=$v\"", 1);
patch("flutter_bootstrap.js", "\"main.dart.js\"", "\"main.dart.js?v=$v\"");
// Older Flutter writes `_flutter.loader.load({ serviceWorkerSettings: … })`; since 3.4x it writes `_flutter.loader.load();`.
if (str_contains(file_get_contents("flutter_bootstrap.js"), "_flutter.loader.load({")) {
    patch("flutter_bootstrap.js", "_flutter.loader.load({", "_flutter.loader.load({\n  config: { assetBase: \"v/$v/\" },", 1);
} else {
    patch("flutter_bootstrap.js", "_flutter.loader.load();", "_flutter.loader.load({\n  config: { assetBase: \"v/$v/\" },\n});", 1);
}
// No service worker at all: --pwa-strategy=none still registers an empty one, which would fight the
// unregister in index.html on every launch. Drop the registration and the file.
$s = file_get_contents("flutter_bootstrap.js");
$s2 = preg_replace("/\s*serviceWorkerSettings:\s*\{[^}]*\},?/", "", $s, 1);
// Newer Flutter passes no serviceWorkerSettings at all: then there is nothing to remove.
if ($s2 === $s && preg_match("/serviceWorkerSettings:\s*\{/", $s)) { fwrite(STDERR, "flutter_bootstrap.js: the serviceWorkerSettings block could not be removed; Flutter output changed, update tool/build_web.sh\n"); exit(1); }
file_put_contents("flutter_bootstrap.js", $s2);
if (file_exists("flutter_service_worker.js")) { unlink("flutter_service_worker.js"); }
' "$id"
else
  echo "Need python3 or php to stamp the build" >&2
  exit 1
fi
echo "Built build/web (version $id)"
