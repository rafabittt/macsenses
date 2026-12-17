#!/bin/bash
# Compila o MacSenses e monta MacSenses.app nesta pasta.
#   ./build.sh            → build local, assinatura ad-hoc (para desenvolver e usar)
#   ./build.sh --run      → compila e abre
#   ./build.sh --release  → assinatura Developer ID com Hardened Runtime e atualização
#                           automática ligada (usado pelo scripts/release.sh)
# Só Apple Silicon: o acelerômetro que o MacSenses lê não existe em Mac Intel.
set -euo pipefail
cd "$(dirname "$0")"
source version.env

RELEASE=0
[[ "${1:-}" == "--release" ]] && RELEASE=1
IDENTITY="Developer ID Application: Rafael Bittencourt (2V59R8969W)"

swift build -c release --arch arm64 >/dev/null
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

APP="MacSenses.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/MacSenses" "$APP/Contents/MacOS/MacSenses"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Sparkle (atualização automática) vai junto, em Contents/Frameworks.
ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

# Só a versão publicada procura atualização: o build local não tem a lista de versões.
SPARKLE_KEYS=""
if [[ $RELEASE == 1 ]]; then
  SPARKLE_KEYS="
  <key>SUFeedURL</key><string>https://raw.githubusercontent.com/rafabittt/macsenses/main/appcast.xml</string>
  <key>SUPublicEDKey</key><string>NflgF7VNoNBnvw7rPgAZHFKjIpDc9lGa1Z9uuZGtP0w=</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>
  <key>SUAllowsPackageUpdates</key><false/>"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>MacSenses</string>
  <key>CFBundleDisplayName</key><string>MacSenses</string>
  <key>CFBundleIdentifier</key><string>br.macsenses.app</string>
  <key>CFBundleExecutable</key><string>MacSenses</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSArchitecturePriority</key><array><string>arm64</string></array>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Marcai Tecnologia Ltda.</string>${SPARKLE_KEYS}
</dict>
</plist>
PLIST

if [[ $RELEASE == 1 ]]; then
  # Developer ID + Hardened Runtime, de dentro para fora (as peças do Sparkle primeiro).
  SP="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  sign() { codesign --force --sign "$IDENTITY" --options runtime --timestamp "$@"; }
  sign "$SP/XPCServices/Installer.xpc"
  sign --preserve-metadata=entitlements "$SP/XPCServices/Downloader.xpc"
  sign "$SP/Autoupdate"
  sign "$SP/Updater.app"
  sign "$APP/Contents/Frameworks/Sparkle.framework"
  sign "$APP"
else
  # Assinatura ad-hoc com requisito fixo pelo identificador: recompilar não derruba as permissões.
  codesign --force --sign - "$APP/Contents/Frameworks/Sparkle.framework" >/dev/null
  codesign --force --sign - -r="designated => identifier \"br.macsenses.app\"" "$APP" >/dev/null
fi
echo "Pronto: $(pwd)/$APP ($VERSION, build $BUILD)"
[[ "${1:-}" == "--run" ]] && open "$APP"
exit 0
