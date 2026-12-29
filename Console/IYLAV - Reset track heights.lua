-- IYLAV - Reset track heights: every track back to the default height – undoes Option + wheel, the zoomed
-- editor view (Option + double-click) and REAPER's own vertical zoom. With several tracks selected: only those.
-- Uses REAPER's "View: Toggle track zoom to default height" (found by name, so it works in every REAPER language
-- where the action list is English internally).
reaper.DeleteExtState("Console", "azoom_state", false)

local function find_action(name)
  local sec = reaper.SectionFromUniqueID(0)
  local i = 0
  while true do
    local id = reaper.kbd_enumerateActions(sec, i)
    if not id or id == 0 then return nil end
    if reaper.kbd_getTextFromCmd(id, sec) == name then return id end
    i = i + 1
  end
end

local all = {}
for i = 0, reaper.CountTracks(0) - 1 do all[#all + 1] = reaper.GetTrack(0, i) end
local sel = {}
for i = 0, reaper.CountSelectedTracks(0) - 1 do sel[#sel + 1] = reaper.GetSelectedTrack(0, i) end
local targets = (#sel > 1) and sel or all

reaper.Undo_BeginBlock2(0)
reaper.PreventUIRefresh(1)
-- 1. our own height overrides off
for _, tr in ipairs(targets) do
  if reaper.GetMediaTrackInfo_Value(tr, "B_HEIGHTLOCK") == 0 then reaper.SetMediaTrackInfo_Value(tr, "I_HEIGHTOVERRIDE", 0) end
end
-- 2. REAPER's vertical zoom: the default height for the target tracks
local id = find_action("View: Toggle track zoom to default height")
if id then
  for _, tr in ipairs(all) do reaper.SetTrackSelected(tr, false) end
  for _, tr in ipairs(targets) do reaper.SetTrackSelected(tr, true) end
  if reaper.GetToggleCommandState(id) == 1 then reaper.Main_OnCommand(id, 0) end   -- it is a toggle: start from "off"
  reaper.Main_OnCommand(id, 0)
  for _, tr in ipairs(all) do reaper.SetTrackSelected(tr, false) end
  for _, tr in ipairs(sel) do reaper.SetTrackSelected(tr, true) end
end
reaper.TrackList_AdjustWindows(false)
reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
reaper.Undo_EndBlock2(0, "IYLAV: reset track heights", -1)
