#!/bin/sh
# Restarts REAPER: waits until it has quit (max 10 minutes – if you cancel the quit, it gives up), then opens it again.
# Started in the background by the Console just before it asks REAPER to quit. Log: ~/Reaper/Console/restart.log
trap '' HUP TERM INT
LOG="$HOME/Reaper/Console/restart.log"
mkdir -p "$HOME/Reaper/Console" 2>/dev/null
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
# REAPER's process: our parent (the Console starts this script), or the running REAPER.app
RPID=$PPID
APP=$(ps -o comm= -p "$RPID" 2>/dev/null | sed 's#/Contents/MacOS/.*##')
case "$APP" in
  *.app) ;;
  *) L=$(ps -axo pid=,comm= | grep '/REAPER.app/Contents/MacOS/REAPER$' | head -1)
     RPID=$(echo "$L" | awk '{print $1}'); APP=$(echo "$L" | sed 's#^ *[0-9]* *##; s#/Contents/MacOS/.*##') ;;
esac
[ -n "$RPID" ] || { log "REAPER process not found – not restarting"; exit 0; }
log "waiting for REAPER (pid $RPID, $APP) to quit"
i=0
while kill -0 "$RPID" 2>/dev/null; do
  sleep 0.5; i=$((i + 1))
  if [ $i -gt 1200 ]; then log "REAPER did not quit in 10 minutes – not restarting"; exit 0; fi
done
sleep 1
if [ -n "$APP" ] && [ -d "$APP" ]; then open "$APP"; R=$?; else open -b com.cockos.reaper; R=$?; fi
log "REAPER quit after $((i / 2)) s; opened again (exit $R)"
