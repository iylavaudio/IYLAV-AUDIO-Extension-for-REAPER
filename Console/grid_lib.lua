-- grid_lib.lua  –  Console GRID: a projekt rácsa (méret, típus, swing, snap) és az adaptív rács,
-- amely a zoomhoz igazítja a rácsot (a rácsvonalak távolsága mindig a választott szélesség körül marad).
-- Az adaptív működés ötlete és képlete FeedTheCat (Ilias-Timon Poulakis) "Adaptive grid" scriptjéből
-- származik (MIT licenc, lásd THIRD_PARTY_NOTICES.txt); a kód a Console-hoz újraírva.
local GR = {}
local EXT = "Console"

-- adaptív szélességek: a REAPER minimális rácstávolságának (projgridmin) többszörösei
GR.MODES = { { 0, "Fixed" }, { 1, "Narrowest" }, { 2, "Narrow" }, { 3, "Medium" }, { 4, "Wide" }, { 6, "Widest" } }
GR.SIZES = { { 1, "1" }, { 1 / 2, "1/2" }, { 1 / 4, "1/4" }, { 1 / 8, "1/8" }, { 1 / 16, "1/16" },
             { 1 / 32, "1/32" }, { 1 / 64, "1/64" }, { 1 / 128, "1/128" } }
-- rácstípusok: a "egyenes" értékhez képesti szorzó
GR.TYPES = { { "straight", "Straight", 1, "" }, { "triplet", "Triplet", 2 / 3, "T" }, { "dotted", "Dotted", 3 / 2, "." },
             { "quint", "Quintuplet", 4 / 5, "Q" }, { "sept", "Septuplet", 4 / 7, "S" } }

local function is_pow2(x)
  if not x or x <= 0 then return false end
  local l = math.log(x, 2)
  return math.abs(l - math.floor(l + 0.5)) < 1e-9
end

function GR.get()
  local _, div, swing, amt = reaper.GetSetProjectGrid(0, false)
  return div or 0.25, swing or 0, amt or 0
end

-- a rács típusa és "egyenes" alapértéke
function GR.type_of(div)
  for _, t in ipairs(GR.TYPES) do
    local base = div / t[3]
    if is_pow2(base) then return t, base end
  end
  return nil, div
end

function GR.mult() return tonumber(reaper.GetExtState(EXT, "grid_mult")) or 0 end
function GR.set_mult(m) reaper.SetExtState(EXT, "grid_mult", tostring(m), true); GR.last_view = nil end
function GR.mode_name(m)
  for _, e in ipairs(GR.MODES) do if e[1] == m then return e[2] end end
  return "Custom"
end

local function frac(base)
  if base >= 1 then return base == 1 and "1" or string.format("%d", math.floor(base + 0.5)) end
  return "1/" .. math.floor(1 / base + 0.5)
end

-- kijelzett szöveg, pl. "1/16", "1/8T", "1/4.", "1/16 SW 58%"
function GR.label()
  local div, swing, amt = GR.get()
  if swing == 3 then return "MEASURE" end
  local t, base = GR.type_of(div)
  local s = t and (frac(base) .. t[4]) or string.format("%.3g", div)
  if swing == 1 then s = s .. string.format(" SW%d%%", math.floor(50 + amt * 50 + 0.5)) end
  return s
end

function GR.snap_on() return reaper.GetToggleCommandState(1157) == 1 end
function GR.lines_on() return reaper.GetToggleCommandState(40145) == 1 end

function GR.set_div(div)
  local _, swing, amt = GR.get()
  if swing ~= 1 then swing = 0 end    -- (3 = ütem-rács: méretválasztáskor kikapcsol)
  reaper.GetSetProjectGrid(0, true, div, swing, amt)
  GR.last_view = nil
end

function GR.set_type(id)
  local div = GR.get()
  local _, base = GR.type_of(div)
  for _, t in ipairs(GR.TYPES) do
    if t[1] == id then GR.set_div(base * t[3]) return end
  end
end

function GR.set_swing(on, amt)
  local div, _, cur = GR.get()
  reaper.GetSetProjectGrid(0, true, div, on and 1 or 0, amt or cur)
end

