-- IYLAV - Routing: a track's routing in IYLAV's look – master / parent send, sends, receives, hardware and MIDI outputs. Opened by the title
-- AUX SENDS on a Console strip. Everything it shows is REAPER's own value (routing_lib.lua); nothing is stored here.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local R = dofile(dir .. "routing_lib.lua")
local HU, HELP = false, true                          -- the Console's language and its HELP key, followed while the window is open
local okl, LG = pcall(dofile, dir .. "lang_lib.lua")
local function settings()
  local hu = okl and LG and LG.lang and LG.lang() == "hu" or false
  local he = reaper.GetExtState("Console", "help") ~= "0"
  local new = hu ~= HU or he ~= HELP
  HU, HELP, R.hu = hu, he, hu
  return new
end
settings()
local function H(en, hu) return HU and hu or en end
local TITLE, EXT = "IYLAV – Routing", R.WIN
local W0, HMAX = 1000, 860                          -- the design's width; a longer list scrolls
local S, OX, OY = 1, 0, 0
local ACC, BLUE = { 0.561, 0.690, 0.800 }, { 0.561, 0.690, 0.800 }
local T = { tr = nil, g = nil, sig = "" }           -- the track; t = its own values, l = its lists
local LINES, H0, scroll = {}, 400, 0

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
  if w and gfx.measurestr(s) > w * S then while gfx.measurestr(s .. "…") > w * S and #s > 2 do s = s:gsub("[^\128-\191][\128-\191]*$", "") end; s = s .. "…" end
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

-- ---------------------------------------------------------------- controls
local PEND                                             -- a menu or a question, done after the picture is drawn
local function undo(what) reaper.Undo_OnStateChangeEx2(0, "IYLAV: " .. H("routing", "routing") .. " – " .. what, 1, -1) end
local function pick(m, fn)
  PEND = function()
    gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
    local r = gfx.showmenu(table.concat(m.t, "|"))
    if r > 0 then fn(m.v[r]) end
  end
end
-- a connection made or deleted, as ONE undo step together with the AUX knob of the sending track's strip (the Engine would turn the knob a
-- moment later, as a step of its own, and undoing only that one would bring the send back or silence it)
local CL, AX
local function connect(src, name, fn)
  reaper.Undo_BeginBlock()
  fn()
  pcall(function()
    if not CL then CL, AX = dofile(dir .. "channel_strip_lib.lua"), dofile(dir .. "aux_lib.lua") end
    local c = src and CL.find_ctrl(src) or -1
    if c >= 0 then AX.pull(src, c, CL.read_ctrl(src, c), true) end
  end)
  reaper.Undo_EndBlock("IYLAV: routing – " .. name, 3)                  -- 1 = track settings, 2 = plug-ins
end
local function choice(x, y, w, t, tip, build, fn, arrow)
  if key(x, y, w, 28, "", false, tip) then pick(build(), fn) end
  local aw = arrow == false and 0 or 14
  col(CREAM); font(14, true); text(t, x + 4, y + 5.5, 1, w - 8 - aw)
  if aw > 0 then local ax, ay = px(x + w - 11), py(y + 12); gfx.triangle(ax - 4 * S, ay, ax + 4 * S, ay, ax, ay + 5 * S) end
