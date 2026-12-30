#!/bin/zsh
# Assemble Tray.app à partir des modules des six outils, signée en local (ad hoc).
# --install la copie dans /Applications et la relance.
set -e
cd -- "${0:A:h}"
APP="build/Tray.app"
CONTENTS="$APP/Contents"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
swift build -c release --product Tray
cp .build/release/Tray "$CONTENTS/MacOS/Tray"
# Les icônes et les emojis de Palette.
cp -R .build/release/palette_PaletteKit.bundle "$CONTENTS/Resources/"
rm -rf build/AppIcon.iconset
swift Tools/make-icon.swift build/AppIcon.iconset
iconutil -c icns -o "$CONTENTS/Resources/AppIcon.icns" build/AppIcon.iconset

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Tray</string>
<key>CFBundleDisplayName</key><string>Tray</string>
<key>CFBundleIdentifier</key><string>local.tray</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>Tray</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSUIElement</key><true/>
<key>NSCameraUsageDescription</key><string>Mirror affiche l'image de la caméra, et Posture regarde ta position quelques secondes par minute quand la surveillance est active. Aucune image n'est gardée.</string>
<key>NSMotionUsageDescription</key><string>Posture lit l'inclinaison de ta tête avec les AirPods, si tu choisis ce mode. Rien n'est gardé.</string>
<key>LSMinimumSystemVersion</key><string>14.4</string>
</dict></plist>
PLIST

# Exigence fixée sur l'identifiant : les accès caméra et Accessibilité survivent aux recompilations.
codesign --force --sign - --identifier local.tray -r='designated => identifier "local.tray"' "$APP"
echo "$APP prête"

if [[ "$1" == "--install" ]]; then
  pkill -x Tray && sleep 1 || true
  rm -rf /Applications/Tray.app
  cp -R "$APP" /Applications/
  open /Applications/Tray.app
  echo "Installée dans /Applications et lancée"
fi
