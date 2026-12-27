#!/bin/bash
# Builds build/ConnectAndroidMac.app.
#   scripts/build-app.sh              for this Mac only (fast)
#   scripts/build-app.sh --universal  Apple silicon and Intel
#   … --install                       also copies it to /Applications and opens it
# SIGN_IDENTITY="Developer ID Application: …" signs with a certificate; without it the signature is ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
# SwiftUI's macros (@State…) ship with Xcode, not with the Command Line Tools.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

NAME=ConnectAndroidMac
APP="build/$NAME.app"
ARCHS=("$(uname -m)")
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --universal) ARCHS=(arm64 x86_64) ;;
    --install) INSTALL=1 ;;
    *) echo "Unknown option $arg" >&2; exit 2 ;;
  esac
done

python3 scripts/check-strings.py

PIDS=()
for arch in "${ARCHS[@]}"; do # each one in its own folder, so they can build at the same time
  swift build -c release --product "$NAME" --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch" -Xswiftc -gnone > ".build-$arch.log" 2>&1 &
  PIDS+=($!)
done
FAILED=0
for pid in "${PIDS[@]}"; do wait "$pid" || FAILED=1; done
if [[ $FAILED == 1 ]]; then grep -hE 'error' .build-*.log >&2 || tail -n 20 .build-*.log >&2; rm -f .build-*.log; exit 1; fi
rm -f .build-*.log

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BINS=()
for arch in "${ARCHS[@]}"; do BINS+=(".build/$arch/release/$NAME"); done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/$NAME"
strip -Sx "$APP/Contents/MacOS/$NAME" 2>/dev/null
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/AppIcon.icns Resources/*.lproj "$APP/Contents/Resources/"

IDENTITY="${SIGN_IDENTITY:--}"
OPTIONS=(--force --options runtime --sign "$IDENTITY")
[[ "$IDENTITY" == "-" ]] || OPTIONS+=(--timestamp)
codesign "${OPTIONS[@]}" "$APP"
codesign --verify --strict "$APP"
echo "✓ $APP ($(lipo -archs "$APP/Contents/MacOS/$NAME"))"

if [[ $INSTALL == 1 ]]; then
  if pgrep -x "$NAME" >/dev/null; then
    osascript -e "tell application id \"com.gonzalo.connectandroidmac\" to quit" || true
    for _ in {1..50}; do pgrep -x "$NAME" >/dev/null || break; sleep 0.1; done
  fi
  rm -rf "/Applications/$NAME.app"
  ditto "$APP" "/Applications/$NAME.app"
  open "/Applications/$NAME.app"
  echo "✓ /Applications/$NAME.app"
fi
