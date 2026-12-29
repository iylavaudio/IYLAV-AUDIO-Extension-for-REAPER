#!/bin/sh
# IYLAV – builds the two helper programs, signs them with the Apple Developer ID on this Mac and has Apple check
# (notarise) them. Only for the person who approves IYLAV's releases; started by "IYLAV - Sign helpers.lua".
#   helpers_sign.sh status OUT        -> tools / identity / hash / team / profile
#   helpers_sign.sh login             -> opens Terminal, where Apple's own tool asks for the notary login
#   helpers_sign.sh build OUT HASH    -> result in ~/Reaper/Console/signed_helpers/  (log: helpers_sign.log)
# The certificate's key and the Apple login stay in the macOS Keychain; this script never reads or prints them.
D="$(cd "$(dirname "$0")" && pwd)"; [ -n "$HOME" ] || HOME=$(eval echo ~"$(id -un)")
PROFILE="Flow"; B="$HOME/Reaper/Console"; LOG="$B/helpers_sign.log"
MODE="$1"; OUT="$2"; mkdir -p "$B"
done_() { printf '%s\n' "$1" > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"; exit "${2:-0}"; }
fail() { echo "FAILED: $1" >> "$LOG"; done_ "error=$1" 1; }
ids() { security find-identity -v -p codesigning 2>/dev/null | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "\(Developer ID Application: .*\)"$/\1 \2/p'; }
case "$MODE" in
status)
  T=1; for t in swiftc clang++ notarytool; do xcrun --find $t >/dev/null 2>&1 || T="missing $t"; done
  L=$(ids | head -1); P=0
  [ "$T" = 1 ] && xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 && P=1
  done_ "tools=$T
count=$(ids | grep -c .)
hash=${L%% *}
identity=${L#* }
profile=$P" ;;
login)
  C="$(mktemp -d /tmp/flowlogin.XXXXXX)/IYLAV notary login.command" || exit 1
  { echo '#!/bin/sh'; echo 'clear'; echo 'echo "IYLAV - login for Apple'"'"'s check (stays in your Keychain)"; echo'
    echo 'echo "1. Path to App Store Connect API private key: just press Enter"'
    echo 'echo "2. Developer Apple ID: your Apple ID (e-mail)"'
    echo 'echo "3. App-specific password: from account.apple.com (nothing is shown while you type)"'
    echo 'echo "4. Developer Team ID: from developer.apple.com > Account > Membership details"; echo'
    echo "xcrun notarytool store-credentials \"$PROFILE\""; echo 'echo; echo "You can close this window."'; } > "$C"
  chmod 700 "$C"; open "$C" ;;
build)
  ID="$3"; case "$ID" in ""|*[!0-9A-F]*) fail "no certificate" ;; esac
  : > "$LOG"; exec 2>> "$LOG"
  NAME=$(ids | sed -n "s/^$ID //p"); [ -n "$NAME" ] || fail "the certificate is not in the Keychain"
  TEAM=$(printf '%s' "$NAME" | sed -n 's/.*(\([A-Z0-9]*\))$/\1/p'); [ -n "$TEAM" ] || fail "no Team ID in the certificate"
  W=$(mktemp -d /tmp/flowhelp.XXXXXX) || fail "tempdir"; trap 'rm -rf "$W"' EXIT
  R="$B/signed_helpers"; WAIT="$R.waiting"; P="$WAIT/signed"          # kept until it is finished: a stopped check goes on next time
  s() { shasum -a 256 "$2" | sed "s/^\([0-9a-f]*\).*/$1 \1/"; }
  { s listener "$D/listener/ConsoleListener.swift"; s flow_ai "$D/ai/FlowAI.swift"; } > "$W/SHAS"
  check() {
    for x in "$P/ConsoleListener.app" "$P/flow_ai"; do
      codesign --verify --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$TEAM\"" "$x" >> "$LOG" 2>&1 || return 1; done
  }
  one() {   # NAME: compiles for both processors when possible (Apple Silicon is needed, Intel is an extra)
    n="$1"; o="$2"; shift 2; ok=""
    for a in arm64 x86_64; do
      echo "== $n $a" >> "$LOG"
      if "$@" -target "$a-apple-macos$MIN" -o "$W/$n.$a" >> "$LOG" 2>&1; then ok="$ok $W/$n.$a"
      elif [ $a = arm64 ]; then fail "$n could not be built"; fi
    done
    xcrun lipo -create $ok -output "$o" >> "$LOG" 2>&1 || fail "lipo $n"; chmod 755 "$o"
  }
  N=$(cat "$WAIT/id" 2>/dev/null)
  if [ -n "$N" ] && cmp -s "$W/SHAS" "$P/SHAS" && [ "$(cat "$P/TEAM" 2>/dev/null)" = "$TEAM" ] && check; then
    echo "== going on with the check that was sent before: $N" >> "$LOG"
  else
  A="$P/ConsoleListener.app"; rm -rf "$WAIT"; mkdir -p "$A/Contents/MacOS"; cp "$D/listener/Info.plist" "$A/Contents/Info.plist" || fail "listener"
  MIN=14.2
  one listener "$A/Contents/MacOS/ConsoleListener" xcrun swiftc -O "$D/listener/ConsoleListener.swift" -framework CoreAudio -framework AudioToolbox -framework Accelerate
  one flow_ai "$P/flow_ai" xcrun swiftc -O "$D/ai/FlowAI.swift" -framework CoreML -framework AVFoundation -framework Accelerate
  # the Listener reads system audio: the hardened runtime needs the audio-input entitlement for that
  cat > "$W/audio.plist" <<'X'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.device.audio-input</key><true/></dict></plist>
