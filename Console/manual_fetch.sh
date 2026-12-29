#!/bin/sh
# manual_fetch.sh OUT – only on a click in the IYLAV Agent: gets the REAPER User Guide from reaper.fm onto this Mac and reads its text and chapters there
# (manual_read.js). Nothing is sent. The files stay in OUT (REAPER's resource folder > Data/TheFlow/Manual): guide.pdf, text.txt, chapters.txt, edition.txt.
# The last line of OUT/status.txt: "ok <edition>", "same <edition>" or "error <what>".
OUT="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"
SITE="${MANUAL_SITE:-https://www.reaper.fm}"; OSA="${MANUAL_OSA:-/usr/bin/osascript}"; DEFAULT=ReaperUserGuide786c.pdf
[ -n "$OUT" ] || exit 2
mkdir -p "$OUT" || exit 2
if [ "$2" = page ]; then       # manual_fetch.sh OUT page N – one page as a picture (written under another name first, so that a half file is never shown)
  "$OSA" -l JavaScript "$HERE/manual_read.js" page "$OUT/guide.pdf" "$3" "$OUT/new_$3.png" >>"$OUT/log.txt" 2>&1 && mv "$OUT/new_$3.png" "$OUT/page_$3.png"; exit 0
fi
T="$OUT/new"; rm -rf "$T"; mkdir -p "$T"
end() { echo "$1" > "$OUT/status.tmp"; mv "$OUT/status.tmp" "$OUT/status.txt"; rm -rf "$T"; exit 0; }
get() { /usr/bin/curl -fsSL --proto '=https,file' --proto-redir '=https' --retry 2 --connect-timeout 15 "$@"; }
name=$(get --max-time 40 "$SITE/manual.php" 2>>"$OUT/log.txt" | grep -oE 'ReaperUserGuide[0-9]+[a-z]*\.pdf' | head -1)
[ -n "$name" ] || name=$DEFAULT
if [ -s "$OUT/guide.pdf" ] && [ -s "$OUT/text.txt" ] && [ -s "$OUT/chapters.txt" ] && [ "$(cat "$OUT/edition.txt" 2>/dev/null)" = "$name" ]; then end "same $name"; fi
get --max-time 900 -o "$T/guide.pdf" "$SITE/userguide/$name" 2>>"$OUT/log.txt" || end "error download"
[ "$(head -c 4 "$T/guide.pdf")" = "%PDF" ] || end "error download"
"$OSA" -l JavaScript "$HERE/manual_read.js" text "$T/guide.pdf" "$T/text.txt" "$T/chapters.txt" >>"$OUT/log.txt" 2>&1 || end "error read"
[ "$(wc -c < "$T/text.txt")" -gt 100000 ] && [ "$(wc -l < "$T/chapters.txt")" -gt 50 ] || end "error read"
echo "$name" > "$T/edition.txt"
rm -f "$OUT"/page_*.png "$OUT/edition.txt"
for f in guide.pdf text.txt chapters.txt edition.txt; do mv "$T/$f" "$OUT/$f" || end "error write"; done
end "ok $name"
