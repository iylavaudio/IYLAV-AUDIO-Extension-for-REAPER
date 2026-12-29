#!/bin/sh
# suite_download.sh OUT – only on a click in IYLAV – Downloads: gets the newest installer of IYLAV AUDIO – Amp Suite from its own public
# repository, checks it and opens it. macOS's Installer does the rest: the user reads the licence there and confirms. No key, nothing is sent.
# The package must be signed with IYLAV's Apple Developer ID (TEAM) and accepted by macOS (notarised), otherwise it is not opened.
# In OUT: size.txt (bytes to come), suite.zip.part (grows), status.txt: "ok <version>" or "error <what>".
OUT="$1"; [ -n "$OUT" ] || exit 2
TEAM=S25H9AQFJJ
API="https://api.github.com/repos/iylavaudio/IYLAV-AUDIO-Amp-Suite/releases/latest"
FROM="https://github.com/iylavaudio/IYLAV-AUDIO-Amp-Suite/releases/download/"
mkdir -p "$OUT" || exit 2
rm -f "$OUT/status.txt" "$OUT/size.txt" "$OUT/suite.zip.part"
end() { [ "${1%% *}" = ok ] || rm -f "$OUT/suite.zip.part"; echo "$1" > "$OUT/status.tmp"; mv -f "$OUT/status.tmp" "$OUT/status.txt"; exit 0; }
get() { curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 "$@"; }
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || end "error intel"
J=$(get --max-time 40 -H "Accept: application/vnd.github+json" "$API") || end "error download"
# the lines of the answer: size, digest and address of the file whose name ends in macOS.zip
L=$(printf '%s\n' "$J" | tr ',{}' '\n\n\n' | awk -F'"' '/"size":/{s=$3; gsub(/[^0-9]/,"",s)} /"digest":/{d=$4} /"browser_download_url":/ && $4 ~ /macOS\.zip$/ {print s "|" d "|" $4; exit}')
SIZE=${L%%|*}; R=${L#*|}; SHA=${R%%|*}; URL=${R#*|}
case "$URL" in "$FROM"*) ;; *) end "error download" ;; esac
V=${URL#"$FROM"}; V=${V%%/*}
echo "${SIZE:-0}" > "$OUT/size.txt"
get --max-time 3600 -o "$OUT/suite.zip.part" "$URL" || end "error download"
case "$SHA" in sha256:*) [ "sha256:$(shasum -a 256 "$OUT/suite.zip.part" | cut -d' ' -f1)" = "$SHA" ] || end "error damaged" ;; esac
N="$OUT/installer-$V"; X=$(mktemp -d "$OUT/unzip.XXXXXX") || end "error write"; trap 'rm -rf "${X:?}"' EXIT
ditto -x -k "$OUT/suite.zip.part" "$X" || end "error damaged"
P=$(find "$X" -name '*.pkg' -maxdepth 3 | head -1); [ -n "$P" ] || end "error damaged"
G=$(pkgutil --check-signature "$P" 2>/dev/null) || end "error signature"      # (pkgutil fails for a certificate that is not trusted)
printf '%s\n' "$G" | grep -q 'Status: signed by a developer certificate issued by Apple' || end "error signature"
printf '%s\n' "$G" | grep -m1 '^ *1\. ' | grep -q "Developer ID Installer: .*($TEAM)\$" || end "error signature"
spctl --assess --type install "$P" >/dev/null 2>&1 || end "error signature"
[ -e "$N" ] && mv "$N" "$X/older"
mkdir -p "$N" && mv -f "$P" "$N/" || end "error write"
rm -f "$OUT/suite.zip.part"
open "$N/$(basename "$P")" || end "error open"
end "ok $V"
