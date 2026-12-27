#!/bin/zsh
# Copies the game's own source, and the BBCGameKit release it uses. The only change is that imports of Apple's
# frameworks become "import AppleShims". Run by build.sh, so the web build always follows the Mac game.
set -euo pipefail
cd "$(dirname "$0")"
GAME=".."
BUILD="${GALAXIAN_WEB_BUILD_DIR:-$HOME/Developer/Builds/Galaxian-Web}"
swift package --package-path "$GAME" --scratch-path "$BUILD/.kit" resolve
KIT="$BUILD/.kit/checkouts/BBCGameKit"
OUT="$PWD/Sources/Generated"
mkdir -p "$OUT"/{BBCFrame,BBCController,BBCHighScores,GalaxianCore,GalaxianApp} Exporter/Sources/Exporter

APPLE='AppKit|AVFoundation|Accelerate|CoreGraphics|CoreHaptics|CoreText|Foundation|GameController|Metal|MetalKit|QuartzCore|os|simd'
web() { sed -E "s/^import ($APPLE)$/import AppleShims/" }

web < "$KIT/Sources/BBCFrame/BBCFrame.swift" > "$OUT/BBCFrame/BBCFrame.swift"
web < "$KIT/Sources/BBCController/BBCController.swift" > "$OUT/BBCController/BBCController.swift"
web < "$KIT/Sources/BBCHighScores/BBCHighScores.swift" > "$OUT/BBCHighScores/BBCHighScores.swift"
for f in "$GAME"/Sources/GalaxianCore/*.swift; do web < "$f" > "$OUT/GalaxianCore/$(basename "$f")"; done
for f in GameScene Effects Batch Input Audio; do web < "$GAME/Sources/GalaxianApp/$f.swift" > "$OUT/GalaxianApp/$f.swift"; done

# The parts of three more files that are not tied to Metal or Core Graphics.
sed '/^final class Renderer/,$d' "$GAME/Sources/GalaxianApp/Renderer.swift" | web > "$OUT/GalaxianApp/FrameData.swift"
sed '/^\/\/\/ Builds the single texture atlas/,$d' "$GAME/Sources/GalaxianApp/Atlas.swift" | web > "$OUT/GalaxianApp/AtlasTypes.swift"
# Int is 32 bits on the web, where 1 << 53 would be 0, so that one number is written out in full.
{ echo 'import AppleShims'; sed -n '/^struct SplitMix/,$p' "$GAME/Sources/GalaxianApp/Art.swift" | sed 's/Double(1 << 53)/9007199254740992.0/'; } > "$OUT/GalaxianApp/SplitMix.swift"
if grep -rnE '<< *(3[2-9]|[45][0-9]|6[0-3])' "$OUT"; then echo "A shift above needs more than 32 bits" >&2; exit 1; fi

# The Mac tool that draws the artwork once and saves it for the web.
cp "$GAME/Sources/GalaxianApp/Atlas.swift" "$GAME/Sources/GalaxianApp/Art.swift" Exporter/Sources/Exporter/
