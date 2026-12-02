#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Dockman.app"
DMG="build/Dockman.dmg"
STAGE="build/dmg"

rm -rf "$APP" "$STAGE" "$DMG"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build

swift scripts/make-icon.swift build/icon-1024.png
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
sips -z 16 16 build/icon-1024.png --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32 build/icon-1024.png --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32 build/icon-1024.png --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64 build/icon-1024.png --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128 build/icon-1024.png --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256 build/icon-1024.png --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256 build/icon-1024.png --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512 build/icon-1024.png --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512 build/icon-1024.png --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 build/icon-1024.png --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

swiftc -O -parse-as-library \
  -target arm64-apple-macosx13.0 \
  -framework AppKit \
  -framework SwiftUI \
  -framework ServiceManagement \
  -framework CoreWLAN \
  -framework CoreLocation \
  -framework Network \
  -o "$APP/Contents/MacOS/Dockman" \
  Sources/Dockman/*.swift

cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null

mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/Dockman.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Dockman" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

echo "已生成 $DMG"
echo "打开磁盘映像，把 Dockman 拖进「应用程序」。启动台里就能看到它。"
