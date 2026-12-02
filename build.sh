#!/bin/zsh
# Baut WattMeter.app nach build/. Mit --install wird sie in den Programme-Ordner kopiert und gestartet.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/WattMeter.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/AppIcon.iconset

# App-Symbol
swiftc -O Tools/MakeIcon.swift -o build/makeicon
./build/makeicon build/icon-1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon-1024.png --out "build/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) build/icon-1024.png --out "build/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

# Übersetzungen
cp -R Resources/*.lproj "$APP/Contents/Resources/"

# Programm
swiftc -O -parse-as-library -target arm64-apple-macos14 Sources/*.swift -o "$APP/Contents/MacOS/WattMeter"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>WattMeter</string>
  <key>CFBundleDisplayName</key><string>WattMeter</string>
  <key>CFBundleIdentifier</key><string>io.github.loublitz911.wattmeter</string>
  <key>CFBundleExecutable</key><string>WattMeter</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key>
  <array><string>en</string><string>de</string><string>es</string><string>fr</string><string>it</string><string>pt</string><string>zh-Hans</string><string>ja</string><string>ko</string></array>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict></plist>
PLIST

codesign --force --sign - "$APP"
echo "Gebaut: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x WattMeter 2>/dev/null && sleep 1 || true
  rm -rf /Applications/WattMeter.app
  ditto "$APP" /Applications/WattMeter.app
  open /Applications/WattMeter.app
  echo "Installiert: /Applications/WattMeter.app"
fi
