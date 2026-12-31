#!/bin/sh
# Installs a new REAPER that has passed IYLAV's compatibility check. Started by the Console (Updates menu) just before it asks REAPER to quit:
#   reaper_update.sh <version e.g. 7.87>
# 1. downloads the official macOS installer from reaper.fm (reaper<ver>_universal.dmg) – nothing is sent but the request
# 2. waits until REAPER has quit, mounts the disk image, replaces the REAPER.app it was started from (or /Applications)
# 3. opens REAPER again. If anything fails, the old REAPER stays as it was and is opened again.
# Log: ~/Reaper/Console/reaper_update.log
trap '' HUP TERM INT
VER="$1"
LOG="$HOME/Reaper/Console/reaper_update.log"
mkdir -p "$HOME/Reaper/Console" 2>/dev/null
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
RPID=$PPID
APP=$(ps -o comm= -p "$RPID" 2>/dev/null | sed 's#/Contents/MacOS/.*##')
case "$APP" in
  *.app) ;;
  *) L=$(ps -axo pid=,comm= | grep '/REAPER.app/Contents/MacOS/REAPER$' | head -1)
     RPID=$(echo "$L" | awk '{print $1}'); APP=$(echo "$L" | sed 's#^ *[0-9]* *##; s#/Contents/MacOS/.*##') ;;
esac
[ -n "$APP" ] && [ -d "$APP" ] || APP="/Applications/REAPER.app"
reopen() { if [ -d "$APP" ]; then open "$APP"; else open -b com.cockos.reaper; fi; }
case "$VER" in [0-9]*.[0-9]*) ;; *) log "bad version '$VER'"; exit 0 ;; esac
MAJ=${VER%%.*}; NUM=$(echo "$VER" | tr -d '.')
URL="https://www.reaper.fm/files/$MAJ.x/reaper${NUM}_universal.dmg"
T=$(mktemp -d /tmp/flowreaper.XXXXXX) || { log "no temp dir"; exit 0; }
log "REAPER $VER: downloading $URL"
if ! curl --proto =https --proto-redir =https -fsSL --max-time 600 "$URL" -o "$T/reaper.dmg"; then
  log "download failed – REAPER not changed"; rm -rf "$T"; exit 0
fi
log "downloaded ($(du -h "$T/reaper.dmg" | awk '{print $1}')); waiting for REAPER (pid $RPID) to quit"
i=0
while [ -n "$RPID" ] && kill -0 "$RPID" 2>/dev/null; do
  sleep 0.5; i=$((i + 1))
  if [ $i -gt 1200 ]; then log "REAPER did not quit in 10 minutes – not updating"; rm -rf "$T"; exit 0; fi
done
sleep 1
MNT="$T/mnt"; mkdir -p "$MNT"
if ! hdiutil attach -nobrowse -noautoopen -quiet -mountpoint "$MNT" "$T/reaper.dmg"; then
  log "could not open the disk image – REAPER not changed"; reopen; rm -rf "$T"; exit 0
fi
NEW=$(ls -d "$MNT"/REAPER*.app 2>/dev/null | head -1)
if [ -z "$NEW" ] || [ ! -x "$NEW/Contents/MacOS/REAPER" ]; then
  log "no REAPER.app in the disk image – REAPER not changed"; hdiutil detach -quiet "$MNT"; reopen; rm -rf "$T"; exit 0
fi
# the new REAPER must be signed by the same developer as the one that is installed now, and unchanged since
team() { codesign -dv --verbose=2 "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p' | grep -v 'not set' | head -1; }
T_OLD=$(team "$APP"); T_NEW=$(team "$NEW"); BAD=""
codesign --verify --deep --strict "$NEW" 2>>"$LOG" || BAD="its signature is not valid"
[ -n "$T_NEW" ] || BAD="${BAD:-it has no developer signature}"
[ -z "$T_OLD" ] || [ "$T_OLD" = "$T_NEW" ] || BAD="${BAD:-it is signed by another developer ($T_NEW instead of $T_OLD)}"
if [ -z "$BAD" ] && [ -z "$T_OLD" ]; then spctl --assess --type execute "$NEW" 2>>"$LOG" || BAD="macOS does not accept it"; fi
if [ -n "$BAD" ]; then
  log "REAPER $VER NOT installed: $BAD – the old REAPER stays"
  hdiutil detach -quiet "$MNT"; rm -rf "$T"
  osascript -e 'display alert "IYLAV – REAPER update" message "The downloaded REAPER was not installed: its signature could not be confirmed. Your REAPER was not changed."' >/dev/null 2>&1 &
  reopen; exit 0
fi
log "signature ok (developer $T_NEW)"
# replace: the old app is kept until the new one is in place
if ditto "$NEW" "$T/REAPER.app" && rm -rf "$APP.flow-old" && mv "$APP" "$APP.flow-old" && mv "$T/REAPER.app" "$APP"; then
  rm -rf "$APP.flow-old"
  log "REAPER $VER installed into $APP"
else
  [ -d "$APP" ] || mv "$APP.flow-old" "$APP" 2>/dev/null
  log "could not replace $APP (permissions?) – the old REAPER stays"
fi
hdiutil detach -quiet "$MNT"
rm -rf "$T"
reopen
log "REAPER opened again"
