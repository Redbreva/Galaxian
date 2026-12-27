#!/bin/zsh
# Builds the web game into ~/Developer/Builds/Galaxian-Web/site (GALAXIAN_WEB_BUILD_DIR to change it).
set -euo pipefail
cd "$(dirname "$0")"
BUILD="${GALAXIAN_WEB_BUILD_DIR:-$HOME/Developer/Builds/Galaxian-Web}"
SITE="$BUILD/site"
SWIFT="$HOME/Library/Developer/Toolchains/swift-6.4.4-RELEASE.xctoolchain/usr/bin/swift"
mkdir -p "$SITE"
./sync.sh

# Artwork: drawn by the Mac game's own code, once.
swift run -c release --package-path Exporter --scratch-path "$BUILD/.exporter" Exporter "$BUILD"
gzip -9 -n -c "$BUILD/atlas.raw" > "$SITE/atlas.bin"
cp "$BUILD/atlas.txt" "$SITE/atlas.txt"

"$SWIFT" build -c release --swift-sdk swift-6.4.4-RELEASE_wasm --scratch-path "$BUILD/.build"
cp "$("$SWIFT" build -c release --swift-sdk swift-6.4.4-RELEASE_wasm --scratch-path "$BUILD/.build" --show-bin-path)/GalaxianWeb.wasm" "$BUILD/galaxian.wasm"
# Shrinks the program (binaryen, kept in the build folder).
[[ -x "$BUILD/tools/node_modules/.bin/wasm-opt" ]] || npm install --silent --no-fund --no-audit --prefix "$BUILD/tools" binaryen
"$BUILD/tools/node_modules/.bin/wasm-opt" -O3 --enable-bulk-memory --enable-sign-ext --enable-nontrapping-float-to-int --enable-mutable-globals --enable-multivalue --enable-reference-types --strip-debug --strip-producers "$BUILD/galaxian.wasm" -o "$BUILD/galaxian.opt.wasm"
gzip -9 -n -c "$BUILD/galaxian.opt.wasm" > "$SITE/galaxian.bin"

# The page. ?v=BUILD becomes a mark made from the contents, so browsers fetch new files after a change and keep old ones.
V=$(cat page/* "$SITE/atlas.bin" "$SITE/atlas.txt" "$SITE/galaxian.bin" | shasum | cut -c1-10)
for f in index.html game.js render.js speaker.js; do sed "s/?v=BUILD/?v=$V/g" "page/$f" > "$SITE/$f"; done
cp page/htaccess "$SITE/.htaccess"
echo "Build $V"
ls -lA "$SITE"
