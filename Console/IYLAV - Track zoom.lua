-- IYLAV - Track zoom: Option (Alt) + double-click on a track (panel, item or empty lane) zooms REAPER's track view onto that track – its
-- audio fills the width, the track the height. Option + double-click again brings the view back. On a MIDI track it opens the MIDI editor.
-- Cutting, moving, fades and redrawing the waveform are REAPER's own editing.
local KEY = "azoom_state"
local function restore(st)
  local a, b, rest = st:match("^([%d%.%-e]+);([%d%.%-e]+);(.*)$")
  local h = {}
  for guid, v in (rest or ""):gmatch("([^=;]+)=(%-?%d+)") do h[guid] = tonumber(v) end
  reaper.PreventUIRefresh(1)
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local v = h[reaper.GetTrackGUID(t)]
    if v then reaper.SetMediaTrackInfo_Value(t, "I_HEIGHTOVERRIDE", v) end
  end
  reaper.TrackList_AdjustWindows(false)
  if a then reaper.GetSet_ArrangeView2(0, true, 0, 0, tonumber(a), tonumber(b)) end
  reaper.PreventUIRefresh(-1)
  reaper.Main_OnCommand(40913, 0)            -- Track: vertical scroll selected tracks into view
  reaper.DeleteExtState("Console", KEY, false)
  reaper.UpdateArrange()
end

local x, y = reaper.GetMousePosition()
-- a zoomed view belongs to its project tab: in another tab the kept state is dropped
local proj = tostring(reaper.EnumProjects(-1))
local st = reaper.GetExtState("Console", KEY)
if st ~= "" then
  local p, s = st:match("^(.-)|(.*)$")
  if p == proj then restore(s) return end
  reaper.DeleteExtState("Console", KEY, false)
end
local tr = reaper.GetTrackFromPoint(x, y)
local item = reaper.GetItemFromPoint(x, y, true)
if item then tr = reaper.GetMediaItem_Track(item) end
if not tr then return end
-- the items to show: the one under the mouse, or every item of the track
local items = {}
if item then items[1] = item
else for j = 0, reaper.CountTrackMediaItems(tr) - 1 do items[#items + 1] = reaper.GetTrackMediaItem(tr, j) end end
if #items == 0 then return end
local midi = true
for _, it in ipairs(items) do
  local tk = reaper.GetActiveTake(it)
  if not (tk and reaper.TakeIsMIDI(tk)) then midi = false; break end
end
if midi then
  reaper.SelectAllMediaItems(0, false)
  for _, it in ipairs(items) do reaper.SetMediaItemSelected(it, true) end
  reaper.Main_OnCommand(40153, 0)            -- Item: open in built-in MIDI editor
  return
end

-- remember the view: time range + every track's height override
local a, b = reaper.GetSet_ArrangeView2(0, false, 0, 0, 0, 0)
local parts = {}
for i = 0, reaper.CountTracks(0) - 1 do
  local t = reaper.GetTrack(0, i)
  parts[#parts + 1] = reaper.GetTrackGUID(t) .. "=" .. math.floor(reaper.GetMediaTrackInfo_Value(t, "I_HEIGHTOVERRIDE"))
end
reaper.SetExtState("Console", KEY, proj .. "|" .. string.format("%.6f;%.6f;", a, b) .. table.concat(parts, ";"), false)

local pos, last = math.huge, 0
for _, it in ipairs(items) do
  local p0 = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
  pos = math.min(pos, p0); last = math.max(last, p0 + reaper.GetMediaItemInfo_Value(it, "D_LENGTH"))
end
-- the height of the track view (js_ReaScriptAPI, shipped with IYLAV); without it a large default
local ah = 700
if reaper.JS_Window_FindChildByID then
  local arr = reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
  if arr then local ok, _, t, _, btm = reaper.JS_Window_GetClientRect(arr); if ok then ah = math.abs(btm - t) end end
end
reaper.PreventUIRefresh(1)
reaper.SetOnlyTrackSelected(tr)
reaper.SetMediaTrackInfo_Value(tr, "I_HEIGHTOVERRIDE", math.max(80, ah - 30))
reaper.TrackList_AdjustWindows(false)
local pad = (last - pos) * 0.03
reaper.GetSet_ArrangeView2(0, true, 0, 0, math.max(0, pos - pad), last + pad)
reaper.PreventUIRefresh(-1)
reaper.Main_OnCommand(40913, 0)              -- Track: vertical scroll selected tracks into view
reaper.UpdateArrange()