end
-- (levels and pans go through REAPER's own functions, which make the undo point themselves)
-- a knob: id, middle, radius, place 0 … 1, value text at vx (al, w); set(place, last): last = false while dragging, "end" at its end, true = at once
local function dial(id, x, y, r, t, val, vx, vy, al, w, fs, o)
  local d = DRAG and DRAG.id == id
  if d then t = DRAG.pos end
  knob(x, y, r, t, o.c or ACC, o.dead)
  col(o.dead and INK2 or INK); font(fs, true); text(val, vx, vy, al, w)
  local x0, x1 = math.min(x - r * 1.2, vx), math.max(x + r * 1.2, vx + w)
  if over(x0, y - r * 1.25, x1 - x0, math.max(r * 2.5, vy + fs + 4 - y + r * 1.25)) and not DRAG then
    TIP = o.tip
    if dbl then o.set(o.def, true); press = false
    elseif press and (cap & 16) ~= 0 then
      PEND = function()
        local ok, s = reaper.GetUserInputs(T.name, 1, o.what .. ",extrawidth=60", val)
        local v = ok and o.parse(s)
        if v then o.set(v, true) end
      end
    elseif press then DRAG = { id = id, pos = t, y = my, x = mx, set = o.set }
    elseif wheel ~= 0 and not (o.row and T.long) then           -- in a list that scrolls the wheel only scrolls, it never turns a send
      o.set(math.max(0, math.min(1, t + (wheel > 0 and 1 or -1) * ((cap & 8) ~= 0 and 0.002 or 0.01))), true); wheel = 0
    end
  end
end
local function groove(x, y, w)
  LK.raw_set(0, 0, 0, 0.28); gfx.line(px(x), py(y), px(x + w), py(y), 0); LK.raw_set(1, 1, 1, 0.22); gfx.line(px(x), py(y + 1), px(x + w), py(y + 1), 0)
end
local function arrow(x, y, w, c)                        -- the panel lettering has no arrow
  col(c); box(x, y - 1, w - 4, 2); gfx.triangle(px(x + w - 5), py(y - 4), px(x + w - 5), py(y + 4), px(x + w), py(y))
end
local function title(t, x, y, w) col(INK); font(16, true); text(t, x, y, 0, w); groove(x, y + 22, w) end
local function lab(t, x, y, w) col(INK2); font(12.5, true); text(t, x, y, 1, w) end
local function vol_tip(t) return { t, H("Level. 0 dB = unchanged.", "Hangerő. 0 dB = változatlan."), H("Double-click = 0 dB, Alt + click = type a value.", "Dupla kattintás = 0 dB, Alt + kattintás = érték beírása.") } end
local function pan_tip(t) return { t, H("Left – right.", "Bal – jobb."), H("Double-click = centre, Alt + click = type a value (30 L).", "Dupla kattintás = közép, Alt + kattintás = érték beírása (30 L).") } end
local function parse_vol(s) local v = R.parse_vol(s); return v and R.vol_pos(v) end
local function parse_pan(s) local v = R.parse_pan(s); return v and (v + 1) / 2 end
local ZERO                                             -- the place of 0 dB on REAPER's fader

-- the upper part: the track's own way out
local TOP = 62
local function draw_top()
  local tr, t = T.tr, T.t
  local y = TOP
  local dead = not t.on and not t.master
  -- 1. master / parent send
  local nm = t.master and "MASTER" or t.parent and H("PARENT SEND", "SZÜLŐSÁV") or H("MASTER SEND", "MASTER KÜLDÉS")
  title(nm, 20, y, 290)
  if not t.master then
    local to = t.parent and R.name(t.parent) or "MASTER"
    if key(20, y + 34, 60, 28, "ON", t.on, { nm, H("Sends the track to ", "A sáv ide szól: ") .. to .. ".", H("Off = the track is heard only through its sends and outputs below.", "Kikapcsolva a sáv csak a lenti küldéseken és kimeneteken át szól.") }) then
      reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", t.on and 0 or 1); undo(nm)
    end
    local c = dead and { 0.45, 0.17, 0.11 } or LCD
    col(WELL); box(88, y + 34, 222, 28); col(c); font(16, true); text(to, 118, y + 38.5, 0, 186); arrow(96, y + 48, 14, c)
    lab(H("FROM", "HONNAN"), 20, y + 76, 92); lab(H("TO", "HOVA"), 119, y + 76, 92)
    choice(20, y + 94, 92, R.main_src_text(t.nch), { H("FROM CHANNELS", "MELYIK CSATORNÁK"), H("Which channels of the track go on.", "A sáv melyik csatornái mennek tovább.") }, function() return R.main_src_menu(t.nch, t.chans) end,
      function(v) reaper.SetMediaTrackInfo_Value(tr, "C_MAINSEND_NCH", v); undo(nm) end)
    choice(119, y + 94, 92, R.main_dst_text(t), { H("TO CHANNELS", "MELYIK CSATORNÁKRA"), H("Where they arrive on ", "Ide érkeznek: ") .. to .. "." }, function() return R.main_dst_menu(t, R.nchan(t.parent or reaper.GetMasterTrack(0))) end,
      function(v) reaper.SetMediaTrackInfo_Value(tr, "C_MAINSEND_OFFS", v); undo(nm) end)
  end
  lab(H("TRACK CH.", "SÁV CSAT."), 218, y + 76, 92)
  choice(218, y + 94, 92, tostring(t.chans), { H("TRACK CHANNELS", "A SÁV CSATORNÁI"), H("How many channels the track has. 2 = stereo, more is for sidechain and multichannel plug-ins.", "Hány csatornás a sáv. 2 = sztereó, a több a sidechainhez és a többcsatornás pluginekhez kell.") },
    function() return R.chans_menu(t.chans) end, function(v) reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", v); undo(H("track channels", "sáv csatornái")) end)
  -- 2. the track's fader
  title(H("TRACK LEVEL", "SÁV SZINTJE"), 334, y, 300)
  local function dl(id, k, l, pos, val, o)
    local x = 334 + (k - 1) * 100
    col(INK); font(14, true); text(l, x, y + 30, 1, 100)
    dial(id, x + 50, y + 78, 27, pos, val, x, y + 108, 1, 100, 15, o)
  end
  local vt, ptt = H("track volume", "sáv hangereje"), H("track pan", "sáv panorámája")
  dl("tv", 1, "VOLUME", R.vol_pos(t.vol), R.vol_text(t.vol), { def = ZERO, what = vt, parse = parse_vol, tip = vol_tip(H("The track's fader", "A sáv fadere")), set = function(p, last) reaper.SetTrackUIVolume(tr, R.pos_vol(p), false, last and true or false, 0) end })
  local dual = t.panmode == 6
  dl("tp", 2, dual and "PAN L" or "PAN", (t.pan + 1) / 2, R.pan_text(t.pan), { def = dual and 0 or 0.5, what = ptt, parse = parse_pan, tip = pan_tip(H("The track's pan", "A sáv panorámája")), set = function(p, last) reaper.SetTrackUIPan(tr, p * 2 - 1, false, last and true or false, 0) end })
  dl("tw", 3, dual and "PAN R" or "WIDTH", (t.pan2 + 1) / 2, dual and R.pan_text(t.pan2) or string.format("%.0f %%", t.pan2 * 100), { def = 1, what = H("track width", "sáv szélessége"), parse = parse_pan,
      tip = dual and pan_tip("PAN R") or { "WIDTH", H("100 % = wide, 0 = mono, below 0 = sides swapped.", "100 % = széles, 0 = mono, 0 alatt = felcserélt oldalak.") },
      set = function(p, last) reaper.SetTrackUIWidth(tr, p * 2 - 1, false, last and true or false, 0) end })
  if t.master then return end
  -- 3. playback offset, MIDI hardware output
  title(H("PLAYBACK OFFSET", "SÁV ELTOLÁSA"), 658, y, 150)
  local ot = H("PLAYBACK OFFSET", "SÁV ELTOLÁSA")
  local tip = { ot, H("Plays the track's recordings later (+) or earlier (-). The items stay in place.", "A sáv felvételeit később (+) vagy előbb (-) szólaltatja meg. Az itemek a helyükön maradnak.") }
  local function flag(on, smp) reaper.SetMediaTrackInfo_Value(tr, "I_PLAY_OFFSET_FLAG", (on and 0 or 1) | (smp and 2 or 0)) end
  if key(658, y + 34, 60, 28, "ON", t.po_on, tip) then flag(not t.po_on, t.po_smp); undo(ot) end
  local ov = t.po_smp and string.format("%.0f", t.po) or string.format("%.2f", t.po * 1000):gsub("%.?0+$", "")
  col(WELL); box(724, y + 34, 84, 28); col(LCD, t.po_on and 1 or 0.45); font(16, true); text(ov, 728, y + 38.5, 1, 76)
  if over(724, y + 34, 84, 28) and not DRAG then
    TIP = { ot, tip[2], H("Click = type a value.", "Kattintás = érték beírása.") }
    if press then PEND = function()
      local ok, s = reaper.GetUserInputs(T.name, 1, ot .. (t.po_smp and " (samples)" or " (ms)") .. ",extrawidth=60", ov)
      local v = ok and tonumber((s:gsub(",", "."):match("[-+]?%d*%.?%d+") or ""):gsub("^%+", "") or "")
      if v then reaper.SetMediaTrackInfo_Value(tr, "D_PLAY_OFFSET", t.po_smp and v or v / 1000); flag(true, t.po_smp); undo(ot) end
    end end
  end
  local function unit(smp) if t.po_smp ~= smp then flag(t.po_on, smp); undo(ot) end end
  if key(658, y + 94, 50, 28, "MS", not t.po_smp, { "MS", H("The offset in milliseconds.", "Az eltolás ezredmásodpercben.") }) then unit(false) end
  if key(712, y + 94, 96, 28, H("SAMPLES", "MINTA"), t.po_smp, { H("SAMPLES", "MINTA"), H("The offset in samples.", "Az eltolás mintákban.") }) then unit(true) end
  title(H("MIDI OUTPUT", "MIDI KIMENET"), 832, y, 148)
  choice(832, y + 34, 148, R.midi_out_text(t.midi, H("NO OUTPUT", "NINCS")), { H("MIDI OUTPUT", "MIDI KIMENET"), H("Sends the track's MIDI to a synth or another device.", "A sáv MIDI-jét egy szintetizátorra vagy más eszközre küldi.") }, function() return R.midi_out_menu(t.midi) end,
    function(v) reaper.SetMediaTrackInfo_Value(tr, "I_MIDIHWOUT", v < 0 and -1 or v << 5 | (t.midi >= 0 and t.midi & 31 or 0)); undo("MIDI") end)
  if t.midi >= 0 then
    lab(H("MIDI CHANNEL", "MIDI CSATORNA"), 832, y + 76, 148)
    local ch = t.midi & 31
    choice(832, y + 94, 148, ch == 0 and H("ORIGINAL", "EREDETI") or tostring(ch), { H("MIDI CHANNEL", "MIDI CSATORNA"), H("ORIGINAL = every note stays on its own channel.", "EREDETI = minden hang a saját csatornáján marad.") }, function()
      local m = R.menu(ch); m.add(H("Original channels", "Eredeti csatornák"), 0); for c = 1, 16 do m.add(tostring(c), c) end return m end,
      function(v) reaper.SetMediaTrackInfo_Value(tr, "I_MIDIHWOUT", t.midi & ~31 | v); undo("MIDI") end)
  end
end

-- the lists: lines of { kind, height, … }
local SEC = { { 0, "SENDS", "KÜLDÉSEK", "+ SEND", "+ KÜLDÉS" }, { -1, "RECEIVES", "FOGADÁSOK", "+ RECEIVE", "+ FOGADÁS" }, { 1, "HARDWARE OUTPUTS", "HARDVERKIMENETEK", "+ OUTPUT", "+ KIMENET" } }
local ROW, LTOP = 44, 206
local function lay()
  LINES = {}
  local h = 0
  local function add(l) LINES[#LINES + 1] = l; h = h + l.h end
  for _, s in ipairs(SEC) do
    if not (T.t.master and s[1] ~= 1) then
      add { kind = "head", h = 46 + (#T.l[s[1]] > 0 and 2 or 0), s = s, n = #T.l[s[1]] }
      if #T.l[s[1]] == 0 then add { kind = "none", h = 30, s = s } end
      for i, e in ipairs(T.l[s[1]]) do add { kind = "row", h = ROW, cat = s[1], k = i } end
      add { kind = "gap", h = 10 }
    end
  end
  H0 = math.min(HMAX, LTOP + h + 40)
  T.need = h
end
local C = { name = 20, vol = 238, pan = 346, m = 420, o = 453, mono = 486, mode = 545, a1 = 668, a2 = 741, m1 = 816, m2 = 874, au = 930, x = 958 }
local function draw_head(l, y)
  local s = l.s
  title(H(s[2], s[3]), 20, y + 6, 960)
  if key(C.x - 84, y, 106, 24, H(s[4], s[5]), false, { H(s[2], s[3]), s[1] == 0 and H("Sends the track to another track or bus as well.", "A sávot egy másik sávra vagy buszra is elküldi.")
      or s[1] == -1 and H("Brings another track's sound into this one.", "Egy másik sáv hangját hozza ide.") or H("Sends the track straight to an output of the audio interface.", "A sávot közvetlenül a hangkártya egyik kimenetére küldi."),
      s[1] ~= 1 and H("Grey in the list: it would feed back into itself.", "A listában szürke: önmagába vezetne vissza.") or nil }) then
    pick(s[1] == 1 and R.hw_menu() or R.track_menu(T.tr, s[1] == -1), function(v)
      connect(s[1] == 0 and T.tr or s[1] == -1 and v or nil, H("connection added", "új kapcsolat"), function() R.add(T.tr, s[1], v) end)
    end)
  end
  if l.n > 0 then
    local hd = { { "vol", 86, "VOLUME" }, { "pan", 64, "PAN" }, { "mode", 116, H("TAKEN FROM", "HONNAN") }, { "a1", 131, "AUDIO" } }
    if s[1] ~= 1 then hd[#hd + 1] = { "m1", 106, "MIDI" } end
    for _, d in ipairs(hd) do lab(d[3], C[d[1]], y + 32, d[2]) end
  end
end
local function draw_row(e, y)
  local tr, id = T.tr, e.cat .. ":" .. e.i
  local dead = e.mute == 1
  col(WELL); box(C.name, y + 6, 204, 30)
  local c = e.tr and reaper.GetTrackColor(e.tr) or 0
  if c ~= 0 then local r, g, b = reaper.ColorFromNative(c); LK.raw_set(r / 255, g / 255, b / 255, 1); box(C.name, y + 6, 5, 30) end
  col(LCD, dead and 0.45 or 1); font(16, true); text(e.name, C.name + 11, y + 12, 0, 188)
  if over(C.name, y + 6, 204, 30) and not DRAG then
    TIP = { e.name, e.tr and H("Click = this track's routing.", "Kattintás = ennek a sávnak a routingja.") or H("An output of the audio interface.", "A hangkártya kimenete.") }
    if press and e.tr then T.go = e.guid end
  end
  local tip = e.name
  dial("v" .. id, C.vol + 18, y + 21, 14, R.vol_pos(e.vol), R.vol_text(e.vol), C.vol + 38, y + 13, 0, 62, 14, { row = true, def = ZERO, dead = dead, what = H("send level", "küldés szintje"), parse = parse_vol, tip = vol_tip(tip), set = function(p, last) R.set_vol(tr, e, R.pos_vol(p), last) end })
  dial("p" .. id, C.pan + 18, y + 21, 14, (e.pan + 1) / 2, R.pan_text(e.pan), C.pan + 38, y + 13, 0, 34, 14, { row = true, def = 0.5, dead = dead, what = H("send pan", "küldés panorámája"), parse = parse_pan, tip = pan_tip(tip), set = function(p, last) R.set_pan(tr, e, p * 2 - 1, last) end })
  local function sw(x, w, t, k, en, hu) if key(x, y + 7, w, 28, t, e[k] == 1, { t, H(en, hu) }) then R.set(tr, e, k, 1 - e[k]); undo(t) end end
  sw(C.m, 30, "M", "mute", "Mutes only this connection.", "Csak ezt a kapcsolatot némítja.")
  sw(C.o, 30, "Ø", "phase", "Turns the polarity.", "Megfordítja a polaritást.")
  if e.cat ~= 1 then sw(C.mono, 52, "MONO", "mono", "Both sides mixed to mono.", "A két oldal monóra keverve.") end
  choice(C.mode, y + 7, 116, R.mode_text(e.mode), { H("TAKEN FROM", "HONNAN VESZI"), H("POST-FADER = follows the track's fader. PRE-FADER = after the plug-ins, the fader does not matter. PRE-FX = before the plug-ins.",
    "POST-FADER = követi a sáv faderét. PRE-FADER = a pluginek után, a fader nem számít. PRE-FX = a pluginek előtt.") }, function()
      local m = R.menu(e.mode == 2 and 3 or e.mode); for _, x in ipairs(R.MODES) do m.add(x[2], x[1]) end return m end, function(v) R.set(tr, e, "mode", v); undo(R.mode_text(v)) end)
  local from, to = e.cat == -1 and e.tr or tr, e.cat == 0 and e.tr or tr
  choice(C.a1, y + 7, e.cat == 1 and 131 or 58, R.chan_text(e.src), { "AUDIO", H("The channels it takes.", "Ezeket a csatornákat viszi.") }, function() return R.src_menu(e.src, R.nchan(from), e.cat ~= 1) end, function(v) R.set(tr, e, "src", v); undo("audio") end, e.cat == 1)
  if e.cat ~= 1 then
    arrow(C.a1 + 60, y + 21, 11, INK)
    choice(C.a2, y + 7, 58, e.src < 0 and "–" or R.chan_text(e.dst, true, e.src), { "AUDIO", H("The channels it arrives on. 3/4 = the sidechain input of a compressor or gate.", "Ezekre a csatornákra érkezik. 3/4 = a kompresszor vagy a gate sidechain bemenete.") }, function()
      local m, n = R.dst_menu(e.dst, R.nchan(to), e.src); e.n = n; return m end, function(v) R.set_dst(tr, e, v, e.n); undo("audio") end, false)
    local mt = H("The MIDI it takes: channel, or B = bus.", "Ezt a MIDI-t viszi: csatorna, vagy B = busz.")
    choice(C.m1, y + 7, 46, R.midi_text(e.midi), { "MIDI", mt }, function()
      local m = R.midi_menu(e.midi); m.add((e.midi & 1024 ~= 0 and "!" or "") .. H("Volume and pan go out as MIDI (CC 7, CC 10)", "A hangerő és a panoráma MIDI-ként megy (CC 7, CC 10)"), "cc"); return m end,
      function(v) R.set(tr, e, "midi", v == "cc" and e.midi ~ 1024 or R.midi_set(e.midi, false, v)); undo("MIDI") end, false)
    arrow(C.m1 + 47, y + 21, 10, INK)
    choice(C.m2, y + 7, 46, R.midi_text(e.midi, true), { "MIDI", H("The MIDI channel it arrives on.", "Erre a MIDI-csatornára érkezik.") }, function() return R.midi_menu(e.midi, true) end,
      function(v) R.set(tr, e, "midi", R.midi_set(e.midi & 31 == 31 and e.midi & ~31 or e.midi, true, v)); undo("MIDI") end, false)
  end
  choice(C.au - 4, y + 7, 28, R.auto_text(e.auto):sub(1, 2), { H("AUTOMATION", "AUTOMATIZÁCIÓ"), H("TR = like the track.", "TR = mint a sávé."), H("Now: ", "Most: ") .. R.auto_text(e.auto) }, function()
    local m = R.menu(e.auto); for _, x in ipairs(R.AUTO) do m.add(H(x[3], x[4] or x[3]), x[1]) end return m end, function(v) R.set(tr, e, "auto", v); undo("automation") end, false)
  if key(C.x, y + 7, 22, 28, "×", false, { H("DELETE", "TÖRLÉS"), H("Takes this connection out. Undo brings it back.", "Törli ezt a kapcsolatot. A visszavonás visszahozza.") }) then
    PEND = function() connect(e.cat == 0 and tr or e.cat == -1 and e.tr or nil, H("connection deleted", "kapcsolat törölve"), function() R.remove(tr, e) end) end
  end
end
local function draw_lists()
  local room = H0 - LTOP - 40
  local max = 0                                        -- the last first line: whole lines only
  local h = 0
  for i = #LINES, 1, -1 do h = h + LINES[i].h; if h > room then max = i; break end end
  scroll = math.max(0, math.min(scroll, max)); T.long = max > 0
  local y = LTOP
  for i = scroll + 1, #LINES do
    local l = LINES[i]
    if y + l.h > LTOP + room + 1 then break end
    if l.kind == "head" then draw_head(l, y)
    elseif l.kind == "row" then local e = T.l[l.cat][l.k]; if e then draw_row(e, y) end
    elseif l.kind == "none" then
      col(INK2); font(15); text(l.s[1] == 0 and H("No sends.", "Nincs küldés.") or l.s[1] == -1 and H("Nothing comes in from other tracks.", "Más sávról nem érkezik semmi.") or H("No direct output.", "Nincs közvetlen kimenet."), 20, y - 10, 0, 600)
    end
    y = y + l.h
  end
  if max > 0 then
    local bh = room * (#LINES - max) / #LINES
    col(WELL); box(986, LTOP, 6, room); LK.raw_set(0.86, 0.82, 0.72, 1); box(986, LTOP + (room - bh) * scroll / max, 6, bh)
    if press and over(980, LTOP, 18, room) then T.bar = true end
    if T.bar then scroll = math.max(0, math.min(max, math.floor((my - LTOP - bh / 2) / (room - bh) * max + 0.5))); T.again = true end
    if wheel ~= 0 then scroll = math.max(0, math.min(max, scroll + (wheel > 0 and -1 or 1))); wheel = 0; T.again = true end
  end
end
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
  local c = ACC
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
  local p = LK.plate((W0 - 8) * S, (H0 - 8) * S, math.max(1, math.floor(S)))
  if p then gfx.a = 1; gfx.blit(p.id, 1, 0, 0, 0, p.w, p.h, math.floor(px(4)), math.floor(py(4)), p.w, p.h) end
  col(ACC); box(18, 18, 5, 24)
  col(INK); font(25, true); text("ROUTING", 32, 15); local hw = gfx.measurestr("ROUTING") / S
  col(INK2); font(17); text((T.t.master and "" or R.num(T.tr) .. "  ·  ") .. T.name, 46 + hw, 21, 0, 760 - hw - 46)
  if key(834, 16, 146, 28, "REAPER WINDOW", false, H("Opens REAPER's own routing window of this track. Both show the same settings.", "Megnyitja a REAPER saját routing ablakát ehhez a sávhoz. Mindkettő ugyanazokat a beállításokat mutatja.")) then
    PEND = function() reaper.SetOnlyTrackSelected(T.tr); reaper.Main_OnCommand(40293, 0) end
  end
  draw_top()
  draw_lists()
  col(INK2)
  local tip_ = H("Drag = turn, Shift = fine, double-click = default, Alt + click = type a value.", "Húzás = tekerés, Shift = finoman, dupla kattintás = alapérték, Alt + kattintás = érték beírása.")
  font(17); text(tip_, 20, H0 - 32, 0, W0 - 40)
  bubble()
end

-- ---------------------------------------------------------------- the track and the loop
local function sig()                                   -- everything it shows, as one text: a new picture only when it changed
  local o = {}
  local function add(t) local k = {}; for n in pairs(t) do k[#k + 1] = n end; table.sort(k); for _, n in ipairs(k) do o[#o + 1] = tostring(t[n]) end end
  add(T.t); for _, s in ipairs(SEC) do o[#o + 1] = "/"; for _, e in ipairs(T.l[s[1]]) do add(e) end end
  return T.name .. table.concat(o, " ")
end
local function read()                                  -- false = the track is gone; true, new
  if not reaper.ValidatePtr2(0, T.tr, "MediaTrack*") then
    local tr = R.track_by_guid(T.g); if not tr then return false end; T.tr = tr
  end
  T.name, T.t = R.name(T.tr), R.track(T.tr)
  T.l = {}; for _, s in ipairs(SEC) do T.l[s[1]] = R.list(T.tr, s[1]) end
  local s = sig()
  if s == T.sig then return true, false end
  T.sig = s; lay()
  return true, true
end
local function take(g)
  local tr = R.track_by_guid(g); if not tr then return false end
  T.tr, T.g, T.sig, DRAG, scroll = tr, g, "", nil, 0
  return read()
end
local function fit()                                   -- the window keeps its scale when the list gets longer or shorter
  if not T.up or T.lh == H0 then return end
  local r = gfx.ext_retina > 1 and gfx.ext_retina or 1
  local s = T.small == gfx.w and T.want or math.min(gfx.w / W0, gfx.h / T.lh)      -- the scale before the list changed; a long list had to make it smaller: back to it
  T.lh, T.want, T.small = H0, s, nil
  if T.vh and H0 * s / r > T.vh then s = T.vh * r / H0; T.small = math.floor(W0 * s / r + 0.5) * r end
  if gfx.dock(-1) == 0 then gfx.init("", math.floor(W0 * s / r + 0.5), math.floor(H0 * s / r + 0.5)) end
end
local lcap, lt, lx, ly, lw, lh, beat, rt = 0, 0, 0, 0, 0, 0, 0, 0
local dirty = true
local function loop()
  local c = gfx.getchar()
  if c < 0 or (c == 27 and not DRAG) then return end
  if c == 32 then reaper.Main_OnCommand(40044, 0) end                 -- space: play / stop
  local now = reaper.time_precise()
  if reaper.GetExtState(EXT, "cmd") == "close" then reaper.DeleteExtState(EXT, "cmd", false) return end
  local g = reaper.GetExtState(EXT, "target")
  if g ~= "" then
    reaper.DeleteExtState(EXT, "target", false)
    if take(g) then dirty = true end
    if reaper.JS_Window_Find then local h = reaper.JS_Window_Find(TITLE, true); if h then reaper.JS_Window_SetForeground(h) end end
  end
  if now - beat > 0.3 then beat = now; reaper.SetExtState(EXT, "beat", string.format("%.3f|%s", now, T.g), false) end
  if now - (T.sett or 0) > 0.5 then T.sett = now; if settings() then dirty = true end end
  if BUB.wait or T.again then dirty = true; T.again = nil end
  if now - rt > (DRAG and 0 or 0.05) then
    rt = now
    local ok, new = read()
    if not ok then return end
    if new then dirty = true end
  end
  if gfx.w ~= lw or gfx.h ~= lh then lw, lh = gfx.w, gfx.h; dirty = true; kcache = {}; inext = 20; LK.forget() end
  S = math.max(0.3, math.min(gfx.w / W0, gfx.h / H0))
  OX, OY = math.floor((gfx.w - W0 * S) / 2), math.floor((gfx.h - H0 * S) / 2)
  mx, my = (gfx.mouse_x - OX) / S, (gfx.mouse_y - OY) / S
  cap = gfx.mouse_cap
  press = (cap & 1) == 1 and (lcap & 1) == 0
  dbl = press and now - lt < 0.35 and math.abs(gfx.mouse_x - lx) < 6 and math.abs(gfx.mouse_y - ly) < 6
  if press then lt = dbl and 0 or now end
  if gfx.mouse_x ~= lx or gfx.mouse_y ~= ly or cap ~= lcap then dirty = true end
  wheel = gfx.mouse_wheel; gfx.mouse_wheel = 0
  if wheel ~= 0 then dirty = true end
  if DRAG then
    if (cap & 1) == 0 then if DRAG.moved then DRAG.set(DRAG.pos, "end") end; DRAG = nil
    else
      local d = ((DRAG.y - my) + (mx - DRAG.x)) / 220
      if d ~= 0 then
        DRAG.moved = true; DRAG.pos = math.max(0, math.min(1, DRAG.pos + d * ((cap & 8) ~= 0 and 0.12 or 1)))
        DRAG.set(DRAG.pos, false); DRAG.x, DRAG.y = mx, my
      end
    end
  end
  if (cap & 1) == 0 then T.bar = nil end
  lx, ly, lcap = gfx.mouse_x, gfx.mouse_y, cap
  if dirty then
    dirty = false
    local good, err = xpcall(draw, debug.traceback)
    if not good then reaper.ShowConsoleMsg("IYLAV – routing: " .. tostring(err) .. "\n") return end
    gfx.update()
    if press then rt = 0; dirty = true end
  end
  if PEND then local f = PEND; PEND = nil; f(); lcap = 0; rt = 0; dirty = true end
  if T.go then local go = T.go; T.go = nil; take(go); dirty = true end
  if not DRAG then fit() end
  reaper.defer(loop)
end

-- ---------------------------------------------------------------- start
do
  local g = reaper.GetExtState(EXT, "target")
  reaper.DeleteExtState(EXT, "target", false); reaper.DeleteExtState(EXT, "cmd", false)
  if g == "" then g = reaper.GetTrackGUID(reaper.GetSelectedTrack(0, 0) or reaper.GetMasterTrack(0)) end       -- from the Actions list
  if not take(g) then return end
  if reaper.set_action_options then reaper.set_action_options(1) end
  ZERO = R.vol_pos(1)
  LK = dofile(dir .. "look_lib.lua").install(gfx, dir)
  LK.images(function() if inext > 900 then inext = 20; kcache = {}; LK.forget() end; inext = inext + 1; return inext - 1 end, 10)
  gfx.ext_retina = 1
  local k = tonumber(reaper.GetExtState(EXT, "scale")) or 1
  local x, y = tonumber(reaper.GetExtState(EXT, "x")), tonumber(reaper.GetExtState(EXT, "y"))
  local vl, vt, vr, vb = 0, 0, 1440, 900
  local okw, WL = pcall(dofile, dir .. "window_lib.lua")
  if okw and WL.viewport then local ok, l, t, r, bt = pcall(WL.viewport); if ok and l then vl, vt, vr, vb = l, math.min(t, bt), r, math.max(t, bt) end end
  if H0 * k > (vb - vt) - 60 then k = ((vb - vt) - 60) / H0 end
  local w, h = math.floor(W0 * k), math.floor(H0 * k)
  if not x or x < vl - 50 or x > vr - 100 or not y or y < vt - 50 or y > vb - 80 then x, y = math.floor((vl + vr - w) / 2), math.floor((vt + vb - h) / 2) end
  gfx.init(TITLE, w, h, 0, x, y)
  T.up, T.lh, T.vh = true, H0, (vb - vt) - 60
  reaper.atexit(function()
    reaper.DeleteExtState(EXT, "beat", false)
    local _, wx, wy = gfx.dock(-1, 0, 0, 0, 0)
    if wx then reaper.SetExtState(EXT, "x", tostring(math.floor(wx)), true); reaper.SetExtState(EXT, "y", tostring(math.floor(wy)), true) end
    local r = gfx.ext_retina > 1 and gfx.ext_retina or 1
    if S > 0 then reaper.SetExtState(EXT, "scale", string.format("%.3f", S / r), true) end
  end)
  loop()
end
