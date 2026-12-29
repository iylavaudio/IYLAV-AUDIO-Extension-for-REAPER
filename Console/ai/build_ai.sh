#!/bin/sh
# Builds the IYLAV AI helper (ai/bin/flow_ai) on this Mac with the Xcode Command Line Tools.
# Prints: built | up-to-date | no-compiler | error   (details: ~/Reaper/Console/ai_build_error.txt)
D="$(cd "$(dirname "$0")" && pwd)"
SRC="$D/FlowAI.swift"; OUT="$D/bin/flow_ai"; STAMP="$D/bin/.src_sha"
mkdir -p "$D/bin" "$HOME/Reaper/Console"
SHA=$(shasum "$SRC" | cut -d' ' -f1)
. "$D/../signed_lib.sh"      # a ready-built, Apple-signed helper in the package is used first
if signed_ok flow_ai "$SRC" "$SG/flow_ai"; then
  V="signed-$(shasum "$SG/flow_ai" | cut -d' ' -f1)"
  if [ -x "$OUT" ] && [ "$(cat "$STAMP" 2>/dev/null)" = "$V" ]; then echo up-to-date; exit 0; fi
  if cp -f "$SG/flow_ai" "$OUT.tmp" && chmod 755 "$OUT.tmp"; then
    xattr -d com.apple.quarantine "$OUT.tmp" 2>/dev/null
    mv -f "$OUT.tmp" "$OUT"; echo "$V" > "$STAMP"; "$OUT" selftest > "$HOME/Reaper/Console/ai_selftest.txt" 2>&1; echo built; exit 0
  fi
fi
if [ -x "$OUT" ] && [ "$(cat "$STAMP" 2>/dev/null)" = "$SHA" ]; then echo up-to-date; exit 0; fi
xcrun --find swiftc >/dev/null 2>&1 || { echo no-compiler; exit 0; }
if xcrun swiftc -O -o "$OUT.tmp" "$SRC" -framework CoreML -framework AVFoundation -framework Accelerate > "$HOME/Reaper/Console/ai_build_error.txt" 2>&1; then
  mv -f "$OUT.tmp" "$OUT"; echo "$SHA" > "$STAMP"; rm -f "$HOME/Reaper/Console/ai_build_error.txt"
  "$OUT" selftest > "$HOME/Reaper/Console/ai_selftest.txt" 2>&1
  echo built
else
  echo error
fi
