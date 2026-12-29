-- win_lib.lua - the frame of IYLAV's small tool windows (Vocal Auto-Level, Tempo Tool, Velocity & CC): one look, one way of working (1.101.484).
-- Metal plate, head line, knobs, keys, choices, wells, help bubbles, English / Hungarian. Own code; pictures: look_lib.lua.
--   local W = dofile(dir .. "win_lib.lua")
--   W.open({ title = "IYLAV – …", head = "…", id = "ExtState section", w = 760, h = 420, accent = {r,g,b},
--            sub = function() return "text beside the head" end, draw = function(U) … end, tick = function() … return changed end,
--            wheel = function(w) return true if used end, key = function(char) … return true if used end, close = function() … end })
-- In draw: U.key, U.choice, U.knob, U.well, U.text, U.note, U.H(en, hu). Everything is in design units; the window scales.
local W = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local okl, LG = pcall(dofile, dir .. "lang_lib.lua")
local HU, HELP = false, true
local function settings()
  local hu = okl and LG and LG.lang and LG.lang() == "hu" or false
  local he = reaper.GetExtState("Console", "help") ~= "0"
  local new = hu ~= HU or he ~= HELP
  HU, HELP = hu, he
  return new
end
settings()
function W.H(en, hu) return HU and hu or en end
local H = W.H
-- a message in front of the window or without one (the text is already in the right language)
function W.mb(m, title, k) return reaper.MB(m, title, k or 0) end

local LK, O
local S, OX, OY = 1, 0, 0
local inext, kcache = 20, {}
local mx, my, cap, press, dbl, wheel = -1, -1, 0, false, false, 0
local TIP, DRAG, ASK
local INK, INK2, CREAM = { 0.09, 0.08, 0.07 }, { 0.22, 0.21, 0.19 }, { 0.925, 0.894, 0.816 }
local WELL, GRID, GTXT = { 0.128, 0.034, 0.026 }, { 0.330, 0.105, 0.072 }, { 0.72, 0.25, 0.17 }      -- the red display glass of the transport bar
local U = { H = H, INK = INK, INK2 = INK2, CREAM = CREAM, WELL = WELL, GRID = GRID, GTXT = GTXT, LCD = { 1.0, 0.37, 0.24 }, LDIM = { 0.72, 0.25, 0.17 }, HOT = { 1.0, 0.80, 0.42 } }
W.U = U
local function px(x) return OX + x * S end
local function py(y) return OY + y * S end
U.px, U.py = px, py
function U.S() return S end
function U.mouse() return mx, my, cap, press end
local function col(c, a) LK.raw_set(c[1], c[2], c[3], a or 1) end
U.col = col
local function font(sz, b) gfx.setfont(b and 2 or 1, "Arial", math.max(8, math.floor(sz * S + 0.5)), b and string.byte("b") or 0) end
U.font = font
local function chop(s) return (s:gsub("[^\128-\191][\128-\191]*$", "")) end
-- al: 0 left, 1 middle, 2 right of w; longer than w = cut
local function text(s, x, y, al, w)
  s = tostring(s)
  if w then while gfx.measurestr(s) > w * S and #s > 2 do s = chop(s) end end
  local tw = gfx.measurestr(s)
  gfx.x = math.floor(px(x) + (al == 1 and ((w or 0) * S - tw) / 2 or al == 2 and (w or 0) * S - tw or 0) + 0.5); gfx.y = math.floor(py(y) + 0.5)
  gfx.drawstr(s)
end
U.text = text
-- running text in lines of w, returns the y under it
function U.note(s, x, y, w, sz, c)
  sz = sz or 15; font(sz); col(c or INK2)
  local line = ""
  for word in (s .. " "):gmatch("(%S+)%s") do
    local t = line == "" and word or line .. " " .. word
    if gfx.measurestr(t) > w * S and line ~= "" then text(line, x, y); y = y + sz * 1.3; line = word else line = t end
  end
  if line ~= "" then text(line, x, y); y = y + sz * 1.3 end
  return y
