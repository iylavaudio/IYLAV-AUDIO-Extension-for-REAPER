-- IYLAV - Plug-in window: IYLAV's own face for REAPER's ReaEQ, ReaComp, ReaGate, ReaXcomp, ReaLimit, ReaVerbate and ReaDelay (1.101.475).
-- Opened by the Console (a module's header, L.own_window in channel_strip_lib.lua). It scales with the window, shows every parameter and
-- only sets the plug-in: the sound stays REAPER's. The parameters: rea_ui_lib.lua.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local M = dofile(dir .. "master_channel_lib.lua")
local L = M.L
local G = dofile(dir .. "group_bus_lib.lua")
local RU = dofile(dir .. "rea_ui_lib.lua").init(L)
local EQS = dofile(dir .. "eq_set_lib.lua").init(L, RU)
local HP = dofile(dir .. "headphone_lib.lua").init(L, RU, EQS)
reaper.gmem_attach(M.GMEM)
local HU, HELP = false, true                          -- the Console's language and its HELP key, followed while the window is open
local okl, LG = pcall(dofile, dir .. "lang_lib.lua")
local function settings()                               -- true = something changed
  local hu = okl and LG and LG.lang and LG.lang() == "hu" or false
  local he = reaper.GetExtState("Console", "help") ~= "0"
  local new = hu ~= HU or he ~= HELP
  HU, HELP = hu, he
  return new
end
settings()
local function H(en, hu) return HU and hu or en end
local TITLE = "IYLAV – Plug-in"
local EXT = L.WIN
local W0 = 1000                                     -- the design's width; everything is drawn in these units, S pixels each
local S, OX, OY = 1, 0, 0

-- ---------------------------------------------------------------- the plug-in it shows
local T = { tr = nil, fx = -1, tg = nil, fg = nil, m = nil, name = "" }
local function track_by_guid(g)
  local mt = reaper.GetMasterTrack(0)
  if reaper.GetTrackGUID(mt) == g then return mt end
  for i = 0, reaper.CountTracks(0) - 1 do local tr = reaper.GetTrack(0, i); if reaper.GetTrackGUID(tr) == g then return tr end end
end
local function fx_by_guid(tr, g)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    if reaper.TrackFX_GetFXGUID(tr, i) == g then return i end
    local cc = L.child_count(tr, i)
    if cc then for j = 0, cc - 1 do local a = L.child_addr(tr, i, j); if reaper.TrackFX_GetFXGUID(tr, a) == g then return a end end end
  end
  for i = 0, reaper.TrackFX_GetRecCount(tr) - 1 do                      -- the monitoring chain (the headphone EQ)
    if reaper.TrackFX_GetFXGUID(tr, 0x1000000 + i) == g then return 0x1000000 + i end
  end
  return -1
end
local ACCENT = { reaeq = { 0.86, 0.36, 0.29 }, reacomp = { 0.89, 0.70, 0.32 }, reagate = { 0.52, 0.77, 0.50 }, reaxcomp = { 0.48, 0.65, 0.82 },
  realimit = { 0.89, 0.42, 0.33 }, reaverbate = { 0.52, 0.70, 0.86 }, readelay = { 0.90, 0.60, 0.36 } }
local BANDC = { { 0.91, 0.52, 0.35 }, { 0.56, 0.72, 0.87 }, { 0.53, 0.79, 0.54 }, { 0.92, 0.43, 0.38 }, { 0.87, 0.74, 0.42 }, { 0.74, 0.60, 0.85 }, { 0.50, 0.80, 0.78 }, { 0.85, 0.65, 0.70 } }
-- the module's IN key: the panel's own switch where the Console has one, else the plug-in's on / off
local function panel_switch(tr, slot)
  local s = { [L.FX.flt] = L.S.flt_in, [L.FX.gate] = L.S.gate_in, [L.FX.comp] = L.S.c_in, [L.FX.eq] = L.S.eq_in, [L.DS] = L.S.ds_in }
  if s[slot] then return L.find_ctrl(tr), s[slot] end
  s = { [G.COMP] = G.S.c_in, [G.EQ] = G.S.eq_in, [G.DS] = G.S.ds_in }
  if s[slot] then return G.find_ctrl(tr), s[slot] end
  s = { [M.FX.eq] = M.S.eq_in, [M.FX.comp] = M.S.c_in, [M.FX.xcomp] = M.S.xc_in, [M.FX.lim] = M.S.l_in }
  if s[slot] then return M.find_ctrl(tr), s[slot] end
  return -1
end
-- the signal in front of the module chain (flow_tap.jsfx-inc): strip, bus and master give it, a plug-in in an insert has none
local TAP = 970000
local function tap_code()
  local s = T.slot
  if s == L.FX.flt or s == L.FX.gate or s == L.FX.comp or s == L.FX.eq or s == L.DS then
    local c = L.find_ctrl(T.tr); local n = c >= 0 and reaper.TrackFX_GetParam(T.tr, c, 40) or 0
    return n > 0 and 1000 + math.floor(n + 0.5) or 0
  elseif s == G.COMP or s == G.EQ or s == G.DS then
    local c = G.find_ctrl(T.tr); return c >= 0 and 2000 + math.floor(reaper.TrackFX_GetParam(T.tr, c, G.BUSK - 1) + 0.5) or 0
  elseif s == M.FX.lim then return M.trim_fx(T.tr) >= 0 and 3001 or 0           -- Master Trim sits right before the limiter
  elseif s == M.FX.eq or s == M.FX.comp or s == M.FX.xcomp then return M.find_ctrl(T.tr) >= 0 and 3000 or 0 end
  return 0
end
local function is_on() return reaper.TrackFX_GetEnabled(T.tr, T.fx) and not reaper.TrackFX_GetOffline(T.tr, T.fx) end
local function switch()
  local on = is_on()
  local c, p = panel_switch(T.tr, T.slot)
  if c >= 0 and p then reaper.TrackFX_SetParam(T.tr, c, p - 1, on and 0 or 1)
  else if not on then reaper.TrackFX_SetOffline(T.tr, T.fx, false) end; reaper.TrackFX_SetEnabled(T.tr, T.fx, not on) end
  reaper.Undo_OnStateChangeEx2(0, "IYLAV: " .. T.head .. (on and " off" or " on"), 2, -1)
end

-- ---------------------------------------------------------------- layout: boxes in design units
-- LAY = { h = height, items = { { it, x, y, w, r, band } … }, titles = { { text, x, y, w, colour } … }, graph = { kind, x, y, w, h } }
local LAY
local NAMES = { COMPRESSOR = { "COMPRESSOR", "KOMPRESSZOR" }, GATE = { "GATE", "GATE" }, LIMITER = { "LIMITER", "LIMITER" }, ROOM = { "ROOM", "TÉR" }, TONE = { "TONE", "HANGSZÍN" },
  OUTPUT = { "OUTPUT", "KIMENET" }, DETECTOR = { "DETECTOR", "DETEKTOR" }, MIDI = { "MIDI", "MIDI" }, MORE = { "MORE (named as in REAPER)", "TOVÁBBIAK (a REAPER neveivel)" }, HOST = { "REAPER", "REAPER" } }
local KN = { big = { cw = 114, ch = 136, r = 34 }, small = { cw = 92, ch = 108, r = 22 } }
local function layout(m)
  local o = { items = {}, titles = {} }
  local y, x0, gb = 64, 20, 0                        -- gb = bottom of a graph on the left: groups beside it start at x0
  local W = W0 - 20
  if m.kind == "reacomp" or m.kind == "reagate" or m.kind == "realimit" then
    o.graph = { "curve", 20, y, 420, m.kind == "realimit" and 268 or 300 }; x0, gb = 462, y + o.graph[5]
  elseif m.kind == "reaeq" then o.graph = { "eq", 20, y + 30, W - 20, 320 }; o.eqkeys = y; y = y + 366
  elseif m.kind == "reaxcomp" then o.graph = { "bands", 20, y, W - 20, 200 }; y = y + 216 end
  -- the bands: columns, at most 5 beside each other
  local function bands()
    local n = #m.bands; if n == 0 then return end
    local per = math.min(n, m.kind == "reaeq" and 5 or 4)
    for i = 1, n, per do
      local cw, rowh = (W - 20) / per, 0
      for k = 0, math.min(per, n - i + 1) - 1 do
        local b = m.bands[i + k]
        local x, yy = 20 + k * cw, y + 34
        local c = BANDC[(i + k - 1) % #BANDC + 1]
        o.titles[#o.titles + 1] = { (m.kind == "readelay" and H("TAP ", "LEÜTÉS ") or H("BAND ", "SÁV ")) .. b.n, x + 6, y, cw - 14, c, band = b }
        local knobs, keys = {}, {}
        for _, it in ipairs(b.items) do if it.scale == "key" then keys[#keys + 1] = it else knobs[#knobs + 1] = it end end
        local nper = m.kind == "readelay" and per == 1 and 8 or (cw > 400 and 6) or 3
        if m.kind == "reaeq" then nper = 3 elseif m.kind == "readelay" and per == 1 then nper = 8 end
        local w = (cw - 12) / nper
        local big = w > 88
        local ch, kr = big and 124 or 108, big and 29 or m.kind == "reaeq" and 24 or 22
        for q, it in ipairs(knobs) do
          local cx, cy = (q - 1) % nper, (q - 1) // nper
          o.items[#o.items + 1] = { it, x + 4 + cx * w, yy + cy * ch, w, kr, c }
        end
        yy = yy + math.ceil(#knobs / nper) * ch
        local kn = math.max(1, math.floor((cw - 12) / 104)); local kw = (cw - 12) / kn
        for q, it in ipairs(keys) do o.items[#o.items + 1] = { it, x + 4 + ((q - 1) % kn) * kw, yy + ((q - 1) // kn) * 34, math.min(kw - 6, 130), 0, c } end
        yy = yy + math.ceil(#keys / kn) * 34
        rowh = math.max(rowh, yy - y)
      end
      y = y + rowh + 12
    end
  end
  for _, g in ipairs(#m.bands > 0 and RU.GROUPS_BANDS or RU.GROUPS) do
    local l = m.groups[g]
    if g == "band" then if #m.bands > 0 then if y < gb then y = gb + 14; x0 = 20 end; bands(); o.last = nil end
    elseif l and #l > 0 then
      local k = (g == "MORE" or g == "HOST" or g == "MIDI") and KN.small or KN.big
      if y >= gb - 30 and x0 > 20 then x0 = 20; y = math.max(y, gb + 14) end
      local x = x0
      -- small groups stand beside each other when there is room
      local knobs, keys = {}, {}
      for _, it in ipairs(l) do if it.scale == "key" or it.scale == "choice" then keys[#keys + 1] = it else knobs[#knobs + 1] = it end end
      local kw = 140
      for _, it in ipairs(keys) do if it.scale == "choice" then kw = 246 end end
      local need = #knobs * k.cw + (#keys > 0 and kw + 8 or 0)
      local last = o.last
      if last and last.y and last.x + need <= W and last.h >= k.ch and last.y >= (x0 > 20 and 0 or gb) then x = last.x + 16; y = last.y else x = x0 end
      o.titles[#o.titles + 1] = { H(NAMES[g][1], NAMES[g][2]), x, y, math.min(need, W - x) - 8 }
      local yy, xx, top = y + 28, x, y
      for _, it in ipairs(knobs) do
        if xx + k.cw > W + 1 then xx = x; yy = yy + k.ch end
        o.items[#o.items + 1] = { it, xx, yy, k.cw, k.r }
        xx = xx + k.cw
      end
      if #keys > 0 then
        if xx + kw > W + 1 then xx = x; yy = yy + k.ch end
        local ky = yy + 6
        for q, it in ipairs(keys) do
          if it.scale == "choice" then o.items[#o.items + 1] = { it, xx + 6, ky, kw - 8, 0 }; ky = ky + 58
          else o.items[#o.items + 1] = { it, xx + 6, ky, it.group == "HOST" and 100 or 132, 0 }; ky = ky + 36 end
        end
        xx = xx + kw + 8
      end
      local beside = last and y == last.y and x > x0
      o.last = { x = xx, y = (yy == top + 28) and top or nil, h = beside and last.h or k.ch }
      y = math.max(yy + k.ch + 6, beside and last.bot or 0); o.last.bot = y
    end
  end
  o.h = math.max(y, gb + 14) + 34                    -- the help line
  o.last = nil
  return o
end

-- ---------------------------------------------------------------- drawing
local LK
local inext = 20
local kcache = {}
local function px(x) return OX + x * S end
local function py(y) return OY + y * S end
local function col(c, a) LK.raw_set(c[1], c[2], c[3], a or 1) end
local INK, INK2, CREAM = { 0.09, 0.08, 0.07 }, { 0.22, 0.21, 0.19 }, { 0.925, 0.894, 0.816 }
local LCD, HOT = { 1.0, 0.37, 0.24 }, { 1.0, 0.80, 0.42 }
local WELL, GRID, GTXT = { 0.128, 0.034, 0.026 }, { 0.330, 0.105, 0.072 }, { 0.72, 0.25, 0.17 }      -- the red display glass of the transport bar
local function font(sz, b) gfx.setfont(b and 2 or 1, "Arial", math.max(8, math.floor(sz * S + 0.5)), b and string.byte("b") or 0) end
local function text(s, x, y, al, w)                  -- al: 0 left, 1 middle, 2 right of w; too long = smaller by cutting
  s = tostring(s)
  if w then local tw = gfx.measurestr(s); while tw > w * S and #s > 2 do s = s:gsub("[^\128-\191][\128-\191]*$", ""); tw = gfx.measurestr(s) end end
  local tw = gfx.measurestr(s)
  gfx.x = math.floor(px(x) + (al == 1 and ((w or 0) * S - tw) / 2 or al == 2 and (w or 0) * S - tw or 0) + 0.5); gfx.y = math.floor(py(y) + 0.5)
  gfx.drawstr(s)
end
local function box(x, y, w, h) gfx.rect(math.floor(px(x)), math.floor(py(y)), math.ceil(w * S), math.ceil(h * S), 1) end
local mx, my, cap, press, dbl, wheel = -1, -1, 0, false, false, 0
local function over(x, y, w, h) return mx >= x and mx < x + w and my >= y and my < y + h end
local TIP                                              -- the help of what lies under the mouse: { title, line, … }
local DRAG
local function key(x, y, w, h, t, on, tip)
  local hot = over(x, y, w, h) and not DRAG
  col({ 0.05, 0.045, 0.04 }, 0.55); box(x, y + 1.5, w, h)
  if on then LK.raw_set(0.86, 0.82, 0.72, 1) else LK.raw_set(0.285, 0.270, 0.250, 1) end
  box(x, y, w, h)
  LK.raw_set(1, 1, 1, on and 0.35 or 0.14); box(x, y, w, 1)
  if hot then LK.raw_set(1, 1, 1, 0.10); box(x, y, w, h); TIP = type(tip) == "string" and { t, tip } or tip or TIP end
  col(on and INK or CREAM); font(14, true); text(t, x + 3, y + (h - 17) / 2, 1, w - 6)
  return hot and press
end
local function knob(x, y, r, t, c, dead)              -- middle, radius in design units
  local rp = math.floor(r * S * 2 + 0.5) / 2
  local e = kcache[rp]
  if not e then
    local p = LK.part("hw_knob", rp * 2.95)
    local id = inext; inext = inext + 1
    local sz = math.ceil(rp * 3.1) + 2; local m = sz / 2
    gfx.setimgdim(id, -1, -1); gfx.setimgdim(id, sz, sz)
    local od = gfx.dest; gfx.dest = id
    if p then LK.blit(p, m, m) else LK.raw_set(0.12, 0.115, 0.11, 1); gfx.circle(m, m, rp * 0.8, 1, 1) end
    LK.raw_set(0.12, 0.11, 0.10, 1)
    for k = 0, 10 do
      local a = math.rad(-135 + 27 * k); local l = k % 5 == 0 and 1.21 or 1.16
      gfx.line(m + math.sin(a) * rp * 1.06, m - math.cos(a) * rp * 1.06, m + math.sin(a) * rp * l, m - math.cos(a) * rp * l, 1)
    end
    gfx.dest = od
    e = { id = id, sz = sz, c = m }; kcache[rp] = e
  end
  gfx.a, gfx.mode = 1, 0
  local X, Y = math.floor(px(x) - e.c + 0.5), math.floor(py(y) - e.c + 0.5)
  gfx.blit(e.id, 1, 0, 0, 0, e.sz, e.sz, X, Y, e.sz, e.sz)
  X, Y = X + e.c, Y + e.c
  local a = math.rad(-135 + 270 * t); local dx, dy = math.sin(a), -math.cos(a)
  col(c, dead and 0.35 or 1)
  local n = math.max(3, math.ceil(rp * 0.13) + 1)
  for o = 0, n - 1 do
    local w = (o / (n - 1) - 0.5) * rp * 0.12
    gfx.line(X + dx * rp * 0.24 - dy * w, Y + dy * rp * 0.24 + dx * w, X + dx * rp * 0.70 - dy * w, Y + dy * rp * 0.70 + dx * w, 1)
  end
end
local function thick(x1, y1, x2, y2, w)               -- pixels
  for o = 0, w - 1 do local d = o - (w - 1) / 2
    if math.abs(x2 - x1) > math.abs(y2 - y1) then gfx.line(x1, y1 + d, x2, y2 + d, 1) else gfx.line(x1 + d, y1, x2 + d, y2, 1) end end
end
local function undo(what) reaper.Undo_OnStateChangeEx2(0, "IYLAV: " .. T.head .. " – " .. what, 2, -1) end
local function ask(it)                                 -- type a value
  local ok, s = reaper.GetUserInputs(T.head, 1, it.label .. (it.unit ~= "" and " (" .. it.unit .. ")" or "") .. ",extrawidth=60", RU.show(it))
  if not ok then return end
  local v = L.parse_input and L.parse_input(s) or tonumber(s)
  if s:lower():find("off") or s:lower():find("ki") or s:lower():find("%-inf") then v = -math.huge end
  if not v then return end
  if not it.lo then                                    -- no known unit: the plug-in's own number, looked up through what it shows
    L.set_value(T.tr, T.fx, it.p, v); it.raw = nil
  else RU.set(T.tr, T.fx, it, v) end
  undo(it.label)
end
local function default(it)
  if it.def == nil then return end
  RU.set(T.tr, T.fx, it, it.def); undo(it.label)
end
-- one movement of a knob by d (a part of its whole way)
local function turn(it, d)
  if not DRAG or DRAG.it ~= it then return end
  DRAG.pos = math.max(0, math.min(1, DRAG.pos + d))
  RU.set_pos(T.tr, T.fx, it, DRAG.pos)
end

local function gr() local ok, s = reaper.TrackFX_GetNamedConfigParm(T.tr, T.fx, "GainReduction_dB"); return ok and math.abs(tonumber(s) or 0) or nil end
-- the last seconds of the signal: level in front of the plug-in (dB, 100 a second) and the gain reduction at that moment
local SIG = { n = 0, N = 512, lv = {}, gr = {}, w = nil, now = -150 }
local function sig_reset() SIG.n, SIG.w, SIG.now, SIG.lv, SIG.gr = 0, nil, -150, {}, {} end
local function sig_read()                             -- true = something new
  if T.code == 0 then return false end
  reaper.gmem_write(TAP, T.code)
  local w = math.floor(reaper.gmem_read(TAP + 1))
  if not SIG.w or w < SIG.w or w - SIG.w > 1000 then SIG.w = w return false end
  if w == SIG.w then return false end
  local g0, g1, k = SIG.gl or T.gr or 0, T.gr or 0, w - SIG.w
  local pk = 0
  for i = 1, k do
    local v = reaper.gmem_read(TAP + 10 + (SIG.w + i - 1) % 1024)
    pk = math.max(pk, v)
    SIG.n = SIG.n + 1
    SIG.lv[SIG.n % SIG.N] = v > 1e-7 and 20 * math.log(v, 10) or -150
    SIG.gr[SIG.n % SIG.N] = g0 + (g1 - g0) * i / k
  end
  SIG.w, SIG.gl = w, g1
  pk = pk > 1e-7 and 20 * math.log(pk, 10) or -150
  SIG.now = math.max(pk, SIG.now - 60 * k / 100)       -- falls 60 dB a second
  return true
end

local function kfmt(f) return f < 1000 and string.format("%.0f Hz", f) or string.format("%.1f kHz", f / 1000) end
local function draw_curve(g)
  local x, y, w, h = g[2], g[3], g[4], g[5]
  local m, k = T.m, T.m.kind
  local LO = k == "reagate" and -80 or -60
  local function X(v) return px(x + (math.max(LO, math.min(0, v)) - LO) / -LO * w) end
  local function Y(v) return py(y + h - (math.max(LO, math.min(0, v)) - LO) / -LO * h) end
  col(WELL); box(x, y, w, h)
  font(12.5)
  for v = LO + (k == "reagate" and 20 or 12), -1, k == "reagate" and 20 or 12 do
    col(GRID); gfx.line(X(v), py(y), X(v), py(y + h), 0); gfx.line(px(x), Y(v), px(x + w), Y(v), 0)
    col(GTXT); text(tostring(v), x + (v - LO) / -LO * w + 3, y + h - 15); text(tostring(v), x + 3, y + h - (v - LO) / -LO * h - 14)
  end
  -- the signal running behind the curve: what comes in, and in colour what the plug-in takes away
  local c = ACCENT[k]
  local mk = 0
  if T.code ~= 0 and SIG.n > 0 then
    local n, bot = math.floor(w * S), py(y + h)
    for i = 0, n - 1 do
      local q = SIG.n - math.floor((n - 1 - i) / n * 500)
      local lv = q > 0 and SIG.lv[q % SIG.N]
      if lv and lv > LO then
        local a, b = Y(lv), Y(lv - (SIG.gr[q % SIG.N] or 0))
        LK.raw_set(0.46, 0.17, 0.115, 0.85); gfx.line(px(x) + i, b, px(x) + i, bot - 1, 0)
        if b > a + 0.5 then col(c, 0.62); gfx.line(px(x) + i, a, px(x) + i, b, 0) end
      end
    end
  end
  col(GRID); gfx.line(X(LO), Y(LO), X(0), Y(0), 1)
  local function val(gr_, lab, d) local it = RU.find(m, gr_, lab); return it and it.v or d end
  local thr, f
  if k == "reacomp" then
    thr = val("COMPRESSOR", "THRESHOLD", 0)
    local ra, kn, mk = val("COMPRESSOR", "RATIO", 1), val("COMPRESSOR", "KNEE", 0), val("COMPRESSOR", "WET / MAKE-UP", 0)
    f = function(v) return RU.comp_out(v, thr, ra, kn) + mk end
  elseif k == "realimit" then
    thr = val("LIMITER", "THRESHOLD", 0); local ce = val("LIMITER", "CEILING", 0)
    f = function(v) return RU.limit_out(v, thr, ce) end
  else
    thr = val("GATE", "THRESHOLD", -60); local dry = val("OUTPUT", "DRY / RANGE", -math.huge)
    f = function(v) return v >= thr and v or v + dry end
  end
  col(c, 0.85); gfx.line(X(thr), py(y), X(thr), py(y + h), 0)
  if k == "reagate" then local hy = val("GATE", "HYSTERESIS", 0); if hy < -0.05 then col(c, 0.4); gfx.line(X(thr + hy), py(y), X(thr + hy), py(y + h), 0) end end
  col(LCD)
  local th = math.max(2, math.floor(2.2 * S))
  local lx, ly
  for i = 0, 100 do
    local v = LO - LO * i / 100
    local ax, ay = X(v), Y(f(v))
    if lx then thick(lx, ly, ax, ay, th) end
    lx, ly = ax, ay
  end
  col(c); gfx.circle(X(thr), Y(k == "reagate" and thr or f(thr)), 6 * S, 1, 1)
  -- where the signal is now: in, and out by what the plug-in reports
  if T.code ~= 0 and SIG.now > LO then
    local out = f(SIG.now)
    if k == "reacomp" then out = SIG.now - (T.gr or 0) + ((RU.find(m, "COMPRESSOR", "WET / MAKE-UP") or {}).v or 0) end
    col({ 1, 1, 1 }, 0.75); gfx.line(X(SIG.now), Y(out), X(SIG.now), py(y + h), 0)
    col({ 0.05, 0.05, 0.05 }); gfx.circle(X(SIG.now), Y(out), 7.5 * S, 1, 1); col({ 1, 1, 1 }); gfx.circle(X(SIG.now), Y(out), 5.5 * S, 1, 1)
  end
  font(16, true)
  if T.gr and k ~= "reagate" then col({ 0.05, 0.05, 0.05 }, 0.7); box(x + 6, y + 6, 104, 24); col(LCD); text(string.format("GR %.1f dB", T.gr < 0.05 and 0 or -T.gr), x + 6, y + 9, 1, 104) end
  if T.code ~= 0 then
    col({ 0.05, 0.05, 0.05 }, 0.7); box(x + w - 110, y + 6, 104, 24); col(LCD); text(SIG.now > -100 and string.format("IN %.1f dB", SIG.now) or "IN  –", x + w - 110, y + 9, 1, 104)
  end
  if over(x, y, w, h) and not DRAG then
    TIP = { H("IN → OUT", "BE → KI"), H("Left to right = the level that comes in, bottom to top = what comes out. Drag = THRESHOLD.", "Balról jobbra a bejövő szint, alulról felfelé a kimenő. Húzás = THRESHOLD.") }
    if T.code ~= 0 then TIP[3] = H("Grey = the sound before the module chain, coloured = what the plug-in takes away, white dot = the level now.", "Szürke = a hang a modulok előtt, színes = amit a plugin elvesz belőle, fehér pont = a mostani szint.") end
    if press then
      local it = RU.find(m, k == "reacomp" and "COMPRESSOR" or k == "realimit" and "LIMITER" or "GATE", "THRESHOLD")
      if it then DRAG = { it = it, graph = function() local v = LO + math.max(0, math.min(1, (mx - x) / w)) * -LO; RU.set(T.tr, T.fx, it, math.max(it.lo, math.floor(v * 2 + 0.5) / 2)) end } end
    end
  end
end

local function fx_of(f, x, w) return x + math.log(math.max(20, math.min(20000, f)) / 20) / math.log(1000) * w end
local function of_fx(X, x, w) return 20 * 1000 ^ math.max(0, math.min(1, (X - x) / w)) end
local FL = { 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000 }
local function freq_grid(x, y, w, h)
  col(WELL); box(x, y, w, h); font(12.5)
  for _, f in ipairs(FL) do
    local X = fx_of(f, x, w)
    col(GRID); gfx.line(px(X), py(y), px(X), py(y + h), 0)
    col(GTXT); text(f < 1000 and tostring(f) or (f // 1000) .. "k", X + 3, y + h - 15)
  end
end
-- the spectrum of the sound in front of the chain: 8192 samples (Hann), 161 points from 20 Hz to 20 kHz, 3 dB per octave tilt around 1 kHz
local AN = { on = reaper.GetExtState(EXT, "an") ~= "0", ph = reaper.GetExtState(EXT, "ph") == "1", N = 8192, P = 160, db = {} }
local function an_read(now)
  if not AN.on or T.code == 0 or not reaper.new_array then return false end
  reaper.gmem_write(TAP + 2, 1)
  local w = math.floor(reaper.gmem_read(TAP + 3))
  if w == AN.w or now - (AN.t or 0) < 1 / 15 then return false end
  local N = AN.N
  if not AN.buf then
    AN.buf = reaper.new_array(N); AN.win = {}
    for i = 0, N - 1 do AN.win[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / N) end
    for i = 0, N - 1 do AN.buf[i + 1] = AN.win[i] * math.sin(2 * math.pi * 512 * i / N) end      -- a full-scale tone tells the scale of REAPER's FFT
    AN.buf.fft_real(N, true)
    AN.ref = math.max(1e-9, math.sqrt(AN.buf[1025] ^ 2 + AN.buf[1026] ^ 2))
  end
  AN.t, AN.w = now, w
  local s = w - N
  local rd, base, win, buf = reaper.gmem_read, TAP + 1040, AN.win, AN.buf
  for i = 0, N - 1 do buf[i + 1] = rd(base + ((s + i) & 16383)) * win[i] end
  buf.fft_real(N, true)
  local sr = reaper.gmem_read(TAP + 4); if sr < 8000 then sr = 48000 end
  local new = {}
  for p = 0, AN.P do
    local f0, f1 = 20 * 1000 ^ ((p - 0.5) / AN.P) * N / sr, 20 * 1000 ^ ((p + 0.5) / AN.P) * N / sr
    local e = 0
    if f1 - f0 < 1 then                                  -- between two bins: in a straight line
      local b = (f0 + f1) / 2; local i = math.floor(b); local t = b - i
      local function mg(k) k = math.max(1, math.min(N // 2 - 1, k)); return math.sqrt(buf[2 * k + 1] ^ 2 + buf[2 * k + 2] ^ 2) end
      e = mg(i) * (1 - t) + mg(i + 1) * t
    else
      for k = math.max(1, math.ceil(f0)), math.min(N // 2 - 1, math.floor(f1)) do local v = buf[2 * k + 1] ^ 2 + buf[2 * k + 2] ^ 2; if v > e then e = v end end
      e = math.sqrt(e)
    end
    local v = 20 * math.log(math.max(1e-9, e / AN.ref), 10) + 3 * math.log(20 * 1000 ^ (p / AN.P) / 1000, 2)
    local o = AN.db[p] or -150
    new[p] = v > o and v or o + (v - o) * 0.22
  end
  AN.db = new
  return true
end
local EQB = {}                                         -- per band: type, on – read a few times a second
local function draw_eq(g)
  local x, y, w, h = g[2], g[3], g[4], g[5]
  freq_grid(x, y, w, h)
  local R = 18
  local function Y(v) return py(y + h / 2 - math.max(-R, math.min(R, v)) / R * h / 2) end
  for v = -12, 12, 6 do
    col(v == 0 and { 0.55, 0.18, 0.12 } or GRID); gfx.line(px(x), Y(v), px(x + w), Y(v), 0)
    col(GTXT); text((v > 0 and "+" or "") .. v, x, y + h / 2 - v / R * h / 2 - 14, 2, w - 4)
  end
  local ky = LAY.eqkeys - 4
  if key(x, ky, 110, 28, "+  " .. H("BAND", "SÁV"), false, H("A new bell at 1 kHz; a double-click in the graph puts one there.", "Új harang 1 kHz-en; a grafikonon dupla kattintás oda tesz egyet.")) then T.add = { 1000, 0 } end
  if key(x + 118, ky, 120, 28, "ANALYZER", AN.on, T.code ~= 0 and H("The spectrum: filled = before the EQ, line = after it.", "A spektrum: kitöltött = az EQ előtt, vonal = utána.") or H("Only in the Console's own EQ places.", "Csak a Console saját EQ-helyein.")) then
    AN.on = not AN.on; reaper.SetExtState(EXT, "an", AN.on and "1" or "0", true); AN.db = {} end
  if key(x + 246, ky, 90, 28, H("PHASE", "FÁZIS"), AN.ph, H("How much the EQ turns the phase, -180 … +180 degrees.", "Mennyit forgat az EQ a fázison, -180 … +180 fok.")) then
    AN.ph = not AN.ph; reaper.SetExtState(EXT, "ph", AN.ph and "1" or "0", true) end
  -- a whole curve that was set for you: how much of it (Tone Match, the headphone correction), and which headphone
  local hp, tm = T.slot == HP.NAME, T.slot == "Tone Match"
  if hp or tm then
    local k = hp and HP.amount() or EQS.tone_k(T.tr)
    col(INK); font(14, true); text("AMOUNT", x + w - 312, ky + 6, 0, 62)
    for i, a in ipairs({ 25, 50, 75, 100 }) do
      if key(x + w - 246 + (i - 1) * 62, ky, 58, 28, a .. " %", math.abs(k - a) < 0.5, { "AMOUNT", H("How much of the correction is used. What you changed by hand stays in proportion.", "A korrekció mekkora része szól. Amit kézzel változtattál, arányosan megmarad.") }) then T.amount = a end
    end
  end
  if hp and key(x + 346, ky, 290, 28, HP.label() or H("choose your headphone", "válassz fejhallgatót"), false, { H("HEADPHONE", "FEJHALLGATÓ"), H("Your headphone: its sound is corrected towards neutral. Only what you hear, never the render.", "A fejhallgatód: a hangját semleges felé igazítja. Csak azt, amit hallasz, a rendert soha.") }) then T.phones = true end
  local sr = tonumber(select(2, reaper.GetAudioDeviceInfo("SRATE", ""))) or 48000
  local K = {}
  for i, b in ipairs(T.m.bands) do
    local e = EQB[b.n]
    if e and e.on and b.FREQ and b.GAIN then
      K[#K + 1] = { RU.eq_coef(e.ty, b.FREQ.v or 1000, b.GAIN.v == -math.huge and -90 or b.GAIN.v or 0, b.WIDTH and b.WIDTH.v or 2, sr), i }
    end
  end
  local out = RU.find(T.m, "OUTPUT", "OUTPUT"); out = out and out.v or 0; if out == -math.huge then out = 0 end
  local n = 160
  local sum = {}
  for i = 0, n do sum[i] = out end
  for _, k in ipairs(K) do k[3] = {}; for i = 0, n do local v = RU.eq_mag(k[1], 20 * 1000 ^ (i / n), sr); k[3][i] = v; sum[i] = sum[i] + v end end
  -- the analyzer: 0 dBFS at the top, -90 at the bottom
  if AN.on and AN.db[0] then
    local bot = math.floor(py(y + h))
    local function A(v) return py(y + math.max(0, math.min(1, -v / 90)) * h) end
    for i = 1, n do
      local xa, xb = math.floor(px(x + (i - 1) / n * w)), math.floor(px(x + i / n * w))
      local a = math.floor(A((AN.db[i - 1] + AN.db[i]) / 2))
      LK.raw_set(0.72, 0.25, 0.17, 0.20); gfx.rect(xa, a, xb - xa, bot - a, 1)
      LK.raw_set(0.85, 0.31, 0.21, 0.85); gfx.line(xa, A(AN.db[i - 1] + sum[i - 1]), xb, A(AN.db[i] + sum[i]), 1)
    end
  end
  for _, k in ipairs(K) do
    col(BANDC[(k[2] - 1) % #BANDC + 1], 0.16)
    local y0 = Y(0)
    for i = 0, n do
      local v = k[3][i]
      if i > 0 then
        local xa, xb, yy = math.floor(px(x + (i - 1) / n * w)), math.floor(px(x + i / n * w)), Y(v)
        gfx.rect(xa, math.min(y0, yy), xb - xa, math.abs(yy - y0), 1)
      end
    end
  end
  col(LCD)
  local th = math.max(2, math.floor(2.2 * S))
  for i = 1, n do thick(px(x + (i - 1) / n * w), Y(sum[i - 1]), px(x + i / n * w), Y(sum[i]), th) end
  if AN.ph then
    font(12.5); col({ 0.66, 0.56, 0.86 })
    text("+180°", x + 4, y + 3); text("-180°", x + 4, y + h - 34)
    local lp
    for i = 0, n do
      local p = 0
      for _, k in ipairs(K) do p = p + RU.eq_phase(k[1], 20 * 1000 ^ (i / n), sr) end
      while p > math.pi do p = p - 2 * math.pi end
      while p < -math.pi do p = p + 2 * math.pi end
      if lp and math.abs(p - lp) < 4 then gfx.line(px(x + (i - 1) / n * w), py(y + h / 2 - lp / math.pi * h / 2), px(x + i / n * w), py(y + h / 2 - p / math.pi * h / 2), 1) end
      lp = p
    end
  end
  -- the points
  local hit
  for i, b in ipairs(T.m.bands) do
    local e = EQB[b.n]
    if e and b.FREQ and b.GAIN and b.FREQ.v then
      local gain = (e.ty == 0 or e.ty == 5 or e.ty == 3) and 0 or (b.GAIN.v == -math.huge and -R or b.GAIN.v or 0)
      local X, YY = fx_of(b.FREQ.v, x, w), y + h / 2 - math.max(-R, math.min(R, gain)) / R * h / 2
      if (mx - X) ^ 2 + (my - YY) ^ 2 < 15 ^ 2 and not DRAG then hit = { b, e, i } end
      col({ 0.05, 0.05, 0.05 }); gfx.circle(px(X), py(YY), 14 * S, 1, 1)
      col(BANDC[(i - 1) % #BANDC + 1], e.on and 1 or 0.35); gfx.circle(px(X), py(YY), 12 * S, 1, 1)
      col(INK); font(15, true); text(tostring(b.n), X - 10, YY - 9, 1, 20)
    end
  end
  if not hit and not DRAG and over(x, y, w, h) then
    local f = of_fx(mx, x, w)
    TIP = { H("EQ CURVE", "EQ-GÖRBE"), kfmt(f) .. " – " .. H(RU.region(f)), H("Double-click = a new band here.", "Dupla kattintás = új sáv ide.") }
    if dbl then T.add = { of_fx(mx, x, w), math.floor(math.max(-R, math.min(R, (y + h / 2 - my) / (h / 2) * R)) * 2 + 0.5) / 2 }; dbl = false; press = false end
  end
  if hit then
    local b, e = hit[1], hit[2]
    TIP = { H("BAND ", "SÁV ") .. b.n .. " – " .. (RU.TYPES[e.ty] or "?"), H("Drag = frequency and gain, wheel = width, double-click = 0 dB.", "Húzás = frekvencia és erősítés, görgő = szélesség, dupla kattintás = 0 dB."),
      kfmt(b.FREQ.v) .. " – " .. H(RU.region(b.FREQ.v)) }
    if wheel ~= 0 and b.WIDTH then
      local it = b.WIDTH; RU.set_pos(T.tr, T.fx, it, RU.pos(it) + (wheel > 0 and 0.02 or -0.02)); wheel = 0; T.wheel_undo = { reaper.time_precise(), it.label }
    elseif dbl then default(b.GAIN); dbl = false; press = false
    elseif press then
      DRAG = { it = b.FREQ, graph = function()
        RU.set(T.tr, T.fx, b.FREQ, of_fx(mx, x, w))
        if e.ty == 1 or e.ty == 2 or e.ty == 4 then RU.set(T.tr, T.fx, b.GAIN, math.floor(math.max(-R, math.min(R, (y + h / 2 - my) / (h / 2) * R)) * 10 + 0.5) / 10) end
      end }
    end
  end
end

local function draw_bands(g)
  local x, y, w, h = g[2], g[3], g[4], g[5]
  freq_grid(x, y, w, h)
  local LO = -60
  local function Y(v) return y + h * math.max(LO, math.min(0, v)) / LO end
  for v = -48, -12, 12 do col(GRID); gfx.line(px(x), py(Y(v)), px(x + w), py(Y(v)), 0); col(GTXT); text(tostring(v), x, Y(v) - 14, 2, w - 4) end
  local left = x
  local n = #T.m.bands
  for i, b in ipairs(T.m.bands) do
    local f, t = b["UP TO"], b.THRESHOLD
    if f and t and f.v and t.v then
      local r = i == n and x + w or math.max(left, fx_of(f.v, x, w))
      local c = BANDC[(i - 1) % #BANDC + 1]
      local on = not b.ON or b.ON.on
      local ty = Y(t.v)
      col(c, on and 0.20 or 0.07); box(left, ty, r - left, y + h - ty)
      col(c, on and 1 or 0.35); box(left, ty - 1, r - left, 2)
      font(16, true); text(tostring(b.n), left, y + 6, 1, r - left)
      if i < n then
        col(LCD); box(r - 1, y, 2, h)
        if math.abs(mx - r) < 6 and over(x, y, w, h) and not DRAG then
          TIP = { H("BAND ", "SÁV ") .. b.n .. " – " .. f.label, H("Drag = where the band ends.", "Húzás = a sáv határa.") }
          if press then press = false; DRAG = { it = f, graph = function() RU.set(T.tr, T.fx, f, of_fx(mx, x, w)) end } end
        end
      end
      if not DRAG and mx > left + 6 and mx < r - 6 and math.abs(my - ty) < 9 then
        TIP = { H("BAND ", "SÁV ") .. b.n .. " – THRESHOLD", H("Drag = above this level the band is turned down.", "Húzás = e fölött a szint fölött halkul a sáv.") }
        if press then press = false; DRAG = { it = t, graph = function() RU.set(T.tr, T.fx, t, math.floor(math.max(LO, math.min(0, (my - y) / h * LO)) * 2 + 0.5) / 2) end } end
      end
      left = r
    end
  end
  if T.gr then col(LCD); font(15, true); text(string.format("GR %.1f dB", T.gr < 0.05 and 0 or -T.gr), x + 8, y + 6) end
end

local function item_tip(it)
  local b = it.band
  local o = { (b and (T.m.kind == "readelay" and H("TAP ", "LEÜTÉS ") or H("BAND ", "SÁV ")) .. b .. " – " or "") .. it.label, H(it.en or it.name, it.hu or it.name) }
  if not it.known then o[2] = H("REAPER's own setting: ", "A REAPER saját beállítása: ") .. it.name end
  local s = RU.start(T.m.kind, it.label, T.slot)
  if s then o[#o + 1] = H(s[1], s[2]) end
  if T.m.kind == "reaeq" and b and (it.label == "FREQ" or it.label == "GAIN") then
    local f = T.m.by[b].FREQ; f = f and f.v
    if f then o[#o + 1] = kfmt(f) .. " – " .. H(RU.region(f)) end
  end
  return o
end
local function draw_item(e)
  local it, x, y, w, r, c = e[1], e[2], e[3], e[4], e[5], e[6]
  c = c or ACCENT[T.m.kind]
  if it.scale == "key" then
    if key(x, y, w, 28, it.label, it.on, item_tip(it)) then RU.toggle(T.tr, T.fx, it); undo(it.label) end
    return
  end
  if it.scale == "choice" then
    col(INK); font(14, true); text(it.label, x, y)
    if key(x, y + 20, w, 28, RU.choice(it, HU), false, item_tip(it)) then T.pick = it end
    col(CREAM); local ax, ay = px(x + w - 15), py(y + 32); gfx.triangle(ax - 5 * S, ay, ax + 5 * S, ay, ax, ay + 6 * S)
    return
  end
  local cx, cy = x + w / 2, y + 23 + r * 1.2
  local ls = r > 30 and 15 or r > 25 and 14 or 13
  local t = DRAG and DRAG.it == it and DRAG.pos or RU.pos(it)
  col(INK); font(ls, true); text(it.label, x, y, 1, w)
  knob(cx, cy, r, t, c)
  col(INK2); font(ls + 1); text(RU.show(it), x, cy + r * 1.22, 1, w)
  if over(x, y, w, 23 + r * 2.42 + 18) and not DRAG then
    TIP = item_tip(it)
    if dbl then default(it); dbl = false; press = false
    elseif press and (cap & 16) ~= 0 then T.ask = it
    elseif press then DRAG = { it = it, pos = RU.pos(it), y = my, x = mx }
    elseif wheel ~= 0 then
      RU.set_pos(T.tr, T.fx, it, RU.pos(it) + (wheel > 0 and 1 or -1) * ((cap & 8) ~= 0 and 0.002 or 0.01)); wheel = 0
      T.wheel_undo = { reaper.time_precise(), it.label }
    end
  end
end

-- the help bubble, as in the Console: with its HELP key on, after a moment, never while something is turned
local BUB = { wait = false }
local function covered()                                -- another window (REAPER WINDOW, a menu) lies over this one under the mouse
  local R = reaper
  if not (R.JS_Window_FromPoint and R.JS_Window_Find and R.JS_Window_IsChild) then return false end
  local h, w = R.JS_Window_Find(TITLE, true), R.JS_Window_FromPoint(R.GetMousePosition())
  if h and w and (w == h or R.JS_Window_IsChild(h, w)) then BUB.seen = true return false end
  return h ~= nil and BUB.seen == true
end
local function bubble()
  BUB.wait = false
  if not TIP or not HELP or DRAG or (cap & 1) == 1 then BUB.id = nil return end
  local now = reaper.time_precise()
  if BUB.id ~= TIP[1] then BUB.id, BUB.t = TIP[1], now end
  if now - BUB.t < 0.45 then BUB.wait = true return end
  if covered() then return end
  local ret = gfx.ext_retina > 1 and gfx.ext_retina or 1
  local fz = math.floor(17 * math.max(ret, S) + 0.5)
  local pad = math.floor(fz * 0.7)
  local maxw = math.min(gfx.w - 4 - pad * 2, fz * 30)
  local function fnt(k) gfx.setfont(k == 1 and 4 or 3, "Arial", fz, k == 1 and string.byte("b") or 0) end
  local ls, w, lh = {}, 0, 0
  for k, s in ipairs(TIP) do
    fnt(k)
    local cur = ""
    for word in tostring(s):gmatch("%S+") do
      local try = cur == "" and word or cur .. " " .. word
      if cur ~= "" and gfx.measurestr(try) > maxw then ls[#ls + 1] = { cur, k }; cur = word else cur = try end
    end
    ls[#ls + 1] = { cur, k }
  end
  for _, l in ipairs(ls) do fnt(l[2]); local a, b = gfx.measurestr(l[1]); w = math.max(w, a); lh = math.max(lh, b) end
  lh = math.floor(lh * 1.12 + 0.5)
  local bw, bh = math.ceil(w) + pad * 2, lh * #ls + pad * 2
  local bx = math.max(2, math.min(gfx.w - bw - 2, gfx.mouse_x + 14))
  local by = gfx.mouse_y - bh - 10
  if by < 2 then by = math.max(2, math.min(gfx.mouse_y + 22, gfx.h - bh - 2)) end
  bx, by = math.floor(bx), math.floor(by)
  local c = ACCENT[T.m.kind]
  LK.raw_set(0, 0, 0, 0.5); gfx.rect(bx + 3, by + 3, bw, bh, 1)
  LK.raw_set(0.10, 0.10, 0.11, 0.97); gfx.rect(bx, by, bw, bh, 1)
  col(c); gfx.rect(bx, by, bw, 3, 1)
  for k, l in ipairs(ls) do
    fnt(l[2]); if l[2] == 1 then col(c) else LK.raw_set(0.95, 0.95, 0.93, 1) end
    gfx.x, gfx.y = bx + pad, by + pad + (k - 1) * lh
    gfx.drawstr(l[1])
  end
  BUB.box = { bx, by, bw, bh, TIP }
end

local function draw()
  TIP = nil
  gfx.dest, gfx.a, gfx.mode = -1, 1, 0
  local b = LK.back(gfx.w, gfx.h)
  if b then gfx.blit(b.id, 1, 0, 0, 0, b.w, b.h, 0, 0, gfx.w, gfx.h) end
  local pw, ph = (W0 - 8) * S, (LAY.h - 8) * S
  local p = LK.plate(pw, ph, math.max(1, math.floor(S)))
  if p then gfx.a = 1; gfx.blit(p.id, 1, 0, 0, 0, p.w, p.h, math.floor(px(4)), math.floor(py(4)), p.w, p.h) end
  local m = T.m
  -- the head: module, plug-in, track; preset; REAPER's own window; IN
  col(ACCENT[m.kind]); box(18, 18, 5, 24)
  col(INK); font(25, true); text(T.head, 32, 15); local hw = gfx.measurestr(T.head) / S
  col(INK2); font(17); text(RU.TITLE[m.kind] .. "  ·  " .. T.name, 46 + hw, 21, 0, 520 - hw - 46)
  if key(536, 16, 26, 28, "‹", false, { "PRESET", H("Previous preset of the plug-in.", "A plugin előző presetje.") }) then reaper.TrackFX_NavigatePresets(T.tr, T.fx, -1); T.pt = 0; undo("preset") end
  col(WELL); box(562, 16, 176, 28); col(LCD); font(15); text(T.preset ~= "" and T.preset or H("no preset", "nincs preset"), 566, 21, 1, 168)
  if key(738, 16, 26, 28, "›", false, { "PRESET", H("Next preset of the plug-in.", "A plugin következő presetje.") }) then reaper.TrackFX_NavigatePresets(T.tr, T.fx, 1); T.pt = 0; undo("preset") end
  if key(772, 16, 146, 28, "REAPER WINDOW", reaper.TrackFX_GetFloatingWindow(T.tr, T.fx) ~= nil, H("Opens or closes the plug-in's original window. Both show the same settings.", "Megnyitja vagy bezárja a plugin eredeti ablakát. Mindkettő ugyanazokat a beállításokat mutatja.")) then
    reaper.TrackFX_Show(T.tr, T.fx, reaper.TrackFX_GetFloatingWindow(T.tr, T.fx) and 2 or 3)
  end
  if key(926, 16, 54, 28, "IN", T.on, { T.head .. " IN", H("The module on / off.", "A modul be / ki.") }) then switch(); T.st = 0 end
  if T.offline then
    col(INK); font(18, true)
    text(H("Switched off and unloaded, so it adds no latency. IN switches it on.", "Ki van kapcsolva és nincs betöltve, így nem ad késleltetést. Az IN kapcsolja be."), 20, 120, 1, W0 - 40)
    return
  end
  if LAY.graph then
    if LAY.graph[1] == "curve" then draw_curve(LAY.graph) elseif LAY.graph[1] == "eq" then draw_eq(LAY.graph) else draw_bands(LAY.graph) end
  end
  for _, t in ipairs(LAY.titles) do
    local x, y, w = t[2], t[3], t[4]
    if t[5] then col(t[5]); box(x, y + 4, 12, 12); x = x + 18; w = w - 18 end
    col(INK); font(16, true)
    local bd = t.band
    if bd and m.kind == "reaeq" then
      local e = EQB[bd.n] or { ty = 2, on = true }
      if key(x, y - 3, 108, 28, bd.n .. "  " .. (RU.TYPES[e.ty] or "?"), false, { H("FILTER TYPE", "SZŰRŐTÍPUS"), H("Click = another type for this band.", "Kattintás = másik típus ennek a sávnak."), H("BELL works around one frequency, a SHELF on everything above or below it, HIGH-PASS and LOW-PASS take away the rest, NOTCH cuts one narrow spot.", "A BELL egy frekvencia körül dolgozik, a SHELF mindenen fölötte vagy alatta, a HIGH-PASS és a LOW-PASS levágja a többit, a NOTCH egy keskeny helyet vág ki.") }) then T.menu = bd end
      if key(x + 111, y - 3, 34, 28, "ON", e.on, { H("BAND ", "SÁV ") .. bd.n, H("The band on / off.", "A sáv be / ki.") }) then L.band_on(T.tr, T.fx, bd.idx, not e.on); T.et = 0; undo("band " .. bd.n) end
      -- the Console's own places need their first bands; the others can go
      if bd.idx >= T.keep and key(x + 148, y - 3, 20, 28, "×", false, { H("BAND ", "SÁV ") .. bd.n, H("Take the band out.", "A sáv törlése.") }) then T.cut = bd.idx + 1 end
    else
      text(t[1], x, y, 0, w)
      LK.raw_set(0, 0, 0, 0.28); gfx.line(px(x), py(y + 22), px(x + w), py(y + 22), 0); LK.raw_set(1, 1, 1, 0.22); gfx.line(px(x), py(y + 23), px(x + w), py(y + 23), 0)
    end
  end
  for _, e in ipairs(LAY.items) do draw_item(e) end
  col(INK2)
  local tip_ = H("Drag = turn, Shift = fine, double-click = default, Alt + click = type a value.", "Húzás = tekerés, Shift = finoman, dupla kattintás = alapérték, Alt + kattintás = érték beírása.")
  local fz = 20; font(fz); while fz > 14 and gfx.measurestr(tip_) > (W0 - 40) * S do fz = fz - 1; font(fz) end      -- as large as fits in the line
  text(tip_, 20, LAY.h - 22 - fz * 0.6, 0, W0 - 40)
  bubble()
end

-- ---------------------------------------------------------------- the target and the loop
local HEADS
local function headline(slot, kind)
  HEADS = HEADS or { [L.FX.flt] = "FILTER", [L.FX.gate] = "GATE", [L.FX.comp] = "COMP", [L.FX.eq] = "EQ", [L.DS] = "DE-ESS", [G.COMP] = "BUS COMP", [G.EQ] = "BUS EQ", [G.DS] = "BUS DE-ESS",
    [HP.NAME] = "HEADPHONE EQ", ["Tone Match"] = "TONE MATCH", ["Song Tone"] = "SONG TONE",
    [M.FX.eq] = "MASTER EQ", [M.FX.comp] = "MASTER COMP", [M.FX.xcomp] = "MULTIBAND", [M.FX.lim] = "LIMITER" }
  return HEADS[slot] or ({ reaverbate = "REVERB", readelay = "DELAY", reaeq = "EQ", reacomp = "COMP", reagate = "GATE", reaxcomp = "MULTIBAND", realimit = "LIMITER" })[kind]
end
local function rebuild()
  T.m = RU.model(T.tr, T.fx)
  if not T.m then return false end
  if #T.m.list <= 2 and T.lastm then T.m = T.lastm else T.lastm = T.m end    -- offline: no parameters, the face stays as it was
  LAY = layout(T.m)
  EQB = {}
  return true
end
local function take(tg, fg)
  local tr = track_by_guid(tg); if not tr then return false end
  local fx = fx_by_guid(tr, fg); if fx < 0 then return false end
  local kind = RU.kind(tr, fx); if not kind then return false end
  T.tr, T.fx, T.tg, T.fg, T.lastm = tr, fx, tg, fg, nil
  local _, rn = reaper.TrackFX_GetNamedConfigParm(tr, fx, "renamed_name")
  T.slot, T.head = rn or "", headline(rn or "", kind)
  T.st, T.pt, T.et, T.preset = 0, 0, 0, ""
  DRAG = nil
  T.code = tap_code(); sig_reset(); AN.db, AN.w = {}, nil
  T.keep = (rn == L.FX.flt or rn == L.FX.eq or rn == M.FX.eq or rn == G.EQ) and 4 or 0
  return rebuild()
end
local function read_state(now)
  local tr, fx = T.tr, T.fx
  if not reaper.ValidatePtr2(0, tr, "MediaTrack*") then return false end
  if reaper.TrackFX_GetFXGUID(tr, fx) ~= T.fg then fx = fx_by_guid(tr, T.fg); if fx < 0 then return false end; T.fx = fx end
  local new = false
  if now - T.st > 0.1 then
    T.st = now
    local on, off = is_on(), reaper.TrackFX_GetOffline(tr, fx) and true or false
    if on ~= T.on or off ~= T.offline then new = true; if T.offline and not off then T.on, T.offline = on, off; rebuild() end end
    T.on, T.offline = on, off
    local _, nm = reaper.GetTrackName(tr); if tr == reaper.GetMasterTrack(0) then nm = T.fx >= 0x1000000 and T.fx < 0x2000000 and H("MONITORING ONLY", "CSAK MONITOR") or "MASTER" end
    if nm ~= T.name then T.name = nm; new = true end
  end
  if T.offline then return true, new end
  if reaper.TrackFX_GetNumParams(tr, fx) ~= T.m.n and not DRAG then rebuild(); new = true end      -- a band / a tap was added in REAPER's window
  for _, it in ipairs(T.m.list) do if RU.read(tr, fx, it) then new = true end end
  if now - T.pt > 0.5 then
    T.pt = now
    local ok, nm = reaper.TrackFX_GetPreset(tr, fx, ""); nm = ok and nm or ""
    if nm ~= T.preset then T.preset = nm; new = true end
  end
  if T.m.kind == "reaeq" and now - T.et > 0.15 then
    T.et = now
    for _, b in ipairs(T.m.bands) do
      if b.FREQ then
        local ty, on = RU.eq_type(tr, fx, b), L.eq_band_on(tr, fx, b.idx)
        local e = EQB[b.n]
        if not e or e.ty ~= ty or e.on ~= on then EQB[b.n] = { ty = ty, on = on }; new = true end
      end
    end
  end
  if now - (T.ht or 0) >= 1 / 40 then
    T.ht = now
    if T.m.kind ~= "reaeq" then local v = gr(); if v ~= T.gr then new = true end; T.gr = v end
    if T.m.kind == "reaeq" then reaper.gmem_write(TAP, T.code); if an_read(now) then new = true end
    elseif LAY.graph and LAY.graph[1] == "curve" and sig_read() then new = true end
  end
  return true, new
end
local function detector_menu(it)
  local l = {}
  for i, d in ipairs(RU.DET) do l[i] = (math.floor((it.v or 0) + 0.5) == d[1] and "!" or "") .. d[2] end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(l, "|"))
  if r > 0 then RU.set_choice(T.tr, T.fx, it, RU.DET[r][1]); undo(it.label) end
end
-- the window keeps its scale when its face gets taller or shorter
local function fit()
  if not T.up or T.lh == LAY.h then return end
  local r = gfx.ext_retina > 1 and gfx.ext_retina or 1
  local dk = gfx.dock(-1)
  T.lh = LAY.h
  if T.vh and LAY.h * S / r > T.vh then S = T.vh * r / LAY.h end
  if dk == 0 then gfx.init("", math.floor(W0 * S / r + 0.5), math.floor(LAY.h * S / r + 0.5)) end
end
local function band_change(add, cut)
  reaper.Undo_BeginBlock()
  local ok
  if add then ok = RU.eq_add(T.tr, T.fx, T.m, add[1], add[2]) else ok = RU.eq_remove(T.tr, T.fx, T.m, cut) end
  reaper.Undo_EndBlock("IYLAV: " .. T.head .. (add and " – new band" or " – band removed"), 2)
  T.et = 0
  rebuild()
  if not ok then
    reaper.TrackFX_Show(T.tr, T.fx, 3)
    reaper.MB(H("This ReaEQ does not let its bands be changed from here. Its own window is open now: Add band / Remove band is there.",
      "Ennek a ReaEQ-nak innen nem lehet változtatni a sávjait. Megnyitottam a saját ablakát: ott van az Add band / Remove band."), TITLE, 0)
  end
end
local function band_menu(b)
  local names, l = {}, {}
  for i = 0, 5 do l[#l + 1] = ((EQB[b.n] or {}).ty == i and "!" or "") .. RU.TYPES[i]; names[#names + 1] = i end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(l, "|"))
  if r > 0 then L.set_band_type(T.tr, T.fx, b.idx, names[r]); T.et = 0; undo("band " .. b.n) end
end
local lcap, lt, lx, ly, lw, lh, beat = 0, 0, 0, 0, 0, 0, 0
local dirty = true
local function loop()
  local c = gfx.getchar()
  if c < 0 or (c == 27 and not DRAG) then return end
  if c == 32 then reaper.Main_OnCommand(40044, 0) end                 -- space: play / stop
  local now = reaper.time_precise()
  if reaper.GetExtState(EXT, "cmd") == "close" then reaper.DeleteExtState(EXT, "cmd", false) return end
  local tgt = reaper.GetExtState(EXT, "target")
  if tgt ~= "" then
    reaper.DeleteExtState(EXT, "target", false)
    local a, b = tgt:match("^([^|]*)|([^|]*)$")
    if a and not take(a, b) and not T.m then return end
    dirty = true
    if reaper.JS_Window_Find then local h = reaper.JS_Window_Find(TITLE, true); if h then reaper.JS_Window_SetForeground(h) end end
  end
  if not T.m then return end
  if now - beat > 0.3 then beat = now; reaper.SetExtState(EXT, "beat", string.format("%.3f|%s|%s", now, T.tg, T.fg), false) end
  if now - (T.sett or 0) > 0.5 then T.sett = now; if settings() then LAY = layout(T.m); dirty = true end end
  if BUB.wait then dirty = true end                                     -- the bubble comes after a moment
  local ok, new = read_state(now)
  if not ok then return end                                            -- the plug-in or its track is gone
  if new then dirty = true end
  if gfx.w ~= lw or gfx.h ~= lh then lw, lh = gfx.w, gfx.h; dirty = true; kcache = {}; inext = 20; LK.forget() end
  S = math.max(0.3, math.min(gfx.w / W0, gfx.h / LAY.h))
  OX, OY = math.floor((gfx.w - W0 * S) / 2), math.floor((gfx.h - LAY.h * S) / 2)
  mx, my = (gfx.mouse_x - OX) / S, (gfx.mouse_y - OY) / S
  cap = gfx.mouse_cap
  press = (cap & 1) == 1 and (lcap & 1) == 0
  dbl = press and now - lt < 0.35 and math.abs(gfx.mouse_x - lx) < 6 and math.abs(gfx.mouse_y - ly) < 6
  if press then lt = dbl and 0 or now; end
  if gfx.mouse_x ~= lx or gfx.mouse_y ~= ly or cap ~= lcap then dirty = true end
  wheel = gfx.mouse_wheel; gfx.mouse_wheel = 0
  if wheel ~= 0 then dirty = true end
  if DRAG then
    if (cap & 1) == 0 then if DRAG.moved then undo(DRAG.it.label) end; DRAG = nil
    elseif DRAG.graph then if gfx.mouse_x ~= lx or gfx.mouse_y ~= ly then DRAG.moved = true; DRAG.graph() end
    else
      local d = ((DRAG.y - my) + (mx - DRAG.x)) / 220
      if d ~= 0 then DRAG.moved = true; turn(DRAG.it, d * ((cap & 8) ~= 0 and 0.12 or 1)); DRAG.x, DRAG.y = mx, my end
    end
  end
  lx, ly, lcap = gfx.mouse_x, gfx.mouse_y, cap
  if DRAG or wheel ~= 0 then reaper.gmem_write(900030, now) end        -- the strip's knob moves along at full speed
  if T.wheel_undo and now - T.wheel_undo[1] > 0.6 then undo(T.wheel_undo[2]); T.wheel_undo = nil end
  if dirty then
    dirty = false
    for _, it in ipairs(T.m.list) do if not T.offline then RU.read(T.tr, T.fx, it) end end
    local good, err = xpcall(draw, debug.traceback)
    if not good then reaper.ShowConsoleMsg("IYLAV – plug-in window: " .. tostring(err) .. "\n") return end
    gfx.update()
  end
  if T.ask then local it = T.ask; T.ask = nil; ask(it); lcap = 0; dirty = true end
  if T.menu then local b = T.menu; T.menu = nil; band_menu(b); lcap = 0; dirty = true end
  if T.amount then
    local a = T.amount; T.amount = nil
    if T.slot == HP.NAME then HP.set_amount(a) else EQS.tone_amount(T.tr, T.fx, a); undo("amount " .. a .. " %") end
    rebuild(); dirty = true
  end
  if T.phones then
    T.phones = nil
    local l = {}
    for i, h in ipairs(HP.LIST) do l[i] = (i == HP.model() and "!" or "") .. h[1] end
    gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
    local r = gfx.showmenu(table.concat(l, "|"))
    if r > 0 then HP.set(r, HP.amount()); rebuild() end
    lcap = 0; dirty = true
  end
  if T.pick then local it = T.pick; T.pick = nil; detector_menu(it); lcap = 0; dirty = true end
  if T.add or T.cut then local a, c2 = T.add, T.cut; T.add, T.cut = nil, nil; band_change(a, c2); lcap = 0; dirty = true end
  if not DRAG then fit() end
  reaper.defer(loop)
end

-- ---------------------------------------------------------------- start
do
  local tgt = reaper.GetExtState(EXT, "target")
  reaper.DeleteExtState(EXT, "target", false); reaper.DeleteExtState(EXT, "cmd", false)
  local a, b = tgt:match("^([^|]*)|([^|]*)$")
  if not a then                                       -- started from the Actions list: the first of these plug-ins on the selected track
    local tr = reaper.GetSelectedTrack(0, 0) or reaper.GetMasterTrack(0)
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
      local l = { i }; local cc = L.child_count(tr, i)
      if cc then for j = 0, cc - 1 do l[#l + 1] = L.child_addr(tr, i, j) end end
      for _, f in ipairs(l) do if not a and RU.kind(tr, f) then a, b = reaper.GetTrackGUID(tr), reaper.TrackFX_GetFXGUID(tr, f) end end
    end
  end
  if not a or not take(a, b) then return end
  local _, _, _, cmd = reaper.get_action_context()
  if reaper.set_action_options then reaper.set_action_options(1) end
  LK = dofile(dir .. "look_lib.lua").install(gfx, dir)
  LK.images(function() if inext > 900 then inext = 20; kcache = {}; LK.forget() end; inext = inext + 1; return inext - 1 end, 10)
  gfx.ext_retina = 1
  local k = tonumber(reaper.GetExtState(EXT, "scale")) or 1
  local w, h = math.floor(W0 * k), math.floor(LAY.h * k)
  local x, y = tonumber(reaper.GetExtState(EXT, "x")), tonumber(reaper.GetExtState(EXT, "y"))
  local vl, vt, vr, vb = 0, 0, 1440, 900
  local okw, WL = pcall(dofile, dir .. "window_lib.lua")
  if okw and WL.viewport then local ok, l, t, r, bt = pcall(WL.viewport); if ok and l then vl, vt, vr, vb = l, math.min(t, bt), r, math.max(t, bt) end end
  if h > (vb - vt) - 60 then k = ((vb - vt) - 60) / LAY.h; w, h = math.floor(W0 * k), math.floor(LAY.h * k) end
  if not x or x < vl - 50 or x > vr - 100 or not y or y < vt - 50 or y > vb - 80 then x, y = math.floor((vl + vr - w) / 2), math.floor((vt + vb - h) / 2) end
  gfx.init(TITLE, w, h, 0, x, y)
  T.up, T.lh, T.vh = true, LAY.h, (vb - vt) - 60
  reaper.atexit(function()
    reaper.gmem_write(TAP, 0); reaper.gmem_write(TAP + 2, 0)
    reaper.DeleteExtState(EXT, "beat", false)
    local _, wx, wy = gfx.dock(-1, 0, 0, 0, 0)
    if wx then reaper.SetExtState(EXT, "x", tostring(math.floor(wx)), true); reaper.SetExtState(EXT, "y", tostring(math.floor(wy)), true) end
    local r = gfx.ext_retina > 1 and gfx.ext_retina or 1
    if S > 0 then reaper.SetExtState(EXT, "scale", string.format("%.3f", S / r), true) end
  end)
  loop()
end
