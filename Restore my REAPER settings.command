#!/bin/sh
# IYLAV AUDIO – Extension for REAPER: puts REAPER's settings back as they were before IYLAV was installed (macOS).
# The files were saved at the first installation in REAPER's resource folder > "Before IYLAV". IYLAV itself stays installed.
# Nothing is deleted: the present settings are moved to "After IYLAV".
[ -n "$HOME" ] || exit 1
RES="$HOME/Library/Application Support/REAPER"; B="$RES/Before IYLAV"; A="$RES/After IYLAV"
end_() { echo ""; read -r -p "Press Enter to close… " _; exit "$1"; }
echo ""; echo "IYLAV AUDIO – put my REAPER settings back"; echo "========================================="; echo ""
[ -f "$B/saved.txt" ] || { echo "No saved settings were found:"; echo "  $B"; end_ 1; }
if pgrep -xiq reaper; then echo "REAPER is running. Please quit REAPER (Cmd+Q) and start this again."; end_ 1; fi
echo "Settings saved on $(head -1 "$B/saved.txt") are put back: preferences, menus and toolbars, key and mouse shortcuts, theme."
echo "Everything you changed in REAPER's preferences since then goes back, too (your audio device, for example)."
echo "Projects, plug-ins and IYLAV stay. The present settings are kept in \"After IYLAV\"."; echo ""
printf 'Go on? Type y and press Enter: '; read -r R
case "$R" in y|Y|yes|i|I|igen) ;; *) echo "Nothing was changed."; end_ 0 ;; esac
mkdir -p "$A" "$RES/Data/TheFlow" || end_ 1
for f in reaper.ini reaper-menu.ini reaper-kb.ini reaper-mouse.ini reaper-vkbmap.txt; do
  if [ -f "$RES/$f" ]; then mv -f "$RES/$f" "$A/$f" || { echo "Could not set $f aside – stopped."; end_ 1; }; fi
  if [ -f "$B/$f" ]; then
    if cp -f "$B/$f" "$RES/$f"; then echo "✓ $f"; else cp -f "$A/$f" "$RES/$f"; echo "Could not put $f back – stopped."; end_ 1; fi
  elif [ -f "$A/$f" ]; then echo "✓ $f (there was none before)"; fi
done
# from now on IYLAV leaves REAPER's settings alone; its setup runs once more at the next start to take that over
echo own > "$RES/Data/TheFlow/setup_choice.txt"
echo 1 > "$RES/Data/TheFlow/restored.txt"      # and the Console no longer opens by itself (setup_lib.lua)
S="$RES/Scripts/__startup.lua"; M="-- Console_Install (one-time)"
if [ -f "$RES/Scripts/Console/Console_Install.lua" ] && ! grep -qF -e "$M" "$S" 2>/dev/null; then
  printf '\n%s\ndofile(reaper.GetResourcePath() .. "/Scripts/Console/Console_Install.lua")\n' "$M" >> "$S"
fi
echo ""; echo "Done. Start REAPER."
echo "The Console no longer opens by itself. To open it: Actions > Show action list > Console_Mixer > Run."; end_ 0
