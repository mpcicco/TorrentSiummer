#!/bin/bash
# Compila Scova per Mac Apple Silicon e Intel in dist/Scova.app e dist/Scova.zip.
# ./build.sh --installa la mette anche al posto della versione installata.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-1.0.0}"
swift build -c release --product Scova --arch arm64 --arch x86_64
BIN="$(swift build -c release --product Scova --arch arm64 --arch x86_64 --show-bin-path)/Scova"
APP=dist/Scova.app
rm -rf dist
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Scova"
strip -Sx "$APP/Contents/MacOS/Scova"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>it.scova.app</string>
<key>CFBundleName</key><string>Scova</string>
<key>CFBundleExecutable</key><string>Scova</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" dist/Scova.zip
echo "Pronta: $APP"
if [ "${1:-}" = "--installa" ]; then SCOVA_ZIP="$PWD/dist/Scova.zip" ./install.sh; fi
