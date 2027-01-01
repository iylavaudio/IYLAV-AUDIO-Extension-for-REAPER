-- IYLAV – Velocity & CC (CC scale until 1.101.483): proportional editing of the selected MIDI controller events in the active MIDI
-- editor (CC, pitch bend, channel / poly pressure) – or of the selected notes' velocities when no controller is selected.
-- SCALE compresses / expands around an anchor (mean, min, max, middle), OFFSET moves everything, START / END
-- tilt the whole selection over time (fade in / out a curve). Live preview; Enter / APPLY = one undo step,
-- Esc / CANCEL = back to the original values. Closing the window keeps what you see.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local W = dofile(dir .. "win_lib.lua")
local H = W.H
local TITLE = "IYLAV – Velocity & CC"
local ed = reaper.MIDIEditor_GetActive()
local take = ed and reaper.MIDIEditor_GetTake(ed)
if not take or not reaper.ValidatePtr2(0, take, "MediaItem_Take*") then
  W.mb(H("Open a MIDI item in the MIDI editor, select controller events (or notes for velocity), then run this again.",
    "Nyiss meg egy MIDI elemet a MIDI-szerkesztőben, jelölj ki vezérlőeseményeket (vagy hangokat a hangerősséghez), aztán indítsd újra."), TITLE)
  return
end

