#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
DESTINATION="${1:-$PWD/../ROOVIE.app}"
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
mkdir -p "$DESTINATION/Contents/MacOS" "$DESTINATION/Contents/Resources" .build/icon.iconset
cp "$BIN_DIR/ROOVIE" "$DESTINATION/Contents/MacOS/ROOVIE"
cp -R "$BIN_DIR/ROOVIE_Kadr.bundle" "$DESTINATION/Contents/Resources/"
cp -R "$BIN_DIR/ROOVIE_FilmCore.bundle" "$DESTINATION/Contents/Resources/"
swift scripts/make-icon.swift .build/icon-1024.png
for PIXELS in 16 32 128 256 512; do
    sips -z "$PIXELS" "$PIXELS" .build/icon-1024.png --out ".build/icon.iconset/icon_${PIXELS}x${PIXELS}.png" >/dev/null
    RETINA=$((PIXELS * 2))
    sips -z "$RETINA" "$RETINA" .build/icon-1024.png --out ".build/icon.iconset/icon_${PIXELS}x${PIXELS}@2x.png" >/dev/null
done
iconutil -c icns .build/icon.iconset -o "$DESTINATION/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$DESTINATION/Contents/Info.plist"
codesign --force --deep --sign - "$DESTINATION"
echo "Готово: $DESTINATION"
