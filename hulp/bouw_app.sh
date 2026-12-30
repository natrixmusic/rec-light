#!/bin/bash
# Bouwt de app voor Apple silicon en voor Intel, en maakt er één bestand van: app/.build/samen/RecLicht
set -euo pipefail
cd "$(dirname "$0")/../app"
for a in arm64 x86_64; do swift build -c release --arch "$a"; done
mkdir -p .build/samen
lipo -create -output .build/samen/RecLicht .build/arm64-apple-macosx/release/RecLicht .build/x86_64-apple-macosx/release/RecLicht
lipo -archs .build/samen/RecLicht
