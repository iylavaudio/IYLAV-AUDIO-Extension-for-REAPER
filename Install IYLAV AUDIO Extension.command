#!/bin/sh
# IYLAV AUDIO – Extension for REAPER – installer (macOS)
# Double-click this file. It copies the Console into REAPER's Scripts folder; the next time
# REAPER starts, the Console finishes its own setup and opens.

HERE="$(cd "$(dirname "$0")" && pwd)"
RES="$HOME/Library/Application Support/REAPER"

echo ""
echo "IYLAV AUDIO – Extension for REAPER – installer"
echo "======================================="
echo "Free of charge. By installing you accept the licence (LICENSE.txt)."
echo ""

if [ "$(uname -s)" = "Darwin" ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" != "1" ]; then
  echo "This Mac has an Intel processor. IYLAV needs a Mac with Apple Silicon (M1 or newer)."
  echo "Nothing was installed."
  echo ""
  read -r -p "Press Enter to close… " _
  exit 1
fi

if [ ! -d "$RES" ]; then
  echo "REAPER's settings folder was not found:"
  echo "  $RES"
  echo ""
  echo "Start REAPER once, quit it (Cmd+Q), then run this installer again."
  echo "(Portable REAPER installs: see the user guide, 'Manual installation'.)"
  echo ""
  read -r -p "Press Enter to close… " _
  exit 1
fi

if pgrep -xiq reaper; then
  echo "REAPER is running. Please quit REAPER (Cmd+Q), then press Enter."
  read -r -p "" _
  if pgrep -xiq reaper; then
    echo "REAPER is still running – installation cancelled."
    read -r -p "Press Enter to close… " _
    exit 1
  fi
fi

DEST="$RES/Scripts/Console"
# a private folder of its own for temporary files (in /tmp another user of this Mac could place a link under a known name)
TD=$(mktemp -d "${TMPDIR:-/tmp}/iylav.XXXXXX") || { echo "No temporary folder – installation cancelled."; read -r -p "Press Enter to close… " _; exit 1; }
trap 'rm -rf "$TD"' EXIT
# The first installation: REAPER's settings are saved, and the user says whether IYLAV may set REAPER up (setup_lib.lua).
CHOICE="$RES/Data/TheFlow/setup_choice.txt"; SETUP=all
[ -f "$CHOICE" ] && SETUP=$(tr -cd 'a-z' < "$CHOICE")
if [ ! -f "$DEST/Console_Engine.lua" ] && [ ! -f "$CHOICE" ]; then
  B="$RES/Before IYLAV"
  if [ ! -f "$B/saved.txt" ]; then
    mkdir -p "$B"; SAVED=$(date '+%Y-%m-%d %H:%M')
    for f in reaper.ini reaper-menu.ini reaper-kb.ini reaper-mouse.ini reaper-vkbmap.txt; do
      if [ -f "$RES/$f" ]; then
        cp -f "$RES/$f" "$B/$f" || { echo "REAPER's settings could not be saved – installation cancelled."; read -r -p "Press Enter to close… " _; exit 1; }
        SAVED="$SAVED
$f"
      fi
    done
    printf '%s\n' "$SAVED" > "$B/saved.txt"
    echo "✓ REAPER's present settings saved: $B"
  fi
  Q="May IYLAV set REAPER up?

IYLAV's setup: its main toolbar and track view colours, the Console instead of REAPER's mixer, the selected track armed by itself, time in minutes and seconds, no automatic fades, no start picture, a few mouse and key shortcuts.

Your present settings are saved and can be put back. Every function of IYLAV works either way."
  case "$(/usr/bin/defaults read com.apple.HIToolbox AppleCurrentKeyboardLayoutInputSourceID 2>/dev/null)" in *Hungarian*) Q="$Q

–––

Beállíthatja az IYLAV a REAPER-t?

Az IYLAV beállítása: saját főeszköztár és sávszínek, a REAPER keverője helyett a Console, a kijelölt sáv magától élesedik felvételre, az idő percben és másodpercben, nincs automatikus fade, nincs indítókép, néhány egér- és billentyűparancs.

A mostani beállításaidat elmentettük, visszaállíthatók. Az IYLAV minden funkciója mindkét esetben működik." ;; esac
  A=$(osascript -e 'on run a' -e 'activate' -e 'return button returned of (display dialog (item 1 of a) with title "IYLAV AUDIO – Extension for REAPER" buttons {"Keep my settings", "Set up REAPER"} default button "Set up REAPER")' -e 'end run' "$Q" 2>/dev/null)
  if [ -z "$A" ]; then      # no window could be shown: ask here
    echo ""; echo "$Q"; echo ""; printf 'Set REAPER up? y = yes, n = keep my settings: '; read -r A
    case "$A" in y|Y|yes|i|I|igen) A="Set up REAPER" ;; *) A="Keep my settings" ;; esac
  fi
  if [ "$A" = "Set up REAPER" ]; then SETUP=all; else SETUP=own; fi
  mkdir -p "$RES/Data/TheFlow"; echo "$SETUP" > "$CHOICE"
  [ "$SETUP" = own ] && echo "✓ REAPER's settings stay as they are"
fi
mkdir -p "$DEST"
cp -Rf "$HERE/Console/." "$DEST/" || { echo "Copy failed."; read -r -p "Press Enter to close… " _; exit 1; }
# files from a downloaded zip carry the macOS "downloaded" flag; the Console's own files do not need it
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null

