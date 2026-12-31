#!/bin/bash
# Maakt Rec-licht.app en de DMG. Verwacht de plugin in plugin-uit/ en de app van hulp/bouw_app.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSIE="$(cat VERSIE)"; BOUW="${1:-1}"; APP="uit/Rec-licht.app"; R="$APP/Contents/Resources"
rm -rf uit && mkdir -p "$APP/Contents/MacOS" "$R"
cp app/.build/samen/RecLicht "$APP/Contents/MacOS/Rec-licht"
for p in Rec-licht.vst3 Rec-licht.component; do ditto "plugin-uit/$p" "$R/$p"; done
mkdir "$R/RecLicht" && cp ableton/RecLicht/*.py "$R/RecLicht/"
cp hulp/icoon.icns "$R/"
cp LICENSE "$R/LICENSE.txt"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Rec-licht</string>
<key>CFBundleDisplayName</key><string>Rec-licht</string>
<key>CFBundleIdentifier</key><string>me.natrix.reclicht</string>
<key>CFBundleExecutable</key><string>Rec-licht</string>
<key>CFBundleIconFile</key><string>icoon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSIE</string>
<key>CFBundleVersion</key><string>$BOUW</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>nl</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>© 2026 natrixmusic, AGPL-3.0</string>
<key>NSLocalNetworkUsageDescription</key><string>Rec-licht controls your lights at home, so they turn red while you are recording.</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>Rec-licht finds your lights on your network and does not need Bluetooth. You can choose Don’t Allow.</string>
<key>NSBonjourServices</key><array><string>_hue._tcp</string><string>_matter._tcp</string><string>_matterc._udp</string><string>_matterd._udp</string></array>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
</dict></plist>
P
mkdir "$R/en.lproj" "$R/nl.lproj"
echo '"NSLocalNetworkUsageDescription" = "Rec-licht controls your lights at home, so they turn red while you are recording.";
"NSBluetoothAlwaysUsageDescription" = "Rec-licht finds your lights on your network and does not need Bluetooth. You can choose Don’t Allow.";' > "$R/en.lproj/InfoPlist.strings"
echo '"NSLocalNetworkUsageDescription" = "Rec-licht bedient je lampen thuis, zodat ze rood worden zolang je opneemt.";
"NSBluetoothAlwaysUsageDescription" = "Rec-licht vindt je lampen op je netwerk en heeft geen Bluetooth nodig. Je mag kiezen voor Sta niet toe.";' > "$R/nl.lproj/InfoPlist.strings"
plutil -lint "$APP/Contents/Info.plist" "$R"/*.lproj/InfoPlist.strings
xattr -cr "$APP"
for p in Rec-licht.vst3 Rec-licht.component; do codesign --force --sign - --timestamp=none "$R/$p"; done
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
lipo -archs "$APP/Contents/MacOS/Rec-licht"
ditto "$R/Rec-licht.vst3" uit/Rec-licht.vst3
mkdir uit/zip && for p in Rec-licht.vst3 Rec-licht.component; do ditto "$R/$p" "uit/zip/$p"; done && cp LICENSE uit/zip/LICENSE.txt
(cd uit/zip && ditto -c -k . ../Rec-licht-plugins.zip) && rm -r uit/zip
dmgbuild -s hulp/dmg.py "Rec-licht" "uit/Rec-licht.dmg"
hdiutil verify "uit/Rec-licht.dmg" | tail -1
ls -la uit