-- egérgörgő: adaptív módban a szélességet, fix módban a rácsot váltja (felezés / duplázás)
function GR.step(dir)
  local m = GR.mult()
  if m ~= 0 then
    local idx = 2
    for i, e in ipairs(GR.MODES) do if e[1] == m then idx = i end end
    idx = math.max(2, math.min(#GR.MODES, idx + dir))
    GR.set_mult(GR.MODES[idx][1])
  else
    local div = GR.get()
    local nd = dir > 0 and div * 2 or div / 2
    if nd >= 1 / 256 and nd <= 4 then GR.set_div(nd) end
  end
end

-- ---------------------------------------------------------------- adaptív rács
local function min_spacing()
  local ok, v = false, nil
  if reaper.get_config_var_string then ok, v = reaper.get_config_var_string("projgridmin") end
  return (ok and tonumber(v)) or 8
end

function GR.adapt()
  local m = GR.mult()
  if m == 0 or not GR.lines_on() then return end
  local spacing = min_spacing() * m + m          -- a rácsvonal 1 px-ét is beszámítva
  local zoom = reaper.GetHZoomLevel()            -- px / s
  local t0, t1 = reaper.GetSet_ArrangeView2(0, false, 0, 0)
  if not zoom or zoom <= 0 or t1 <= t0 then return end
  local _, _, _, b0 = reaper.TimeMap2_timeToBeats(0, t0)
  local _, _, _, b1 = reaper.TimeMap2_timeToBeats(0, t1)
  local measures = (b1 - b0) / 4
  if measures <= 0 then return end
  local px_per_measure = (t1 - t0) * zoom / measures
  local max_grid = px_per_measure / spacing      -- legfeljebb ennyi rácsosztás férhet egy ütembe
  local div, swing, amt = GR.get()
  if div <= 0 or swing == 3 then return end
  local grid = 1 / div
  local new_grid = grid * 2 ^ math.floor(math.log(max_grid / grid, 2))
  local new_div = 1 / new_grid
  if new_div < 1 / 256 or new_div > 4 then return end
  if math.abs(new_div - div) > 1e-12 then
    reaper.GetSetProjectGrid(0, true, new_div, swing, amt)
  end
end

-- a Console motorja hívja; csak akkor számol, ha a zoom vagy a nézet változott
function GR.tick()
  if GR.mult() == 0 then return end
  local z = reaper.GetHZoomLevel()
  local t0, t1 = reaper.GetSet_ArrangeView2(0, false, 0, 0)
  local key = string.format("%.6f|%.4f|%.4f", z or 0, t0 or 0, t1 or 0)
  if key ~= GR.last_view then
    GR.last_view = key
    GR.adapt()
  end
end

-- ---------------------------------------------------------------- menü
function GR.menu(title)
  local div, swing, amt = GR.get()
  local m = GR.mult()
  local t = GR.type_of(div)
  local _, base = GR.type_of(div)
  local items, acts = {}, {}
  local function add(txt, on, fn) items[#items + 1] = (on and "!" or "") .. txt; acts[#items] = fn end
  local function sep() items[#items + 1] = "" end
  if title then items[#items + 1] = "#" .. title; acts[#items] = false; sep() end
  items[#items + 1] = "#ADAPTIVE GRID (follows the zoom)"; acts[#items] = false
  for _, e in ipairs(GR.MODES) do
    add(e[1] == 0 and "Fixed (does not follow the zoom)" or e[2], m == e[1], function() GR.set_mult(e[1]); GR.adapt() end)
  end
  sep()
  items[#items + 1] = "#GRID SIZE"; acts[#items] = false
  for _, sz in ipairs(GR.SIZES) do
    add(sz[2], m == 0 and math.abs(base - sz[1]) < 1e-9, function()
      GR.set_mult(0)
      GR.set_div(sz[1] * (t and t[3] or 1))
    end)
  end
  sep()
  items[#items + 1] = "#TYPE"; acts[#items] = false
  for _, ty in ipairs(GR.TYPES) do
    add(ty[2], swing ~= 1 and t and t[1] == ty[1], function() GR.set_swing(false); GR.set_type(ty[1]) end)
  end
  add(string.format("Swing… (%d%%)", math.floor(50 + amt * 50 + 0.5)), swing == 1, function()
    local ok, v = reaper.GetUserInputs("Swing", 1, "Swing (50 = straight … 75 = triplet feel),extrawidth=40",
      tostring(math.floor(50 + amt * 50 + 0.5)))
    if not ok then return end
    local n = tonumber(v)
    if not n then return end
    n = math.max(0, math.min(100, n))
    GR.set_type("straight"); GR.set_swing(true, (n - 50) / 50)
  end)
  if swing == 1 then add("Swing off", false, function() GR.set_swing(false) end) end
  sep()
  add("Measure grid (one line per bar)", swing == 3, function() reaper.GetSetProjectGrid(0, true, 1, 3, 0) end)
  sep()
  add("Snap to grid", GR.snap_on(), function() reaper.Main_OnCommand(1157, 0) end)
  add("Show grid lines", GR.lines_on(), function() reaper.Main_OnCommand(40145, 0) end)
  add("Same grid in the MIDI editor", reaper.GetToggleCommandState(42010) == 1, function() reaper.Main_OnCommand(42010, 0) end)
  add("Snap / grid settings…", false, function() reaper.Main_OnCommand(40071, 0) end)
  local r = gfx.showmenu(table.concat(items, "|"))
  -- a sorszám a nem szürke, nem elválasztó elemeket számolja (a "#" fejlécek is számítanak)
  local n = 0
  for i, it in ipairs(items) do
    if it ~= "" then
      n = n + 1
      if n == r then
        local fn = acts[i]
        if fn then
          reaper.Undo_BeginBlock(); fn(); reaper.Undo_EndBlock("Console: grid", -1)
          reaper.UpdateArrange()
        end
        return
      end
    end
  end
end

return GR
