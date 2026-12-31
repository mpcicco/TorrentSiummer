#!/bin/bash
# Compila TorrentSiummer per Mac Apple Silicon e Intel in dist/TorrentSiummer.app e dist/TorrentSiummer.zip.
# ./build.sh --installa la mette anche al posto della versione installata.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-1.8.0}"
swift build -c release --product TorrentSiummer --arch arm64 --arch x86_64
BIN="$(swift build -c release --product TorrentSiummer --arch arm64 --arch x86_64 --show-bin-path)/TorrentSiummer"
APP=dist/TorrentSiummer.app
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp "$BIN" "$APP/Contents/MacOS/TorrentSiummer"
strip -Sx "$APP/Contents/MacOS/TorrentSiummer"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>it.torrentsiummer.app</string>
<key>CFBundleName</key><string>TorrentSiummer</string>
<key>CFBundleExecutable</key><string>TorrentSiummer</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Serve per svuotare il Cestino quando elimini film e serie e lo chiedi tu.</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
P
codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" dist/TorrentSiummer.zip
echo "Pronta: $APP"
if [ "${1:-}" = "--installa" ]; then SIUMMER_ZIP="$PWD/dist/TorrentSiummer.zip" ./install.sh; fi
