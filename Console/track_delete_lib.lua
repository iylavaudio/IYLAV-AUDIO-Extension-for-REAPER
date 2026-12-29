-- track_delete_lib.lua – deleting tracks is REAPER's own action "Track: Remove tracks": REAPER keeps folders, sends and its undo step in order. Ours is only the question when a track holds items.
-- Used by the toolbar button and the finder ("IYLAV - Delete track.lua") and the strip menu of the Console.
local D = {}
local CMD = 40005
local function right_action()                     -- known by its name, too: a number may change in a newer REAPER
  if not reaper.kbd_getTextFromCmd then return true end
  local ok, nm = pcall(reaper.kbd_getTextFromCmd, CMD, reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(0) or nil)
  return not ok or not nm or nm == "" or nm:lower():find("remove tracks", 1, true) ~= nil
end
-- tr = that track only (what is selected stays selected); nil = the selected tracks. true = something was deleted
function D.delete(tr)
  local master = reaper.GetMasterTrack(0)
  if tr == master then return false end
  local sel = {}
  for i = 0, reaper.CountSelectedTracks(0) - 1 do sel[#sel + 1] = reaper.GetSelectedTrack(0, i) end
  local list = tr and { tr } or sel
  if #list == 0 then reaper.MB("Select the track(s) to delete first (click the track name).", "IYLAV – delete track", 0) return false end
  -- a folder goes with everything in it (REAPER 7.86, tried): that has to be said
  local gone, inside = {}, 0
  for _, t in ipairs(list) do gone[t] = true end
  for _, t in ipairs(list) do
    local d = reaper.GetMediaTrackInfo_Value(t, "I_FOLDERDEPTH")
    local i = math.floor(reaper.GetMediaTrackInfo_Value(t, "IP_TRACKNUMBER") + 0.5)          -- the next track, from 0
    while d >= 0.5 and i < reaper.CountTracks(0) do
      local c = reaper.GetTrack(0, i)
      if not gone[c] then gone[c] = true; inside = inside + 1 end
      d = d + reaper.GetMediaTrackInfo_Value(c, "I_FOLDERDEPTH"); i = i + 1
    end
  end
  local items = 0
  for t in pairs(gone) do items = items + reaper.CountTrackMediaItems(t) end
  if items > 0 or inside > 0 then
    local _, nm = reaper.GetTrackName(list[1])
    local what = #list == 1 and ('"' .. nm .. '"') or (#list .. " tracks")
    local msg = "Delete " .. what .. "?\n"
    if inside > 0 then msg = msg .. "\nThe tracks in the folder go too: " .. inside end
    if items > 0 then msg = msg .. "\nItems on them: " .. items end
    if reaper.MB(msg .. "\n\n(Edit > Undo brings it back.)", "IYLAV – delete track", 1) ~= 1 then return false end
  end
  local n = reaper.CountTracks(0)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)          -- asked for here: the track lock lets it through
  reaper.Undo_BeginBlock()
  if tr then reaper.SetOnlyTrackSelected(tr) end
  if right_action() then reaper.Main_OnCommand(CMD, 0)
  else for i = reaper.CountTracks(0) - 1, 0, -1 do local t = reaper.GetTrack(0, i); if gone[t] then reaper.DeleteTrack(t) end end end      -- the same tracks
  if tr then
    for _, t in ipairs(sel) do if t ~= tr and reaper.ValidatePtr2(0, t, "MediaTrack*") then reaper.SetTrackSelected(t, true) end end
  end
  reaper.Undo_EndBlock("IYLAV: delete track", -1)
  reaper.TrackList_AdjustWindows(false)
  return reaper.CountTracks(0) < n
end
return D
