-- IYLAV – Step sequencer: switches the MIDI editor between the piano roll and the step grid (toolbar button / shortcut).
local _, _, sec, cmd = reaper.get_action_context()
local on = reaper.GetExtState("Console", "steps_on") ~= "1"
reaper.SetExtState("Console", "steps_on", on and "1" or "0", true)
reaper.SetToggleCommandState(sec, cmd, on and 1 or 0)
reaper.RefreshToolbar2(sec, cmd)
