#!/bin/sh
# Builds the page from flutter_app/ into web/. Only needed after a change to the page: the finished page is part of the course.
# Usage: tools/build_page.sh          Another Flutter: FLUTTER=/path/to/flutter tools/build_page.sh
set -e
cd "$(dirname "$0")/../flutter_app"
"${FLUTTER:-flutter}" pub get
"${FLUTTER:-flutter}" build web --release --no-web-resources-cdn --no-wasm-dry-run
new=../web.new
rm -rf "$new"
mkdir "$new"
cp -R build/web/. "$new"
# Drawing engines that this page does not use, and files for Flutter's own debugging.
rm -rf "$new"/canvaskit/skwasm* "$new"/canvaskit/wimp* "$new"/canvaskit/webparagraph "$new"/flutter_service_worker.js "$new"/.last_build_id
find "$new" \( -name '*.symbols' -o -name '*.map' \) -delete
cp -R letters "$new/letters"
rm -rf ../web
mv "$new" ../web
echo "The page is ready in web/. Reload it in the browser."
