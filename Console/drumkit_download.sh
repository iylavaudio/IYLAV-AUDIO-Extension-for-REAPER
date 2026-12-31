#!/bin/sh
# IYLAV – Drum Sampler: downloads the kit once (on click).
#   drumkit_download.sh OUTFILE [BRANCH] [KITDIR]  -> writes "ok=1" or "error=..." to OUTFILE
#   (drumkit = DRSKit; the archive holds the folder KITDIR)
# Source: the "drumkit" branch of the public repository (DRSKit.tar.xz in parts below 100 MB + manifest.txt with its
# SHA-256), without a key. If it cannot be read there: the private workshop, with the read key in the macOS Keychain (if any).
OWNER="iylavaudio"
REPO="IYLAV-AUDIO-Extension-for-REAPER-dev"
SERVICE="TheFlowExtension-GitHub"
ACCT="${USER:-$(id -un)}"
API="https://api.github.com/repos/$OWNER/$REPO"
RAWP="https://raw.githubusercontent.com/iylavaudio/IYLAV-AUDIO-Extension-for-REAPER"
OUT="$1"
[ -n "$HOME" ] || HOME=$(eval echo ~"$(id -un)")
RES="$HOME/Library/Application Support/REAPER"
LOG="$HOME/Reaper/Console/updater.log"
mkdir -p "$HOME/Reaper/Console" 2>/dev/null
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
exec 2>>"$LOG"
key() { security find-generic-password -a "$ACCT" -s "$SERVICE" -w 2>/dev/null; }
fail() { log "drumkit error: $1"; printf 'error=%s\n' "$1" > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"; exit 1; }
log "drumkit: start"
  # IYLAV – Drum Sampler kit (about 450 MB): downloaded once, on click, from the "drumkit" branch of the
# repository (DRSKit.tar.xz in parts below 100 MB + manifest.txt with its SHA-256).
# While it runs, Data/TheFlow/downloading_$KIT.txt exists (the sampler shows "downloading"); a failure leaves
# Data/TheFlow/download_error_$KIT.txt. kit.ok is written last, so the sampler never sees a half-copied kit.
KB="${2:-drumkit}"
KIT="${3:-DRSKit}"
KD="$RES/Data/TheFlow"
mkdir -p "$KD" || fail "mkdir"
kfail() { printf '%s\n' "$1" > "$KD/download_error_$KIT.txt"; rm -f "$KD/downloading_$KIT.txt"; fail "$1"; }
rm -f "$KD/download_error_$KIT.txt"; date > "$KD/downloading_$KIT.txt"
K=$(key)
T=$(mktemp -d /tmp/flowkit.XXXXXX) || kfail "tempdir"
trap 'rm -rf "$T"; rm -f "$KD/downloading_$KIT.txt"' EXIT
echo "folder=$T" >> "$KD/downloading_$KIT.txt"      # (IYLAV - Downloads shows from it how much has arrived)
raw() {
  curl --proto =https --proto-redir =https -fsSL --max-time "$3" "$RAWP/$KB/$1" -o "$2" && return 0
  [ -n "$K" ] && curl --proto =https --proto-redir =https -fsSL --max-time "$3" -H "Authorization: Bearer $K" -H "Accept: application/vnd.github.raw" "$API/contents/$1?ref=$KB" -o "$2"
}
raw manifest.txt "$T/manifest.txt" 30 || kfail "the download page does not answer – check the internet connection"
SHA=$(sed -n 's/^sha256=//p' "$T/manifest.txt" | tr -d ' \r\n')
# the approved sample sets: their checksums are part of this package, so a set changed on GitHub is not accepted
case "$KB" in
  drumkit)    PIN=8b36f339741d7f474a7e389c4d54291b89e34d817fefc77f6055ba639e8603f3 ;;
  keys)       PIN=3883e1ee177410be8e1bd827386939ac03ffbc660c4e7f9f3b1ba50fc8763eed ;;
  bass)       PIN=25e34479cadd595ffdf88b97ec14106c0af2a3ae0aeaa8efbb8e6aac142e63d5 ;;
  bass-growl2) PIN=0410529c0be3e75f39109ffaa1cd5ca966ccd339f403ce7beecf254e73b04c09 ;;
  *)          kfail "unknown sample set" ;;
esac
[ "$SHA" = "$PIN" ] || kfail "not the approved sample set – please update IYLAV"
: > "$T/kit.tar.xz"
for P in $(sed -n 's/^part=//p' "$T/manifest.txt" | tr -d '\r'); do
  log "kit: $P"
  raw "$P" "$T/part" 1800 || kfail "download ($P)"
  cat "$T/part" >> "$T/kit.tar.xz" && rm -f "$T/part"
done
GOT=$(shasum -a 256 "$T/kit.tar.xz" | awk '{print $1}')
[ -n "$SHA" ] && [ "$GOT" = "$SHA" ] || kfail "download damaged (checksum)"
mkdir "$T/x" && tar -xJf "$T/kit.tar.xz" -C "$T/x" || kfail "unpack"
rm -f "$T/kit.tar.xz"
[ -f "$T/x/$KIT/kit.ok" ] || kfail "incomplete kit"
rm -f "$T/x/$KIT/kit.ok"
rm -rf "$KD/$KIT.old"; [ -d "$KD/$KIT" ] && mv "$KD/$KIT" "$KD/$KIT.old"
mv "$T/x/$KIT" "$KD/$KIT" || kfail "copy"
rm -rf "$KD/$KIT.old"
sed -n 's/^tag=//p' "$T/manifest.txt" > "$KD/$KIT/kit.ok"
log "kit: ok"
printf 'ok=1\n' > "$OUT.tmp"; mv -f "$OUT.tmp" "$OUT"

exit 0