-- collect the events
local EV, kind, VMAX = {}, nil, 127
local _, nn, ncc = reaper.MIDI_CountEvts(take)
for i = 0, ncc - 1 do
  local _, sel, _, ppq, cm, _, m2, m3 = reaper.MIDI_GetCC(take, i)
  if sel then
    local v, mx
    if cm == 0xE0 then v, mx = m2 + m3 * 128, 16383
    elseif cm == 0xB0 or cm == 0xA0 then v, mx = m3, 127
    elseif cm == 0xD0 then v, mx = m2, 127 end
    if v then EV[#EV + 1] = { i = i, ppq = ppq, cm = cm, v = v, mx = mx } end
  end
end
if #EV > 0 then
  kind = "cc"
  local pb = 0
  for _, e in ipairs(EV) do if e.cm == 0xE0 then pb = pb + 1 end end
  if pb == #EV then VMAX = 16383 end
else
  for i = 0, nn - 1 do
    local _, sel, _, sp, _, _, pit, vel = reaper.MIDI_GetNote(take, i)
    if sel then EV[#EV + 1] = { i = i, ppq = sp, pitch = pit, v = vel, mx = 127 } end
  end
  kind = "vel"
end
if #EV == 0 then
  W.mb(H("Nothing is selected. Select controller events in a CC lane (or notes, to scale their velocity), then run this again.",
    "Nincs kijelölve semmi. Jelölj ki vezérlőeseményeket egy CC-sávban (vagy hangokat a hangerősségükhöz), aztán indítsd újra."), TITLE)
  return
end

local p0, p1, sum, vmin, vmax = math.huge, -math.huge, 0, math.huge, -math.huge
for _, e in ipairs(EV) do
  p0, p1 = math.min(p0, e.ppq), math.max(p1, e.ppq)
  local n = e.v / e.mx
  sum = sum + n; vmin = math.min(vmin, n); vmax = math.max(vmax, n)
end
local mean = sum / #EV
local proj = reaper.EnumProjects(-1)
local P = { scale = 100, offset = 0, rs = 100, re = 100, anchor = 1 }

-- new normalised value 0..1 of event e
local function newval(e)
  local n = e.v / e.mx
  local a = ({ mean, vmin, vmax, 0.5, 0 })[P.anchor]
  local t = (p1 > p0) and (e.ppq - p0) / (p1 - p0) or 0
  local r = (P.rs + (P.re - P.rs) * t) / 100
  return math.max(0, math.min(1, (a + (n - a) * P.scale / 100) * r + P.offset / 100))
end
local function alive() return reaper.ValidatePtr(proj, "ReaProject*") and reaper.ValidatePtr2(proj, take, "MediaItem_Take*") end
-- events are addressed by their number: when notes were added, deleted or moved in the editor meanwhile, the numbers mean others
local function same()
  local _, a, b = reaper.MIDI_CountEvts(take)
  if a ~= nn or b ~= ncc then return false end
  for _, e in ipairs(EV) do
    if kind == "vel" then local ok, _, _, sp, _, _, pit = reaper.MIDI_GetNote(take, e.i); if not ok or sp ~= e.ppq or pit ~= e.pitch then return false end
    else local ok, _, _, ppq, cm = reaper.MIDI_GetCC(take, e.i); if not ok or ppq ~= e.ppq or cm ~= e.cm then return false end end
  end
  return true
end
local function write(final)
  if not alive() then return end
  for _, e in ipairs(EV) do
    local raw = final and math.floor(newval(e) * e.mx + 0.5) or e.v
    if kind == "vel" then reaper.MIDI_SetNote(take, e.i, nil, nil, nil, nil, nil, nil, math.max(1, raw), true)
    elseif e.cm == 0xE0 then reaper.MIDI_SetCC(take, e.i, nil, nil, nil, nil, nil, raw % 128, math.floor(raw / 128), true)
    elseif e.cm == 0xD0 then reaper.MIDI_SetCC(take, e.i, nil, nil, nil, nil, nil, raw, nil, true)
    else reaper.MIDI_SetCC(take, e.i, nil, nil, nil, nil, nil, nil, raw, true) end
  end
  reaper.MIDI_Sort(take)
end
local done, touched = false, false
local function finish(apply)
  if done then return end
  done = true
  if not alive() then return end
  if not same() then                 -- what is heard stays; nothing is written by number any more
    if touched then reaper.Undo_OnStateChange2(proj, "IYLAV: Velocity & CC") end
    return
  end
  write(false)                       -- back to the originals, then one clean undo step
  if apply and not (P.scale == 100 and P.offset == 0 and P.rs == 100 and P.re == 100) then
    reaper.Undo_BeginBlock2(proj)
    write(true)
    reaper.MarkTrackItemsDirty(reaper.GetMediaItemTake_Track(take), reaper.GetMediaItemTake_Item(take))
    reaper.Undo_EndBlock2(proj, "IYLAV: Velocity & CC", -1)
  end
  reaper.UpdateArrange()
end
local dirty = false

local WW, HH = 760, 420
local C = { 0.52, 0.77, 0.50 }
local GX, GY, GW, GH = 20, 64, 720, 130
local KN = {
  { "scale", "SCALE", 0, 200, 100, H("More or less difference between loud and soft: below 100 % they come closer to the anchor, above it they spread.", "Nagyobb vagy kisebb különbség a hangos és a halk között: 100 % alatt közelebb kerülnek a horgonyhoz, fölötte széthúzódnak.") },
  { "offset", "OFFSET", -100, 100, 0, H("Moves everything up or down by the same amount.", "Mindent ugyanannyival emel vagy süllyeszt.") },
  { "rs", "START", 0, 200, 100, H("Level at the start of the selection. With END it makes a rise or a fade.", "Szint a kijelölés elején. Az END-del együtt felfutást vagy lecsengést ad.") },
  { "re", "END", 0, 200, 100, H("Level at the end of the selection.", "Szint a kijelölés végén.") } }
local function draw(U)
  U.well(GX, GY, GW, GH)
  local S = U.S()
  local bot = U.py(GY + GH - 4)
  for _, e in ipairs(EV) do
    local t = (p1 > p0) and (e.ppq - p0) / (p1 - p0) or 0.5
    local x = U.px(GX + 8 + t * (GW - 16))
    U.col({ 0.52, 0.19, 0.13 }); gfx.line(x, bot, x, bot - e.v / e.mx * (GH - 10) * S, 0)
    U.col(U.LCD); local y = bot - newval(e) * (GH - 10) * S; gfx.rect(x - 2 * S, y - 2 * S, 4 * S, 4 * S, 1)
  end
  U.tip(GX, GY, GW, GH, { H("PREVIEW", "ELŐNÉZET"), H("Dark = as it was, bright = as it is now. The MIDI editor shows and plays the change at once.", "Sötét = ahogy volt, világos = ahogy most van. A MIDI-szerkesztő azonnal mutatja és játssza a változást.") })
  for i, k in ipairs(KN) do
    U.knob({ id = k[1], label = k[2], v = P[k[1]], lo = k[3], hi = k[4], def = k[5], step = 1, wheel = 2, c = C, show = function(v) return string.format(k[1] == "offset" and "%+d %%" or "%d %%", v) end,
      set = function(v) P[k[1]] = v; dirty = true end, tip = { k[2], k[6] } }, 66 + (i - 1) * 118, 268, 28)
  end
  U.title(H("ANCHOR", "HORGONY"), 498, 216, 242)
  local a = U.choice(498, 250, 242, 28, { { 1, H("MEAN", "ÁTLAG") }, { 2, "MIN" }, { 3, "MAX" }, { 4, H("MID", "KÖZÉP") }, { 5, H("ZERO", "NULLA") } }, P.anchor, { H("ANCHOR", "HORGONY"),
    H("The value that SCALE leaves alone: the average, the softest, the loudest, the middle of the range or zero.", "Az az érték, amelyhez a SCALE nem nyúl: az átlag, a leghalkabb, a leghangosabb, a tartomány közepe vagy a nulla.") })
  if a then P.anchor = a; dirty = true end
  if U.key(498, 286, 242, 28, H("RESET", "ALAPHELYZET"), false, { H("RESET", "ALAPHELYZET"), H("All four knobs back to the start.", "Mind a négy gomb vissza az alapra.") }) then P.scale, P.offset, P.rs, P.re = 100, 0, 100, 100; dirty = true end
  if U.key(470, HH - 62, 120, 40, H("CANCEL", "MÉGSE"), false, { H("CANCEL  (Esc)", "MÉGSE  (Esc)"), H("Back to the original values.", "Vissza az eredeti értékekre.") }) then finish(false); W.quit() end
  if U.key(600, HH - 62, 140, 40, H("APPLY", "ALKALMAZ"), true, { H("APPLY  (Enter)", "ALKALMAZ  (Enter)"), H("Keeps the change, one undo step.", "Megtartja a változást, egy visszavonási lépés.") }) then finish(true); W.quit() end
  U.font(15); U.col(U.INK2)
  U.text(H("Drag = turn, Shift = fine, double-click = default", "Húzás = tekerés, Shift = finoman, dupla kattintás = alap"), 20, HH - 50, 0, 430)
end
W.open({ title = TITLE, id = "IYLAVVelocityCC", head = "VELOCITY & CC", w = WW, h = HH, accent = C, draw = draw,
  sub = function() return kind == "vel" and string.format(H("%d selected notes", "%d kijelölt hang"), #EV) or string.format(VMAX > 127 and H("%d pitch bend events", "%d pitch bend esemény") or H("%d controller events", "%d vezérlőesemény"), #EV) end,
  key = function(c) if c == 27 then finish(false); W.quit() return true elseif c == 13 then finish(true); W.quit() return true end end,
  tick = function() if not alive() then done = true; W.quit() return end if dirty then dirty = false
    if not same() then finish(true); W.after = function()
      W.mb(H("The notes or events were changed in the editor meanwhile. The change made so far stays. Select them and start again.", "Közben változtak a hangok vagy az események a szerkesztőben. Az eddigi változtatás megmarad. Jelöld ki őket újra, és indítsd el megint."), TITLE); W.quit() end return true end
    touched = true; write(true); reaper.UpdateArrange() return true end end,
  close = function() finish(true) end })
