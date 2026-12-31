#!/bin/sh
# suite_download.sh OUT – only on a click in IYLAV – Downloads: gets the newest installer of IYLAV AUDIO – Amp Suite from IYLAV's
# own site (INFO: "version", "download", "sha256"), checks it and opens it. macOS's Installer does the rest: the user reads the licence there and confirms. No key, nothing is sent.
# The package must be signed with IYLAV's Apple Developer ID (TEAM) and accepted by macOS (notarised), otherwise it is not opened.
# In OUT: size.txt (bytes to come), suite.zip.part (grows), status.txt: "ok <version>" or "error <what>".
OUT="$1"; [ -n "$OUT" ] || exit 2
TEAM=S25H9AQFJJ
INFO="https://www.iylavaudio.com/updates/amp-suite.json"
FROM="https://www.iylavaudio.com/download/amp-suite/"
mkdir -p "$OUT" || exit 2
rm -f "$OUT/status.txt" "$OUT/size.txt" "$OUT/suite.zip.part" "$OUT/suite.json"
end() { [ "${1%% *}" = ok ] || rm -f "$OUT/suite.zip.part"; echo "$1" > "$OUT/status.tmp"; mv -f "$OUT/status.tmp" "$OUT/status.txt"; exit 0; }
get() { curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 "$@"; }
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || end "error intel"
fetch() { get "$@"; case $? in 0) return 0 ;; 22) end "error unavailable" ;; *) end "error download" ;; esac; }   # (22: the site answers, the file is not there)
fetch --max-time 40 -o "$OUT/suite.json" "$INFO"
val() { tr -d '\n\r' < "$OUT/suite.json" | sed 's#\\/#/#g' | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p"; }
V=$(val version); URL=$(val download); SHA=$(val sha256 | tr 'A-F' 'a-f'); rm -f "$OUT/suite.json"
case "$V" in ""|.*|*[!0-9A-Za-z._-]*) end "error unavailable" ;; esac
case "$URL" in "$FROM"*) ;; *) end "error unavailable" ;; esac
case "${URL#"$FROM"}" in ""|*..*|*[!0-9A-Za-z._/-]*) end "error unavailable" ;; esac
case "$SHA" in *[!0-9a-f]*) end "error unavailable" ;; esac; [ ${#SHA} = 64 ] || end "error unavailable"
SIZE=$(get -I --max-time 40 "$URL" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:"{s=$2} END{print s+0}')
echo "${SIZE:-0}" > "$OUT/size.txt"
fetch --max-time 3600 -o "$OUT/suite.zip.part" "$URL"
[ "$(shasum -a 256 "$OUT/suite.zip.part" | cut -d' ' -f1)" = "$SHA" ] || end "error damaged"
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
