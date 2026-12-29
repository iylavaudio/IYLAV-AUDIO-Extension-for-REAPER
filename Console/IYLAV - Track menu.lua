-- IYLAV - Track menu: IYLAV's track functions for the selected track, right at the mouse in REAPER's track view
-- (Cmd + double-click on a track's panel; or put this action into the panel's right-click menu:
-- Options > Customize menus/toolbars > Track control panel context).
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local HU = false
do local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then HU = true
    local mb = reaper.MB; reaper.MB = function(m, t, k) return mb(LG.trmb and LG.trmb(m) or m, t, k) end end end
local function H(en, hu) return HU and hu or en end
-- the track under the mouse, else the last touched / first selected one
local mx, my = reaper.GetMousePosition()
local tr = reaper.GetTrackFromPoint(mx, my) or reaper.GetLastTouchedTrack() or reaper.GetSelectedTrack(0, 0)
if not tr or tr == reaper.GetMasterTrack(0) then
  reaper.MB(H("Click a track first.", "Előbb kattints egy sávra."), "IYLAV – Track menu", 0) return
end
local nsel, items = reaper.CountSelectedTracks(0), reaper.CountSelectedMediaItems(0)
local others = nsel - (reaper.IsTrackSelected(tr) and 1 or 0)
local function run(file)
  local id = reaper.AddRemoveReaScript(true, 0, dir .. file, true)
  if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
end
local _, name = reaper.GetTrackName(tr)
local M = {}
local function add(en, hu, fn, off) M[#M + 1] = { (off and "#" or "") .. H(en, hu), fn } end
local function sep() M[#M][1] = M[#M][1] .. "|" end
add(name:gsub("[|!#<>&]", ""), name:gsub("[|!#<>&]", ""), nil, true); sep()
add("Phase align the other selected tracks to this one…" .. (others < 1 and "  (select them too)" or ""), "A többi kijelölt sáv fázisigazítása ehhez…" .. (others < 1 and "  (jelöld ki azokat is)" or ""), function()
  reaper.SetExtState("Console", "phase_ref", reaper.GetTrackGUID(tr), false)
  if not reaper.IsTrackSelected(tr) then reaper.SetTrackSelected(tr, true) end
  run("IYLAV - Phase align.lua") end, others < 1); sep()
add("Backing Track – a band that follows you…", "Backing Track – zenekar, amely hozzád igazodik…", function() run("IYLAV - Backing Track.lua") end)
add("Playlists…", "Playlistek…", function() run("IYLAV - Playlists.lua") end)
add("Name tracks from audio…", "Sávnevek a hang alapján…", function() run("IYLAV - Name tracks from audio.lua") end)
add("Vocal Auto-Level…", "Ének automatikus szintezése…", function() run("IYLAV - Vocal Auto-Level.lua") end); sep()
local no = items < 1
local need = no and H("  (select an audio item)", "  (jelölj ki egy audio elemet)") or ""
add("Waveform edit…" .. need, "Hullámforma szerkesztése…" .. need, function() run("IYLAV - Waveform edit.lua") end, no)
add("Audio to MIDI…" .. need, "Hangból MIDI…" .. need, function() run("IYLAV - Audio to MIDI.lua") end, no)
add("Chord extraction…" .. need, "Akkordfelismerés…" .. need, function() run("IYLAV - Chord extraction.lua") end, no)
add("Stem separation…" .. need, "Sávszétválasztás…" .. need, function() run("IYLAV - Stem separation.lua") end, no)
add("Tempo Tool…" .. need, "Tempo Tool…" .. need, function() run("IYLAV - Tempo Tool.lua") end, no)
local s = {}; for _, m in ipairs(M) do s[#s + 1] = m[1] end
gfx.init("IYLAV – Track menu", 1, 1, 0, mx, my)
if reaper.JS_Window_Find then
  local h = reaper.JS_Window_Find("IYLAV – Track menu", true)
  if h then reaper.JS_Window_SetOpacity(h, "ALPHA", 0) end
end
gfx.x, gfx.y = 0, 0
local c = gfx.showmenu(table.concat(s, "|"))
gfx.quit()
if c > 0 and M[c] and M[c][2] then M[c][2]() end
