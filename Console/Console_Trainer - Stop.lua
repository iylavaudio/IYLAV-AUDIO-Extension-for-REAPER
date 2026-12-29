-- Console TRAINER: stop and restore the original speed.
-- For a keyboard shortcut, toolbar button or MIDI footswitch (Actions list > Shortcut).
-- The Console engine runs the trainer; this only sends the command.
local raw = reaper.GetExtState("Console", "tr_cmd")
local n = tonumber(raw:match("^(%d+)|")) or 0
reaper.SetExtState("Console", "tr_cmd", (n + 1) .. "|stop", false)
