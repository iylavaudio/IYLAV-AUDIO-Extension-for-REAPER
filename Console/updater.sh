#!/bin/sh
# IYLAV AUDIO Extension – updater helper (macOS). Called by the Console engine in the background.
#   updater.sh check   OUTFILE            -> writes "version=X" and the changelog section to OUTFILE
#   updater.sh install OUTFILE VERSION    -> downloads the released package, installs Console/, writes "ok=X" or "error=..."
#   updater.sh setkey  KEYFILE            -> stores the GitHub read key from KEYFILE in the macOS Keychain, deletes KEYFILE
#   updater.sh haskey  OUTFILE            -> writes "key=1" or "key=0"
#   updater.sh models  OUTFILE            -> downloads the stem separation model's original file from its author's page (55 MB)
#                                            into Console/ai/models; progress in OUTFILE.part, then "ok=1" or "error=..."
# Where from (1.101.494): the public repository, without a key. Only if nothing is published there, or on the Mac of the person
# who approves the releases, the private workshop is asked – that needs a read key.
# The key lives only in the Keychain (service "TheFlowExtension-GitHub"); it is never written to REAPER's files.
OWNER="iylavaudio"
REPO="Flow-Extension-for-Reaper"
BRANCH="stable"
SERVICE="TheFlowExtension-GitHub"
ACCT="${USER:-$(id -un)}"
API="https://api.github.com/repos/$OWNER/$REPO"
PUB="iylavaudio/IYLAV-AUDIO-Extension-for-REAPER"
RAWP="https://raw.githubusercontent.com/$PUB/main"
ZIPP="https://codeload.github.com/$PUB/zip/refs/heads/main"
MODE="$1"; OUT="$2"
[ -n "$HOME" ] || HOME=$(eval echo ~"$(id -un)")
RES="$HOME/Library/Application Support/REAPER"
DEST="$RES/Scripts/Console"

LOG="$HOME/Reaper/Console/updater.log"
mkdir -p "$HOME/Reaper/Console" 2>/dev/null
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
# the log keeps its newest 1500 lines (it is written every few minutes)
if [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 3000 ]; then tail -n 1500 "$LOG" > "$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"; fi
exec 2>>"$LOG"
log "start: $MODE"
key() { security find-generic-password -a "$ACCT" -s "$SERVICE" -w 2>/dev/null; }
approver() { [ -f "$HOME/Reaper/Console/release/approver.txt" ]; }
fail() { log "error: $1"; printf 'error=%s\n' "$1" > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"; exit 1; }

# Signed updates (1.101.420): as soon as the installed package holds release_key.pub, only packages signed with its private
# key are installed. The private key is in the Keychain of the person who approves the releases (release_sign.sh), never on
# GitHub. release/manifest.txt = version + SHA-256 of every file of Console/, release/manifest.sig = its signature.
#   verify_package ROOT PUBKEY   -> 0, or 1 with the reason in WHY
verify_package() {
  R="$1/release"; WHY=""
  [ -s "$R/manifest.txt" ] && [ -s "$R/manifest.sig" ] || { WHY="signature missing"; return 1; }
  /usr/bin/openssl dgst -sha256 -verify "$2" -signature "$R/manifest.sig" "$R/manifest.txt" >/dev/null 2>&1 || { WHY="signature wrong"; return 1; }
  [ "$(head -1 "$R/manifest.txt")" = "flow-release 1" ] || { WHY="signature format"; return 1; }
  [ "$(sed -n 's/^version=//p' "$R/manifest.txt" | head -1)" = "$(tr -d ' \r\n' < "$1/Console/VERSION")" ] || { WHY="signature for another version"; return 1; }
  # exactly the signed files: nothing changed, nothing missing, nothing added, no links
  [ -z "$(find "$1/Console" ! -type f ! -type d | head -1)" ] || { WHY="signature: a link in the package"; return 1; }
  grep -E '^[0-9a-f]{64}  \./' "$R/manifest.txt" > "$1/signed.lst"
  (cd "$1/Console" && find . -type f -exec shasum -a 256 {} + | LC_ALL=C sort -k 2) > "$1/found.lst"
  cmp -s "$1/signed.lst" "$1/found.lst" || { WHY="signature: files changed"; return 1; }
  return 0
}

case "$MODE" in
setkey)
  K=$(cat "$OUT" 2>/dev/null | tr -d ' \r\n'); rm -f "$OUT"
  [ -n "$K" ] || exit 1
  security add-generic-password -a "$ACCT" -s "$SERVICE" -w "$K" -U >/dev/null 2>&1
  R=$?; log "setkey: exit $R"; exit $R
  ;;
