#!/bin/bash
# Bouwt de VST3 en de Audio Unit voor Apple silicon en Intel, test ze en laat pluginval en auval ernaar kijken. Resultaat in plugin-uit/
set -euo pipefail
cd "$(dirname "$0")/.."
cmake -S plugin -B plugin-bouw -G Xcode -DCMAKE_BUILD_TYPE=Release > cmake.txt 2>&1 || { tail -40 cmake.txt; exit 1; }
cmake --build plugin-bouw --config Release --target RecLicht_VST3 RecLicht_AU RecLichtTest -- -quiet > bouw.txt 2>&1 || { grep -nE "error:|FAILED" bouw.txt | head -40; tail -20 bouw.txt; exit 1; }
grep "JUCE:" cmake.txt # het stukje uit juce-au.cmake
mkdir -p plugin-uit
for p in Rec-licht.vst3 Rec-licht.component; do
  ditto "$(find plugin-bouw -name "$p" -type d | head -1)" "plugin-uit/$p"
  codesign --force --sign - --timestamp=none "plugin-uit/$p"
  lipo -archs "plugin-uit/$p/Contents/MacOS/Rec-licht"
done
"$(find plugin-bouw -name RecLichtTest -type f -perm +111 | head -1)" plugin-uit/foto
curl -sSL -o pv.zip https://github.com/Tracktion/pluginval/releases/download/v1.0.3/pluginval_macOS.zip && unzip -qo pv.zip
pluginval.app/Contents/MacOS/pluginval --strictness-level 10 --validate-in-process --validate "$PWD/plugin-uit/Rec-licht.vst3" > pluginval.txt 2>&1 || { tail -40 pluginval.txt; exit 1; }
tail -3 pluginval.txt; if grep -n 'killing thread' pluginval.txt; then exit 1; fi
C="$HOME/Library/Audio/Plug-Ins/Components"; mkdir -p "$C" && ditto plugin-uit/Rec-licht.component "$C/Rec-licht.component"
killall -9 AudioComponentRegistrar 2>/dev/null || true; sleep 3 # anders ziet macOS hem nog niet
auval -v aufx Rlcm Ntrx > auval.txt 2>&1 || { tail -40 auval.txt; exit 1; }
tail -3 auval.txt; rm -r "$C/Rec-licht.component"
