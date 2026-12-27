#!/bin/bash
# Installs the latest ConnectAndroidMac in /Applications:
#   curl -fsSL https://raw.githubusercontent.com/gonzaroman/ConnectAndroidMac/main/install.sh | bash
# It downloads the release from GitHub, checks its SHA-256, and copies the app. Nothing else, and no password.
set -euo pipefail

main() {
  local name=ConnectAndroidMac
  local base="${CONNECTANDROIDMAC_URL:-https://github.com/gonzaroman/$name/releases/latest/download}"
  local dest="${INSTALL_DIR:-/Applications}"
  [[ "$(uname -s)" == Darwin ]] || { echo "ConnectAndroidMac is for macOS only." >&2; exit 1; }
  [[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ]] || { echo "macOS 14 Sonoma or later is needed." >&2; exit 1; }
  if [[ ! -w "$dest" ]]; then dest="$HOME/Applications"; mkdir -p "$dest"; fi

  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  echo "→ Downloading ${name}…"
  curl -fsSL "$base/$name.zip" -o "$tmp/$name.zip"
  curl -fsSL "$base/SHA256SUMS" -o "$tmp/SHA256SUMS"
  (cd "$tmp" && grep " $name.zip\$" SHA256SUMS | shasum -a 256 -c - >/dev/null) || { echo "The download is damaged. Try again." >&2; exit 1; }
  ditto -x -k "$tmp/$name.zip" "$tmp/app"
  codesign --verify --strict "$tmp/app/$name.app"

  if pgrep -x "$name" >/dev/null; then
    echo "→ Closing the version that is open…"
    osascript -e 'tell application id "com.gonzalo.connectandroidmac" to quit' >/dev/null 2>&1 || true
    for _ in $(seq 100); do pgrep -x "$name" >/dev/null || break; sleep 0.1; done
    if pgrep -x "$name" >/dev/null; then echo "ConnectAndroidMac is still busy. Quit it and run this again." >&2; exit 1; fi
  fi
  rm -rf "${dest:?}/$name.app"
  ditto "$tmp/app/$name.app" "$dest/$name.app"
  echo "✓ Installed in $dest. Connect your Android with a cable."
  [[ -n "${NO_OPEN:-}" ]] || open "$dest/$name.app"
}
main
