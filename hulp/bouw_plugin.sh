#!/bin/bash
# Bouwt de VST3 voor Apple silicon en Intel, test hem en laat pluginval ernaar kijken. Resultaat in plugin-uit/
set -euo pipefail
cd "$(dirname "$0")/.."
cmake -S plugin -B plugin-bouw -G Xcode -DCMAKE_BUILD_TYPE=Release > cmake.txt 2>&1 || { tail -40 cmake.txt; exit 1; }
cmake --build plugin-bouw --config Release --target RecLicht_VST3 RecLichtTest -- -quiet > bouw.txt 2>&1 || { grep -nE "error:|FAILED" bouw.txt | head -40; tail -20 bouw.txt; exit 1; }
mkdir -p plugin-uit && ditto "$(find plugin-bouw -name 'Rec-licht.vst3' -type d | head -1)" plugin-uit/Rec-licht.vst3
codesign --force --sign - --timestamp=none plugin-uit/Rec-licht.vst3
lipo -archs plugin-uit/Rec-licht.vst3/Contents/MacOS/Rec-licht
"$(find plugin-bouw -name RecLichtTest -type f -perm +111 | head -1)" plugin-uit/foto
curl -sSL -o pv.zip https://github.com/Tracktion/pluginval/releases/download/v1.0.3/pluginval_macOS.zip && unzip -qo pv.zip
pluginval.app/Contents/MacOS/pluginval --strictness-level 10 --validate-in-process --validate "$PWD/plugin-uit/Rec-licht.vst3" > pluginval.txt 2>&1 || { tail -40 pluginval.txt; exit 1; }
tail -3 pluginval.txt; if grep -n 'killing thread' pluginval.txt; then exit 1; fi