# js_ReaScriptAPI (bundled, MIT): REAPER extension used by the Console (plugin windows, MIDI editor
# chord display). Installed only if no version of it is present yet.
UP="$RES/UserPlugins"
mkdir -p "$UP"
if ! ls "$UP"/reaper_js_ReaScriptAPI* >/dev/null 2>&1; then
  if [ "$(uname -m)" = "arm64" ] && [ -f "$HERE/Console/extensions/reaper_js_ReaScriptAPI64ARM.dylib" ]; then
    cp -f "$HERE/Console/extensions/reaper_js_ReaScriptAPI64ARM.dylib" "$UP/"
    xattr -d com.apple.quarantine "$UP/reaper_js_ReaScriptAPI64ARM.dylib" 2>/dev/null
    echo "✓ js_ReaScriptAPI extension installed"
  else
    echo "• js_ReaScriptAPI: install it via ReaPack on this Mac (optional)."
  fi
fi

# extras: Hungarian Mac layout for the virtual MIDI keyboard, GM drum note names
VK="$HERE/Console/extras/reaper-vkbmap.txt"
# virtual MIDI keyboard: follows the macOS keyboard (Hungarian → Hungarian Mac map, anything else → REAPER's English default)
KL=$(/usr/bin/defaults read com.apple.HIToolbox AppleCurrentKeyboardLayoutInputSourceID 2>/dev/null)
case "$KL" in
  *keylayout.Hungarian-QWERTY) sed -e 's/^Y /@@ /' -e 's/^Z /Y /' -e 's/^@@ /Z /' "$VK" > "$TD/flow_vkb.txt"; VKF="$TD/flow_vkb.txt" ;;
  *keylayout.Hungarian) VKF="$VK" ;;
  *) VKF="" ;;
esac
if [ "$SETUP" = own ]; then :      # REAPER's own map stays
elif [ -n "$VKF" ]; then
  if ! cmp -s "$VKF" "$RES/reaper-vkbmap.txt"; then
    [ -f "$RES/reaper-vkbmap.txt" ] && ! grep -q "Hungarian MacBook" "$RES/reaper-vkbmap.txt" && cp -f "$RES/reaper-vkbmap.txt" "$RES/reaper-vkbmap.backup.txt"
    cp -f "$VKF" "$RES/reaper-vkbmap.txt"
  fi
  echo "✓ Virtual MIDI keyboard: Hungarian Mac layout (your macOS keyboard is Hungarian)"
else
  grep -q "Hungarian MacBook" "$RES/reaper-vkbmap.txt" 2>/dev/null && rm -f "$RES/reaper-vkbmap.txt"
  echo "✓ Virtual MIDI keyboard: English layout, REAPER default"
fi
[ "$SETUP" = own ] || echo "  (It follows the macOS keyboard; you can also set it with the VKB key in the Console.)"
mkdir -p "$RES/MIDINoteNames"
cp -f "$HERE/Console/extras/GM_Drum_Map.txt" "$RES/MIDINoteNames/" 2>/dev/null && echo "✓ GM drum note names (MIDINoteNames/GM_Drum_Map.txt)"

# toolbar layout (once, REAPER is closed here): the Main toolbar sits at the top of the window (switched on by the
# Console at the first start); the slot above the track panels shows an empty toolbar (Toolbar 32, no "Edit me")
MENU="$RES/reaper-menu.ini"
INI="$RES/reaper.ini"
T32=$(awk '/^\[/{s=($0=="[Floating toolbar 32]")} s && /^item_/{n++} END{print n+0}' "$MENU" 2>/dev/null)
if [ "$SETUP" != own ] && [ "${T32:-0}" = "0" ] && [ -f "$INI" ] && ! grep -q '^toolbar:main=' "$INI"; then
  if ! grep -qF "[Floating toolbar 32]" "$MENU" 2>/dev/null; then
    touch "$MENU"
    printf '[Floating toolbar 32]\ncustomized=1\n\n' | cat - "$MENU" 2>/dev/null > "$TD/flow_menu.ini" && cp -f "$TD/flow_menu.ini" "$MENU"
  fi
  awk '{print} $0=="[REAPER]" && !d {print "toolbar:main=43"; d=1}' "$INI" > "$TD/flow_reaper.ini" && cp -f "$TD/flow_reaper.ini" "$INI"
  echo "✓ Toolbar: IYLAV toolbar at the top of the window, nothing above the track panels"
fi

# track panel width: narrower track panels, more room for the timeline (IYLAV default, only on a new setup)
if [ "$SETUP" != own ] && [ -f "$INI" ] && ! grep -q '^leftpanewid=' "$INI"; then
  awk '{print} $0=="[REAPER]" && !d {print "leftpanewid=279"; d=1}' "$INI" > "$TD/flow_reaper.ini" && cp -f "$TD/flow_reaper.ini" "$INI"
  echo "✓ Track panels: IYLAV width (more room for the timeline)"
fi

# one-time setup at the next REAPER start (the Console removes this line itself)
STARTUP="$RES/Scripts/__startup.lua"
MARK="-- Console_Install (one-time)"
if ! grep -qF -e "$MARK" "$STARTUP" 2>/dev/null; then
  printf '\n%s\ndofile(reaper.GetResourcePath() .. "/Scripts/Console/Console_Install.lua")\n' "$MARK" >> "$STARTUP"
fi

[ "$SETUP" = own ] || grep -qF "[Main toolbar]" "$RES/reaper-menu.ini" 2>/dev/null || echo "✓ IYLAV main toolbar is added at the first REAPER start"

echo "✓ Console copied to:"
echo "  $DEST"
echo ""
echo "Now start REAPER. The Console finishes its setup automatically and shows a summary."
echo ""
read -r -p "Press Enter to close… " _
