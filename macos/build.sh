#!/bin/zsh
# Compila o app e gera "build/Agenda do Mestrado.app".  Uso: ./macos/build.sh
set -euo pipefail
ROOT="${0:A:h:h}"
APP="$ROOT/build/Agenda do Mestrado.app"
TMP="$ROOT/build/tmp"

rm -rf "$APP" "$TMP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$TMP"

echo "→ Compilando…"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  "$ROOT/macos/main.swift" -o "$APP/Contents/MacOS/Agenda"

echo "→ Gerando ícone…"
swift "$ROOT/macos/make_icon.swift" "$TMP/icon.png"
ICONSET="$TMP/AppIcon.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cp "$ROOT/macos/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/index.html" "$APP/Contents/Resources/index.html"

echo "→ Assinando (ad-hoc)…"
codesign --force --deep -s - "$APP"
rm -rf "$TMP"
echo "✓ Pronto: $APP"
