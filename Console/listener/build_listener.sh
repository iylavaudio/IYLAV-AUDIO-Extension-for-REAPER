#!/bin/sh
# Console Listener fordítása (a Console_Install.lua futtatja). Xcode Command Line Tools kell hozzá:
#   xcode-select --install
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/../ConsoleListener.app"
# "signed": only looks for the ready-built, Apple-signed app of the package (READY | BUILD_OK | NO_SIGNED), builds nothing
. "$HERE/../signed_lib.sh"
SA="$SG/ConsoleListener.app"; SB="Contents/MacOS/ConsoleListener"
if signed_ok listener "$HERE/ConsoleListener.swift" "$SA" "$SA/$SB"; then
  if cmp -s "$SA/$SB" "$APP/$SB"; then echo "READY"; exit 0; fi
  rm -rf "$APP.new"; cp -Rp "$SA" "$APP.new"; chmod 755 "$APP.new/$SB"
  xattr -dr com.apple.quarantine "$APP.new" 2>/dev/null || true
  rm -rf "$APP"; mv "$APP.new" "$APP"; echo "BUILD_OK"; exit 0      # a new file, never written over: macOS remembers the old signature
fi
if [ "$1" = "signed" ]; then echo "NO_SIGNED"; exit 0; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "NO_SWIFTC"
  exit 2
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$HERE/Info.plist" "$APP/Contents/Info.plist"
xcrun swiftc -O -target "$(uname -m)-apple-macos14.2" -o "$APP/Contents/MacOS/ConsoleListener" \
  "$HERE/ConsoleListener.swift" -framework CoreAudio -framework AudioToolbox -framework Accelerate 2>&1
codesign --force --sign - "$APP" 2>&1 || true
echo "BUILD_OK"
