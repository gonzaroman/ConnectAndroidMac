#!/bin/bash
# Leaves in releases/ what goes in a GitHub release: the .dmg, the .zip that install.sh downloads and their checksums.
# With SIGN_IDENTITY and NOTARY_PROFILE (xcrun notarytool store-credentials) it is also notarized. It publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=ConnectAndroidMac
APP="build/$NAME.app"
scripts/build-app.sh --universal
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
OUT="releases/$VERSION"
rm -rf "$OUT"; mkdir -p "$OUT"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  ditto -c -k --keepParent "$APP" build/notary.zip
  xcrun notarytool submit build/notary.zip --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm build/notary.zip
fi

ditto -c -k --keepParent "$APP" "$OUT/$NAME.zip" # ditto keeps the signature intact
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$NAME.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -format UDZO "$OUT/$NAME.dmg"
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  codesign --sign "$SIGN_IDENTITY" --timestamp "$OUT/$NAME.dmg"
  xcrun notarytool submit "$OUT/$NAME.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$OUT/$NAME.dmg"
fi
(cd "$OUT" && shasum -a 256 "$NAME.zip" "$NAME.dmg" > SHA256SUMS)
cat "$OUT/SHA256SUMS"
echo "✓ $OUT"
