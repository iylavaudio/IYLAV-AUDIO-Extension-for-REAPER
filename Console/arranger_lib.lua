-- IYLAV – Arranger: song sections (REAPER regions) as blocks – duplicate, move, delete whole sections
-- across all tracks. REAPER's own actions move the time: items, envelopes, automation items,
-- markers, regions and tempo changes go along, in one undo step. Ours are the menu, the names, the numbers and the colours.
local A = {}

A.NAMES = { "Intro", "Verse", "Pre-chorus", "Chorus", "Post-chorus", "Bridge", "Solo", "Breakdown", "Drop", "Outro" }
local COL = { intro = { 90, 140, 200 }, verse = { 80, 170, 110 }, ["pre-chorus"] = { 200, 170, 70 }, chorus = { 220, 110, 60 },
  ["post-chorus"] = { 210, 140, 90 }, bridge = { 150, 100, 200 }, solo = { 200, 80, 140 }, breakdown = { 110, 110, 130 },
  drop = { 230, 70, 70 }, outro = { 90, 120, 160 } }

function A.colour_for(name)
  local base = (name or ""):lower():gsub("%s*%d+$", "")
  local c = COL[base]
  if not c then return 0 end
  return reaper.ColorToNative(c[1], c[2], c[3]) | 0x1000000
end

-- regions in time order: { idx, s, e, name, col }
function A.sections()
  local out = {}
  local _, nm, nr = reaper.CountProjectMarkers(0)
  for i = 0, nm + nr - 1 do
    local _, isr, s, e, name, idx, col = reaper.EnumProjectMarkers3(0, i)
    if isr then out[#out + 1] = { idx = idx, s = s, e = e, name = name, col = col } end
  end
  table.sort(out, function(a, b) return a.s < b.s end)
  return out
end

local EPS = 1e-9
-- "Time selection: … contents of time selection …"; known by name, too: the numbers may change in a newer REAPER
local CMD = { copy = { 40397, "copy contents of time selection to edit cursor" }, move = { 40396, "move contents of time selection to edit cursor" },
  del = { 40201, "remove contents of time selection" } }
local function run(what, s, e, pos)
  local c = CMD[what]
  if reaper.kbd_getTextFromCmd then
    local ok, nm = pcall(reaper.kbd_getTextFromCmd, c[1], reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(0) or nil)
    if ok and nm and nm ~= "" and not nm:lower():find(c[2], 1, true) then
      reaper.MB("This REAPER has another action in the place of \"" .. c[2] .. "\". The arranger did nothing.", "IYLAV – Arranger", 0)
      return false
    end
  end
  local cur = reaper.GetCursorPosition()
  local ts, te = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  reaper.PreventUIRefresh(1)
  reaper.GetSet_LoopTimeRange(true, false, s, e, false)
  if pos then reaper.SetEditCurPos(pos, false, false) end
  reaper.Main_OnCommand(c[1], 0)
  reaper.GetSet_LoopTimeRange(true, false, ts, te, false)
  reaper.SetEditCurPos(cur, false, false)
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange(); reaper.UpdateTimeline()
  return true
end
function A.duplicate(sec) return run("copy", sec.s, sec.e, sec.e) end
-- move a section so it starts at pos (pos = the start of another section or the end of the last one)
function A.move(sec, pos)
  if pos >= sec.s - EPS and pos <= sec.e + EPS then return false end
  return run("move", sec.s, sec.e, pos)
end
function A.delete(sec) return run("del", sec.s, sec.e) end

function A.new_section(name, s, e)
  if not s then s, e = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false) end
  if e - s < 0.01 then return false end
  reaper.Undo_BeginBlock2(0)
  reaper.AddProjectMarker2(0, true, s, e, name, -1, A.colour_for(name))
  reaper.Undo_EndBlock2(0, "IYLAV arranger: new section " .. name, -1)
  reaper.UpdateTimeline()
  return true
end

-- next free number for a section name ("Verse" → "Verse 2")
function A.numbered(base)
  local n = 0
  for _, sct in ipairs(A.sections()) do
    local b, k = sct.name:match("^(.-)%s*(%d*)$")
    if b:lower() == base:lower() then n = math.max(n, tonumber(k) or 1) end
  end
  return n == 0 and base or (base .. " " .. (n + 1))
end

local function fmt(t)
  return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60))
end
local function esc(s) return (s:gsub("[|!#<>&]", "")) end

function A.menu(showmenu)
  local secs = A.sections()
  -- gfx.showmenu counts every item except separators and submenu headers (">…")
  local it, act, n = {}, {}, 0
  local function add(label, f)
    it[#it + 1] = label
    if label ~= "" and label:sub(1, 1) ~= ">" then n = n + 1; act[n] = f end
  end
  add("#ARRANGER – song sections are the coloured regions above the tracks")
  add("")
  add(">New section from the time selection")
  for _, nm0 in ipairs(A.NAMES) do
    add(nm0, function()
      if not A.new_section(A.numbered(nm0)) then reaper.MB("Make a time selection first (drag in the ruler), then choose the section name.", "IYLAV – Arranger", 0) end
    end)
  end
  add("<Other name…", function()
    local ok, nm = reaper.GetUserInputs("New section", 1, "Name:", "")
    if ok and nm ~= "" and not A.new_section(nm) then reaper.MB("Make a time selection first.", "IYLAV – Arranger", 0) end
  end)
  add("")
  if #secs == 0 then add("#(no sections yet)") end
  for i, sc in ipairs(secs) do
    add(">" .. esc(sc.name ~= "" and sc.name or ("Section " .. i)) .. "   " .. fmt(sc.s) .. " – " .. fmt(sc.e))
    add("Play from here", function() reaper.SetEditCurPos(sc.s, true, true); reaper.OnPlayButton() end)
    add("Loop it (time selection)", function()
      reaper.GetSet_LoopTimeRange(true, true, sc.s, sc.e, false); reaper.GetSetRepeat(1)
      reaper.SetEditCurPos(sc.s, true, true)
    end)
    add("")
    add("Duplicate (copy after it)", function() A.duplicate(sc) end)
    add(">Move before")
    for j, o in ipairs(secs) do
      if j ~= i and j ~= i + 1 then add(esc(o.name ~= "" and o.name or ("Section " .. j)), function() A.move(sc, o.s) end) end
    end
    add("<To the end", function() A.move(sc, secs[#secs].e) end)
    add("Delete (remove the time on all tracks)", function()
      if reaper.MB("Delete \"" .. sc.name .. "\" and close the gap on every track?\n(Edit > Undo brings it back.)", "IYLAV – Arranger", 1) == 1 then A.delete(sc) end
    end)
    add("")
    add("Rename…", function()
      local ok, nm = reaper.GetUserInputs("Rename section", 1, "Name:", sc.name)
      if ok then
        reaper.SetProjectMarker3(0, sc.idx, true, sc.s, sc.e, nm, A.colour_for(nm) ~= 0 and A.colour_for(nm) or sc.col)
        reaper.UpdateTimeline()
      end
    end)
    add("<Remove the section mark only (keep the audio)", function()
      reaper.DeleteProjectMarker(0, sc.idx, true); reaper.UpdateTimeline()
    end)
  end
  local r = showmenu(table.concat(it, "|"))
  if not act[r] then return end
  act[r]()
end

return A
