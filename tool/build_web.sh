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

flutter build web --release \
  --dart-define=API_BASE_URL=https://yanoclub.com \
  --dart-define=WEB_BASE_URL=https://yanoclub.com \
  --dart-define=ENV=production

cd build/web
# Content hash, so the URLs change exactly when the code or assets change.
id="$( (sha256sum main.dart.js; find assets -type f -exec sha256sum {} + | sort) | sha256sum | head -c 12)"
rm -rf v && mkdir -p "v/$id"
cp -a assets "v/$id/assets"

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
patch('flutter_bootstrap.js', '_flutter.loader.load({', f'_flutter.loader.load({{\n  config: {{ assetBase: "v/{v}/" }},', 1)
PY
echo "Built build/web (version $id)"