end
local function box(x, y, w, h) gfx.rect(math.floor(px(x)), math.floor(py(y)), math.ceil(w * S), math.ceil(h * S), 1) end
U.box = box
function U.well(x, y, w, h) col(WELL); box(x, y, w, h); LK.raw_set(0, 0, 0, 0.5); box(x, y, w, 1); LK.raw_set(1, 1, 1, 0.22); box(x, y + h, w, 1) end
local function over(x, y, w, h) return mx >= x and mx < x + w and my >= y and my < y + h end
U.over = over
function U.tip(x, y, w, h, t) if over(x, y, w, h) and not DRAG then TIP = t end end
function U.title(s, x, y, w)
  col(INK); font(16, true); text(s, x, y, 0, w)
  LK.raw_set(0, 0, 0, 0.28); gfx.line(px(x), py(y + 22), px(x + w), py(y + 22), 0); LK.raw_set(1, 1, 1, 0.22); gfx.line(px(x), py(y + 23), px(x + w), py(y + 23), 0)
end
-- a key; dead = shown grey, cannot be pressed. true = pressed now
function U.key(x, y, w, h, t, on, tip, dead)
  local hot = over(x, y, w, h) and not DRAG
  col({ 0.05, 0.045, 0.04 }, 0.55); box(x, y + 1.5, w, h)
  if on then LK.raw_set(0.86, 0.82, 0.72, 1) else LK.raw_set(0.285, 0.270, 0.250, 1) end
  box(x, y, w, h)
  LK.raw_set(1, 1, 1, on and 0.35 or 0.14); box(x, y, w, 1)
  if hot then if not dead then LK.raw_set(1, 1, 1, 0.10); box(x, y, w, h) end; TIP = tip or TIP end
  col(on and INK or CREAM, dead and 0.35 or 1)
  local sz = math.min(16, h * 0.5); font(sz, true)
  while sz > 11 and gfx.measurestr(t) > (w - 8) * S do sz = sz - 0.5; font(sz, true) end
  text(t, x + 3, y + (h - sz * 1.2) / 2, 1, w - 6)
  return hot and press and not dead
end
-- keys beside each other, one of them lit; returns the new choice when one is pressed. list = { { value, name }, … }
function U.choice(x, y, w, h, list, val, tip)
  local r
  local kw = (w + 4) / #list
  for i, e in ipairs(list) do if U.key(x + (i - 1) * kw, y, kw - 4, h, e[2], e[1] == val, tip) then r = e[1] end end
  return r
end
local function face(rp)
  local e = kcache[rp]
  if e then return e end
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
  return e
end
-- a knob: k = { id, label, v, lo, hi, def, step, show = function(v) return text end, set = function(v) end, tip, c, dead }; x, y = its middle, r = radius
function U.knob(k, x, y, r)
  local e = face(math.floor(r * S * 2 + 0.5) / 2)
  local rp = r * S
  gfx.a, gfx.mode = 1, 0
  local X, Y = math.floor(px(x) - e.c + 0.5), math.floor(py(y) - e.c + 0.5)
  gfx.blit(e.id, 1, 0, 0, 0, e.sz, e.sz, X, Y, e.sz, e.sz)
  X, Y = X + e.c, Y + e.c
  local t = math.max(0, math.min(1, (k.v - k.lo) / (k.hi - k.lo)))
  local a = math.rad(-135 + 270 * t); local dx, dy = math.sin(a), -math.cos(a)
  col(k.c or O.accent, k.dead and 0.35 or 1)
  local n = math.max(3, math.ceil(rp * 0.13) + 1)
  for o = 0, n - 1 do
    local w = (o / (n - 1) - 0.5) * rp * 0.12
    gfx.line(X + dx * rp * 0.24 - dy * w, Y + dy * rp * 0.24 + dx * w, X + dx * rp * 0.70 - dy * w, Y + dy * rp * 0.70 + dx * w, 1)
  end
  col(INK, k.dead and 0.45 or 1); font(r * 0.52, true); text(k.label, x - r * 2.2, y - r * 2.02, 1, r * 4.4)
  font(r * 0.60, true); text(k.show and k.show(k.v) or tostring(k.v), x - r * 2.2, y + r * 1.22, 1, r * 4.4)
  if k.dead then U.tip(x - r * 1.3, y - r * 1.3, r * 2.6, r * 2.6, k.tip) return end
  local function put(v)
    local st = k.step or 1
    v = math.max(k.lo, math.min(k.hi, math.floor(v / st + 0.5) * st))
    if v ~= k.v then k.v = v; k.set(v) end
  end
  if over(x - r * 1.3, y - r * 1.3, r * 2.6, r * 2.6) and not DRAG then
    TIP = k.tip or TIP
    if dbl then k.v = nil; k.set(k.def)
    elseif press then
      if (cap & 16) == 16 then ASK = { k = k, put = put }
      else DRAG = { id = k.id, raw = k.v, y = my, x = mx } end
    elseif wheel ~= 0 then put(k.v + (wheel > 0 and 1 or -1) * (k.step or 1) * ((cap & 8) == 8 and 1 or (k.wheel or 1))) end
  end
  if DRAG and DRAG.id == k.id and not press then
    local d = ((DRAG.y - my) + (mx - DRAG.x)) / 220 * ((cap & 8) == 8 and 0.12 or 1)
    if d ~= 0 then DRAG.raw = math.max(k.lo, math.min(k.hi, DRAG.raw + d * (k.hi - k.lo))); DRAG.x, DRAG.y = mx, my; put(DRAG.raw) end
  end
