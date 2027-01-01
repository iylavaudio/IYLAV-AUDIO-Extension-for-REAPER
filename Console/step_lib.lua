-- step_lib.lua  –  IYLAV: step sequencer view in the MIDI editor.
-- A "STEPS" tab sits in the top right corner of the MIDI editor's note view. Clicking it lays a step grid
-- over the piano roll (rows = drum sounds or notes, columns = steps); every lit step is a real MIDI note in
-- the item, so the piano roll and the step view always show the same thing. Drawn with js_ReaScriptAPI
-- (LICE bitmaps composited onto the MIDI editor, mouse clicks intercepted only while the pointer is over it).
local S = {}
local EXT = "Console"
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local OS = reaper.GetOS and reaper.GetOS() or ""
local IS_MAC = OS:find("OSX") or OS:find("mac")
local IS_WIN = OS:find("Win")

-- ---------------------------------------------------------------- settings (remembered)
local function gs(k, d) local v = reaper.GetExtState(EXT, "steps_" .. k); if v == "" then return d end return v end
local function ss(k, v) reaper.SetExtState(EXT, "steps_" .. k, tostring(v), true) end
S.RES = { { 0.5, "1/8" }, { 0.25, "1/16" }, { 0.125, "1/32" }, { 1 / 3, "1/8T" }, { 1 / 6, "1/16T" } }
function S.on() return gs("on", "0") == "1" end
function S.set_on(v) ss("on", v and "1" or "0") end
function S.bars() return tonumber(gs("bars", "1")) or 1 end
function S.res() return tonumber(gs("res", "0.25")) or 0.25 end
function S.res_name(r) for _, x in ipairs(S.RES) do if math.abs(x[1] - r) < 1e-6 then return x[2] end end return "?" end
function S.swing() return tonumber(gs("swing", "0")) or 0 end
function S.vel() return tonumber(gs("vel", "100")) or 100 end

-- ---------------------------------------------------------------- drum names (GM map in the package)
S.DRUM_ROWS = { 49, 51, 46, 42, 44, 50, 48, 47, 45, 43, 41, 56, 39, 37, 40, 38, 36 }
local GM
local function gm_names()
  if GM then return GM end
  GM = {}
  local f = io.open(dir .. "extras/GM_Drum_Map.txt", "r")
  if f then
    for line in f:lines() do
      local n, name = line:match("^(%d+)%s+(.+)$")
      if n then GM[tonumber(n)] = name:gsub("%s*%(GM2%)", "") end
    end
    f:close()
  end
  return GM
