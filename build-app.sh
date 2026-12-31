#!/bin/zsh
# Assemble Tray.app à partir des modules des sept outils, signée en local (certificat « Tray local », sinon ad hoc).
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
<key>NSAppleEventsUsageDescription</key><string>Palette demande au Finder de mettre à la corbeille les fichiers protégés d'une app désinstallée.</string>
<key>LSMinimumSystemVersion</key><string>14.4</string>
</dict></plist>
PLIST

# Avec le certificat « Tray local » (Tools/make-certificate.sh), les autorisations suivent ce certificat :
# elles survivent aux recompilations, et un programme qui prend le même identifiant ne les reprend pas. Sans lui, la
# signature ad hoc ne fixe que l'identifiant.
CERT="$(security find-certificate -c "Tray local" -Z 2>/dev/null | awk '/SHA-1/ {print $NF}')"
if [[ -n "$CERT" ]]; then
  codesign --force --sign "$CERT" --identifier local.tray \
    -r="designated => identifier \"local.tray\" and certificate leaf = H\"$CERT\"" "$APP"
else
  codesign --force --sign - --identifier local.tray -r='designated => identifier "local.tray"' "$APP"
fi
echo "$APP prête"

if [[ "$1" == "--install" ]]; then
  pkill -x Tray && sleep 1 || true
  rm -rf /Applications/Tray.app
  cp -R "$APP" /Applications/
  open /Applications/Tray.app
  echo "Installée dans /Applications et lancée"
fi
