-- IYLAV - Folder open-close: double-click on a folder track's panel in the track view closes the folder (its tracks are hidden), another
-- one opens it. REAPER's own folder state; the installer puts it on the double-click once, when nothing of
-- the user's is there. On any other track nothing happens, as with REAPER's own setting.
local mx, my = reaper.GetMousePosition()
local tr = reaper.GetTrackFromPoint(mx, my) or reaper.GetLastTouchedTrack()
if not tr or tr == reaper.GetMasterTrack(0) or reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") ~= 1 then reaper.defer(function() end) return end
local shut = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERCOMPACT") > 0.5
-- REAPER can leave the tracks of a closed folder as thin lines: "Do not display tracks in folder when folder is fully collapsed" hides them
if not shut and reaper.GetToggleCommandState(42699) == 0 and (reaper.kbd_getTextFromCmd(42699, 0) or ""):lower():find("folder", 1, true) then reaper.Main_OnCommand(42699, 0) end
reaper.Undo_BeginBlock2(0)
reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERCOMPACT", shut and 0 or 2)
reaper.TrackList_AdjustWindows(false)
reaper.Undo_EndBlock2(0, shut and "IYLAV: open folder" or "IYLAV: close folder", -1)