end
local NOTE = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
function S.note_name(p) return NOTE[p % 12 + 1] .. (p // 12 - 1) end

-- ---------------------------------------------------------------- model (pure: testable without REAPER)
-- notes: { {idx, qn, len, pitch, vel, chan}, ... } (qn = project quarter notes)
-- returns cells[pitch][step] = { notes = {...}, vel = max velocity, n = count }
function S.model(notes, qn0, res, nsteps)
  local cells = {}
  for _, n in ipairs(notes) do
    local x = (n.qn - qn0) / res
    local st = math.floor(x + 0.15)   -- a little early still counts; swing (≤ ½ step) and ratchets stay in their step
    if st >= 0 and st < nsteps then
      local row = cells[n.pitch]
      if not row then row = {}; cells[n.pitch] = row end
      local c = row[st]
      if not c then c = { notes = {}, vel = 0, n = 0 }; row[st] = c end
      c.notes[#c.notes + 1] = n
      c.n = c.n + 1
      if n.vel > c.vel then c.vel = n.vel end
    end
  end
  return cells
end
-- start of step s (in QN), with swing on every second step
function S.step_qn(qn0, res, s, swing) return qn0 + s * res + ((s % 2 == 1) and swing * res or 0) end
-- rows: drums = standard kit + every other pitch used; keys = two octaves from the base note (high on top)
function S.rows(mode, cells, base)
  local rows, seen = {}, {}
  if mode == "drums" then
    local names = gm_names()
    local used = {}
    for p in pairs(cells) do if not seen[p] then used[#used + 1] = p end end
    local set = {}
    for _, p in ipairs(S.DRUM_ROWS) do set[p] = true end
    for _, p in ipairs(used) do set[p] = true end
    local list = {}
    for p in pairs(set) do list[#list + 1] = p end
    table.sort(list, function(a, b) return a > b end)
    for _, p in ipairs(list) do rows[#rows + 1] = { pitch = p, name = names[p] or S.note_name(p) } end
  else
    for p = base + 23, base, -1 do rows[#rows + 1] = { pitch = p, name = S.note_name(p), black = NOTE[p % 12 + 1]:find("#") ~= nil } end
  end
  return rows
end

-- ---------------------------------------------------------------- REAPER side: take, notes, edits
local function take_info(ed)
  local take = reaper.MIDIEditor_GetTake(ed)
  if not take or not reaper.ValidatePtr(take, "MediaItem_Take*") then return nil end
  local item = reaper.GetMediaItemTake_Item(take)
  local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local qn0 = reaper.TimeMap_timeToQN(pos)
  local qn1 = reaper.TimeMap_timeToQN(pos + len)
  local num, den = reaper.TimeMap_GetTimeSigAtTime(0, pos)
  local barqn = (num or 4) * 4 / (den or 4)
  return { take = take, item = item, qn0 = qn0, qn1 = qn1, barqn = barqn }
end
local function read_notes(take)
  local t = {}
  local _, n = reaper.MIDI_CountEvts(take)
  for i = 0, n - 1 do
    local _, _, _, sp, ep, ch, p, v = reaper.MIDI_GetNote(take, i)
    local q = reaper.MIDI_GetProjQNFromPPQPos(take, sp)
    t[#t + 1] = { idx = i, qn = q, len = reaper.MIDI_GetProjQNFromPPQPos(take, ep) - q, pitch = p, vel = v, chan = ch }
  end
  return t
end

-- per-take settings, saved in the project
local function tget(take, k) local _, v = reaper.GetSetMediaItemTakeInfo_String(take, "P_EXT:FlowSteps_" .. k, "", false); return v or "" end
local function tset(take, k, v) reaper.GetSetMediaItemTakeInfo_String(take, "P_EXT:FlowSteps_" .. k, tostring(v), true) end
local M = {}   -- the view's state (editor, bitmaps, geometry, hover…)
S.M = M

local function chan(ed)
  local c = reaper.MIDIEditor_GetSetting_int and reaper.MIDIEditor_GetSetting_int(ed, "default_note_chan") or 0
  if M.mode == "drums" and (c or 0) == 0 then
    -- drums: keep the channel the item already uses
    for _, n in ipairs(M.notes or {}) do return n.chan end
  end
  return c or 0
end
local function undo(name, fn)
  reaper.Undo_BeginBlock()
  fn()
  reaper.MIDI_Sort(M.ti.take)
  reaper.Undo_EndBlock("IYLAV steps: " .. name, -1)
  M.hash = nil
end
local function delete_cell(c)
  if not c then return end
  local idx = {}
  for _, n in ipairs(c.notes) do idx[#idx + 1] = n.idx end
  table.sort(idx, function(a, b) return a > b end)
  for _, i in ipairs(idx) do reaper.MIDI_DeleteNote(M.ti.take, i) end
end
local function insert_step(pitch, s, vel, count, ch)
  local ti, res = M.ti, M.res
  local q = S.step_qn(ti.qn0, res, s, M.swing)
  count = count or 1
  local sub = res / count
  for k = 0, count - 1 do
    local a = q + k * sub
    local b = a + sub * 0.9
    if a < ti.qn1 then
      reaper.MIDI_InsertNote(ti.take, false, false, reaper.MIDI_GetPPQPosFromProjQN(ti.take, a),
        reaper.MIDI_GetPPQPosFromProjQN(ti.take, math.min(b, ti.qn1)), ch, pitch, vel, true)
    end
  end
end
function S.toggle(pitch, s, want)
  local c = M.cells[pitch] and M.cells[pitch][s]
  if want == nil then want = c == nil end
  if want and c then return end
  if not want and not c then return end
  undo(want and "add step" or "remove step", function()
    if want then insert_step(pitch, s, S.vel(), 1, chan(M.ed)) else delete_cell(c) end
  end)
end
function S.set_vel(pitch, s, v)
  local c = M.cells[pitch] and M.cells[pitch][s]
  if not c then return end
  v = math.max(1, math.min(127, math.floor(v + 0.5)))
  for _, n in ipairs(c.notes) do
    reaper.MIDI_SetNote(M.ti.take, n.idx, nil, nil, nil, nil, nil, nil, v, true)
    n.vel = v
  end
  c.vel = v
end
function S.ratchet(pitch, s, count)
  local c = M.cells[pitch] and M.cells[pitch][s]
  local v = c and c.vel or S.vel()
  local ch = c and c.notes[1].chan or chan(M.ed)
  undo("ratchet ×" .. count, function() delete_cell(c); insert_step(pitch, s, v, count, ch) end)
end
-- the pattern (first N bars) repeated to the end of the item
function S.fill()
  local ti = M.ti
  local plen = M.nsteps * M.res
  local pend = ti.qn0 + plen
  if pend >= ti.qn1 - 1e-6 then reaper.MB("The item is not longer than the pattern – nothing to fill.", "IYLAV steps", 0) return end
  undo("fill item with the pattern", function()
    local notes = read_notes(ti.take)
    for i = #notes, 1, -1 do if notes[i].qn >= pend - 1e-6 then reaper.MIDI_DeleteNote(ti.take, notes[i].idx) end end
    local src = {}
    for _, n in ipairs(notes) do if n.qn >= ti.qn0 - 1e-6 and n.qn < pend - 1e-6 then src[#src + 1] = n end end
    local k = 1
    while ti.qn0 + k * plen < ti.qn1 - 1e-6 do
      for _, n in ipairs(src) do
        local a = n.qn + k * plen
        if a < ti.qn1 then
          reaper.MIDI_InsertNote(ti.take, false, false, reaper.MIDI_GetPPQPosFromProjQN(ti.take, a),
            reaper.MIDI_GetPPQPosFromProjQN(ti.take, math.min(a + n.len, ti.qn1)), n.chan, n.pitch, n.vel, true)
        end
      end
      k = k + 1
    end
  end)
end
function S.clear()
  undo("clear the pattern", function()
    local idx = {}
    for _, row in pairs(M.cells) do for _, c in pairs(row) do for _, n in ipairs(c.notes) do idx[#idx + 1] = n.idx end end end
    table.sort(idx, function(a, b) return a > b end)
    for _, i in ipairs(idx) do reaper.MIDI_DeleteNote(M.ti.take, i) end
  end)
end

-- ---------------------------------------------------------------- drawing helpers
local function argb(r, g, b) return 0xFF000000 | (r << 16) | (g << 8) | b end
local COL = {
  bg = argb(22, 23, 27), head = argb(30, 31, 36), cell = argb(46, 48, 55), cell2 = argb(38, 40, 46),
  black = argb(33, 34, 40), line = argb(14, 15, 18), txt = argb(222, 224, 230), dim = argb(128, 134, 146),
  acc = argb(255, 173, 46), sel = argb(60, 48, 28), btn = argb(52, 54, 62), btnh = argb(74, 77, 88),
  play = argb(255, 255, 255), scale = argb(60, 52, 36),
}
local function lerp_col(v)
  local t = 0.35 + 0.65 * (v / 127)
  return argb(math.floor(255 * t + 40 * (1 - t)), math.floor(173 * t + 42 * (1 - t)), math.floor(46 * t + 48 * (1 - t)))
end
local function font(px, bold)
  local f = reaper.JS_LICE_CreateFont()
  local gdi = reaper.JS_GDI_CreateFont(px, bold and 700 or 400, 0, 0, 0, 0, "Arial")
  reaper.JS_LICE_SetFontFromGDI(f, gdi, "")
  reaper.JS_GDI_DeleteObject(gdi)
  return f
end
local okl, LG = pcall(dofile, dir .. "lang_lib.lua")
local function measure(px, t) gfx.setfont(1, "Arial", px); return gfx.measurestr(t) end
local function fill(x, y, w, h, c, a) if w > 0 and h > 0 then reaper.JS_LICE_FillRect(M.bm, math.floor(x), math.floor(y), math.floor(w), math.floor(h), c, a or 1, 0) end end
local function text(t, x, y, w, h, c, f, px, align)
  f = f or M.font; px = px or M.fs
  if okl and LG then t = LG.t(t) end                            -- Hungarian (msg_hu.lua)
  reaper.JS_LICE_SetFontColor(f, c)
  local tw, th = measure(px, t)
  local tx = align == "l" and x or (align == "r" and x + w - tw or x + (w - tw) / 2)
  reaper.JS_LICE_DrawText(M.bm, f, t, #t, math.floor(tx), math.floor(y + (h - th) / 2 + (IS_MAC and 1 or 0)), math.floor(x + w), math.floor(y + h))
end

-- ---------------------------------------------------------------- composite / mouse intercept
local MSGS = "WM_LBUTTONDOWN,WM_LBUTTONUP,WM_LBUTTONDBLCLK,WM_RBUTTONDOWN,WM_RBUTTONUP,WM_MOUSEWHEEL"
local function icpt(on)
  if on and not M.icpt and M.view then
    local ok = true
    for m in MSGS:gmatch("[^,]+") do
      if reaper.JS_WindowMessage_Intercept(M.view, m, false) ~= 1 then ok = false end
    end
    M.icpt = true
    if not ok then reaper.JS_WindowMessage_Release(M.view, MSGS); M.icpt = nil end
  elseif not on and M.icpt then
    if M.view and reaper.ValidatePtr(M.view, "HWND*") then reaper.JS_WindowMessage_Release(M.view, MSGS) end
    M.icpt = nil
  end
end
local function unlink()
  if M.bm then
    if M.view and reaper.ValidatePtr(M.view, "HWND*") then reaper.JS_Composite_Unlink(M.view, M.bm, true) end
    reaper.JS_LICE_DestroyBitmap(M.bm)
  end
  M.bm, M.bw, M.bh, M.bx, M.by = nil, nil, nil, nil, nil
end
function S.release()
  if S.hide_cursor then S.hide_cursor(false) end
  icpt(false)
  unlink()
  if M.font then reaper.JS_LICE_DestroyFont(M.font) end
  if M.bold then reaper.JS_LICE_DestroyFont(M.bold) end
  if M.view and reaper.ValidatePtr(M.view, "HWND*") then reaper.JS_Window_InvalidateRect(M.view, 0, 0, 10000, 10000, true) end
  for k in pairs(M) do M[k] = nil end
end
function S.idle()
  if M.icpt then icpt(false) end
  M.btn, M.rbtn, M.drag = nil, nil, nil
end
local function place(x, y, w, h)
  if M.bm and M.bw == w and M.bh == h and M.bx == x and M.by == y then return end
  unlink()
  M.bm, M.bw, M.bh, M.bx, M.by = reaper.JS_LICE_CreateBitmap(true, w, h), w, h, x, y
  reaper.JS_Composite(M.view, x, y, w, h, M.bm, 0, 0, w, h)
  if M.open then reaper.JS_Composite_Delay(M.view, 0, 0, 0) else reaper.JS_Composite_Delay(M.view, 0.03, 0.03, 2) end
  M.last = nil
  reaper.JS_Window_InvalidateRect(M.view, 0, 0, 10000, 10000, true)
end

-- ---------------------------------------------------------------- layout
local function layout(vw, vh)
  local sc = M.sc
  local L = {}
  L.tab = { w = math.floor(62 * sc), h = math.floor(18 * sc) }
  if not M.open then
    L.tab.x, L.tab.y = 0, 0
    return L
  end
  L.hb = math.floor(28 * sc)
  L.lw = math.floor(118 * sc)
  L.nh = math.floor(14 * sc)
  L.vh = math.floor(74 * sc)
  L.gx = L.lw
  L.gy = L.hb + L.nh
  L.gw = vw - L.lw - math.floor(10 * sc)
  L.gh = vh - L.gy - L.vh - math.floor(8 * sc)
  L.sw = L.gw / M.nsteps
  local n = #M.rows
  L.rh = math.max(math.floor(15 * sc), math.min(math.floor(26 * sc), math.floor(L.gh / math.max(1, n))))
  L.vis = math.max(1, math.floor(L.gh / L.rh))
  M.scroll = math.max(0, math.min(M.scroll or 0, n - L.vis))
  L.vy = L.gy + L.vis * L.rh + math.floor(6 * sc)
  L.tab.x, L.tab.y = vw - L.tab.w - math.floor(8 * sc), math.floor(5 * sc)
  return L
end

-- header buttons: { label, key, x, w }
local function header_buttons(L)
  local sc = M.sc
  local b = {}
  local x = math.floor(8 * sc)
  local function add(label, key, on)
    local w = math.floor(measure(M.fs, label) + 18 * sc)
    b[#b + 1] = { label = label, key = key, x = x, w = w, on = on }
    x = x + w + math.floor(6 * sc)
  end
  add("DRUMS", "drums", M.mode == "drums")
  add("KEYS", "keys", M.mode == "keys")
  x = x + math.floor(8 * sc)
  add(S.bars() .. (S.bars() == 1 and " BAR ▾" or " BARS ▾"), "bars")
  add("STEP " .. S.res_name(M.res) .. " ▾", "res")
  add("SWING " .. math.floor(M.swing * 100 + 0.5) .. "% ▾", "swing")
  add("VEL " .. S.vel() .. " ▾", "vel")
  if M.mode == "keys" then add("▲", "octup"); add("▼", "octdn") end
  x = x + math.floor(8 * sc)
  add("FILL ITEM", "fill")
  add("CLEAR", "clear")
  return b
end

-- ---------------------------------------------------------------- draw
local function draw(vw, vh, L, hover, play)
  local bm, sc = M.bm, M.sc
  reaper.JS_LICE_Clear(bm, 0)
  local function tab(x, y)
    fill(x, y, L.tab.w, L.tab.h, M.open and COL.acc or COL.btn)
    text("STEPS", x, y, L.tab.w, L.tab.h, M.open and argb(20, 20, 22) or COL.txt, M.bold)
  end
  if not M.open then tab(0, 0) return end
  fill(0, 0, vw, vh, COL.bg)
  -- header
  fill(0, 0, vw, L.hb, COL.head)
  local by, bh = math.floor(5 * sc), L.hb - math.floor(10 * sc)
  for _, b in ipairs(M.hdr) do
    local hov = hover and hover.kind == "hdr" and hover.key == b.key
    fill(b.x, by, b.w, bh, b.on and COL.acc or (hov and COL.btnh or COL.btn))
    text(b.label, b.x, by, b.w, bh, b.on and argb(20, 20, 22) or COL.txt, M.bold)
  end
  tab(L.tab.x, L.tab.y)
  -- step numbers + beat shading
  local steps_per_beat = math.max(1, math.floor(1 / M.res + 0.5))
  for s = 0, M.nsteps - 1 do
    local x = L.gx + s * L.sw
    if s % steps_per_beat == 0 then
      text(tostring(s // steps_per_beat + 1), x, L.hb, L.sw * steps_per_beat, L.nh, (s % (steps_per_beat * 4) == 0) and COL.txt or COL.dim, M.font, M.fs, "l")
    end
  end
  local ti = M.ti
  -- rows
  for i = 1, L.vis do
    local r = M.rows[i + M.scroll]
    if not r then break end
    local y = L.gy + (i - 1) * L.rh
    local rsel = M.selrow == r.pitch
    local inscale = M.scale and M.scale[r.pitch % 12]
    fill(0, y, L.lw - 2, L.rh - 1, rsel and COL.sel or (r.black and COL.black or COL.head))
    text(r.name, math.floor(8 * sc), y, L.lw - math.floor(14 * sc), L.rh - 1, rsel and COL.acc or (inscale == false and COL.dim or COL.txt), M.font, M.fs, "l")
    local row = M.cells[r.pitch]
    for s = 0, M.nsteps - 1 do
      local x = L.gx + s * L.sw
      local beat = (s // steps_per_beat) % 2 == 0
      local past = S.step_qn(ti.qn0, M.res, s, 0) >= ti.qn1 - 1e-6
      local c = row and row[s]
      local col
      if c then col = lerp_col(c.vel)
      else col = beat and COL.cell or COL.cell2 end
      if not c and M.mode == "keys" and inscale and r.pitch % 12 == M.scale.tonic then col = beat and argb(58, 54, 48) or argb(50, 46, 40) end
      fill(x + 1, y + 1, L.sw - 2, L.rh - 2, col, past and 0.35 or 1)
      if c and c.n > 1 then
        -- ratchet: small ticks
        for k = 1, c.n - 1 do fill(x + 1 + (L.sw - 2) * k / c.n, y + 2, 1, L.rh - 4, argb(20, 20, 22)) end
      end
      if hover and hover.kind == "cell" and hover.s == s and hover.pitch == r.pitch then
        fill(x + 1, y + 1, L.sw - 2, 2, COL.txt); fill(x + 1, y + L.rh - 3, L.sw - 2, 2, COL.txt)
      end
    end
  end
  -- playhead column
  if play then
    local x = L.gx + play.s * L.sw
    fill(x, L.gy, L.sw, L.vis * L.rh, COL.play, play.loop and 0.07 or 0.14)
    fill(x, L.hb + L.nh - math.floor(3 * sc), L.sw, math.floor(3 * sc), COL.acc)
  end
  -- scroll hint
  if #M.rows > L.vis then
    local th = L.vis * L.rh
    local h = math.max(math.floor(12 * sc), th * L.vis / #M.rows)
    local y = L.gy + (th - h) * M.scroll / (#M.rows - L.vis)
    fill(vw - math.floor(6 * sc), y, math.floor(3 * sc), h, COL.dim)
  end
  -- velocity lane for the selected row
  local vy, vhh = L.vy, vh - L.vy - math.floor(6 * sc)
  fill(0, vy, vw, vhh, COL.head)
  local selname = "click a row name"
  for _, r in ipairs(M.rows) do if r.pitch == M.selrow then selname = r.name end end
  text("VELOCITY", math.floor(8 * sc), vy + math.floor(4 * sc), L.lw, math.floor(14 * sc), COL.acc, M.bold, M.fs, "l")
  text(selname, math.floor(8 * sc), vy + math.floor(20 * sc), L.lw - math.floor(10 * sc), math.floor(14 * sc), COL.txt, M.font, M.fs, "l")
  local row = M.selrow and M.cells[M.selrow]
  for s = 0, M.nsteps - 1 do
    local x = L.gx + s * L.sw
    fill(x + 1, vy + 3, L.sw - 2, vhh - 6, COL.cell2)
    local c = row and row[s]
    if c then
      local h = math.floor((vhh - 6) * c.vel / 127)
      fill(x + 2, vy + vhh - 3 - h, L.sw - 4, h, lerp_col(c.vel))
    end
  end
end

-- ---------------------------------------------------------------- menus
local function menu(items)
  local r = gfx.showmenu(table.concat(items, "|"))
  if M.ed and reaper.ValidatePtr(M.ed, "HWND*") then reaper.JS_Window_SetFocus(M.ed) end
  M.last = nil
  return r
end
local function header_click(key)
  if key == "drums" or key == "keys" then M.mode = key; tset(M.ti.take, "mode", key); ss("mode", key); M.scroll = 0
  elseif key == "bars" then
    local opts = { 1, 2, 4, 8 }
    local it = {}
    for _, b in ipairs(opts) do it[#it + 1] = (S.bars() == b and "!" or "") .. b .. (b == 1 and " bar" or " bars") end
    local r = menu(it); if r > 0 then ss("bars", opts[r]) end
  elseif key == "res" then
    local it = {}
    for _, x in ipairs(S.RES) do it[#it + 1] = (math.abs(S.res() - x[1]) < 1e-6 and "!" or "") .. x[2] end
    local r = menu(it); if r > 0 then ss("res", S.RES[r][1]) end
  elseif key == "swing" then
    local opts = { 0, 0.1, 0.2, 0.3, 0.4, 0.5 }
    local it = {}
    for _, v in ipairs(opts) do it[#it + 1] = (math.abs(S.swing() - v) < 1e-6 and "!" or "") .. math.floor(v * 100) .. " %" end
    it[#it + 1] = ""; it[#it + 1] = "Swing applies to new steps (every second step is played later)"
    local r = menu(it); if r > 0 and r <= #opts then ss("swing", opts[r]) end
  elseif key == "vel" then
    local opts = { 127, 110, 100, 90, 80, 64, 48 }
    local it = { "#Velocity of new steps" }
    for _, v in ipairs(opts) do it[#it + 1] = (S.vel() == v and "!" or "") .. v end
    local r = menu(it); if r > 1 then ss("vel", opts[r - 1]) end
  elseif key == "octup" then ss("base", math.min(96, (tonumber(gs("base", "48")) or 48) + 12))
  elseif key == "octdn" then ss("base", math.max(0, (tonumber(gs("base", "48")) or 48) - 12))
  elseif key == "fill" then S.fill()
  elseif key == "clear" then
    if reaper.MB("Remove every note of the pattern (" .. S.bars() .. (S.bars() == 1 and " bar" or " bars") .. ")?\n(Undo brings them back.)", "IYLAV steps", 1) == 1 then S.clear() end
  end
  M.last = nil
end
local function cell_menu(pitch, s)
  local c = M.cells[pitch] and M.cells[pitch][s]
  local it = { "#" .. (c and ("Step " .. (s + 1) .. " – velocity " .. c.vel) or ("Step " .. (s + 1))),
    "Ratchet ×1", "Ratchet ×2", "Ratchet ×3", "Ratchet ×4", "", "Velocity 127", "Velocity 100", "Velocity 80", "Velocity 60", "Velocity 40", "", c and "Remove" or "#Remove" }
  local r = menu(it)
  if r >= 2 and r <= 5 then S.ratchet(pitch, s, r - 1)
  elseif r >= 6 and r <= 10 and c then undo("velocity", function() S.set_vel(pitch, s, ({ 127, 100, 80, 60, 40 })[r - 5]) end)
  elseif r == 11 and c then S.toggle(pitch, s, false) end
end

-- a hang meghallgatása (a sáv hangszerén, a Chord box előhallgatásával; S.audition-t a motor adja)
function S.listen(pitch, vel, ch)
  if not S.audition or not M.ti then return end
  S.audition(M.ti.take, { pitch }, vel, ch)
  M.off = reaper.time_precise() + 0.3
end

-- ---------------------------------------------------------------- toolbar button in the MIDI editor
S.TB_MENU = "MIDI piano roll toolbar"
function S.cmd()
  local nm = reaper.GetExtState(EXT, "steps_cmd")
  if nm == "" then return nil end
  local id = reaper.NamedCommandLookup("_" .. nm)
  return (id and id ~= 0) and id or nil
end
local function tb_items()
  local t = {}
  if not reaper.GetCustomMenuOrToolbarItem then return nil end
  for i = 0, 300 do
    local ok, ok2, c, fl, str, icon = pcall(reaper.GetCustomMenuOrToolbarItem, S.TB_MENU, i)
    if not ok or not ok2 then break end
    t[#t + 1] = { cmd = c, flags = fl, str = str, icon = icon }
  end
  return t
end
local LOG = (os.getenv("HOME") or "") .. "/Reaper/Console/steps_toolbar.txt"
local function tb_log(lines)
  local f = io.open(LOG, "a")
  if f then f:write(os.date("%Y-%m-%d %H:%M:%S") .. "\n" .. table.concat(lines, "\n") .. "\n\n"); f:close() end
end
-- fallback: the toolbar written to reaper-menu.ini with the Steps button at the end (shown at the next REAPER start)
local function tb_write_ini(items, cmd)
  local res = reaper.GetResourcePath()
  local fn = res .. "/reaper-menu.ini"
  local f = io.open(fn, "r"); local txt = f and f:read("a") or ""; if f then f:close() end
  if txt:find("[" .. S.TB_MENU .. "]", 1, true) then return false, "section already in reaper-menu.ini" end
  local b = io.open(res .. "/reaper-menu.steps-backup.ini", "w"); if b then b:write(txt); b:close() end
  local out = { "[" .. S.TB_MENU .. "]" }
  local n = 0
  local function add(c, str, icon, fl)
    local id
    if not c or c <= 0 then id = "-1"
    else
      local nm = reaper.ReverseNamedCommandLookup(c)
      id = nm and ("_" .. nm) or tostring(c)
    end
    out[#out + 1] = "item_" .. n .. "=" .. id .. ((str and str ~= "" and id ~= "-1") and (" " .. str) or "")
    if icon and icon ~= "" then out[#out + 1] = "icon_" .. n .. "=" .. icon end
    if fl and fl ~= 0 then out[#out + 1] = "tbf_" .. n .. "=" .. fl end
    n = n + 1
  end
  for _, x in ipairs(items) do add(x.cmd, x.str, x.icon, x.flags) end
  add(cmd, "Steps", "the_flow_steps.png", 0)
  local w = io.open(fn, "w"); if not w then return false, "cannot write reaper-menu.ini" end
  w:write(table.concat(out, "\n") .. "\n\n" .. txt); w:close()
  return true
end
-- once: the Steps button goes to the end of the MIDI editor's toolbar. If it was there at an earlier start
-- and is missing now, the user removed it: then it is not added again (the STEPS tab stays as the way in).
-- What happens is written to ~/Reaper/Console/steps_toolbar.txt.
function S.tb_ensure()
  if S.tb_done then return end
  local cmd = S.cmd()
  if not cmd then return end
  S.tb_done = true
  -- REAPER 7 has no toolbar API for scripts: the button is in reaper-menu.ini (put there by the installer or by hand)
  if not reaper.GetCustomMenuOrToolbarItem then
    local ok, TBm = pcall(dofile, dir .. "toolbar_lib.lua")
    local nm = reaper.GetExtState(EXT, "steps_cmd")
    if ok and TBm and TBm.midi_has and TBm.midi_has(nm) then S.tb = true end
    return
  end
  local items = tb_items()
  local L = { "menu: " .. S.TB_MENU .. "   cmd: " .. tostring(cmd) .. "   api: " .. tostring(reaper.AddCustomMenuOrToolbarItem ~= nil) .. "/" .. tostring(reaper.GetCustomMenuOrToolbarItem ~= nil) }
  local found = false
  if items then
    L[#L + 1] = "items: " .. #items
    for i, x in ipairs(items) do
      L[#L + 1] = string.format("  %d  cmd=%s flags=%s str=%s icon=%s", i - 1, tostring(x.cmd), tostring(x.flags), tostring(x.str), tostring(x.icon))
      if x.cmd == cmd then found = true end
    end
  end
  if found then S.tb = true; ss("tb_seen", "1"); L[#L + 1] = "found on the toolbar"; tb_log(L) return end
  if gs("tb_seen", "") == "1" then L[#L + 1] = "was there before, removed by the user: not added"; tb_log(L) return end
  local tries = tonumber(gs("tb_tries", "0")) or 0
  if tries >= 4 then return end
  ss("tb_tries", tries + 1)
  if reaper.AddCustomMenuOrToolbarItem then
    local ok, r = pcall(reaper.AddCustomMenuOrToolbarItem, S.TB_MENU, -1, cmd, 0, "Steps", "the_flow_steps.png", 0)
    L[#L + 1] = "add: " .. tostring(ok) .. " " .. tostring(r)
    local after = tb_items()
    if after then for _, x in ipairs(after) do if x.cmd == cmd then S.tb = true end end end
    L[#L + 1] = "after add: " .. tostring(S.tb == true) .. "  (" .. (after and #after or 0) .. " items)"
  end
  -- an earlier add did not survive the restart: write the toolbar into reaper-menu.ini instead
  if not S.tb and tries >= 1 and items and #items > 0 then
    local ok, why = tb_write_ini(items, cmd)
    L[#L + 1] = "reaper-menu.ini: " .. tostring(ok) .. " " .. tostring(why or "")
  end
  tb_log(L)
end
-- the button's light follows the view
local function tb_light(on)
  local cmd = S.cmd()
  if not cmd then return end
  local v = on and 1 or 0
  if S.lit ~= v then
    S.lit = v
    reaper.SetToggleCommandState(32060, cmd, v)
    reaper.RefreshToolbar2(32060, cmd)
  end
end

-- REAPER's own playhead is hidden while the grid is shown (the grid has its own step highlight): the theme value
-- playcursor_drawmode at 0 % opacity, restored when the grid closes
local HIDDEN_MODE = 0x20000
-- the MIDI editor draws its play cursor and edit cursor over the grid and ignores the opacity value:
-- while the grid is shown, both are coloured like the grid so they disappear into it (restored afterwards)
local CUR_KEYS = { "playcursor_color", "midi_editcurs" }
local CUR_COL = { 38, 40, 46 }
local function cur_restore()
  if not reaper.SetThemeColor then return end
  local hide = reaper.ColorToNative(CUR_COL[1], CUR_COL[2], CUR_COL[3])
  local did = false
  for _, k in ipairs(CUR_KEYS) do
    local orig = tonumber(reaper.GetExtState(EXT, "steps_orig_" .. k))
    if orig and orig ~= hide and reaper.GetThemeColor(k, 0) == hide then reaper.SetThemeColor(k, orig, 0); did = true end
  end
  return did
end
S.cur_restore = cur_restore
-- the draw mode the theme had before it was hidden (ph_cursor_mode: kept since the smooth playhead, which hid it all the time)
local function mode_restore()
  if not (reaper.SetThemeColor and reaper.GetThemeColor) or reaper.GetThemeColor("playcursor_drawmode", 0) ~= HIDDEN_MODE then return false end
  local orig = tonumber(reaper.GetExtState(EXT, "ph_cursor_mode"))
  if not orig or orig == HIDDEN_MODE then orig = reaper.GetThemeColor("playcursor_drawmode", 1) end      -- 1 = as the theme file has it
  if not orig or orig < 0 or orig == HIDDEN_MODE then return false end
  reaper.SetThemeColor("playcursor_drawmode", orig, 0)
  return true
end
-- called by the engine all the time, 4 × a second at work: no grid on the screen = REAPER's play cursor is visible, in its own colour. It could
-- stay hidden after the smooth playhead (retired 2026-12-28), a theme reload or an interrupted grid.
function S.cursor_tick()
  local now = reaper.time_precise()
  if now - (S.cur_t or 0) < 0.25 then return end
  S.cur_t = now
  if reaper.GetExtState(EXT, "ph_native") == "1" and reaper.GetExtState(EXT, "ph_on") ~= "0" then reaper.SetExtState(EXT, "ph_on", "0", true) end
  if S.hid then                                                      -- the grid is on the screen: hidden also after a theme reload
    local m = reaper.GetThemeColor and reaper.GetThemeColor("playcursor_drawmode", 0) or -1
    if m >= 0 and m ~= HIDDEN_MODE and reaper.SetThemeColor then
      reaper.SetExtState(EXT, "ph_cursor_mode", tostring(m), true); reaper.SetThemeColor("playcursor_drawmode", HIDDEN_MODE, 0); reaper.UpdateArrange()
    end
    return
  end
  local a = mode_restore()
  if reaper.GetThemeColor and cur_restore() or a then reaper.UpdateArrange() end
end
function S.cursor_back() mode_restore(); cur_restore() end
local function hide_cursor(on)
  if S.hid == on then return end
  S.hid = on
  if not (reaper.SetThemeColor and reaper.GetThemeColor) then return end
  local m = reaper.GetThemeColor("playcursor_drawmode", 0)
  if on then
    if m ~= HIDDEN_MODE and m and m >= 0 then
      reaper.SetExtState(EXT, "ph_cursor_mode", tostring(m), true)
      reaper.SetThemeColor("playcursor_drawmode", HIDDEN_MODE, 0)
    end
    local hide = reaper.ColorToNative(CUR_COL[1], CUR_COL[2], CUR_COL[3])
    for _, k in ipairs(CUR_KEYS) do
      local c = reaper.GetThemeColor(k, 0)
      if c ~= hide then reaper.SetExtState(EXT, "steps_orig_" .. k, tostring(c), true) end
      reaper.SetThemeColor(k, hide, 0)
    end
    reaper.UpdateArrange()
  else
    mode_restore()
    cur_restore()
    reaper.UpdateArrange()
  end
end
S.hide_cursor = hide_cursor

-- ---------------------------------------------------------------- the tick (called by the engine ~30× per second)
local function scale_of(notes)
  local key = S.chord_key and S.chord_key()
  if not key then return nil end
  local steps = key.minor and { 0, 2, 3, 5, 7, 8, 10 } or { 0, 2, 4, 5, 7, 9, 11 }
  local t = { tonic = key.pc % 12 }
  for i = 0, 11 do t[i] = false end
  for _, st in ipairs(steps) do t[(key.pc + st) % 12] = true end
  return t
end
function S.tick()
  if not (reaper.JS_Composite and reaper.JS_LICE_CreateBitmap and reaper.JS_WindowMessage_Intercept) then return end
  local ed = reaper.MIDIEditor_GetActive()
  if not ed then if M.ed then S.release() end return end
  if ed ~= M.ed then
    S.release()
    M.ed = ed
    M.view = reaper.JS_Window_FindChildByID(ed, 1001)
    local pane = reaper.JS_Window_FindChildByID(ed, 1003)
    local _, pw = reaper.JS_Window_GetClientSize(pane or ed)
    local pane1 = IS_WIN and 128 or IS_MAC and 145 or 161
    M.sc = math.max(1, (pw or pane1) / pane1)
    M.fs = math.max(9, math.floor(11 * M.sc))
    M.font, M.bold = font(M.fs, false), font(M.fs, true)
  end
  if not M.view then hide_cursor(false) return end
  local ti = take_info(ed)
  if not ti then hide_cursor(false); unlink() return end
  M.open = S.on()
  S.tb_ensure()
  tb_light(M.open)
  local _, vw, vh = reaper.JS_Window_GetClientSize(M.view)
  hide_cursor(M.open and vw and vw >= 200 and vh >= 120 or false)            -- too small for the grid: the cursor stays
  if not vw or vw < 200 or vh < 120 then unlink() return end
  -- notes / model
  local _, hash = reaper.MIDI_GetHash(ti.take, true, "")
  M.res, M.swing = S.res(), S.swing()
  local nsteps = math.max(1, math.floor(S.bars() * ti.barqn / M.res + 0.5))
  local mkey = tostring(ti.take) .. hash .. M.res .. nsteps .. ti.qn0 .. ti.qn1
  M.ti = ti
  if mkey ~= M.mkey then
    M.mkey = mkey
    M.notes = read_notes(ti.take)
    M.nsteps = nsteps
    M.cells = S.model(M.notes, ti.qn0, M.res, nsteps)
    M.scale = scale_of(M.notes)
    M.last = nil
  end
  -- mode: remembered per take, else guessed (channel 10 or mostly drum-range notes = drums)
  local tm = tget(ti.take, "mode")
  if tm == "" then
    gm_names()
    local d, n = 0, 0
    for _, x in ipairs(M.notes) do n = n + 1; if x.chan == 9 or (GM and GM[x.pitch]) or (x.pitch >= 35 and x.pitch <= 59 and x.len < 0.3) then d = d + 1 end end
    tm = (n == 0 and gs("mode", "drums")) or (d > n * 0.6 and "drums" or "keys")
  end
  M.mode = tm
  local base = tonumber(gs("base", "48")) or 48
  if M.mode == "keys" and M.notes[1] and tget(ti.take, "base") == "" then
    -- start the keys view around the notes that are already there
    local lo = 127
    for _, x in ipairs(M.notes) do if x.pitch < lo then lo = x.pitch end end
    base = math.max(0, math.min(96, (lo // 12) * 12)); ss("base", base); tset(ti.take, "base", base)
  end
  M.rows = S.rows(M.mode, M.cells, base)
  local L = layout(vw, vh)
  M.hdr = M.open and header_buttons(L) or {}
  M.notab = S.tb and not M.open
  if M.notab then unlink()
  elseif M.open then place(0, 0, vw, vh) else place(vw - L.tab.w - math.floor(8 * M.sc), math.floor(5 * M.sc), L.tab.w, L.tab.h) end

  -- mouse
  local mx, my = reaper.GetMousePosition()
  local wnd = reaper.JS_Window_FromPoint(mx, my)
  local cx, cy = reaper.JS_Window_ScreenToClient(M.view, mx, my)
  local over_view = wnd == M.view
  local tx, ty = M.open and L.tab.x or (vw - L.tab.w - math.floor(8 * M.sc)), M.open and L.tab.y or math.floor(5 * M.sc)
  local over_tab = not M.notab and over_view and cx >= tx and cx < tx + L.tab.w and cy >= ty and cy < ty + L.tab.h
  local hover
  if over_view and M.open and not over_tab then
    if cy < L.hb then
      for _, b in ipairs(M.hdr) do if cx >= b.x and cx < b.x + b.w then hover = { kind = "hdr", key = b.key } end end
    elseif cy >= L.gy and cy < L.gy + L.vis * L.rh then
      local i = math.floor((cy - L.gy) / L.rh) + 1 + M.scroll
      local r = M.rows[i]
      if r then
        if cx < L.lw then hover = { kind = "row", pitch = r.pitch }
        elseif cx >= L.gx and cx < L.gx + L.gw then
          local s = math.floor((cx - L.gx) / L.sw)
          if s >= 0 and s < M.nsteps then hover = { kind = "cell", pitch = r.pitch, s = s } end
        end
      end
    elseif cy >= L.vy and cx >= L.gx and cx < L.gx + L.gw then
      hover = { kind = "vel", s = math.floor((cx - L.gx) / L.sw), v = 127 * (1 - (cy - L.vy - 3) / math.max(1, vh - L.vy - math.floor(6 * M.sc) - 6)) }
    end
  end
  icpt((over_view and M.open) or over_tab or M.drag ~= nil)
  local st = reaper.JS_Mouse_GetState(3)
  local btn, rbtn = st & 1 == 1, st & 2 == 2
  local press, release = btn and not M.btn, M.btn and not btn
  local rpress = rbtn and not M.rbtn
  -- a quick tap (trackpad) can be shorter than one tick: the intercepted click message is the reliable sign
  if M.icpt and reaper.JS_WindowMessage_Peek then
    M.pt = M.pt or {}
    local seen = false
    for _, msg in ipairs({ "WM_LBUTTONDOWN", "WM_LBUTTONDBLCLK" }) do
      local ok, _, t = reaper.JS_WindowMessage_Peek(M.view, msg)
      if ok then
        if M.pt[msg] == nil then M.pt[msg] = t
        elseif t ~= M.pt[msg] then M.pt[msg] = t; seen = true end
      end
    end
    -- either sign counts, but one click only once (the message can arrive a moment after the button state)
    local now = reaper.time_precise()
    if press then M.pt_t = now
    elseif seen and not (M.pt_t and now - M.pt_t < 0.15) then press = true end
  elseif not M.icpt then
    M.pt = nil
  end
  M.btn, M.rbtn = btn, rbtn

  -- mouse wheel over the grid: scroll the rows
  if M.open and over_view and reaper.JS_WindowMessage_Peek then
    local ok, _, t, _, delta = reaper.JS_WindowMessage_Peek(M.view, "WM_MOUSEWHEEL")
    if ok and t ~= M.wheel_t then
      if M.wheel_t then
        local d = (delta or 0) > 0 and -1 or 1
        M.scroll = (M.scroll or 0) + d * 2
        M.last = nil
      end
      M.wheel_t = t
    end
  end

  if press then
    if over_tab then
      S.set_on(not M.open); M.last = nil
      reaper.JS_Window_InvalidateRect(M.view, 0, 0, vw, vh, true)
      return
    elseif hover and hover.kind == "hdr" then header_click(hover.key) return
    elseif hover and hover.kind == "row" then
      M.selrow = hover.pitch; M.last = nil
      S.listen(hover.pitch, S.vel(), chan(ed))
    elseif hover and hover.kind == "cell" then
      local c = M.cells[hover.pitch] and M.cells[hover.pitch][hover.s]
      M.drag = { kind = "paint", pitch = hover.pitch, want = c == nil, done = { [hover.s] = true }, first = hover.s }
      S.toggle(hover.pitch, hover.s, c == nil)
      if c == nil then S.listen(hover.pitch, S.vel(), chan(ed)) end
      M.notes = read_notes(ti.take); M.cells = S.model(M.notes, ti.qn0, M.res, M.nsteps); M.mkey = nil
      M.selrow = hover.pitch
      if not btn then M.drag = nil end
    elseif hover and hover.kind == "vel" then
      M.drag = { kind = "vel" }
      reaper.Undo_BeginBlock()
      if M.selrow then S.set_vel(M.selrow, hover.s, hover.v) end
    end
  end
  if M.off and reaper.time_precise() > M.off then M.off = nil; if S.audition_off then S.audition_off() end end
  if M.drag then
    local d = M.drag
    if btn then
      if d.kind == "paint" and hover and hover.kind == "cell" and hover.pitch == d.pitch and not d.done[hover.s] then
        d.done[hover.s] = true
        S.toggle(d.pitch, hover.s, d.want)
        if d.want and hover.s ~= d.first then S.listen(d.pitch, S.vel(), chan(ed)) end
        -- re-read so the next cell sees the new notes
        M.notes = read_notes(ti.take); M.cells = S.model(M.notes, ti.qn0, M.res, M.nsteps); M.mkey = nil
      elseif d.kind == "vel" and hover and hover.kind == "vel" and M.selrow then
        S.set_vel(M.selrow, hover.s, hover.v)
        M.last = nil
      end
    end
    if release or not btn then
      if d.kind == "vel" then reaper.MIDI_Sort(ti.take); reaper.Undo_EndBlock("IYLAV steps: velocity", -1); M.mkey = nil end
      M.drag = nil
    end
  end
  if rpress and hover and hover.kind == "cell" then cell_menu(hover.pitch, hover.s) return end

  -- playhead
  local play
  if M.open and reaper.GetPlayState() & 1 == 1 then
    local q = reaper.TimeMap_timeToQN(reaper.GetPlayPosition())
    if q >= ti.qn0 and q < ti.qn1 then
      local x = (q - ti.qn0) / M.res
      local s = math.floor(x)
      play = { s = s % M.nsteps, loop = s >= M.nsteps }
    end
  end
  -- REAPER draws its own playhead straight into the MIDI view; without a full repaint its old positions stay
  -- visible as stripes over the grid. While playing (and once after), the whole view is repainted every tick.
  local playing = M.open and reaper.GetPlayState() & 1 == 1
  if M.open and (playing or M.was_playing) then
    reaper.JS_Window_InvalidateRect(M.view, 0, 0, vw, vh, true)
    M.last = nil
  end
  M.was_playing = playing
  local key = table.concat({ tostring(M.open), M.mkey or "", vw, vh, M.mode, M.scroll or 0, tostring(M.selrow),
    hover and (hover.kind .. (hover.key or "") .. tostring(hover.pitch) .. tostring(hover.s)) or "",
    play and (play.s .. tostring(play.loop)) or "-", S.bars(), M.res, M.swing, S.vel(), base }, "|")
  if key ~= M.last and M.bm then
    M.last = key
    draw(M.open and vw or L.tab.w, M.open and vh or L.tab.h, L, hover, play)
    reaper.JS_Window_InvalidateRect(M.view, M.bx, M.by, M.bx + M.bw, M.by + M.bh, false)
  end
end

return S