end
-- ---------------------------------------------------------------- help bubble (follows the Console's HELP key), 0.35 s after the mouse stops there
local BUB = {}
local function bubble()
  if not HELP or not TIP or DRAG then BUB.t0, BUB.id = nil, nil; BUB.wait = false return end
  local id = TIP[1] .. (TIP[2] or "")
  if BUB.id ~= id then BUB.id, BUB.t0 = id, reaper.time_precise() end
  if reaper.time_precise() - BUB.t0 < 0.35 then BUB.wait = true return end
  BUB.wait = false
  local r = gfx.ext_retina > 1 and gfx.ext_retina or 1
  local function fnt(b) gfx.setfont(b and 4 or 3, "Arial", math.floor(19 * r + 0.5), b and string.byte("b") or 0) end
  local maxw, pad, lh = math.min(520 * r, gfx.w - 30 * r), 11 * r, math.floor(24 * r)
  local lines, bw = {}, 0
  for i, s in ipairs(TIP) do
    fnt(i == 1)
    local line = ""
    for word in (s .. " "):gmatch("(%S+)%s") do
      local t = line == "" and word or line .. " " .. word
      if gfx.measurestr(t) > maxw and line ~= "" then lines[#lines + 1] = { line, i == 1 }; line = word else line = t end
    end
    if line ~= "" then lines[#lines + 1] = { line, i == 1 } end
  end
  for _, l in ipairs(lines) do fnt(l[2]); bw = math.max(bw, (gfx.measurestr(l[1]))) end
  bw = bw + 2 * pad; local bh = #lines * lh + 2 * pad
  local bx, by = gfx.mouse_x + 14 * r, gfx.mouse_y + 20 * r
  if bx + bw > gfx.w - 6 then bx = math.max(6, gfx.w - 6 - bw) end
  if by + bh > gfx.h - 6 then by = math.max(6, gfx.mouse_y - bh - 12 * r) end
  LK.raw_set(0, 0, 0, 0.35); gfx.rect(bx + 3, by + 3, bw, bh, 1)
  LK.raw_set(0.075, 0.072, 0.068, 0.98); gfx.rect(bx, by, bw, bh, 1); col(LK.BLUE); gfx.rect(bx, by, bw, math.max(2, 2 * r), 1)
  for i, l in ipairs(lines) do
    fnt(l[2]); if l[2] then col(LK.BLUE) else LK.raw_set(0.95, 0.95, 0.93, 1) end
    gfx.x, gfx.y = bx + pad, by + pad + (i - 1) * lh; gfx.drawstr(l[1])
  end
end
local function draw()
  TIP = nil
  gfx.dest, gfx.a, gfx.mode = -1, 1, 0
  local b = LK.back(gfx.w, gfx.h); if b then gfx.blit(b.id, 1, 0, 0, 0, b.w, b.h, 0, 0, gfx.w, gfx.h) end
  local p = LK.plate((O.w - 8) * S, (O.h - 8) * S, math.max(1, math.floor(S)))
  if p then gfx.a = 1; gfx.blit(p.id, 1, 0, 0, 0, p.w, p.h, math.floor(px(4)), math.floor(py(4)), p.w, p.h) end
  col(O.accent); box(18, 18, 5, 24)
  col(INK); font(25, true); text(O.head, 32, 15); local hw = gfx.measurestr(O.head) / S
  local sub = O.sub and O.sub() or ""
  if sub ~= "" then col(INK2); font(17); text(sub, 46 + hw, 21, 0, O.w - hw - 66 - (O.right or 0)) end
  O.draw(U)
  bubble()
end
function W.quit() W.over = true end
function W.redraw() W.dirty = true end
function W.open(o)
  O = o; O.accent = O.accent or { 0.86, 0.72, 0.40 }
  local _, _, sec, cmd = reaper.get_action_context()
  if reaper.set_action_options then reaper.set_action_options(3) end             -- started again: this one ends, the new one opens
  local proj = reaper.EnumProjects(-1)
  LK = dofile(dir .. "look_lib.lua").install(gfx, dir)
  LK.images(function() if inext > 900 then inext = 20; kcache = {}; LK.forget() end; inext = inext + 1; return inext - 1 end, 10)
  U.LK = LK
  gfx.ext_retina = 1
  local vl, vt, vr, vb = 0, 0, 1440, 900
  local okw, WL = pcall(dofile, dir .. "window_lib.lua")
  if okw and WL.viewport then local ok, l, t, r, b = pcall(WL.viewport); if ok and l then vl, vt, vr, vb = l, math.min(t, b), r, math.max(t, b) end end
  local k = tonumber(reaper.GetExtState(O.id, "scale")) or 1
  k = math.max(0.5, math.min(k, ((vb - vt) - 60) / O.h, (vr - vl) / O.w))
  local w, h = math.floor(O.w * k), math.floor(O.h * k)
  local x, y = tonumber(reaper.GetExtState(O.id, "x")), tonumber(reaper.GetExtState(O.id, "y"))
  if not x or x < vl - 50 or x > vr - 100 or not y or y < vt - 50 or y > vb - 80 then x, y = math.floor((vl + vr - w) / 2), math.floor((vt + vb - h) / 2) end
  gfx.init(O.title, w, h, 0, x, y)
  local function leave()                              -- keeps place and size, once
    if W.left then return end
    W.left = true
    local _, wx, wy = gfx.dock(-1, 0, 0, 0, 0)
    local r = gfx.ext_retina > 1 and gfx.ext_retina or 1
    if wx and gfx.w > 50 then
      reaper.SetExtState(O.id, "x", tostring(math.floor(wx)), true); reaper.SetExtState(O.id, "y", tostring(math.floor(wy)), true)
      reaper.SetExtState(O.id, "scale", string.format("%.3f", S / r), true)
    end
    if O.close then O.close() end
  end
  function W.done(fn) W.over = true; leave(); gfx.quit(); if fn then reaper.defer(fn) end end        -- closes the window, then does fn
  reaper.atexit(leave)
  W.dirty = true
  local lcap, lt, lx, ly, lw, lh, st = 0, 0, 0, 0, 0, 0, 0
  -- O.front: the window stays in front of REAPER's and the Console's windows until it is closed, without taking the keyboard from them;
  -- while another program is in front (a browser, macOS's Installer) it is an ordinary window
  local front, front_t = nil, 0
  local function stay_front(now)
    if now - front_t < 0.15 or not (reaper.JS_Window_SetZOrder and reaper.JS_Window_Find and reaper.JS_Window_GetForeground) then return end
    front_t = now
    local want = reaper.JS_Window_GetForeground() ~= nil
    if want == front then return end
    local h = reaper.JS_Window_Find(O.title, true)
    if h then reaper.JS_Window_SetZOrder(h, want and "TOPMOST" or "NOTOPMOST"); front = want end
  end
  local function loop()
    if W.over then return end
    local c = gfx.getchar()
    if c < 0 then if O.free then leave() end return end                                 -- (free: the script may go on without its window)
    if c > 0 and not (W.away or not O.free and reaper.EnumProjects(-1) ~= proj) and O.key and O.key(c) then W.dirty = true
    elseif c == 27 and not DRAG then if O.free then leave(); gfx.quit() end return
    elseif c == 32 then reaper.Main_OnCommand(40044, 0) end
    if W.over then return end
    -- another project tab: the window waits, it must not write there; back in its own project it goes on
    if not O.free and reaper.EnumProjects(-1) ~= proj then      -- (free = a window that has nothing to do with a project)
      if not reaper.ValidatePtr(proj, "ReaProject*") then return end
      if not W.away or gfx.w ~= lw or gfx.h ~= lh then
        W.away = true; lw, lh = gfx.w, gfx.h
        LK.raw_set(0.075, 0.072, 0.068, 1); gfx.rect(0, 0, gfx.w, gfx.h, 1)
        U.note(H("This window belongs to the other project. Go back to its tab to continue.", "Ez az ablak a másik projekthez tartozik. A folytatáshoz lépj vissza annak a fülére."), 30, 60, O.w - 60, 20, CREAM)
        gfx.update()
      end
      lcap = 1; gfx.mouse_wheel = 0; DRAG = nil
      reaper.defer(loop) return
    end
    if W.away then W.away = nil; W.dirty = true end
    local now = reaper.time_precise()
    if O.front then stay_front(now) end
    if now - st > 0.5 then st = now; if settings() then W.dirty = true end end
    if gfx.w ~= lw or gfx.h ~= lh then lw, lh = gfx.w, gfx.h; W.dirty = true; kcache = {}; inext = 20; LK.forget() end
    S = math.max(0.3, math.min(gfx.w / O.w, gfx.h / O.h))
    OX, OY = math.floor((gfx.w - O.w * S) / 2), math.floor((gfx.h - O.h * S) / 2)
    mx, my = (gfx.mouse_x - OX) / S, (gfx.mouse_y - OY) / S
    cap = gfx.mouse_cap
    press = (cap & 1) == 1 and (lcap & 1) == 0
    dbl = press and now - lt < 0.35 and math.abs(gfx.mouse_x - lx) < 6 and math.abs(gfx.mouse_y - ly) < 6
    if press then lt = dbl and 0 or now end
    wheel = gfx.mouse_wheel; gfx.mouse_wheel = 0
    if wheel ~= 0 and O.wheel and O.wheel(wheel) then wheel = 0; W.dirty = true end
    if gfx.mouse_x ~= lx or gfx.mouse_y ~= ly or cap ~= lcap or wheel ~= 0 or BUB.wait then W.dirty = true end
    if DRAG and (cap & 1) == 0 then DRAG = nil; W.dirty = true end
    lx, ly, lcap = gfx.mouse_x, gfx.mouse_y, cap
    if O.tick and O.tick(now) then W.dirty = true end
    if W.dirty then
      local again = press or wheel ~= 0 or DRAG
      W.dirty = false
      local good, err = xpcall(draw, debug.traceback)
      if not good then reaper.ShowConsoleMsg(O.title .. ": " .. tostring(err) .. "\n"); if O.free then leave(); gfx.quit() end return end
      if again then W.dirty = true end                -- what was just changed shows everywhere
      gfx.update()
    end
    if ASK then                                       -- Alt + click on a knob: type the value
      local a = ASK; ASK = nil
      local ok, s = reaper.GetUserInputs(O.title, 1, a.k.label .. ",extrawidth=60", tostring(a.k.v))
      local v = ok and tonumber((s:gsub(",", "."):match("[-+]?%d*%.?%d+")))
      if v then a.put(v) end
      lcap = 1; W.dirty = true
    end
    if W.after then local f = W.after; W.after = nil; f(); lcap = 1; W.dirty = true end     -- menus and messages: outside the drawing
    if W.over then return end
    reaper.defer(loop)
  end
  loop()
end
return W
