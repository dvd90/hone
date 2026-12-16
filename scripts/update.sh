#!/bin/bash
# Installs or updates Hone to the latest GitHub release, then relaunches it:
#   bash <(curl -fsSL https://raw.githubusercontent.com/dvd90/hone/main/scripts/update.sh)
# Settings, API keys and history live outside the app, so they carry over. curl adds no quarantine
# flag, so the app opens without the Gatekeeper step. HONE_DMG_URL overrides the download (for testing).
# Hone's own Update button runs the copy bundled in the app, with HONE_APP_PID set to its process.
set -euo pipefail

URL="${HONE_DMG_URL:-https://github.com/dvd90/hone/releases/latest/download/Hone.dmg}"
APP=/Applications/Hone.app
TMP=$(mktemp -d)
trap 'hdiutil detach -quiet "$TMP/mnt" 2>/dev/null || true; rm -rf "$TMP" "$APP.new"' EXIT
version() { /usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$1/Contents/Info.plist" 2>/dev/null || echo none; }

echo "Downloading the latest Hone…"
curl -fsSL -o "$TMP/Hone.dmg" "$URL"
hdiutil attach -nobrowse -quiet -mountpoint "$TMP/mnt" "$TMP/Hone.dmg"
NEW=$(version "$TMP/mnt/Hone.app")
OLD=$(version "$APP")
if [ "$NEW" = "$OLD" ]; then echo "Hone $OLD is already the latest version."; exit 0; fi

# Copy, then swap, then quit the running copy: a failure at any step leaves the old Hone in place.
ditto "$TMP/mnt/Hone.app" "$APP.new"
rm -rf "$APP.old"
[ -e "$APP" ] && mv "$APP" "$APP.old"
if ! mv "$APP.new" "$APP"; then
  [ -e "$APP.old" ] && mv "$APP.old" "$APP"
  echo "Couldn't replace $APP." >&2
  exit 1
fi
rm -rf "$APP.old" || true
# Run by Hone itself: pgrep can't see it (macOS pgrep skips the caller's ancestors), so use the PID.
if [ -n "${HONE_APP_PID:-}" ]; then
  kill "$HONE_APP_PID" 2>/dev/null || true
  for _ in $(seq 20); do kill -0 "$HONE_APP_PID" 2>/dev/null || break; sleep 0.5; done
elif pgrep -xq PromptForge; then
  osascript -e 'tell application id "com.dvd90.PromptForge" to quit' || true
  for _ in $(seq 20); do pgrep -xq PromptForge || break; sleep 0.5; done
fi
open "$APP"
echo "Updated Hone $OLD → $NEW."
echo "If Replace stops pasting, turn Hone off and on again in System Settings → Privacy & Security → Accessibility."