X
  sg() { codesign --force --options runtime --timestamp --sign "$ID" "$@" >> "$LOG" 2>&1 || fail "signing ${1##*/} (did you allow the use of the key?)"; }
  sg --entitlements "$W/audio.plist" "$A"
  sg --identifier com.flow.ai "$P/flow_ai"
  "$P/flow_ai" selftest >> "$LOG" 2>&1; tail -1 "$LOG" | grep -q OK || fail "the signed AI helper does not run"
  cp "$W/SHAS" "$P/SHAS"; echo "$TEAM" > "$P/TEAM"
  check || fail "own check of the signatures"                  # before sending, not after the long wait
  ditto -c -k --keepParent "$P" "$W/flow_helpers.zip" >> "$LOG" 2>&1 || fail "zip"
  xcrun notarytool submit "$W/flow_helpers.zip" --keychain-profile "$PROFILE" > "$W/n.txt" 2>&1; cat "$W/n.txt" >> "$LOG"
  N=$(sed -n 's/^ *id: *\([0-9a-f-]*\).*/\1/p' "$W/n.txt" | head -1); [ -n "$N" ] || fail "the programs could not be sent to Apple"
  echo "$N" > "$WAIT/id"
  fi
  i=0; while :; do      # asks every 20 seconds, for up to 40 minutes
    xcrun notarytool info "$N" --keychain-profile "$PROFILE" > "$W/n.txt" 2>&1
    grep '^ *status:' "$W/n.txt" | grep -qv 'In Progress' && break
    i=$((i+1)); [ $i -ge 120 ] && break; sleep 20
  done
  cat "$W/n.txt" >> "$LOG"
  if grep -q '^ *status: *In Progress' "$W/n.txt"; then fail "Apple is still checking - choose the menu item again later, it goes on from here"; fi
  if ! grep -q '^ *status: *Accepted' "$W/n.txt"; then
    if grep -q '^ *status:' "$W/n.txt"; then
      xcrun notarytool log "$N" --keychain-profile "$PROFILE" >> "$LOG" 2>&1; rm -rf "$WAIT"; fail "Apple did not accept it"
    fi
    fail "no answer from Apple - choose the menu item again later, it goes on from here"
  fi
  xcrun stapler staple "$P/ConsoleListener.app" >> "$LOG" 2>&1 || echo "note: no ticket attached (macOS asks Apple online instead)" >> "$LOG"
  check || fail "check of the signatures at the end"
  rm -rf "$R"; ditto "$P" "$R" || fail "copy"; rm -rf "$WAIT"
  echo "DONE $N" >> "$LOG"; done_ "ok=$NAME" ;;
*) exit 2 ;;
esac
