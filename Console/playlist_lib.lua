-- playlist_lib.lua  –  Pro Tools style playlists on REAPER 7 fixed item lanes
-- One playlist = one fixed lane of the track. Exactly one playlist plays (C_LANEPLAYS = 1); the others are kept
-- (hidden when the lanes are collapsed). "Show all playlists" opens the lanes for comping (REAPER's swipe comping).
local P = {}

local function lanes(tr) return math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES") + 0.5) end
local function fixed(tr) return reaper.GetMediaTrackInfo_Value(tr, "I_FREEMODE") == 2 end
function P.name(tr, i)
  local ok, n = reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. i, "", false)
  return (ok and n ~= "") and n or ("Playlist " .. (i + 1))
end
local function setname(tr, i, n) reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. i, n, true) end
-- the playlist that plays now (first lane that plays), or 0
function P.current(tr)
  if not fixed(tr) then return 0 end
  for i = 0, lanes(tr) - 1 do
    if reaper.GetMediaTrackInfo_Value(tr, "C_LANEPLAYS:" .. i) > 0 then return i end
  end
  return 0
end
function P.count(tr) return fixed(tr) and lanes(tr) or 1 end
function P.list(tr)
  local t = {}
  for i = 0, P.count(tr) - 1 do t[#t + 1] = { i = i, name = fixed(tr) and P.name(tr, i) or "Main" } end
  return t
end
local function play_only(tr, k)
  for i = 0, lanes(tr) - 1 do reaper.SetMediaTrackInfo_Value(tr, "C_LANEPLAYS:" .. i, i == k and 1 or 0) end
end
-- the track becomes a fixed-lane track (its items go to lane 0, "Main"); lanes collapsed (Pro Tools look)
local function ensure(tr)
  if fixed(tr) then return end
  reaper.SetMediaTrackInfo_Value(tr, "I_FREEMODE", 2)
  reaper.UpdateTimeline()
  if lanes(tr) < 1 then reaper.SetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES", 1) end
  setname(tr, 0, "Main")
  play_only(tr, 0)
  reaper.SetMediaTrackInfo_Value(tr, "C_LANESCOLLAPSED", 1)
end
local function items_on(tr, k)
  local t = {}
  for j = 0, reaper.CountTrackMediaItems(tr) - 1 do
    local it = reaper.GetTrackMediaItem(tr, j)
    if math.floor(reaper.GetMediaItemInfo_Value(it, "I_FIXEDLANE") + 0.5) == k then t[#t + 1] = it end
  end
  return t
end
local function unique(tr, base)
  local n, name = 1, base
  local function taken(x) for _, p in ipairs(P.list(tr)) do if p.name == x then return true end end end
  while taken(name) do n = n + 1; name = base .. " " .. n end
  return name
end

function P.new(tr, dup)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  ensure(tr)
  local cur, n = P.current(tr), lanes(tr)
  reaper.SetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES", n + 1)
  if dup then
    for _, it in ipairs(items_on(tr, cur)) do
      local _, ch = reaper.GetItemStateChunk(it, "", false)
      ch = ch:gsub("\nIGUID [^\n]*", ""):gsub("\nGUID [^\n]*", "")         -- new GUIDs for the copies
      local ni = reaper.AddMediaItemToTrack(tr)
      reaper.SetItemStateChunk(ni, ch, false)
      reaper.SetMediaItemInfo_Value(ni, "I_FIXEDLANE", n)
    end
  end
  setname(tr, n, unique(tr, dup and (P.name(tr, cur) .. " copy") or ("Playlist " .. (n + 1))))
  play_only(tr, n)
  reaper.PreventUIRefresh(-1)
  reaper.UpdateTimeline()
  reaper.Undo_EndBlock(dup and "Console: duplicate playlist" or "Console: new playlist", -1)
end

function P.switch(tr, k)
  if not fixed(tr) then return end
  reaper.Undo_BeginBlock(); play_only(tr, k); reaper.UpdateTimeline(); reaper.Undo_EndBlock("Console: switch playlist", -1)
end

function P.rename(tr)
  ensure(tr)
  local k = P.current(tr)
  local ok, s = reaper.GetUserInputs("Console – rename playlist", 1, "Playlist name:,extrawidth=120", P.name(tr, k))
  if ok and s ~= "" then
    reaper.Undo_BeginBlock(); setname(tr, k, s); reaper.UpdateTimeline(); reaper.Undo_EndBlock("Console: rename playlist", -1)
  end
end

function P.delete(tr)
  if not fixed(tr) or lanes(tr) < 2 then return end
  local k = P.current(tr)
  local its = items_on(tr, k)
  if #its > 0 and reaper.MB("Delete the playlist '" .. P.name(tr, k) .. "' with its " .. #its .. " item(s)?\n(Edit > Undo brings it back.)",
    "Console – playlists", 1) ~= 1 then return end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for _, it in ipairs(its) do reaper.DeleteTrackMediaItem(tr, it) end
  local n = lanes(tr)
  local names = {}
  for i = 0, n - 1 do names[i] = P.name(tr, i) end
  for j = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do                 -- the lanes below move up by one
    local it = reaper.GetTrackMediaItem(tr, j)
    local l = math.floor(reaper.GetMediaItemInfo_Value(it, "I_FIXEDLANE") + 0.5)
    if l > k then reaper.SetMediaItemInfo_Value(it, "I_FIXEDLANE", l - 1) end
  end
  reaper.SetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES", n - 1)
  for i = k, n - 2 do setname(tr, i, names[i + 1]) end
  play_only(tr, math.max(0, k - 1))
  reaper.PreventUIRefresh(-1)
  reaper.UpdateTimeline()
  reaper.Undo_EndBlock("Console: delete playlist", -1)
end

-- all playlists visible (lanes open: swipe across them to comp) / only the playing one
function P.show_all(tr, on)
  ensure(tr)
  reaper.Undo_BeginBlock()
  reaper.SetMediaTrackInfo_Value(tr, "C_LANESCOLLAPSED", on and 0 or 1)
  reaper.UpdateTimeline(); reaper.TrackList_AdjustWindows(false)
  reaper.Undo_EndBlock(on and "Console: show all playlists" or "Console: show the playing playlist", -1)
end
function P.shown(tr) return fixed(tr) and reaper.GetMediaTrackInfo_Value(tr, "C_LANESCOLLAPSED") == 0 end

-- ------------------------------------------------------------------ loop recording: every pass = a new playlist
-- (Pro Tools "loop record to playlists"). On: record-armed tracks become fixed-lane tracks whose new recordings add a
-- lane at the bottom that plays alone (no auto-comp), REAPER's "new recording adds lanes" option is set, repeat is on.
-- After each recording the new lanes are named "<track> Take 1, 2 …". The setting is global (ExtState loop_pl).
local LANE_FLAGS = 2 | 4 | 16           -- do not auto-comp · new lanes play exclusively · add new recording at bottom
local function run_named(name)
  local sec = reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(0) or 0
  local i = 0
  while true do
    local cid = reaper.kbd_enumerateActions(sec, i)
    if not cid or cid == 0 then return false end
    if reaper.kbd_getTextFromCmd(cid, sec) == name then reaper.Main_OnCommand(cid, 0); return true end
    i = i + 1
  end
end
function P.loop_on() return reaper.GetExtState("Console", "loop_pl") == "1" end
local function prepare(tr)
  ensure(tr)
  local _, cs = reaper.GetSetMediaTrackInfo_String(tr, "C_LANESETTINGS", "", false)
  local v = tonumber(cs) or 0
  if (v & LANE_FLAGS) ~= LANE_FLAGS then reaper.GetSetMediaTrackInfo_String(tr, "C_LANESETTINGS", tostring(v | LANE_FLAGS), true) end
end
function P.loop_toggle()
  local on = not P.loop_on()
  reaper.SetExtState("Console", "loop_pl", on and "1" or "0", true)
  if on then
    reaper.Undo_BeginBlock()
    run_named("Options: New recording adds lanes (new lanes play exclusively)")
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 then prepare(tr) end
    end
    reaper.GetSetRepeat(1)
    reaper.UpdateTimeline()
    reaper.Undo_EndBlock("Console: loop recording to playlists on", -1)
    local a, b = reaper.GetSet_LoopTimeRange(false, true, 0, 0, false)
    if b - a < 0.1 then
      reaper.MB("Loop recording to playlists is on.\n\nSelect the part to record in the ruler (loop range), arm the tracks and press record: "
        .. "every pass becomes a new playlist (Take 1, Take 2 …). Comp afterwards with 'Show all playlists'.", "Console – playlists", 0)
    end
  end
end
-- engine tick: keep armed tracks prepared, name the new lanes after a recording
local was_rec = false
function P.tick()
  if not P.loop_on() then was_rec = false; return end
  local rec = (reaper.GetPlayState() & 4) == 4
  if not rec then
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 then
        if not fixed(tr) then prepare(tr)
        else
          local _, cs = reaper.GetSetMediaTrackInfo_String(tr, "C_LANESETTINGS", "", false)
          if ((tonumber(cs) or 0) & LANE_FLAGS) ~= LANE_FLAGS then prepare(tr) end
        end
      end
    end
  end
  if was_rec and not rec then
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      if fixed(tr) then
        local _, tn = reaper.GetTrackName(tr)
        local takes = 0
        for l = 0, lanes(tr) - 1 do
          local ok, n = reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. l, "", false)
          if ok and n:match(" Take %d+$") then takes = takes + 1 end
        end
        for l = 0, lanes(tr) - 1 do
          local ok, n = reaper.GetSetMediaTrackInfo_String(tr, "P_LANENAME:" .. l, "", false)
          if (not ok or n == "") and #items_on(tr, l) > 0 then
            takes = takes + 1
            setname(tr, l, tn .. " Take " .. takes)
          end
        end
      end
    end
    reaper.UpdateTimeline()
  end
  was_rec = rec
