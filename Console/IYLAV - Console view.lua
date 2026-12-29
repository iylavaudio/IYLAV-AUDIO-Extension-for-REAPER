-- IYLAV – Console view: the Console button of the top toolbar.
--   Two screens: opens / closes the Console (it opens on the second screen).
--   One screen: opens the Console as a window filling the main screen; when it is open, switches between
--   window and docked under the tracks (remembered).
local _, _, sec, cmd = reaper.get_action_context()
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local WL = dofile(dir .. "window_lib.lua")
reaper.SetExtState("Console", "view_cmd_id", tostring(cmd), false)
local alive = tonumber(reaper.GetExtState("ConsoleMixer", "alive_t")) or 0
local running = reaper.time_precise() - alive < 2
local nm = reaper.GetExtState("Console", "mixer_cmd")
local mixer = nm ~= "" and reaper.NamedCommandLookup("_" .. nm) or 0
local _, second = WL.monitors()
if not running then
  if mixer ~= 0 then reaper.Main_OnCommand(mixer, 0) end           -- opens in the remembered view
  reaper.SetToggleCommandState(sec, cmd, 1); reaper.RefreshToolbar2(sec, cmd)
elseif second then
  if mixer ~= 0 then reaper.Main_OnCommand(mixer, 0) end           -- two screens: close it
  reaper.SetToggleCommandState(sec, cmd, 0); reaper.RefreshToolbar2(sec, cmd)
else
  local m = reaper.GetExtState("Console", "single_mode") ~= "dock" and "dock" or "window"
  reaper.SetExtState("Console", "single_mode", m, true)
  reaper.SetExtState("Console", "view_cmd", m, false)              -- the running Console applies it
end
