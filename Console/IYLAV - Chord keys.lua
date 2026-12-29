-- IYLAV – Chord keys: one finger = one chord on the MIDI editor's track (or the selected track).
-- Toolbar button / shortcut. The Console engine does the switching (IYLAV – Chord Play in the input FX chain,
-- key of the editor's notes or the key chosen in the Chord box panel) and lights the button.
-- Hungarian messages when the user chose HU (lang_lib)
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
local ed = reaper.MIDIEditor_GetActive()
local take = ed and reaper.MIDIEditor_GetTake(ed)
local tr
if take and reaper.ValidatePtr(take, "MediaItem_Take*") then tr = reaper.GetMediaItemTake_Track(take) end
tr = tr or reaper.GetSelectedTrack(0, 0)
if not tr then
  reaper.MB("Select a track or open a MIDI item first.", "IYLAV – Chord keys", 0)
  return
end
reaper.SetExtState("Console", "chordkeys_req", reaper.GetTrackGUID(tr), false)