haskey)
  if [ -n "$(key)" ]; then echo "key=1" > "$OUT"; else echo "key=0" > "$OUT"; fi
  exit 0
  ;;
check)
  K=$(key); CODE=""; SRC="public"
  if ! { approver && [ -n "$K" ]; }; then
    RAW=$(curl -sSL --max-time 20 -w '\n%{http_code}' "$RAWP/Console/VERSION")
    CODE=$(printf '%s' "$RAW" | tail -n1)
  fi
  if [ "$CODE" != "200" ] && [ "$CODE" != "000" ]; then
    [ -n "$K" ] || { log "check: public HTTP $CODE"; fail "nokey"; }
    SRC="workshop"
    RAW=$(curl -sSL --max-time 20 -w '\n%{http_code}' -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.raw" \
        "$API/contents/Console/VERSION?ref=$BRANCH")
    CODE=$(printf '%s' "$RAW" | tail -n1)
  fi
  V=$(printf '%s' "$RAW" | sed '$d' | tr -d ' \r\n')
  log "check: $SRC, HTTP $CODE, remote version '$V'"
  # no answer at all (HTTP 000): no internet connection – nothing is tried
  [ "$CODE" = "000" ] && fail "offline"
  [ "$CODE" = "200" ] || fail "github HTTP $CODE"
  [ -n "$V" ] || fail "empty version"
  case "$V" in *[!0-9.]*) fail "bad version" ;; esac
  if [ "$SRC" = "public" ]; then CL=$(curl -fsSL --max-time 20 "$RAWP/CHANGELOG.md" 2>/dev/null)
  else CL=$(curl -fsSL --max-time 20 -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.raw" \
      "$API/contents/CHANGELOG.md?ref=$BRANCH" 2>/dev/null); fi
  # on the Mac of the person who approves the releases: the version on "main" that is finished and waits for the signature (release/ready.txt)
  M=""
  if approver && [ -n "$K" ]; then
    M=$(curl -fsSL --max-time 20 -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.raw" \
        "$API/contents/release/ready.txt?ref=main" 2>/dev/null | head -1 | cut -d" " -f1 | tr -d ' \r\n'); case "$M" in *[!0-9.]*) M="" ;; esac
  fi
  {
    echo "version=$V"
    [ -n "$M" ] && echo "main=$M"
    # only the newest section of the changelog
    printf '%s\n' "$CL" | awk 'BEGIN{n=0} /^## /{n++} n==1{print}' | head -40
  } > "$OUT.tmp"
  mv -f "$OUT.tmp" "$OUT"
  ;;
presets)
  # only the new artist / engineer presets (extras/added_presets.lua) – picked up by the Console without a restart
  # with signed updates nothing unsigned is fetched on its own: new presets come with the next update
  if [ -f "$DEST/release_key.pub" ]; then echo "presets=same" > "$OUT"; exit 0; fi
  K=$(key); [ -n "$K" ] || fail "nokey"
  T=$(mktemp /tmp/flowpre.XXXXXX) || fail "tempfile"
  CODE=$(curl -sSL --max-time 20 -o "$T" -w '%{http_code}' -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.raw" \
      "$API/contents/Console/extras/added_presets.lua?ref=$BRANCH")
  if [ "$CODE" = "000" ]; then log "presets: offline"; echo "error=offline" > "$OUT"; rm -f "$T"; exit 0; fi
  if [ "$CODE" = "200" ] && [ -s "$T" ] && head -c 2000 "$T" | grep -q "return"; then
    if cmp -s "$T" "$DEST/extras/added_presets.lua"; then echo "presets=same" > "$OUT"
    else
      mkdir -p "$DEST/extras"; cp -f "$T" "$DEST/extras/added_presets.lua.tmp" && mv -f "$DEST/extras/added_presets.lua.tmp" "$DEST/extras/added_presets.lua"
      log "presets: updated"; echo "presets=updated" > "$OUT"
    fi
  else
    log "presets: HTTP $CODE"; echo "error=HTTP $CODE" > "$OUT"
  fi
  rm -f "$T"
  ;;
reaper)
  # newest REAPER version on reaper.fm (a normal page request, nothing is sent) + the list of REAPER versions
  # checked with IYLAV (extras/reaper_compat.txt on GitHub; if it cannot be read: the copy in the package)
  PAGE=$(curl -sSL --max-time 20 "https://www.reaper.fm/download.php" 2>/dev/null)
  [ -n "$PAGE" ] || { log "reaper: offline"; echo "error=offline" > "$OUT"; exit 0; }
  L=$(printf '%s' "$PAGE" | grep -o 'reaper[0-9][0-9][0-9]*_' | head -1 | sed 's/reaper\([0-9]\)\([0-9]*\)_/\1.\2/')
  K=$(key); C=""
  approver || C=$(curl -fsSL --max-time 20 "$RAWP/Console/extras/reaper_compat.txt" 2>/dev/null)
  if [ -z "$C" ] && [ -n "$K" ]; then
    C=$(curl -fsSL --max-time 20 -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.raw" \
        "$API/contents/Console/extras/reaper_compat.txt?ref=$BRANCH" 2>/dev/null)
  fi
  [ -n "$C" ] || C=$(cat "$DEST/extras/reaper_compat.txt" 2>/dev/null)
  OK=$(printf '%s\n' "$C" | awk '$2=="ok"{printf "%s ", $1}')
  BAD=$(printf '%s\n' "$C" | awk '$2=="broken"{printf "%s ", $1}')
  log "reaper: latest '$L', ok: $OK"
  { echo "latest=$L"; echo "ok=$OK"; echo "broken=$BAD"; } > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"
  ;;
install)
  WANT="$3"
  K=$(key)
  T=$(mktemp -d /tmp/flowupd.XXXXXX) || fail "tempdir"
  trap 'rm -rf "$T"' EXIT
  # the same order as in "check"; a public repository without a package counts as "nothing published"
  WHY="nokey"
  get_package() {
    rm -rf "$T/x" "$T/src.zip"; WHY="download"
    if [ "$1" = "public" ]; then curl -fsSL --max-time 300 "$ZIPP" -o "$T/src.zip" || return 1
    else curl -fsSL --max-time 300 -H "Authorization: Bearer $K" "$API/zipball/$BRANCH" -o "$T/src.zip" || return 1; fi
    WHY="unzip"; mkdir "$T/x" && unzip -q "$T/src.zip" -d "$T/x" || return 1
    WHY="incomplete package"; SRC=$(ls -d "$T"/x/*/Console 2>/dev/null | head -1)
    [ -n "$SRC" ] && [ -f "$SRC/Console_Engine.lua" ] && [ -f "$SRC/VERSION" ] || return 1
    log "install: package from $1"
  }
  if approver && [ -n "$K" ]; then get_package workshop || fail "$WHY"
  else get_package public || { [ -n "$K" ] && get_package workshop; } || fail "$WHY"; fi
  GOT=$(tr -d ' \r\n' < "$SRC/VERSION")
  case "$GOT" in *[!0-9.]*|"") fail "bad version" ;; esac
  if [ -f "$DEST/release_key.pub" ]; then
    verify_package "$(dirname "$SRC")" "$DEST/release_key.pub" || fail "$WHY"
    log "install: signature ok $GOT"
    # (the development versions 1.101.x rank below 1.0, the first public version)
    # a correctly signed but older package is refused, too (nobody can bring an old weakness back)
    OLD=$(awk -v a="$GOT" -v b="$(tr -d ' \r\n' < "$DEST/VERSION")" 'BEGIN { sub(/^1\.101\./, "0.101.", a); sub(/^1\.101\./, "0.101.", b); n = split(a, x, "."); m = split(b, y, "."); k = n > m ? n : m;
      for (i = 1; i <= k; i++) { if ((x[i] + 0) < (y[i] + 0)) { print 1; exit } if ((x[i] + 0) > (y[i] + 0)) { print 0; exit } } print 0 }')
    [ "$OLD" = "0" ] || fail "older version ($GOT)"
  fi
  # a newer version may have been released between the check and the download: install that one (never an older one)
  if [ -n "$WANT" ] && [ "$GOT" != "$WANT" ]; then
    NEWER=$(awk -v a="$GOT" -v b="$WANT" 'BEGIN { sub(/^1\.101\./, "0.101.", a); sub(/^1\.101\./, "0.101.", b); n = split(a, x, "."); m = split(b, y, "."); k = n > m ? n : m;
      for (i = 1; i <= k; i++) { if ((x[i] + 0) > (y[i] + 0)) { print 1; exit } if ((x[i] + 0) < (y[i] + 0)) { print 0; exit } } print 0 }')
    [ "$NEWER" = "1" ] || fail "version mismatch ($GOT)"
  fi
  # copy in place (the old folder is kept as Console.previous until the next update)
  rm -rf "$RES/Scripts/Console.previous"
  cp -Rp "$DEST" "$RES/Scripts/Console.previous" 2>/dev/null
  cp -Rf "$SRC/." "$DEST/" || fail "copy"
  chmod +x "$DEST/updater.sh" 2>/dev/null
  xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
  # the JSFX already in REAPER's Effects folder are refreshed now, before REAPER restarts: Console_Install runs only after
  # REAPER has loaded the project, so a changed plug-in used to need a second restart (2026-12-20, IYLAV – EQ fix)
  EFX="$RES/Effects"
  if [ -d "$EFX" ]; then
    for f in "$SRC"/*.jsfx "$SRC"/*.jsfx-inc "$SRC"/*.jsfx.rpl; do
      [ -f "$f" ] || continue
      b=$(basename "$f")
      [ -f "$EFX/$b" ] && cp -f "$f" "$EFX/$b" 2>/dev/null
    done
  fi
  # the extras that live outside the Console folder are installed by Console_Install at the next start
  STARTUP="$RES/Scripts/__startup.lua"
  MARK="-- Console_Install (one-time)"
  if ! grep -qF -e "$MARK" "$STARTUP" 2>/dev/null; then
    printf '\n%s\ndofile(reaper.GetResourcePath() .. "/Scripts/Console/Console_Install.lua")\n' "$MARK" >> "$STARTUP"
  fi
  log "install: ok $GOT"
  printf 'ok=%s\n' "$GOT" > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"
  ;;
models)
  # The stem separation model is not distributed by IYLAV: the author's original file from the author's page, after the user
  # has accepted the licence note (ai_lib.lua). No key, nothing is sent. stem_model_lib.lua builds the Core ML form from it.
  M="$DEST/ai/models"
  trap 'rm -f "$OUT.part"' EXIT
  curl -fsSL --proto '=https' --max-time 1800 "https://huggingface.co/adefossez/HTDemucs-6s/resolve/3c5ee475be622df764938de97e4281a7b07ffa58/5c90dfd2.safetensors" -o "$OUT.part" || fail "download"
  [ "$(shasum -a 256 "$OUT.part" | cut -d' ' -f1)" = "d2a1745f0744721f6b8ca5bf469b67c651ea5ed1b52998cab033b2158609d411" ] \
    || fail "checksum"
  N="$M/HTDemucs6s.mlpackage.new"
  rm -rf "$N"; mkdir -p "$N/Data/com.apple.CoreML/weights" || fail "folder"
  cp -f "$M/HTDemucs6s_Manifest.json" "$N/Manifest.json" || fail "copy"
  mv -f "$OUT.part" "$M/htdemucs_6s.safetensors" || fail "move"
  log "models: ok (from the author's page)"
  printf 'ok=1\n' > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"
  ;;
*) exit 2 ;;
esac
