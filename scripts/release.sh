#!/bin/zsh
# Versão para distribuir fora da App Store:
#   testes → MacSenses.app (Developer ID, Hardened Runtime) → DMG → notarização → staple
#   → conferências → lista de atualizações do Sparkle (appcast.xml).
#
# Pré-requisitos (uma vez):
#   1. O certificado "Developer ID Application: Rafael Bittencourt (2V59R8969W)" no Keychain.
#   2. Credenciais de notarização no Keychain com um nome de perfil (padrão legroom-notary):
#        xcrun notarytool store-credentials legroom-notary \
#          --apple-id SEU_APPLE_ID --team-id 2V59R8969W --password SENHA_DE_APP
#   3. A chave EdDSA do Sparkle no Keychain (conta "legroom", criada com o generate_keys do
#      Sparkle). A metade pública é SUPublicEDKey no build.sh. O script nunca lê a chave:
#      o sign_update do Sparkle usa ela direto do Keychain.
#
# Uso: scripts/release.sh               → dist/<versão>/MacSenses.dmg notarizado + item no appcast.xml
#      scripts/release.sh --no-notary   → só app + DMG (para testar o caminho)
#
# Publicar = release v<versão> no GitHub com dist/<versão>/MacSenses.dmg, depois commit e
# push do appcast.xml. O link https://github.com/rafabittt/macsenses/releases/latest/download/MacSenses.dmg
# sempre aponta para a versão mais nova, porque o nome do arquivo não muda.
set -euo pipefail
cd "$(dirname "$0")/.."
IDENTITY="Developer ID Application: Rafael Bittencourt (2V59R8969W)"
PROFILE=${NOTARY_PROFILE:-legroom-notary}
NOTARIZE=1
[[ "${1:-}" == "--no-notary" ]] && NOTARIZE=0

if ! grep -qF "$IDENTITY" <<<"$(security find-identity -v -p codesigning)"; then
  echo "✗ Falta o certificado '$IDENTITY' no Keychain." >&2
  exit 1
fi
source version.env
DIST=dist/$VERSION
STAGE=$DIST/stage.noindex
DMG=$DIST/MacSenses.dmg
mkdir -p "$DIST"
rm -rf "$STAGE" "$DMG"

echo "▸ testes"
swift test 2>&1 | grep -E "Executed [0-9]+ tests" | tail -1
echo "▸ app $VERSION ($BUILD), Developer ID"
./build.sh --release
APP=MacSenses.app

echo "▸ conferindo o app"
SHORT=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
BUNDLE_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")
[[ $SHORT == "$VERSION" && $BUNDLE_BUILD == "$BUILD" ]] || { echo "✗ o app diz $SHORT ($BUNDLE_BUILD), esperado $VERSION ($BUILD)" >&2; exit 1; }
codesign --verify --deep --strict --verbose=2 "$APP"
SIGNATURE=$(codesign -dvv "$APP" 2>&1)
grep -E "^(Authority=Developer ID Application|TeamIdentifier|Timestamp)" <<<"$SIGNATURE"
grep -q "flags=.*runtime" <<<"$SIGNATURE" || { echo "✗ falta o Hardened Runtime" >&2; exit 1; }
codesign -dvv "$APP/Contents/Frameworks/Sparkle.framework" 2>&1 | grep -E "^Authority=Developer ID Application"

echo "▸ DMG"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/MacSenses.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "MacSenses" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
codesign --sign "$IDENTITY" --timestamp "$DMG"
hdiutil verify "$DMG" >/dev/null
rm -rf "$STAGE"

if [[ $NOTARIZE == 1 ]]; then
  echo "▸ notarização (pode levar alguns minutos)"
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
  echo "▸ staple"
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  echo "▸ Gatekeeper"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
  echo "▸ appcast (lista de atualizações do Sparkle)"
  NOTES=$DIST/notes.html
  if [[ -f $NOTES ]]; then scripts/appcast.py "$DMG" "$VERSION" "$BUILD" --notes "$NOTES"
  else scripts/appcast.py "$DMG" "$VERSION" "$BUILD"; fi
fi

# O app de volta ao build local (ad-hoc), para quem desenvolve nesta pasta.
./build.sh >/dev/null
echo "  tamanho $(stat -f %z "$DMG") bytes, sha256 $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
echo "✓ $DMG"
if [[ $NOTARIZE == 1 ]]; then
  echo "  para publicar: gh release create v$VERSION $DMG, depois commit e push do appcast.xml"
fi
