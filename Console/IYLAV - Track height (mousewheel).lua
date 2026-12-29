-- IYLAV - Track height: Option (Alt) + mouse wheel over a track (TCP or arrange) makes that track taller / shorter.
-- Bound by the installer to Alt+Mousewheel in the main section. Over empty space it zooms all tracks vertically,
-- like REAPER's default.
local _, _, _, _, _, _, val = reaper.get_action_context()
if not val or val == 0 then return end
if reaper.GetExtState("Console", "alt_wheel_ok") ~= "1" then reaper.SetExtState("Console", "alt_wheel_ok", "1", true) end
local x, y = reaper.GetMousePosition()
local tr = reaper.GetTrackFromPoint(x, y)
if not tr then
  reaper.Main_OnCommand(val > 0 and 40111 or 40112, 0)   -- View: zoom in / out vertically
  return
end
local h = reaper.GetMediaTrackInfo_Value(tr, "I_TCPH")
if h <= 0 then h = 60 end
local steps = math.max(1, math.floor(math.abs(val) / 120 + 0.5))
local f = (val > 0) and (1.18 ^ steps) or (1 / (1.18 ^ steps))
local nh = math.floor(math.max(24, math.min(1200, h * f)) + 0.5)
if nh == math.floor(h) then nh = nh + (val > 0 and 2 or -2) end
reaper.PreventUIRefresh(1)
reaper.SetMediaTrackInfo_Value(tr, "I_HEIGHTOVERRIDE", math.max(24, nh))
reaper.TrackList_AdjustWindows(false)
reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
