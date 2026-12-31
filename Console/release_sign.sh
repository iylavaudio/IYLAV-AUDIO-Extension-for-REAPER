#!/bin/sh
# IYLAV – approving a release (only for the person who holds the release key; see "IYLAV - Approve release.lua")
#   release_sign.sh newkey  OUT         -> makes the key pair: private key -> Keychain, public key -> $REL/release_key.pub
#   release_sign.sh prepare OUT         -> downloads the newest "main", writes version / commit / code to OUT
#   release_sign.sh sign    OUT CODE    -> signs exactly the package shown as CODE; result in $REL/manifest.txt + .sig
# The private key is stored so that macOS asks for your permission every time it is read. It is never sent anywhere.
OWNER="iylavaudio"; REPO="IYLAV-AUDIO-Extension-for-REAPER-dev"; API="https://api.github.com/repos/$OWNER/$REPO"
ACCT="${USER:-$(id -un)}"; [ -n "$HOME" ] || HOME=$(eval echo ~"$(id -un)")
REL="$HOME/Reaper/Console/release"; SERVICE="FlowExtension-ReleaseKey"
MODE="$1"; OUT="$2"; umask 077; mkdir -p "$REL"
done_() { printf '%s\n' "$1" > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"; exit "${2:-0}"; }
fail() { done_ "error=$1" 1; }
SSL=/usr/bin/openssl
case "$MODE" in
newkey)
  security find-generic-password -a "$ACCT" -s "$SERVICE" >/dev/null 2>&1 && fail "there is a release key already"
  T=$(mktemp -d /tmp/flowkey.XXXXXX) || fail "tempdir"; trap 'rm -rf "$T"' EXIT
  $SSL genrsa -out "$T/k.pem" 3072 2>/dev/null && $SSL rsa -in "$T/k.pem" -pubout -out "$T/k.pub" 2>/dev/null || fail "openssl"
  # -T "" : no program may read it without asking you
  security add-generic-password -a "$ACCT" -s "$SERVICE" -T "" -w "$(base64 < "$T/k.pem" | tr -d '\n')" >/dev/null 2>&1 || fail "Keychain"
  cp "$T/k.pub" "$REL/release_key.pub"; chmod 644 "$REL/release_key.pub"
  done_ "ok=1" ;;
prepare)
  K=$(security find-generic-password -a "$ACCT" -s "TheFlowExtension-GitHub" -w 2>/dev/null); [ -n "$K" ] || fail "no GitHub key"
  W="$REL/work"; rm -rf "$W"; mkdir -p "$W/x" || fail "folder"
  C=$(curl --proto =https --proto-redir =https -fsSL --max-time 30 -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.sha" "$API/commits/main") || fail "no answer from GitHub"
  case "$C" in *[!0-9a-f]*|"") fail "commit" ;; esac
  curl --proto =https --proto-redir =https -fsSL --max-time 300 -H "Authorization: Bearer $K" "$API/zipball/$C" -o "$W/src.zip" || fail "download"
  unzip -q "$W/src.zip" -d "$W/x" || fail "unzip"
  S=$(ls -d "$W"/x/*/Console 2>/dev/null | head -1); [ -f "$S/VERSION" ] || fail "incomplete package"
  [ -z "$(find "$S" ! -type f ! -type d | head -1)" ] || fail "a link in the package"
  V=$(tr -d ' \r\n' < "$S/VERSION")
  { echo "flow-release 1"; echo "version=$V"; (cd "$S" && find . -type f -exec shasum -a 256 {} + | LC_ALL=C sort -k 2); } > "$W/manifest.txt"
  CODE=$(shasum -a 256 "$W/manifest.txt" | cut -c1-16 | sed 's/\(....\)/\1-/g; s/-$//')
  # only a version that was declared finished, with exactly this content, is offered
  [ "$(head -1 "$(dirname "$S")/release/ready.txt" 2>/dev/null)" = "$V $CODE" ] || fail "version $V is still being worked on"
  { echo "version=$V"; echo "commit=$C"; echo "code=$CODE"; echo "files=$(grep -c '  \./' "$W/manifest.txt")"
    awk '/^## /{n++} n==1{print}' "$W"/x/*/CHANGELOG.md | head -12 | cut -c1-300; } > "$OUT.tmp"
  rm -rf "$W/x" "$W/src.zip"; mv -f "$OUT.tmp" "$OUT" ;;
sign)
  M="$REL/work/manifest.txt"; [ -s "$M" ] || fail "nothing prepared"
  [ "$(shasum -a 256 "$M" | cut -c1-16 | sed 's/\(....\)/\1-/g; s/-$//')" = "$3" ] || fail "the package changed"
  T=$(mktemp -d /tmp/flowkey.XXXXXX) || fail "tempdir"; trap 'rm -rf "$T"' EXIT
  security find-generic-password -a "$ACCT" -s "$SERVICE" -w 2>/dev/null | base64 -D > "$T/k.pem" 2>/dev/null
  [ -s "$T/k.pem" ] || fail "no permission to use the key"
  $SSL dgst -sha256 -sign "$T/k.pem" -out "$T/sig" "$M" 2>/dev/null && $SSL dgst -sha256 -verify "$REL/release_key.pub" -signature "$T/sig" "$M" >/dev/null 2>&1 || fail "signing"
  cp "$M" "$REL/manifest.txt" && cp "$T/sig" "$REL/manifest.sig" || fail "copy"
  done_ "ok=$(sed -n 's/^version=//p' "$M" | head -1)" ;;
*) exit 2 ;;
esac
