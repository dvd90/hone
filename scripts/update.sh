#!/bin/bash
# Installs or updates Hone to the latest GitHub release, then relaunches it:
#   bash <(curl -fsSL https://raw.githubusercontent.com/dvd90/hone/main/scripts/update.sh)
# Settings, API keys and history live outside the app, so they carry over. curl adds no quarantine
# flag, so the app opens without the Gatekeeper step. HONE_DMG_URL overrides the download (for testing).
set -euo pipefail

URL="${HONE_DMG_URL:-https://github.com/dvd90/hone/releases/latest/download/Hone.dmg}"
APP=/Applications/Hone.app
TMP=$(mktemp -d)
trap 'hdiutil detach -quiet "$TMP/mnt" 2>/dev/null || true; rm -rf "$TMP"' EXIT
version() { /usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$1/Contents/Info.plist" 2>/dev/null || echo none; }

echo "Downloading the latest Hone…"
curl -fsSL -o "$TMP/Hone.dmg" "$URL"
hdiutil attach -nobrowse -quiet -mountpoint "$TMP/mnt" "$TMP/Hone.dmg"
NEW=$(version "$TMP/mnt/Hone.app")
OLD=$(version "$APP")
if [ "$NEW" = "$OLD" ]; then echo "Hone $OLD is already the latest version."; exit 0; fi

# Copy first, then swap, so a failed copy never leaves you without Hone.
ditto "$TMP/mnt/Hone.app" "$APP.new"
if pgrep -xq PromptForge; then
  osascript -e 'tell application id "com.dvd90.PromptForge" to quit'
  for _ in $(seq 20); do pgrep -xq PromptForge || break; sleep 0.5; done
fi
rm -rf "$APP"
mv "$APP.new" "$APP"
open "$APP"
echo "Updated Hone $OLD → $NEW."
echo "If Replace stops pasting, turn Hone off and on again in System Settings → Privacy & Security → Accessibility."