end

-- ------------------------------------------------------------------ Pro Tools style comping helpers
-- Copy selection to the main playlist (Pro Tools: Ctrl+Option+V / the ▲ on a playlist lane): the selected items
-- (or their part inside the time selection) are copied onto the playlist that plays, replacing what was there.
local function cut_range(tr, lane, a, b)
  for j = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do
    local it = reaper.GetTrackMediaItem(tr, j)
    if math.floor(reaper.GetMediaItemInfo_Value(it, "I_FIXEDLANE") + 0.5) == lane then
      local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
      local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
      if e > a + 1e-9 and p < b - 1e-9 then
        local mid = it
        if p < a then mid = reaper.SplitMediaItem(it, a) or it end
        local pe = reaper.GetMediaItemInfo_Value(mid, "D_POSITION") + reaper.GetMediaItemInfo_Value(mid, "D_LENGTH")
        if pe > b then reaper.SplitMediaItem(mid, b) end
        local mp = reaper.GetMediaItemInfo_Value(mid, "D_POSITION")
        if mp >= a - 1e-9 and mp < b then reaper.DeleteTrackMediaItem(tr, mid) end
      end
    end
  end
end
function P.promote()
  local ts0, ts1 = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  local n = reaper.CountSelectedMediaItems(0)
  if n == 0 then
    reaper.MB("Select the part of a playlist to use: click its item on an open playlist (Show all playlists), or drag a time selection over it and click the item.", "Console – playlists", 0)
    return
  end
  local jobs = {}
  for i = 0, n - 1 do
    local it = reaper.GetSelectedMediaItem(0, i)
    local tr = reaper.GetMediaItem_Track(it)
    if fixed(tr) then
      local lane = math.floor(reaper.GetMediaItemInfo_Value(it, "I_FIXEDLANE") + 0.5)
      local tgt = P.current(tr)
      if lane ~= tgt then
        local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
        local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
        local a, b = p, e
        if ts1 - ts0 > 0.001 then a, b = math.max(p, ts0), math.min(e, ts1) end
        if b > a then jobs[#jobs + 1] = { tr = tr, it = it, a = a, b = b, tgt = tgt } end
      end
    end
  end
  if #jobs == 0 then
    reaper.MB("The selected items are already on the playing playlist (or not on a playlist track).", "Console – playlists", 0) return
  end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  for _, j in ipairs(jobs) do
    cut_range(j.tr, j.tgt, j.a, j.b)
    local _, ch = reaper.GetItemStateChunk(j.it, "", false)
    ch = ch:gsub("\nIGUID [^\n]*", ""):gsub("\nGUID [^\n]*", "")
    local ni = reaper.AddMediaItemToTrack(j.tr)
    reaper.SetItemStateChunk(ni, ch, false)
    reaper.SetMediaItemInfo_Value(ni, "I_FIXEDLANE", j.tgt)
    -- trim the copy to the range: move the start, shift every take's source offset by the same amount
    local p = reaper.GetMediaItemInfo_Value(ni, "D_POSITION")
    if j.a > p then
      for t = 0, reaper.CountTakes(ni) - 1 do
        local tk = reaper.GetTake(ni, t)
        if tk then
          local r = reaper.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE")
          reaper.SetMediaItemTakeInfo_Value(tk, "D_STARTOFFS", reaper.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS") + (j.a - p) * r)
        end
      end
    end
    reaper.SetMediaItemInfo_Value(ni, "D_POSITION", j.a)
    reaper.SetMediaItemInfo_Value(ni, "D_LENGTH", j.b - j.a)
    -- short crossfades at the edges so the cut does not click
    reaper.SetMediaItemInfo_Value(ni, "D_FADEINLEN", 0.005); reaper.SetMediaItemInfo_Value(ni, "D_FADEOUTLEN", 0.005)
    reaper.SetMediaItemSelected(ni, false)
  end
  reaper.PreventUIRefresh(-1); reaper.UpdateArrange()
  reaper.Undo_EndBlock("Console: copy selection to the main playlist", -1)
end
-- rating: 1–5 stars at the end of the playlist name ("Vox Take 3 ★★★★")
function P.rate(tr, stars)
  if not fixed(tr) then return end
  local k = P.current(tr)
  local base = P.name(tr, k):gsub("%s*★+$", "")
  reaper.Undo_BeginBlock()
  setname(tr, k, stars > 0 and (base .. " " .. string.rep("★", stars)) or base)
  reaper.UpdateTimeline(); reaper.Undo_EndBlock("Console: rate playlist", -1)
end
function P.stars(tr, i) local n = P.name(tr, i):match("(★+)$"); return n and utf8.len(n) or 0 end
-- previous / next playlist (the strip buttons and the keys)
function P.step(tr, d)
  if not fixed(tr) or lanes(tr) < 2 then return end
  P.switch(tr, (P.current(tr) + d) % lanes(tr))
end

-- the menu (gfx.showmenu at the mouse); used by the Console Mixer and the "IYLAV - Playlists" action
function P.menu(tr, showmenu)
  local items, acts = {}, {}
  local cur = P.current(tr)
  local list = P.list(tr)
  local _, tn = reaper.GetTrackName(tr)
  items[#items + 1] = "#PLAYLISTS – " .. tn:gsub("[|!#<>&]", ""); acts[#acts + 1] = false
  for _, p in ipairs(list) do
    items[#items + 1] = (p.i == cur and "!" or "") .. p.name:gsub("[|!#<>&]", ""); acts[#acts + 1] = function() P.switch(tr, p.i) end
  end
  items[#items + 1] = ""
  items[#items + 1] = "New playlist (empty, for a new take)"; acts[#acts + 1] = function() P.new(tr, false) end
  items[#items + 1] = "Duplicate this playlist"; acts[#acts + 1] = function() P.new(tr, true) end
  items[#items + 1] = "Rename this playlist…"; acts[#acts + 1] = function() P.rename(tr) end
  items[#items + 1] = (#list > 1 and "" or "#") .. "Delete this playlist…"; acts[#acts + 1] = function() P.delete(tr) end
  items[#items + 1] = ""
  items[#items + 1] = (P.shown(tr) and "!" or "") .. "Show all playlists (comp: swipe across them)"; acts[#acts + 1] = function() P.show_all(tr, not P.shown(tr)) end
  items[#items + 1] = (P.loop_on() and "!" or "") .. "Loop recording: every pass = a new playlist"; acts[#acts + 1] = function() P.loop_toggle() end
  items[#items + 1] = ""
  items[#items + 1] = "Copy selection to the main playlist (Ctrl+Option+V)"; acts[#acts + 1] = function() P.promote() end
  local st = fixed(tr) and P.stars(tr, cur) or 0
  for k = 1, 5 do
    items[#items + 1] = (k == 1 and ">Rate this playlist|" or "") .. (st == k and "!" or "") .. string.rep("★", k) .. (k == 5 and "|<No rating" or "")
    acts[#acts + 1] = function() P.rate(tr, k) end
  end
  acts[#acts + 1] = function() P.rate(tr, 0) end
  local r = (showmenu or gfx.showmenu)(table.concat(items, "|"))
  if r > 0 and acts[r] then acts[r]() end
end

return P
