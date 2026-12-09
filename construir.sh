#!/bin/zsh
# Build Turnos (universal: Apple Silicon + Intel), sign it locally, install it in ~/Applications
# and the turnos-code command in ~/.local/bin, then open it.
# (PT) Compila, assina localmente, instala em ~/Applications e o comando em ~/.local/bin.
set -euo pipefail
cd "$(dirname "$0")"
APP="saida/Turnos.app"
rm -rf saida
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -target $ARCH-apple-macosx14.0 \
    -framework AppKit -framework SwiftUI -framework Carbon -framework ServiceManagement -framework ApplicationServices \
    -o "saida/Turnos-$ARCH" Turnos.swift
done
lipo -create saida/Turnos-arm64 saida/Turnos-x86_64 -output "$APP/Contents/MacOS/Turnos"
rm saida/Turnos-arm64 saida/Turnos-x86_64
cp Info.plist "$APP/Contents/Info.plist"
# Ícone próprio (desenhado em código por icone.swift)
TMP=$(mktemp -d)
swift icone.swift "$TMP" >/dev/null
iconutil -c icns "$TMP/Turnos.iconset" -o "$APP/Contents/Resources/Turnos.icns"
cp "$TMP/barra.png" "$TMP/barra@2x.png" "$APP/Contents/Resources/"
rm -rf "$TMP"
codesign --force --sign - "$APP"
mkdir -p "$HOME/.local/bin"
install -m 755 turnos-code "$HOME/.local/bin/turnos-code"
pkill -x Turnos 2>/dev/null || true
sleep 0.5
rm -rf "$HOME/Applications/Turnos.app"
cp -R "$APP" "$HOME/Applications/Turnos.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$HOME/Applications/Turnos.app"
open "$HOME/Applications/Turnos.app"
echo "Installed: ~/Applications/Turnos.app and ~/.local/bin/turnos-code"
