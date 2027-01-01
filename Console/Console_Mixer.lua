-- Console_Mixer.lua  –  konzol-nézet: a projekt összes Clean Strip-es sávja egymás mellett,
-- teljes strip-funkcióval + pan / MUTE / SOLO / fader / szintmérő, a létező AUX buszok
-- visszatérő csatornaként, a jobb szélen a Master Channel.
-- A tekerők a sávok Clean Strip / Master Channel paneljeit állítják (a Console_Engine viszi tovább).
--
-- Kezelés: húzás = állítás, Shift+húzás = finom, dupla kattintás = alapérték, Alt+kattintás = érték beírása (mező helyben),
-- jobb katt = alaphelyzet, görgő a vezérlőn = léptetés, görgő máshol / alsó sáv = vízszintes görgetés.
-- Modulnévre kattintás = a plugin saját ablaka. Send-címke kattintás = busz átnevezése.
-- Jobb katt üres helyen: dokkolás / lebegő ablak.

local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
pcall(function() dofile(dir .. "flow_dialog.lua").install() end)   -- messages in IYLAV's own window (logo), not REAPER's
local L = dofile(dir .. "channel_strip_lib.lua")
local M = dofile(dir .. "master_channel_lib.lua")
local A = dofile(dir .. "aux_lib.lua")
local G = dofile(dir .. "group_bus_lib.lua")
local PR = dofile(dir .. "preset_lib.lua")
local WL = dofile(dir .. "window_lib.lua")
local IN = dofile(dir .. "insert_lib.lua")
local TH = dofile(dir .. "theme_lib.lua")
local SCL = dofile(dir .. "sidechain_lib.lua")
local HL = dofile(dir .. "help_lib.lua")
local TK = dofile(dir .. "track_lib.lua")

-- súgó (globális kapcsoló: transport HELP gomb); a figyelmeztetések mindig látszanak
local HELP_ON = reaper.GetExtState("Console", "help") ~= "0"
-- English is the base language: help OFF with Hungarian still stored (the old OFF kept it) = back to English (2026-12-19)
if not HELP_ON and reaper.GetExtState("Console", "lang") == "hu" then reaper.SetExtState("Console", "lang", "en", true) end
local cur_section, last_band, bus_ctx = "", "", false
local sheet = { open = false, scroll = 0, page = 1 }
local drag, last_cap = nil, 0
SCL.L = L

-- SC gomb (sidechain): borostyán, ha aktív; kattintás = forrás választása
local SC_COL = { 1.0, 0.70, 0.25 }
IN.L = L
PR.L = L

local TITLE = "IYLAV Console Mixer"
local PB = 20                   -- preset-sáv magassága (egység)
-- a fader alja (nyers egység) és a MIX rész feljebb húzása: a széles oszlopokban minden kifér 600 egység alatt
local FADER_END, MIX_SHIFT = 1016, -80   -- -80: room for 5 insert slots (was -94)
local H_UNITS = FADER_END + 14 + MIX_SHIFT + 16 + PB   -- = 986: ugyanaz a látvány, mint a régi 125%-os nagyítás, görgetés nélkül
-- széles oszlopok: soronként 4 tekerő, így a teljes csatorna görgetés nélkül, nagy méretben kifér
-- the channel strip is drawn in 160 design units and stretched sideways to W_STRIP: HX scales only the horizontal positions
-- 1.101.261: 184 → 212
-- 1.101.274: 212 → 240
-- W_AUX 160 → 190 (2026-12-20: the AUX bus knobs ran together; positions stretch with FLOW_HX like the strips)
local W_STRIP, W_AUX, W_MASTER, GAP = 240, 190, 400, 4   -- master 340 → 400
FLOW_HX = 1                      -- global, not local: the main chunk is at Lua's 200-local limit
local W_ML = 170                 -- a master bal (EQ / BUS COMP / COLOR) és jobb (MB / TAPE / LIMITER / METER) fele
local W_AUXCOL = 84

-- ======================================================================= rajzolás alapok
local s = 1          -- skála (pixel / egység)
local cx, cy = 0, 0  -- az aktuális oszlop bal felső sarka (pixel)
local function X(u) return cx + u * s * FLOW_HX end
-- függőleges "nyújtás": az egyforma méretű tekerők miatt a sűrű sorok közé extra hely kerül.
-- STRETCH = { {küszöb, +egység}, ... } – minden küszöb fölötti elem ennyivel lejjebb kerül.
local STRETCH = nil
local ST = {}
-- a plug-in's name as the mixer shows it: without the type and without our own prefix. A saved project keeps the name of
-- its time ("JS: The Flow – Tape", "JS: Flow – Tape"), so the older prefixes go, too (1.101.464)
function ST.short(n)
  n = (n or ""):gsub("^%w+:%s*", "")
  for _, p in ipairs({ "The Flow – ", "The Flow - ", "IYLAV – ", "IYLAV - ", "Flow – ", "Flow - " }) do
    if n:sub(1, #p) == p then return n:sub(#p + 1), true end      -- true: one of our own
  end
  return n, false
end
ST.insdrop, ST.insdrop_rows = {}, {}      -- INSERTS drop zones / rows (plug-in drag & drop), rebuilt every frame
ST.GR = dofile(dir .. "grid_lib.lua")   -- GRID / adaptív rács
local ART = {}    -- globális előadói presetek (lent töltődik fel)
local REF = { open = false }   -- referencia-lejátszó (lent töltődik fel)
ST.YOFF = 0   -- extra vertical move (units) – the master's compact cards pull the cards below them up (2026-12-20)
local function Y(u)
  if STRETCH then
    local add = ST.YOFF
    for i = 1, #STRETCH do local t = STRETCH[i]; if u >= t[1] then add = add + t[2] else break end end
    return cy + (u + add) * s
  end
  return cy + (u + ST.YOFF) * s
end
local function S(u) return u * s end
local show_txt = true

-- Retina / HiDPI: a gfx ablak a kijelző valódi pixelfelbontásán rajzol (gfx.ext_retina = 2 Retinán,
-- 1 normál kijelzőn; képernyők közti mozgatáskor magától változik)
local function RET() return math.max(1, gfx.ext_retina or 1) end

local function bg_lum(x, y)
  local ox, oy = gfx.x, gfx.y
  gfx.x, gfx.y = x, y
  local r, g, b = gfx.getpixel()
  gfx.x, gfx.y = ox, oy
  return 0.30 * (r or 0) + 0.59 * (g or 0) + 0.11 * (b or 0)
end

-- sötét, átlátszatlan tinta? (felirat, skála)
local function dark_ink()
  local r, g, b, a = gfx.r or 0, gfx.g or 0, gfx.b or 0, gfx.a or 1
  return a > 0.5 and math.max(r, g, b) < 0.40
end

-- a sötét tinta világos párja: színtelenből törtfehér, színesből ugyanaz a szín világosan
local function light_ink(r, g, b)
  if math.max(r, g, b) - math.min(r, g, b) < 0.10 then
    return 0.80, 0.82, 0.87
  end
  local m = math.max(r, g, b, 0.01)
  local f = 0.85 / m
  return math.min(1, r * f * 0.75 + 0.22), math.min(1, g * f * 0.75 + 0.22), math.min(1, b * f * 0.75 + 0.22)
end

local function median3(a, b, c)
  if a > b then a, b = b, a end
  if b > c then b, c = c, b end
  if a > b then a, b = b, a end
  return b
end

ST.GC = dofile(dir .. "gfx_cache_lib.lua").install(gfx)   -- text widths and fonts are remembered (1.101.406)
local _drawstr = gfx.drawstr
local no_flip = false          -- világító gombon a sötét felirat marad
-- FONTOS: a további argumentumokat csak akkor adjuk tovább, ha a hívó megadta őket
-- (a REAPER a nil right/bottom értéket 0-nak venné, és minden feliratot levágna)
gfx.drawstr = function(str, ...)
  if not no_flip and dark_ink() then
    local x, y = gfx.x, gfx.y
    local w, h = gfx.measurestr(str)
    -- a háttér: a felirat körüli három pont mediánja (a dombornyomás fényes árnyéka nem zavarja)
    -- a felirat helyén lévő háttér (a szöveg még nincs kirajzolva), öt pont
    local v = { bg_lum(x + w * 0.20, y + h * 0.45), bg_lum(x + w * 0.50, y + h * 0.55), bg_lum(x + w * 0.80, y + h * 0.45),
                bg_lum(x + w * 0.35, y + h * 0.80), bg_lum(x + w * 0.65, y + h * 0.20) }
    table.sort(v)
    local l = v[3]                                  -- öt pont mediánja
    if l < 0.36 then
      local r, g, b, a = gfx.r, gfx.g, gfx.b, gfx.a
      local lr, lg, lb = light_ink(r, g, b)
      gfx.set(lr, lg, lb, a)
      gfx.x, gfx.y = x, y
      _drawstr(str, ...)
      gfx.set(r, g, b, a)
      return
    end
  end
  -- light letters on silver / paper / lit keys: dark ink, a colour in its dark shade (the silver look, 2026-12-26)
  local r, g, b, a = gfx.r, gfx.g, gfx.b, gfx.a
  if gfx.dest < 0 and not ST.KEEP and 0.30 * r + 0.59 * g + 0.11 * b > 0.36 then
    local x, y = gfx.x, gfx.y
    local h = gfx.texth or 10
    local ym = y + h * 0.5
    local l = median3(bg_lum(math.max(0, x - 1), ym), bg_lum(x + h * 0.4, ym), bg_lum(x + h * 0.9, ym))
    if l > 0.36 then
      if math.max(r, g, b) - math.min(r, g, b) < 0.15 then
        if r > 0.74 then gfx.set(0.094, 0.082, 0.071, a) else gfx.set(0.200, 0.185, 0.165, a) end
      else gfx.set(r * 0.32, g * 0.29, b * 0.29, a) end
      gfx.x, gfx.y = x, y
      _drawstr(str, ...)
      gfx.set(r, g, b, a)
      return
    end
  end
  return _drawstr(str, ...)
end

-- modern megjelenésben a klasszikus színek közös átfestése: borostyán kiemelés -> kék, krém (papír / LCD)
-- felületek -> sötét; a sötét feliratok ezeken maguktól világosra váltanak
ST.REMAP = {
  { 1.00, 0.68, 0.18, 0.925, 0.894, 0.816 }, { 1.00, 0.64, 0.18, 0.925, 0.894, 0.816 }, { 1.00, 0.70, 0.25, 0.925, 0.894, 0.816 },
  { 1.00, 0.70, 0.20, 0.93, 0.95, 0.99 },
  { 0.95, 0.90, 0.74, 0.17, 0.18, 0.21 }, { 0.97, 0.95, 0.88, 0.17, 0.18, 0.21 }, { 0.96, 0.93, 0.84, 0.17, 0.18, 0.21 },
  { 0.98, 0.96, 0.90, 0.17, 0.18, 0.21 }, { 0.93, 0.91, 0.85, 0.17, 0.18, 0.21 },
}
local function rgb(r, g, b, a)
  for _, m in ipairs(ST.REMAP) do
    if math.abs(r - m[1]) < 0.02 and math.abs(g - m[2]) < 0.02 and math.abs(b - m[3]) < 0.02 then r, g, b = m[4], m[5], m[6] break end
  end
  gfx.set(r, g, b, a or 1)
end
local function rect(x, y, w, h, fill) gfx.rect(x, y, w, h, fill == nil and 1 or fill) end
local function circ(x, y, r, fill) gfx.circle(x, y, r, fill and 1 or 0, 1) end
local function line(x1, y1, x2, y2)
  if dark_ink() then
    local l = bg_lum(math.floor((x1 + x2) / 2) + ((y1 == y2) and 0 or 2), math.floor((y1 + y2) / 2) + ((y1 == y2) and 2 or 0))
    if l < 0.36 and l > 0.11 then
      local r, g, b, a = gfx.r, gfx.g, gfx.b, gfx.a
      gfx.set(0.72, 0.72, 0.70, a); gfx.line(x1, y1, x2, y2, 1); gfx.set(r, g, b, a)
      return
    end
  end
  gfx.line(x1, y1, x2, y2, 1)
end
local function ctext(x, y, str)
  local w, h = gfx.measurestr(str)
  gfx.x, gfx.y = x - w / 2, y - h / 2
  gfx.drawstr(str)
end
local function ltext(x, y, str)
  local _, h = gfx.measurestr(str)
  gfx.x, gfx.y = x, y - h / 2
  gfx.drawstr(str)
end
-- az utolsó (UTF-8) karakter levágása
local function utf8_chop(t) return (t:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")) end
-- betűméret-szorzó (jobb klikk üres helyen: Normál / Nagy / Extra nagy); alapból Nagy (1080p-hez)
local FS = 1.25      -- one text size (the old Normal was too small, Large and Extra large looked the same)
-- nagyítás: 1.0 = a teljes oszlop kifér az ablak magasságába; nagyobbnál függőlegesen görgethető
-- (v79) nincs külön nagyítás: a széles elrendezés a régi 125 %-os méretben fér ki görgetés nélkül
local ZOOM = 1.0
reaper.DeleteExtState("ConsoleMixer", "zoom", true)
local vscroll, vmax = 0, 0
-- text size: +20 % on every Console text – buttons still fit their label into the pill (it shrinks only when it would not fit)
ST.TXT = 1.2
local function FSE() return math.min(FS, 1.25) * ST.TXT end
local function font_small() gfx.setfont(2, "Arial", math.max(9, math.floor(8.6 * s * FSE() + 0.5)), string.byte("b")) end   -- 8 -> 8.6 (1.101.445; look_lib adds a tenth to every size)
-- nagyobb, jól olvasható betű a tekerők értékeihez és a gombfeliratokhoz
local function font_val() gfx.setfont(6, "Arial", math.max(10, math.floor(10.4 * s * FSE() + 0.5))) end
local function font_btn() gfx.setfont(7, "Arial", math.max(9, math.floor(9.2 * s * FSE() + 0.5)), string.byte("b")) end

local LIT = { {1.00, 0.64, 0.18}, {0.98, 0.40, 0.34}, {1.00, 0.86, 0.38} }

-- ---------------------------------------------------------------- MODERN (C) LOOK
-- Sötét, lapos "modern hardver" felület: értékív a tekerők körül, kerek (pill) kapcsolók, vékony
-- mérők, szekció-színek. Kapcsoló: jobb klikk > Console look > Modern / Classic.
-- the hardware look: look_lib.lua turns every neutral into warm metal greys
-- and cream lettering; the pictures of the knobs, faders, switches and metal come from Console/skin/hw_*.png
ST.LK = dofile(dir .. "look_lib.lua").install(gfx, dir)
ST.ACC = ST.LK.CREAM                                            -- on / selected: cream
ST._gset = gfx.set
-- pointer colours of the knobs: 0 neutral 1 cream 2 / 4 green 3 red 5 blue 6 orange 7 FILTER 8 DYNAMICS
ST.MCAP = { [0] = { 0.894, 0.875, 0.820 }, ST.LK.CREAM, ST.LK.GREEN, ST.LK.RED, ST.LK.GREEN, ST.LK.BLUE, ST.LK.ORANGE,
            ST.LK.ORANGE, ST.LK.YELLOW }
ST.MLIT = { { 0.839, 0.812, 0.753 }, { 0.800, 0.360, 0.270 }, ST.LK.YELLOW }   -- lit keys: cream, red, yellow
-- kitöltött lekerekített téglalap / pill
ST.fold_lbl = {}
-- the red display glass of the transport bar, for every display and every field one chooses from
-- arm / disarm. While REAPER's "arm when selected" option is on, a change of the arm only switches the option off (7.86): so the option is
-- taken off for the moment and put back
function ST.arm(tr, a)
  local auto = reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") > 0.5
  if auto then reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", 0) end
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", a)
  if auto then reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", 1) end
end
ST.LCD = { on = { 1.0, 0.37, 0.24 }, dim = { 0.72, 0.25, 0.17 }, hot = { 1.0, 0.80, 0.42 } }     -- hot = a warning on the red display
function ST.glass(x, y, w, h)
  x, y, w, h = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
  ST._gset(1, 1, 1, 0.22); gfx.rect(x - 1, y + h + 1, w + 2, 1, 1)
  ST._gset(0.065, 0.060, 0.057, 1); gfx.rect(x - 1, y - 1, w + 2, h + 2, 1)
  ST.LK.raw_grad(x, y, w, h, 0.115, 0.030, 0.023, 1, 0, 0, 0, 0, 0.060 / math.max(1, h), 0.015 / math.max(1, h), 0.011 / math.max(1, h), 0)
end
function ST.lset(c, a) ST._gset(c[1], c[2], c[3], a or 1) end
function ST.rbox(x, y, w, h, r)
  -- egész pixelekre igazított, soronkénti kitöltés: szabályos, szimmetrikus lekerekítés
  -- (a gfx.circle-es sarkok törtpixeles helyzetben „szarvakat” hagytak alul)
  local x0, y0 = math.floor(x + 0.5), math.floor(y + 0.5)
  local ww, hh = math.floor(x + w + 0.5) - x0, math.floor(y + h + 0.5) - y0
  if ww <= 0 or hh <= 0 then return end
  if hh > S(6) and ww > S(6) then r = math.min(r, S(2.2)) end     -- plates, keys and slots have small corners, no pills
  r = math.max(0, math.min(r, ww / 2, hh / 2))
  if r < 1 then gfx.rect(x0, y0, ww, hh, 1) return end
  -- rows of the same width are one rectangle (1.101.406): the same pixels with a few calls instead of one per row –
  -- a tall card was several hundred one-pixel rectangles (8266 gfx.rect calls per frame)
  local run_y, run_in, i = 0, nil, 0
  while i <= hh do
    local inset, nxt = -1, i + 1
    if i < hh then
      local cy, dy = i + 0.5, 0
      if cy < r then dy = r - cy elseif cy > hh - r then dy = cy - (hh - r) end
      if dy > 0 then inset = math.floor(r - math.sqrt(math.max(0, r * r - dy * dy)) + 0.5)
      else inset = 0; nxt = math.max(nxt, math.floor(hh - r - 0.5) + 1) end      -- the straight middle in one step
    end
    if inset ~= run_in then
      if run_in and ww - 2 * run_in > 0 then gfx.rect(x0 + run_in, y0 + run_y, ww - 2 * run_in, i - run_y, 1) end
      run_y, run_in = i, inset
    end
    i = nxt
  end
end
-- ---------------------------------------------------------------- module cards (new look, step 1)
-- Every module of a channel strip
-- sits on a rounded card with a header band; its IN key is drawn as a switch in the header. A module that is OFF shows
-- only the header band. Modern look only; drawing only – no function changed.
ST.CARDS_ON = false
function ST.card(x0, y0, x1, y1, on, hb)
  if not on then y1 = y0 + hb end
  x0, y0, x1, y1 = math.floor(x0 + 0.5), math.floor(y0 + 0.5), math.floor(x1 + 0.5), math.floor(y1 + 0.5)
  local w, h = x1 - x0, y1 - y0
  if w < 2 or h < 2 then return end
  local e, d = math.max(1, math.floor(S(0.7) + 0.5)), math.max(1, math.floor(S(1.4) + 0.5))
  ST.CLN = (ST.CLN or 0) % 12 + 1; ST.CLIST[ST.CLN] = { x0, y0, x1, y1 }
  if ST.PLATE then                    -- one long plate per channel: the parts are divided by an engraved line
    local gy = y0 - math.floor(S(1.5) + 0.5)
    if y0 > ST.PLATE + S(6) then
      ST._gset(0, 0, 0, 0.55); gfx.rect(x0 + S(3), gy, w - S(6), e, 1); ST._gset(1, 1, 1, 0.30); gfx.rect(x0 + S(3), gy + e, w - S(6), e, 1)
    end
    if x0 > (ST.PLATE_X or cx) + S(60) then
      ST._gset(0, 0, 0, 0.55); gfx.rect(x0 - S(3), y0 + S(3), e, y1 - y0 - S(4), 1); ST._gset(1, 1, 1, 0.30); gfx.rect(x0 - S(3) + e, y0 + S(3), e, y1 - y0 - S(4), 1)
    end
    ST.SCREWED = false
    return
  end
  for i = 4, 1, -1 do                 -- its shadow on the panel: only the strips that show (1.101.445)
    local dx, dy = math.max(1, math.floor(i * d * 0.3 + 0.5)), math.max(1, math.floor(i * d * 0.75 + 0.5))
    ST._gset(0, 0, 0, 0.14); gfx.rect(x0, y1, w + dx, dy, 1); gfx.rect(x1, y0 + dy, dx, h - dy, 1)
  end
  local m = ST.LK.plate(w, h, e)
  if m then gfx.a, gfx.mode = 1, 2; gfx.blit(m.id, 1, 0, 0, 0, w, h, x0, y0, w, h); gfx.mode = 0   -- 2 = plain copy, the plate is solid
  else ST._gset(0.52, 0.51, 0.49, 1); gfx.rect(x0, y0, w, h, 1) end
  if not on then ST._gset(0, 0, 0, 0.20); gfx.rect(x0, y0, w, h, 1) end
  ST.SCREWED = on == "screws" or on == "foot"
  if ST.SCREWED then
    local q = S(6)
    for i, p in ipairs({ { x0 + q, y0 + q }, { x1 - q, y0 + q }, { x0 + q, y1 - q }, { x1 - q, y1 - q } }) do
      local e2 = ST.LK.part("hw_screw" .. (i * 2 % 3), S(10))
      if e2 and (i > 2 or on ~= "foot") then ST.LK.blit(e2, p[1], p[2]) end
    end
  end
end
-- a card's controls keep clear of its edges:
-- the knobs of a narrow card move a little towards its middle, and a name or value never crosses the edge
ST.CLIST = {}
function ST.card_at(x, y)
  if not ST.CARDS_ON then return nil end
  for i = 0, 11 do
    local c = ST.CLIST[((ST.CLN or 1) - 1 - i) % 12 + 1]
    if c and x >= c[1] and x <= c[3] and y >= c[2] and y <= c[4] then return c end
  end
end
function ST.card_x(x, y)
  local c = ST.card_at(x, y)
  if not c or c[3] - c[1] > S(270) then return x end
  local m = (c[1] + c[3]) / 2
  return m + (x - m) * 0.93
end
function ST.card_tx(x, y, w)                    -- the middle of a text w wide, kept inside the card
  local c = ST.card_at(x, y)
  if not c then return x end
  local p = S(4)
  return math.max(c[1] + p + w / 2, math.min(c[3] - p - w / 2, x))
end
-- the MIX part of an AUX bus / the master moves with the strips' common fader gain (ST.FOLD_U)
ST.HEADPAD = 4   -- room under the strip / aux header
function ST.mixU(base, no_pad)
  local U = ST.FOLD_U or 0
  ST.MIXU_C = ST.MIXU_C or {}
  local key = tostring(base) .. ":" .. U .. ":" .. tostring(no_pad)
  local t = ST.MIXU_C[key]
  if not t then
    t = {}
    for _, e in ipairs(base or {}) do t[#t + 1] = { e[1], e[2] } end
    if U ~= 0 then t[#t + 1] = { 767, -U }; t[#t + 1] = { 859, U } end
    if not no_pad then t[#t + 1] = { 23, ST.HEADPAD }; t[#t + 1] = { 858.6, -ST.HEADPAD } end
    table.sort(t, function(p1, p2) return p1[1] < p2[1] end)
    ST.MIXU_C = { [key] = t }
  end
  return t
end
-- automatic cards for the AUX buses and the master: every header there opens a card that reaches down to the next header below it (positions remembered
-- from the previous frame – the layout does not move between frames); the IN switch drawn after the header tells
-- whether the module is on (OFF = header band only, from the next frame on).
ST.CARD_PREV, ST.CARD_ONS, ST.CARDS_AUTO = {}, {}, false
function ST.cards_begin(col, cx0)
  ST.CARDS_ON, ST.CARDS_AUTO = true, true
  ST.CARD_COL, ST.CARD_CX, ST.CARD_NOW, ST.CARD_BOTTOM, ST.CARD_KEY = col, cx0, {}, nil, nil
  -- one plate for the whole column, drawn with its first header (1.101.443)
  ST.PLATE, ST.PLATE_X, ST.PLATE_NEXT = nil, nil, col == "master" and 337 or 157
end
function ST.cards_end()
  if ST.CARD_COL then ST.CARD_PREV[ST.CARD_COL] = ST.CARD_NOW end
  ST.CARDS_ON, ST.CARDS_AUTO, ST.CARD_KEY = false, false, nil
  ST.PLATE, ST.PLATE_X, ST.PLATE_NEXT = nil, nil, nil
end
function ST.auto_card(x0, y0, x1, hb)
  if ST.PLATE_NEXT then
    local u = ST.PLATE_NEXT; ST.PLATE_NEXT = nil
    ST.card(X(3), y0, X(u), ST.PLATE_BOT and cy + ST.PLATE_BOT * s or (gfx.h - (ST.TBH or 0) - S(4)), "foot", 0)
    ST.PLATE, ST.PLATE_X, ST.SCREWED = y0, X(3), false
  end
  local rx0, rx1 = x0 - ST.CARD_CX, x1 - ST.CARD_CX
  local key = math.floor(rx0 + 0.5) .. ":" .. math.floor(y0 + 0.5)
  local now = ST.CARD_NOW
  now[#now + 1] = { rx0, rx1, y0 }
  ST.CARD_KEY = key
  local bot
  for _, h in ipairs(ST.CARD_PREV[ST.CARD_COL] or {}) do
    if h[3] > y0 + hb and h[1] < rx1 - 2 and h[2] > rx0 + 2 and (not bot or h[3] < bot) then bot = h[3] end
  end
  bot = bot and (bot - math.max(2, math.floor(hb / 6))) or ST.CARD_BOTTOM or (y0 + hb)
  local on = ST.CARD_ONS[ST.CARD_COL .. "|" .. key]
  if on == nil then on = true end
  ST.card(x0, y0, x1, bot, on, hb)
end
-- the IN key as a switch (pill, knob left = OFF, right = ON), right-aligned in its cell
function ST.switch(x, y, w, h, on, click)
  local sh = math.max(6, math.floor(h * 0.78 + 0.5))
  local sw = math.floor(sh * 1.85 + 0.5)
  local sx = math.floor(x + w - sw + 0.5)
  local sy = math.floor(y + (h - sh) / 2 + 0.5)
  ST._gset(0.43, 0.42, 0.39, 1); gfx.rect(sx - 1, sy - 1, sw + 2, sh + 2, 1)
  ST._gset(0.063, 0.059, 0.055, 1); gfx.rect(sx, sy, sw, sh, 1)
  if on then ST._gset(0.41, 0.745, 0.36, 1); gfx.rect(sx + 2, sy + sh * 0.30, math.max(2, sw * 0.12), sh * 0.40, 1) end   -- a small lamp in the slot
  local nw = sw * 0.62
  local e = ST.LK.part("hw_nub", nw * 163 / 119)
  local kx = on and (sx + sw - nw / 2 - 1) or (sx + nw / 2 + 1)
  if e then ST.LK.blit(e, kx + nw * 0.012, sy + sh / 2 + e.h * 0.063)
  else ST._gset(0.84, 0.81, 0.75, 1); gfx.rect(kx - nw / 2, sy + 1, nw, sh - 2, 1); ST._gset(0.1, 0.09, 0.08, 1); gfx.rect(kx - 1, sy + 2, 2, sh - 4, 1) end
  return sx, sy, sw, sh
end
-- vastag ív (REAPER: 0 rad = fent, óramutató szerint)
function ST.arc(x, y, r, a0, a1, th)
  local st = 0.5
  local k = 0
  while k <= th do gfx.arc(x, y, r + k, a0, a1, 1); k = k + st end
end

-- ======================================================================= hit-teszt nyilvántartás
local hits = {}
local function add_hit(x0, y0, x1, y1, h) hits[#hits + 1] = { x0, y0, x1, y1, h } end

local select_track
console_sel_t = 0
-- összecsukott folderek a Console-ban (GUID -> true); a REAPER TCP-jét nem érinti
local folded = {}

-- folder-színek: minden folder más színt kap (sorrend szerint), a benne lévő sávok ehhez igazodnak
local FOLDER_PAL = {          -- the painted colours of the hardware look (1.101.445)
  { 0.24, 0.48, 0.50 }, { 0.45, 0.34, 0.55 }, { 0.73, 0.48, 0.26 }, { 0.28, 0.43, 0.61 },
  { 0.59, 0.33, 0.44 }, { 0.52, 0.55, 0.31 }, { 0.63, 0.29, 0.25 }, { 0.34, 0.54, 0.41 },
}
-- the folder colours IYLAV gave until 1.101.445: a track that still has one of them gets its painted counterpart
ST.PAL_OLD = {}
for i, c in ipairs({ { 0.20, 0.70, 0.75 }, { 0.62, 0.40, 0.85 }, { 0.95, 0.55, 0.20 }, { 0.30, 0.55, 0.95 },
                     { 0.90, 0.35, 0.65 }, { 0.65, 0.75, 0.25 }, { 0.95, 0.30, 0.30 }, { 0.30, 0.85, 0.55 } }) do
  ST.PAL_OLD[math.floor(c[1] * 255 + 0.5) << 16 | math.floor(c[2] * 255 + 0.5) << 8 | math.floor(c[3] * 255 + 0.5)] = i
end
local fcolor = {}    -- folder track -> szín (minden képkockában újraszámolva)
local tcolor = {}    -- sáv -> a REAPER-ben beállított saját színe (ha van)
-- A Console és a TCP színei MINDIG egyeznek: a forrás a REAPER sávszíne. Ha egy foldernek nincs
-- színe, a Console ad neki egyet a palettáról, és ezt a REAPER-be is beírja – a folderre és a benne
-- lévő, még színtelen sávokra is –, így a TCP-ben is ugyanaz látszik.
local function native_rgb(col)
  if not col or col == 0 or (col & 0x1000000) == 0 then return nil end
  local r, g, b = reaper.ColorFromNative(col & 0xFFFFFF)
  return { r / 255, g / 255, b / 255 }
end
local function compute_folder_colors()
  fcolor, tcolor = {}, {}
  local n = 0
  local sync = reaper.GetExtState("Console", "sync_colors") ~= "0"
  local wrote = false
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local own = native_rgb(reaper.GetTrackColor(t))
    local pi = own and sync and ST.PAL_OLD[math.floor(own[1] * 255 + 0.5) << 16 | math.floor(own[2] * 255 + 0.5) << 8 | math.floor(own[3] * 255 + 0.5)]
    if pi then
      own = FOLDER_PAL[pi]
      reaper.SetTrackColor(t, reaper.ColorToNative(math.floor(own[1] * 255 + 0.5), math.floor(own[2] * 255 + 0.5), math.floor(own[3] * 255 + 0.5)) | 0x1000000)
    end
    if reaper.GetMediaTrackInfo_Value(t, "I_FOLDERDEPTH") > 0.5 then
      n = n + 1
      if not own then
        own = FOLDER_PAL[(n - 1) % #FOLDER_PAL + 1]
        if sync then
          if not wrote then reaper.Undo_BeginBlock(); wrote = true end
          reaper.SetTrackColor(t, reaper.ColorToNative(math.floor(own[1] * 255 + 0.5), math.floor(own[2] * 255 + 0.5), math.floor(own[3] * 255 + 0.5)))
        end
      end
      fcolor[t] = own
    elseif not own and sync then
      -- színtelen sáv egy folderben: megkapja a (legbelső) folder színét a REAPER-ben is
      local p = reaper.GetParentTrack(t)
      local pc = p and fcolor[p]
      if pc then
        if not wrote then reaper.Undo_BeginBlock(); wrote = true end
        reaper.SetTrackColor(t, reaper.ColorToNative(math.floor(pc[1] * 255 + 0.5), math.floor(pc[2] * 255 + 0.5), math.floor(pc[3] * 255 + 0.5)))
        own = pc
      end
    end
    tcolor[t] = own
  end
  if wrote then reaper.Undo_EndBlock("Console: track colours (Console and TCP in sync)", -1) end
end
-- a sávot tartalmazó legbelső folder színe (vagy a sáv saját folder-színe)
local function folder_color_of(tr)
  if fcolor[tr] then return fcolor[tr], true end
  local p = reaper.GetParentTrack(tr)
  while p do
    if fcolor[p] then return fcolor[p], false end
    p = reaper.GetParentTrack(p)
  end
  return nil
end

-- the Updates submenu of the Console menu: shows a newer version by itself (the engine looks quietly), no popup
function ST.upd_menu_head()
  local f = io.open(dir .. "VERSION"); local v = f and f:read("l") or "?"; if f then f:close() end
  local st, latest = reaper.GetExtState("Console", "upd_state"), reaper.GetExtState("Console", "upd_latest")
  if st:match("^restart ") then return "Updates – " .. st:match("^restart (.*)") .. " installed, restart REAPER" end
  if st:match("^installing") then return "Updates – installing " .. (st:match("^installing (.*)") or "") .. "…" end
  if latest ~= "" then return "Updates – NEW: " .. latest .. " available (installed: " .. v .. ")" end
  -- (1.101.437) "up to date" only when IYLAV really looks for new versions
  if reaper.GetExtState("Console", "upd_auto") == "0" then return "Updates (installed: " .. v .. " – automatic check is OFF)" end
  return "Updates (installed: " .. v .. ", up to date)"
end
function ST.upd_menu_first()
  local st, latest = reaper.GetExtState("Console", "upd_state"), reaper.GetExtState("Console", "upd_latest")
  if st:match("^restart ") then return "Restart REAPER now (finishes the update)" end
  if st:match("^installing") then return "#Installing…" end
  if latest ~= "" then return "Install " .. latest .. " now" end
  return "Check for updates now"
end
-- the automatic check on / off: says what it did; switched on, it looks for a new version at once
function ST.upd_auto_toggle()
  local on = reaper.GetExtState("Console", "upd_auto") == "0"
  local hu = ST.LG.lang() == "hu"
  reaper.SetExtState("Console", "upd_auto", on and "1" or "0", true)
  if on then
    ST.notice(hu and "Automatikus frissítéskeresés: BE" or "Automatic update check: ON")
    reaper.SetExtState("Console", "upd_cmd", "check", false)
  else
    ST.notice(hu and "Automatikus frissítéskeresés: KI\nAz IYLAV nem szól az új verziókról, amíg vissza nem kapcsolod."
      or "Automatic update check: OFF\nIYLAV will not tell you about new versions until you switch it on again.")
  end
end

-- language of the help bubbles and the Education: "en" (default) or "hu"; switching reloads the texts
ST.LG = dofile(dir .. "lang_lib.lua")
ST.KM = dofile(dir .. "keymap_lib.lua")   -- keyboard shortcuts: REAPER / Pro Tools style
do local _mb = reaper.MB; reaper.MB = function(m, t, k) if ST.LG.lang() == "hu" then m, t = ST.LG.trmb(m), ST.LG.word(t) end return _mb(m, t, k) end end
do local _gi = reaper.GetUserInputs; reaper.GetUserInputs = function(t, n, cap, def, ...) if ST.LG.lang() == "hu" then t, cap = ST.LG.word(t), ST.LG.fields(cap) end
  -- the dialog opens where you clicked (Console window, TCP …) – the Engine moves it there
  local mx, my = reaper.GetMousePosition()
  reaper.SetExtState("Console", "dlg_place", t .. "\t" .. math.floor(mx) .. "\t" .. math.floor(my) .. "\t" .. reaper.time_precise(), false)
  local r = table.pack(_gi(t, n, cap, def, ...))
  reaper.DeleteExtState("Console", "dlg_place", false)
  return table.unpack(r, 1, r.n) end end
do local _gf = reaper.GetUserFileNameForRead; reaper.GetUserFileNameForRead = function(f, t, ...) if ST.LG.lang() == "hu" then t = ST.LG.word(t) end return _gf(f, t, ...) end end
function ST.lang() return ST.LG.lang() end
ST.TRC = {}
function ST.tr_line(l)
  if ST.LG.lang() ~= "hu" then return l end
  local c = ST.TRC[l]
  if not c then c = ST.LG.tr(l); ST.TRC[l] = c end
  return c
end
function ST.set_lang(l)
  reaper.SetExtState("Console", "lang", l, true)
  HL = dofile(dir .. "help_lib.lua")
  ST.GL = dofile(dir .. "glossary_lib.lua")
  ST.TRC = {}
  if ST.LU then ST.LU.reset() end
  if ST.INF and ST.INF.open then ST.INFO = dofile(dir .. "info_lib.lua") end
end

ST.FIGBUF = 1015     -- off-screen image slot for the Education figures (knobs use 20–960, icons 961–1000, loader 1022)
-- Education > MICS: texts by language (figures taken from the English blocks, same order) and the figure drawer
function ST.mics()
  local lang = ST.lang()
  if ST.MIC and ST.MIC_lang == lang then return ST.MIC end
  local en = dofile(dir .. "mics_lib.lua")
  local t = en
  if lang == "hu" then
    local ok, hu = pcall(dofile, dir .. "mics_lib_hu.lua")
    if ok and hu and #hu.BLOCKS == #en.BLOCKS then
      for i, b in ipairs(hu.BLOCKS) do b.fig = en.BLOCKS[i].fig end
      t = hu
    end
  end
  ST.MF = ST.MF or dofile(dir .. "micfig_lib.lua")
  -- the blocks list their lines directly after the title; the Education pages want { title, { lines… } }
  local blocks = {}
  for _, b in ipairs(t.BLOCKS) do
    local lines = {}
    for i = 2, #b do lines[#lines + 1] = b[i] end
    blocks[#blocks + 1] = { b[1], lines, cat = b.cat, fig = b.fig }
  end
  t = { CATS = t.CATS, BLOCKS = blocks }
  ST.MIC, ST.MIC_lang = t, lang
  return t
end
-- globális nyelvkapcsoló a Console jobb klikk menüjének elején (csak magyar billentyűzetnél)
function ST.lang_menu()
  do return "", 0 end           -- the language key is on the transport bar now (user's wish: one place only)
  if not ST.LG.hu_keyboard() then return "", 0 end
  local hu = ST.LG.lang() == "hu"
  return ">Language / Nyelv|" .. (hu and "" or "!") .. "English|<" .. (hu and "!" or "") .. "Magyar||", 2
end

-- súgóbuborékok: egy terület fölé víve a figyelmeztetés magyarázata és javaslat (angolul)
local tips = {}
-- With the help switched off only warnings stay (red / amber bubbles): every other bubble – meter explanations, status
-- notes – counts as help
local function add_tip(x0, y0, x1, y1, col, lines, help)
  if not help then
    local warn = col and (col[1] or 0) >= 0.86 and (col[2] or 1) <= 0.8 and (col[3] or 1) <= 0.397   -- LK.WARN / LK.ALERT included
    if not warn then help = true end
  end
  tips[#tips + 1] = { x0, y0, x1, y1, col, lines, help = help }
end
local tip_hover = { key = nil, t = 0 }

-- súgó keresése: szekció:sáv:felirat -> szekció:felirat -> (busz) BUS COMP:felirat -> felirat
local function help_for(label)
  local T = HL.TIPS
  local sec = cur_section or ""
  -- the short names of the compact cards have the same help as the full ones (without this THR, ATK and REL had none)
  if not T[sec .. ":" .. label] then
    label = ({ THR = "THRESH", ATK = "ATTACK", REL = "RELEASE" })[label] or (sec == "COMP" and label == "GAIN" and "MAKE-UP") or label
  end
  if label == "FREQ" or label == "Q" then
    local k = T[sec .. ":" .. last_band .. ":" .. label]
    if k then return k end
  end
  if bus_ctx and (sec == "COMP" or sec == "BUS COMP") and T["BUS COMP:" .. label] then return T["BUS COMP:" .. label] end
  -- the cards got new titles with the new look, the help texts are filed under the old ones; the FILTER and DE-ESS headers
  -- are drawn one after the other, so the filter's knobs come under DE-ESS (1.101.408: about 70 controls had lost their help)
  local s2 = ({ FILTER = "FILTERS", ["DE-ESS"] = (label == "HPF" or label == "LPF") and "FILTERS" or "DE-ESSER", ["PAN & FADER"] = "MIX",
    MASTER = "MIX", ["EXTRA FX"] = "INSERTS" })[sec] or (sec:find("^AUX %d") and "AUX RETURN") or nil
  return T[sec .. ":" .. label] or (s2 and T[s2 .. ":" .. label]) or T[label]
end
local HELP_COL = { 0.561, 0.690, 0.800 }
-- plug-in name hover with the help OFF: its PDC (latency) at once; with the help ON only the help bubble shows
function ST.pdc_tip(x0, y0, x1, y1, tr, idx, name)
  if HELP_ON or not tr or not idx then return end
  local ok, v = reaper.TrackFX_GetNamedConfigParm(tr, idx, "pdc")
  local n = ok and tonumber(v) or nil
  local sr = reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false)
  if not sr or sr <= 0 then sr = tonumber(reaper.format_timestr_pos(1, "", 4)) or 48000 end
  local l2 = not n and "PDC: not reported" or (n == 0 and "PDC: 0 samples (no latency)"
    or string.format("PDC: %d samples (%.2f ms at %d Hz)", n, n / sr * 1000, math.floor(sr + 0.5)))
  local nm = (name or ""):gsub("^%u+%d?i?:%s*", "")
  tips[#tips + 1] = { x0, y0, x1, y1, { 0.561, 0.690, 0.800 }, { nm, l2 }, help = false, nohelp = true }
end
-- true when another window of REAPER (a plug-in, the MIDI editor) lies over the mixer under the mouse: gfx only tells where the
-- mouse is, not what is on top, so the help of the covered knob came up beside the plug-in.
-- Hides nothing until the mixer has once been recognised under the mouse; without js_ReaScriptAPI it is never "covered".
function ST.covered()
  local R = reaper
  if not (R.JS_Window_FromPoint and R.JS_Window_Find and R.JS_Window_IsChild) then return false end
  local C, now = ST.CV, R.time_precise()
  if not C then C = { t = -9 }; ST.CV = C end
  if now - C.t > 2 then C.t = now; C.h = R.JS_Window_Find(TITLE, true) end   -- looked up again: docking makes a new window
  if not C.h then return false end
  local w = R.JS_Window_FromPoint(R.GetMousePosition())
  if not w then return C.seen == true end                                         -- nothing of REAPER there
  if w == C.h or R.JS_Window_IsChild(C.h, w) then C.seen = true return false end
  return C.seen == true
end
local function draw_tips()
  local mx, my = gfx.mouse_x, gfx.mouse_y
  if drag then tip_hover.key = nil return end
  if ST.MENU and ST.MENU.levels and #ST.MENU.levels > 0 then tip_hover.key = nil return end   -- no bubbles over an open menu
  for i = #tips, 1, -1 do
    local t = tips[i]
    if mx >= t[1] and mx <= t[3] and my >= t[2] and my <= t[4] and not (t.help and not HELP_ON) and not (t.nohelp and HELP_ON) then
      if ST.covered() then tip_hover.key = nil return end
      -- a súgó kis késleltetéssel jelenik meg (a figyelmeztetések azonnal)
      local key = math.floor(t[1]) .. ":" .. math.floor(t[2])
      if tip_hover.key ~= key then tip_hover.key = key; tip_hover.t = reaper.time_precise() end
      if t.help and reaper.time_precise() - tip_hover.t < 0.45 then return end
      -- a third larger, the title bold, long lines wrapped
      local fz = math.floor(16 * math.max(RET(), s) + 0.5)
      local tl = {}
      -- translated into a copy: writing it back into t[6] changed shared help tables for good, so after switching to
      -- English the bubbles stayed Hungarian
      local pad = math.floor(fz * 0.7)
      local maxw = math.min(gfx.w - 4 - pad * 2, fz * 42)
      for k0, l in ipairs(t[6]) do
        gfx.setfont(4, "Arial", fz, k0 == 1 and string.byte("b") or 0)
        local cur = ""
        l = tostring(ST.tr_line(l) or "")
        if gfx.measurestr(l) <= maxw then cur = l
        else for word in l:gmatch("%S+") do
          local try = cur == "" and word or cur .. " " .. word
          if cur ~= "" and gfx.measurestr(try) > maxw then tl[#tl + 1] = { cur, k0 == 1 }; cur = word else cur = try end
        end end
        tl[#tl + 1] = { cur, k0 == 1 }
      end
      local w, lh = 0, 0
      for _, l in ipairs(tl) do
        gfx.setfont(4, "Arial", fz, l[2] and string.byte("b") or 0)
        local a, b = gfx.measurestr(l[1]); w = math.max(w, a); lh = math.max(lh, b)
      end
      lh = math.floor(lh * 1.12 + 0.5)
      local bw, bh = w + pad * 2, lh * #tl + pad * 2
      local bx = math.max(2, math.min(gfx.w - bw - 2, mx + 14))
      local by = my - bh - 10
      if by < 2 then by = math.max(2, math.min(my + 18, gfx.h - bh - 2)) end
      gfx.set(0, 0, 0, 0.5); gfx.rect(bx + 3, by + 3, bw, bh, 1)
      gfx.set(0.10, 0.10, 0.11, 0.97); gfx.rect(bx, by, bw, bh, 1)
      gfx.set(t[5][1], t[5][2], t[5][3]); gfx.rect(bx, by, bw, 3, 1)
      for k, l in ipairs(tl) do
        gfx.setfont(4, "Arial", fz, l[2] and string.byte("b") or 0)
        if l[2] then gfx.set(t[5][1], t[5][2], t[5][3]) else gfx.set(0.95, 0.95, 0.93) end
        gfx.x, gfx.y = bx + pad, by + pad + (k - 1) * lh
        gfx.drawstr(l[1])
      end
      return
    end
  end
end
local function find_hit(mx, my)
  for i = #hits, 1, -1 do
    local t = hits[i]
    if mx >= t[1] and mx <= t[3] and my >= t[2] and my <= t[4] then return t[5] end
  end
end

-- ======================================================================= értékformázás
local function fmt(f, v, mn)
  local i = math.floor(v + 0.5)
  if f == 0 then return v >= 1000 and string.format("%.1fk", v / 1000) or string.format("%.0f", v) end
  if f == 1 then return string.format("%+.1f", v) end
  if f == 2 then return string.format("%.1f:1", v) end
  if f == 3 then return v >= 1000 and string.format("%.2fs", v / 1000) or string.format("%.0fms", v) end
  if f == 4 then return string.format("%.2f", v) end
  if f == 5 then return v <= mn + 0.5 and "OFF" or string.format("%.0f", v) end
  if f == 6 then return v >= 21990 and "OFF" or string.format("%.1fk", v / 1000) end
  if f == 7 then return v >= 39.9 and "FULL" or string.format("%.0f dB", v) end
  if f == 8 then return v <= -59.9 and "OFF" or string.format("%+.1f", v) end
  if f == 9 then return ({ "2", "4", "10" })[i + 1] or "?" end
  if f == 10 then return ({ ".1", ".3", "1", "3", "10", "30" })[i + 1] or "?" end
  if f == 11 then return ({ ".1", ".3", ".6", "1.2", "AUTO" })[i + 1] or "?" end
  if f == 12 then return string.format("%.0f%%", v) end
  if f == 13 then return string.format("%.1f", v) end
  if f == 14 then return v <= 20.5 and "OFF" or string.format("%.0f", v) end
  if f == 16 then return v < 9.95 and string.format("%.1fms", v) or string.format("%.0fms", v) end
  if f == 17 then return v < 0.995 and string.format("%.2fms", v) or (v < 9.95 and string.format("%.1fms", v) or string.format("%.0fms", v)) end
  if f == 15 then
    if math.abs(v) < 0.005 then return "C" end
    return (v < 0 and "L" or "R") .. string.format("%.0f", math.abs(v) * 100)
  end
  return string.format("%.1f", v)
end

local function v2t(v, mn, mx, lg)
  local t = lg and (math.log(v / mn) / math.log(mx / mn)) or ((v - mn) / (mx - mn))
  return math.max(0, math.min(1, t))
end
local function t2v(t, mn, mx, lg, stepped)
  local v = lg and (mn * math.exp(t * math.log(mx / mn))) or (mn + t * (mx - mn))
  if stepped then v = math.floor(v + 0.5) end
  return math.max(mn, math.min(mx, v))
end

-- ---------------------------------------------------------------- pictures of the hardware look (Console/skin/hw_*.png, look_lib.lua)
local SRC_SLOT = 1022                                   -- ideiglenes betöltő hely

local IMG_FIRST, IMG_LAST = 20, 960        -- 961..1000: hangszer-ikonok
local kcache, knext = {}, IMG_FIRST
ST.LK.images(function()
  if knext > IMG_LAST then kcache, knext = {}, IMG_FIRST; ST.LK.forget() end
  knext = knext + 1
  return knext - 1
end, SRC_SLOT)

-- fém fadersapka képből (méretenként egyszer elkészítve)

local function knob_gfx(x, y, r, t, col)
  -- the bakelite knob with its printed scale is one picture per size; only the pointer is drawn live
  t = math.max(0, math.min(1, t))
  local rp = math.floor(r * 2 + 0.5) / 2
  local silver = ST.CARDS_ON                                   -- dark scale on a plate, light one on the graphite
  local key = (silver and "hs" or "hw") .. rp
  local e = kcache[key]
  if not e then
    local p = ST.LK.part("hw_knob", rp * 2.95)
    if knext > IMG_LAST then kcache, knext = {}, IMG_FIRST; ST.LK.forget(); p = ST.LK.part("hw_knob", rp * 2.95) end
    local id = knext; knext = knext + 1
    local sz = math.ceil(rp * 3.1) + 2
    local c = sz / 2
    gfx.setimgdim(id, -1, -1); gfx.setimgdim(id, sz, sz)
    local od = gfx.dest
    gfx.dest = id
    if p then ST.LK.blit(p, c, c)
    else ST._gset(0.38, 0.37, 0.35, 1); gfx.circle(c, c, rp * 0.9, 1, 1); ST._gset(0.12, 0.115, 0.11, 1); gfx.circle(c, c, rp * 0.76, 1, 1) end
    if silver then gfx.set(0.12, 0.11, 0.10, 1) else gfx.set(0.70, 0.67, 0.61, 1) end
    for k = 0, 10 do
      local a = math.rad(-135 + 27 * k)
      local l = (k == 0 or k == 5 or k == 10) and 1.21 or 1.16
      gfx.line(c + math.sin(a) * rp * 1.06, c - math.cos(a) * rp * 1.06, c + math.sin(a) * rp * l, c - math.cos(a) * rp * l, 1)
    end
    gfx.dest = od
    e = { id = id, sz = sz, c = c }
    kcache[key] = e
  end
  gfx.a = 1; gfx.mode = 0
  gfx.blit(e.id, 1, 0, 0, 0, e.sz, e.sz, math.floor(x - e.c + 0.5), math.floor(y - e.c + 0.5), e.sz, e.sz)
  x, y = math.floor(x - e.c + 0.5) + e.c, math.floor(y - e.c + 0.5) + e.c
  local a = math.rad(-135 + 270 * t)
  local px, py = math.sin(a), -math.cos(a)
  local c = ST.MCAP[col] or ST.ACC
  ST._gset(c[1], c[2], c[3], 1)
  local n = math.max(3, math.ceil(r * 0.13) + 1)
  for o = 0, n - 1 do
    local w = (o / (n - 1) - 0.5) * r * 0.12
    gfx.line(x + px * r * 0.24 - py * w, y + py * r * 0.24 + px * w, x + px * r * 0.70 - py * w, y + py * r * 0.70 + px * w, 1)
  end
  return
end

-- csiszolt alumínium előlap (oszlopméretenként egyszer rajzolva)
local bcache, bnext = {}, 2
local function brushed(w, h)
  w, h = math.floor(w), math.floor(h)
  local e = ST.LK.back(w, h)
  if e then gfx.a, gfx.mode = 1, 0; gfx.blit(e.id, 1, 0, 0, 0, w, h, cx, cy, w, h)
  else ST._gset(0.12, 0.112, 0.104, 1); gfx.rect(cx, cy, w, h, 1) end
  gfx.set(1, 1, 1, 0.045); gfx.line(cx, cy, cx, cy + h - 1, 0)
  gfx.set(0, 0, 0, 0.55); gfx.line(cx + w - 1, cy, cx + w - 1, cy + h - 1, 0)
  return
end

local function screw(u, v)
  return
end

-- üveg-tükröződés mérők / VU fölé
local function glass(x, y, w, h)
  return
end

-- k = {u, v, r, mn, mx, def, col, lg, label, f, stepped, get, set, edit}
-- szöveg középre, a megadott szélességbe illesztve (szükség esetén kisebb betű, végül rövidítés)
LABEL_W = 56
local function ctext_fit(x, y, str, maxw, ff)
  str = ST.LG.t(str);                                 -- before it is shortened
  (ff or font_small)()
  if gfx.measurestr(str) > maxw then
    if ff and ST.FSZ[ff] then                         -- smaller in small steps (1.101.441), not at once the small font
      local z, lo = ST.FSZ[ff], 8
      while z > lo and gfx.measurestr(str) > maxw do
        z = math.max(lo, z - 0.4)
        gfx.setfont(8, "Arial", math.max(8, math.floor(z * s * FSE() + 0.5)), ff == font_val and 0 or string.byte("b"))
      end
    elseif ff then font_small() end                     -- előbb a kisebb betűvel próbálja
    if gfx.measurestr(str) > maxw then
      -- fokozatosan kisebb betű (nem ugrik rögtön apróra), és csak a végén rövidít
      local sz = (gfx.texth and gfx.texth > 0) and gfx.texth or math.floor(8 * s * FSE() + 0.5)
      local minsz = math.max(7, math.floor(sz * 0.65))
      while sz > minsz and gfx.measurestr(str) > maxw do
        sz = sz - 0.5
        gfx.setfont(8, "Arial", math.floor(sz + 0.5), string.byte("b"))
      end
      while #str > 1 and gfx.measurestr(str) > maxw do str = utf8_chop(str) end
    end
  end
  ctext(ST.card_tx(x, y, (gfx.measurestr(str))), y, str)
  font_small()
end

ST.font_lab = function() gfx.setfont(2, "Arial", math.max(9, math.floor(9.5 * s * FSE() + 0.5)), string.byte("b")) end   -- the name over a knob
ST.FSZ = { [font_val] = 10.4, [ST.font_lab] = 9.5 }
local KHIDE = false           -- EQ-sorokban a tekerők fölötti feliratot a sor-címke helyettesíti
local KNOB_R = 18.5            -- minden tekerő egyforma méretű (egységben)
local function knob(k)
  local x, y, r = X(k[1]), Y(k[2]), S(KNOB_R)
  if ST.CARDS_ON then x, y, r = ST.card_x(x, y), y - S(1.5), r * 0.93 end
  local v = k.get()
  knob_gfx(x, y, r, v2t(v, k[4], k[5], k[8]), k[7])
  local vtxt = k.fmtf and k.fmtf(v) or fmt(k[10], v, k[4])
  if show_txt then
    local mw = S(LABEL_W) * FLOW_HX
    local vw = mw + S(6)
    local gp = math.max(0, r - S(17.3)) * 0.85       -- a bigger knob has longer scale marks: its texts stand further out
    if ST.CARDS_ON then mw, vw = mw * 0.93, mw * 0.93 + S(0.5) end       -- never into the neighbour's text
    if ST.CARDS_ON then gfx.setfont(2, "Arial", math.max(9, math.floor(9.7 * s * FSE() + 0.5)), string.byte("b")) end
    if k[9] ~= "" and not KHIDE then rgb(0.08, 0.08, 0.09); ctext_fit(x, y - r - S(9) - gp, k[9], mw, ST.CARDS_ON and ST.font_lab or nil) end
    if k.off then ST._gset(0.27, 0.25, 0.225, 1) else rgb(0.10, 0.10, 0.12) end
    ctext_fit(x, y + r + S(ST.CARDS_ON and 7.4 or 6.5) + gp * 0.5, vtxt, vw, font_val)
  end
  -- súgó
  local lab = k[9] or ""
  if lab ~= "FREQ" and lab ~= "Q" and lab ~= "" then last_band = lab end
  local h = help_for(lab)
  if h then
    local lines = {}
    for i, l in ipairs(h) do lines[i] = l end
    lines[#lines + 1] = "Now: " .. tostring(vtxt) .. "   (drag, Shift = fine, double-click / right-click = default, Alt+click = type a value)"
    add_tip(x - r - S(3), y - r * 1.4 - S(10), x + r + S(3), y + r + S(12), HELP_COL, lines, true)
  end
  add_hit(x - r - S(3), y - r - S(3), x + r + S(3), y + r + S(3), { type = "knob", k = k, rclick = k.rclick })
end

-- a push-button: shadow, dark edge, cap lighter at the top; c = the lit colour, nil = off
function ST.keycap(x, y, w, h, c, e, rr)
  x, y, w, h = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
  e, rr = e or math.max(1, math.floor(S(0.6) + 0.5)), rr or S(1.6)
  ST._gset(0, 0, 0, 0.35); ST.rbox(x + e, y + 2 * e, w, h, rr)
  ST._gset(0.110, 0.102, 0.094, 1); ST.rbox(x, y, w, h, rr)
  local r, g, b = 0.262, 0.248, 0.231
  if c then r, g, b = c[1], c[2], c[3] end
  ST.LK.raw_set(r, g, b, 1); gfx.rect(x + e, y + e, w - 2 * e, h - 2 * e, 1)
  ST._gset(1, 1, 1, c and 0.10 or 0.05); gfx.rect(x + e, y + e, w - 2 * e, (h - 2 * e) * 0.45, 1)
  ST._gset(1, 1, 1, c and 0.30 or 0.12); gfx.rect(x + e, y + e, w - 2 * e, 1, 1)
end
-- a row key: always as wide as its cell, the name on the left (or the only word in the middle), values on the right; every row
-- with the same two letter sizes
-- the plug-in rows:
-- PROW units per row, PGAP of them the gap. free = the units the strip's closed modules leave: with every module open five rows
-- have to share the room above the MIX part (14 units each at least).
ST.PROW, ST.PGAP, ST.INSP = 19.5, 2.5, {}
function ST.ins_row(nl, is_folder, free)
  return math.max(14, math.min(ST.PROW, (78 - (is_folder and 26 or 0) + (free or 0)) / math.min(5, nl + 1)))
end
function ST.row_key(u0, v0, w, h, label, info, on, col, click, rclick)
  local x, y, hh = math.floor(X(u0) + 0.5), math.floor(Y(v0) + 0.5), math.floor(S(h) + 0.5)
  local ww = math.floor(X(u0 + w) + 0.5) - x                 -- the whole cell, also in a widened column
  local gl = w >= 60                                         -- a field one chooses from: display glass; small ones stay keys
  if gl then ST.glass(x + 1, y + 1, ww - 2, hh - 2) else ST.keycap(x, y, ww, hh, on and (type(col) == "table" and col or ST.MLIT[col] or ST.ACC) or nil) end
  if show_txt then
    local function put(t, z, bold, room, ax)
      z = math.max(9, math.floor(z * s * FSE() + 0.5))
      gfx.setfont(7, "Arial", z, bold and string.byte("b") or 0)
      local tw, th = gfx.measurestr(t)
      local low = math.max(8, math.floor(z * 0.72))
      while z > low and tw > room do z = z - 1; gfx.setfont(7, "Arial", z, bold and string.byte("b") or 0); tw, th = gfx.measurestr(t) end
      while #t > 1 and tw > room do t = utf8_chop(t); tw = gfx.measurestr(t) end
      gfx.x = math.floor(ax == 0 and x + S(6) or ax == 1 and x + ww - S(6) - tw or x + (ww - tw) / 2) + 0
      gfx.y = math.floor(y + (hh - th) / 2 + 0.5)
      gfx.drawstr(t)
      return tw
    end
    if gl then ST.lset(ST.LCD.on) elseif on then gfx.set(0.094, 0.082, 0.071) else gfx.set(0.80, 0.80, 0.80) end
    no_flip = true
    local tw = put(label, h <= 11.5 and 9.5 or 11, true, ww - S(info == nil and 4 or 12), info == nil and 0.5 or 0)
    if info and info ~= "" then
      if gl then ST.lset(ST.LCD.dim) elseif not on then gfx.set(0.69, 0.66, 0.60) end
      put(info, 8.5, false, ww - S(18) - tw, 1)
    end
    no_flip = false
  end
  add_hit(x, y, x + ww, y + hh, { type = "btn", click = click, rclick = rclick })
end
local function button(u0, v0, w, h, label, on, col, click, rclick)
  local x, y, ww, hh = X(u0), Y(v0), S(w), S(h)
  -- egymás melletti gombok között mindig marad rés (ne folyjanak össze)
  -- a pill a cellánál 20%-kal kisebb (szélesség és magasság is), középre igazítva:
  -- így a szomszédos gombok között mindig jól látható rés marad
  local bw2 = math.max(S(10), math.floor(ww * 0.9 + 0.5))
  local bh2 = math.max(S(7), math.floor(hh * 0.92 + 0.5))
  -- one letter size for all keys: a word that needs more room gets a wider key, up
  -- to its cell, before its letters get smaller
  local fsz = math.max(9, math.floor(9.7 * s * FSE() + 0.5))      -- 9.2 -> 10.6 with look_lib's tenth (1.101.445)
  if show_txt and label ~= "" then
    gfx.setfont(7, "Arial", fsz, string.byte("b"))
    local tw, th = gfx.measurestr(label)
    local bh3 = math.max(bh2, math.floor(S(12) * 0.8 + 0.5))   -- an 11-unit key as the usual 12-unit one
    while fsz > 6 and th > bh3 * 1.2 + 1 do fsz = fsz - 1; gfx.setfont(7, "Arial", fsz, string.byte("b")); tw, th = gfx.measurestr(label) end
    if tw > bw2 - S(4) then bw2 = math.max(bw2, math.min(ww - 1, tw + S(4))) end
  end
  local bx = math.floor(x + (ww - bw2) / 2 + 0.5)
  local by = math.floor(y + (hh - bh2) / 2 + 0.5)
  local c = on and (type(col) == "table" and col or ST.MLIT[col] or ST.ACC) or nil   -- a table = an own colour (TEST: the Analyzer's source colour)
  ST.keycap(bx, by, bw2, bh2, c)
  if show_txt and label ~= "" then
    -- felirat: a pillbe illesztett méret, vízszintesen és függőlegesen pontosan középen
    local maxw, maxh = bw2 - math.max(3, S(1.5)), bh2
    local face = "Arial"
    local sz = fsz
    gfx.setfont(7, face, sz, string.byte("b"))
    local tw, th = gfx.measurestr(label)
    -- narrower letters down to 80 %; a longer name is cut with … (a short key word may still get smaller, never cut)
    local low = #label > 10 and math.max(6, math.floor(fsz * 0.8 + 0.5)) or 6
    while sz > low and tw > maxw do sz = sz - 1; gfx.setfont(7, face, sz, string.byte("b")); tw, th = gfx.measurestr(label) end
    local t = label
    if tw > maxw then
      local c = label
      while #c > 1 and tw > maxw do c = utf8_chop(c); t = c:gsub("[%s–:]+$", "") .. "…"; tw, th = gfx.measurestr(t) end
    end
    if on then gfx.set(0.094, 0.082, 0.071) else gfx.set(0.80, 0.80, 0.80) end
    no_flip = true
    gfx.x = math.floor(bx + (bw2 - tw) / 2 + 0.5)
    gfx.y = math.floor(by + (bh2 - th) / 2 + 0.5)
    gfx.drawstr(t)
    no_flip = false
  end
  -- a kattintható terület pontosan a látható gomb (a résben kattintva nem a szomszéd kapcsol)
  add_hit(bx, by, bx + bw2, by + bh2, { type = "btn", click = click, rclick = rclick })
  local hh2 = label ~= "" and help_for(label)
  if hh2 then add_tip(x, y, x + ww, y + hh, HELP_COL, hh2, true) end
  return
end

-- sidechain gomb: which = "strip" (Strip Comp) vagy "bus" (Group Comp)
local function sc_button(tr, which, u, v, w, h)
  local src = SCL.source(tr, which)
  local x, y = X(u), Y(v)
  local label = "SC"
  if src and show_txt then
    -- aktív: a gombon a forrás sáv neve (rövidítve)
    local _, n = reaper.GetTrackName(src)
    font_small()
    label = n
    while #label > 1 and gfx.measurestr(label) > S(w - 3) do label = utf8_chop(label) end
  end
  button(u, v, w, h, label, src ~= nil, 1, function() SCL.menu(tr, which) end)
  add_tip(x, y, x + S(w), y + S(h), SC_COL, SCL.tip(tr, which))
end

local function header(v0, w, title, r, g, b, click)
  cur_section = title; last_band = ""
  local hm = ST.HDR_MOD; ST.HDR_MOD = nil       -- a strip module (chain order), set by the caller for this header only
  if ST.CARDS_AUTO then ST.auto_card(X(3), Y(v0), X(w - 3), math.floor(S(18) + 0.5)) end
  if not show_txt then return end
  font_small()
  local tw = gfx.measurestr(title)
  local px, py = X(4) + (ST.SCREWED and S(9) or 0), Y(v0 + 9)
  ST.SCREWED = false
  gfx.set(r, g, b, 1); ST.rbox(px, py - S(3.5), S(3), S(7), S(1.5))
  gfx.set(0.82, 0.82, 0.82); no_flip = true; ltext(px + S(6), py, title); no_flip = false
  if not ST.CARDS_ON then gfx.set(1, 1, 1, 0.07); gfx.rect(px + S(10) + tw, py, X(w - 4) - (px + S(10) + tw), math.max(1, S(0.8)), 1) end
  if click then
    if ST.CARDS_ON then gfx.set(0.200, 0.185, 0.165, 0.9) else gfx.set(0.66, 0.68, 0.75, 0.7) end
    local ax = px + S(11) + tw
    gfx.triangle(ax - S(2.5), py - S(1.5), ax + S(2.5), py - S(1.5), ax, py + S(2))
    if hm then
      -- a strip module: its place in the processing chain as a small number; drag the title onto another module = move it
      -- there in the chain
      local pos = ST.mod_pos(hm.tr, hm.name)
      if pos then
        font_small(); if ST.CARDS_ON then gfx.set(0.250, 0.235, 0.210) else gfx.set(0.50, 0.53, 0.60) end
        local nx = ax + S(6)
        gfx.circle(nx + S(3), py, S(3.4), 0, 1)
        no_flip = true; ctext(nx + S(3), py, tostring(pos)); no_flip = false
      end
      local h = { type = "modh", click = click, tr = hm.tr, name = hm.name, title = title,
        rclick = function()
          gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
          if gfx.showmenu("Module order: back to the standard order") == 1 then ST.mod_reset(hm.tr) end
        end }
      local x1 = px + tw + S(22)
      add_hit(px, Y(v0 + 3), x1, Y(v0 + 15), h)
      ST.MODH[#ST.MODH + 1] = { tr = hm.tr, name = hm.name, x0 = px, y0 = Y(v0 + 1), x1 = X(w - 30), y1 = Y(v0 + 17) }
      add_tip(px, Y(v0 + 3), x1, Y(v0 + 15), HELP_COL, { title .. " – place " .. tostring(pos or "?") .. " in the chain",
        "Click = its window.  Drag the title onto another module = move it there in the processing chain.",
        "Right-click = back to the standard order." }, true)
    else
      add_hit(px, Y(v0 + 3), px + tw + S(14), Y(v0 + 15), { type = "btn", click = click })
      add_tip(px, Y(v0 + 3), px + tw + S(14), Y(v0 + 15), HELP_COL, HL.TIPS["HEAD:" .. title] or { title, HL.TIPS["HEAD:"][2] }, true)
    end
  end
  return
end

-- a névtábla jobb-klikk menüje (átnevezés / szín / channel strip)
ST.PLAY = dofile(dir .. "playlist_lib.lua")      -- Pro Tools style playlists (fixed lanes)
-- ---------------------------------------------------------------- strip settings copy / paste
--  Copies exactly what a strip preset holds (filters, gate, comp, EQ, de-esser, tape on / off – not the input, trim,
-- sends, fader or pan) plus the strip's tape machine with its settings. Channel strip → channel strips, bus → buses.
ST.SCLIP = nil
function ST.strip_kind(tr)
  local c = L.find_ctrl(tr); if c >= 0 then return "strip", c end
  local g = G.find_ctrl(tr); if g >= 0 then return "group", g end
end
function ST.strip_copy(tr)
  local kind, fx = ST.strip_kind(tr)
  if not kind then return end
  ST.SCLIP = { kind = kind, v = PR.read(tr, fx, kind), preset = PR.current(tr, kind), tr = tr,
    tape = kind == "strip" and reaper.TrackFX_GetFXGUID(tr, math.max(0, L.find_top(tr, L.TAPE))) or nil,
    has_tape = kind == "strip" and L.find_fx(tr, L.TAPE) >= 0, name = select(2, reaper.GetTrackName(tr)) }
end
function ST.strip_paste_one(tr)
  local c = ST.SCLIP
  local kind, fx = ST.strip_kind(tr)
  if not c or kind ~= c.kind or tr == c.tr then return false end
  for i, v in pairs(c.v) do reaper.TrackFX_SetParam(tr, fx, i - 1, v) end
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. ((PR.KINDS[kind] and PR.KINDS[kind].extkey) or "ConsolePreset"), c.preset or "", true)
  -- the tape machine with its settings (the source's TAPE slot plug-in replaces this strip's)
  if kind == "strip" and c.has_tape and reaper.ValidatePtr(c.tr, "MediaTrack*") then
    local src = L.find_fx(c.tr, L.TAPE)
    if src >= 0 then
      local old = L.find_fx(tr, L.TAPE)
      if old >= 0 then reaper.TrackFX_Delete(tr, old) end
      local n = reaper.TrackFX_GetCount(tr)
      reaper.TrackFX_CopyToTrack(c.tr, src, tr, n, false)
      reaper.TrackFX_SetNamedConfigParm(tr, n, "renamed_name", L.TAPE)
      L.tape_mover(tr, n)
      local t = L.find_fx(tr, L.TAPE)
      if t >= 0 then reaper.TrackFX_Show(tr, t, 2) end
    end
  end
  return true
end
function ST.strip_paste(targets)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local n = 0
  for _, tr in ipairs(targets) do if ST.strip_paste_one(tr) then n = n + 1 end end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: paste strip settings (" .. n .. ")", -1)
  IN.knob_cache = {}
end
function ST.selected_like(kind)
  local t = {}
  for i = 0, reaper.CountSelectedTracks(0) - 1 do
    local tr = reaper.GetSelectedTrack(0, i)
    if ST.strip_kind(tr) == kind then t[#t + 1] = tr end
  end
  return t
end
-- the strip's right-click menu (background of a channel / bus strip); returns false = show the Console menu instead
function ST.strip_menu(tr)
  local kind = ST.strip_kind(tr)
  if not kind then return false end
  local c = ST.SCLIP
  if c and not reaper.ValidatePtr(c.tr, "MediaTrack*") then c.tr = nil end
  local ok = c and c.kind == kind
  local sel = ok and #ST.selected_like(kind) or 0
  local what = kind == "strip" and "strip" or "bus strip"
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu("Copy " .. what .. " settings|" ..
    (ok and "" or "#") .. "Paste " .. what .. " settings" .. (ok and c.name and c.name ~= "" and ("  (from " .. c.name:gsub("[|!#<>&]", "") .. ")") or "") .. "|" ..
    ((ok and sel > 0) and "" or "#") .. "Paste to all selected " .. (kind == "strip" and "channels" or "buses") .. (sel > 0 and ("  (" .. sel .. ")") or "") ..
    "||Console menu…")
  if r == 1 then ST.strip_copy(tr)
  elseif r == 2 then ST.strip_paste({ tr })
  elseif r == 3 then ST.strip_paste(ST.selected_like(kind))
  elseif r == 4 then return false end
  return true
end

-- duplicate a track: "dup" = everything, "dup_set" = settings only (items removed), "dup_items" = content only (every
-- plug-in and send removed, volume / pan neutral – the engine gives it a fresh, empty-sheet Clean Strip). One undo step.
-- curves on REAPER's ReaEQ: Tone Match, FROM A SONG, the headphone correction (1.101.482)
function ST.eqs()
  if not ST._EQS then
    if not L.RU then L.RU = dofile(dir .. "rea_ui_lib.lua").init(L) end
    ST._EQS = dofile(dir .. "eq_set_lib.lua").init(L, L.RU)
    ST._HP = dofile(dir .. "headphone_lib.lua").init(L, L.RU, ST._EQS)
  end
  return ST._EQS, ST._HP
end
function ST.hp_menu()
  local _, HP = ST.eqs()
  local m, fx = HP.find()
  local cur, am = fx >= 0 and HP.model() or 0, HP.amount()
  local l, act = {}, {}
  for i = 1, #HP.LIST do l[i] = (i == 1 and ">Headphone|" or "") .. (i == #HP.LIST and "<" or "") .. (i == cur and "!" or "") .. HP.LIST[i][1]; act[i] = { "m", i } end
  local no = fx >= 0 and "" or "#"
  local AM = { 25, 50, 75, 100 }
  for i, a in ipairs(AM) do l[#l + 1] = (i == 1 and no .. ">Amount|" or "") .. (i == #AM and "<" or "") .. (am == a and "!" or "") .. a .. " %"; act[#act + 1] = { "a", a } end
  l[#l + 1] = no .. "Open the headphone EQ"; act[#act + 1] = { "w" }
  l[#l + 1] = no .. "Take the headphone EQ out"; act[#act + 1] = { "x" }
  l[#l + 1] = "|Show the monitoring FX chain"; act[#act + 1] = { "c" }
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local a = act[gfx.showmenu(table.concat(l, "|"))]
  if not a then return end
  if a[1] == "m" or a[1] == "a" then
    local ok
    if a[1] == "m" then ok = HP.set(a[2], am) else ok = HP.set_amount(a[2]) end
    if ok and a[1] == "m" then local mt, f = HP.find(); if f >= 0 then reaper.TrackFX_SetEnabled(mt, f, true) end end
    if not ok then reaper.MB("The headphone EQ could not be set: REAPER's ReaEQ did not take the bands.", "Console", 0) end
  elseif a[1] == "w" then L.toggle_window(m, fx)
  elseif a[1] == "x" then reaper.TrackFX_Delete(m, fx)
  else local c = ST.MFX.cmd("View: Show monitoring FX chain"); if c then reaper.Main_OnCommand(c, 0) end end
end
function ST.dup_track(tr, mode)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  reaper.SetOnlyTrackSelected(tr)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)   -- a Console-ból: nem a TCP-zár
  reaper.Main_OnCommand(40062, 0)            -- Track: Duplicate tracks
  local idx = reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")     -- 1-based: the copy is the next track
  local t = reaper.GetTrack(0, idx)
  if t and mode == "dup_set" then
    for i = reaper.CountTrackMediaItems(t) - 1, 0, -1 do reaper.DeleteTrackMediaItem(t, reaper.GetTrackMediaItem(t, i)) end
  elseif t and mode == "dup_items" then
    while reaper.TrackFX_GetCount(t) > 0 do reaper.TrackFX_Delete(t, 0) end
    for i = reaper.GetTrackNumSends(t, 0) - 1, 0, -1 do reaper.RemoveTrackSend(t, 0, i) end
    reaper.SetMediaTrackInfo_Value(t, "D_VOL", 1); reaper.SetMediaTrackInfo_Value(t, "D_PAN", 0)
    for _, k in ipairs({ "P_EXT:ConsolePreset", "P_EXT:ConsolePower", "P_EXT:ConsoleStrip" }) do
      reaper.GetSetMediaTrackInfo_String(t, k, "", true)
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(mode == "dup" and "Duplicate track" or (mode == "dup_set" and "Duplicate track – settings only" or "Duplicate track – content only"), -1)
end

-- measuring points: up to four channels A–D are measured by the Distortion
-- Analyzer at the end of the master. "Test tone" = IYLAV – Test Tone first in the channel (replaces its input) +
-- IYLAV – Probe last in it; "Probe only" = the channel's own signal. Both carry the slot (A–D) in parameter 0; the
-- engine keeps the generator first and the probe last and tells the analyzer the tracks' names.
ST.SLOTS = { "A", "B", "C", "D" }
-- the Analyzer's source colours (Flow_Analyzer.jsfx src_col 1..4: A blue, B orange, C green, D magenta) – the TEST key is lit in them
ST.SRC_COL = { { 0.561, 0.690, 0.800 }, { 0.930, 0.500, 0.310 }, { 0.408, 0.745, 0.361 }, { 0.776, 0.530, 0.720 } }
function ST.meas_slot(tr)                        -- this track's slot (0–3) or nil
  local p = L.find_top(tr, "Probe")
  if p < 0 then return nil end
  return math.floor(reaper.TrackFX_GetParam(tr, p, 0) + 0.5)
end
function ST.measure(tr, kind, follow)
  reaper.Undo_BeginBlock()
  local g, p = L.find_top(tr, "Test Tone"), L.find_top(tr, "Probe")
  local slot = ST.meas_slot(tr)
  if kind == "off" then
    if p >= 0 then reaper.TrackFX_Delete(tr, p) end
    g = L.find_top(tr, "Test Tone"); if g >= 0 then reaper.TrackFX_Delete(tr, g) end
    reaper.Undo_EndBlock("Console: measuring point off", -1)
    return
  end
  if not slot then                               -- a free slot A–D
    local used = {}
    for i = 0, reaper.CountTracks(0) - 1 do
      local s2 = ST.meas_slot(reaper.GetTrack(0, i)); if s2 then used[s2] = true end
    end
    for k = 0, 3 do if not used[k] then slot = k; break end end
    if not slot then
      reaper.Undo_EndBlock("Console: measure", -1)
      reaper.MB("Four channels (A–D) are measured already. Switch one off first (its track name > Measure > Off).", "IYLAV", 0)
      return
    end
    p = reaper.TrackFX_AddByName(tr, "JS:Flow_Probe.jsfx", false, -1)
    if p < 0 then
      reaper.Undo_EndBlock("Console: measure", -1)
      reaper.MB("IYLAV – Probe cannot be loaded yet. Just installed? Restart REAPER once.", "IYLAV", 0)
      return
    end
    reaper.TrackFX_SetNamedConfigParm(tr, p, "renamed_name", "Probe"); reaper.TrackFX_Show(tr, p, 2)
    reaper.TrackFX_SetParam(tr, p, 0, slot)
  end
  g = L.find_top(tr, "Test Tone")
  if kind == "tone" and g < 0 then
    g = reaper.TrackFX_AddByName(tr, "JS:Flow_TestTone.jsfx", false, -1000)
    if g >= 0 then
      reaper.TrackFX_SetNamedConfigParm(tr, g, "renamed_name", "Test Tone"); reaper.TrackFX_Show(tr, g, 2)
      reaper.TrackFX_SetParam(tr, g, 0, slot)
    else
      reaper.MB("IYLAV – Test Tone cannot be loaded yet. Just installed? Restart REAPER once.", "IYLAV", 0)
    end
  end
  if kind == "probe" then
    local pp = L.find_top(tr, "Probe")
    -- the probe follows another channel's test tone (outboard via the soundcard), or its own (0)
    if pp >= 0 then reaper.TrackFX_SetParam(tr, pp, 1, follow and (follow + 1) or 0) end
  end
  if kind == "probe" and g >= 0 then
    reaper.TrackFX_Delete(tr, g)
  end
  local mt = reaper.GetMasterTrack(0)
  M.show(mt, "thd", true)                        -- the analyzer at the end of the master, window open …
  local af = L.find_fx(mt, M.FX.thd)             -- … on the DISTORTION tab (LOUDNESS / SPECTRUM / STEREO keep generators silent)
  if af >= 0 and kind == "tone" then
    for p = 0, reaper.TrackFX_GetNumParams(mt, af) - 1 do
      local _, n = reaper.TrackFX_GetParamName(mt, af, p, "")
      if n == "Tab" and reaper.TrackFX_GetParam(mt, af, p) < 2.5 then reaper.TrackFX_SetParam(mt, af, p, 3) end
    end
  end
  reaper.Undo_EndBlock("Console: measure this channel (" .. ST.SLOTS[slot + 1] .. ")", -1)
end

function ST.name_menu(tr)
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local has_cs = L.find_ctrl(tr) >= 0
  local items = { "Rename track…", "Track colour…", "Remove track colour" }
  local acts = { "rename", "colour", "nocolour" }
  items[#items + 1] = ""
  items[#items + 1] = "Input (audio / MIDI)…"; acts[#acts + 1] = "input"
  do
    local cnt = ST.PLAY.count(tr)
    items[#items + 1] = "Playlists" .. (cnt > 1 and ("  (" .. cnt .. ", playing: " .. ST.PLAY.name(tr, ST.PLAY.current(tr)):gsub("[|!#<>&]", "") .. ")") or "") .. "…"
    acts[#acts + 1] = "playlists"
  end
  if reaper.GetExtState("Console", "phase_cmd") ~= "" then
    items[#items + 1] = "Phase align the other selected tracks to this one…"; acts[#acts + 1] = "phase"
  end
  do
    local sl = ST.meas_slot(tr)
    local tone = L.find_top(tr, "Test Tone") >= 0
    items[#items + 1] = ">Measure (Analyzer on the master)" .. (sl and ("  – " .. ST.SLOTS[sl + 1]) or "")
    items[#items + 1] = ((sl and tone) and "!" or "") .. "Test tone through this channel"; acts[#acts + 1] = "m_tone"
    items[#items + 1] = ((sl and not tone) and "!" or "") .. "This channel's own signal (probe only)"; acts[#acts + 1] = "m_probe"
    -- outboard / soundcard input: this track's probe is measured against the test tone
    -- of another channel (A–D) – that channel's output goes to the gear, this track records its return
    for k = 0, 3 do
      local gt
      for j = 0, reaper.CountTracks(0) - 1 do
        local t2 = reaper.GetTrack(0, j)
        if t2 ~= tr and L.find_top(t2, "Test Tone") >= 0 and ST.meas_slot(t2) == k then gt = t2 end
      end
      if gt then
        local _, gn = reaper.GetSetMediaTrackInfo_String(gt, "P_NAME", "", false)
        items[#items + 1] = "Soundcard input – against the test tone of " .. ST.SLOTS[k + 1] .. (gn ~= "" and (" (" .. gn:gsub("[|!#<>&]", "") .. ")") or "")
        acts[#acts + 1] = "m_in" .. k
      end
    end
    items[#items + 1] = "<" .. (sl and "" or "#") .. "Off on this channel"; acts[#acts + 1] = "m_off"
  end
  if reaper.GetExtState("Console", "rider_cmd") ~= "" then
    items[#items + 1] = "Vocal Auto-Level (level this vocal against the music)…"; acts[#acts + 1] = "rider"
  end
  if has_cs or G.find_ctrl(tr) >= 0 then
    items[#items + 1] = ""
    items[#items + 1] = "Copy / paste strip settings…"; acts[#acts + 1] = "stripclip"
  end
  items[#items + 1] = ""
  -- duplicate: with / without settings × with / without content. Four cases, three
  -- choices – "neither" is just a new track (+ TRACK), so it is not offered here.
  items[#items + 1] = ">Duplicate track"
  items[#items + 1] = "Everything – settings and content"; acts[#acts + 1] = "dup"
  items[#items + 1] = "Settings only – empty track (same strip, plug-ins, sends)"; acts[#acts + 1] = "dup_set"
  items[#items + 1] = "<Content only – the items on a clean strip"; acts[#acts + 1] = "dup_items"
  items[#items + 1] = "Delete track"; acts[#acts + 1] = "delete"
  local r = gfx.showmenu(table.concat(items, "|"))
  local a = acts[r]
  if a == "m_tone" then ST.measure(tr, "tone")
  elseif a == "m_probe" then ST.measure(tr, "probe")
  elseif a == "m_off" then ST.measure(tr, "off")
  elseif a and a:match("^m_in%d$") then ST.measure(tr, "probe", tonumber(a:sub(5)))
  elseif a == "stripclip" then ST.strip_menu(tr)
  elseif a == "playlists" then gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y; ST.PLAY.menu(tr)
  elseif a == "rider" then
    if not reaper.IsTrackSelected(tr) then reaper.SetOnlyTrackSelected(tr) end
    local id = reaper.NamedCommandLookup("_" .. reaper.GetExtState("Console", "rider_cmd"))
    if id ~= 0 then reaper.Main_OnCommand(id, 0) end
  elseif a == "phase" then
    reaper.SetExtState("Console", "phase_ref", reaper.GetTrackGUID(tr), false)
    if not reaper.IsTrackSelected(tr) then reaper.SetTrackSelected(tr, true) end
    local id = reaper.NamedCommandLookup("_" .. reaper.GetExtState("Console", "phase_cmd"))
    if id ~= 0 then reaper.Main_OnCommand(id, 0) end
  elseif a == "rename" then ST.rename(tr)
  elseif a == "colour" then
    local cur = reaper.GetTrackColor(tr)
    local ok, c = reaper.GR_SelectColor(cur ~= 0 and (cur & 0xFFFFFF) or 0)
    if ok ~= 0 and c then
      reaper.Undo_BeginBlock(); reaper.SetTrackColor(tr, c); reaper.Undo_EndBlock("Console: track colour", -1)
    end
  elseif a == "nocolour" then
    reaper.Undo_BeginBlock(); reaper.SetMediaTrackInfo_Value(tr, "I_CUSTOMCOLOR", 0)
    reaper.Undo_EndBlock("Console: remove track colour", -1)
  elseif a == "input" then TK.input_menu(tr)
  elseif a == "dup" or a == "dup_set" or a == "dup_items" then
    ST.dup_track(tr, a)
  elseif a == "delete" then dofile(dir .. "track_delete_lib.lua").delete(tr)
  end
end

-- positions stretch with the column (FLOW_HX), widths do not: a key placed by its left edge drifts away from its neighbours in a
-- widened column. So keys that belong in one line are placed from one common right edge: IN keys, name plate lamp, AUTO, TAPE, TEST, ▼.
function ST.sw_right(w) return X(w) - S(ST.SW_PAD or 10) end
function ST.col_u(w) return 160 - ((ST.SW_PAD or 10) + w) / FLOW_HX end       -- the u of a w wide key that ends on that line
local function name_plate(w, txt, tr, click, cat, ccol)
  -- header with a category tab: a tab in the track's colour with its
  -- category (GUITAR, DRUMS, AUX BUS …), under it the number and name; selected = name in blue with a blue line
  if cat then
    local col = tr and reaper.GetTrackColor(tr) or 0
    local cr0, cg0, cb0 = 0.45, 0.48, 0.55
    if ccol then cr0, cg0, cb0 = ccol[1], ccol[2], ccol[3]
    elseif col ~= 0 then local r, g, b = reaper.ColorFromNative(col); cr0, cg0, cb0 = r / 255, g / 255, b / 255 end
    local sel = tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") and reaper.IsTrackSelected(tr)
    local act = tr and tr == reaper.GetLastTouchedTrack()
    local x0, ww = X(3), X(w - 3) - X(3)
    -- a painted metal plate with the number and name on it, the category small at the right (1.101.443, as the pedals of
    -- the Amp Suite); the paint is the track's colour, a little muted; selected = an ivory edge
    local ty, th = Y(1), math.floor(Y(22.5) - Y(1) + 0.5)
    -- a paint, not a light: a very strong colour is toned down, a muted one stays as it is
    local gy = (cr0 + cg0 + cb0) / 3
    local sat = math.min(1, 0.40 / math.max(0.01, math.max(cr0, cg0, cb0) - math.min(cr0, cg0, cb0)))
    local function mute(c) return math.min(0.62, (gy + (c - gy) * sat) * 0.90) end
    local pr, pg, pb = mute(cr0), mute(cg0), mute(cb0)
    local e = math.max(1, math.floor(S(0.7) + 0.5))
    for i = 3, 1, -1 do ST._gset(0, 0, 0, 0.15); gfx.rect(x0 - 1, ty + i * e * 0.8, ww + 2, th, 1) end
    if sel then ST._gset(ST.ACC[1], ST.ACC[2], ST.ACC[3], 1); gfx.rect(x0 - e, ty - e, ww + 2 * e, th + 2 * e, 1) end
    ST.LK.raw_grad(x0, ty, ww, th, pr * 1.18, pg * 1.18, pb * 1.18, 1, 0, 0, 0, 0, -pr * 0.42 / th, -pg * 0.42 / th, -pb * 0.42 / th, 0)
    ST._gset(1, 1, 1, 0.28); gfx.rect(x0, ty, ww, e, 1); ST._gset(0, 0, 0, 0.35); gfx.rect(x0, ty + th - e, ww, e, 1)
    local ny = ty + th / 2 - S(4)
    if show_txt then
      ST.KEEP, no_flip = true, true
      local ct = cat:upper()
      local fsz = math.max(9, math.floor(11.5 * s * FSE() + 0.5))
      gfx.setfont(2, "Arial", math.max(8, math.floor(8.6 * s * FSE() + 0.5)))
      local cw, room = gfx.measurestr(ct), ww - S(14) - (act and S(11.5) or 0)
      -- a name suggestion or the playlist key sits at the right end of the plate: the name keeps clear of it
      if tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") then
        local _, sg = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowNameSuggest", "", false)
        if sg and sg ~= "" then room, cw = ww * 0.44, ww
        elseif reaper.GetMediaTrackInfo_Value(tr, "I_FREEMODE") == 2 and reaper.GetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES") >= 2 then room, cw = ww - S(54), ww end
      end
      gfx.setfont(2, "Arial", fsz, string.byte("b"))
      local t = txt == "" and ct or txt
      local two = txt ~= "" and gfx.measurestr(t) + cw + S(6) <= room
      while fsz > 9 and gfx.measurestr(t) > room do fsz = fsz - 1; gfx.setfont(2, "Arial", fsz, string.byte("b")) end
      while #t > 1 and gfx.measurestr(t) > room do t = utf8_chop(t) end
      ST._gset(0, 0, 0, 0.45); gfx.x, gfx.y = X(3) + S(6), ty + (th - gfx.texth) / 2 + e; gfx.drawstr(t)
      ST._gset(0.95, 0.925, 0.86, 1); gfx.x, gfx.y = X(3) + S(6), ty + (th - gfx.texth) / 2; gfx.drawstr(t)
      if two then
        gfx.setfont(2, "Arial", math.max(8, math.floor(8.6 * s * FSE() + 0.5)))
        ST._gset(0.95, 0.925, 0.86, 0.75); gfx.x, gfx.y = x0 + ww - S(6) - (act and S(11.5) or 0) - cw, ty + (th - gfx.texth) / 2; gfx.drawstr(ct)
      end
      ST.KEEP, no_flip = false, false
    end
    if act then ST._gset(0, 0, 0, 0.6); local lx = ST.sw_right(w) - S(2.9); gfx.circle(lx, ny + S(4), S(2.9), 1, 1); ST._gset(0.95, 0.42, 0.33, 1); gfx.circle(lx, ny + S(4), S(2.1), 1, 1) end
    if click then
      local h = { type = "btn", click = click }
      if tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") and tr ~= reaper.GetMasterTrack(0) then
        -- a folder: double-click hides / shows its tracks here, as in the track view; renaming: right-click
        local fold = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") == 1
        h.dbl = function() if fold then local g = reaper.GetTrackGUID(tr); folded[g] = not folded[g] else ST.rename(tr) end end
        h.rclick = function() ST.name_menu(tr) end
        add_tip(X(3), Y(1), X(w - 3), Y(21), HELP_COL, fold and
          { "FOLDER", "Click = select the track.  Double-click = close / open the folder (only in the Console).", "Right-click = rename, colour, input, playlists…" }
          or { "TRACK NAME", "Click = select the track.  Double-click = rename.", "Right-click = rename, colour, input, playlists…" }, true)
      end
      add_hit(X(3), Y(1), X(w - 3), Y(21), h)
    end
    return
  end
  local col = tr and reaper.GetTrackColor(tr) or 0
  local cr0, cg0, cb0 = 0.45, 0.48, 0.55
  if col ~= 0 then local r, g, b = reaper.ColorFromNative(col); cr0, cg0, cb0 = r / 255, g / 255, b / 255 end
  local sel = tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") and reaper.IsTrackSelected(tr)
  local act = tr and tr == reaper.GetLastTouchedTrack()
  local x0, y0, ww, hh = X(4), Y(3), S(w - 8), S(15)
  if sel then gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3]); ST.rbox(x0 - S(1.2), y0 - S(1.2), ww + S(2.4), hh + S(2.4), (hh + S(2.4)) / 2) end
  gfx.set(0.16, 0.17, 0.20); ST.rbox(x0, y0, ww, hh, hh / 2)
  gfx.set(cr0, cg0, cb0, 0.30); ST.rbox(x0, y0, ww, hh, hh / 2)
  gfx.set(cr0, cg0, cb0); gfx.circle(x0 + hh / 2 + S(1), y0 + hh / 2, S(3), 1, 1)
  if act then gfx.set(0.886, 0.376, 0.290); gfx.circle(x0 + ww - hh / 2 - S(1), y0 + hh / 2, S(2.4), 1, 1) end
  if show_txt then
    font_small(); gfx.set(0.96, 0.96, 0.98)
    no_flip = true; ctext_fit(X(w / 2) + S(2), y0 + hh / 2, txt, S(w - 30)); no_flip = false
    gfx.set(0.96, 0.96, 0.98)
  end
  if click then
    local h = { type = "btn", click = click }
    if tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") and tr ~= reaper.GetMasterTrack(0) then
      h.dbl = function() ST.rename(tr) end
      h.rclick = function() ST.name_menu(tr) end
      add_tip(X(4), Y(3), X(w - 4), Y(17), HELP_COL,
        { "TRACK NAME", "Click = select the track.  Double-click = rename.", "Right-click = rename, colour, input, playlists…" }, true)
    end
    add_hit(X(4), Y(3), X(w - 4), Y(17), h)
  end
  return
end
-- suggested name from the audio (name_lib.lua, filled by the Console Engine): a chip over the name plate,
-- click the name = accept (rename; the name rules then give colour and preset), ✕ = dismiss. Never renames by itself.
function ST.name_chip(w, tr)
  if not (tr and reaper.ValidatePtr2(0, tr, "MediaTrack*")) then return end
  local _, sg = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowNameSuggest", "", false)
  if not sg or sg == "" then return end
  ST.NL = ST.NL or dofile(dir .. "name_lib.lua")
  local name, sure = sg:match("^(.-)\t(%d)$"); name = ST.NL.plain and ST.NL.plain(name or sg) or (name or sg)
  local x0, y0, ww, hh = X(4), Y(3), S(w - 8), S(15)
  -- modern: the chip takes the category tab's row only, so the channel name under it stays readable
  -- (his 17:10 screenshot: "✓ Acoustic Guitar" covered "01 Mono 1")
  do local pw = X(w - 3) - X(3); x0, ww, y0, hh = X(3) + pw * 0.47, pw * 0.51, Y(5.5), S(12.5) end   -- the right part of the name plate (1.101.443)
  gfx.set(0.250, 0.350, 0.240); ST.rbox(x0, y0, ww, hh, hh / 2)
  gfx.set(0.561, 0.769, 0.529); ST.rbox(x0 + S(0.8), y0 + S(0.8), ww - S(1.6), hh - S(1.6), hh / 2)
  font_small(); gfx.set(0.070, 0.100, 0.070)
  local t = "✓ " .. name .. (sure == "1" and "" or "?")
  while #t > 2 and gfx.measurestr(t) > ww - S(18) do t = utf8_chop(t) end
  no_flip = true; ctext(x0 + (ww - S(12)) / 2, y0 + hh / 2, t)
  ctext(x0 + ww - S(8), y0 + hh / 2, "✕"); no_flip = false
  add_tip(x0, y0, x0 + ww, y0 + hh, HELP_COL,
    { "SUGGESTED NAME", "IYLAV listened to this track and thinks it is: " .. name .. (sure == "1" and "." or " (not sure)."),
      "Click = accept (rename – colour and channel preset follow the name).  ✕ = dismiss." }, true)
  add_hit(x0, y0, x0 + ww - S(14), y0 + hh, { type = "btn", click = function() ST.NL.accept(tr) end })
  add_hit(x0 + ww - S(14), y0, x0 + ww, y0 + hh, { type = "btn", click = function() ST.NL.dismiss(tr) end })
end
-- playlists on the strip: "◂ 2/4 ▸" at the right end of the name plate when the track has 2+ playlists
-- (click the left / right half = previous / next playlist; the tooltip names it, with its rating)
function ST.pl_chip(w, tr)
  if not (tr and reaper.ValidatePtr2(0, tr, "MediaTrack*")) then return end
  if reaper.GetMediaTrackInfo_Value(tr, "I_FREEMODE") ~= 2 then return end
  local n = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_NUMFIXEDLANES") + 0.5)
  if n < 2 then return end
  local _, sg = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowNameSuggest", "", false)
  if sg and sg ~= "" then return end                      -- the name suggestion has this place until it is answered
  ST.PLAY = ST.PLAY or dofile(dir .. "playlist_lib.lua")
  local cur = ST.PLAY.current(tr)
  local ww, hh = S(36), S(13)
  local x0, y0 = X(w - 4) - ww, Y(6)
  hh = S(11.5); x0 = X(w - 3) - ww - S(14.5)
  gfx.set(0.12, 0.12, 0.14); ST.rbox(x0, y0, ww, hh, hh / 2)
  gfx.set(1.0, 0.68, 0.18); ST.rbox(x0 + S(0.7), y0 + S(0.7), ww - S(1.4), hh - S(1.4), hh / 2)
  font_small(); gfx.set(0.06, 0.06, 0.07)
  no_flip = true; ctext(x0 + ww / 2, y0 + hh / 2, "◂" .. (cur + 1) .. "/" .. n .. "▸"); no_flip = false
  add_tip(x0, y0, x0 + ww, y0 + hh, HELP_COL,
    { "PLAYLIST " .. (cur + 1) .. " / " .. n, ST.PLAY.name(tr, cur),
      "Click left half = previous playlist, right half = next. Track name right-click > Playlists for the rest." }, true)
  add_hit(x0, y0, x0 + ww / 2, y0 + hh, { type = "btn", click = function() ST.PLAY.step(tr, -1) end })
  add_hit(x0 + ww / 2, y0, x0 + ww, y0 + hh, { type = "btn", click = function() ST.PLAY.step(tr, 1) end })
end
-- sáv átnevezése a Consoleból (a TCP-ben is ugyanez a név lesz)
ST.rename = function(tr)
  if not (tr and reaper.ValidatePtr2(0, tr, "MediaTrack*")) then return end
  local _, cur = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
  local ok, txt = reaper.GetUserInputs("Rename track", 1, "Track name:,extrawidth=160", cur or "")
  if not ok then return end
  reaper.Undo_BeginBlock()
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", txt, true)
  reaper.Undo_EndBlock("Console: rename track", -1)
end

-- sáv kijelölése a Console-ból (a TCP is követi): kattintás = csak ez, Cmd/Ctrl + kattintás = hozzáadás / elvétel
select_track = function(tr)
  if not tr or not reaper.ValidatePtr2(0, tr, "MediaTrack*") then return end
  local cap = gfx.mouse_cap
  if (cap & 4) == 4 or (cap & 32) == 32 then
    reaper.SetTrackSelected(tr, not reaper.IsTrackSelected(tr))
  else
    reaper.SetOnlyTrackSelected(tr)
  end
  if reaper.SetMixerScroll then reaper.SetMixerScroll(tr) end
  reaper.Main_OnCommand(40913, 0)        -- Track: vertical scroll selected tracks into view (TCP)
  -- utoljára érintett sáv beállítása (a REAPER is ezt tekinti aktívnak)
  if reaper.CSurf_OnTrackSelection then reaper.CSurf_OnTrackSelection(tr) end
  console_sel_t = reaper.time_precise()
end

-- ======================================================================= mixer-rész (pan, M/S, fader, mérő)
local peaks = {}
local function db2lin(d) return d <= -150 and 0 or 10 ^ (d / 20) end
local function lin2db(l) return l <= 0.0000001 and -150 or 20 * math.log(l, 10) end

-- mérő: sima (nem LED-létrás) sávok, zöld -> sárga -> piros színátmenettel, csúcstartó vonallal
-- és a csúcsérték számmal a tetején (piros, ha 0 dBFS fölé ment; kattintásra törlődik)
local function meter(tr, x0, y0, w, h)
  local g = reaper.GetTrackGUID(tr)
  local now = reaper.time_precise()
  local pk = peaks[g] or { 0, 0, hold = { -150, -150 }, ht = { 0, 0 }, max = -150 }
  local R = RET()
  local lab_h = math.max(S(11), 10 * R)
  local my0 = y0 + lab_h                       -- a sávok teteje (fölötte a csúcsérték)
  local mh = h - lab_h
  gfx.set(0.065, 0.07, 0.085); ST.rbox(x0 - S(1.5), y0 - S(1.5), w + S(3), h + S(3), S(3))
  gfx.set(1, 1, 1, 0.04); rect(x0, my0, w, mh)
  local function pos(db) return math.max(0, math.min(1, (db + 60) / 66)) end     -- -60 .. +6 dB
  local gap = math.max(1, math.floor(S(1.5)))
  local bw = (w - gap * 3) / 2
  for ch = 0, 1 do
    local p = reaper.Track_GetPeakInfo(tr, ch)
    pk[ch + 1] = math.max(p, (pk[ch + 1] or 0) * 0.86)
    local db = lin2db(pk[ch + 1])
    local pdb = lin2db(p)
    if pdb > pk.hold[ch + 1] or now - pk.ht[ch + 1] > 1.8 then pk.hold[ch + 1], pk.ht[ch + 1] = pdb, now end
    if pdb > pk.max then pk.max = pdb end
    local bx = x0 + gap + ch * (bw + gap)
    local t = pos(db)
    do
      -- LED ladder: two pictures per size (dark and lit), the lit one is shown from the bottom up to the level
      local e0, e1 = ST.LK.leds(bw, mh, false), ST.LK.leds(bw, mh, true)
      if e0 and e1 then
        gfx.a, gfx.mode = 1, 0
        local top = my0 + mh - e0.h
        gfx.blit(e0.id, 1, 0, 0, 0, e0.w, e0.h, bx, top, e0.w, e0.h)
        local seg = e1.h / math.max(12, math.min(44, math.floor(e1.h / 7)))
        local lh = math.floor(math.floor(e1.h * t / seg + 0.5) * seg)
        if lh > 0 then gfx.blit(e1.id, 1, 0, 0, e1.h - lh, e1.w, lh, bx, top + e1.h - lh, e1.w, lh) end
        t = 0
      end
    end
    if t > 0 then
      local yb = my0 + mh
      local function band(t0, t1, c0, c1)
        local a0, a1 = math.max(t0, 0), math.min(t1, t)
        if a1 <= a0 then return end
        local ya, yb2 = yb - mh * a1, yb - mh * a0
        local hh = yb2 - ya
        -- függőleges színátmenet a sáv két színe között
        local k = (a1 - a0) / math.max(0.0001, t1 - t0)
        local cr = c0[1] + (c1[1] - c0[1]) * k
        local cg = c0[2] + (c1[2] - c0[2]) * k
        local cb = c0[3] + (c1[3] - c0[3]) * k
        gfx.gradrect(bx, ya, bw, hh, cr, cg, cb, 1, 0, 0, 0, 0,
          (c0[1] - cr) / math.max(1, hh), (c0[2] - cg) / math.max(1, hh), (c0[3] - cb) / math.max(1, hh), 0)
      end
      -- green → yellow → red, as on the target picture
      band(0, pos(-18), { 0.13, 0.62, 0.32 }, { 0.26, 0.82, 0.42 })
      band(pos(-18), pos(-6), { 0.26, 0.82, 0.42 }, { 0.98, 0.82, 0.25 })
      band(pos(-6), 1, { 1.00, 0.62, 0.22 }, { 1.00, 0.27, 0.22 })
    end
    local hd = pk.hold[ch + 1]
    if hd > -60 then
      local hy = my0 + mh * (1 - pos(hd))
      if hd > -0.05 then rgb(1, 0.25, 0.2) else rgb(0.95, 0.95, 0.93) end
      rect(bx, hy, bw, math.max(1, S(1.2)))
    end
  end
  -- 0 dB és -18 dB jelölés
  rgb(1, 1, 1, 0.22)
  local y0db, y18 = my0 + mh * (1 - pos(0)), my0 + mh * (1 - pos(-18))
  gfx.line(x0, y0db, x0 + w - 1, y0db, 1)
  rgb(1, 1, 1, 0.10); gfx.line(x0, y18, x0 + w - 1, y18, 1)
  -- csúcsérték felül (számmal)
  if show_txt then
    font_small()
    local m = pk.max
    local t = m <= -60 and "–" or (m >= 0 and string.format("+%.1f", m) or string.format("%.1f", m))
    ST.glass(x0 - S(1.5), y0 - S(1.5), w + S(3), lab_h + S(1))
    ST.lset(m > -6 and ST.LCD.hot or ST.LCD.on)
    no_flip = true; ctext_fit(x0 + w / 2, y0 + lab_h / 2 - S(0.5), t, w + S(1)); no_flip = false
  end
  add_hit(x0, y0, x0 + w, y0 + lab_h, { type = "btn", click = function() pk.max = -150 end })
  add_tip(x0, y0, x0 + w, y0 + h, { 0.408, 0.745, 0.361 },
    { "PEAK METER", string.format("Highest peak: %s dBFS (click the number to reset).", pk.max <= -60 and "–" or string.format("%.1f", pk.max)),
      "Green up to -18 dBFS, yellow to -6, red above. White line = peak hold.",
      "Aim for peaks around -10 to -6 dBFS on tracks; never 0 dBFS." }, true)
  peaks[g] = pk
end

local function fader(tr, u_slot, u_meter, v0, v1, xmax)
  local vol = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
  local db = lin2db(vol)
  local pos = reaper.DB2SLIDER(db) / 1000
  if drag and drag.kind == "fader" and drag.moved and drag.h.tr == tr then pos = math.max(0, math.min(1, drag.pos)) end   -- exactly under the hand
  local x, sy0, sy1 = X(u_slot), Y(v0), Y(v1)
  -- the way of the cap is shorter than the slot: the tall cap (1.101.449) stays clear of the keys above and of the value below
  local y0, y1 = sy0 + S(13), sy1 - S(17)
  -- skála
  if show_txt then
    font_small()
    for _, d in ipairs({ 12, 6, 0, -6, -12, -24, -40 }) do
      local yy = y1 - (y1 - y0) * (reaper.DB2SLIDER(d) / 1000)
      rgb(0.12, 0.12, 0.13, 0.7); line(x - S(14), yy, x - S(9), yy)
      -- the numbers end in one line right beside their marks (a stretched position had drifted away from them)
      local t = (d > 0 and "+" or "") .. d
      rgb(0.20, 0.20, 0.22); ltext(x - S(17) - gfx.measurestr(t), yy, t)
    end
  end
  local yc0 = y1 - (y1 - y0) * pos
  do
    -- bolder fader: wider groove, a bigger cap with grip lines, a larger touch area (below)
    -- the target picture's fader:
    -- a thin dark groove without a coloured fill, a light-grey cap with a dark centre line
    -- (2026-12-26: the slot with a metal rim and the ivory cap of the hardware look)
    ST._gset(0.43, 0.42, 0.39, 0.8); gfx.rect(x - S(2.2) - 1, sy0 - S(3) - 1, S(4.4) + 2, sy1 - sy0 + S(6) + 2, 1)
    ST._gset(0.063, 0.059, 0.055, 1); gfx.rect(x - S(2.2), sy0 - S(3), S(4.4), sy1 - sy0 + S(6), 1)
    local cap = ST.LK.part("hw_fader", S(37))
    if cap then ST.LK.blit(cap, x, yc0)
    else ST._gset(0.84, 0.81, 0.75, 1); ST.rbox(x - S(6.5), yc0 - S(10), S(13), S(20), S(2)); ST._gset(0.1, 0.09, 0.08, 1); gfx.rect(x - S(5), yc0 - S(0.8), S(10), math.max(2, S(1.6)), 1) end
  end
  meter(tr, math.min(X(u_meter), xmax or X(u_meter)), sy0, S(16), sy1 - sy0)
  if show_txt then
    font_small(); rgb(0.10, 0.10, 0.11)
    ctext(x, Y(v1 + 10), db <= -149 and "-inf" or string.format("%+.1f", db))
  end
  local hw = S(20)   -- touch-friendly grab area for the bigger modern cap
  add_hit(x - hw, sy0 - S(8), x + hw, sy1 + S(8), { type = "fader", tr = tr, y0 = y0, y1 = y1 })
  add_tip(x - hw, sy0 - S(8), x + hw, sy1 + S(8), HELP_COL,
    { "FADER", "Channel level in the mix. Best resolution around 0 dB –",
      "if it ends up far below or above, fix the gain with TRIM / AUTO instead.",
      "Drag, Shift = fine, double-click / right-click = 0 dB, Alt+click = type a value, wheel / two fingers = level." }, true)
end

local GOOD, WARN, BAD, OFFC = { 0.408, 0.745, 0.361 }, { 0.863, 0.722, 0.396 }, { 0.886, 0.376, 0.290 }, { 0.45, 0.45, 0.47 }

-- bemenet / fader állapot (a Clean Strip panel mérése alapján, gmem)
local function input_state(tr, fx)
  local slot = math.floor((reaper.TrackFX_GetParam(tr, fx, L.INSLOT - 1)) + 0.5)
  if slot <= 0 then return nil end
  local gb = 20000 + slot * 200
  local rms, pk, sig = reaper.gmem_read(gb + 190), reaper.gmem_read(gb + 191), reaper.gmem_read(gb + 194)
  local vol = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
  local fd = vol > 0.0000001 and 20 * math.log(vol, 10) or -150
  local op = math.max(reaper.Track_GetPeakInfo(tr, 0), reaper.Track_GetPeakInfo(tr, 1))
  op = op > 0.0000001 and 20 * math.log(op, 10) or -150
  local learn = reaper.gmem_read(gb + 193)
  local st
  if sig < 0.5 then st = "none"
  elseif op > 0 then st = "clip"
  elseif pk > -1 or rms > -10 then st = "hot"
  elseif rms < -30 then st = "low"
  elseif fd > 6 then st = "fhi"
  elseif fd < -20 then st = "flo"
  else st = "ok" end
  return st, rms, pk, fd, op, learn
end

-- too quiet? An uncalibrated
-- channel: below -30 dBFS RMS for 1.5 s of signal. A calibrated one stays green through quiet parts, so it takes 10 s of signal below -36, e.g. when the gain of the interface was turned down afterwards.
function ST.too_low(key, sig, rms, cal, now)
  ST.LOWT = ST.LOWT or {}
  local q = ST.LOWT[key]
  if not q then q = { last = -99, from = now }; ST.LOWT[key] = q end
  if sig then
    if now - q.last > 3 then q.from = now end                          -- the sound starts again
    q.last = now
    if rms >= (cal and -36 or -30) then q.from = now end
  end
  return now - q.last < 3 and q.last - q.from > (cal and 10 or 1.5)
end
local INPUT_TIPS = {
  low  = { "INPUT LOW", "The channel level is below -30 dBFS RMS (now %s dBFS).",
           "Too little level reaches the comp / EQ and the amp sims.",
           "Fix: press AUTO while the part plays, or raise TRIM.",
           "When recording: raise the gain on the interface / NUX instead." },
  hot  = { "INPUT HOT", "Peaks near 0 dBFS or RMS above -10 dBFS (now %s dBFS RMS).",
           "The plugins are overdriven and the channel may clip.",
           "Fix: press AUTO or lower TRIM (target about -18 dBFS RMS).",
           "When recording: lower the interface / NUX output level." },
  fhi  = { "FADER HIGH", "The fader is above +6 dB (now %s dB).",
           "You are making up for a low input level with the fader.",
           "Fix: raise TRIM (or AUTO) so the fader can sit near 0 dB." },
  flo  = { "FADER LOW", "The fader is below -20 dB (now %s dB).",
           "The channel is driven too hot into the strip.",
           "Fix: lower TRIM (or AUTO) and bring the fader back towards 0 dB." },
  clip = { "OUTPUT CLIP", "The channel output goes above 0 dBFS (peak %s dBFS).",
           "It will not distort inside REAPER, but the master bus is hit too hard.",
           "Fix: lower the fader, the comp MAKE-UP or TRIM." },
}

-- a short notice in the Console look (drawn by the engine at the top of the track view)
function ST.notice(t) reaper.SetExtState("Console", "notice_req", t, false) end
-- a click on a plug-in's name with REAPER's FX-chain modifiers:
-- click = window, Alt = remove, Shift = bypass, Cmd / Ctrl + Shift = offline, Cmd / Ctrl = the track's FX chain
function ST.fx_click(tr, idx, cap)
  cap = cap or 0
  local alt, shift, ctrl = (cap & 16) ~= 0, (cap & 8) ~= 0, (cap & 4) ~= 0
  if alt then
    local _, nm = reaper.TrackFX_GetFXName(tr, idx, "")
    reaper.Undo_BeginBlock(); reaper.TrackFX_Delete(tr, idx); reaper.Undo_EndBlock("Console: remove plug-in – " .. (nm or ""), -1)
  elseif ctrl and shift then
    reaper.Undo_BeginBlock(); reaper.TrackFX_SetOffline(tr, idx, not reaper.TrackFX_GetOffline(tr, idx)); reaper.Undo_EndBlock("Console: plug-in offline", -1)
  elseif shift then
    reaper.Undo_BeginBlock(); reaper.TrackFX_SetEnabled(tr, idx, not reaper.TrackFX_GetEnabled(tr, idx)); reaper.Undo_EndBlock("Console: plug-in bypass", -1)
  elseif ctrl then
    reaper.TrackFX_Show(tr, idx, 1)
  else
    L.toggle_window(tr, idx)
  end
end
-- strip module order inside the "Strip Modules" container (the processing chain); standard order = L.STRIP_ORDER
ST.MODH = {}
function ST.mod_list(tr)
  local cont = L.find_top(tr, L.STRIP_CONT)
  if cont < 0 then return nil end
  local out = {}
  for j = 0, (L.child_count(tr, cont) or 0) - 1 do
    local _, rn = reaper.TrackFX_GetNamedConfigParm(tr, L.child_addr(tr, cont, j), "renamed_name")
    out[#out + 1] = rn or ""
  end
  return out, cont
end
function ST.mod_pos(tr, name)
  ST.MODPOS = ST.MODPOS or {}
  local key = tostring(tr)
  local c = ST.MODPOS[key]
  if not c or reaper.time_precise() - c.t > 0.5 then
    local l = ST.mod_list(tr)
    c = { t = reaper.time_precise(), pos = {} }
    if l then
      local n = 0
      for _, nm in ipairs(l) do
        for _, m in ipairs(L.STRIP_ORDER) do if nm == m then n = n + 1; c.pos[nm] = n end end
      end
    end
    ST.MODPOS[key] = c
  end
  return c.pos[name]
end
-- move module `name` to where module `target` is (one step at a time, as the insert keys do)
function ST.mod_move(tr, name, target)
  local l, cont = ST.mod_list(tr)
  if not l then return end
  local a, b
  for j, nm in ipairs(l) do if nm == name then a = j - 1 end; if nm == target then b = j - 1 end end
  if not a or not b or a == b then return end
  reaper.Undo_BeginBlock()
  local dir = b > a and 1 or -1
  while a ~= b do
    reaper.TrackFX_CopyToTrack(tr, L.child_addr(tr, cont, a), tr, L.child_addr(tr, cont, a + dir), true)
    a = a + dir
  end
  reaper.Undo_EndBlock("Console: strip module order – " .. name, -1)
  ST.MODPOS = {}
end
function ST.mod_reset(tr)
  local l, cont = ST.mod_list(tr)
  if not l then return end
  reaper.Undo_BeginBlock()
  local want = 0
  for _, m in ipairs(L.STRIP_ORDER) do
    local cur = ST.mod_list(tr)
    local at
    for j, nm in ipairs(cur) do if nm == m then at = j - 1 end end
    if at then
      while at > want do reaper.TrackFX_CopyToTrack(tr, L.child_addr(tr, cont, at), tr, L.child_addr(tr, cont, at - 1), true); at = at - 1 end
      want = want + 1
    end
  end
  reaper.Undo_EndBlock("Console: strip modules – standard order", -1)
  ST.MODPOS = {}
end

-- the first amp model (Amp / Guitar plug-in) in front of the Clean Strip, and IYLAV – Amp Input in front of it
-- returns: amp index or nil, Amp Input index or nil (cached per track for 1 s)
ST.AMPC = {}
-- AUTO on every channel at once: every strip with audio / MIDI items learns while the song plays; guitar / bass channels
-- with an amp model learn on their Amp Input (if there is one – otherwise they are listed: AUTO on that channel once)
ST.AUTOQ = ST.AUTOQ or {}
-- is anything inside this folder still learning (its channels, their Amp Inputs, or a folder still waiting in the queue)?
function ST.auto_busy(folder)
  local idx = reaper.GetMediaTrackInfo_Value(folder, "IP_TRACKNUMBER")    -- 1-based: the next track is index idx
  local depth, i = 1, math.floor(idx)
  while depth > 0 and i < reaper.CountTracks(0) do
    local tr = reaper.GetTrack(0, i)
    local fx = L.find_ctrl(tr)
    if fx >= 0 then
      if (reaper.TrackFX_GetParam(tr, fx, 44)) > 0.5 then return true end
      local _, ain = ST.amp_input(tr, fx)
      if ain and (reaper.TrackFX_GetParam(tr, ain, 1)) > 0.5 then return true end
    end
    for _, q in ipairs(ST.AUTOQ) do if q == tr then return true end end
    depth = depth + reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH")
    i = i + 1
  end
  return false
end
-- the learners of an AUTO-on-every-channel run: a channel that gets no sound is let go – after 6 s of playback
-- without signal, or 60 s in all, its learning is switched off and it is listed; the folder buses then go on
ST.AUTOW, ST.AUTOSKIP = ST.AUTOW or {}, ST.AUTOSKIP or {}
function ST.auto_watch(tr, fx, ain)
  ST.AUTOW[#ST.AUTOW + 1] = { tr = tr, fx = fx, ain = ain, quiet = 0, play = 0 }
end
function ST.auto_learning(w)
  if w.ain then return (reaper.TrackFX_GetParam(w.tr, w.ain, 1)) > 0.5 end
  return (reaper.TrackFX_GetParam(w.tr, w.fx, 44)) > 0.5
end
-- every half second: let silent channels go, start the folder buses whose channels are done (inner folders first)
function ST.auto_tick()
  if #ST.AUTOQ == 0 and #ST.AUTOW == 0 then return end
  local now = reaper.time_precise()
  local dt = now - (ST.AUTOQ_t or now)
  if dt < 0.5 and ST.AUTOQ_t then return end
  ST.AUTOQ_t = now
  local playing = reaper.GetPlayState() & 1 == 1
  for k = #ST.AUTOW, 1, -1 do
    local w = ST.AUTOW[k]
    if not reaper.ValidatePtr2(0, w.tr, "MediaTrack*") or not ST.auto_learning(w) then table.remove(ST.AUTOW, k)
    elseif playing then
      w.play = w.play + dt
      local st = input_state(w.tr, w.fx)
      if st == nil or st == "none" then w.quiet = w.quiet + dt else w.quiet = 0 end
      if w.quiet >= 6 or w.play >= 60 then     -- 12 s of signal are needed; a channel that plays only now and then gets a minute
        if w.ain then reaper.TrackFX_SetParam(w.tr, w.ain, 1, 0) else reaper.TrackFX_SetParam(w.tr, w.fx, 44, 0) end
        local _, nm = reaper.GetTrackName(w.tr); ST.AUTOSKIP[#ST.AUTOSKIP + 1] = nm
        if w.quiet >= 6 then ST.AUTOSILENT = ST.AUTOSILENT or {}; ST.AUTOSILENT[reaper.GetTrackGUID(w.tr)] = true end
        table.remove(ST.AUTOW, k)
      end
    end
  end
  for k = #ST.AUTOQ, 1, -1 do
    local tr = ST.AUTOQ[k]
    if not reaper.ValidatePtr2(0, tr, "MediaTrack*") then table.remove(ST.AUTOQ, k)
    elseif not ST.auto_busy(tr) then
      table.remove(ST.AUTOQ, k)
      local fx = L.find_ctrl(tr)
      if fx >= 0 then reaper.TrackFX_SetParam(tr, fx, 44, 1); ST.auto_watch(tr, fx) end
    end
  end
  if #ST.AUTOQ == 0 and #ST.AUTOW == 0 then
    ST.AUTOQ_t = nil
    ST.notice("AUTO finished on every channel." .. (#ST.AUTOSKIP > 0 and ("\nNo sound came on (left as they were): " .. table.concat(ST.AUTOSKIP, ", ")) or ""))
  end
end
-- the MIDI track of a multi-output instrument (Drum Sampler, Keys, a multi-out VSTi): its own audio goes nowhere
-- directly (no master / parent send) – only MIDI goes in, the sound comes out on its output tracks, which are calibrated
-- instead
function ST.midi_only(tr) return reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND") < 0.5 end
function ST.auto_all()
  local n, skip = 0, {}
  ST.AUTOQ, ST.AUTOW, ST.AUTOSKIP, ST.AUTOQ_t = {}, {}, {}, nil
  reaper.Undo_BeginBlock()
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local fx = L.find_ctrl(tr)
    -- a channel learns now if it can have sound: its own items, or audio sent to it (e.g. the Drum Sampler's mic tracks);
    -- a folder never learns now – it waits for its channels (below), even when it holds items itself
    local folder = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5
    local fed = reaper.CountTrackMediaItems(tr) > 0 or reaper.GetTrackNumSends(tr, -1) > 0
    if fx >= 0 and not folder and fed and reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") < 0.5 and not ST.midi_only(tr) then
      local amp_i, ain = ST.amp_input(tr, fx)
      if amp_i and ain and not ST.AMPCAL[tostring(tr)] then reaper.TrackFX_SetParam(tr, ain, 1, 1); ST.auto_watch(tr, fx, ain); n = n + 1
      elseif amp_i and ST.AMPCAL[tostring(tr)] then reaper.TrackFX_SetParam(tr, fx, 44, 1); ST.auto_watch(tr, fx); n = n + 1   -- Flow Amp: TRIM only
      elseif amp_i then local _, nm = reaper.GetTrackName(tr); skip[#skip + 1] = nm
      else reaper.TrackFX_SetParam(tr, fx, 44, 1); ST.auto_watch(tr, fx); n = n + 1 end
    end
    -- folder buses wait: they learn only when every channel inside them has finished
    if fx >= 0 and reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5 and not ST.midi_only(tr) then ST.AUTOQ[#ST.AUTOQ + 1] = tr end
  end
  reaper.Undo_EndBlock("Console: AUTO – calibrate every channel", -1)
  if n > 0 and reaper.GetPlayState() & 1 == 0 then reaper.Main_OnCommand(1007, 0) end     -- play, so they can learn
  ST.notice(string.format("AUTO on %d channel(s): play the song – each channel listens to 12 s of its own signal, then sets its TRIM.", n)
    .. (#ST.AUTOQ > 0 and string.format("\nThen the %d folder bus(es), each when its channels are done.", #ST.AUTOQ) or "")
    .. (#skip > 0 and ("\nWith an amp model, press AUTO once on: " .. table.concat(skip, ", ")) or ""))
  return n
end
-- an amp that calibrates its own input in volts (a parameter "Input 0 dBFS", e.g. Flow Amp's AUTO LEVEL): AUTO GAIN must
-- not change the level in front of it
ST.CALC = {}
function ST.calib_amp(tr, i)
  if not i or i < 0 then return false end
  local g = reaper.TrackFX_GetFXGUID(tr, i) or ""
  if ST.CALC[g] ~= nil then return ST.CALC[g] end
  local yes = false
  for p = 0, math.min(80, reaper.TrackFX_GetNumParams(tr, i)) - 1 do
    local _, nm = reaper.TrackFX_GetParamName(tr, i, p, "")
    if (nm or ""):lower():find("input 0 dbfs", 1, true) then yes = true; break end
  end
  ST.CALC[g] = yes
  return yes
end
ST.AMPCAL = {}
function ST.amp_input(tr, strip)
  local key = tostring(tr)
  local c = ST.AMPC[key]
  local now = reaper.time_precise()
  if c and now - c.t < 1 then return c.amp, c.ain, c.nam, c.post end
  local amp, ain, nam, post
  local info = ST.PLL and ST.PLL.INFO
  local function is_amp(i)
    local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
    if not (reaper.TrackFX_GetEnabled(tr, i) and not reaper.TrackFX_GetOffline(tr, i)) then return false end
    if not info or nm:find("Guitar to MIDI", 1, true) or nm:find("Flow_AmpInput", 1, true) or nm:find("Amp Input", 1, true) then return false end
    local base = nm:gsub("^%w+i?:%s*", "")
    local vend = base:match("%(([^()]+)%)%s*$") or ""
    base = base:gsub("%s*%([^()]*%)%s*$", "")
    local t = info.info({ name = base, vendor = vend })
    return t and t.type == "Amp / Guitar"
  end
  for i = 0, (strip or reaper.TrackFX_GetCount(tr)) - 1 do
    local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
    local on = reaper.TrackFX_GetEnabled(tr, i) and not reaper.TrackFX_GetOffline(tr, i)
    if nm:find("Flow_AmpInput", 1, true) or (nm:find("IYLAV – Amp Input", 1, true) or nm:find("Flow – Amp Input", 1, true)) then ain = i
    elseif on and info and not nm:find("Guitar to MIDI", 1, true) then   -- bypassed / offline models do not count
      local base = nm:gsub("^%w+i?:%s*", "")
      local vend = base:match("%(([^()]+)%)%s*$") or ""
      base = base:gsub("%s*%([^()]*%)%s*$", "")
      local t = info.info({ name = base, vendor = vend })
      if t and t.type == "Amp / Guitar" then
        amp = i
        local l = nm:lower()
        nam = false      -- NAM / Gateway integration removed 1.101.38 (IYLAV – Guitar Chain replaces it)
        break
      end
    end
  end
  -- an amp model AFTER the strip (an insert behind it, e.g. IYLAV – Guitar Chain): the amp still needs the
  -- calibrated instrument level, so the Amp Input goes first in the chain and the strip TRIM must stay at 0 dB
  -- (TRIM sits in front of the amp: learning -18 dBFS RMS there would drive the amp far too hot)
  if not amp and strip then
    for i = strip + 1, reaper.TrackFX_GetCount(tr) - 1 do
      if is_amp(i) then
        post = i; amp = 0
        local l = select(2, reaper.TrackFX_GetFXName(tr, i, "")):lower()
        nam = false      -- NAM / Gateway integration removed 1.101.38 (IYLAV – Guitar Chain replaces it)
        break
      end
    end
    if post and ain and ain ~= 0 then ain = nil end
  end
  -- the Amp Input belongs to the amp when only bypassed / offline plug-ins sit between them
  if ain and amp and not post then
    local ok = ain < amp
    for j = ain + 1, amp - 1 do
      if ok and reaper.TrackFX_GetEnabled(tr, j) and not reaper.TrackFX_GetOffline(tr, j) then ok = false end
    end
    if not ok then ain = nil end
  end
  -- no amp model: a direct (DI) guitar / bass track – named so – gets the same instrument level (Amp Input first in the chain)
  if not amp then
    local _, cat = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
    cat = (cat or ""):match("^[^#]*")
    -- … but not when an instrument plays on the track
    local has_inst = reaper.TrackFX_GetInstrument(tr) >= 0
    if not has_inst then
      for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
        local _, ty = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_type")
        if (ty or ""):match("i$") then has_inst = true; break end
      end
    end
    ST.HASINST = has_inst
    if (cat == "guitar" or cat == "bass") and not has_inst then amp = 0 end      -- the Console's guitar / bass track (DIRECT input)
  end
  -- no amp: PRE inserts in front of the strip (a saturator, tape, preamp …) – AUTO GAIN
  -- levels them the same way, with an Amp Input in front of the first PRE insert (target -8 dBFS peak, about
  -- -18 dBFS RMS – the level such plug-ins are made for), then the strip TRIM as usual
  local pre
  if not amp and strip and strip > 0 then
    -- an instrument (VSTi / AUi / CLAPi, or our Keys / Drum Sampler) makes the sound: it is not a PRE insert, and nothing
    -- in front of it can be measured (only MIDI there) – the strip measures the instrument's output as usual
    local first = 0
    local inst = reaper.TrackFX_GetInstrument(tr)
    for i = 0, strip - 1 do
      local _, ty = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_type")
      local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
      local l = nm:lower()
      if i == inst or (ty or ""):match("i$") or (l:find("iylav – keys", 1, true) or l:find("flow – keys", 1, true)) or l:find("the flow - keys", 1, true)
        or l:find("drum sampler", 1, true) or l:find("flow_keys", 1, true) or l:find("flow_bassguitar", 1, true) or (l:find("iylav – bass", 1, true) or l:find("flow – bass", 1, true)) or l:find("flow_drumsampler", 1, true) then first = i + 1 end
    end
    for i = first, strip - 1 do
      local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
      local on = reaper.TrackFX_GetEnabled(tr, i) and not reaper.TrackFX_GetOffline(tr, i)
      if on and not nm:find("Flow_AmpInput", 1, true) and not nm:find("Amp Input", 1, true) and not nm:find("Guitar to MIDI", 1, true) then
        amp = i; pre = true
        break
      end
    end
    if pre and ain then
      local ok = ain < amp
      for j = ain + 1, amp - 1 do
        if ok and reaper.TrackFX_GetEnabled(tr, j) and not reaper.TrackFX_GetOffline(tr, j) then ok = false end
      end
      if not ok then ain = nil end
    end
  end
  ST.AMPPRE = ST.AMPPRE or {}
  ST.AMPPRE[key] = pre
  if not amp then
    local _, tn = reaper.GetTrackName(tr)
    local l = " " .. tn:lower():gsub("[^%w\128-\255]+", " ") .. " "
    for _, w in ipairs({ "di" }) do      -- guitar / bass come from the track category (by name, see the Engine)
      if not ST.HASINST and l:find(" " .. w .. (#w <= 3 and " " or ""), 1, true) then amp = 0; break end   -- short words (di, gtr) only whole
    end
    if amp and ain and ain ~= 0 then ain = nil end
  end
  -- no amp to level (e.g. an instrument track): an Amp Input left learning from an earlier AUTO (it sat in front of the
  -- instrument and never heard audio) is stopped, so AUTO is not stuck lit (1.101.247)
  if not amp and ain and (reaper.TrackFX_GetParam(tr, ain, 1)) > 0.5 then reaper.TrackFX_SetParam(tr, ain, 1, 0) end
  if not amp then ain = nil end
  ST.AMPCAL[key] = amp and ((post and ST.calib_amp(tr, post)) or (not post and amp > 0 and ST.calib_amp(tr, amp)) or (not post and amp == 0 and ST.calib_amp(tr, 0))) or false
  ST.AMPC[key] = { t = now, amp = amp, ain = ain, nam = nam, post = post }
  return amp, ain, nam, post
end

local function input_block(tr, fx)
  -- TRIM, AUTO GAIN, állapot-chip (a MIX részben, a PAN két oldalán)
  -- ST.MIXC = compact PAN & FADER card: TRIM, TAPE and an idle TEST key live behind its ⋯ key (2026-12-20)
  if not ST.MIXC then
  knob({ 20, 808, 9, -24, 24, 0, 1, false, "TRIM", 1,
    get = function() return (reaper.TrackFX_GetParam(tr, fx, 43)) end,
    set = function(x) reaper.TrackFX_SetParam(tr, fx, 43, x) end,
    edit = function() L.edit_param(tr, fx, 44, "Clean Strip") end })
  end
  -- TAPE be/ki (a régi TAPE fejléc helyett, a TRIM és a PAN között); jobb klikk = a modul ablaka
  local ton = (reaper.TrackFX_GetParam(tr, fx, 26)) > 0.5
  if not ST.MIXC then
  button(ST.col_u(32), 770, 32, 11, "TAPE", ton, 1, function()
      if L.find_fx(tr, L.TAPE) < 0 then L.pick_tape(tr) return end      -- empty: choose your own plug-in
      reaper.TrackFX_SetParam(tr, fx, 26, ton and 0 or 1)
    end,
    function() IN.tape_menu(tr, L.TAPE, L.tape_mover) end)
  local tmn = IN.tape_name(tr, L.TAPE)
  local tmd = tmn and IN.REG.which(tmn, "tape")
  add_tip(X(ST.col_u(32)), Y(771), ST.sw_right(160), Y(781), HELP_COL, { "TAPE / CHARACTER", "A place for your own tape / character plug-in, per channel.",
    "Machine: " .. (tmd and tmd.label or (tmn and (ST.short(tmn)) or "none yet – click to choose one")),
    "It sits before the filters / EQ / dynamics, like a tape playing back into the console.",
    "Right-click = choose / change your plug-in, open its window, or remove it." }, true)
  end
  -- TEST: the channel's test tone for the Analyzer
  do
    local tt = L.find_top(tr, "Test Tone") >= 0
    local sl = ST.meas_slot(tr)
    -- lit in the colour the Analyzer draws this channel's data in
    local on = sl ~= nil
    if on or not ST.MIXC then
    button(ST.col_u(32), FADER_END - 23, 32, 11, on and ((tt and "TEST " or "PROBE ") .. ST.SLOTS[sl + 1]) or "TEST", on, on and ST.SRC_COL[sl + 1] or 2, function()
        ST.measure(tr, on and "off" or "tone")
      end,
      function()
        gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
        local r = gfx.showmenu((tt and "!" or "") .. "Test tone through this channel|" .. ((sl and not tt) and "!" or "") .. "This channel's own signal (probe only)|" .. (sl and "" or "#") .. "Off on this channel")
        if r == 1 then ST.measure(tr, tt and "off" or "tone") elseif r == 2 then ST.measure(tr, "probe") elseif r == 3 then ST.measure(tr, "off") end
      end)
    -- TEST sits right of the channel meter, bottom-aligned with it
    add_tip(X(ST.col_u(32)), Y(FADER_END - 23), ST.sw_right(160), Y(FADER_END - 12), HELP_COL, { "TEST", "Click = a test tone through this channel, measured by the Analyzer on the master (up to four channels, A – D).",
      "The signal (sine, IMD, sweep, dynamics) is chosen in the Analyzer. Lit in the colour the Analyzer draws this channel in; click again = off.",
      "Right-click = measure the channel's own signal instead (probe only), or switch off." }, true)
    end
  end
  local st, rms, pkv, fd, op, learn = input_state(tr, fx)
  local learning = (reaper.TrackFX_GetParam(tr, fx, 44)) > 0.5
  -- guitar / bass with an amp model in front of the strip: AUTO GAIN sets the amp's input level instead (IYLAV – Amp Input)
  local amp_i, ain, nam, post = ST.amp_input(tr, fx)
  local alearn = ain and (reaper.TrackFX_GetParam(tr, ain, 1)) > 0.5
  if alearn then learning = true; learn = (reaper.TrackFX_GetParam(tr, ain, 3)) end
  -- two-stage AUTO: once the amp's input level is learnt, the strip TRIM learns the level coming out of the amp
  ST.AUTO2 = ST.AUTO2 or {}
  local akey = tostring(tr)
  local a2 = ST.AUTO2[akey]
  if a2 then
    local now = reaper.time_precise()
    if alearn then a2.seen = true
    elseif (a2.seen or now - a2.t > 1) and now - a2.t > 0.5 then
      ST.AUTO2[akey] = nil
      if now - a2.t < 30 then reaper.TrackFX_SetParam(tr, fx, 44, 1) end
    end
  end
  -- larger since 1.101.421
  button(ST.col_u(60), 789, 60, 19, "AUTO", learning, 3, function()
    -- signal order for a guitar / bass: input → Amp Input (measured here) → amp / guitar plug-in → strip (TRIM, EQ,
    -- dynamics) → fader. An amp model sitting behind the strip is moved in front of it first.
    if post and not learning then
      reaper.Undo_BeginBlock()
      -- a preamp with its power amp later in the chain: everything from the preamp to the power amp is the amp's effects loop
      -- and moves as one block, in its order
      local last = post
      if select(2, reaper.TrackFX_GetFXName(tr, post, "")):find("Preamp", 1, true) then
        for j = post + 1, reaper.TrackFX_GetCount(tr) - 1 do
          if select(2, reaper.TrackFX_GetFXName(tr, j, "")):find("PowerAmp", 1, true) then last = j; break end
        end
      end
      for k = 0, last - post do reaper.TrackFX_CopyToTrack(tr, post + k, tr, fx + k, true) end
      reaper.Undo_EndBlock("Console: amp model in front of the Clean Strip", -1)
      ST.AMPC[tostring(tr)] = nil
      fx = fx + (last - post) + 1
      amp_i, ain, nam = ST.amp_input(tr, fx)     -- fresh: the amp is now in front of the strip (an earlier Amp Input is reused)
      ST.notice("Amp model moved in front of the strip\nSignal order: input → Amp Input (AUTO GAIN measures the guitar here) → amp → strip (TRIM, EQ, dynamics) → fader.")
    end
    if amp_i and ST.AMPCAL[akey] then
      -- an amp that calibrates its own input (Flow Amp: AUTO LEVEL): nothing in front of it changes the level – an Amp
      -- Input there stays at 0 dB, not learning (its gate off in front of the Suite, which has its own); AUTO GAIN sets
      -- only the strip TRIM from the amp's output
      if ain then
        reaper.TrackFX_SetParam(tr, ain, 1, 0); reaper.TrackFX_SetParam(tr, ain, 0, 0)
        local _, an = reaper.TrackFX_GetFXName(tr, amp_i, "")
        if an:find("Suite", 1, true) then reaper.TrackFX_SetParam(tr, ain, 5, -90) end
      end
      ST.AUTO2[akey] = nil
      if learning then reaper.TrackFX_SetParam(tr, fx, 44, 0); return end
      reaper.TrackFX_SetParam(tr, fx, 44, 1)
      ST.notice("Amp Suite: press AUTO LEVEL in the plug-in (INPUT) – it sets the guitar's level for the amp.\nAUTO GAIN sets the strip TRIM from the amp's output.")
      return
    end
    if amp_i then
      if alearn then reaper.TrackFX_SetParam(tr, ain, 1, 0); ST.AUTO2[akey] = nil; return end
      if learning then reaper.TrackFX_SetParam(tr, fx, 44, 0); return end
      if not ain then
        reaper.Undo_BeginBlock()
        local r = reaper.TrackFX_AddByName(tr, "JS:Flow_AmpInput.jsfx", false, -1000 - amp_i)
        if r >= 0 and ST.AMPPRE and ST.AMPPRE[tostring(tr)] then
          reaper.TrackFX_SetParam(tr, amp_i, 2, -8)                 -- PRE inserts: about -18 dBFS RMS
        end
        reaper.Undo_EndBlock("Console: amp input level", -1)
        if r < 0 then reaper.MB("Flow_AmpInput.jsfx was not found. Run the installer again, then restart REAPER.", "Console", 0) return end
        ain = amp_i
      end
      reaper.TrackFX_SetParam(tr, ain, 1, 1)
      ST.AUTO2[akey] = { t = reaper.time_precise() }
    else
      reaper.TrackFX_SetParam(tr, fx, 44, learning and 0 or 1)
    end
  end, function()
    gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
    if gfx.showmenu("AUTO – calibrate every channel at once (plays the song)") == 1 then ST.auto_all() end
  end)
  -- the lamp shows what goes INTO the console: a calibrated channel stays green through its
  -- quiet parts and silences; it blinks while the channel is not calibrated yet, and turns red for 3 s when it overloads
  local col, txt = OFFC, "—"
  local cal = (reaper.TrackFX_GetParam(tr, fx, 47)) > 0.5
  ST.HOTL = ST.HOTL or {}
  local hk = tostring(tr)
  if st == "clip" or st == "hot" then ST.HOTL[hk] = { t = reaper.time_precise(), st = st } end
  local hl = ST.HOTL[hk]
  if hl and reaper.time_precise() - hl.t > 3 then ST.HOTL[hk] = nil; hl = nil end
  -- signal seen in the last 3 s? Without it an uncalibrated channel shows a steady AUTO, it blinks only while sound comes
  ST.SIGT = ST.SIGT or {}
  if st and st ~= "none" then
    ST.SIGT[hk] = reaper.time_precise()
    if ST.AUTOSILENT then ST.AUTOSILENT[reaper.GetTrackGUID(tr)] = nil end
  end
  local sig_now = ST.SIGT[hk] and reaper.time_precise() - ST.SIGT[hk] < 3
  local low = ST.too_low(hk, st and st ~= "none", rms or -150, cal, reaper.time_precise())
  if learning then col, txt = WARN, string.format("LRN %d%%", math.floor(math.max(0, math.min(0.99, learn or 0)) * 100))
  elseif hl then col, txt = BAD, hl.st == "clip" and "CLIP" or "HOT"; st = hl.st
  elseif not cal and ST.midi_only(tr) then
    col, txt = OFFC, "MIDI"; st = "midi"
  elseif low then col, txt = WARN, "LOW"; st = "low"
  elseif not cal and (reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") > 0.5
      or (ST.AUTOSILENT and ST.AUTOSILENT[reaper.GetTrackGUID(tr)]) or not sig_now) then
    -- empty (nothing comes in), muted, or no sound came during AUTO: a steady AUTO, no blinking question mark
    col, txt = WARN, "AUTO"; st = "silent"
  elseif not cal then
    if math.floor(reaper.time_precise() * 2) % 2 == 0 then col, txt = WARN, "AUTO?" else col, txt = OFFC, "AUTO?" end
    st = "uncal"
  else col, txt = GOOD, "OK"; st = "ok" end
  local x, y, w2, h2 = X(ST.col_u(60)) + S(6), Y(810), S(48), S(12)   -- right under the middle of AUTO: AUTO + its level lamp are one function
  gfx.set(col[1], col[2], col[3]); ST.rbox(x, y, w2, h2, h2 / 2)
  if show_txt then font_btn(); gfx.set(0.06, 0.07, 0.09); no_flip = true; ctext_fit(x + w2 / 2, y + h2 / 2, txt, w2 - S(3), font_btn); no_flip = false end
  -- súgó
  local lines
  if learning and amp_i and alearn and ST.AMPPRE and ST.AMPPRE[tostring(tr)] then
    lines = { "AUTO GAIN – PRE INSERT INPUT, LEARNING", "Play the loudest part of this track for about 4 seconds.",
              "The level into your PRE insert is set first (peaks -8 dBFS, about -18 dBFS RMS – the level such",
              "plug-ins are made for), then TRIM learns the level coming out of it." }
  elseif learning and amp_i and alearn then
    lines = { "AUTO GAIN – INSTRUMENT INPUT, LEARNING", "Play your loudest part (hardest picking) for about 4 seconds.",
              "Guitar / bass level: the peaks are set to -14 dBFS (IYLAV – Amp Input, first in the chain",
              "or in front of the amp model) – the level amps and amp models are made for, not a mic level.",
              "Then keep playing: TRIM learns the level coming out of the amp (about -18 dBFS RMS)." }
  elseif learning then
    lines = { "AUTO GAIN – LEARNING", "Play the song: AUTO listens to 12 seconds of this track's signal.",
              "TRIM will be set so the level sits around -18 dBFS RMS", "with peaks no higher than -6 dBFS." }
  elseif st == "midi" then
    lines = { "MIDI TRACK", "Only MIDI goes in here – the instrument's sound comes out on its output tracks.",
              "Those are calibrated, not this one." }
  elseif st == "silent" then
    lines = { "NO SIGNAL TO CALIBRATE", "This channel is empty, muted, or gave no sound during AUTO – it keeps its TRIM.",
              "Press AUTO when it has something to play." }
  elseif st == "uncal" then
    lines = { "NOT CALIBRATED YET", "Press AUTO and play the song: the level going into the console is set once (TRIM).",
              "After that the lamp stays green through quiet parts and silences – it turns red only if the channel overloads." }
  elseif st and INPUT_TIPS[st] then
    local v = (st == "fhi" or st == "flo") and fd or (st == "clip" and op or rms)
    lines = {}
    for k, l in ipairs(INPUT_TIPS[st]) do lines[k] = l:find("%%s") and l:format(string.format("%.1f", v)) or l end
  elseif st == "ok" then
    lines = { "CALIBRATED", "The level going into the console is set (TRIM).", "The lamp turns red for a few seconds only if the channel overloads.",
              "LOW = far too quiet for at least 10 seconds." }
  else
    lines = { "NO SIGNAL", "Play the track (or arm it and play your instrument)", "to measure the input level." }
  end
  add_tip(x, y, x + w2, y + h2, col, lines)
end

-- bemenetválasztó a MIX fejléc mellett: mono / sztereó / MIDI / nincs
local function input_button(tr, u, v, w, h)
  local lab, full = TK.input_label(tr)
  if show_txt then
    font_small()
    while #lab > 2 and gfx.measurestr(lab) > S(w - 3) do lab = utf8_chop(lab) end
  end
  local none = lab == "NO INPUT" or lab:sub(1, 2) == "NO"
  button(u, v, w, h, lab, not none, 1, function() TK.input_menu(tr) end)
  add_tip(X(u), Y(v), X(u) + S(w), Y(v) + S(h), HELP_COL,
    { "TRACK INPUT", full, "Click to choose: mono or stereo audio input, MIDI input (device / channel),",
      "or no input. Input monitoring can be switched in the same menu." })
end

-- OCT: a bass part played on a guitar an octave lower; only on audio tracks with "Bass" in the name (IN.oct_*)
ST.OCTC = {}
function ST.oct_key(tr, compact)
  local k, now = tostring(tr), reaper.time_precise()
  local c = ST.OCTC[k]
  if not c or now - c.t > 0.5 then c = { t = now, show = IN.oct_show(tr), on = IN.oct_on(tr) }; ST.OCTC[k] = c end
  if not c.show then return end
  local u, v, w, h = 5, FADER_END - 23, 32, 11           -- opened card: TRIM stands beside PAN, so the key goes to the foot of the fader
  if compact then u, v, w, h = 4, 789, 54, 19 end
  button(u, v, w, h, "OCT -1", c.on, 3, function()
    ST.OCTC[k] = nil
    local on = not IN.oct_on(tr)
    reaper.Undo_BeginBlock()
    IN.oct_set(tr, on)
    reaper.Undo_EndBlock("Console: OCT " .. (on and "on – recordings an octave lower" or "off – recordings as played"), -1)
  end)
  add_tip(X(u), Y(v), X(u + w), Y(v + h), HELP_COL, { "OCTAVE DOWN", "For a bass part played on a guitar: the recordings on this track sound one octave lower.",
    "Click again = as played. The recorded files are not changed.",
    "While it is lit, a new recording goes down, too, as soon as you stop." }, true)
end

-- aux = an AUX return bus (REVERB / DELAY / GROUP): no input and no REC
local function mixer_part(tr, w, is_master, strip_fx, aux, bare)
  local mid = w / 2
  if ST.CARDS_ON and ST.strip_card and not is_master and not aux and not ST.CARDS_AUTO then ST.strip_card(4, 768, w - 4, FADER_END + 24, "screws") end
  if ST.CARDS_AUTO then ST.CARD_BOTTOM = Y(FADER_END + 24) end
  -- compact PAN & FADER card on a channel strip: PAN, AUTO, M / S / REC and
  -- the fader; the ⋯ key shows the input (IN 1), TRIM, TAPE and TEST again
  local gk = tr and reaper.GetTrackGUID(tr)
  ST.MIXC = strip_fx and not ST.MXX[gk] or bare or false      -- bare = a channel without its strip: the compact card
  header(768, w, is_master and "MASTER" or (ST.MIXC and "PAN & FADER" or "MIX"), 0.92, 0.92, 0.92, nil)
  if strip_fx then
    button(w - 56, 770, 20, 11, ST.MXX[gk] and "▴" or "⋯", false, 1, function() ST.MXX[gk] = not ST.MXX[gk] end)
    add_tip(X(w - 56), Y(770), X(w - 36), Y(781), HELP_COL, { "MORE", "Shows the input (IN 1), TRIM, TAPE and TEST; click again for the compact card." }, true)
  end
  if not is_master and not aux and not ST.MIXC then input_button(tr, 46, 770, strip_fx and (w - 105) or (w - 52), 11) end
  local kr0 = KNOB_R; KNOB_R = (strip_fx and not ST.MIXC) and 15.2 or 21      -- opened: the IN 1 and TAPE keys stand right above
  if strip_fx then input_block(tr, strip_fx) end
  if not is_master and not aux and not bare then ST.oct_key(tr, ST.MIXC) end
  ST.MIXC = false
  -- pan
  knob({ mid, 808, 10, -1, 1, 0, 1, false, "PAN", 15,
    get = function() return reaper.GetMediaTrackInfo_Value(tr, "D_PAN") end,
    set = function(v) reaper.SetMediaTrackInfo_Value(tr, "D_PAN", v) end })
  KNOB_R = kr0
  local mute = reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") > 0.5
  if is_master then
    button(mid - 30 / FLOW_HX, 832, 60, 12, "MUTE", mute, 2, function()
      reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", mute and 0 or 1) end)
  else
    local bw = aux and (w - 16) / 2 or (w - 24) / 4   -- MUTE · SOLO · REC · MON
    -- a little wider than the cell, so all four words have the same letter size
    local kw = aux and bw * FLOW_HX or bw * 1.42          -- the four keys fill the card evenly (1.101.443)
    local kd = 0
    button(6 - kd, 832, kw, 12, "MUTE", mute, 2, function()
      reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", mute and 0 or 1) end)
    local solo = reaper.GetMediaTrackInfo_Value(tr, "I_SOLO") > 0
    button(6 + bw + 4 - kd, 832, kw, 12, "SOLO", solo, 3, function()
      reaper.SetMediaTrackInfo_Value(tr, "I_SOLO", solo and 0 or 2) end)
    if not aux then
      -- REAPER only monitors an ARMED track: MON on an unarmed track arms it in "monitor only" record mode
      -- (I_RECMODE 2 – nothing is recorded); the old mode is kept in P_EXT:flow_monarm
      local _, mo = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:flow_monarm", "", false)
      local armraw = reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") > 0.5
      local arm = armraw and mo == ""
      button(6 + 2 * (bw + 4) - kd, 832, kw, 12, "REC", arm, 2, function()
        if mo ~= "" then          -- monitor-only arm → a real record arm
          reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", tonumber(mo) or 0)
          reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:flow_monarm", "", true)
        else ST.arm(tr, arm and 0 or 1) end
      end)
      -- input monitoring like REAPER's track button: off → on → auto (tape style) → off
      local rm = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_RECMON") + 0.5)
      local mu = 6 + 3 * (bw + 4)
      -- a wider key, so MON and MON A have the same letter size
      local mw = bw * 1.42
      button(mu, 832, mw, 12, rm == 2 and "MON A" or "MON", rm > 0, 3, function()
        local nx = (rm + 1) % 3
        reaper.Undo_BeginBlock()
        reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", nx)
        if nx > 0 and not armraw then
          reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:flow_monarm",
            tostring(math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_RECMODE") + 0.5)), true)
          reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 2)
          ST.arm(tr, 1)
        elseif nx == 0 and mo ~= "" then
          ST.arm(tr, 0)
          reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", tonumber(mo) or 0)
          reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:flow_monarm", "", true)
        end
        reaper.Undo_EndBlock("Console: input monitor", -1)
      end)
      add_tip(X(mu), Y(832), X(mu + bw), Y(844), HELP_COL, { "INPUT MONITOR",
        "Click: off → ON (you hear the input) → AUTO (MON A: input while armed and stopped or recording,",
        "the recording while playing back – tape style) → off. The same as REAPER's monitor button.",
        "REAPER only monitors an armed track, so MON arms it in 'monitor only' mode (nothing is recorded);",
        "REC then turns it into a real recording arm." }, true)
    end
  end
  fader(tr, mid - 6, mid + 16, 858, FADER_END - 12, is_master and w == 340 and X(199) - S(20))   -- the dB value under it stays inside the strip
end

-- ======================================================================= strip oszlop
local function P(tr, fx, sidx) return (reaper.TrackFX_GetParam(tr, fx, sidx - 1)) end
local function SETP(tr, fx, sidx, v) reaper.TrackFX_SetParam(tr, fx, sidx - 1, v) end

local function pk(tr, fx, sidx, u, v, r, mn, mx, def, col, lg, label, f, title, special, stepped)
  knob({ u, v, r, mn, mx, def, col, lg, label, f, stepped,
    get = function() return P(tr, fx, sidx) end,
    set = function(x) SETP(tr, fx, sidx, x) end,
    edit = function() L.edit_param(tr, fx, sidx, title, special) end })
end
local function pbtn(tr, fx, sidx, u, v, w, label, col)
  local on = P(tr, fx, sidx) > 0.5
  if ST.CARDS_ON and label == "IN" then
    if ST.CARDS_AUTO and ST.CARD_KEY then ST.CARD_ONS[ST.CARD_COL .. "|" .. ST.CARD_KEY] = on end
    local click = function() SETP(tr, fx, sidx, on and 0 or 1) end
    local sx, sy, sw, sh = ST.switch(X(u), Y(v), S(w), S(12), on)
    add_hit(sx - S(2), sy - S(2), sx + sw + S(2), sy + sh + S(2), { type = "btn", click = click })
    local hh = help_for("IN")
    if hh then add_tip(sx, sy, sx + sw, sy + sh, HELP_COL, hh, true) end
    return
  end
  button(u, v, w, 12, label, on, col, function() SETP(tr, fx, sidx, on and 0 or 1) end)
end

-- VU (gain reduction) műszer: u, v, szélesség, magasság egységben; visszaadja a pixel-téglalapot
ST.vu = function(g, u, v, w, h)
  local vx, vy, vw, vh = X(u), Y(v), S(w), S(h)
  -- modern: vízszintes GR-sáv (jobbról balra nő), skála 0..20 dB
  ST.glass(vx, vy, vw, vh)
  local bx, bw2, by, bh2 = vx + S(6), vw - S(12), vy + vh * 0.48, math.max(S(5), vh * 0.20)
  gfx.set(1, 1, 1, 0.06); ST.rbox(bx, by, bw2, bh2, bh2 / 2)
  local f = math.max(0, math.min(1, (g or 0) / 20))
  if f > 0.005 then
    ST.lset(ST.LCD.on); ST.rbox(bx + bw2 * (1 - f), by, bw2 * f, bh2, bh2 / 2)
  end
  if show_txt then
    font_small()
    for _, d in ipairs({ 0, 5, 10, 20 }) do
      local tx = bx + bw2 * (1 - d / 20)
      gfx.set(1, 1, 1, 0.18); gfx.rect(tx, by + bh2 + S(1.5), 1, S(3), 1)
    end
    ST.lset(ST.LCD.on); no_flip = true
    ctext(vx + vw / 2, vy + vh * 0.24, g and string.format("GR  %.1f dB", g) or "GR  –"); no_flip = false
  end
  return vx, vy, vw, vh
end

-- compact EQ card: the response curve, one row of
-- four gain knobs (LF · LMF · HMF · HF) and under each its frequency, which can be dragged up / down (Alt+click = type).
-- Q and the rest: the ⋯ key in the header opens the full card.
ST.EQX, ST.CPX, ST.MXX = {}, {}, {}
-- an EQ response sketch in a box: bands = { {"low"|"high"|"bell"|"hp", freq, gain, q}, ... }; range = ± dB shown
function ST.draw_eq_curve(x0, y0, x1, y1, bands, range)
  range = range or 12
  ST.glass(x0, y0, x1 - x0, y1 - y0)
  for k = 0, 2 do for m = 1, 9 do
    local gx = x0 + S(3) + (x1 - x0 - S(6)) * math.log(m * 10 ^ k * 50 / 20) / math.log(1000)
    if gx < x1 - 2 then ST.lset(ST.LCD.on, m == 2 and 0.26 or 0.09); gfx.rect(gx, y0, 1, y1 - y0, 1) end
  end end
  ST.lset(ST.LCD.on, 0.30); gfx.rect(x0, (y0 + y1) / 2, x1 - x0, 1, 1)
  local function resp(f)
    if bands.resp then return bands.resp(f) end
    local d = 0
    for _, b in ipairs(bands) do
      local kind, f0, gdb, q = b[1], math.max(10, b[2] or 1000), b[3] or 0, b[4] or 1
      if kind == "bell" then local r = math.log(f / f0, 2) * q * 1.6; d = d + gdb / (1 + r * r)
      elseif kind == "low" then d = d + gdb / (1 + (f / f0) ^ 2)
      elseif kind == "high" then d = d + gdb / (1 + (f0 / f) ^ 2)
      elseif kind == "hp" and f < f0 then d = d - math.min(range, 12 * math.log(f0 / f, 2)) end
    end
    return d
  end
  local px, py
  local n = math.max(24, math.floor((x1 - x0) / 3))
  local ym = (y0 + y1) / 2
  -- the curve is computed only when it changes:
  -- 8 probe frequencies decide whether the cached points are still right; the full curve is n responses × every band
  ST.EQC = ST.EQC or {}
  local key = string.format("%d:%d:%d:%d:%d", math.floor(x0), math.floor(y0), math.floor(x1), math.floor(y1), range)
  local sig = {}
  for k = 0, 7 do sig[#sig + 1] = string.format("%.2f", resp(20 * 1000 ^ (k / 7.3 + 0.01))) end
  sig = table.concat(sig, ",")
  local cc = ST.EQC[key]
  if not cc or cc.sig ~= sig then
    cc = { sig = sig, y = {} }
    for i = 0, n do cc.y[i] = math.max(-range, math.min(range, resp(20 * 1000 ^ (i / n)))) end
    ST.EQC_N = (ST.EQC_N or 0) + 1
    if ST.EQC_N > 400 then ST.EQC, ST.EQC_N = {}, 0 end     -- scrolling makes new keys: start over now and then
    ST.EQC[key] = cc
  end
  for i = 0, n do
    local xx = x0 + S(3) + (x1 - x0 - S(6)) * i / n
    local yy = ym - (cc.y[i] or 0) / range * (y1 - y0) * 0.46
    if px then
      ST.lset(ST.LCD.on, 0.16); gfx.triangle(px, py, xx, yy, xx, ym, px, ym)
      ST.lset(ST.LCD.on); gfx.line(px, py, xx, yy, 1); gfx.line(px, py + 1, xx, yy + 1, 1)
    end
    px, py = xx, yy
  end
end
-- a frequency shown as a number under a knob; drag up / down to change it, Alt+click = type
function ST.freq_field(tr, fx, sidx, u, v, mn, mx, T, col, def, tip)
  local k = { u, v, 6, mn, mx, def or mn, col or 1, true, "", 0, nil,
    get = function() return P(tr, fx, sidx) end,
    set = function(x) SETP(tr, fx, sidx, x) end,
    edit = function() L.edit_param(tr, fx, sidx, T) end }
  local tx, ty = X(u), Y(v)
  tx = ST.card_x(tx, ty)
  if show_txt then
    font_val()
    local val = P(tr, fx, sidx)
    local t = val >= 1000 and string.format("%.1fk", val / 1000) or string.format("%d", math.floor(val + 0.5))
    ST._gset(0.60, 0.63, 0.70, 1); gfx.x, gfx.y = tx - gfx.measurestr(t) / 2, ty - gfx.texth / 2; gfx.drawstr(t)
  end
  add_hit(tx - S(16), ty - S(6), tx + S(16), ty + S(6), { type = "knob", k = k })
  local h = tip and HL.TIPS[tip]
  if h then add_tip(tx - S(16), ty - S(6), tx + S(16), ty + S(6), HELP_COL, h, true) end
end
-- the gain reduction a plug-in reports, in dB; nil = it reports none (ReaXcomp, many others): "–" is written then, never 0
function ST.gr_of(tr, fx)
  if not fx or fx < 0 then return nil end
  if not reaper.TrackFX_GetEnabled(tr, fx) then return 0 end
  local p = L.param(tr, fx, "^gain reduction")     -- a plug-in that reports it in a read-only parameter
  if p then return math.abs((reaper.TrackFX_GetParam(tr, fx, p))) end
  local ok, sv = reaper.TrackFX_GetNamedConfigParm(tr, fx, "GainReduction_dB")
  local g = ok and tonumber(sv)
  return g and math.abs(g) or nil
end
-- gain-reduction bar on a card: "GR", an amber bar growing from the right, the value (REAPER reports it for ReaComp)
function ST.gr_bar(tr, cfx, v, u1)
  local gr = ST.gr_of(tr, cfx)
  local x0, x1, yc = X(10), X(u1 or 150), Y(v)
  local lx = x0 + S(14)
  local vx = x1 - S(20) * FLOW_HX
  local bh = math.max(3, math.floor(S(3.5) + 0.5))
  if show_txt then
    gfx.setfont(2, "Arial", math.max(7, math.floor(7.6 * s * FSE() + 0.5)), string.byte("b"))
    ST._gset(0.55, 0.58, 0.64, 1); gfx.x, gfx.y = x0, yc - gfx.texth / 2; gfx.drawstr("GR")
    local t = gr and string.format("%.1f", gr < 0.05 and 0 or -gr) or "–"
    gfx.x, gfx.y = x1 - gfx.measurestr(t), yc - gfx.texth / 2; gfx.drawstr(t)
  end
  ST._gset(0.150, 0.040, 0.030, 1); ST.rbox(lx, yc - bh / 2, vx - lx, bh, bh / 2)
  local w = (vx - lx) * math.min(1, (gr or 0) / 20)
  if w > 1 then ST.lset(ST.LCD.on); ST.rbox(vx - w, yc - bh / 2, w, bh, bh / 2) end
end
function ST.eq_compact(tr, fx, T)
  local function pv(i) return P(tr, fx, i) end
  local lg, lf = pv(17), pv(18)
  local mg, mf, mq = pv(19), pv(20), pv(21)
  local hg, hf, hq = pv(22), pv(23), pv(24)
  local sg, sf = pv(25), pv(26)
  -- response curve (shelves and bells, sketched – the same shape the EQ makes, not a measurement)
  local x0, x1, y0, y1 = X(10), X(150), Y(274), Y(306)
  local function bell(f, f0, gdb, q) local r = math.log(f / f0, 2) * q * 1.6; return gdb / (1 + r * r) end
  local function shelf(f, f0, gdb, low) local r = (f / f0) ^ (low and 2 or -2); return gdb / (1 + r) end
  -- drawn by ST.draw_eq_curve, which recomputes it only when it changes (1.101.389)
  ST.draw_eq_curve(x0, y0, x1, y1, { resp = function(f)
    return shelf(f, lf, lg, true) + bell(f, mf, mg, mq) + bell(f, hf, hg, hq) + shelf(f, sf, sg, false)
  end }, 12)
  -- four gain knobs, frequencies under them
  local function fmt_f(v) return v >= 1000 and string.format("%.1fk", v / 1000) or string.format("%d", math.floor(v + 0.5)) end
  local B = { { 17, 18, 30, 450, 100, 6, "LF" }, { 19, 20, 200, 2500, 400, 5, "LMF" },
              { 22, 23, 600, 7000, 2500, 4, "HMF" }, { 25, 26, 1500, 16000, 8000, 3, "HF" } }
  for i, b in ipairs(B) do
    local u = 20 + (i - 1) * 40
    pk(tr, fx, b[1], u, 336.5, 10, -15, 15, 0, b[6], false, b[7], 1, T)
    local sidx = b[2]
    local k = { u, 368, 6, b[3], b[4], b[5], b[6], true, "", 0, nil,
      get = function() return P(tr, fx, sidx) end,
      set = function(x) SETP(tr, fx, sidx, x) end,
      edit = function() L.edit_param(tr, fx, sidx, T) end }
    local tx, ty = X(u), Y(368)
    tx = ST.card_x(tx, ty)
    if show_txt then
      font_val()
      local t = fmt_f(P(tr, fx, sidx))
      ST._gset(0.60, 0.63, 0.70, 1); gfx.x, gfx.y = tx - gfx.measurestr(t) / 2, ty - gfx.texth / 2; gfx.drawstr(t)
    end
    add_hit(tx - S(16), ty - S(6), tx + S(16), ty + S(6), { type = "knob", k = k })
    local h = HL.TIPS["EQ:" .. b[7] .. ":FREQ"]
    if h then add_tip(tx - S(16), ty - S(6), tx + S(16), ty + S(6), HELP_COL, h, true) end
  end
end

-- AUX SENDS as six knobs, two rows of three: name over the knob (click = rename), level under it; double-click = OFF / -10 dB, Alt+click = type
function ST.send_knob(k, bn, rename)
  local kr0 = KNOB_R; KNOB_R = ST.kbig(17.3, 23.4)
  local x, y, r = ST.card_x(X(k[1]), Y(k[2])), Y(k[2]) - S(1.5), S(KNOB_R) * 0.93
  k.off = k.get() <= -59.9
  knob(k)
  KNOB_R = kr0
  if show_txt then
    local nm = bn:upper():gsub("%s*BUS%s*$", ""):gsub("^GROUP%s*", "GRP ")
    local w, ty = S(46) * FLOW_HX, y - r - S(9)
    rgb(0.08, 0.08, 0.09); ctext_fit(x, ty, nm, w, ST.font_lab)
    add_hit(x - w / 2, ty - S(6), x + w / 2, ty + S(5), { type = "btn", click = rename })
    add_tip(x - w / 2, ty - S(6), x + w / 2, ty + S(5), HELP_COL, { bn, HL.TIPS["SEND:NAME"][2] }, true)
  end
  local h = help_for("SEND")
  if h then add_tip(x - r - S(3), y - r, x + r + S(3), y + r + S(12), HELP_COL, h, true) end
end

local function draw_strip(tr, fx)
  FLOW_HX, ST.SW_PAD = W_STRIP / 160, 12
  ST.CARDS_ON = true
  local ok, err = pcall(ST.draw_strip_body, tr, fx)
  ST.CARDS_ON = false; ST.PLATE = nil
  FLOW_HX, ST.SW_PAD = 1, nil
  if not ok then error(err, 0) end
end
-- a module that is OFF shows only its header and IN key – its controls are hidden
ST.mod_on = function(tr, fx, sl) return fx and fx >= 0 and (reaper.TrackFX_GetParam(tr, fx, sl - 1)) > 0.5 end
-- 1.101.408: the +20 % letters (1.101.244) had filled the gaps – the first row of a card touched its header, the EQ's
-- frequencies the gains above them. ST.AIR units of room go in there; the fader gives them back.
ST.AIR = 5
-- 1.101.465: every knob row
-- of a strip gets KUP units more above and KDN under the knob; GATE (five in a row) grows less. The room comes from the empty
-- part above PAN & FADER, on a strip with everything on also from the fader.
-- ST.KQ (0 … 1) = how much of that growth the fullest channel leaves room for; the same for every channel, from the last frame
ST.KUP, ST.KDN, ST.KQ, ST.KQT = 8, 6, 1, {}      -- KQT: per track, also those scrolled out of view
function ST.kbig(small, big) return small + (big - small) * (ST.KQ or 0) end
ST.draw_strip_body = function(tr, fx)
  local W = 160
  local num = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER"))
  local _, nm = reaper.GetTrackName(tr)
  local depth = reaper.GetTrackDepth(tr)
  local is_folder = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5
  local g = reaper.GetTrackGUID(tr)
  local label = string.format("%02d", num) .. " " .. nm
  if is_folder then label = "      " .. label end
  if depth > 0 then label = string.rep("›", depth) .. " " .. label end
  local _, catx = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
  catx = (catx or ""):match("^[^#]*") or ""
  if is_folder then catx = "group" elseif catx == "" then catx = "track" end
  name_plate(W, label, tr, function() select_track(tr) end, (catx:gsub("_", " ")))
  ST.name_chip(W, tr)
  ST.pl_chip(W, tr)
  if is_folder then
    -- folder-jel: mappa ikon + összecsukás / kinyitás a Console-ban
    local fx0 = X(6 + depth * 6)
    local fy0, fs = Y(14.3), S(8)
    local fcc = fcolor[tr] or { 0.85, 0.65, 0.20 }
    local r, gg, b = fcc[1], fcc[2], fcc[3]
    rgb(r * 0.8, gg * 0.8, b * 0.8); rect(fx0, fy0, fs * 0.45, fs * 0.25)
    rgb(r, gg, b); rect(fx0, fy0 + fs * 0.18, fs * 1.1, fs * 0.72)
    rgb(0.08, 0.08, 0.09)
    local cx0, cy0 = fx0 + fs * 0.55, fy0 + fs * 0.55
    if folded[g] then gfx.triangle(cx0 - S(2), cy0 - S(2.5), cx0 - S(2), cy0 + S(2.5), cx0 + S(2.5), cy0)
    else gfx.triangle(cx0 - S(2.5), cy0 - S(1.5), cx0 + S(2.5), cy0 - S(1.5), cx0, cy0 + S(2.5)) end
    add_hit(fx0 - S(2), fy0 - S(2), fx0 + fs * 1.2, fy0 + fs, { type = "btn", click = function() folded[g] = not folded[g] end })
    local nkids = 0
    for i = 0, reaper.CountTracks(0) - 1 do
      local t = reaper.GetTrack(0, i)
      local p = reaper.GetParentTrack(t)
      while p do if p == tr then nkids = nkids + 1 break end p = reaper.GetParentTrack(p) end
    end
    add_tip(fx0 - S(2), fy0 - S(2), fx0 + fs * 1.2, fy0 + fs, { r, gg, b },
      { "FOLDER TRACK", string.format("'%s' contains %d track(s), marked with the coloured band below.", nm, nkids),
        folded[g] and "Click to show the tracks inside (Console only)." or "Click to hide the tracks inside (Console only)." })
  end
  local T = "Clean Strip"
  -- the right half starts at du design units: stretched with the strip (FLOW_HX), otherwise the DE-ESS half slid
  -- under the FILTER switch on the wider strips
  local function half(du, fn) local ocx = cx; cx = cx + S(du) * FLOW_HX; fn(); cx = ocx end
  -- module card: units of the strip (u across, v down); hb = header band height
  local function card(u0, v0, u1, v1, on)
    if not ST.CARDS_ON then return end
    ST.card(X(u0), Y(v0), X(u1), Y(v1), on, math.floor(S(18) + 0.5))
  end
  ST.strip_card = card

  -- flowing cards: a module that is OFF keeps
  -- only its header band and every card below moves up; the room gained goes to the fader (an equal positive step
  -- just below the fader's top, so the fader / meter grow and the bottom of the strip stays where it was)
  do
    local gcf0 = is_folder and G.find_ctrl(tr) or -1
    local st, gain = {}, 0
    local function fold(v_from, amount) st[#st + 1] = { v_from, -amount }; gain = gain + amount end
    local kcost = 0                                           -- room for the bigger knobs (ST.KQ)
    local function grow(v_from, units) kcost = kcost + units; st[#st + 1] = { v_from, units * ST.KQ } end
    do
    if not ST.mod_on(tr, fx, 1) and not ST.mod_on(tr, fx, 37) then fold(40, 54) end
    if ST.mod_on(tr, fx, 1) or ST.mod_on(tr, fx, 37) then fold(43, -ST.AIR); grow(43, ST.KUP); grow(74, ST.KDN) end    -- air between a header and its knobs' names (ST.AIR)
    if not ST.mod_on(tr, fx, 10) then fold(116, 54)
    else
      fold(118, -ST.AIR); grow(118, ST.CPX[g] and 4 or ST.KUP); grow(150, ST.CPX[g] and 4 or ST.KDN)
      if not ST.CPX[g] then fold(165, -12) end                -- compact COMP: 12 units more for the GR bar under the values
    end
    if gcf0 >= 0 then
      if not ST.mod_on(tr, gcf0, G.S.c_in) then fold(192, 54) end
    elseif not ST.mod_on(tr, fx, 4) then fold(192, 54) else fold(194.5, -ST.AIR); grow(194.5, 4); grow(226, 4) end
    if not ST.mod_on(tr, fx, 16) then fold(268, 170)
    elseif not ST.EQX[g] then fold(380, 62); fold(310, -3); fold(350, -ST.AIR); grow(310, ST.KUP); grow(350, ST.KDN)   -- compact EQ (curve + 4 gains + frequencies)
    else fold(280, -ST.AIR) end
    fold(464, -ST.AIR); grow(464, ST.KUP); grow(500, ST.KUP + ST.KDN); grow(560, ST.KDN)     -- the two rows of sends
    -- INSERTS: only the rows in use (+ PLUGIN, and room for a folder's name) – the rest folds up (1.101.277)
    local nl = #IN.list(tr)
    ST.INSP[tr] = ST.ins_row(nl, is_folder, math.max(0, gain - kcost))
    local used = 596 + math.min(5, nl + 1) * ST.INSP[tr]
    -- 678, not 758: the MIX part already moves up 80 units at 760 (MIX_SHIFT) – 1.101.278 folded 80 too many (overlap)
    local spare = 678 - (used + 4) - (is_folder and 26 or 0)
    if spare ~= 0 then fold(used + 2, spare) end
    end
    -- the bigger knobs may take 20 units from the fader, not more
    ST.KQT[tr] = kcost > 0 and math.max(0, math.min(1, (gain + 20) / kcost)) or 1
    gain = gain - kcost * ST.KQ
    -- every fader starts at the same height: each strip gives the
    -- MIX part only the room the strip that folds least can give (ST.FOLD_U, last frame); the rest stays under the cards
    ST.FOLD_ACC = math.min(ST.FOLD_ACC or gain, gain)
    local U = math.min(ST.FOLD_U or 0, gain)
    for _, t in ipairs(ST.STRIP) do st[#st + 1] = { t[1], t[2] } end
    if gain - U > 0 then st[#st + 1] = { 767, gain - U } end
    if U ~= 0 then st[#st + 1] = { 859, U } end
    st[#st + 1] = { 23, ST.HEADPAD }; st[#st + 1] = { 858.6, -ST.HEADPAD }   -- room under the header; the fader gives it back
    table.sort(st, function(p1, p2) return p1[1] < p2[1] end)
    STRETCH = st
  end
  if ST.CARDS_ON then
    ST.PLATE = nil
    ST.card(X(3), Y(24), X(157), Y(FADER_END + 17), "foot", 0)
    ST.PLATE, ST.PLATE_X, ST.SCREWED = Y(24), X(3), false
    ST.PLATE_BOT = (Y(FADER_END + 17) - cy) / s          -- in units: right after a resize too
  end
  do
  local kr_big = KNOB_R; KNOB_R = ST.kbig(KNOB_R, 23.4)
  -- FILTERS (bal fél) + DE-ESSER (jobb fél) egy sorban
  card(4, 24, 78, 97, ST.mod_on(tr, fx, 1))
  card(82, 24, 156, 97, ST.mod_on(tr, fx, 37))
  ST.HDR_MOD = { tr = tr, name = L.FX.flt }
  header(24, 80, "FILTER", 0.45, 0.45, 0.47, function() L.open_module(tr, 102) end)
  pbtn(tr, fx, 1, 60, 27, 18, "IN", 1)
  half(80, function()
    if L.find_fx(tr, L.DS) >= 0 then ST.HDR_MOD = { tr = tr, name = L.DS } end
    header(24, 80, "DE-ESS", 0.85, 0.65, 0.20, function() L.open_module(tr, 107) end)
  end)
  pbtn(tr, fx, 37, ST.col_u(18), 27, 18, "IN", 3)
  if ST.mod_on(tr, fx, 1) then
    pk(tr, fx, 2, 20, 70, 11, 20, 350, 20, 7, true, "HPF", 5, T)
    pk(tr, fx, 3, 60, 70, 11, 3000, 22000, 22000, 7, true, "LPF", 6, T)
  end
  if ST.mod_on(tr, fx, 37) then
    pk(tr, fx, 38, 100, 70, 11, 2000, 12000, 6000, 3, true, "FREQ", 0, T)
    pk(tr, fx, 39, 140, 70, 11, -60, 0, -20, 3, false, "THRESH", 1, T)
  end

  card(4, 100, 156, 173, ST.mod_on(tr, fx, 10))
  ST.HDR_MOD = { tr = tr, name = L.FX.comp }
  header(100, W, "COMP", 0.92, 0.92, 0.92, function() L.open_module(tr, 103) end)
  if ST.mod_on(tr, fx, 10) then sc_button(tr, "strip", 62, 103, 26, 12) end
  pbtn(tr, fx, 10, ST.col_u(28), 103, 28, "IN", 1)
  -- compact COMP card: THR · RATIO ·
  -- ATK · REL and a gain-reduction bar; the ⋯ key shows all five knobs (MAKE-UP too)
  local cpx = ST.CPX[g]
  if ST.mod_on(tr, fx, 10) then
    button(104, 103, 20, 12, cpx and "▴" or "⋯", false, 1, function() ST.CPX[g] = not ST.CPX[g] end)
    add_tip(X(104), Y(103), X(124), Y(115), HELP_COL, { "COMP – ALL CONTROLS", "Shows all five knobs (MAKE-UP too); click again for the compact view." }, true)
  end
  if ST.mod_on(tr, fx, 10) and not cpx then
    local lw0 = LABEL_W; LABEL_W = 36
    pk(tr, fx, 11, 20, 144, 10, -60, 0, -10, 8, false, "THR", 1, T)
    pk(tr, fx, 12, 60, 144, 10, 1, 20, 2, 8, true, "RATIO", 2, T)
    pk(tr, fx, 46, 100, 144, 10, 0.05, 200, 10, 8, true, "ATK", 16, T)
    pk(tr, fx, 13, 140, 144, 10, 10, 4000, 300, 8, true, "REL", 3, T)
    LABEL_W = lw0
    ST.gr_bar(tr, L.find_fx(tr, L.FX.comp), 168)   -- drawn 12 units lower by the fold at 165 (1.101.288)
  elseif ST.mod_on(tr, fx, 10) then
    local lw0, kr0 = LABEL_W, KNOB_R; LABEL_W = 27; KNOB_R = ST.kbig(16.5, 19.6)
    pk(tr, fx, 11, 19, 146, 10, -60, 0, -10, 8, false, "THR", 1, T)          -- the same order as in the compact view
    pk(tr, fx, 12, 49.5, 146, 10, 1, 20, 2, 8, true, "RATIO", 2, T)
    pk(tr, fx, 46, 80, 146, 10, 0.05, 200, 10, 8, true, "ATK", 16, T)
    pk(tr, fx, 13, 110.5, 146, 10, 10, 4000, 300, 8, true, "REL", 3, T)
    pk(tr, fx, 15, 141, 146, 10, -12, 24, 0, 8, false, "GAIN", 1, T)
    LABEL_W, KNOB_R = lw0, kr0
  end

  local gcf = is_folder and G.find_ctrl(tr) or -1
  if gcf >= 0 then
    -- FOLDER: a gate helyén a folder busz-kompresszora (group-ként a benne lévő sávokra)
    card(4, 176, 156, 249, ST.mod_on(tr, gcf, G.S.c_in))
    header(176, W, "BUS COMP", 0.360, 0.470, 0.560, function() G.open_comp(tr) end)
    local BT = "Folder Bus"
    -- lépcsős értékek (arány / attack / release) a VU mellett, egymás alatt
    local function step_btn(v0, sidx, n, names, title)
      local v = math.floor((reaper.TrackFX_GetParam(tr, gcf, sidx - 1)) + 0.5)
      button(66, v0, 30, 13, names[v + 1] or "?", false, 1, function()
        reaper.TrackFX_SetParam(tr, gcf, sidx - 1, (v + 1) % n) end)
      add_tip(X(66), Y(v0), X(96), Y(v0 + 13), HELP_COL, { title, "Click to step through the values." }, true)
    end
    local bon = ST.mod_on(tr, gcf, G.S.c_in)
    if bon then
    step_btn(194, G.S.c_ratio, 3, { "2:1", "4:1", "10:1" }, "RATIO")
    step_btn(211, G.S.c_att, 6, { "0.1ms", "0.3ms", "1ms", "3ms", "10ms", "30ms" }, "ATTACK")
    step_btn(228, G.S.c_rel, 5, { "0.1s", "0.3s", "0.6s", "1.2s", "AUTO" }, "RELEASE")
    sc_button(tr, "bus", 100, 179, 24, 12)
    end
    pbtn(tr, gcf, G.S.c_in, ST.col_u(28), 179, 28, "IN", 1)
    if bon then
    local g = ST.gr_of(tr, L.find_fx(tr, G.COMP))
    local vx, vy, vw, vh = ST.vu(g, 5, 194, 58 * FLOW_HX, 47)
    bus_ctx = true
    -- két kisebb tekerő a szűk helyen, hogy ne folyjanak össze (értékív + felirat)
    local lw0, kr0 = LABEL_W, KNOB_R; LABEL_W = 30; KNOB_R = 14.4
    pk(tr, gcf, G.S.c_thr, 113, 224, 11, -60, 0, -10, 1, false, "THRESH", 13, BT, G.SPECIAL)
    pk(tr, gcf, G.S.c_mk, 146, 224, 11, -12, 24, 0, 1, false, "GAIN", 1, BT, G.SPECIAL)
    LABEL_W, KNOB_R = lw0, kr0
    add_tip(vx, vy, vx + vw, vy + vh, { 0.408, 0.745, 0.361 },
      { "FOLDER BUS COMPRESSOR", string.format("Gain reduction %s dB.", g and string.format("%.1f", g) or "–"),
        "This folder works as a group bus: everything routed into it",
        "(e.g. the outputs of a multichannel drum plugin) is glued here.",
        "Typical drum glue: 4:1, 30 ms attack, AUTO release, 2–4 dB GR.",
        "Click the header for the compressor's window, MIX / SC HPF / EQ on the Bus Channel panel." })
    end
    bus_ctx = false
  else
    bus_ctx = false
    card(4, 176, 156, 249, ST.mod_on(tr, fx, 4))
    ST.HDR_MOD = { tr = tr, name = L.FX.gate }
    header(176, W, "GATE", 0.18, 0.55, 0.28, function() L.open_module(tr, 104) end)
    pbtn(tr, fx, 4, ST.col_u(28), 179, 28, "IN", 1)
    -- five knobs, a real ATTACK instead of FAST ATTACK – as on the COMP row
    if ST.mod_on(tr, fx, 4) then
    local lw0, kr0 = LABEL_W, KNOB_R; LABEL_W = 27; KNOB_R = ST.kbig(16.5, 19.6)      -- five in a row: a little smaller, inside the card
    pk(tr, fx, 5, 19, 222, 10, -80, 0, -50, 2, false, "THR", 1, T)
    pk(tr, fx, 6, 49.5, 222, 10, 0, 40, 20, 2, false, "RANGE", 7, T)
    pk(tr, fx, 47, 80, 222, 10, 0.05, 50, 1.5, 2, true, "ATK", 17, T)
    pk(tr, fx, 7, 110.5, 222, 10, 0, 1000, 50, 2, false, "HOLD", 3, T)
    pk(tr, fx, 8, 141, 222, 10, 5, 4000, 200, 2, true, "REL", 3, T)
    LABEL_W, KNOB_R = lw0, kr0
    end
  end

  -- EQ: 1. sor HF + LF (polcok), 2. sor HMF, 3. sor LMF (gain – frekvencia – Q)
  card(4, 252, 156, 441, ST.mod_on(tr, fx, 16))
  ST.HDR_MOD = { tr = tr, name = L.FX.eq }
  header(252, W, "EQ", 0.700, 0.270, 0.190, function()
    L.open_module(tr, 105)   -- ReaEQ's window
  end)
  pbtn(tr, fx, 16, ST.col_u(28), 255, 28, "IN", 1)
  local eqx = ST.EQX[g]
  if ST.mod_on(tr, fx, 16) then
    button(104, 255, 20, 12, eqx and "▴" or "⋯", false, 1, function() ST.EQX[g] = not ST.EQX[g] end)
    add_tip(X(104), Y(255), X(124), Y(267), HELP_COL, { "EQ – ALL CONTROLS", "Opens the card with frequency and Q knobs for every band; click again for the compact view." }, true)
  end
  if ST.mod_on(tr, fx, 16) and not eqx then
    ST.eq_compact(tr, fx, T)
  elseif ST.mod_on(tr, fx, 16) then
  local kr0 = KNOB_R; KNOB_R = 15.2      -- three rows close together: the size before 1.101.459
  pk(tr, fx, 25, 20, 298, 11, -15, 15, 0, 3, false, "HF", 1, T)
  pk(tr, fx, 26, 60, 298, 10, 1500, 16000, 8000, 3, true, "FREQ", 0, T)
  pk(tr, fx, 17, 100, 298, 11, -15, 15, 0, 6, false, "LF", 1, T)
  pk(tr, fx, 18, 140, 298, 10, 30, 450, 100, 6, true, "FREQ", 0, T)
  pk(tr, fx, 22, 20, 356, 11, -15, 15, 0, 4, false, "HMF", 1, T)
  pk(tr, fx, 23, 60, 356, 10, 600, 7000, 2500, 4, true, "FREQ", 0, T)
  pk(tr, fx, 24, 100, 356, 7, 0.5, 3, 1, 4, true, "Q", 4, T)
  pk(tr, fx, 19, 20, 414, 11, -15, 15, 0, 5, false, "LMF", 1, T)
  pk(tr, fx, 20, 60, 414, 10, 200, 2500, 400, 5, true, "FREQ", 0, T)
  pk(tr, fx, 21, 100, 414, 7, 0.5, 3, 1, 5, true, "Q", 4, T)
  KNOB_R = kr0
  end
  KNOB_R = kr_big
  end

  card(4, 444, 156, 575, "screws")
  header(444, W, "AUX SENDS", 0.360, 0.470, 0.560, function() L.open_module(tr, 106) end)
  local pos = { {27, 490}, {80, 490}, {133, 490}, {27, 548}, {80, 548}, {133, 548} }
  for k = 1, 6 do
    local p = pos[k]
    local bt = A.bus(k, false)
    local bn = A.DEF[k]
    if bt then local _, n = reaper.GetTrackName(bt); if n and n ~= "" then bn = n end end
    -- egy kattintás egy kikapcsolt sendre: -10 dB, és a busz rögtön létrejön (a motor a szintváltozásra hozza létre);
    -- (2026-12-18 15:38: dupla kattintás = OFF sendnél -10 dB, bekapcsoltnál OFF; Alt+kattintás = érték beírása; jobb klikk = OFF)
    local sidx = 29 + k
    local kk = { p[1], p[2], 9, -60, 6, -60, k <= 4 and 0 or 5, false, "", 8, nil,
      get = function() return P(tr, fx, sidx) end,
      set = function(x) SETP(tr, fx, sidx, x) end,
      edit = function()
        if P(tr, fx, sidx) <= -59.9 then SETP(tr, fx, sidx, -10) else L.edit_param(tr, fx, sidx, T) end
      end,
      dbl = function() SETP(tr, fx, sidx, P(tr, fx, sidx) <= -59.9 and -10 or -60) end }
    if ST.CARDS_ON then
      kk[2] = k <= 3 and 487 or 548
      ST.send_knob(kk, bn, function() A.rename(k) end)
    else
    knob(kk)
    end
    if show_txt and not ST.CARDS_ON then
      local t = bn:upper():gsub("%s*BUS%s*$", ""):gsub("^GROUP%s*", "GRP ")
      rgb(0.08, 0.08, 0.09); font_small(); ctext_fit(X(p[1]), Y(p[2] - 24.4), t, S(50))
      add_hit(X(p[1] - 25), Y(p[2] - 32), X(p[1] + 25), Y(p[2] - 20), { type = "btn", click = function() A.rename(k) end })
    end
  end

  -- INSERTS: a láncon kívüli, a sávra tett pluginok (PRE = a strip előtt, POST = utána)
  local list = IN.list(tr)
  local _, cat = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
  cat = (cat or ""):match("^[^#]*")   -- "guitar#2" -> "guitar" (a # utáni rész a színszabály verziója)
  local moderow = false               -- the DIRECT / GUITAR CHAIN row: Guitar Chain archived 2026-12-18
  local maxrows = 5                   -- 5 insert slots (the guitar / bass mode row comes on top)
  local cos = IN.chain_os(tr)          -- REAPER's own FX-chain oversampling on this track (0 = off, 3 = 8x)
  -- the INSERTS card reaches down to the MIX card – no dark hole above it (2026-12-20)
  if ST.CARDS_ON then ST.card(X(4), Y(578), X(156), Y(768) - math.max(2, S(3)), "screws", math.floor(S(18) + 0.5)) end
  header(578, W, "INSERTS" .. (#list > maxrows and (" (" .. #list .. ")") or "") .. (cos > 0 and (" · " .. math.floor(2 ^ cos) .. "x") or ""), 0.55, 0.30, 0.70,
    function() reaper.TrackFX_Show(tr, list[1] and list[1].idx or fx, 1) end)
  local v0 = 596
  if moderow then
    -- guitar and bass: input DIRECT / GUITAR CHAIN (the bass octave pitch was removed on 2026-12-17)
    local opts = { { "direct", "DIRECT" }, { "chain", "GUITAR CHAIN" } }
    local cur = IN.amp_mode(tr)
    local tw = 0
    for _, o in ipairs(opts) do tw = tw + (o[3] or 1) end
    local bx = 4
    for _, o in ipairs(opts) do
      local bw = (W - 8 - 8) * (o[3] or 1) / tw
      button(bx, v0, bw, 11, o[2], cur == o[1], 1, function()
        IN.set_amp(tr, o[1])
      end)
      bx = bx + bw + 4
    end
    v0 = v0 + 15
  end
  local RP = ST.INSP[tr] or ST.ins_row(#list, is_folder)
  local RH = RP - ST.PGAP
  local kv = (RH - 11) / 2                                   -- the small keys sit in the middle of the row
  for i = 1, math.min(maxrows, #list) do
    local e = list[i]
    local v = v0 + (i - 1) * RP
    button(4, v + kv, 14, 11, "", e.enabled, 1, function() reaper.TrackFX_SetEnabled(tr, e.idx, not e.enabled) end)
    local x0, y0, x1, y1 = X(4) + S(18), Y(v), X(ST.col_u(26)) - S(3), Y(v + RH)
    -- Modern: dark pill like the name plates
    ST.glass(x0, y0, x1 - x0, y1 - y0)
    if show_txt then
      font_small()
      -- short name: "IYLAV – " and the plug-in type prefix take room the name needs
      local nm = (ST.short(e.name))
      local t = (e.pre and "PRE · " or "") .. nm
      gfx.setfont(2, "Arial", math.max(9, math.floor(9.7 * s * FSE() + 0.5)), string.byte("b"))
      while #t > 1 and gfx.measurestr(t) > x1 - x0 - S(6) do t = utf8_chop(t) end
      ST.lset(e.enabled and ST.LCD.on or ST.LCD.dim, e.enabled and 1 or 0.75)
      ltext(x0 + S(3), (y0 + y1) / 2, t)
    end
    -- click = swap it (the list, first item = its window) – an instrument opens its window at once (I.swap);
    -- drag = copy to another channel (Option = move; same channel = reorder)
    ST.pdc_tip(x0, y0, x1, y1, tr, e.idx, e.name)
    add_hit(x0, y0, x1, y1, { type = "insrow", tr = tr, idx = e.idx, name = e.name,
      click = function() ST.fx_click(tr, e.idx, gfx.mouse_cap) end, rclick = function() IN.row_menu(tr, e) end })
    ST.insdrop_rows[#ST.insdrop_rows + 1] = { tr = tr, y0 = y0, y1 = y1, idx = e.idx }
    button(ST.col_u(26), v + kv, 12, 11, "▲", false, 1, function() IN.move_ins(tr, e.idx, -1) end)
    button(ST.col_u(12), v + kv, 12, 11, "▼", false, 1, function() IN.move_ins(tr, e.idx, 1) end)
  end
  if #list < maxrows then
    local v = v0 + #list * RP
    ST.row_key(4, v, W - 8, RH, "+  PLUGIN", nil, false, 1, function() IN.add_menu(tr) end)
    if hits[#hits] and hits[#hits][5] then hits[#hits][5].rclick = function()
      local cl = IN.clip_label()
      gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
      if gfx.showmenu(cl and ("Paste plug-in: " .. cl) or "#Paste plug-in (copy one first: right-click a plug-in > Copy plug-in)") == 1 then IN.paste_fx(tr, nil) end
    end end
  end
  -- drop zone for dragged plug-ins: the whole INSERTS area of this channel
  ST.insdrop[#ST.insdrop + 1] = { tr = tr, x0 = X(4), y0 = Y(v0 - 2), x1 = X(W - 4), y1 = Y(v0 + maxrows * RP + 2) }
  -- a folder nevének helye: a + PLUGIN (vagy az utolsó insert) és a MIX / IN 1 sor között
  do
    local used = v0 + math.min(maxrows, #list) * RP + (#list < maxrows and RP or 0)
    if is_folder then ST.fold_lbl[tr] = { Y(used), Y(766) } end
  end

  mixer_part(tr, W, false, fx)
end

-- ======================================================================= AUX return oszlop
-- REVERB / DELAY busz: a plugin paraméterei; GROUP busz: a Group Bus panel bus comp-ja
local FXKNOBS = {
  reaverbate = { {"^wet", "WET"}, {"room", "ROOM"}, {"damp", "DAMP"}, {"width", "WIDTH"},
                 {"delay", "PRE-DLY"}, {"lo.*pass", "LPF"}, {"hi.*pass", "HPF"} },
  readelay   = { {"^wet", "WET"}, {"length.*time", "TIME"}, {"length.*mus", "MUSICAL"}, {"feedback", "FEEDBK"},
                 {"lo.*pass", "LPF"}, {"hi.*pass", "HPF"}, {"width", "WIDTH"}, {"volume", "LEVEL"} },
}

local function find_plugin(tr)
  local i = IN.bus_fx(tr)
  if i < 0 then return nil end
  local _, n = reaper.TrackFX_GetFXName(tr, i, "")
  local l = (n or ""):lower()
  if l:find("reaverbate", 1, true) then return i, "reaverbate", "REAVERBATE" end
  if l:find("readelay", 1, true) then return i, "readelay", "READELAY" end
  return i, nil, IN.fx_name(tr, i):upper()
end

-- plug-in values on the strip panels are read at most ~5 times a second (cached): reading a JSFX's parameters takes the
-- plug-in's lock, and doing it for every knob of every strip on every frame stalled the audio (British styles, 2026-12-17)
ST.PC = ST.PC or {}
function ST.pcache(tr, fx, p)
  local key = tostring(tr) .. ":" .. fx .. ":" .. p
  local c, now = ST.PC[key], reaper.time_precise()
  if not c or now - c.t > 0.2 then
    local _, t = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
    local pn = c and c.pn
    if not pn then _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "") end
    c = { t = now + math.random() * 0.05, v = reaper.TrackFX_GetParamNormalized(tr, fx, p), f = t, pn = pn }
    ST.PC[key] = c
  end
  return c
end
local function fx_knob(tr, fx, p, u, v, r, label, slot, col, compact)
  local pn = ST.pcache(tr, fx, p).pn
  knob({ u, v, r, 0, 1, nil, col or 5, false, label, 0,
    rclick = slot and function() IN.knob_assign_menu(tr, fx, slot) end or nil,
    dflt = function() return IN.fx_default(tr, fx, p) end,
    get = function() return ST.pcache(tr, fx, p).v end,
    set = function(x) reaper.TrackFX_SetParamNormalized(tr, fx, p, x); ST.PC[tostring(tr) .. ":" .. fx .. ":" .. p] = nil end,
    fmtf = function()
      local t = ST.pcache(tr, fx, p).f
      if compact then return IN.compact_value(t) end
      t = t or ""; return (utf8.len(t) or 0) > 7 and t:sub(1, utf8.offset(t, 8) - 1) or t
    end,
    edit = function()
      local _, cur = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
      local _, nm = reaper.GetTrackName(tr)
      local ok, txt = reaper.GetUserInputs(TITLE .. " – " .. nm, 1, (pn or label):gsub(",", " ") .. ":,extrawidth=40", cur or "")
      if not ok then return end
      local x, word = L.parse_input(txt)
      if word == "off" or word == "full" then return end
      if x then L.set_value(tr, fx, p, x) end
    end })
end

-- EQ + DE-ESSER a Bus Channel panelről (minden AUX buszon), y0-tól lefelé
local function bus_eq_ds(tr, gc, y, T)
  local W = 160   -- design units; the wider column comes from FLOW_HX (W_AUX / 160)
  local function gk(sidx, u, v, r, mn, mx, def, col, lg, label, f)
    pk(tr, gc, sidx, u, v, r, mn, mx, def, col, lg, label, f, T, G.SPECIAL)
  end
  header(y, W, "EQ", 0.700, 0.270, 0.190, function() G.open_eq(tr) end)
  pbtn(tr, gc, G.S.eq_in, 128, y + 3, 28, "IN", 1)
  if ST.mod_on(tr, gc, G.S.eq_in) then
  gk(G.S.hf_g,  20, y + 46, 11, -12, 12, 0, 3, false, "HF", 1)
  gk(G.S.hf_f,  60, y + 46, 10, 2000, 16000, 8000, 3, true, "FREQ", 0)
  gk(G.S.lf_g, 100, y + 46, 11, -12, 12, 0, 6, false, "LF", 1)
  gk(G.S.lf_f, 140, y + 46, 10, 20, 400, 100, 6, true, "FREQ", 0)
  gk(G.S.mid_g, 20, y + 104, 11, -12, 12, 0, 4, false, "MID", 1)
  gk(G.S.mid_f, 60, y + 104, 10, 200, 6000, 1000, 4, true, "FREQ", 0)
  gk(G.S.mid_q, 100, y + 104, 7, 0.3, 3, 0.8, 4, true, "Q", 4)
  gk(G.S.hpf,  140, y + 104, 10, 10, 250, 30, 0, true, "HPF", 5)
  end
  local d = y + 134
  header(d, W, "DE-ESS", 0.85, 0.65, 0.20, function() G.open_deesser(tr) end)
  pbtn(tr, gc, G.S.ds_in, 128, d + 3, 28, "IN", 3)
  if ST.mod_on(tr, gc, G.S.ds_in) then
  gk(G.S.ds_freq, 20, d + 46, 11, 2000, 12000, 6000, 3, true, "FREQ", 0)
  gk(G.S.ds_thr,  60, d + 46, 11, -60, 0, -20, 3, false, "THRESH", 1)
  end
end

-- the AUX buses fold like the strips (1.101.408): a module that is OFF keeps only its header and the cards below it move
-- up; the room collects under the last card, the MIX part stays where it is. Air between headers and knobs as on the strips.
ST.AUXST = {}
function ST.aux_stretch(c, base)
  local gc = c.gc
  if not gc then return base end
  local group = c.k <= 4
  if not group and not find_plugin(c.tr) then return base end
  local co, eo, so = ST.mod_on(c.tr, gc, G.S.c_in), ST.mod_on(c.tr, gc, G.S.eq_in), ST.mod_on(c.tr, gc, G.S.ds_in)
  local key = (group and "g" or "f") .. (co and 1 or 0) .. (eo and 1 or 0) .. (so and 1 or 0)
  local e = ST.AUXST[key]
  local function need(b) ST.AUXB = math.max(ST.AUXB or 0, b) end       -- how far down a bus reaches (limits ST.FOLD_U)
  if e and e.base == base then need(e.b); return e.t end
  local A_ = ST.AIR + 4                                    -- 4 more over and 4 under every row (1.101.465)
  local t, sum = {}, 0
  local function add(v, d) t[#t + 1] = { v, d }; sum = sum + d end
  local y, cend = 256, 180                                  -- the EQ header, the COMP header
  if group then y, cend = 236, 44 else add(70, A_); add(125, 12); add(160, 4) end
  if not co then add(cend + 25, -(y - cend - 22)) elseif group then add(130, 4); add(178, 12); add(215, 4) else add(cend + 25, A_); add(240, 4) end
  if eo then add(y + 25, A_); add(y + 76, 12); add(y + 112, 4) else add(y + 25, -112) end
  if so then add(y + 159, A_); add(y + 194, 4) elseif not group then add(y + 159, -58) end
  local b = (group and 452 or 536) + sum; need(b)
  add(759, -sum)
  for _, b in ipairs(base or {}) do t[#t + 1] = { b[1], b[2] } end
  table.sort(t, function(p1, p2) return p1[1] < p2[1] end)
  ST.AUXST[key] = { base = base, t = t, b = b }
  return t
end

local function draw_aux(tr, k)   -- as big as the narrower column allows (ST.aux_stretch gives the rows their room)
  local kr0 = KNOB_R; KNOB_R = 20.2; ST.draw_aux0(tr, k); KNOB_R = kr0
end
function ST.draw_aux0(tr, k)
  local W = 160   -- design units; the wider column comes from FLOW_HX (W_AUX / 160)
  bus_ctx = true
  local _, nm = reaper.GetTrackName(tr)
  name_plate(W, nm, tr, function() select_track(tr) end, "aux bus", { 0.47, 0.495, 0.37 })
  header(24, W, "AUX " .. k, 0.360, 0.470, 0.560, function() reaper.TrackFX_Show(tr, 0, 1) end)

  local gc = G.find_ctrl(tr)
  local T = "Bus Channel"
  local fx, kind, title
  if k >= 5 then fx, kind, title = find_plugin(tr) end
  if gc >= 0 and fx == gc then fx = nil end
  local function gk(sidx, u, v, r, mn, mx, def, col, lg, label, f, stepped)
    pk(tr, gc, sidx, u, v, r, mn, mx, def, col, lg, label, f, T, G.SPECIAL, stepped)
  end

  if gc >= 0 and k <= 4 then
    -- GROUP busz: bus compressor + EQ + de-esser
    header(44, W, "COMP", 0.360, 0.470, 0.560, function() G.open_comp(tr) end)
    local con = ST.mod_on(tr, gc, G.S.c_in)
    if con then sc_button(tr, "bus", 98, 47, 26, 12) end
    pbtn(tr, gc, G.S.c_in, 128, 47, 28, "IN", 1)
    if con then
    local gv = ST.gr_of(tr, L.find_fx(tr, G.COMP))
    local vx, vy, vw, vh = ST.vu(gv, 80 - 55 / FLOW_HX, 64, 110, 50)
    add_tip(vx, vy, vx + vw, vy + vh, { 0.408, 0.745, 0.361 }, { "GROUP BUS COMPRESSOR", string.format("Gain reduction %s dB.", gv and string.format("%.1f", gv) or "–") })
    gk(G.S.c_thr, 20, 148, 10, -60, 0, -10, 1, false, "THRESH", 13)
    gk(G.S.c_mk, 60, 148, 10, -12, 24, 0, 1, false, "GAIN", 1)
    gk(G.S.c_sc, 100, 148, 9, 20, 500, 20, 0, true, "SC HPF", 14)
    gk(G.S.c_mix, 140, 148, 10, 0, 100, 100, 0, false, "MIX", 12)
    gk(G.S.c_ratio, 20, 206, 10, 0, 2, 0, 1, false, "RATIO", 9, true)
    gk(G.S.c_att, 60, 206, 10, 0, 5, 5, 1, false, "ATTACK", 10, true)
    gk(G.S.c_rel, 100, 206, 10, 0, 4, 4, 1, false, "RELEASE", 11, true)
    end
    bus_eq_ds(tr, gc, 236, T)
  elseif k >= 5 and not fx then
    -- REVERB / DELAY busz effekt nélkül: választás
    button(8, 50, W - 16, 16, k == 5 and "+ REVERB" or "+ DELAY", false, 1,
      function() IN.bus_fx_menu(tr, nil, k == 5 and "reverb" or "delay") end)
  elseif fx then
    -- REVERB / DELAY busz: a plugin paraméterei, alatta comp (kapcsoló) + EQ + de-esser
    local bk = (k == 5 and "reverb") or "delay"
    if show_txt then
      font_small()
      while #title > 1 and gfx.measurestr(title) > S(100) do title = utf8_chop(title) end
    end
    header(44, W, title, 0.360, 0.470, 0.560, function() L.toggle_window(tr, fx) end)
    cur_section = (kind == "reaverbate" and "REAVERBATE") or (kind == "readelay" and "READELAY") or title
    button(136, 47, 20, 12, "⇄", false, 1, function() IN.bus_fx_menu(tr, fx, bk) end)
    add_tip(X(136), Y(47), X(156), Y(59), HELP_COL,
      { bk == "reverb" and "CHOOSE THE REVERB" or "CHOOSE THE DELAY",
        bk == "reverb" and "ReaVerbate – or another plug-in of yours."
          or "ReaDelay – or another plug-in of yours.",
        "The knobs below always follow the plugin that is loaded." }, true)
    local list = {}
    if kind then
      for _, d in ipairs(FXKNOBS[kind]) do
        local p = L.param(tr, fx, d[1])
        if p then list[#list + 1] = { p, d[2] } end
      end
    else
      -- bármilyen más plugin: a paraméternevek alapján kiosztott tekerők (MIX, DECAY, SIZE, ...)
      list = IN.auto_knobs(tr, fx, bk, 8)
    end
    if not reaper.TrackFX_GetEnabled(tr, fx) then list = {} end   -- bypassed (e.g. CONSOLE OFF): no knobs (2026-12-19)
    for i, d in ipairs(list) do
      if i > 8 then break end
      local col = (i - 1) % 4
      local row = math.floor((i - 1) / 4)
      fx_knob(tr, fx, d[1], 20 + col * 40, 90 + row * 58, 10, d[2], (not kind) and i or nil)
    end
    if gc >= 0 then
      header(180, W, "COMP", 0.360, 0.470, 0.560, function() G.open_comp(tr) end)
      pbtn(tr, gc, G.S.c_in, 128, 183, 28, "IN", 1)
      if ST.mod_on(tr, gc, G.S.c_in) then
      gk(G.S.c_thr, 20, 226, 11, -60, 0, -10, 1, false, "THRESH", 13)
      gk(G.S.c_mk, 60, 226, 11, -12, 24, 0, 1, false, "MAKEUP", 1)
      gk(G.S.c_mix, 100, 226, 10, 0, 100, 100, 0, false, "MIX", 12)
      end
      bus_eq_ds(tr, gc, 256, T)
    end
    -- EXTRA FX: további pluginek a buszon (bármi: másik reverb, delay, chorus, ...)
    local extra = IN.list(tr, fx)
    header(470, W, "EXTRA FX", 0.55, 0.30, 0.70, nil)
    for i = 1, math.min(3, #extra) do
      local e = extra[i]
      local v = 488 + (i - 1) * ST.PROW
      button(4, v + 3, 12, 11, "", e.enabled, 1, function() reaper.TrackFX_SetEnabled(tr, e.idx, not e.enabled) end)
      local x0, y0, x1, y1 = X(4) + S(16), Y(v), X(W - 4), Y(v + ST.PROW - ST.PGAP)
      ST.glass(x0, y0, x1 - x0, y1 - y0)
      if show_txt then
        font_small()
        local t = e.name
        while #t > 1 and gfx.measurestr(t) > x1 - x0 - S(4) do t = utf8_chop(t) end
        ST.lset(e.enabled and ST.LCD.on or ST.LCD.dim, e.enabled and 1 or 0.75)
        no_flip = true; ltext(x0 + S(2), (y0 + y1) / 2, t); no_flip = false
      end
      ST.pdc_tip(x0, y0, x1, y1, tr, e.idx, e.name)
      add_hit(x0, y0, x1, y1, { type = "btn", click = function() ST.fx_click(tr, e.idx, gfx.mouse_cap) end,
        rclick = function() IN.row_menu(tr, e) end })
    end
    if #extra < 3 then
      ST.row_key(4, 488 + #extra * ST.PROW, W - 8, ST.PROW - ST.PGAP, "+  PLUGIN", nil, false, 1, function() IN.add_menu(tr) end)
    end
  elseif show_txt then
    font_small(); rgb(0.25, 0.25, 0.27); ctext(X(W / 2), Y(320), "RETURN")
  end
  mixer_part(tr, W, false, nil, true)
end

-- ======================================================================= preset-sáv (minden csatorna fölött)
-- LCD-kijelző a betöltött preset nevével (* = azóta módosítva). Kattintás = preset-menü
-- (gyári / saját presetek, mentés, felülírás, törlés), ◂ ▸ = léptetés.
local function preset_bar(c)
  local w = c.w
  local d0 = -0.05 / math.max(1, S(PB))
  gfx.set(0.095, 0.10, 0.115); gfx.rect(X(0), Y(0), S(w), S(PB), 1)

  rgb(1, 1, 1, 0.10); line(X(0), Y(0), X(w) - 1, Y(0))
  local kind = (c.kind == "strip" and "strip") or (c.kind == "master" and "master") or (c.kind == "aux" and c.gc and c.bkind) or nil
  local fx = c.kind == "aux" and c.gc or c.fx
  -- LCD ablak
  local lx, ly, lw, lh = X(16), Y(3), S(w - 32), S(PB - 6)
  ST.glass(lx, ly, lw, lh)
  if not kind then
    if show_txt then font_small(); ST.lset(ST.LCD.dim); no_flip = true; ctext(lx + lw / 2, ly + lh / 2, "—"); no_flip = false end
    return
  end
  -- REVERB / DELAY busz más pluginnel: a plugin SAJÁT presetjei
  if c.kind == "aux" and (c.bkind == "reverb" or c.bkind == "delay") then
    local bfx = IN.bus_fx(c.tr)
    if bfx >= 0 and not IN.is_rea_busfx(c.tr, bfx) then
      local nm, mod = IN.plugin_preset_name(c.tr, bfx)
      local txt = (nm or "– plugin preset –") .. (nm and mod and " *" or "")
      if show_txt then
        font_small()
        while #txt > 1 and gfx.measurestr(txt) > lw - S(4) do txt = utf8_chop(txt) end
        ST.lset(nm and ST.LCD.on or ST.LCD.dim); no_flip = true; ctext(lx + lw / 2, ly + lh / 2, txt); no_flip = false
      end
      add_hit(lx, ly, lx + lw, ly + lh, { type = "btn", click = function() IN.plugin_preset_menu(c.tr, bfx) end })
      add_tip(lx, ly, lx + lw, ly + lh, { 0.561, 0.690, 0.800 },
        { "PLUGIN PRESETS", "The presets of the loaded plugin itself (light blue = the plugin's own list).",
          "Click = list, arrows = previous / next. The mix-style presets work with ReaVerbate / ReaDelay." }, true)
      local function parrow(u, dir)
        local ax, ay = X(u), Y(PB / 2)
        local r = S(3.5)
        rgb(0.85, 0.85, 0.85)
        gfx.triangle(ax - dir * r * 0.6, ay - r, ax - dir * r * 0.6, ay + r, ax + dir * r * 0.8, ay)
        add_hit(ax - S(7), Y(1), ax + S(7), Y(PB - 1), { type = "btn", click = function()
          reaper.TrackFX_NavigatePresets(c.tr, bfx, dir) end })
        add_tip(ax - S(7), Y(1), ax + S(7), Y(PB - 1), HELP_COL, HL.TIPS[dir < 0 and "PRESET:PREV" or "PRESET:NEXT"], true)
      end
      parrow(8, -1); parrow(w - 8, 1)
      return
    end
  end
  -- folder sáv: a kijelző két részre oszlik – STRIP preset (bal) és FOLDER BUS preset (jobb)
  local gcf = (c.kind == "strip" and c.folder) and G.find_ctrl(c.tr) or -1
  local function lcd_text(x0, w0, kd, fxi, prefix)
    local cur = PR.current(c.tr, kd)
    local txt = prefix .. (cur or "– preset –")
    if cur and PR.modified(c.tr, fxi, kd) then txt = txt .. " *" end
    if show_txt then
      font_small()
      while #txt > 1 and gfx.measurestr(txt) > w0 - S(4) do txt = utf8_chop(txt) end
      ST.lset(cur and ST.LCD.on or ST.LCD.dim)
      no_flip = true; ctext(x0 + w0 / 2, ly + lh / 2, txt); no_flip = false
    end
    add_hit(x0, ly, x0 + w0, ly + lh, { type = "btn", click = function() PR.menu(c.tr, fxi, kd) end })
    if kd ~= "folder" then add_tip(x0, ly, x0 + w0, ly + lh, HELP_COL, HL.TIPS["PRESET:LIST"], true) end
  end
  if gcf >= 0 then
    local half = lw / 2
    lcd_text(lx, half, kind, fx, "S: ")
    ST.lset(ST.LCD.dim, 0.6); line(lx + half, ly + S(2), lx + half, ly + lh - S(2))
    lcd_text(lx + half, half, "folder", gcf, "B: ")
    add_tip(lx + half, ly, lx + lw, ly + lh, { 1.0, 0.68, 0.18 },
      { "FOLDER BUS PRESET", "Left: Clean Strip preset of the folder track.",
        "Right: preset of the folder's bus compressor / EQ (group processing).",
        "The mix-style banks contain Drum / Bass / Guitar / Vocal / Synth Group presets." })
  else
    lcd_text(lx, lw, kind, fx, "")
  end
  -- nyilak
  local function arrow(u, dir)
    local ax, ay = X(u), Y(PB / 2)
    local r = S(3.5)
    rgb(0.85, 0.85, 0.85)
    gfx.triangle(ax - dir * r * 0.6, ay - r, ax - dir * r * 0.6, ay + r, ax + dir * r * 0.8, ay)
    add_hit(ax - S(7), Y(1), ax + S(7), Y(PB - 1), { type = "btn", click = function() PR.step(c.tr, fx, kind, dir) end })
    add_tip(ax - S(7), Y(1), ax + S(7), Y(PB - 1), HELP_COL, HL.TIPS[dir < 0 and "PRESET:PREV" or "PRESET:NEXT"], true)
  end
  arrow(8, -1); arrow(w - 8, 1)
end

-- ======================================================================= AUX RETURN oszlop (mind a 6 busz sorban)
-- Ugyanaz, mint a stripek jobb oldali AUX RETURN sávja: névtábla (átnevezés), szint-tekerő
-- (kattintás = MUTE / MUTE OFF), MUTE gomb. A még nem létező busz itt is létrehozható (+ ADD).
-- "+ ADD TRACK" oszlop az utolsó sáv után (üres projektben is kéznél van)
local function draw_addtrack(w)
  STRETCH = nil
  local x0, y0, x1, y1 = X(5), Y(12), X(w - 5), Y(H_UNITS - PB - 24)
  local hov = gfx.mouse_x >= x0 and gfx.mouse_x <= x1 and gfx.mouse_y >= y0 and gfx.mouse_y <= y1
  local d = -0.08 / math.max(1, y1 - y0)
  gfx.gradrect(x0, y0, x1 - x0, y1 - y0, hov and 0.19 or 0.15, hov and 0.19 or 0.15, hov and 0.20 or 0.16, 1, 0, 0, 0, 0, d, d, d, 0)
  -- szaggatott keret
  rgb(1.0, 0.68, 0.18, hov and 0.95 or 0.55)
  local dash = math.max(3, S(6))
  for xx = x0, x1, dash * 2 do gfx.line(xx, y0, math.min(x1, xx + dash), y0, 1); gfx.line(xx, y1, math.min(x1, xx + dash), y1, 1) end
  for yy = y0, y1, dash * 2 do gfx.line(x0, yy, x0, math.min(y1, yy + dash), 1); gfx.line(x1, yy, x1, math.min(y1, yy + dash), 1) end
  -- nagy plusz egy kör közepén
  local cxm, cym, r = (x0 + x1) / 2, Y(110), S(17)
  rgb(1.0, 0.68, 0.18, hov and 1 or 0.85); circ(cxm, cym, r, true)
  rgb(0.10, 0.10, 0.11)
  local t = math.max(2, S(3.2))
  rect(cxm - r * 0.55, cym - t / 2, r * 1.1, t); rect(cxm - t / 2, cym - r * 0.55, t, r * 1.1)
  if show_txt then
    gfx.setfont(2, "Arial", math.max(9, math.floor(11 * s * FSE() + 0.5)), string.byte("b"))
    rgb(1.0, 0.70, 0.20, hov and 1 or 0.9)
    local hu = ST.LG.lang() == "hu"
    ctext(cxm, Y(146), hu and "ÚJ" or "ADD"); ctext(cxm, Y(162), hu and "SÁV" or "TRACK")
    font_small(); rgb(0.88, 0.88, 0.86, 0.75)
    local yy = Y(194)
    for _, l in ipairs(hu and { "mono", "sztereó", "MIDI +", "hangszer" } or { "mono", "stereo", "MIDI +", "instrument" }) do ctext(cxm, yy, l); yy = yy + S(14) end
  end
  add_hit(x0, y0, x1, y1, { type = "btn", click = function() TK.add_menu() end })
  add_tip(x0, y0, x1, y1, HELP_COL, { "ADD TRACK", "Mono audio, stereo audio, or a MIDI track with a software instrument.",
    "The new track goes after the selected one and gets a Clean Strip automatically." }, true)
end

local function draw_aux_returns()
  local W = W_AUXCOL
  -- modern: a teal tab like the aux buses, and every return on its own card (the target picture, 2026-12-20)
  name_plate(W, "", nil, nil, "aux return", { 0.47, 0.495, 0.37 })
  for k = 1, A.N do
    local y = 30 + (k - 1) * 108
    local bt = A.bus(k, false)
    if ST.CARDS_ON then ST.card(X(3), Y(y - 2), X(W - 3), Y(y + 100), bt ~= nil, math.floor(S(18) + 0.5)) end
    header(y, W, "AUX " .. k, 0.561, 0.769, 0.529, bt and function() reaper.SetOnlyTrackSelected(bt) end or nil)
    if bt then add_tip(X(4), Y(y + 3), X(W - 4), Y(y + 15), HELP_COL, { "AUX " .. k, "Click = selects this bus." }, true) end   -- not a window, as the other titles
    -- névtábla
    local nm = A.DEF[k]
    if bt then local _, n2 = reaper.GetTrackName(bt); if n2 and n2 ~= "" then nm = n2 end end
    -- Modern: dark pill like the other name plates
    gfx.set(0.16, 0.17, 0.20); ST.rbox(X(6), Y(y + 21), S(W - 12), S(12), S(6))
    if show_txt then
      font_small()
      local t = nm
      -- a long name gets a smaller font first, then is cut
      local fs = 7.5
      while fs > 5 and gfx.measurestr(t) > S(W - 12) do
        fs = fs - 0.5; gfx.setfont(2, "Arial", math.max(6, math.floor(fs * s * FSE() + 0.5)), string.byte("b"))
      end
      while #t > 1 and gfx.measurestr(t) > S(W - 12) do t = utf8_chop(t) end
      if bt then gfx.set(0.94, 0.94, 0.96) else gfx.set(0.50, 0.50, 0.53) end
      no_flip = true; ctext(X(W / 2), Y(y + 27), t); no_flip = false
    end
    add_hit(X(5), Y(y + 20), X(W - 5), Y(y + 34), { type = "btn", click = function() A.rename(k) end })
    add_tip(X(5), Y(y + 20), X(W - 5), Y(y + 34), HELP_COL, { A.DEF[k], HL.TIPS["SEND:NAME"][2] }, true)
    if bt then
      local mute = reaper.GetMediaTrackInfo_Value(bt, "B_MUTE") > 0.5
      local function tmute() reaper.SetMediaTrackInfo_Value(bt, "B_MUTE", mute and 0 or 1) end
      knob({ 26, y + 64, 15, -60, 12, 0, mute and 3 or (k <= 4 and 0 or 5), false, "", 0,
        get = function()
          local v = reaper.GetMediaTrackInfo_Value(bt, "D_VOL")
          return v <= 0.001 and -60 or math.max(-60, 20 * math.log(v, 10))
        end,
        set = function(d) reaper.SetMediaTrackInfo_Value(bt, "D_VOL", d <= -59.9 and 0 or 10 ^ (d / 20)) end,
        edit = tmute,
        fmtf = function(d) return mute and "MUTE" or (d <= -59.9 and "-inf" or string.format("%+.1f", d)) end })
      button(50, y + 50, 28, 12, "MUTE", mute, 2, tmute)
      button(50, y + 66, 28, 12, "FX", false, 1, function() reaper.TrackFX_Show(bt, 0, 1) end)
    else
      button(14, y + 52, W - 28, 16, "+ ADD", false, 1, function() A.bus(k, true) end)
    end
  end
end

-- ======================================================================= STREAMING METER (master, a limiter alatt)
-- A Console Meter (Console_Meter.jsfx, a master lánc végén) méréseit mutatja; minden doboz zöld / sárga /
-- piros, fölé víve magyarázat és javaslat jelenik meg.
local SM = { alive_c = -1, alive_t = 0 }

local function meter_box(u, v, w, h, label, value, col, lines)
  local x, y, ww, hh = X(u), Y(v), X(u + w) - X(u), S(h)
  rgb(0, 0, 0, 0.5); rect(x - 1, y - 1, ww + 2, hh + 2)
  gfx.gradrect(x, y, ww, hh, 0.05, 0.05, 0.06, 1, 0, 0, 0, 0, 0.02 / math.max(1, hh), 0.02 / math.max(1, hh), 0, 0)
  rgb(col[1], col[2], col[3]); rect(x, y, S(3), hh)
  if show_txt then
    gfx.setfont(2, "Arial", math.max(7, math.floor(7 * s * FSE() + 0.5)), string.byte("b"))
    rgb(col[1], col[2], col[3], 0.8); gfx.x, gfx.y = x + S(6), y + S(2); gfx.drawstr(label)
    gfx.setfont(3, "Arial", math.max(10, math.floor(11.5 * s * FSE() + 0.5)), string.byte("b"))
    rgb(col[1], col[2], col[3]); local tw = gfx.measurestr(value)
    gfx.x, gfx.y = x + ww - tw - S(4), y + hh - S(13 * math.min(1.3, FS)); gfx.drawstr(value)
    font_small()
  end
  rgb(1, 1, 1, 0.05); rect(x, y, ww, hh * 0.4)
  add_tip(x, y, x + ww, y + hh, col, lines)
end

local function streaming_meter(tr, W, grf)
  -- modern: the numbers live in the METERING card (2026-12-20); here only the Console Meter is kept in place
  local now = reaper.time_precise()
  local c = reaper.gmem_read(3107)
  if c ~= SM.alive_c then SM.alive_c = c; SM.alive_t = now end
  local alive = now - SM.alive_t < 2
  if alive then SM.seen = true end
  local M_, S_, I_ = reaper.gmem_read(3100), reaper.gmem_read(3101), reaper.gmem_read(3102)
  local TP, CORR, T = reaper.gmem_read(3103), reaper.gmem_read(3105), reaper.gmem_read(3106)
  local playing = (reaper.GetPlayState() & 1) == 1

  -- a Console Meter a master lánc végén: ha hiányzik, a Console maga teszi fel (munkamenetenként egyszer)
  local ai = L.console_meter(tr)
  if ai < 0 and not SM.tried then
    SM.tried = true
    reaper.Undo_BeginBlock()
    ai = L.add_console_meter(tr)
    reaper.Undo_EndBlock("Master Channel: add Console Meter", -1)
  end
  if ai < 0 then
    local f = reaper.GetResourcePath() .. "/Effects/Console_Meter.jsfx"
    meter_box(4, 612, 162, 28, "CONSOLE METER", "missing", BAD,
      reaper.file_exists(f) and
      { "CONSOLE METER MISSING", "The meter could not be added to the master chain.",
        "Add 'JS: IYLAV – Console Meter' to the very end of the master FX chain." } or
      { "CONSOLE METER MISSING", "Console_Meter.jsfx is not in the REAPER Effects folder.",
        "Copy the new files to Scripts/Console and run Console_Install.lua again." })
    return
  end
  if not reaper.TrackFX_GetEnabled(tr, ai) then
    meter_box(4, 612, 162, 28, "CONSOLE METER", "bypassed", WARN,
      { "CONSOLE METER BYPASSED", "The Console Meter at the end of the master chain is bypassed.",
        "Click here to switch it on." })
    add_hit(X(4), Y(612), X(166), Y(640), { type = "btn", click = function() reaper.TrackFX_SetEnabled(tr, ai, true) end })
    return
  end
  -- ha lejátszás közben sem jelez, egyszer újratölti (a lemezen lévő, esetleg frissített fájlból fordul újra)
  if not alive and playing then
    SM.dead_since = SM.dead_since or now
    if now - SM.dead_since > 5 and not SM.reloaded then
      SM.reloaded = true
      reaper.Undo_BeginBlock()
      reaper.TrackFX_Delete(tr, ai)
      L.add_console_meter(tr)
      reaper.Undo_EndBlock("Master Channel: reload Console Meter", -1)
    end
  else
    SM.dead_since = nil
  end
  -- stopped after it has measured: the meters keep their last values; "waiting for audio" only before the first audio or while playing
  return
end

-- ======================================================================= master oszlop
-- ======================================================================= MASTER: AUTOMATA KALIBRÁCIÓ
-- Cél (integrált hangosság + true peak plafon) a szolgáltatók specifikációja szerint.
-- CALIBRATE measures with REAPER (offline render, the default since 1.101.483); REAL TIME plays the song through and takes the
-- Console Meter's BS.1770 values. Both give the same result (tools/sim/reaper/loud_measure.lua). Utána a
-- limiter küszöbét / plafonját és szükség esetén a master fadert úgy állítja, hogy a cél teljesüljön.
CAL_TARGETS_TMP = {
  { id = "hires",   label = "HI-RES",  lufs = -16, tp = -1, info = "Hi-Res master (AES TD1008, music: -16 LUFS, -1 dBTP)" },
  { id = "spotify", label = "SPOTIFY", lufs = -14, tp = -1, info = "Spotify (-14 LUFS, -1 dBTP)" },
  { id = "apple",   label = "APPLE",   lufs = -16, tp = -1, info = "Apple Music (-16 LUFS, -1 dBTP)" },
  { id = "youtube", label = "YOUTUBE", lufs = -14, tp = -1, info = "YouTube (-14 LUFS, -1 dBTP)" },
}
local CAL = { phase = "idle", target = reaper.GetExtState("Console", "cal_target"), msg = "", t0 = 0, targets = CAL_TARGETS_TMP }
CAL_TARGETS_TMP = nil
ST.CAL = CAL   -- the Mix Advisor reads the platform target and starts CALIBRATE (1.101.253)
if CAL.target == "" then CAL.target = "spotify" end
function CAL.cur()
  for _, t in ipairs(CAL.targets) do if t.id == CAL.target then return t end end
  return CAL.targets[2]
end

-- the part of the project that sounds: from the first to the last item that is not muted (not the empty end of the project)
function CAL.song()
  local a, b = math.huge, 0
  local solo = reaper.AnyTrackSolo and reaper.AnyTrackSolo(0)
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    if reaper.GetMediaTrackInfo_Value(t, "B_MUTE") < 0.5 and (not solo or reaper.GetMediaTrackInfo_Value(t, "I_SOLO") > 0) then
      for k = 0, reaper.CountTrackMediaItems(t) - 1 do
        local it = reaper.GetTrackMediaItem(t, k)
        if reaper.GetMediaItemInfo_Value(it, "B_MUTE") < 0.5 then
          local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
          a = math.min(a, p); b = math.max(b, p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH"))
        end
      end
    end
  end
  local len = reaper.GetProjectLength(0)
  if b <= 0 then return 0, len end
  return math.max(0, a), math.min(len, b + 1)
end
function CAL.left()
  local d = math.max(0, (CAL.to or 0) - reaper.GetPlayPosition())
  return string.format("%d:%02d left", d // 60, math.floor(d % 60))
end
function CAL.fail(en, hu)
  CAL.phase = "idle"; CAL.msg = en; CAL.err = en; CAL.err_hu = hu; CAL.done_t = reaper.time_precise(); CAL.short = nil
end

function CAL.start_play(tr, fx)
  CAL.phase = "measure"; CAL.tr = tr; CAL.fx = fx; CAL.t0 = reaper.time_precise(); CAL.err = nil; CAL.err_hu = nil
  reaper.Main_OnCommand(1016, 0)                         -- stop
  -- időkijelölés esetén csak azt méri (pl. a dal leghangosabb része), különben az egész dalt
  local ts, te = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if te - ts > 1 then CAL.from, CAL.to = ts, te else CAL.from, CAL.to = CAL.song() end
  CAL.pos, CAL.pos_t, CAL.sil_t = nil, nil, nil
  reaper.SetExtState("Console", "cal_run", tostring(reaper.time_precise()), false)   -- the Engine: all master plug-ins on
  if P(tr, fx, M.S.l_in) > 0.5 then pcall(M.apply, tr, M.read_ctrl(tr, fx), { [M.S.l_in] = true }) end
  CAL.msg = (te - ts > 1) and "Measuring the time selection…" or "Measuring – playing the whole song…"
  -- ismétlés (loop) kikapcsolva a mérés idejére, utána visszaáll
  CAL.repeat_was = reaper.GetSetRepeat(-1)
  reaper.GetSetRepeat(0)
  reaper.SetEditCurPos(CAL.from, true, false)
  reaper.gmem_write(3150, reaper.gmem_read(3150) + 1)    -- mérő nullázása
  CAL.rq = reaper.gmem_read(3150)
  reaper.Main_OnCommand(1007, 0)                         -- play
end

-- CALIBRATE: the master is rendered offline into a temporary file and measured there
-- (delivery_lib.lua, D.measure). The whole song goes through once; after that only its loudest 20 s, twice at most: measure,
-- set, look again – so the target is met although a limiter gives back less loudness than it is pushed.
function CAL.start(tr, fx)
  if (reaper.GetPlayState() & 4) == 4 then ST.notice("Stop the recording first."); return end
  reaper.Main_OnCommand(1016, 0)
  CAL.phase = "fast"; CAL.tr = tr; CAL.fx = fx; CAL.t0 = reaper.time_precise(); CAL.err = nil; CAL.err_hu = nil; CAL.done_t = nil
  local ts, te = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if te - ts > 1 then CAL.from, CAL.to = ts, te else CAL.from, CAL.to = CAL.song() end
  -- the Engine: all master plug-ins on until this is over (the time lies ahead: scripts stand still during the render)
  reaper.SetExtState("Console", "cal_run", tostring(CAL.t0 + 3600), false)
  if P(tr, fx, M.S.l_in) > 0.5 then pcall(M.apply, tr, M.read_ctrl(tr, fx), { [M.S.l_in] = true }) end
  CAL.pass, CAL.run_at = 1, CAL.t0 + 0.8
end
function CAL.fast_end()
  CAL.phase = "idle"; reaper.SetExtState("Console", "cal_run", "", false)
  -- the Console Meter heard the renders, too, the last one only of the loudest part: nothing is shown until the next playback
  for a = 3100, 3103 do reaper.gmem_write(a, -150) end
  reaper.gmem_write(3150, reaper.gmem_read(3150) + 1)
end
function CAL.fast_run()
  local tr = CAL.tr
  local vol = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
  reaper.SetMediaTrackInfo_Value(tr, "D_VOL", 1)            -- measured before the fader, which CALIBRATE leaves at 0 dB
  if CAL.DL == nil then local ok, m = pcall(dofile, dir .. "delivery_lib.lua"); CAL.DL = ok and m or false end
  local t0 = reaper.time_precise()
  local ok, I, TP, part = false, nil, "the export library is missing", nil
  if CAL.DL then
    if CAL.pass == 1 then ok, I, TP, part = pcall(CAL.DL.measure, CAL.from, CAL.to); CAL.part = ok and part or nil; CAL.full = ok and I or nil
    else
      -- the change of the loudest part at the new setting = the change of the song
      local q = CAL.part
      ok, I, TP = pcall(CAL.DL.measure, q and q.a or CAL.from, q and q.b or CAL.to, q and 4 or nil)
      if ok and I and q then I = CAL.full + (I - q.I) end
    end
  end
  local took = reaper.time_precise() - t0
  if not ok or not I then
    local why = tostring(ok and TP or I or TP)
    if CAL.pass == 1 then reaper.SetMediaTrackInfo_Value(tr, "D_VOL", vol) end
    CAL.fast_end()
    CAL.log_line("CALIBRATE round " .. CAL.pass .. ": " .. why)
    if CAL.pass > 1 then                     -- only the check was stopped: the first round's setting stays
      CAL.done_t = reaper.time_precise()
      CAL.short = string.format("%.1f LUFS → set, not checked", CAL.full or 0)
      CAL.msg = CAL.cur().label .. ": " .. CAL.short
      return
    end
    if why == "silence" then CAL.fail("Nothing to measure (silence).", "Nincs mit mérni (csend).")
    else CAL.fail("The measurement was stopped or gave no result (" .. why .. ") – use REAL TIME.", "A mérés megszakadt, vagy nem adott eredményt – használd a REAL TIME gombot.") end
    return
  end
  local t = CAL.cur()
  local delta = t.lufs - I
  CAL.how = string.format("CALIBRATE round %d (%s), %.1f s", CAL.pass, (CAL.pass > 1 and CAL.part) and "loudest part" or "whole song", took)
  -- close enough: only looked at, nothing to change (the first round always sets the ceiling, too)
  if CAL.pass > 1 and math.abs(delta) <= 0.2 then
    CAL.log_line(string.format("%s  checked I=%.2f TP=%.2f  (%s)", t.label, I, TP, CAL.how))
  else
    CAL.apply_with = { I = I, TP = TP }
    CAL.apply()
    CAL.apply_with = nil
    -- up to half a dB the limiter follows nearly 1 : 1, so another round would not tell more
    if CAL.pass < 3 and math.abs(delta) > 0.5 and not CAL.err then
      CAL.how = nil; CAL.phase = "fast"; CAL.done_t = nil; CAL.pass = CAL.pass + 1; CAL.run_at = reaper.time_precise() + 0.5
      return
    end
    if CAL.err then CAL.how = nil; CAL.fast_end(); return end
    I = I + math.max(-0.5, math.min(0.5, delta))
  end
  CAL.how = nil
  CAL.fast_end()
  CAL.done_t = reaper.time_precise()
  CAL.msg = string.format("%s: about %.1f LUFS now (first measured %.1f).", t.label, I, CAL.full or I)
  CAL.short = string.format("%.1f → %.1f LUFS", CAL.full or I, I)
  CAL.last = { I = I, TP = TP, delta = t.lufs - (CAL.full or I), target = t }
end
function CAL.log_line(t)
  local home = os.getenv("HOME"); if not home then return end
  local lf = io.open(home .. "/Reaper/Console/calibration_log.txt", "a")
  if lf then lf:write(os.date("%Y-%m-%d %H:%M:%S"), "  ", t, "\n"); lf:close() end
end

function CAL.apply()
  local tr, fx = CAL.tr, CAL.fx
  local t = CAL.cur()
  local I, TP = reaper.gmem_read(3102), reaper.gmem_read(3103)
  if CAL.apply_with then I, TP = CAL.apply_with.I, CAL.apply_with.TP end
  if not (I and I > -70) then
    CAL.phase = "idle"; CAL.msg = "No valid measurement (silence?). Play the song and try again."
    CAL.err = CAL.msg; CAL.err_hu = "Nincs érvényes mérés (csend?). Játszd le a dalt, és próbáld újra."; CAL.done_t = reaper.time_precise()
    return
  end
  -- jelenlegi erősítés: limiter (-küszöb) + Master Trim (a limiter előtt). A master fader a mérők UTÁN van
  -- (a REAPER a master FX-láncot a fader előtt futtatja), ezért azt nem használjuk: 0 dB-re áll.
  local thr = P(tr, fx, M.S.l_thr)
  local fdb = lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL"))
  if fdb < -60 then fdb = 0 end
  local trim0 = M.get_trim(tr)
  local lim = L.find_fx(tr, M.FX.lim)
  -- the threshold counts only when the limiter was really working during the measurement
  local worked = P(tr, fx, M.S.l_in) > 0.5 and lim >= 0 and not reaper.TrackFX_GetOffline(tr, lim) and reaper.TrackFX_GetEnabled(tr, lim)
  local total = (worked and -thr or 0) + trim0
  local delta = t.lufs - I
  local want = total + delta
  local new_thr, new_trim, new_f = 0, 0, 0
  if want >= 0 then new_thr = -math.min(12, want); new_trim = math.max(0, math.min(12, want - 12))   -- a very quiet mix: the rest before the limiter
  else new_trim = math.max(-30, want) end
  -- plafon: true peak cél alatt (true-peak módú limiterrel kisebb, anélkül nagyobb biztonsági sáv)
  local tpmode = false
  reaper.Undo_BeginBlock()
  SETP(tr, fx, M.S.l_in, 1)
  pcall(M.apply, tr, M.read_ctrl(tr, fx), { [M.S.l_in] = true })        -- on (and online) first: offline it has no parameters
  if lim >= 0 then
    local p = L.param(tr, lim, "true")
    if p then reaper.TrackFX_SetParamNormalized(tr, lim, p, 1); tpmode = true end
    reaper.TrackFX_SetEnabled(tr, lim, true)
  end
  local ceil = t.tp - (tpmode and 0.1 or 0.5)
  SETP(tr, fx, M.S.l_thr, new_thr)
  SETP(tr, fx, M.S.l_ceil, math.max(-3, math.min(0, ceil)))
  if new_trim ~= 0 or M.trim_fx(tr) >= 0 then M.set_trim(tr, new_trim) end
  reaper.SetMediaTrackInfo_Value(tr, "D_VOL", 10 ^ (new_f / 20))
  -- straight into the limiter, not only onto the panel; CAL.tick looks again: did it arrive?
  pcall(M.apply, tr, M.read_ctrl(tr, fx), { [M.S.l_in] = true, [M.S.l_thr] = true, [M.S.l_ceil] = true, [M.S.l_rel] = true })
  CAL.chk = { t = reaper.time_precise(), thr = new_thr, tr = tr, fx = fx }
  reaper.Undo_EndBlock("Console: master calibration – " .. t.label, -1)
  local short = want > 24 and "  (needs more than 24 dB – the mix is very quiet)" or ""
  reaper.gmem_write(900617, reaper.gmem_read(900617) + 1)   -- the Analyzer's TRUE PEAK counters start again (advisor)
  CAL.phase = "idle"
  CAL.msg = string.format("%s: measured %.1f LUFS / %.1f dBTP → %+.1f dB applied%s. Press CALIBRATE again to verify.",
    t.label, I, TP, delta, short)
  -- napló (ellenőrzéshez): ~/Reaper/Console/calibration_log.txt
  local home = os.getenv("HOME")
  if home then
    reaper.RecursiveCreateDirectory(home .. "/Reaper/Console", 0)
    local lf = io.open(home .. "/Reaper/Console/calibration_log.txt", "a")
    if lf then
      lf:write(string.format("%s  %s  measured I=%.2f TP=%.2f  old thr=%.2f trim=%.2f fdr=%.2f  delta=%+.2f  new thr=%.2f trim=%.2f ceil=%.2f fdr=%.2f  tpmode=%s  now thr=%.2f ceil=%.2f trim=%.2f  limiter during the measurement %s  range %.1f-%.1f s  %s\n",
        os.date("%Y-%m-%d %H:%M:%S"), t.label, I, TP, thr, trim0, fdb, delta, new_thr, new_trim, ceil, new_f, tostring(tpmode),
        P(tr, fx, M.S.l_thr), P(tr, fx, M.S.l_ceil), M.get_trim(tr), worked and "on" or "off", CAL.from or 0, CAL.to or 0, CAL.how or "REAL TIME"))
      lf:close()
    end
  end
  CAL.done_t = reaper.time_precise()
  CAL.short = string.format("%+.1f dB → THR %.1f  CEIL %.1f%s", delta, new_thr, ceil, new_f < -0.05 and string.format("  FDR %.1f", new_f) or "")
  CAL.last = { I = I, TP = TP, delta = delta, target = t }
end
-- a moment after the calibration: is the value really in the limiter?
function CAL.verify()
  local c = CAL.chk; if not c then return end
  local dt = reaper.time_precise() - c.t
  if dt < 0.4 then return end
  if math.abs(P(c.tr, c.fx, M.S.l_thr) - c.thr) > 0.15 then CAL.chk = nil; return end      -- turned by hand meanwhile
  local lim = L.find_fx(c.tr, M.FX.lim)
  local lp = lim >= 0 and not reaper.TrackFX_GetOffline(c.tr, lim) and L.param(c.tr, lim, "^thresh") or nil
  if lp then     -- ReaLimit answers 0 … 1, its text is in dB ("-4.30"): compared with the number, it said "not set" although it was
    local _, tx = reaper.TrackFX_GetFormattedParamValue(c.tr, lim, lp, "")
    local v = tonumber(tostring(tx or ""):match("^%s*([-+]?%d+%.?%d*)")) or (reaper.TrackFX_GetParam(c.tr, lim, lp))
    if math.abs(v - c.thr) < 0.2 then CAL.chk = nil; return end
  end
  if dt < 3 then
    if (c.n or 0) < 3 then c.n = (c.n or 0) + 1; c.t = c.t - 0.6
      pcall(M.apply, c.tr, M.read_ctrl(c.tr, c.fx), { [M.S.l_in] = true, [M.S.l_thr] = true, [M.S.l_ceil] = true, [M.S.l_rel] = true }) end
  else
    CAL.chk = nil
    CAL.fail("The master limiter could not be set – check the LIMITER slot on the master (it needs the built-in limiter).",
      "A master limitert nem sikerült beállítani – nézd meg a LIMITER helyet a masteren (a beépített limiter kell hozzá).")
  end
end

function CAL.tick()
  -- the Analyzer's VU reference follows the loudness target (gmem 900618; not while a reference borrows CAL.target)
  if CAL.target ~= "ref" then local lt = CAL.cur().lufs; if reaper.gmem_read(900618) ~= lt then reaper.gmem_write(900618, lt) end end
  -- full-playback watcher: the master meter resets at every play start, so its numbers describe the whole song (or the
  -- calibrated time selection) only when that playback covered it; CAL.full_t = when such a playback ended (advisor)
  local playing0 = (reaper.GetPlayState() & 1) == 1
  -- the meters learn of a stop from here, too ("Run FX when stopped" off: they get no audio block while stopped)
  if reaper.GetPlayState() == 0 then
    if not CAL.st0 then CAL.st0 = true; reaper.gmem_write(3122, reaper.gmem_read(3122) + 1) end
  else CAL.st0 = nil end
  if playing0 then
    local pp = reaper.GetPlayPosition()
    if not CAL.pw then CAL.pw = { from = pp, maxp = pp } elseif pp > CAL.pw.maxp then CAL.pw.maxp = pp end
  elseif CAL.pw and reaper.GetPlayState() == 0 then       -- a pause does not end it: the meter goes on, too
    local a, b = CAL.from or 0, CAL.to or reaper.GetProjectLength(0)
    if CAL.pw.from <= a + 1 and CAL.pw.maxp >= b - 1.5 then CAL.full_t = reaper.time_precise() end
    CAL.pw = nil
  end
  if CAL.chk then CAL.verify() end
  if CAL.phase == "fast" then if reaper.time_precise() >= (CAL.run_at or 0) then
      local ok, err = xpcall(CAL.fast_run, debug.traceback)
      if not ok then
        CAL.fast_end(); CAL.apply_with, CAL.how = nil, nil
        CAL.log_line("CALIBRATE error: " .. tostring(err))
        CAL.fail("The measurement failed – use REAL TIME.", "A mérés nem sikerült – használd a REAL TIME gombot.")
      end
    end return end
  if CAL.phase ~= "measure" then return end
  local ps = reaper.GetPlayState()
  local playing = (ps & 1) == 1
  local pos = reaper.GetPlayPosition()
  local len = reaper.GetProjectLength(0)
  local tnow = reaper.time_precise()
  reaper.SetExtState("Console", "cal_run", tostring(tnow), false)
  -- RESET (Console, Analyzer) or a new reference cleared the meter: the rest of the song alone would set the limiter wrong
  if CAL.rq and reaper.gmem_read(3150) ~= CAL.rq then
    CAL.rq = nil; reaper.Main_OnCommand(1016, 0)
    if CAL.repeat_was then reaper.GetSetRepeat(CAL.repeat_was); CAL.repeat_was = nil end
    CAL.fail("The meter was reset during the measurement – start it again.", "Mérés közben nullázódott a mérő – indítsd újra.")
    return
  end
  if playing then
    -- the position does not move: the audio device is not running
    if pos ~= CAL.pos then CAL.pos, CAL.pos_t = pos, tnow end
    if tnow - (CAL.pos_t or tnow) > 5 then
      reaper.Main_OnCommand(1016, 0)
      if CAL.repeat_was then reaper.GetSetRepeat(CAL.repeat_was); CAL.repeat_was = nil end
      CAL.fail("The playback does not move – check the audio device.", "A lejátszás nem halad – nézd meg a hangkártyát.")
      return
    end
    -- 15 s of silence after the music: the song is over
    if reaper.gmem_read(3102) > -70 and reaper.gmem_read(3100) < -65 then CAL.sil_t = CAL.sil_t or tnow else CAL.sil_t = nil end
  end
  if playing and (pos >= (CAL.to or len) - 0.05 or (CAL.sil_t and tnow - CAL.sil_t > 15)) then reaper.Main_OnCommand(1016, 0); playing = false end
  if not playing and reaper.time_precise() - CAL.t0 > 1.0 then
    if CAL.repeat_was then reaper.GetSetRepeat(CAL.repeat_was); CAL.repeat_was = nil end
    if reaper.time_precise() - CAL.t0 < 4 then
      CAL.phase = "idle"; CAL.msg = "Stopped too early – measure at least a few seconds of the loudest part."
      CAL.done_t = reaper.time_precise(); CAL.short = "too short – measure ≥ 4 s"
      CAL.err = CAL.msg; CAL.err_hu = "Túl korán leállt – legalább néhány másodpercet mérj a dal leghangosabb részéből."
    else
      CAL.apply()
    end
  end
end


-- ======================================================================= MIX MONITOR (ISOL8-szerű) a master fader mellett
-- A Console_Monitor.jsfx a master MONITORING FX láncában fut: csak a hallgatást érinti, a renderelt mixet nem.
local MON = { name = "IYLAV – Console Monitor", P = { on = 0, xo = 1, so = 5, mu = 10, mode = 15, pol = 16, dim = 17, out = 18, dimdb = 19 } }
MON.BANDS = { "SUB", "LOW", "MID", "HI-MID", "HIGH" }
MON.DEF = { [0] = 1, 120, 500, 2000, 6000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -20 }
function MON.find()
  local mt = reaper.GetMasterTrack(0)
  if not reaper.TrackFX_GetRecCount then return mt, -1 end
  for i = 0, reaper.TrackFX_GetRecCount(mt) - 1 do
    local idx = 0x1000000 + i
    local _, nm = reaper.TrackFX_GetFXName(mt, idx, "")
    if nm and (nm:find("Console Monitor", 1, true) or nm:find("Console_Monitor", 1, true) or nm:find("Mix Monitor", 1, true)) then
      if nm == "Console Monitor" then reaper.TrackFX_SetNamedConfigParm(mt, idx, "renamed_name", MON.name) end     -- its name until 1.101.481
      return mt, idx
    end
  end
  return mt, -1
end
function MON.ensure()
  local mt, idx = MON.find()
  if idx >= 0 then return mt, idx end
  for _, n in ipairs({ "JS:Console_Monitor.jsfx", "JS:Console_Monitor", "Console_Monitor.jsfx" }) do
    local r = reaper.TrackFX_AddByName(mt, n, true, -1)
    if r and r >= 0 then
      idx = (r >= 0x1000000) and r or (0x1000000 + r)
      reaper.TrackFX_SetNamedConfigParm(mt, idx, "renamed_name", MON.name)
      return mt, idx
    end
  end
  reaper.MB("Console_Monitor.jsfx was not found in the REAPER Effects folder.\n\n"
    .. "Copy the new files to Scripts/Console and run Console_Install.lua again.", "Console", 0)
  return mt, -1
end
function MON.get(p)
  -- the kept master may belong to a project tab that has been closed since
  local mt, idx = MON._mt, MON._idx
  if not mt or not reaper.ValidatePtr2(0, mt, "MediaTrack*") then
    mt, idx = MON.find(); MON._mt, MON._idx = mt, idx
  end
  if idx < 0 then return MON.DEF[p] or 0 end
  return (reaper.TrackFX_GetParam(mt, idx, p))
end
function MON.set(p, v)
  local mt, idx = MON.ensure()
  MON._mt, MON._idx = mt, idx
  if idx >= 0 then reaper.TrackFX_SetParam(mt, idx, p, v) end
end
function MON.solo_excl(i, which)
  -- jobb klikk (ISOL8: Shift-klikk): csak ez a sáv legyen szóló / némítva
  local base = which == "so" and MON.P.so or MON.P.mu
  for k = 1, 5 do MON.set(base + k - 1, k == i and 1 or 0) end
end
-- OUTPUT had a value when its knob was retired (1.101.480): asked once, before anything gets louder. Not while playing; "Cancel" asks at the next start.
function MON.old_output()
  if MON.asked or reaper.GetPlayState() ~= 0 then return end
  MON.asked = true
  local mt, idx = MON.find()
  local v = idx >= 0 and reaper.TrackFX_GetParam(mt, idx, MON.P.out) or 0
  if math.abs(v) < 0.05 then return end
  if MON.get(MON.P.on) < 0.5 then reaper.TrackFX_SetParam(mt, idx, MON.P.out, 0) return end      -- switched off: it did nothing
  local msg = string.format("The Mix Monitor no longer has an OUTPUT knob – it only shows and switches, it does not change the level.\n\n"
    .. "Yours stands at %+.1f dB. Without it you will hear everything %.1f dB %s.\n\n%sOK = set it to 0 dB now\nCancel = leave it, ask at the next start",
    v, math.abs(v), v < 0 and "LOUDER" or "quieter", v < 0 and "Turn your speakers and headphones down first!\n\n" or "")
  if reaper.MB(msg, "Console – Mix Monitor", 1) == 1 then reaper.TrackFX_SetParam(mt, idx, MON.P.out, 0) end
end
function MON.cards(U)
  if not (ST.CARDS_ON) then return end
  STRETCH = { { 760, MIX_SHIFT + 6 } }
  local mt, idx = MON.find()
  MON._mt, MON._idx = mt, idx
  local on = idx >= 0 and MON.get(MON.P.on) > 0.5
  ST.card(X(2), Y(786), X(128), Y(952), on, math.floor(S(20) + 0.5))
  -- PAN & FADER on its own card between MONITOR and BANDS, down to the fader's foot; the fader's foot does not move up with the card (YOFF −U), so its bottom gets U back
  ST.card(X(131), Y(786), X(199), Y(FADER_END + 34) + (U or 0) * s, true, math.max(2, math.floor(S(4) + 0.5)))
  ST.card(X(202), Y(786), X(338), ST.PLATE and Y(FADER_END + 34) + (U or 0) * s or Y(968), on or ST.PLATE ~= nil, math.floor(S(20) + 0.5))
end
function MON.draw()
  local P = MON.P
  STRETCH = { { 760, MIX_SHIFT + 6 } }
  MON._mt, MON._idx = MON.find()
  local on = MON.get(P.on) > 0.5
  local exists = MON._idx >= 0
  -- modern: MONITOR and BANDS as cards like the rest of the master (the target picture, 2026-12-20)
  local cardm = ST.CARDS_ON   -- the cards themselves are drawn by MON.cards() before the MIX part
  if show_txt then
    font_btn(); if cardm then gfx.set(0.86, 0.88, 0.92) else rgb(0.08, 0.08, 0.09) end
    ltext(X(6), Y(796), "MONITOR")
  end
  local mw = 39 * FLOW_HX       -- the keys fill the card evenly, whatever its width
  button(86, 790, mw, 12, "ON", on and exists, 3, function() MON.set(P.on, (on and exists) and 0 or 1) end)
  add_tip(X(6), Y(790), X(124), Y(802), HELP_COL,
    { "MIX MONITOR (band solo / mute, mono, side, L / R)", "Runs in the master MONITORING FX chain: it changes only what you hear,",
      "never the rendered / exported mix. ON switches all monitor functions on / off.",
      "Bands: S = solo, M = mute, right-click = only this band (exclusive). CLEAR resets all bands." }, true)
  local mode = math.floor(MON.get(P.mode) + 0.5)
  local modes = { { "STEREO", 0 }, { "MONO", 1 }, { "SIDE", 2 }, { "LEFT", 3 }, { "RIGHT", 4 }, { "SWAP", 5 } }
  for i, m in ipairs(modes) do
    local u = 6 + ((i - 1) % 3) * 40
    local v = 808 + math.floor((i - 1) / 3) * 18
    button(u, v, mw, 13, m[1], on and mode == m[2], 1, function() MON.set(P.mode, m[2]); if not on then MON.set(P.on, 1) end end)
  end
  local pol = math.floor(MON.get(P.pol) + 0.5)
  local pl, pr = pol == 1 or pol == 3, pol == 2 or pol == 3
  button(6, 846, mw, 13, "Ø L", on and pl, 2, function() MON.set(P.pol, (pl and 0 or 1) + (pr and 2 or 0)) end)
  button(46, 846, mw, 13, "Ø R", on and pr, 2, function() MON.set(P.pol, (pl and 1 or 0) + (pr and 0 or 2)) end)
  local dim = MON.get(P.dim) > 0.5
  button(86, 846, mw, 13, "DIM", on and dim, 3, function() MON.set(P.dim, dim and 0 or 1) end)
  add_tip(X(6), Y(808), X(124), Y(858), HELP_COL,
    { "MONITOR MODES", "MONO = L+R (mid), SIDE = L–R: only the stereo difference (reverbs, wide parts, phase issues).",
      "LEFT / RIGHT = one side on both speakers, SWAP = left and right exchanged.",
      "Ø L / Ø R = polarity invert, DIM = quieter by the DIM amount (talkback, phone calls)." }, true)
  local function mk(p, u, v, mn, mx, def, col, lg, label, f, r)
    knob({ u, v, r or 10, mn, mx, def, col, lg, label, f,
      get = function() return MON.get(p) end,
      set = function(x) MON.set(p, x) end })
  end
  local kr1, lw1 = KNOB_R, LABEL_W; KNOB_R = 23.1; LABEL_W = 56   -- half as big again; OUTPUT retired 2026-12-28
  knob({ 65, 911, 10, -40, 0, -20, 1, false, "DIM", 1,
    fmtf = function(v) return string.format("%.1f dB", v) end,
    get = function() return MON.get(P.dimdb) end, set = function(x) MON.set(P.dimdb, x) end })
  KNOB_R, LABEL_W = kr1, lw1
  -- sávok
  if show_txt then font_btn(); if cardm then gfx.set(0.86, 0.88, 0.92) else rgb(0.08, 0.08, 0.09) end; ltext(X(208), Y(796), "BANDS") end
  local br = 170 + 130 + 34 / FLOW_HX       -- the line on which the IN keys above end, too
  button(br - 40 / FLOW_HX, 790, 40, 12, "CLEAR", false, 1, function()
    for k = 0, 9 do MON.set(P.so + k, 0) end end)
  local xo = { 20, MON.get(P.xo), MON.get(P.xo + 1), MON.get(P.xo + 2), MON.get(P.xo + 3), 20000 }
  local function hz(f) return f >= 1000 and string.format("%.1fk", f / 1000):gsub("%.0k", "k") or string.format("%d", math.floor(f + 0.5)) end
  for i = 1, 5 do
    local v = 806 + (i - 1) * 21
    local so = MON.get(P.so + i - 1) > 0.5
    local mu = MON.get(P.mu + i - 1) > 0.5
    if show_txt then
      font_small(); if cardm then gfx.set(0.86, 0.88, 0.92) else rgb(0.08, 0.08, 0.09) end
      ltext(X(208), Y(v + 5), MON.BANDS[i])
      gfx.setfont(3, "Arial", math.max(7, math.floor(6.6 * s * FSE() + 0.5)), string.byte("b"))
      if cardm then gfx.set(0.55, 0.58, 0.65) else rgb(0.30, 0.30, 0.32) end
      local rt = hz(xo[i]) .. "-" .. hz(xo[i + 1])
      while #rt > 1 and gfx.measurestr(rt) > S(44) do rt = rt:sub(1, -2) end
      ltext(X(208), Y(v + 14), rt)
      font_small()
    end
    -- sávszint (a Monitor JSFX méri, akkor is, ha nincs szóló)
    local db = reaper.gmem_read(3800 + i - 1)
    local t = db == 0 and 0 or math.max(0, math.min(1, (db + 60) / 60))      -- exactly 0 = the Monitor has not measured yet
    local bx, by, bw, bh = X(254), Y(v + 3), S(8), S(14)
    ST.glass(bx, by, bw, bh)
    if exists and on then ST.lset(ST.LCD.on); rect(bx + 1, by + bh * (1 - t), bw - 2, bh * t) end
    button(266, v + 4, 30, 12, "S", on and so, 3, function() MON.set(P.so + i - 1, so and 0 or 1) end)
    add_hit(X(266), Y(v + 4), X(296), Y(v + 16), { type = "btn", click = function() MON.set(P.so + i - 1, so and 0 or 1) end,
      rclick = function() MON.solo_excl(i, "so") end })
    local um = br - 30 / FLOW_HX
    button(um, v + 4, 30, 12, "M", on and mu, 2, function() MON.set(P.mu + i - 1, mu and 0 or 1) end)
    add_hit(X(um), Y(v + 4), X(br), Y(v + 16), { type = "btn", click = function() MON.set(P.mu + i - 1, mu and 0 or 1) end,
      rclick = function() MON.solo_excl(i, "mu") end })
  end
  -- keresztváltók
  local lw0, kr0 = LABEL_W, KNOB_R; LABEL_W = 34; KNOB_R = 18   -- kisebb tekerők, hogy ne érjenek össze
  mk(P.xo,     218, 950, 30, 500, 120, 6, true, "X1", 0, 6.5)
  mk(P.xo + 1, 253, 950, 100, 2000, 500, 4, true, "X2", 0, 6.5)
  mk(P.xo + 2, 288, 950, 500, 8000, 2000, 4, true, "X3", 0, 6.5)
  mk(P.xo + 3, 322, 950, 2000, 18000, 6000, 3, true, "X4", 0, 6.5)
  LABEL_W, KNOB_R = lw0, kr0
  add_tip(X(208), Y(930), X(340), Y(975), HELP_COL,
    { "CROSSOVERS", "Band edges: SUB | X1 | LOW | X2 | MID | X3 | HI-MID | X4 | HIGH.",
      "Linkwitz-Riley 24 dB/oct, phase-correct sum: with no solo / mute the mix passes unchanged." }, true)
  if not exists and show_txt then
    font_small(); rgb(0.30, 0.30, 0.32)
    ctext_fit(X(270), Y(1000), "loads on first click", S(124))
  end
end

-- master module slots: every module can be switched off and can hold the user's own
-- plug-in instead of the built-in one. Menu: built-in / your own plug-in / window / bypass.
-- after "REAPER FX browser…" in the plug-in menu
function ST.own_pick(tr, rename, mover, words)
  if IN.pick_browser(tr, rename, mover, words) == "browser" then
    ST.notice("Choose a plug-in in REAPER's FX browser (double-click):\nit goes into this place.")
  end
end
L.pick_tape = function(tr) ST.own_pick(tr, L.TAPE, L.tape_mover, IN.TAPE_WORDS) end   -- empty TAPE slot (no own tape since 2026-12-19)
M.pick_tape = function(tr) ST.own_pick(tr, M.FX.tape, M.tape_mover, IN.TAPE_WORDS) end
ST.SLOT_TITLE = { eq = "MASTER EQ", comp = "BUS COMP", ceq = "COLOUR EQ", ms = "M/S", xcomp = "MULTIBAND",
  clip = "SOFT CLIPPER", lim = "LIMITER" }
function ST.slot_menu(tr, key)
  local f = L.find_fx(tr, M.FX[key])
  local bi = M.is_builtin(tr, key, f)
  local b = M.BUILTIN[key]
  local items, acts = {}, {}
  if b then
    items[#items + 1] = (bi and "!" or "") .. b.label .. "  (built-in)"
    acts[#acts + 1] = function()
      if bi then return end
      reaper.Undo_BeginBlock(); local ok = M.set_slot(tr, key, nil); IN.knob_cache = {}
      reaper.Undo_EndBlock("Console: " .. M.FX[key] .. " = built-in", -1)
      if not ok then reaper.MB(b.label .. " cannot be loaded yet. Just installed? Restart REAPER once.", "IYLAV", 0) end
    end
  end
  items[#items + 1] = (f >= 0 and not bi and "!" or "") .. "Your own plug-in…"
  acts[#acts + 1] = function()
    ST.own_pick(tr, M.FX[key], M.slot_mover(key))
  end
  if f >= 0 then
    items[#items + 1] = ""
    items[#items + 1] = "Open / close its window"; acts[#acts + 1] = function() L.toggle_window(tr, f) end
    local en = reaper.TrackFX_GetEnabled(tr, f)
    items[#items + 1] = en and "Switch off (bypass)" or "Switch on"; acts[#acts + 1] = function() reaper.TrackFX_SetEnabled(tr, f, not en) end
  end
  local fl = {}
  for _, t in ipairs(items) do if t ~= "" then fl[#fl + 1] = t else fl[#fl] = fl[#fl] .. "|" end end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(fl, "|"))
  if r > 0 and acts[r] then acts[r]() end
end
-- the small ▾ key of a slot (header row)
function ST.slot_key(tr, key, u, v)
  button(u, v, 20, 12, "▾", not M.is_builtin(tr, key), 1, function() ST.slot_menu(tr, key) end)
  add_tip(X(u), Y(v), X(u + 20), Y(v + 12), HELP_COL, { (ST.SLOT_TITLE[key] or key) .. " SLOT",
    "Built-in, or your own plug-in in its place.", "Lit = your own plug-in is in the slot." }, true)
end
-- a 3rd-party plug-in in a slot: our controls stay in place but greyed, and a
-- cover over them takes the clicks (hits are searched newest first) – click = the plug-in's window, right-click = slot menu
function ST.own_cover(tr, key, u0, v0, u1, v1, f, name)
  local x0, y0, x1, y1 = X(u0), Y(v0), X(u1), Y(v1)
  rgb(0.10, 0.11, 0.13, 0.72)
  rect(x0, y0, x1 - x0, y1 - y0)
  local nm = name or (key and M.slot_label(tr, key)) or "your plug-in"
  if show_txt then
    font_small()
    local t1 = "YOUR PLUG-IN"
    local t2 = nm
    while #t2 > 1 and gfx.measurestr(t2) > x1 - x0 - S(12) do t2 = utf8_chop(t2) end
    local cy = (y0 + y1) / 2
    rgb(0.62, 0.66, 0.72)
    ctext((x0 + x1) / 2, cy - S(7), t1)
    rgb(0.92, 0.93, 0.95)
    ctext((x0 + x1) / 2, cy + S(6), t2)
  end
  add_hit(x0, y0, x1, y1, { type = "btn", click = function() if f and f >= 0 then L.toggle_window(tr, f) end end,
    rclick = key and function() ST.slot_menu(tr, key) end or nil })
  add_tip(x0, y0, x1, y1, HELP_COL, { "YOUR PLUG-IN: " .. nm, "IYLAV's own controls here are greyed: they do not work while your plug-in is in this slot.",
    "Click = its window.  ▾ = back to the built-in one" .. (key and "; right-click = the slot menu." or ".") })
end

-- METERING card graph (modern): the master spectrum (Console_Meter, gmem 3950 … 3981, 32 bands 25 Hz – 16 kHz) and the
-- goniometer (gmem 3200 …); right-click = reset the loudness measurement
ST.MET_GROW = 74
function ST.met_graph(tr)
  -- the graph ends above the EQ header (at 66 + MET_GROW units; the stretch of the rows below must not reach it) – 1.101.445,
  local y0, y1 = math.max(Y(66), (ST.MET_TOP or 0) + 1), cy + (66 + ST.MET_GROW - 7) * s
  local gs = math.min(X(164) - X(114), y1 - y0)
  local gx0 = X(164) - gs                                    -- both end on the card's right line, also when the graph is low
  local sx0, sx1 = X(6), gx0 - (X(114) - X(110))
  ST.glass(sx0, y0, sx1 - sx0, y1 - y0)
  local n = 32
  local bw = (sx1 - sx0 - S(6)) / n
  -- only a spectrum the Console Meter really writes
  local sc = reaper.gmem_read(3982)
  if sc ~= ST.SPEC_C then ST.SPEC_C = sc; ST.SPEC_T = reaper.time_precise() end
  if sc == 0 or reaper.time_precise() - (ST.SPEC_T or 0) > 3 and (reaper.GetPlayState() & 1) == 1 then n = 0 end
  for i = 0, n - 1 do
    local db = reaper.gmem_read(3950 + i)
    local t = math.max(0, math.min(1, (db + 72) / 66))
    local h = (y1 - y0 - S(6)) * t
    local x = sx0 + S(3) + i * bw
    ST.lset(t > 0.8 and ST.LCD.hot or ST.LCD.on, 0.95); gfx.rect(x, y1 - S(3) - h, math.max(1, bw - 1), h, 1)
  end
  local gy0 = y0 + ((y1 - y0) - gs) / 2
  ST.glass(gx0, gy0, gs, gs)
  ST.lset(ST.LCD.on, 0.22)
  gfx.line(gx0 + gs / 2, gy0 + 2, gx0 + gs / 2, gy0 + gs - 2); gfx.line(gx0 + 2, gy0 + gs / 2, gx0 + gs - 2, gy0 + gs / 2)
  local playing = (reaper.GetPlayState() & 1) == 1
  ST.lset(ST.LCD.on, playing and 0.85 or 0.40)
  local half = gs / 2 - 3
  for i = 0, 255 do
    local m = reaper.gmem_read(3200 + i * 2)
    local sd = reaper.gmem_read(3201 + i * 2)
    gfx.rect(gx0 + gs / 2 - math.max(-1, math.min(1, sd)) * half, gy0 + gs / 2 - math.max(-1, math.min(1, m)) * half, 1.5, 1.5, 1)
  end
  add_hit(sx0, y0, gx0 + gs, y1, { type = "btn", click = function() M.show(tr, "thd") end,
    rclick = function() reaper.gmem_write(3150, reaper.gmem_read(3150) + 1) end })
  add_tip(sx0, y0, gx0 + gs, y1, HELP_COL, { "SPECTRUM AND GONIOMETER", "Left: the master's spectrum (25 Hz – 16 kHz, tilted 3 dB per octave, so a balanced mix looks level).",
    "Right: the goniometer – upright cloud = healthy stereo, flat = phase problems.", "Click = the Analyzer.  Right-click = restart the loudness measurement." }, true)
end
local function draw_master(tr, fx)
  local W = W_ML
  name_plate(340, "", tr, nil, "master", { 0.40, 0.50, 0.57 })   -- 340 design units, spread by FLOW_HX   -- the strips' tab header; the tab says MASTER (2026-12-20)
  STRETCH = ST.MASTER_PRE
  local T, SP = "Master Channel", M.SPECIAL
  local function mk(sidx, u, v, r, mn, mx, def, col, lg, label, f, stepped)
    pk(tr, fx, sidx, u, v, r, mn, mx, def, col, lg, label, f, T, SP, stepped)
  end
  -- mérők
  local open = function(key) return M.is_open(tr, key) end
  header(24, W, "METERING", 1.00, 0.62, 0.15, function() M.open_module(tr, 110) end)
  -- one key: every meter lives in IYLAV – Analyzer
  do
    -- the target picture's METERING card (2026-12-20): INTEGRATED · TRUE PEAK · CORRELATION from the Console Meter,
    -- coloured against the loudness target; a click = the Analyzer window
    local alive = reaper.time_precise() - (SM.alive_t or 0) < 2 or SM.seen
    local I_, TP, CORR = reaper.gmem_read(3102), reaper.gmem_read(3103), reaper.gmem_read(3105)
    if not alive then I_, TP = -150, -150 end
    local corr_ok = alive and reaper.gmem_read(3100) > -70 and CORR >= -1.01     -- it is the sound of this moment: none in silence or with one side only
    local tgt
    for _, t in ipairs(CAL.targets or {}) do if t.id == CAL.target then tgt = t end end
    local tl, ttp = tgt and tgt.lufs or -14, tgt and tgt.tp or -1
    local cells = {
      { "INTEGRATED", (alive and I_ > -70) and string.format("%.1f", I_) or "—", (I_ > -70 and math.abs(I_ - tl) <= 1) and GOOD or (I_ > -70 and WARN or OFFC) },
      { "TRUE PEAK", (alive and TP > -70) and string.format("%.1f", TP) or "—", (TP > -70 and TP <= ttp + 0.05) and GOOD or (TP > -70 and BAD or OFFC) },
      { "CORREL.", corr_ok and string.format("%+.2f", CORR) or "—", not corr_ok and OFFC or (CORR >= 0.2 and GOOD or (CORR >= 0 and WARN or BAD)) } }
    if show_txt then
      gfx.setfont(2, "Arial", math.max(6, math.floor(6.2 * s * FSE() + 0.5)), string.byte("b")); local h1 = gfx.texth
      gfx.setfont(3, "Arial", math.max(9, math.floor(10.5 * s * FSE() + 0.5)), string.byte("b"))
      ST.glass(X(6), Y(40), X(164) - X(6), h1 + gfx.texth + S(2))
    end
    for i, c in ipairs(cells) do
      local u0 = 9 + (i - 1) * 53
      if show_txt then
        gfx.setfont(2, "Arial", math.max(6, math.floor(6.2 * s * FSE() + 0.5)), string.byte("b"))
        no_flip = true; ST.lset(ST.LCD.dim); gfx.x, gfx.y = X(u0), Y(41); gfx.drawstr(c[1])
        local vy = Y(41) + gfx.texth + S(1)   -- the value starts under the label, whatever the font size
        gfx.setfont(3, "Arial", math.max(9, math.floor(10.5 * s * FSE() + 0.5)), string.byte("b"))
        ST.lset((c[3] == WARN or c[3] == BAD) and ST.LCD.hot or c[3] == OFFC and ST.LCD.dim or ST.LCD.on)
        gfx.x, gfx.y = X(u0), vy; gfx.drawstr(c[2]); no_flip = false
        ST.MET_TOP = vy + gfx.texth + S(3)        -- the graph starts under the values
      end
    end
    add_hit(X(4), Y(40), X(166), Y(62), { type = "btn", click = function() M.show(tr, "thd") end })
  end
  add_tip(X(4), Y(40), X(166), Y(62), HELP_COL, { "ANALYZER",
    "Every meter in one window at the very end of the master: LOUDNESS (LUFS, true peak, LRA),",
    "LIVE SPECTRUM (the master), COMPARE (master and tracks), STEREO, DISTORTION and",
    "DYNAMICS (compressor curves) – the master and up to four channels (track name > Measure)." }, true)

  -- EQ + BUS COMP + COLOR: egységes 3 oszlopos rács (u = 32 / 85 / 138), egyforma sorközzel
  ST.met_graph(tr); ST.YOFF = ST.MET_GROW   -- spectrum + goniometer, the cards below move down
  STRETCH = nil
  local kr_save, lw_save = KNOB_R, LABEL_W
  KNOB_R, LABEL_W = 16.8, 50
  local C1, C2, C3 = 32, 85, 138
  header(66, W, "EQ", 0.700, 0.270, 0.190, function() M.open_module(tr, 111) end)
  pbtn(tr, fx, 1, 130, 69, 34, "IN", 1)
  ST.slot_key(tr, "eq", 106, 69)
  local eqf = L.find_fx(tr, M.FX.eq)
  local eq_own = eqf >= 0 and not M.is_builtin(tr, "eq", eqf) and not M.ident(tr, eqf):find("reaeq", 1, true)
  -- compact master EQ card: the curve, LF · MID ·
  -- HF gains and the HPF, the frequencies under the gains; ⋯ = every knob (MID Q too); the cards below move up
  local meqx = ST.MXX["master_eq"]
  local mcomp_shift = 0
  if ST.mod_on(tr, fx, 1) then
    button(84, 69, 18, 12, meqx and "▴" or "⋯", false, 1, function() ST.MXX["master_eq"] = not ST.MXX["master_eq"] end)
  end
  if ST.mod_on(tr, fx, 1) and not meqx then
    local function pv(i) return P(tr, fx, i) end
    ST.draw_eq_curve(X(8), Y(88), X(W - 8), Y(118), {
      { "hp", pv(2), 0 }, { "low", pv(4), pv(3) }, { "bell", pv(6), pv(5), pv(7) }, { "high", pv(9), pv(8) } }, 6)
    KNOB_R, LABEL_W = 19.6, 36
    ST.YOFF = ST.YOFF + 7
    mk(3, 24, 150, 10, -6, 6, 0, 6, false, "LF", 1)
    mk(5, 64, 150, 10, -6, 6, 0, 4, false, "MID", 1)
    mk(8, 104, 150, 10, -6, 6, 0, 3, false, "HF", 1)
    mk(2, 146, 150, 9, 10, 120, 30, 0, true, "HPF", 5)
    ST.YOFF = ST.YOFF + 5
    ST.freq_field(tr, fx, 4, 24, 184, 20, 300, T, 6, 80, "EQ:LF:FREQ")
    ST.freq_field(tr, fx, 6, 64, 184, 200, 5000, T, 4, 1000, "EQ:MID:FREQ")
    ST.freq_field(tr, fx, 9, 104, 184, 3000, 20000, T, 3, 10000, "EQ:HF:FREQ")
    KNOB_R, LABEL_W = 16.8, 50
    mcomp_shift = -64          -- the compact card ends at 202 instead of 266
  elseif ST.mod_on(tr, fx, 1) then   -- master EQ off: only its header and IN (2026-12-19)
  -- soronként egy sáv: GAIN – FREQ – Q (az LF sorban Q helyett a HPF); the other 4 bands: in its window (header)
  mk(8, C1, 115, 11, -6, 6, 0, 3, false, "HF", 1)
  mk(9, C2, 115, 10, 3000, 20000, 10000, 3, true, "HF FREQ", 0)
  mk(5, C1, 177, 11, -6, 6, 0, 4, false, "MID", 1)
  mk(6, C2, 177, 10, 200, 5000, 1000, 4, true, "MID FREQ", 0)
  mk(7, C3, 177, 7, 0.3, 2, 0.7, 4, true, "MID Q", 4)
  mk(3, C1, 239, 11, -6, 6, 0, 6, false, "LF", 1)
  mk(4, C2, 239, 10, 20, 300, 80, 6, true, "LF FREQ", 0)
  mk(2, C3, 239, 9, 10, 120, 30, 0, true, "HPF", 5)
  end
  if eq_own and ST.mod_on(tr, fx, 1) then ST.own_cover(tr, "eq", 4, 86, W - 4, 266 + mcomp_shift, eqf) end
  if not ST.mod_on(tr, fx, 1) then mcomp_shift = -190 end   -- EQ off: only its header band
  ST.YOFF = mcomp_shift + ST.MET_GROW

  header(278, W, "BUS COMP", 0.92, 0.92, 0.92, function() M.open_module(tr, 112) end)
  pbtn(tr, fx, 10, 130, 281, 34, "IN", 1)
  ST.slot_key(tr, "comp", 106, 281)
  local comp_own = not M.is_builtin(tr, "comp")
  local function gr(key) return ST.gr_of(tr, L.find_fx(tr, M.FX[key])) end
  local g = gr("comp")
  local comp_on = ST.mod_on(tr, fx, 10)   -- bus comp off: only its header and IN (2026-12-19)
  local mbcx = ST.MXX["master_bc"]
  if comp_on then
    button(84, 281, 18, 12, mbcx and "▴" or "⋯", false, 1, function() ST.MXX["master_bc"] = not ST.MXX["master_bc"] end)
  end
  local bc_compact = comp_on and not mbcx
  -- GR-kijelző (bal két oszlop) + SC HPF (jobb oszlop) egy sorban
  if bc_compact then
    KNOB_R, LABEL_W = 19.6, 36
    ST.YOFF = ST.YOFF + 7
    mk(11, 24, 325, 10, -60, 0, -10, 8, false, "THR", 13)
    mk(12, 64, 325, 9, 0, 2, 0, 8, false, "RATIO", 9, true)
    mk(13, 104, 325, 9, 0, 5, 5, 8, false, "ATK", 10, true)
    mk(14, 146, 325, 9, 0, 4, 4, 8, false, "REL", 11, true)
    ST.YOFF = ST.YOFF + 5
    ST.gr_bar(tr, L.find_fx(tr, M.FX.comp), 359, W - 10)
    KNOB_R, LABEL_W = 16.8, 50
  elseif comp_on then ST.vu(g, 6, 300, 106, 40) end
  if comp_on and not bc_compact then
  KNOB_R = 13; mk(16, C3, 323, 9, 20, 500, 20, 0, true, "SC HPF", 14); KNOB_R = 16.8
  mk(11, C1, 384, 12, -60, 0, -10, 1, false, "THRESH", 13)
  mk(12, C2, 384, 9, 0, 2, 0, 1, false, "RATIO", 9, true)
  mk(15, C3, 384, 10, -12, 24, 0, 1, false, "MAKE-UP", 1)
  mk(13, C1, 446, 9, 0, 5, 5, 1, false, "ATTACK", 10, true)
  mk(14, C2, 446, 9, 0, 4, 4, 1, false, "RELEASE", 11, true)
  mk(17, C3, 446, 9, 0, 100, 100, 0, false, "MIX", 12)
  end
  if comp_on and comp_own and L.find_fx(tr, M.FX.comp) >= 0 then ST.own_cover(tr, "comp", 4, 298, W - 4, bc_compact and 362 or 478, L.find_fx(tr, M.FX.comp)) end
  KNOB_R, LABEL_W = kr_save, lw_save
  if bc_compact then ST.YOFF = ST.YOFF - 116 elseif not comp_on then ST.YOFF = ST.YOFF - 190 end   -- the cards below move up

  -- COLOR: színező kompresszor (ReaComp vagy más REAPER / IYLAV plugin), párhuzamosan keverve
  do
    local saved = STRETCH
    STRETCH = nil
    local cf = M.color_fx(tr)
    -- COLOUR (colour compressor, Colour EQ) → M/S → … → SOFT CLIPPER: one row each – IN, the name (click = its window), ▾ = built-in / your own plug-in. Their controls are in their windows.
    -- Console OFF: no built-in rows at all – only the plug-ins the user put here, and one empty slot for his own
    local off = false
    local function own_pick()
      ST.own_pick(tr, M.FX.color, function(t, idx)
        if L.find_top(t, M.CONT) >= 0 then
          local cont = L.find_top(t, M.CONT)
          local j = L.child_index(t, cont, M.FX.xcomp)
          if j < 0 then j = L.child_index(t, cont, M.FX.tape) end
          if j < 0 then j = L.child_index(t, cont, M.FX.lim) end
          L.move_into(t, idx, M.CONT, j >= 0 and j or nil)
        end
      end)
    end
    header(488, W, "YOUR PLUG-INS", 0.85, 0.45, 0.20, function() if cf >= 0 then L.toggle_window(tr, cf) else own_pick() end end)
    local function pv(f, pat) local p = L.param(tr, f, pat); return p and (reaper.TrackFX_GetParam(tr, f, p)) or nil end
    local rows = M.colour_order(tr)
    local CP, CV = ST.PROW, 505
    rows[#rows + 1] = "clip"
    if off then
      local kept = {}
      for _, key in ipairs(rows) do if L.find_fx(tr, M.FX[key]) >= 0 then kept[#kept + 1] = key end end
      rows = kept
      if cf < 0 then
        local v = CV + #rows * CP
        ST.row_key(4, v, 160, CP - 2.5, "+  YOUR PLUG-IN", nil, false, 1, own_pick, own_pick)
      end
    end
    ST.mrow_zone = { tr = tr, y0 = Y(CV - 2), y1 = Y(CV + 3 * CP), x0 = X(4), x1 = X(W - 4), rows = {} }
    for k, key in ipairs(rows) do
      local v = CV + (k - 1) * CP
      local f = L.find_fx(tr, M.FX[key])
      local en = f >= 0 and reaper.TrackFX_GetEnabled(tr, f)
      -- (an empty place: one key over the whole row, 1.101.474)
      if f >= 0 then ST.row_key(4, v, 21, CP - 2.5, "IN", nil, en, 1, function() reaper.TrackFX_SetEnabled(tr, f, not en) end) end
      -- four free places for the user's own plug-ins
      local lab, info = nil, ""
      if f < 0 then lab = "+ plug-in"; info = key == "clip" and "before limiter" or ""
      elseif key == "color" then lab = ST.short(M.color_name(tr) or "?")
      else lab = M.slot_label(tr, key) or "?" end
      local function pick()
        if key == "color" then own_pick() else ST.own_pick(tr, M.FX[key], M.slot_mover(key)) end
      end
      ST.row_key(f >= 0 and 27 or 4, v, f >= 0 and 119 or 160, CP - 2.5, lab, info, false, 1, function() if f >= 0 then L.toggle_window(tr, f) else pick() end end)
      -- drag the name up / down = a new place in the COLOUR chain (as the inserts on the strip); click = its window
      if key ~= "clip" and hits[#hits] and hits[#hits][5] then
        local hh = hits[#hits][5]
        hh.type = "mrow"; hh.tr = tr; hh.key = key; hh.name = lab
        ST.mrow_zone.rows[#ST.mrow_zone.rows + 1] = { key = key, y0 = Y(v), y1 = Y(v + CP - 2.5) }
      end
      if f >= 0 then ST.row_key(148, v, 16, CP - 2.5, "▾", nil, true, 1, function()
        local en1 = reaper.TrackFX_GetEnabled(tr, f)
        gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
        local r = gfx.showmenu("Another plug-in…|Open / close its window|" .. (en1 and "Switch off (bypass)" or "Switch on") .. "||Remove (empty place)")
        if r == 1 then pick() elseif r == 2 then L.toggle_window(tr, f) elseif r == 3 then reaper.TrackFX_SetEnabled(tr, f, not en1)
        elseif r == 4 then reaper.Undo_BeginBlock(); reaper.TrackFX_Delete(tr, f); L.forget(); reaper.Undo_EndBlock("Console: master plug-in removed", -1) end
      end) end
    end
    add_tip(X(4), Y(488), X(W - 4), Y(505 + 4 * ST.PROW), HELP_COL,
      { "YOUR PLUG-INS", "Four free places for your own plug-ins. Chain: EQ → BUS COMP → places 1 – 3 → MULTIBAND → TAPE → place 4 → LIMITER.",
        "IN = on / off, the name = its window, ▾ = another plug-in, bypass or remove.",
        "Drag a name up / down = its place in the chain; the fourth place stays right before the limiter." }, true)
    STRETCH = saved
    -- only as tall as its rows: INSERTS moves up
    do
      local used = CV + #rows * CP + ((off and cf < 0) and CP or 0)
      local spare = 580 - (used + 6)
      if spare ~= 0 then ST.YOFF = ST.YOFF - spare end          -- four rows: INSERTS moves down a little
    end
  end

  -- MASTER INSERTS: extra plugins after COLOR, before MULTIBAND / TAPE / LIMITER (
  -- Transient or any other plugin); the limiter always stays last
  do
    local saved = STRETCH
    STRETCH = nil
    local list = M.ins_list(tr)
    local MAXR = 4
    local function choose()
      local extra = { { "REAPER FX browser…", "browser" } }
      for _, x in ipairs(IN.reg_submenus({ "eq", "dyn" })) do extra[#extra + 1] = x end
      return IN.choose({ "eq", "comp", "limit" }, extra)
    end
    local function add()
      local e = choose()
      if e == "browser" then
        IN.pick_reaper(tr, nil, M.ins_take)
        ST.notice("Choose a plug-in in REAPER's FX browser (double-click):\nit goes into this place.")
      elseif type(e) == "table" then M.ins_add(tr, e) end
    end
    header(580, W, "INSERTS" .. (#list > MAXR and (" (" .. #list .. ")") or ""), 0.55, 0.30, 0.70, nil)
    for k = 1, math.min(MAXR, #list) do
      local e = list[k]
      local v = 598 + (k - 1) * ST.PROW
      button(4, v + 3, 12, 11, "", e.enabled, 1, function() reaper.TrackFX_SetEnabled(tr, e.addr, not e.enabled) end)
      local x0, y0, x1, y1 = X(4) + S(16), Y(v), X(164), Y(v + ST.PROW - ST.PGAP)
      ST.glass(x0, y0, x1 - x0, y1 - y0)
      if show_txt then
        font_small()
        local t = e.name
        while #t > 1 and gfx.measurestr(t) > x1 - x0 - S(4) do t = utf8_chop(t) end
        ST.lset(e.enabled and ST.LCD.on or ST.LCD.dim, e.enabled and 1 or 0.75)
        no_flip = true; ltext(x0 + S(2), (y0 + y1) / 2, t); no_flip = false
      end
      ST.pdc_tip(x0, y0, x1, y1, tr, e.addr, e.name)
      add_hit(x0, y0, x1, y1, { type = "btn", click = function() ST.fx_click(tr, e.addr, gfx.mouse_cap) end,   -- a click = its window (2026-12-20)
        rclick = function()
          gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
          local r = gfx.showmenu("Open / close window|" .. (e.enabled and "Bypass" or "Enable") ..
            "||Replace with another plugin…|" .. (k > 1 and "" or "#") .. "Move up|" .. (k < #list and "" or "#") .. "Move down||Remove")
          if r == 1 then L.toggle_window(tr, e.addr)
          elseif r == 2 then reaper.TrackFX_SetEnabled(tr, e.addr, not e.enabled)
          elseif r == 3 then local n = choose(); if type(n) == "table" then M.ins_replace(tr, e, n) end
          elseif r == 4 then M.ins_move(tr, list, k, -1)
          elseif r == 5 then M.ins_move(tr, list, k, 1)
          elseif r == 6 then M.ins_remove(tr, e) end
        end })
    end
    if #list < MAXR then
      ST.row_key(4, 598 + #list * ST.PROW, 160, ST.PROW - ST.PGAP, "+  PLUGIN", nil, false, 1, add)
    end
    ST.MBOT_L = Y(598 + math.min(MAXR, #list + 1) * ST.PROW + 4)   -- where the left column ends (the MASTER card may move up)
    add_tip(X(4), Y(580), X(W - 4), Y(598 + MAXR * ST.PROW), HELP_COL,
      { "MASTER INSERTS", "Extra plugins on the master: after COLOR, before MULTIBAND / TAPE / LIMITER – the limiter always stays last.",
        "Your own plug-ins, or REAPER's.",
        "Click a name = its window; left key = bypass; right-click = replace, move up / down, remove." }, true)
    STRETCH = saved
  end

  -- jobb fél: MULTIBAND / TAPE / LIMITER + kalibráció / STREAMING METER
  ST.YOFF = 0
  local cx0 = cx
  cx = cx + S(W_ML) * FLOW_HX   -- the right column starts where the spread left column ends (1.101.319 widened the master)
  -- LOUDNESS TARGET card on top of the right column (the target picture; 2026-12-20): the platform, CALIBRATE and the
  -- result – it used to sit inside the LIMITER card and vanished with the limiter off
  do
    STRETCH = nil; ST.YOFF = 0
    header(24, W, "LOUDNESS TARGET", 0.408, 0.745, 0.361, nil)
    local bw = 50
    for i, t in ipairs(CAL.targets) do
      local u = 4 + ((i - 1) % 2) * (bw + 1)
      local v = 45 + math.floor((i - 1) / 2) * 16
      button(u, v, bw, 14, t.label, CAL.target == t.id, 1, function()
        CAL.target = t.id; reaper.SetExtState("Console", "cal_target", t.id, true)
      end)
      add_tip(X(u), Y(v), X(u + bw), Y(v + 14), HELP_COL, { "MASTER TARGET: " .. t.label, t.info, "Select, then press CALIBRATE." }, true)
    end
    local measuring = CAL.phase == "measure"
    local fast = CAL.phase == "fast"
    button(107, 45, 60, 14, "CALIBRATE", fast, 2, function() if CAL.phase == "idle" then CAL.start(tr, fx) end end)
    button(107, 61, 60, 14, measuring and "FINISH" or "REAL TIME", measuring, 1, function()
      if CAL.phase == "measure" then reaper.Main_OnCommand(1016, 0) elseif CAL.phase == "idle" then CAL.start_play(tr, fx) end
    end)
    add_tip(X(107), Y(45), X(167), Y(59), HELP_COL,
      { "AUTOMATIC MASTER CALIBRATION", CAL.cur().info,
        "REAPER works through the song once, faster than it plays, and measures integrated loudness and true peak (ITU-R BS.1770).",
        "Then it sets the limiter THRESH and CEILING (and the Master Trim if the song must get quieter) to hit the target;",
        "the built-in limiter is switched on for it. The result is checked on the loudest 20 seconds.",
        "You hear nothing and cannot work meanwhile; a time selection is measured on its own.",
        CAL.msg ~= "" and ("Last: " .. CAL.msg) or "Use REAL TIME if a plug-in or hardware in the project only works in real time." }, true)
    add_tip(X(107), Y(61), X(167), Y(75), HELP_COL, { "CALIBRATE IN REAL TIME", CAL.cur().info,
        "The same while you listen: the song is played from the start and the Console Meter measures it.",
        "It ends by itself at the last item (or measures the time selection); FINISH = take what is measured so far.",
        CAL.msg ~= "" and ("Last: " .. CAL.msg) or "For projects with hardware or plug-ins that only work in real time." }, true)
    if show_txt then
      local t = CAL.cur()
      font_small(); ST.glass(X(4), Y(84) - S(6.5), X(164) - X(4), S(13)); ST.lset(ST.LCD.on)
      local txt = measuring and string.format("now %s LUFS   %s", reaper.gmem_read(3102) > -70 and string.format("%.1f", reaper.gmem_read(3102)) or "–", CAL.left())
                  or string.format("target %d LUFS · %d dBTP", t.lufs, t.tp)
      if fast then txt = (CAL.pass or 1) == 1 and "measuring the whole song…" or "checking the loudest part…" end
      if not measuring and CAL.done_t and reaper.time_precise() - CAL.done_t < 25 then
        if CAL.err then txt = "✗ " .. (CAL.short or "not set – see the tip"); ST.lset(ST.LCD.hot) else txt = "✓ " .. (CAL.short or "") end
      end
      no_flip = true; ctext_fit(X(84), Y(84), txt, S(160)); no_flip = false
    end
    ST.YOFF = 70     -- MULTIBAND, TAPE, LIMITER and the meter come under it
  end
  STRETCH = ST.MASTER_R
  header(462, W, "MULTIBAND", 0.360, 0.470, 0.560, function() M.open_module(tr, 113) end)
  pbtn(tr, fx, 18, 130, 465, 34, "IN", 1)
  ST.slot_key(tr, "xcomp", 106, 465)
  local function grbar(v0, val)
    ST.glass(X(56), Y(v0), X(164) - X(56), S(8))
    local w = math.min(val or 0, 12) / 12 * (X(164) - X(56))
    if w >= 1 then ST.lset(ST.LCD.on); gfx.rect(X(164) - w, Y(v0) + 1, w, S(8) - 2, 1) end
    if show_txt then font_small(); rgb(0.08, 0.08, 0.09); ltext(X(6), Y(v0 + 4), val and string.format("GR %.1f dB", val) or "GR –") end
    if not val then add_tip(X(4), Y(v0 - 2), X(164), Y(v0 + 10), HELP_COL, { "GAIN REDUCTION", ST.LG.lang() == "hu"
      and "Ez a plugin nem közli a REAPER-rel, mennyit halkít, ezért itt nincs érték." or "This plug-in does not tell REAPER how much it turns down, so there is no value here." }, true) end
  end
  if ST.mod_on(tr, fx, 18) then grbar(481, gr("xcomp")) end
  do local xf = L.find_fx(tr, M.FX.xcomp)
    if xf >= 0 and not M.is_builtin(tr, "xcomp", xf) then ST.own_cover(tr, "xcomp", 4, 478, W - 4, 491, xf) end end

  -- right column folds like the strips:
  -- an empty or switched-off module keeps only what it shows, the cards below move up
  if not ST.mod_on(tr, fx, 18) then ST.YOFF = ST.YOFF - 24 end
  header(494, W, "TAPE", 0.75, 0.55, 0.30, function() M.open_module(tr, 114) end)
  local mtape = function() IN.tape_menu(tr, M.FX.tape, M.tape_mover) end
  if L.find_fx(tr, M.FX.tape) >= 0 then      -- an empty place has one key only
    pbtn(tr, fx, 23, 130, 497, 34, "IN", 1)
    local tn = IN.tape_name(tr, M.FX.tape)
    local td = tn and IN.REG.which(tn, "tape")
    local lab = td and ((ST.short(td.label)):gsub("%s*%b()%s*$", "")) or (tn and ((ST.short(tn)):gsub("%s*%b()%s*$", ""))) or "PLUG-IN"
    button(62, 497, 64, 11, lab .. " ▾", false, 1, mtape)
    add_tip(X(62), Y(497), X(126), Y(508), HELP_COL, { "TAPE / CHARACTER", "Click = your own tape / character plug-in",
      "from the plug-in menu; it goes before the LIMITER." }, true)
  end
  -- TAPE CONTROL: a ToTape9 fő paraméterei közvetlenül a felületen
  do
    local saved = STRETCH
    STRETCH = nil
    local tf = L.find_fx(tr, M.FX.tape)
    local tnm = tf >= 0 and (IN.tape_name(tr, M.FX.tape) or ""):lower() or ""
    local kr0 = KNOB_R
    if tf >= 0 then KNOB_R = 20.6; ST.YOFF = ST.YOFF + 5 end
    if tf >= 0 and not L.is_totape(tnm) then
      -- your own tape / character plug-in: IYLAV's four controls greyed, the cover opens your plug-in
      for i, lab in ipairs({ "DRIVE", "TONE", "BUMP", "FLUTTER" }) do
        knob({ 20 + (i - 1) * 40, 130, 10, 0, 1, 0, 6, false, lab, 4, get = function() return 0 end, set = function() end })
      end
      ST.own_cover(tr, nil, 4, 94, 166, 160, tf, ((ST.short(IN.tape_name(tr, M.FX.tape))):gsub("%s*%b()%s*$", "")))
    elseif tf >= 0 then
      local defs = { { "^input", 0, "INPUT" }, { "^tilt", 1, "TILT" }, { "^bias", 5, "BIAS" }, { "^flut", 3, "FLUTTER" } }
      local np = reaper.TrackFX_GetNumParams(tr, tf)
      for i, d in ipairs(defs) do
        local pi = L.param(tr, tf, d[1]) or (d[2] < np and d[2]) or nil
        if pi then fx_knob(tr, tf, pi, 20 + (i - 1) * 40, 130, 10, d[3], nil, 6, true) end
      end
      add_tip(X(4), Y(100), X(166), Y(152), HELP_COL,
        { "TAPE (Airwindows ToTape9)", "INPUT = drive into the tape, TILT = darker / brighter, BIAS = under / over-biased,",
          "FLUTTER = speed wobble. Click the TAPE header for all controls.", "Double-click a knob = default." }, true)
    else
      ST.row_key(4, 103.5, 160, ST.PROW - ST.PGAP, "+  YOUR TAPE PLUG-IN", nil, false, 1, function() M.pick_tape(tr) end, mtape)
      add_tip(X(6), Y(104), X(164), Y(120), HELP_COL, { "TAPE", "Click = choose your own tape / character plug-in; it goes before the LIMITER." }, true)
    end
    if tf >= 0 then KNOB_R = kr0; ST.YOFF = ST.YOFF + 4 end
    STRETCH = saved
  end

  if L.find_fx(tr, M.FX.tape) < 0 then ST.YOFF = ST.YOFF - 36 end
  header(516, W, "LIMITER", 0.700, 0.270, 0.190, function() M.open_module(tr, 115) end)
  pbtn(tr, fx, 19, 130, 519, 34, "IN", 1)
  ST.slot_key(tr, "lim", 106, 519)
  local lim_on = ST.mod_on(tr, fx, 19)   -- limiter off: only its header and IN (2026-12-19)
  if lim_on then grbar(535, gr("lim")) end
  local lim_f = L.find_fx(tr, M.FX.lim)
  local lim_own = lim_f >= 0 and not M.is_builtin(tr, "lim", lim_f)
  if lim_on and lim_own then ST.own_cover(tr, "lim", 4, 532, W - 4, 545, lim_f) end
  -- automata kalibráció: cél kiválasztása + CALIBRATE (a nyújtás előtti koordinátákkal) – modern: the LOUDNESS TARGET card
  if lim_on then ST.YOFF = ST.YOFF - 39 end   -- knob labels sit under the GR bar, not on it
  if lim_on then
  local kr0 = KNOB_R; KNOB_R = 22
  mk(20, 35, 568, 10, -24, 0, -3, 1, false, "THRESH", 13)
  mk(21, 85, 568, 10, -12, 0, -1, 3, false, "CEILING", 13)
  mk(22, 135, 568, 10, 1, 1000, 100, 1, true, "RELEASE", 3)
  KNOB_R = kr0
  ST.YOFF = ST.YOFF + 5
  end

  if not lim_on then ST.YOFF = ST.YOFF - 122 end
  ST.MBOT_R = Y(590)
  streaming_meter(tr, W, gr)

  cx = cx0
  -- the MASTER card moves up into the room the columns above leave, never above the middle of the master column ; the fader grows, its bottom stays
  local U = 0
  do
    ST.YOFF = 0; STRETCH = ST.MASTER
    local ytop = Y(768)
    local mid = (Y(0) + Y(H_UNITS)) / 2
    local bot = math.max(ST.MBOT_L or ytop, ST.MBOT_R or ytop) + S(10)
    U = math.floor(math.max(0, math.min(ytop - bot, ytop - mid)) / s)
    -- EQ and BUS COMP both opened: the left column would run under the MASTER card, so the graph on top gives the missing room
    local over = ((ST.MBOT_L or ytop) - ytop) / s + (74 - ST.MET_GROW)
    ST.MET_GROW = math.max(42, math.min(74, math.floor(74 - over)))
  end
  ST.YOFF = -U
  MON.cards(U)
  STRETCH = ST.MASTER   -- not moved with the strips: the master's left column reaches down to its MIX part (1.101.279)
  if U > 0 then
    ST.MUP_C = ST.MUP_C or {}
    local key = U
    if not ST.MUP_C[key] then
      local t = {}
      for _, e in ipairs(ST.MASTER) do t[#t + 1] = { e[1], e[2] } end
      t[#t + 1] = { 859, U }
      table.sort(t, function(p1, p2) return p1[1] < p2[1] end)
      ST.MUP_C = { [key] = t }
    end
    STRETCH = ST.MUP_C[key]
  end
  mixer_part(tr, 340, true)
  MON.draw()
  if (MON.t0 or 0) == 0 then MON.t0 = reaper.time_precise() elseif not MON.asked and reaper.time_precise() - MON.t0 > 3 then MON.old_output() end
  ST.YOFF = 0
end

local function draw_master_plain(tr)
  name_plate(W_MASTER, "MASTER", tr, nil)
  if show_txt then font_small(); rgb(0.25, 0.25, 0.27); ctext(X(W_MASTER / 2), Y(300), "(no Master Channel)") end
  mixer_part(tr, W_MASTER, true)
end

-- A channel whose strip plug-in was deleted stays in the Console as a plain column: name, input, pan, fader, MUTE … MON and one key that puts a
-- strip back. The Console does not put it back by itself. Only tracks that had a strip here (measuring and reference tracks never do).
-- 1.5 s of patience: a strip that is being replaced (a new version, a new track) is away for a moment.
ST.BARE = { had = {}, since = {} }
function ST.is_bare(tr, has, now)
  local B, g = ST.BARE, reaper.GetTrackGUID(tr)
  if has then B.had[g] = true; B.since[g] = nil; return false end
  if not B.had[g] or A.is_bus(tr) then return false end
  B.since[g] = B.since[g] or now
  return now - B.since[g] >= 1.5
end
function ST.set_auto_arm(on)
  reaper.SetExtState("Console", "auto_arm", on and "1" or "0", true)      -- the Engine does the rest
  local hu = ST.LG.lang() == "hu"
  ST.notice(on and (hu and "AUTO REC be: a kijelölt sáv felvételre kész." or "AUTO REC on: the track you select is ready to record.")
    or (hu and "AUTO REC ki: csak az a sáv vesz fel, amelyiknek megnyomod a REC gombját." or "AUTO REC off: only a track whose REC key you press records."))
end
function ST.add_strip(tr)
  reaper.Undo_BeginBlock()
  local ok = L.add_ctrl(tr) >= 0
  reaper.Undo_EndBlock("Console: add the channel strip", -1)
  if not ok then ST.notice("Channel_Strip.jsfx was not found – run the installer again, then restart REAPER.") end
end
function ST.draw_bare(tr)
  local W = 160
  FLOW_HX, ST.SW_PAD = W_STRIP / 160, 12
  ST.CARDS_ON, STRETCH = true, ST.mixU(ST.STRIP)
  local ok, err = pcall(function()
    ST.PLATE = nil
    ST.card(X(3), Y(24), X(157), Y(FADER_END + 17), "foot", 0)
    ST.PLATE, ST.PLATE_X, ST.SCREWED = Y(24), X(3), false
    ST.strip_card = function(u0, v0, u1, v1, on) ST.card(X(u0), Y(v0), X(u1), Y(v1), on, math.floor(S(18) + 0.5)) end
    name_plate(W, string.format("%02d", math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER"))) .. " " .. select(2, reaper.GetTrackName(tr)), tr,
      function() select_track(tr) end, "no strip")
    if show_txt then font_small(); rgb(0.10, 0.10, 0.11); 
      local hu = ST.LG.lang() == "hu"
      ctext(X(W / 2), Y(96), hu and "A csatornacsíkot törölték." or "The channel strip was removed.")
      ctext(X(W / 2), Y(110), hu and "A sáv és a felvétel megvan." or "Track and recordings are safe.")
    end
    local bu = W / 2 - 50 / FLOW_HX                  -- (a key's width is not spread with the strip)
    button(bu, 124, 100, 16, "ADD STRIP", true, 1, function() ST.add_strip(tr) end)
    add_tip(X(bu), Y(124), X(W - bu), Y(140), HELP_COL, { "ADD STRIP", "Puts the channel strip back on this track." }, true)
    mixer_part(tr, W, false, nil, nil, true)
  end)
  ST.CARDS_ON = false; ST.PLATE = nil; FLOW_HX, ST.SW_PAD = 1, nil
  if not ok then error(err, 0) end
end

-- ======================================================================= oszlopok összegyűjtése
local function folded_ancestor(tr)
  local p = reaper.GetParentTrack(tr)
  while p do
    if folded[reaper.GetTrackGUID(p)] then return true end
    p = reaper.GetParentTrack(p)
  end
  return false
end

local function columns()
  local cols, now = {}, reaper.time_precise()
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local c = L.find_ctrl(tr)
    local bare = ST.is_bare(tr, c >= 0, now)
    -- P_EXT:ConsoleHide = "1": a track another part of IYLAV hides (e.g. a Drum Sampler mic the kit does not have)
    if (c >= 0 or bare) and not folded_ancestor(tr)
       and select(2, reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleHide", "", false)) ~= "1" then
      cols[#cols + 1] = { kind = bare and "bare" or "strip", tr = tr, fx = not bare and c or nil, w = W_STRIP,
                          depth = reaper.GetTrackDepth(tr),
                          folder = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5 }
    end
  end
  cols[#cols + 1] = { kind = "addtrk", w = 72 }
  cols[#cols + 1] = { kind = "auxret", w = W_AUXCOL }
  for k = 1, A.N do
    local bt = A.bus(k, false)
    if bt and L.find_ctrl(bt) < 0 then
      local gc = G.find_ctrl(bt)
      local bkind = (k == 5 and "reverb") or (k == 6 and "delay") or "group"
      cols[#cols + 1] = { kind = "aux", tr = bt, k = k, w = W_AUX, gc = gc >= 0 and gc or nil, bkind = bkind }
    end
  end
  local mt = reaper.GetMasterTrack(0)
  local mc = M.find_ctrl(mt)
  cols[#cols + 1] = mc >= 0 and { kind = "master", tr = mt, fx = mc, w = W_MASTER } or { kind = "masterplain", tr = mt, w = W_MASTER }
  return cols
end

-- ======================================================================= fő ciklus
local scroll = 0
local last_touched = nil
drag, last_cap = nil, 0
local total_w = 0

-- ======================================================================= egy monitor: DOCK / WINDOW
function ST.single_screen()
  local now = reaper.time_precise()
  if not ST.scr_t or now - ST.scr_t > 2 then
    ST.scr_t = now
    local _, sec = WL.monitors()
    ST.scr_single = sec == nil
  end
  return ST.scr_single
end
-- a felső eszköztár gombja világít, ha a Console ablakként van a fő képernyőn
function ST.view_light()
  local id = tonumber(reaper.GetExtState("Console", "view_cmd_id")) or 0
  if id == 0 then
    local nm = reaper.GetExtState("Console", "view_cmd_name")
    id = nm ~= "" and reaper.NamedCommandLookup("_" .. nm) or 0
  end
  if id == 0 then return end
  -- two screens: lit while the Console is open; one screen: lit in window mode
  local on = ((not ST.single_screen()) or gfx.dock(-1) & 1 == 0) and 1 or 0
  if reaper.GetToggleCommandState(id) ~= on then reaper.SetToggleCommandState(0, id, on); reaper.RefreshToolbar2(0, id) end
end
function ST.set_win_mode(m)
  reaper.SetExtState("Console", "single_mode", m, true)
  if m == "window" then
    local prim = WL.monitors()
    gfx.dock(0, prim[1] + 10, prim[2] + 40, prim[3] - prim[1] - 20, prim[4] - prim[2] - 70)
  else
    gfx.dock(WL.bottom_dock())
  end
end

-- the track view (TCP) on / off – the EDIT key. Off at start. Two screens: REAPER's main window is hidden / shown
-- (needs js_ReaScriptAPI; "tcp_hidden" tells the Engine that the hidden main window is ours, not REAPER in the background)
ST.TCP = {}
function ST.TCP.can() return WL.HAS_JS and reaper.JS_Window_Show ~= nil end
function ST.TCP.get()
  if ST.TCP.can() then return reaper.GetExtState("Console", "tcp_hidden") ~= "1" end
  return ST.single_screen() and gfx.dock(-1) & 1 == 1 or not ST.single_screen()
end
function ST.TCP.set(on)
  local h = reaper.GetMainHwnd()
  if ST.TCP.can() then
    reaper.SetExtState("Console", "tcp_hidden", on and "0" or "1", false)
    reaper.JS_Window_Show(h, on and "SHOW" or "HIDE")
  end
  -- one screen: the Console docks under the tracks while they are shown, fills the screen while they are hidden
  if ST.single_screen() then ST.set_win_mode(on and "dock" or "window") end
  if on and reaper.JS_Window_SetForeground then reaper.JS_Window_SetForeground(h) end
end
ST.TCP.two = ST.TCP.can

-- count-in before recording on the CLICK key's right-click
-- REAPER keeps it per project; countin_lib.lua remembers the choice for every project (1.101.422)
function ST.countin_menu()
  if ST.CI == nil then local ok, m = pcall(dofile, dir .. "countin_lib.lua"); ST.CI = ok and m or false end
  local C = ST.CI
  if not C or not C.can() then reaper.Main_OnCommand(40363, 0) return end
  local now, f, opts = C.now(), C.flags(), { 1, 2, 4 }
  local t = { (now == 0 and "!" or "") .. "Count-in: off" }
  for _, b in ipairs(opts) do t[#t + 1] = (now == b and "!" or "") .. "Count-in: " .. b .. (b == 1 and " bar" or " bars") end
  t[#t + 1] = "|" .. ((f & 4 == 4) and "!" or "") .. "Click while recording"
  t[#t + 1] = ((f & 2 == 2) and "!" or "") .. "Click in playback"
  t[#t + 1] = "|Metronome settings…"
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(t, "|"))
  if r <= 0 then return end
  if r == 1 then C.choose(0)
  elseif r <= #opts + 1 then
    if not C.choose(opts[r - 1]) then ST.notice("The count-in could not be set – REAPER's metronome window opens."); reaper.Main_OnCommand(40363, 0) end
  elseif r == #opts + 2 then C.toggle(4)
  elseif r == #opts + 3 then C.toggle(2)
  else reaper.Main_OnCommand(40363, 0) end
end

-- ======================================================================= TRANSPORT (az ablak alján, rögzítve)
-- 1.101.449: a metal plate with one big red display, large
-- light keys with lamps, and the small keys in two rows. TB = its height in units
local TB = 64                     -- one row
local ts = 1                      -- transport skála
local TR_END = 1900                     -- a transport teljes szélessége egységben (rajzoláskor frissül)
local tbh = 64                    -- transport-sáv magassága pixelben
-- the function keys are placed one after the other from ST.TV on (a virtual strip, drawn at 0.8 of its length from ST.TVX on)
ST.TV, ST.TVX, ST.TK = 10000, 800, 0.8
local function TX(u)
  if u < ST.TV then return u * ts end
  return (ST.TVX + (u - ST.TV) * ST.TK) * ts
end
local function TY(v) return gfx.h - tbh + v * ts end
function ST.BY(v) return gfx.h - tbh + v * ts end          -- the plate itself: display and large keys

function ST.tscale() return math.max(0.5 * RET(), math.min(1.1 * RET(), gfx.h / 1000, gfx.w / TR_END)) end
local function font_lcd(sz) gfx.setfont(3, "Arial", math.max(9, math.floor(sz * ts * math.sqrt(FS) + 0.5)), string.byte("b")) end

-- süllyesztett LCD-ablak
-- the target picture's transport (2026-12-20, finishing the transport bar): light digits on the dark displays, grey labels,
-- a fine edge round each display, thin separators between the key groups
function ST.lcdc(sub) if sub then ST._gset(0.72, 0.25, 0.17, 1) else ST._gset(1.0, 0.37, 0.24, 1) end end
function ST.tsep(u) end                         -- (separators between groups: not on the metal plate)
local function lcd(x, y, w, h)
  local q, b = TX(5), math.max(2, math.floor(TX(4)))
  ST._gset(1, 1, 1, 0.28); ST.rbox(x - b, y - b + math.max(1, TX(0.8)), w + 2 * b, h + 2 * b, q + b)
  ST._gset(0.065, 0.060, 0.057, 1); ST.rbox(x - b, y - b, w + 2 * b, h + 2 * b, q + b)
  ST._gset(0.150, 0.040, 0.030, 1); ST.rbox(x, y, w, h, q)
  ST.LK.raw_grad(x + q, y, w - 2 * q, h, 0.115, 0.030, 0.023, 1, 0, 0, 0, 0, 0.075 / h, 0.018 / h, 0.013 / h, 0)
end
local function lcd_glare() end
-- a text of the display with a little glow round it
function ST.lcd_text(t, x, y)
  local d = math.max(1, TX(1.3))
  ST._gset(1.0, 0.30, 0.18, 0.10)
  for k = 0, 7 do gfx.x, gfx.y = x + math.cos(k * math.pi / 4) * d, y + math.sin(k * math.pi / 4) * d; gfx.drawstr(t) end
  ST.lcdc(); gfx.x, gfx.y = x, y; gfx.drawstr(t)
end
-- one key of the transport: a light, moulded key in a dark recess; lit = it glows in the given colour (c), press = pushed in.
-- Returns the middle of its face. All keys of the bar are made by this
function ST.hkey(x, y, w, h, c, press)
  x, y, w, h = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(w + 0.5), math.floor(h + 0.5)
  local m = math.max(1, math.floor(TX(1.3) + 0.5))
  local e = ST.LK.key(w + 2 * m, h + 2 * m, c and c.k or 0, press)
  if e then
    for k = 1, 3 do                          -- the shadow of the key bank on the plate
      local d = math.max(1, math.floor(TX(k * 0.9) + 0.5))
      ST._gset(0, 0, 0, 0.13); gfx.rect(x - m + d, y - m + e.h, e.w, d, 1)
    end
    gfx.a, gfx.mode = 1, 0
    if c then                                -- the lamp behind it shines on the plate
      for k = 2, 1, -1 do local d = math.max(1, math.floor(TX(k * 1.1) + 0.5)); ST._gset(c[1], c[2], c[3], 0.05); ST.rbox(x - m - d, y - m - d, e.w + 2 * d, e.h + 2 * d, d + 1) end
    end
    gfx.a, gfx.mode = 1, 0
    gfx.blit(e.id, 1, 0, 0, 0, e.w, e.h, x - m, y - m, e.w, e.h)
    return x + w / 2, y - m + e.h * ((press and 0.47 or 0.445)), y - m + (press and TX(1.2) or 0), e.h
  end
  local b, q, G = math.max(1, math.floor(TX(2) + 0.5)), TX(2.5), ST._gset
  G(1, 1, 1, 0.20); ST.rbox(x - b, y - b + math.max(1, TX(0.8)), w + 2 * b, h + 2 * b, q + b)
  G(0.085, 0.080, 0.075, 1); ST.rbox(x - b, y - b, w + 2 * b, h + 2 * b, q + b)
  local lip = math.max(1, math.floor(TX(press and 1 or 3) + 0.5))
  if press then local d = math.max(1, math.floor(TX(1.2))); y, h = y + d, h - d end
  local r_, g_, b_, m = 0.30, 0.295, 0.285, press and 0.88 or 1
  if c then r_, g_, b_ = c[1], c[2], c[3] end
  G(r_ * 0.58 * m, g_ * 0.58 * m, b_ * 0.58 * m, 1); ST.rbox(x, y, w, h, q)
  G(math.min(1, r_ * 1.04) * m, math.min(1, g_ * 1.04) * m, math.min(1, b_ * 1.04) * m, 1); ST.rbox(x, y, w, h - lip, q)
  local i = math.max(1, math.floor(TX(2.2) + 0.5))
  local fw, fh = w - 2 * i, h - lip - 2 * i
  if fw > 2 and fh > 2 then
    local d = 0.13 / fh * m
    ST.LK.raw_grad(x + i, y + i, fw, fh, r_ * 0.90 * m, g_ * 0.90 * m, b_ * 0.90 * m, 1, 0, 0, 0, 0, d * r_, d * g_, d * b_, 0)
  end
  return x + w / 2, y + (h - lip) / 2
end
ST.KLIT = { { 0.97, 0.62, 0.33, k = 2 }, { 1.0, 0.37, 0.24, k = 3 }, { 0.97, 0.62, 0.33, k = 2 }, green = { 0.60, 0.82, 0.47, k = 1 }, amber = { 0.97, 0.62, 0.33, k = 2 } }   -- lit keys
-- a word on a transport key (1.101.467): cream, or glowing in the lamp's colour
function ST.klabel(x, y, t, c)
  local keep = ST.KEEP
  no_flip, ST.KEEP = true, true
  if c then
    ST._gset(0, 0, 0, 0.45); ctext(x, y - math.max(1, TX(0.8)), t)
    ST._gset(c[1] + (1 - c[1]) * 0.24, c[2] + (1 - c[2]) * 0.24, c[3] + (1 - c[3]) * 0.24, 1)
  else ST._gset(0, 0, 0, 0.6); ctext(x, y - math.max(1, TX(0.8)), t); ST._gset(0.86, 0.83, 0.76, 1) end
  ctext(x, y, t)
  no_flip, ST.KEEP = false, keep
end
-- a transport key: picture only
function ST.bkey(u, w, icon, lit, c, fn, hold)
  local v, h = 12, 40
  local ht = HL.TIPS["KEY:" .. icon]
  if ht then add_tip(TX(u), TY(v), TX(u + w), TY(v + h), HELP_COL, ht, true) end
  local kid = 900000000 + math.floor(u)
  local press = ST.TFL[kid] and reaper.time_precise() - ST.TFL[kid] < 0.18
  local mx, my, top, eh = ST.hkey(TX(u), TY(v), TX(w), TX(h), lit and c or nil, press)
  local r, G = TX(7.6), ST._gset
  local ink = icon == "rec" and not lit and { 0.93, 0.24, 0.17 } or { 0.90, 0.87, 0.80 }
  G(ink[1], ink[2], ink[3], 1)
  local function tri(cx0, d) gfx.triangle(cx0 - d * r * 0.5, my - r * 0.68, cx0 - d * r * 0.5, my + r * 0.68, cx0 + d * r * 0.62, my) end
  local function bar(a, wd) gfx.rect(mx + a * r, my - r * 0.68, wd * r, r * 1.36, 1) end
  if top and ST.LK.kico(icon, false, eh, lit and c.k or 0, mx, top) then
  elseif icon == "play" then r = r * 1.2; tri(mx, 1)
  elseif icon == "stop" then bar(-0.68, 1.36)
  elseif icon == "pause" then bar(-0.68, 0.48); bar(0.20, 0.48)
  elseif icon == "rec" then gfx.circle(mx, my, r * 0.80, 1, 1)
  elseif icon == "rew" then tri(mx - r * 0.55, -1); tri(mx + r * 0.55, -1)
  elseif icon == "ff" then tri(mx - r * 0.55, 1); tri(mx + r * 0.55, 1)
  elseif icon == "start" then bar(-0.95, 0.26); tri(mx + r * 0.2, -1)
  elseif icon == "end" then tri(mx - r * 0.2, 1); bar(0.70, 0.26)
  elseif icon == "loop" then
    for j = 0, 2 do gfx.arc(mx, my, r * 0.95 - j * 0.6, 0.3, 2 * math.pi - 0.3, 1) end
    gfx.triangle(mx + r * 0.05, my - r * 1.35, mx + r * 0.05, my - r * 0.5, mx + r * 0.6, my - r * 0.92)
  else ST.ticon(icon, mx, my, r * 1.15, false) end
  local function click(...) local rv = fn(...); ST.tk_feedback(kid, icon); return rv end
  add_hit(TX(u), TY(v), TX(u + w), TY(v + h), hold and { type = "hold", fn = click } or { type = "btn", click = click })
end

-- the jog wheel: pictures hw_jog / hw_jogdot, tools/jog_wheel.py
-- It moves the edit cursor and lets REAPER's own scrub make the sound (CSurf_ScrubAmt: 75 units = one second, measured in 7.86).
-- While it turns, REAPER's scrub preference is on and its speed limit off; afterwards the user's own setting is back.
ST.JOG = { a = -0.6, UNIT = 75, TURN = 2 }        -- TURN = seconds in one turn
function ST.jog(u)
  local x, y, d = TX(u), TY(32), TX(54)
  local w = ST.LK.part("hw_jog", d); if w then ST.LK.blit(w, x, y) end
  local p = ST.LK.part("hw_jogdot", d * 0.20); if p then ST.LK.blit(p, x + math.cos(ST.JOG.a) * d * 0.235, y + math.sin(ST.JOG.a) * d * 0.235) end
  add_hit(x - d / 2, y - d / 2, x + d / 2, y + d / 2, { type = "jog", r = d * 0.4 })
  add_tip(x - d / 2, y - d / 2, x + d / 2, y + d / 2, HELP_COL, { "JOG WHEEL",
    "Drag sideways or up / down, or turn the mouse wheel over it: the cursor moves and you hear the sound.",
    "Shift = fine.   Double-click = back to where you started.",
    "One turn = 2 seconds. Playback stops when you take the wheel; it does nothing while recording." }, true)
end
function ST.JOG.begin()
  local J = ST.JOG
  if (reaper.GetPlayState() & 4) == 4 or ST.CAL.phase ~= "idle" then return false end      -- (stopping would end a CALIBRATE too early)
  if J.on then return true end
  if reaper.GetPlayState() ~= 0 then
    local p = reaper.GetPlayPosition(); reaper.Main_OnCommand(1016, 0); reaper.SetEditCurPos(p, false, false)
  end
  local c = reaper.GetCursorPosition()
  local pr = reaper.EnumProjects(-1)
  if not J.home or J.proj ~= pr or math.abs(c - (J.last or -1)) > 0.001 then J.home = c end
  J.proj = pr
        -- several turns after each other: one starting point
  J.on, J.pos = true, c                         -- pos = where the wheel stands: REAPER's scrub runs a little past it
  if J.mode == nil and reaper.get_config_var_string then
    local ok, v = reaper.get_config_var_string("scrubmode")
    if ok and tonumber(v) then J.mode = v; reaper.set_config_var_string("scrubmode", tostring(math.floor(tonumber(v)) | 5), 0) end
  end
  return true
end
function ST.JOG.move(sec)
  local J = ST.JOG
  if sec == 0 or not J.begin() then return end
  sec = math.max(sec, -J.pos); J.pos = J.pos + sec
  if J.mode then reaper.CSurf_ScrubAmt(sec * J.UNIT) else reaper.SetEditCurPos(J.pos, true, false) end
  J.a = (J.a + sec / J.TURN * 2 * math.pi) % (2 * math.pi)
  J.t = reaper.time_precise()
end
function ST.JOG.stop()
  local J = ST.JOG
  if J.mode then reaper.set_config_var_string("scrubmode", J.mode, 0); J.mode = nil end
  if J.on then
    J.on = nil
    if reaper.GetPlayState() == 0 then reaper.Main_OnCommand(1016, 0) end      -- the scrub is running down: end it
    reaper.SetEditCurPos(J.pos, true, false)          -- exactly where the wheel stands; the track view follows
    J.last = J.pos
  end
end
function ST.JOG.tick()
  local J = ST.JOG
  if J.on and not (drag and drag.kind == "jog") and reaper.time_precise() - (J.t or 0) > 0.35 then J.stop() end
end
function ST.JOG.back()
  local J = ST.JOG
  J.stop()
  -- only while the cursor still stands where the wheel left it, in the same project
  if J.home and (reaper.GetPlayState() & 4) == 0 and J.proj == reaper.EnumProjects(-1) and math.abs(reaper.GetCursorPosition() - (J.last or -1)) <= 0.001 then reaper.SetEditCurPos(J.home, true, false); J.last = J.home end
end
reaper.atexit(function() if ST.JOG.mode then ST.JOG.stop() end end)

-- nagy 3D gomb ikonnal; lit: 1 zöld, 2 piros, 3 sárga

-- transport icons (drawn, scale with the bar): piano roll, globe, book, agent, tuning fork, help, info, folder,
-- metronome, headphones, A/B, sliders, plug, speed gauge
function ST.ticon(icon, mx, my, r, lit)
  if not icon then return end
  local ir, ig, ib = gfx.r, gfx.g, gfx.b
  local lw = math.max(1, r * 0.12)
  local function L(x1, y1, x2, y2) gfx.line(x1, y1, x2, y2, 1); if lw > 1.4 then gfx.line(x1 + 1, y1, x2 + 1, y2, 1) end end
  local function R(x, y, w, h, f) gfx.rect(x, y, w, h, f and 1 or 0) end
  local function C(x, y, rr, f) gfx.circle(x, y, rr, f and 1 or 0, 1) end
  if icon == "pianoroll" then
    -- piano keyboard: 7 white keys, 5 black keys (C D E F G A B)
    -- drawn as lines in the icon colour only: outline, key gaps, black keys filled
    local x0, y0, w, h = mx - r * 1.2, my - r * 0.85, r * 2.4, r * 1.7
    R(x0, y0, w, h, false); R(x0 + 1, y0 + 1, w - 2, h - 2, false)
    local kw = w / 7
    for k = 1, 6 do gfx.line(x0 + k * kw, y0 + h * 0.58, x0 + k * kw, y0 + h, 1) end
    for _, k in ipairs({ 1, 2, 4, 5, 6 }) do R(x0 + k * kw - kw * 0.28, y0, kw * 0.56, h * 0.58, true) end
    for _, k in ipairs({ 3, 7 }) do gfx.line(x0 + k * kw, y0, x0 + k * kw, y0 + h, 1) end
  elseif icon == "globe" then
    C(mx, my, r, false); C(mx, my, r - 1, false)
    gfx.arc(mx, my, r, -0.0, math.pi, 1)
    for _, k in ipairs({ -0.45, 0.45 }) do L(mx - r * math.sqrt(1 - k * k), my + k * r, mx + r * math.sqrt(1 - k * k), my + k * r) end
    L(mx - r, my, mx + r, my)
    for t = 0, 19 do local a1, a2 = -math.pi / 2 + t * math.pi / 20, -math.pi / 2 + (t + 1) * math.pi / 20
      L(mx + math.cos(a1) * r * 0.45, my + math.sin(a1) * r, mx + math.cos(a2) * r * 0.45, my + math.sin(a2) * r)
      L(mx - math.cos(a1) * r * 0.45, my + math.sin(a1) * r, mx - math.cos(a2) * r * 0.45, my + math.sin(a2) * r) end
    L(mx, my - r, mx, my + r)
  elseif icon == "book" then
    -- open encyclopedia: two pages, a spine and text lines
    L(mx, my - r * 0.75, mx, my + r * 0.9)
    L(mx, my - r * 0.75, mx - r * 1.1, my - r * 0.95); L(mx - r * 1.1, my - r * 0.95, mx - r * 1.1, my + r * 0.7); L(mx - r * 1.1, my + r * 0.7, mx, my + r * 0.9)
    L(mx, my - r * 0.75, mx + r * 1.1, my - r * 0.95); L(mx + r * 1.1, my - r * 0.95, mx + r * 1.1, my + r * 0.7); L(mx + r * 1.1, my + r * 0.7, mx, my + r * 0.9)
    for k = 0, 2 do local yy = my - r * 0.45 + k * r * 0.4
      L(mx - r * 0.85, yy - r * 0.08, mx - r * 0.2, yy + r * 0.02); L(mx + r * 0.2, yy + r * 0.02, mx + r * 0.85, yy - r * 0.08) end
  elseif icon == "agent" then
    -- AI sparkles: one big four-point star and two small ones
    local function star(sx, sy, ss)
      local t = ss * 0.22
      gfx.triangle(sx, sy - ss, sx + t, sy, sx - t, sy); gfx.triangle(sx, sy + ss, sx + t, sy, sx - t, sy)
      gfx.triangle(sx - ss, sy, sx, sy - t, sx, sy + t); gfx.triangle(sx + ss, sy, sx, sy - t, sx, sy + t)
    end
    star(mx - r * 0.2, my + r * 0.15, r * 0.95)
    star(mx + r * 0.75, my - r * 0.6, r * 0.42)
    star(mx + r * 0.8, my + r * 0.75, r * 0.28)
  elseif icon == "fork" then
    -- tuning fork
    L(mx - r * 0.35, my - r * 1.0, mx - r * 0.35, my + r * 0.1); L(mx + r * 0.35, my - r * 1.0, mx + r * 0.35, my + r * 0.1)
    gfx.arc(mx, my + r * 0.1, r * 0.35, math.pi / 2, math.pi * 1.5, 1)
    L(mx, my + r * 0.45, mx, my + r * 1.05)
    gfx.arc(mx - r * 0.85, my - r * 0.45, r * 0.3, -0.9, 0.9, 1); gfx.arc(mx + r * 0.85, my - r * 0.45, r * 0.3, math.pi - 0.9, math.pi + 0.9, 1)
  elseif icon == "help" then
    -- question mark in a circle (help bubbles), drawn as lines so it does not depend on a font
    C(mx, my, r, false); C(mx, my, r - 1, false)
    local qr = r * 0.34
    for d = 0, math.max(1, lw * 1.6), 0.7 do
      gfx.arc(mx, my - r * 0.28, qr + d - lw * 0.8, -math.pi * 0.62, math.pi * 0.55, 1)
    end
    local ex, ey = mx + math.sin(math.pi * 0.55) * qr, my - r * 0.28 - math.cos(math.pi * 0.55) * qr
    for k = -lw * 0.8, lw * 0.8, 0.5 do gfx.line(ex + k, ey, mx + k, my + r * 0.12, 1) end
    R(mx - lw, my + r * 0.12, lw * 2, r * 0.16, true)
    C(mx, my + r * 0.52, math.max(1.2, r * 0.13), true)
  elseif icon == "info" then
    C(mx, my, r, false); C(mx, my, r - 1, false)
    C(mx, my - r * 0.45, r * 0.13, true); R(mx - r * 0.1, my - r * 0.2, r * 0.22, r * 0.75, true)
  elseif icon == "folder" then
    R(mx - r * 1.05, my - r * 0.55, r * 2.1, r * 1.35, false); R(mx - r * 1.05, my - r * 0.8, r * 0.8, r * 0.3, true)
    L(mx - r * 1.05, my - r * 0.25, mx + r * 1.05, my - r * 0.25)
  elseif icon == "metronome" then
    L(mx - r * 0.45, my - r * 0.95, mx + r * 0.45, my - r * 0.95)
    L(mx - r * 0.45, my - r * 0.95, mx - r * 0.85, my + r * 0.9); L(mx + r * 0.45, my - r * 0.95, mx + r * 0.85, my + r * 0.9)
    L(mx - r * 0.85, my + r * 0.9, mx + r * 0.85, my + r * 0.9)
    L(mx, my + r * 0.6, mx + r * 0.55, my - r * 0.65); C(mx + r * 0.32, my - r * 0.2, r * 0.13, true)
  elseif icon == "headphones" then
    gfx.arc(mx, my + r * 0.1, r * 0.95, -math.pi / 2, math.pi / 2, 1); gfx.arc(mx, my + r * 0.1, r * 0.95 - 1, -math.pi / 2, math.pi / 2, 1)
    R(mx - r * 1.1, my + r * 0.1, r * 0.4, r * 0.85, true); R(mx + r * 0.7, my + r * 0.1, r * 0.4, r * 0.85, true)
  elseif icon == "sliders" then
    for k = -1, 1 do local xx = mx + k * r * 0.65
      L(xx, my - r, xx, my + r); R(xx - r * 0.25, my + ({ 0.2, -0.55, 0.35 })[k + 2] * r - r * 0.12, r * 0.5, r * 0.26, true) end
  elseif icon == "plug" then
    R(mx - r * 0.6, my - r * 0.3, r * 1.2, r * 0.8, true)
    L(mx - r * 0.3, my - r * 0.3, mx - r * 0.3, my - r * 0.95); L(mx + r * 0.3, my - r * 0.3, mx + r * 0.3, my - r * 0.95)
    L(mx, my + r * 0.5, mx, my + r * 1.0)
  elseif icon == "gauge" then
    gfx.arc(mx, my + r * 0.3, r, -math.pi / 2 - 0.3, math.pi / 2 + 0.3, 1); gfx.arc(mx, my + r * 0.3, r - 1, -math.pi / 2 - 0.3, math.pi / 2 + 0.3, 1)
    L(mx, my + r * 0.3, mx + r * 0.55, my - r * 0.4); C(mx, my + r * 0.3, r * 0.15, true)
  elseif icon == "note" then
    -- key / tempo: a note with a small tempo tick
    C(mx - r * 0.35, my + r * 0.55, r * 0.33, true); L(mx - r * 0.05, my + r * 0.55, mx - r * 0.05, my - r * 0.95)
    L(mx - r * 0.05, my - r * 0.95, mx + r * 0.6, my - r * 0.6); L(mx - r * 0.05, my - r * 0.65, mx + r * 0.6, my - r * 0.3)
  elseif icon == "fader" then
    -- one fader: the slot, a few scale ticks and the cap (CONSOLE ON / OFF)
    L(mx, my - r * 1.1, mx, my + r * 1.1)
    for k = -2, 2 do L(mx - r * 1.15, my + k * r * 0.5, mx - r * 0.9, my + k * r * 0.5) end
    R(mx - r * 0.8, my - r * 0.05 - r * 0.42, r * 1.6, r * 0.84, true)
    local cr, cg, cb = gfx.r, gfx.g, gfx.b
    gfx.set(0.10, 0.10, 0.11); gfx.line(mx - r * 0.65, my - r * 0.05, mx + r * 0.65, my - r * 0.05, 1)
    gfx.set(cr, cg, cb)
  elseif icon == "vu" then
    -- ANALOG: a VU meter – the scale arc, the needle and its pivot
    gfx.arc(mx, my + r * 0.75, r * 1.25, -1.05, 1.05, 1)
    gfx.arc(mx, my + r * 0.75, r * 1.25 - 1, -1.05, 1.05, 1)
    for k = -2, 2 do
      local a = k * 0.45
      L(mx + math.sin(a) * r * 1.25, my + r * 0.75 - math.cos(a) * r * 1.25, mx + math.sin(a) * r * 1.05, my + r * 0.75 - math.cos(a) * r * 1.05)
    end
    L(mx, my + r * 0.75, mx + math.sin(0.55) * r * 1.15, my + r * 0.75 - math.cos(0.55) * r * 1.15)
    C(mx, my + r * 0.75, math.max(1, r * 0.16), true)
  elseif icon == "bulb" then
    -- MIX ADVISOR: a light bulb (an idea when you run out of ideas)
    gfx.circle(mx, my - r * 0.25, r * 0.72, 1, 1)
    gfx.rect(mx - r * 0.36, my + r * 0.40, r * 0.72, r * 0.42, 1)
    gfx.rect(mx - r * 0.26, my + r * 0.88, r * 0.52, r * 0.20, 1)
  elseif icon == "star" then
    -- MIX PRESETS: a five-pointed star (saved sounds / favourites)
    local pts = {}
    for k = 0, 9 do
      local a = -math.pi / 2 + k * math.pi / 5
      local rr = (k % 2 == 0) and r * 1.1 or r * 0.45
      pts[#pts + 1] = { mx + math.cos(a) * rr, my + 0.08 * r + math.sin(a) * rr }
    end
    for k = 0, 9, 2 do
      local p1, p2, p3 = pts[k + 1], pts[(k + 1) % 10 + 1], pts[(k + 9) % 10 + 1]
      gfx.triangle(p1[1], p1[2], p2[1], p2[2], p3[1], p3[2])
    end
    gfx.triangle(pts[2][1], pts[2][2], pts[4][1], pts[4][2], pts[6][1], pts[6][2])
    gfx.triangle(pts[2][1], pts[2][2], pts[6][1], pts[6][2], pts[8][1], pts[8][2])
    gfx.triangle(pts[2][1], pts[2][2], pts[8][1], pts[8][2], pts[10][1], pts[10][2])
  elseif icon == "vinyl" then
    -- a record: the disc, a few dark grooves, the label and the spindle hole (MIX PRESETS)
    C(mx, my, r * 1.05, true)
    local cr, cg, cb = gfx.r, gfx.g, gfx.b
    gfx.set(0.10, 0.10, 0.11)
    for _, k in ipairs({ 0.88, 0.74, 0.60 }) do C(mx, my, r * k, false) end
    gfx.set(cr, cg, cb); C(mx, my, r * 0.38, true)
    gfx.set(0.10, 0.10, 0.11); C(mx, my, math.max(1, r * 0.1), true)
    gfx.set(cr, cg, cb)
  elseif icon == "arrange" then
    -- the track view: three lanes with clips on them (EDIT)
    for k = 0, 2 do
      local y = my - r * 0.75 + k * r * 0.55
      L(mx - r * 1.05, y + r * 0.4, mx + r * 1.05, y + r * 0.4)
      local a = ({ -0.95, -0.4, -0.75 })[k + 1]
      local b = ({ 0.15, 0.9, 0.35 })[k + 1]
      R(mx + a * r, y, (b - a) * r, r * 0.32, true)
    end
  elseif icon == "reels" then
    -- a reel-to-reel tape recorder: two reels with
    -- spokes on top, the tape running down past the head block of the deck below
    local ry, rr = my - r * 0.38, r * 0.46
    for _, cx in ipairs({ mx - r * 0.56, mx + r * 0.56 }) do
      C(cx, ry, rr, false); C(cx, ry, math.max(1, r * 0.1), true)
      for k = 0, 2 do
        local a = k * 2.094 + 0.5
        L(cx, ry, cx + math.cos(a) * rr * 0.85, ry + math.sin(a) * rr * 0.85)
      end
    end
    R(mx - r * 1.08, my + r * 0.22, r * 2.16, r * 0.8, false)              -- the deck
    L(mx - r * 0.56 - rr, ry, mx - r * 0.3, my + r * 0.4)                 -- tape: left reel → head → right reel
    L(mx + r * 0.56 + rr, ry, mx + r * 0.3, my + r * 0.4)
    L(mx - r * 0.3, my + r * 0.4, mx + r * 0.3, my + r * 0.4)
    R(mx - r * 0.14, my + r * 0.44, r * 0.28, r * 0.2, true)             -- the head
  elseif icon == "magnet" then
    gfx.arc(mx, my - r * 0.1, r * 0.75, math.pi / 2, math.pi * 1.5, 1); gfx.arc(mx, my - r * 0.1, r * 0.75 - 1, math.pi / 2, math.pi * 1.5, 1)
    gfx.arc(mx, my - r * 0.1, r * 0.3, math.pi / 2, math.pi * 1.5, 1)
    L(mx - r * 0.75, my - r * 0.1, mx - r * 0.75, my - r * 0.95); L(mx + r * 0.75, my - r * 0.1, mx + r * 0.75, my - r * 0.95)
    L(mx - r * 0.3, my - r * 0.1, mx - r * 0.3, my - r * 0.95); L(mx + r * 0.3, my - r * 0.1, mx + r * 0.3, my - r * 0.95)
    R(mx - r * 0.78, my - r * 1.0, r * 0.5, r * 0.3, true); R(mx + r * 0.28, my - r * 1.0, r * 0.5, r * 0.3, true)
  elseif icon == "grid" then
    R(mx - r, my - r * 0.8, r * 2, r * 1.6, false)
    for k = 1, 3 do L(mx - r + k * r * 0.5, my - r * 0.8, mx - r + k * r * 0.5, my + r * 0.8) end
    L(mx - r, my, mx + r, my)
  elseif icon == "undo" or icon == "redo" then
    local d = icon == "undo" and 1 or -1
    gfx.arc(mx, my + r * 0.15, r * 0.75, d > 0 and -math.pi * 0.95 or 0.0, d > 0 and 0.0 or math.pi * 0.95, 1)
    gfx.arc(mx, my + r * 0.15, r * 0.75 - 1, d > 0 and -math.pi * 0.95 or 0.0, d > 0 and 0.0 or math.pi * 0.95, 1)
    local ax, ay = mx - d * r * 0.75, my + r * 0.15
    gfx.triangle(ax - r * 0.4, ay - r * 0.05, ax + r * 0.4, ay - r * 0.05, ax, ay + r * 0.5)
  elseif icon == "floppy" then
    R(mx - r * 0.9, my - r * 0.9, r * 1.8, r * 1.8, false); R(mx - r * 0.9 + 1, my - r * 0.9 + 1, r * 1.8 - 2, r * 1.8 - 2, false)
    R(mx - r * 0.5, my - r * 0.9, r * 1.0, r * 0.6, true)
    R(mx - r * 0.55, my + r * 0.15, r * 1.1, r * 0.6, false)
  elseif icon == "band" then
    -- BACKING TRACK: a drum with two sticks
    R(mx - r * 0.85, my - r * 0.05, r * 1.7, r * 0.85, false); R(mx - r * 0.85, my - r * 0.05, r * 1.7, r * 0.2, true)
    for k = -1, 1 do L(mx + k * r * 0.5, my + r * 0.15, mx + k * r * 0.5, my + r * 0.8) end
    L(mx - r * 0.95, my - r * 0.95, mx + r * 0.1, my - r * 0.15); L(mx + r * 0.95, my - r * 0.95, mx - r * 0.1, my - r * 0.15)
  elseif icon == "export" then
    -- an arrow leaving a tray
    L(mx - r * 0.9, my + r * 0.2, mx - r * 0.9, my + r * 0.9); L(mx - r * 0.9, my + r * 0.9, mx + r * 0.9, my + r * 0.9)
    L(mx + r * 0.9, my + r * 0.9, mx + r * 0.9, my + r * 0.2); R(mx - r * 0.13, my - r * 0.4, r * 0.26, r * 0.95, true)
    gfx.triangle(mx - r * 0.5, my - r * 0.35, mx + r * 0.5, my - r * 0.35, mx, my - r * 1.0)
  elseif icon == "disc" then
    -- reference track: a record / disc with grooves and a label
    C(mx, my, r, false); C(mx, my, r - 1, false)
    C(mx, my, r * 0.72, false); C(mx, my, r * 0.55, false)
    C(mx, my, r * 0.32, true)
    gfx.set(0.10, 0.10, 0.11); C(mx, my, math.max(1, r * 0.09), true); gfx.set(ir, ig, ib)
    gfx.arc(mx, my, r * 0.86, -0.9, -0.35, 1)
  elseif icon == "monfx" then
    -- studio monitor: cabinet, tweeter, woofer
    R(mx - r * 0.7, my - r * 1.0, r * 1.4, r * 2.0, false); R(mx - r * 0.7 + 1, my - r * 1.0 + 1, r * 1.4 - 2, r * 2.0 - 2, false)
    C(mx, my - r * 0.5, r * 0.22, true)
    C(mx, my + r * 0.35, r * 0.48, false); C(mx, my + r * 0.35, r * 0.48 - 1, false); C(mx, my + r * 0.35, r * 0.14, true)
  elseif icon == "ab" then
    gfx.setfont(3, "Arial", math.max(8, math.floor(r * 1.25)), string.byte("b"))
    local tw, th = gfx.measurestr("A/B"); gfx.x, gfx.y = mx - tw / 2, my - th / 2; gfx.drawstr("A/B")
  end
  gfx.set(ir, ig, ib)
end

-- MONITOR FX on the Console transport (it belongs on the mixer, not in REAPER's tab bar)
ST.MFX = ST.MFX or { ids = {} }
function ST.MFX.cmd(name)
  local c = ST.MFX.ids[name]
  if c ~= nil then return c end
  local i = 0
  while true do
    local cid = reaper.kbd_enumerateActions(0, i)
    if not cid or cid == 0 then break end
    if reaper.kbd_getTextFromCmd(cid, 0) == name then ST.MFX.ids[name] = cid; return cid end
    i = i + 1
  end
  ST.MFX.ids[name] = false; return false
end
-- one time: REAPER's "force project tabs visible when monitoring FX in use" off, so the MONITOR FX
-- indicator (and the extra tab row) leaves the arrange window; the user can switch it back in REAPER
function ST.MFX.init()
  if ST.MFX.inited then return end
  ST.MFX.inited = true
  if reaper.GetExtState("Console", "mfx_tabs_off") == "1" then return end
  local c = ST.MFX.cmd("Project tabs: force project tabs visible when monitoring FX in use")
  if c and reaper.GetToggleCommandState(c) == 1 then reaper.Main_OnCommand(c, 0) end
  reaper.SetExtState("Console", "mfx_tabs_off", "1", true)
end
function ST.MFX.state()
  local m = reaper.GetMasterTrack(0)
  local n = m and reaper.TrackFX_GetRecCount(m) or 0
  local b = ST.MFX.cmd("Monitoring FX: Toggle bypass")
  return n, b and reaper.GetToggleCommandState(b) == 1
end

-- ---------------------------------------------------------------- CONSOLE ON / OFF
-- New projects start with every module OFF (an empty sheet). CONSOLE ON switches the filters, EQ and compressor of every
-- channel strip, bus strip and the master strip on – in a neutral state (defaults: filters open, EQ flat, comp 1:1,
-- bus comps at 0 dB threshold); gate, de-esser, tape, multiband and limiter stay as they are (switched on by hand).
-- CONSOLE OFF bypasses every module and remembers each one, so the next CONSOLE ON brings your settings back.
-- Since 2026-12-19 it also bypasses the effect of the REVERB and DELAY buses (ReaVerbate / ReaDelay since 1.101.473)
ST.PWR = ST.PWR or {}
ST.PWR.SETS = {
  strip  = { all = { 1, 4, 10, 16, 27, 37 }, on = { 1, 10, 16 } },   -- filters, gate, comp, EQ, tape, de-esser (slider numbers)
  bus    = { all = { 1, 12, 21 },             on = { 1, 12 } },       -- bus comp, EQ, de-esser
  master = { all = { 1, 10, 18, 19, 23 },     on = { 1, 10 } },       -- EQ, bus comp, multiband, limiter, tape
}
function ST.PWR.units()
  local u = {}
  local function add(tr)
    local c = L.find_ctrl(tr); if c >= 0 then u[#u + 1] = { tr, c, "strip" } end
    local g = G.find_ctrl(tr); if g >= 0 then u[#u + 1] = { tr, g, "bus" } end
  end
  for i = 0, reaper.CountTracks(0) - 1 do add(reaper.GetTrack(0, i)) end
  local mt = reaper.GetMasterTrack(0)
  local m = M.find_ctrl(mt); if m >= 0 then u[#u + 1] = { mt, m, "master" } end
  return u
end
function ST.PWR.get()
  local _, v = reaper.GetProjExtState(0, "Console", "power")
  if v == "1" then return true elseif v == "0" then return false end
  -- older projects (no switch yet): on if any of these modules is on
  for _, e in ipairs(ST.PWR.units()) do
    for _, sl in ipairs(ST.PWR.SETS[e[3]].on) do
      if reaper.TrackFX_GetParam(e[1], e[2], sl - 1) > 0.5 then return true end
    end
  end
  return false
end
-- IYLAV's own effects outside the strips that CONSOLE OFF also bypasses:
-- the ReaVerbate / ReaDelay the Console put on the REVERB and DELAY buses – never a plug-in of the user's own.
function ST.PWR.fx_targets()
  local t = {}
  local function orig(tr, i) local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_name"); return ((ok and n) or select(2, reaper.TrackFX_GetFXName(tr, i, ""))):lower() end
  for k = 5, 6 do
    local bt = A.bus(k, false)
    if bt then
      for i = 0, reaper.TrackFX_GetCount(bt) - 1 do
        local n = orig(bt, i)
        if n:find(k == 5 and "reaverbate" or "readelay", 1, true) then t[#t + 1] = { bt, i } end
      end
    end
  end
  return t
end
function ST.PWR.set(on)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for _, e in ipairs(ST.PWR.units()) do
    local tr, fx, set = e[1], e[2], ST.PWR.SETS[e[3]]
    local key = "P_EXT:ConsolePower" .. (e[3] == "bus" and "Bus" or "")
    if on then
      local _, saved = reaper.GetSetMediaTrackInfo_String(tr, key, "", false)
      if saved ~= "" then
        local k = 0
        for v in saved:gmatch("[^,]+") do k = k + 1; local sl = set.all[k]; if sl then reaper.TrackFX_SetParam(tr, fx, sl - 1, tonumber(v) or 0) end end
      else
        for _, sl in ipairs(set.on) do reaper.TrackFX_SetParam(tr, fx, sl - 1, 1) end
      end
    else
      local vals = {}
      for k, sl in ipairs(set.all) do vals[k] = (reaper.TrackFX_GetParam(tr, fx, sl - 1)) > 0.5 and "1" or "0" end
      reaper.GetSetMediaTrackInfo_String(tr, key, table.concat(vals, ","), true)
      for _, sl in ipairs(set.all) do reaper.TrackFX_SetParam(tr, fx, sl - 1, 0) end
    end
  end
  -- the effects outside the strips: OFF remembers which ones it bypassed, ON brings back exactly those
  local _, saved = reaper.GetProjExtState(0, "Console", "power_fx")
  local was = {}
  for g in saved:gmatch("[^,]+") do was[g] = true end
  local off_list = {}
  for _, e in ipairs(ST.PWR.fx_targets()) do
    local g = reaper.TrackFX_GetFXGUID(e[1], e[2]) or ""
    if on then
      if was[g] then reaper.TrackFX_SetEnabled(e[1], e[2], true) end
    elseif reaper.TrackFX_GetEnabled(e[1], e[2]) then
      reaper.TrackFX_SetEnabled(e[1], e[2], false); off_list[#off_list + 1] = g
    end
  end
  reaper.SetProjExtState(0, "Console", "power_fx", on and "" or table.concat(off_list, ","))
  reaper.SetProjExtState(0, "Console", "power", on and "1" or "0")
  -- the master COLOUR part: OFF takes IYLAV's own plug-ins out (their settings kept in the project), ON puts them
  -- back with those settings; the user's own plug-ins there are never touched
  local mt = reaper.GetMasterTrack(0)
  reaper.SetProjExtState(0, "Console", "power_col_done", on and "" or "1")
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock(on and "Console: CONSOLE ON" or "Console: CONSOLE OFF", -1)
end
-- right-click on CONSOLE: back to the empty sheet – every strip, bus strip and the master to its neutral default values,
-- all modules off, the remembered ON states forgotten (one undo step)
function ST.PWR.reset()
  if reaper.MB("Reset every channel strip, bus strip and the master to the empty sheet?\n\nAll modules off, all values neutral – your settings and presets on them are lost (Undo brings them back).", "CONSOLE", 1) ~= 1 then return end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for _, e in ipairs(ST.PWR.units()) do
    local tr, fx = e[1], e[2]
    local kind = e[3] == "bus" and "group" or e[3]
    local d = PR.FACTORY[kind] and PR.FACTORY[kind][1]
    if d then PR.apply(tr, fx, kind, d) end
    for _, sl in ipairs(ST.PWR.SETS[e[3]].all) do reaper.TrackFX_SetParam(tr, fx, sl - 1, 0) end
    reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsolePower" .. (e[3] == "bus" and "Bus" or ""), "", true)
  end
  reaper.SetProjExtState(0, "Console", "power", "0")
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: CONSOLE – reset to the empty sheet", -1)
  ST.PWR.on = false
end

-- feedback for transport keys: a pressed key lights for a moment, and keys that move the
-- edit cursor show where it went in a short notice at the top of the Console Mixer
ST.TFL = ST.TFL or {}
ST.TK_MOVE = { start = "Cursor to the start", ["end"] = "Cursor to the end", rew = "Rewind", ff = "Fast forward",
  ["◂ MRK"] = "Previous marker", ["▸ MRK"] = "Next marker", ["+ MRK"] = "Marker added" }
ST.TK_MOVE_HU = { start = "Kurzor az elejére", ["end"] = "Kurzor a végére", rew = "Visszatekerés", ff = "Előretekerés",
  ["◂ MRK"] = "Előző marker", ["▸ MRK"] = "Következő marker", ["+ MRK"] = "Marker hozzáadva" }
function ST.tk_feedback(kid, what)
  ST.TFL[kid] = reaper.time_precise()
  if not what or not ST.TK_MOVE[what] then return end
  local pos = reaper.GetCursorPosition()
  local hu = ST.LG and ST.LG.lang() == "hu"
  local t = string.format("%s  ·  %s  ·  %s", hu and ST.TK_MOVE_HU[what] or ST.TK_MOVE[what],
    reaper.format_timestr_pos(pos, "", 2), reaper.format_timestr_pos(pos, "", 0))
  reaper.SetExtState("Console", "notice_mx", string.format("%.3f\t%s", reaper.time_precise() + 1.6, t), false)
end

local function tkey(u, v, w, h, icon, lit, col, fn, hold, label)
  -- the keys are 10 % taller than their units (same width, the bar is wider than many screens)
  local ext = 0
  local ht = HL.TIPS["KEY:" .. tostring(icon or label)]
  if ht then add_tip(TX(u), TY(v), TX(u + w), TY(v + h), HELP_COL, ht, true) end
  local kid = math.floor(TX(u) + 0.5) * 1000 + math.floor(v + 0.5)      -- by its place on the screen: AUTO REC and ◂ MRK share the same unit u
  local press = ST.TFL[kid] and reaper.time_precise() - ST.TFL[kid] < 0.18
  if fn then
    local fn0, what = fn, (icon and ST.TK_MOVE[icon] and icon) or label
    fn = function(...)
      local r = fn0(...)
      ST.tk_feedback(kid, what)
      return r
    end
  end
  local x, y, ww, hh = TX(u), TY(v), TX((w + ((w == 46 or w == 52) and 2.8 or 0.8)) * ST.TK), TX(h)      -- edge to edge in a group
  do
    local lamp = lit and (ST.KLIT[col] or ST.KLIT[1]) or nil
    local _, cy0, top, eh = ST.hkey(x, y, ww, hh, lamp, press)
    if top then
      local cx0, ic, t = x + ww / 2, icon, label
      if not ic and t then                     -- "◂ MRK", "+ TRACK": the sign over the word
        local sg, w2 = t:match("^(%S+) (%S+)$")
        ic = ({ ["◂"] = "mprev", ["▸"] = "mnext", ["+"] = "plus" })[sg or ""]
        if ic then t = w2 end
      elseif ic == "ab" and t then ic = nil end             -- REF / REF B: the word alone
      if (not ic and t) or ST.LK.kico(ic, t ~= nil, eh, lamp and lamp.k or 0, cx0, top) then
        if t then
          local z0 = math.max(8, (ic and 8.5 or 10.5) * ts * FSE())
          local function setf() gfx.setfont(2, "Arial", math.floor(z0 + 0.5), string.byte("b")) end
          setf(); while z0 > 7 and gfx.measurestr(t) > ww - TX(5) do z0 = z0 - 0.5; setf() end
          ST.klabel(cx0, top + eh * (ic and 0.632 or 0.445), t, lamp)
        end
        add_hit(x, y, x + ww, y + TX(h), hold and { type = "hold", fn = fn } or { type = "btn", click = fn })
        return
      end
    end
    hh = 2 * (cy0 - y)                         -- pictures and letters go on the face, above the bevel
    lit = false
    goto icon
  end
  rgb(0, 0, 0, 0.30);    rect(x - TX(2.5), y - TX(2.5), ww + TX(5), hh + TX(5))
  rgb(1, 1, 1, 0.35);    line(x - TX(2.5), y + hh + TX(2.5), x + ww + TX(2.5), y + hh + TX(2.5))
  rgb(0.04, 0.04, 0.05); rect(x - 1, y - 1, ww + 2, hh + 2)
  if lit then
    local c = LIT[col] or LIT[1]
    rgb(c[1], c[2], c[3], 0.22); rect(x - TX(4), y - TX(4), ww + TX(8), hh + TX(8))
    local d = -0.35 / math.max(1, hh)
    gfx.gradrect(x, y, ww, hh, math.min(1, c[1] * 1.1), math.min(1, c[2] * 1.1), math.min(1, c[3] * 1.1), 1,
                 0, 0, 0, 0, c[1] * d, c[2] * d, c[3] * d, 0)
    rgb(1, 1, 0.92, 0.35); rect(x + ww * 0.12, y + hh * 0.10, ww * 0.76, hh * 0.28)
  else
    local d = -0.30 / math.max(1, hh)
    gfx.gradrect(x, y, ww, hh, 0.30, 0.30, 0.32, 1, 0, 0, 0, 0, d * 0.5, d * 0.5, d * 0.5, 0)
    rgb(1, 1, 1, 0.10); rect(x + ww * 0.08, y + hh * 0.08, ww * 0.84, hh * 0.30)
  end
  rgb(1, 1, 1, lit and 0.6 or 0.30); line(x, y, x + ww - 1, y); line(x, y, x, y + hh - 1)
  rgb(0, 0, 0, 0.50); line(x, y + hh - 1, x + ww - 1, y + hh - 1); line(x + ww - 1, y, x + ww - 1, y + hh - 1)
  ::icon::
  -- ikon
  local mx, my, r = x + ww / 2, y + hh / 2, math.min(ww, hh) * 0.27
  local both = icon and label                      -- ikon fent, kis felirat alatta
  if both then my = y + hh * 0.37; r = r * 0.80 end
  if lit then rgb(0.08, 0.08, 0.09) else rgb(0.93, 0.93, 0.92) end
  if not lit then gfx.set(0.86, 0.88, 0.92) end
  if lit then gfx.set(0.06, 0.07, 0.09) end
  local function tri(cx0, dir) gfx.triangle(cx0 - dir * r * 0.55, my - r * 0.75, cx0 - dir * r * 0.55, my + r * 0.75, cx0 + dir * r * 0.75, my) end
  if icon == "play" then tri(mx, 1)
  elseif icon == "stop" then rect(mx - r * 0.7, my - r * 0.7, r * 1.4, r * 1.4)
  elseif icon == "pause" then rect(mx - r * 0.7, my - r * 0.75, r * 0.5, r * 1.5); rect(mx + r * 0.2, my - r * 0.75, r * 0.5, r * 1.5)
  elseif icon == "rec" then
    if not lit then rgb(0.95, 0.22, 0.18) end
    circ(mx, my, r * 0.75, true)
  elseif icon == "rew" then tri(mx - r * 0.45, -1); tri(mx + r * 0.55, -1)
  elseif icon == "ff" then tri(mx - r * 0.55, 1); tri(mx + r * 0.45, 1)
  elseif icon == "start" then rect(mx - r * 1.05, my - r * 0.75, r * 0.25, r * 1.5); tri(mx - r * 0.15, -1); tri(mx + r * 0.75, -1)
  elseif icon == "end" then tri(mx - r * 0.75, 1); tri(mx + r * 0.15, 1); rect(mx + r * 0.8, my - r * 0.75, r * 0.25, r * 1.5)
  elseif icon == "loop" then
    gfx.arc(mx, my, r * 0.8, 0.3, 2 * math.pi - 0.3, 1); gfx.arc(mx, my, r * 0.8 - 1, 0.3, 2 * math.pi - 0.3, 1)
    gfx.triangle(mx + r * 0.05, my - r * 1.15, mx + r * 0.05, my - r * 0.45, mx + r * 0.55, my - r * 0.8)
  else
    ST.ticon(icon, mx, my, r, lit)
  end
  if both then
    -- kis felirat az ikon alatt
    local z0 = math.max(7, math.floor(8.5 * ts * FSE() + 0.5))
    gfx.setfont(2, "Arial", z0, string.byte("b"))
    while z0 > 6 and gfx.measurestr(label) > ww - TX(4) do z0 = z0 - 0.5; gfx.setfont(2, "Arial", math.floor(z0 + 0.5), string.byte("b")) end
    ctext(mx, y + hh * 0.80, label)
  elseif label then
    -- a felirat mindig férjen bele a gombba: ha kell, két sorba törik (szóköznél), majd kisebbedik
    local fsz = math.max(9, math.floor(10.5 * ts * FSE() + 0.5))
    local function setf(z0) gfx.setfont(2, "Arial", math.floor(z0 + 0.5), string.byte("b")) end
    setf(fsz)
    local room = ww - TX(8)
    if not label:find("\n", 1, true) and gfx.measurestr(label) <= room then
      ctext(mx, my, label)
    else
      local a1, a2 = label:match("^(.-)\n(.*)$")             -- "\n" = kényszerített sortörés
      if not a1 then a1, a2 = label:match("^(.-)%s+(%S+)$") end
      if a1 and a1 ~= "" then
        local z0 = fsz
        while z0 > 7 and (gfx.measurestr(a1) > room or gfx.measurestr(a2) > room) do z0 = z0 - 0.5; setf(z0) end
        local _, th = gfx.measurestr(a1)
        ctext(mx, my - th * 0.52, a1); ctext(mx, my + th * 0.52, a2)
      else
        local z0 = fsz
        while z0 > 7 and gfx.measurestr(label) > room do z0 = z0 - 0.5; setf(z0) end
        ctext(mx, my, label)
      end
    end
  end
  add_hit(x, y, x + ww, y + TX(h), hold and { type = "hold", fn = fn } or { type = "btn", click = fn })
end

local function cmd(id) return function() reaper.Main_OnCommand(id, 0) end end

local function tempo_edit()
  local pos = reaper.GetCursorPosition()
  local num, den, bpm = reaper.TimeMap_GetTimeSigAtTime(0, pos)
  local ok, txt = reaper.GetUserInputs("Tempo", 1, "BPM:", string.format("%.2f", bpm))
  if not ok then return end
  local v = tonumber((txt:gsub(",", ".")))
  if v and v >= 2 and v <= 960 then reaper.SetCurrentBPM(0, v, true) end
end

-- ======================================================================= HANGOLÓ (ReaTune + kijelző)
-- A TUNER gomb a kijelölt (ha nincs: az első élesített) sáv bemeneti FX láncába teszi a ReaTune-t és
-- az IYLAV – Tuner felismerőt; a hangmagasság a transport-sáv kijelzőjén látszik. Kikapcsoláskor
-- mindkettőt leveszi, és visszaállítja a sáv élesítését / monitorozását.
reaper.gmem_attach(M.GMEM)
local TUN = { on = false }
local NOTES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
local GUITAR = { { 40, "6 · E" }, { 45, "5 · A" }, { 50, "4 · D" }, { 55, "3 · G" }, { 59, "2 · B" }, { 64, "1 · E" } }

local function rec_find(tr, guid)
  if not guid or not reaper.ValidatePtr2(0, tr, "MediaTrack*") then return -1 end
  for i = 0, reaper.TrackFX_GetRecCount(tr) - 1 do
    if reaper.TrackFX_GetFXGUID(tr, 0x1000000 + i) == guid then return 0x1000000 + i end
  end
  return -1
end

local function tuner_target()
  local tr = reaper.GetSelectedTrack(0, 0)
  if tr then return tr end
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    if reaper.GetMediaTrackInfo_Value(t, "I_RECARM") > 0.5 then return t end
  end
  return nil
end

local function tuner_off()
  if not TUN.on then return end
  local tr = TUN.tr
  if tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") then
    reaper.Undo_BeginBlock()
    for _, g in ipairs({ TUN.g_det, TUN.g_rt }) do
      local i = rec_find(tr, g)
      if i >= 0 then reaper.TrackFX_Delete(tr, i) end
    end
    if TUN.arm0 then
      local a = TUN.arm0
      if reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") > 0.5 then a = reaper.IsTrackSelected(tr) and 1 or 0 end      -- armed by selection
      ST.arm(tr, a)
    end
    if TUN.mon0 then reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", TUN.mon0) end
    reaper.Undo_EndBlock("Console: tuner off", -1)
  end
  TUN = { on = false }
end

ST.TCLEAN = dofile(dir .. "tuner_clean_lib.lua")      -- a tuner saved with a project goes when the project is open again
function ST.tuner_clean() ST.TCLEAN.tick(reaper.time_precise(), TUN.on and TUN.g_det or nil) end

local function tuner_on()
  local tr = tuner_target()
  if not tr then
    reaper.MB("Select (or arm) the track to tune, e.g. your guitar input.", "Tuner", 0)
    return
  end
  reaper.Undo_BeginBlock()
  local det = reaper.TrackFX_AddByName(tr, "JS:Console_Tuner.jsfx", true, -1)
  if det < 0 then det = reaper.TrackFX_AddByName(tr, "JS:IYLAV – Tuner", true, -1) end
  local rt = reaper.TrackFX_AddByName(tr, "ReaTune (Cockos)", true, -1)
  if rt < 0 then rt = reaper.TrackFX_AddByName(tr, "ReaTune", true, -1) end
  TUN = { on = true, tr = tr,
          g_det = det >= 0 and reaper.TrackFX_GetFXGUID(tr, 0x1000000 + det) or nil,
          g_rt = rt >= 0 and reaper.TrackFX_GetFXGUID(tr, 0x1000000 + rt) or nil,
          arm0 = reaper.GetMediaTrackInfo_Value(tr, "I_RECARM"),
          mon0 = reaper.GetMediaTrackInfo_Value(tr, "I_RECMON"),
          last = -1, t_last = reaper.time_precise(), cents = 0, note = nil }
  ST.arm(tr, 1)
  if TUN.mon0 < 0.5 then reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1) end
  reaper.Undo_EndBlock("Console: tuner on", -1)
  if det < 0 then
    reaper.MB("Console_Tuner.jsfx is not in the Effects folder – run Console_Install.lua.\n" ..
              "The ReaTune window can still be used (REATUNE button).", "Tuner", 0)
  end
end

-- ---------------------------------------------------------------- performance meter in the tuner display
-- While the tuner is
-- off, its display shows REAPER's CPU load (macOS: ps every 2 s, all cores = 100 %), audio dropouts (GetUnderrunTime)
-- and the buffer / output latency; a click opens REAPER's Performance Meter. Read on this computer only – offline.
ST.PERF = { t = 0, cpu = nil, ncpu = nil, xr = 0, last_xr = nil, xr_t = -100 }
function ST.perf_tick()
  local P_, now = ST.PERF, reaper.time_precise()
  if reaper.GetUnderrunTime then
    local ax = reaper.GetUnderrunTime()
    if ax and P_.last_xr ~= nil and ax ~= P_.last_xr and ax > 0 then P_.xr = P_.xr + 1; P_.xr_t = now end
    P_.last_xr = ax
  end
  if now - P_.t < 2 then return end
  P_.t = now
  local osn = reaper.GetOS() or ""
  if not (reaper.ExecProcess and (osn:find("OSX") or osn:find("mac"))) then return end
  if not P_.ncpu then
    local o = reaper.ExecProcess("/usr/sbin/sysctl -n hw.ncpu", 500) or ""
    P_.ncpu = tonumber(o:match("\n%s*(%d+)") or o:match("^%s*(%d+)%s*$") or "") or 1
  end
  -- 1.101.272: ps runs in the background (ExecProcess -1 = do not wait) and writes a file that is read on the next
  -- round – waiting for ps froze the Console every 2 s
  local home = os.getenv("HOME") or ""
  local dir_ = home .. "/Reaper/Console/"
  local sh, out = dir_ .. "perf_ps.sh", dir_ .. "perf_ps.txt"
  if not P_.sh_ok then
    local f = io.open(sh, "w")
    if f then
      f:write('#!/bin/sh\ni=0\nwhile [ $i -lt 30 ]; do\n/bin/ps -Ao %cpu=,comm= > "$1.tmp" 2>/dev/null && /bin/mv -f "$1.tmp" "$1"\ni=$((i+1)); sleep 2\ndone\n'); f:close(); P_.sh_ok = true
    end
  end
  local o = ""
  local f = io.open(out, "r")
  if f then o = "0\n" .. (f:read("*a") or ""); f:close() end
  -- 1.101.406: starting a process takes REAPER about 30 ms, and it was done every 2 s (a small hitch each time); now one
  -- start a minute: the script measures 30 times by itself and then ends
  if P_.sh_ok and now - (P_.sh_t or -99) >= 61 then P_.sh_t = now; reaper.ExecProcess('/bin/sh "' .. sh .. '" "' .. out .. '"', -1) end
  local v
  for ln in o:gmatch("[^\n]+") do
    local c, cm = ln:match("^%s*([%d%.,]+)%s+(.+)$")   -- a Hungarian locale prints 12,3
    if c and (cm:match("/REAPER$") or cm == "REAPER") then v = (v or 0) + (tonumber((c:gsub(",", "."))) or 0) end
  end
  if v then P_.cpu = v / P_.ncpu end
end
function ST.perf_draw(x, y, w, h)
  ST.perf_tick()
  local P_, now = ST.PERF, reaper.time_precise()
  local parts, cols = {}, {}
  local green, amber, red, dim = { 1.0, 0.37, 0.24 }, { 1.0, 0.72, 0.25 }, { 1.0, 0.95, 0.85 }, { 1.0, 0.37, 0.24 }   -- on the red display: normal, warning, alarm
  parts[#parts + 1] = P_.cpu and string.format("CPU %d%%", math.floor(P_.cpu + 0.5)) or "CPU –"
  cols[#cols + 1] = not P_.cpu and dim or (P_.cpu < 50 and green or (P_.cpu < 75 and amber or red))
  parts[#parts + 1] = "XRUN " .. P_.xr
  cols[#cols + 1] = (now - P_.xr_t < 5) and red or (P_.xr > 0 and amber or green)
  local _, bss = reaper.GetAudioDeviceInfo("BSIZE", "")
  local _, srs = reaper.GetAudioDeviceInfo("SRATE", "")
  local bs, sr = tonumber((tostring(bss or ""):match("%d+"))), tonumber((tostring(srs or ""):match("%d+")))
  -- latency: REAPER's value moves a little from frame to frame – shown as the highest of the last 2 s, rounded to
  -- 0.5 ms, updated every 2 s
  local lat_now = reaper.GetOutputLatency and reaper.GetOutputLatency() or ((bs and sr and sr > 0) and bs / sr or 0)
  P_.lat_acc = math.max(P_.lat_acc or 0, lat_now)
  if not P_.lat_show or now - (P_.lat_t or 0) >= 2 then
    P_.lat_show = math.floor(P_.lat_acc * 2000 + 0.5) / 2; P_.lat_acc, P_.lat_t = 0, now
  end
  if bs and sr and sr > 0 then
    parts[#parts + 1] = string.format("%d/%gk %.1fms", bs, sr / 1000, P_.lat_show)
    cols[#cols + 1] = dim
  elseif reaper.GetOutputLatency and P_.lat_show > 0 then      -- 0 = no audio device is open
    parts[#parts + 1] = string.format("OUT %.1fms", P_.lat_show)
    cols[#cols + 1] = dim
  end
  font_lcd(11.5)
  local gap = TX(9)
  local tw = 0
  for i = 1, #parts do tw = tw + gfx.measurestr(parts[i]) + (i > 1 and gap or 0) end
  while #parts > 1 and tw > w - TX(10) do tw = tw - gfx.measurestr(parts[#parts]) - gap; parts[#parts] = nil end
  local xx = x + w - tw
  for i = 1, #parts do
    local c = cols[i]; ST._gset(c[1], c[2], c[3], 1)
    gfx.x, gfx.y = xx, y + (h - gfx.texth) / 2; gfx.drawstr(parts[i])
    xx = xx + gfx.measurestr(parts[i]) + gap
  end
  add_hit(x, y, x + w, y + h, { type = "btn", click = function() reaper.Main_OnCommand(40240, 0) end })
  add_tip(x, y, x + w, y + h, HELP_COL, { "PERFORMANCE", "CPU = REAPER's load on all cores of this computer (macOS, updated every 2 s).",
    "XRUN = audio dropouts since the Console opened (red for 5 s after one).", "Buffer size @ sample rate · output latency.",
    "Click: REAPER's Performance Meter (per-track CPU). Shown while the tuner is off." }, true)
end

-- hangoló kijelző a transport-sávon (u = kezdő egység)
local function draw_tuner(u)
  tkey(u, 12, 52, 40, "fork", TUN.on, 1, function() if TUN.on then tuner_off() else tuner_on() end end, false, nil)
  add_tip(TX(u), TY(12), TX(u + 52), TY(52), HELP_COL, { "TUNER", "Chromatic tuner on the selected track's input." }, true)
  if not TUN.on then return end                 -- (the performance meter is in the display's lower line)
  local x, y, w, h = TX(30), ST.BY(8), TX(284), TX(48)       -- the tuner takes the upper part of the display
  ST._gset(0.115, 0.030, 0.023, 1); gfx.rect(x - TX(4), y - TX(1), w + TX(8), h + TX(1), 1)
  local amber = { 1.0, 0.45, 0.30 }
  if TUN.on and not reaper.ValidatePtr2(0, TUN.tr, "MediaTrack*") then TUN = { on = false } end
  if TUN.on then
    local now = reaper.time_precise()
    local c = reaper.gmem_read(3002)
    if c ~= TUN.last then TUN.last = c; TUN.t_last = now end
    local f = reaper.gmem_read(3000)
    local alive = now - TUN.t_last < 1.0
    local valid = alive and f > 20
    local midi, note, cents
    if valid then
      midi = 69 + 12 * math.log(f / 440, 2)
      note = math.floor(midi + 0.5)
      cents = (midi - note) * 100
      if TUN.note == note then TUN.cents = TUN.cents * 0.55 + cents * 0.45 else TUN.cents = cents end
      TUN.note = note
    end
    -- célhang: a legközelebbi gitárhúr (E A D G H E), ha 2,5 félhangon belül van; különben a legközelebbi hang
    local target, tlabel
    if valid then
      local bd
      for _, g in ipairs(GUITAR) do
        local dd = math.abs(midi - g[1])
        if not bd or dd < bd then target, tlabel, bd = g[1], g[2], dd end
      end
      if bd > 2.5 then target, tlabel = note, nil end
      local tc = (midi - target) * 100
      if TUN.target == target then TUN.tc = TUN.tc * 0.55 + tc * 0.45 else TUN.tc = tc end
      TUN.target = target
    end
    local dev = valid and TUN.tc or 0
    local inz = valid and math.abs(dev) <= 3
    -- hangnév (a célhang)
    font_lcd(28)
    local nn = valid and NOTES[target % 12 + 1] or "–"
    if inz then rgb(0.45, 1.0, 0.45) else rgb(amber[1], amber[2], amber[3]) end
    gfx.x, gfx.y = x + TX(10), y + TX(3); gfx.drawstr(nn)
    font_lcd(11)
    if valid then
      gfx.x, gfx.y = x + TX(10) + TX(30), y + TX(22); gfx.drawstr(tostring(math.floor(target / 12) - 1))
    end
    rgb(amber[1], amber[2], amber[3], 0.75)
    if valid and tlabel then gfx.x, gfx.y = x + TX(10), y + h - TX(14); gfx.drawstr(tlabel) end
    -- állapot: OK / UP / DOWN
    local sx0, sw0 = x + w - TX(66), TX(60)
    if valid then
      local txt, col
      if inz then txt, col = "OK", { 0.45, 1.0, 0.45 }
      elseif dev < 0 then txt, col = "UP ▲", { 0.863, 0.722, 0.396 }
      else txt, col = "DOWN ▼", { 1.0, 0.35, 0.25 } end
      font_lcd(math.abs(dev) <= 3 and 22 or 14)
      rgb(col[1], col[2], col[3])
      gfx.x, gfx.y = sx0 + (sw0 - gfx.measurestr(txt)) / 2, y + TX(5); gfx.drawstr(txt)
    end
    -- cent-skála (LED-ek -50 … +50) a célhanghoz képest
    local bx, bw2, by = x + TX(78), math.max(TX(80), w - TX(78) - TX(72)), y + TX(8)
    local n = 21
    local segw = bw2 / n
    local pos = valid and math.max(-50, math.min(50, dev)) or nil
    for k = 0, n - 1 do
      local cval = -50 + k * 5
      local lit = pos and math.abs(pos - cval) <= 2.6
      local cx0 = bx + k * segw
      local col = (k == 10) and { 0.35, 1.0, 0.40 } or (math.abs(k - 10) <= 2 and { 0.75, 0.95, 0.30 } or (math.abs(k - 10) <= 6 and { 0.863, 0.722, 0.396 } or { 0.886, 0.376, 0.290 }))
      if lit or (inz and k == 10) then rgb(col[1], col[2], col[3]) else rgb(col[1] * 0.18, col[2] * 0.18, col[3] * 0.18) end
      rect(cx0 + 1, by, segw - 2, TX(k == 10 and 16 or 12))
    end
    -- érték + sáv
    font_lcd(11); rgb(amber[1], amber[2], amber[3], 0.85)
    local info = valid and string.format("%+.1f c   %.2f Hz", dev, f) or (alive and "play a note…" or "no signal – arm input")
    gfx.x, gfx.y = bx, y + h - TX(14); gfx.drawstr(info)
    local _, tn = reaper.GetTrackName(TUN.tr)
    local room = (x + w - TX(6)) - (bx + gfx.measurestr(info) + TX(8))
    while #tn > 1 and gfx.measurestr(tn) > room do tn = utf8_chop(tn) end
    if room < TX(10) then tn = "" end
    local tw = gfx.measurestr(tn)
    rgb(amber[1], amber[2], amber[3], 0.55)
    gfx.x, gfx.y = x + w - tw - TX(6), y + h - TX(14); gfx.drawstr(tn)
    lcd_glare(x, y, w, h)
  end
end

function ST.export_run(id)
  if not id or id == "" then return ST.export_menu() end
  ST.DLV = ST.DLV or dofile(dir .. "delivery_lib.lua")
  local hu = ST.LG and ST.LG.lang() == "hu"
  local ok, msg = ST.DLV.quick(id)
  if ok then
    reaper.SetExtState("Console", "export_last", id, true)
    if hu then msg = msg:gsub("saved", "kész"):gsub("Export folder", "az Export mappában"):gsub(" files", " fájl"):gsub("mixed", "kevert"):gsub("dry", "száraz") end
    reaper.SetExtState("Console", "notice_mx", string.format("%.3f\t%s", reaper.time_precise() + 5, "EXPORT  ·  " .. msg), false)
  else reaper.MB(msg, "IYLAV – Export", 0) end
end
function ST.export_menu()
  ST.DLV = ST.DLV or dofile(dir .. "delivery_lib.lua")
  local last, it, map = reaper.GetExtState("Console", "export_last"), {}, {}
  for i, q in ipairs(ST.DLV.QUICK) do
    if i == 3 or i == 5 or i == 7 then it[#it + 1] = "" end
    it[#it + 1] = (q.id == last and "!" or "") .. q.label; map[#map + 1] = q.id
  end
  it[#it + 1] = ""; it[#it + 1] = "Open the Export folder"; map[#map + 1] = "open"
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local id = map[gfx.showmenu(table.concat(it, "|"))]
  if id == "open" then ST.DLV.open_folder((ST.DLV.export_dir())) elseif id then ST.export_run(id) end
end
local function draw_transport()
  ts = ST.tscale()
  tbh = math.floor(TB * ts); ST.TBH = tbh
  local y0 = gfx.h - tbh
  -- fekete eloxált sín csiszolt éllel
  local d = -0.08 / math.max(1, tbh)
  do
    local e = ST.LK.plate(gfx.w, tbh, math.max(1, math.floor(TX(1) + 0.5)))
    if e then
      gfx.a, gfx.mode = 1, 2; gfx.blit(e.id, 1, 0, 0, 0, gfx.w, tbh, 0, y0, gfx.w, tbh); gfx.mode = 0
      for i, p in ipairs({ { 8, 9 }, { 8, TB - 9 }, { gfx.w / ts - 8, 9 }, { gfx.w / ts - 8, TB - 9 } }) do
        local sc = ST.LK.part("hw_screw" .. (i * 2 % 3), TX(9)); if sc then ST.LK.blit(sc, p[1] * ts, ST.BY(p[2])) end
      end
    else gfx.set(0.215, 0.217, 0.222); gfx.rect(0, y0, gfx.w, tbh, 1) end
     end
  rgb(1, 1, 1, 0.06); line(0, y0, gfx.w, y0)
  rgb(0, 0, 0, 0.8);  line(0, y0 - 1, gfx.w, y0 - 1)

  local state = reaper.GetPlayState()
  local playing, paused, rec = state & 1 == 1, state & 2 == 2, state & 4 == 4
  local pos = (playing or paused) and reaper.GetPlayPosition() or reaper.GetCursorPosition()

  -- the display: time large, bar.beat and the state beside it; below tempo, meter and the performance meter
  local lx, ly, lw, lh = TX(22), ST.BY(7), TX(300), TX(50)
  lcd(lx, ly, lw, lh)
  -- time is the big number, bar.beat the small one
  local bb = reaper.format_timestr_pos(pos, "", 2)
  local tt = reaper.format_timestr_pos(pos, "", 0)
  if not TUN.on then
    local zf = 33
    font_lcd(zf); while zf > 18 and gfx.measurestr(tt) > TX(200) do zf = zf - 1; font_lcd(zf) end
    ST.lcd_text(tt, lx + TX(8), ly + TX(17) - gfx.texth / 2)
    font_lcd(15); ST.lcd_text(bb, lx + lw - TX(8) - gfx.measurestr(bb), ly + TX(11) - gfx.texth / 2)
    local st = rec and "RECORDING" or paused and "PAUSED" or playing and "PLAYING" or "STOPPED"
    font_lcd(9.5)
    if rec then ST.lcd_text(st, lx + lw - TX(8) - gfx.measurestr(st), ly + TX(24.5) - gfx.texth / 2)
    else ST.lcdc(true); gfx.x, gfx.y = lx + lw - TX(8) - gfx.measurestr(st), ly + TX(24.5) - gfx.texth / 2; gfx.drawstr(st) end
    ST._gset(0.42, 0.11, 0.075, 1); gfx.rect(lx + TX(7), ly + TX(33), lw - TX(14), math.max(1, math.floor(TX(1))), 1)
  end
  add_hit(lx, ly, lx + lw, ly + TX(33), { type = "btn", click = function()   -- kattintás = ugrás pozícióra
    local ok, txt = reaper.GetUserInputs("Go to", 1, "Position (m:s or bar.beat):,extrawidth=60", tt)
    if not ok or txt == "" then return end
    local t = reaper.parse_timestr_pos(txt, txt:find(":") and 0 or 2)
    reaper.SetEditCurPos(t, true, true)
  end })

  -- tempó / ütemmutató
  local num, den, bpm = reaper.TimeMap_GetTimeSigAtTime(0, pos)
  local kx, kw, ky, kh = lx, TX(104), ly + TX(34), TX(15)
  if not TUN.on then
    local function low(t, x, sz, sub) font_lcd(sz); ST.lcdc(sub); gfx.x, gfx.y = x, ky + (kh - gfx.texth) / 2; gfx.drawstr(t); return gfx.x end
    local xe = low("BPM", kx + TX(8), 9, true)
    xe = low(string.format("%.2f", bpm), xe + TX(4), 11.5)
    low(string.format("%d/%d", num, den), xe + TX(8), 11.5)
    pcall(ST.perf_draw, lx + kw, ky, lw - kw - TX(8), kh)
  end
  add_hit(kx, ky, kx + kw, ky + kh, { type = "tempo", edit = tempo_edit })

  -- szállító-gombok
  local K, KH = 38.4, 40
  local L_ = ST.KLIT
  local spare = math.max(0, gfx.w / ts - TR_END)       -- free width: half before the transport keys, half after them
  ST.jog(357)                                          -- beside the display
  local u = 394 + spare / 2
  ST.bkey(u, 36.4, "start", false, nil, cmd(40042));       u = u + 39
  ST.bkey(u, 36.4, "rew",   false, nil, cmd(40084), true); u = u + 39
  ST.bkey(u, 36.4, "ff",    false, nil, cmd(40085), true); u = u + 39
  ST.bkey(u, 36.4, "end",   false, nil, cmd(40043));       u = u + 34 + 11
  ST.bkey(u, 44.4, "stop",  not playing and not paused and not rec, L_.amber, cmd(1016)); u = u + 47
  ST.bkey(u, 44.4, "play",  playing and not paused, L_.green, cmd(1007));                 u = u + 47
  ST.bkey(u, 44.4, "pause", paused, L_.amber, cmd(1008));                                 u = u + 47
  ST.bkey(u, 44.4, "rec",   rec, L_[2], cmd(1013));                                       u = u + 42 + 11
  ST.bkey(u, K, "loop", reaper.GetSetRepeat(-1) == 1, L_.amber, function() reaper.GetSetRepeat(2) end); u = u + 41
  ST.bkey(u, K, "metronome", reaper.GetToggleCommandState(40364) == 1, L_.amber, cmd(40364))
  -- right-click = REAPER's metronome settings: count-in before recording (bars)
  if hits[#hits] and hits[#hits][5] then hits[#hits][5].rclick = function() ST.countin_menu() end end
  add_tip(TX(u), ST.BY(12), TX(u + K), ST.BY(52), HELP_COL, { "CLICK", "Metronome on / off.",
    "Right-click = count-in before recording: off, 1, 2 or 4 bars – remembered for every project.",
    "It counts first, then the recording starts at the cursor. It needs the metronome on (this key lit)." }, true)
  u = u + K + 6
  -- the switch of the automatic record-arm, in plain sight (it is also in the right-click menu of the Console)
  local aon = reaper.GetExtState("Console", "auto_arm") ~= "0"
  local tk0 = ST.TVX; ST.TVX, ST.TK = u, 1              -- tkey counts from ST.TV: this one key stands at u
  tkey(ST.TV, 12, 62, KH, nil, aon, 1, function() ST.set_auto_arm(not aon) end, false, "AUTO REC")
  add_tip(TX(ST.TV), TY(12), TX(ST.TV + 62), TY(12 + KH), HELP_COL, { "AUTO REC", "Lit: the track you select is ready to record by itself.",
    "Off: only a track whose REC key you press." }, true)
  ST.TVX, ST.TK = tk0, 0.8
  u = u + 62 + 12 + spare / 2
  -- from here on: the function keys (TX places the virtual strip)
  ST.TVX = u
  u = ST.TV
  -- jelölők
  local M2 = 40
  tkey(u, 12, M2, KH, nil, false, 1, cmd(40172), false, "◂ MRK"); u = u + M2 + 4
  tkey(u, 12, M2, KH, nil, false, 1, cmd(40157), false, "+ MRK"); u = u + M2 + 4
  tkey(u, 12, M2, KH, nil, false, 1, cmd(40173), false, "▸ MRK"); u = u + M2 + 18; ST.tsep(u - 9)
  -- szerkesztés
  tkey(u, 12, M2, KH, "undo", false, 1, function() ST.U.undo() end, false, nil); add_tip(TX(u), TY(12), TX(u + M2), TY(12 + KH), HELP_COL, { "UNDO", "Cmd+Z" }, true); u = u + M2 + 4
  tkey(u, 12, M2, KH, "redo", false, 1, function() ST.U.redo_() end, false, nil); add_tip(TX(u), TY(12), TX(u + M2), TY(12 + KH), HELP_COL, { "REDO", "Cmd+Shift+Z" }, true); u = u + M2 + 4
  tkey(u, 12, M2, KH, "floppy", reaper.IsProjectDirty(0) > 0, 3, cmd(40026), false, nil); add_tip(TX(u), TY(12), TX(u + M2), TY(12 + KH), HELP_COL, { "SAVE", "Save the project (lit = unsaved changes)." }, true); u = u + M2 + 4
  -- EXPORT: click = choose, right-click = the same export again, straight away
  tkey(u, 12, 46, KH, "export", false, 1, function() ST.export_menu() end, false, nil)
  if hits[#hits] and hits[#hits][5] then hits[#hits][5].rclick = function() ST.export_run(reaper.GetExtState("Console", "export_last")) end end
  add_tip(TX(u), TY(12), TX(u + 46), TY(12 + KH), HELP_COL,
    { "EXPORT", "One click = the finished file: WAV 24-bit (48 or 96 kHz), MP3 320 kbps (44.1 or 48 kHz) or stems.",
      "Stems, mixed: every folder / track with its effects and fader, plus the reverb and delay returns.",
      "Stems, dry: every track without effects, before the fader (instruments stay on).",
      "Files go to the Export folder next to your project.   Right-click = the last export again." }, true)
  u = u + 46 + 4
  tkey(u, 12, M2 + 12, KH, nil, false, 1, function() TK.add_menu() end, false, "+ TRACK")
  add_tip(TX(u), TY(12), TX(u) + TX(M2 + 12), TY(12) + TX(KH), HELP_COL,
    { "ADD TRACK", "Adds a new track after the selected one. You choose:",
      "  mono audio (vocal, guitar, bass, one mic) and its input,",
      "  stereo audio (keys, stereo pair) and its input pair,",
      "  or a MIDI track with a software instrument from your installed plug-ins.",
      "Name it Vocal / Guitar / Bass / Drums / Synth... to get the matching colour." }, true)
  u = u + M2 + 12 + 8
  do -- EDIT: the track view (TCP) on / off – one screen: the Console docks under the tracks (on) or
     -- fills the screen (off); two screens: REAPER's main window (TCP) is shown (on) or hidden (off)
    local eon = ST.TCP.get()
    tkey(u, 12, 46, 40, "arrange", eon, 1, function() ST.TCP.set(not eon) end, false, "EDIT")
    add_tip(TX(u), TY(12), TX(u) + TX(46), TY(12) + TX(40), HELP_COL,
      { eon and "EDIT  (lit)" or "EDIT", "Click = the track view (TCP) for recording and editing on / off.",
        "One screen: the Console docks under the tracks; click again = the Console fills the screen.",
        "Two screens: the track view on the main screen is shown / hidden.",
        "The Console is the main view at start – like a studio console with its tape machine." }, true)
    u = u + 46 + 8
  end
  do -- CONSOLE ON / OFF
    ST.PWR.t = ST.PWR.t or 0
    if reaper.time_precise() - ST.PWR.t > 0.5 then
      ST.PWR.t = reaper.time_precise()
      ST.PWR.on = ST.PWR.get()
    end
    local pon = ST.PWR.on
    -- click = CONSOLE ON / OFF for the whole project – one channel type only, the Clean Channel
    tkey(u, 12, 46, 40, "fader", pon, 1, function()
      ST.PWR.on = not pon
      ST.PWR.set(not pon)
    end, false, nil)
    if hits[#hits] and hits[#hits][5] then hits[#hits][5].rclick = function() ST.PWR.reset() end end
    add_tip(TX(u), TY(12), TX(u) + TX(46), TY(12) + TX(40), HELP_COL,
      { pon and "CONSOLE ON  (lit)" or "CONSOLE OFF", "Click = Console on / off for the whole project (Clean Channel).",
        "New projects start with every module off – an empty sheet.",
        "ON: the filters, EQ and compressor of every channel strip, bus strip and the master switch on,",
        "in a neutral state (nothing changes the sound until you turn a knob).",
        "Gate, de-esser, tape, multiband and limiter you switch on by hand. AUX effects are not touched.",
        "OFF: every module is bypassed; the next ON brings your settings back.",
        "Right-click = reset everything to the empty sheet (neutral values, all off)." }, true)
    u = u + 46 + 8
  end
  u = u + 10
  -- GRID: a projekt rácsa (méret / típus / swing) és az adaptív rács; kattintás = menü,
  -- görgő = finomabb / durvább, jobb klikk = snap be / ki
  do
    local GR = ST.GR
    local m = GR.mult()
    local lab = GR.label()
    tkey(u, 12, 72, 40, "grid", m ~= 0, 1, function() GR.menu() end, false, lab)
    add_hit(TX(u), TY(12), TX(u + 72), TY(52), { type = "btn", click = function() GR.menu() end,
      rclick = function() reaper.Main_OnCommand(1157, 0) end, wheel = function(d) GR.step(d) end })
    add_tip(TX(u), TY(12), TX(u + 72), TY(52), HELP_COL,
      { "GRID: " .. lab .. (m ~= 0 and ("   ·   ADAPTIVE: " .. GR.mode_name(m):upper()) or "   ·   FIXED"),
        "Click = grid menu: adaptive width (follows the zoom), size, triplet / dotted / swing,",
        "measure grid, snap and grid lines.   Mouse wheel = finer / coarser.   Right-click = snap on / off.",
        "Lit = adaptive grid on: zooming in or out keeps the grid lines at a comfortable distance." }, true)
    u = u + 76
    local sn = GR.snap_on()
    tkey(u, 12, 40, 40, "magnet", sn, 3, function() reaper.Main_OnCommand(1157, 0) end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 40), TY(52), HELP_COL, { "SNAP: " .. (sn and "ON" or "OFF"), "Snap edits to the grid." }, true)
    u = u + 40 + 18; ST.tsep(u - 9)
  end
  draw_tuner(u)
  u = u + 66
  -- sorrend: PROJECTS, KEY BPM, REF, A/B, MIX PRESETS, PLUGINS, TRAINER, VKB, EDUCATION, HELP / INFO, MODERN / CLASSIC
  do
    local has = REF.find() ~= nil
    tkey(u, 12, 46, 40, "folder", ST.PRJ.open, 3, function()
      ST.PRJ.open = not ST.PRJ.open; ST.PLG.open = false; ST.MXP.open = false; ST.INF.open = false; ST.TRN.open = false; REF.KT.open = false; REF.open = false; sheet.open = false
      if ST.PRJ.open then ST.PRJ.q = ""; ST.PRJ.sel = 1; ST.PRJ.scroll = 0; ST.PRJ.recent_t = nil
        if not ST.PL.scan.busy and #ST.PL.roots() > 0 and not ST.PL.scan.done_at then ST.PL.cache_load(); ST.PL.scan_start() end end
    end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "PROJECTS", "Recent projects, favourites, templates and your project folders in one place.",
        "Type to search, see tempo / tracks / date, open (also in a new tab) or start from a template." }, true)
    u = u + 52
    tkey(u, 12, 46, 40, "note", REF.KT.open, 3, function() REF.KT.open = not REF.KT.open; REF.open = false; sheet.open = false; ST.TRN.open = false; ST.PRJ.open = false end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "KEY · TEMPO · METER", "Play an idea (guitar / keys / a loop) on the selected track: the Console tells",
        "its key, tempo and meter – APPLY sets them as the project's tempo, meter and key." }, true)
    u = u + 52
    tkey(u, 12, 46, 40, "disc", REF.open, 3, function()
      REF.open = not REF.open; REF.KT.open = false; sheet.open = false; ST.TRN.open = false; ST.PRJ.open = false
      if REF.open then REF.ensure_mix_meter() end                -- a saját mix mindig mérve
    end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "REFERENCE PLAYER", "Load a reference song, A/B it against your mix at matched loudness,",
        "compare LUFS / peaks / spectrum / phase / width, and MATCH MASTER to it." }, true)
    u = u + 52
    tkey(u, 12, 46, 40, "ab", REF.mode ~= "mix", 2, function() REF.toggle() end, false,
      REF.mode == "ref" and "REF" or (REF.mode == "refb" and "REF B" or nil))
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "A/B", (has or REF.B_playable()) and ("Now playing: " .. (REF.mode == "ref" and "REFERENCE" or (REF.mode == "refb" and "REFERENCE B" or "your MIX"))
        .. ". Click to switch: MIX → REF → REF B.")
        or "Load a reference first (REF).", "Same position, same loudness (LEVEL MATCH)." }, true)
    u = u + 52
  end
  -- MONITOR FX: click = the last monitoring plug-in after Console Monitor (e.g. headphone / room correction) on / off,
  -- right-click = open the monitoring FX chain
  do
    ST.MFX.init()
    local n, byp = ST.MFX.state()
    local m = reaper.GetMasterTrack(0)
    local ti, tname, ton
    for k = n - 1, 0, -1 do
      local _, nm = reaper.TrackFX_GetFXName(m, 0x1000000 + k, "")
      if not nm:find("Console Monitor", 1, true) and not nm:find("Console_Monitor", 1, true) then
        ti = 0x1000000 + k; tname = nm:gsub("^%w+:%s*", ""):gsub("%s*%b()%s*$", ""); ton = reaper.TrackFX_GetEnabled(m, ti)
      end
      break
    end
    tkey(u, 12, 46, 40, "headphones", ti ~= nil and ton and not byp, byp and 2 or 3, function()
      if ti then reaper.TrackFX_SetEnabled(m, ti, not reaper.TrackFX_GetEnabled(m, ti)) else ST.hp_menu() end      -- nothing there yet: choose the headphone
    end, false, byp and "BYP" or nil)
    hits[#hits][5].rclick = ST.hp_menu
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "MONITOR FX", "Effects on your speakers / headphones only (room or headphone correction) – never in the render.",
        ti and ((ton and "ON: " or "OFF: ") .. tname) or "Nothing after Console Monitor yet – click to choose your headphone.",
        byp and "The whole monitoring FX chain is bypassed." or "Click = on / off.  Right-click = headphone, amount, windows." }, true)
    u = u + 52
  end
  -- MIX PRESETS: artist / engineer presetek, referencia-bank és mix-bank egy böngészőben
  do
    local _, ca = reaper.GetProjExtState(0, "Console", "artist")
    local _, ce = reaper.GetProjExtState(0, "Console", "engineer")
    tkey(u, 12, 46, 40, "star", ST.MXP.open, 3, function()
      ST.MXP.open = not ST.MXP.open; ST.PLG.open = false; ST.INF.open = false; ST.PRJ.open = false; ST.TRN.open = false; REF.KT.open = false; REF.open = false; sheet.open = false
      if ST.MXP.open then ST.MXP.q = ""; ST.MXP.scroll = 0 end
    end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "MIX PRESETS", "Genre and mix-style presets, a preset from a song, your reference bank and your mix bank in one browser.",
        (ca ~= "" and ("Genre: " .. PR.style(ca) .. "   ") or "") .. (ce ~= "" and ("Mix style: " .. PR.style(ce)) or "") }, true)
  end
  u = u + 52
  -- MIX ADVISOR: one click = advice and problems for this mix
  tkey(u, 12, 46, 40, "bulb", ST.ADV.open, 3, function()
    ST.ADV.open = not ST.ADV.open; ST.MXP.open = false; ST.PLG.open = false; ST.INF.open = false; ST.PRJ.open = false; ST.TRN.open = false; REF.KT.open = false; REF.open = false; sheet.open = false
    if ST.ADV.open then ST.ADV.scan() end
  end, false, nil)
  add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
    { "MIX ADVISOR", "When you run out of ideas: advice and problems for this mix, channel by channel –",
      "calibration, clipping, low cut, EQ / compression extremes, panning of the low end, sends, mute / solo, names.",
      "Play the loudest part first, so the level checks have something to measure. FIX does the suggested step (one undo)." }, true)
  u = u + 52
  do
    do
      local trs = ST.TRL.read_state()
      local run = trs.mode == "running" or trs.mode == "paused"
      tkey(u, 12, 46, 40, "gauge", ST.TRN.open or run, run and 2 or 3, function()
        ST.TRN.open = not ST.TRN.open; ST.PRJ.open = false; ST.PLG.open = false; ST.MXP.open = false; ST.INF.open = false; REF.KT.open = false; REF.open = false; sheet.open = false end, false,
        run and (trs.rate .. "%") or nil)
      add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
        { "TRAINER – SPEED PRACTICE", "Loops the selected section and raises the speed step by step (70 % → 100 %…).",
          "Count-in, hold, back / advance. Only the playrate changes, the tempo map stays." }, true)
      u = u + 52
    end
  end
  -- BACKING TRACK: the band window (drums + bass + keys to play along with)
  tkey(u, 12, 46, 40, "band", false, 3, function()
    local id = reaper.AddRemoveReaScript(true, 0, dir .. "IYLAV - Backing Track.lua", true)
    if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
  end, false, nil)
  add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
    { "BACKING TRACK", "A band to play along with: pick a drum groove, a key and chords –",
      "the bass and the keys are written to that drummer's rhythm and style and play on three tracks." }, true)
  u = u + 52
  -- VKB: virtuális MIDI-billentyűzet (megjelenítés, minden bemenet a VKB-ra, kiosztás EN / HU)
  do
    ST.vkb_eff = ST.vkb_eff or ST.TB.effective()
    local mode, eff = ST.TB.vkb_mode(), ST.vkb_eff
    local shown = reaper.GetToggleCommandState(40377) == 1
    tkey(u, 12, 46, 40, "pianoroll", shown, 3, function()
      local sa = reaper.GetToggleCommandState(40637) == 1
      local id = ST.TB.mac_layout() or "?"
      gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
      local ch = gfx.showmenu((shown and "!" or "") .. "Show virtual MIDI keyboard|" .. (sa and "!" or "") .. "Send all keyboard input to the virtual keyboard||#Keyboard layout:|"
        .. (mode == "auto" and "!" or "") .. "Automatic – follow the macOS keyboard (now: " .. id .. ")|"
        .. (mode == "en" and "!" or "") .. "English (REAPER default, QWERTY)|" .. (mode == "hu" and "!" or "") .. "Hungarian Mac"
        .. "||#Keyboard shortcuts:|" .. (ST.KM.mode() == "reaper" and "!" or "") .. "REAPER's own|" .. (ST.KM.mode() == "pt" and "!" or "") .. "Pro Tools style")
      if ch == 1 then reaper.Main_OnCommand(40377, 0)
      elseif ch == 2 then reaper.Main_OnCommand(40637, 0)
      elseif ch == 8 or ch == 9 then
        -- keyboard shortcuts: REAPER's own or Pro Tools style – keymap_lib.lua
        local pt = ch == 9
        if (ST.KM.mode() == "pt") ~= pt then
          local ok, rep = ST.KM.set(pt)
          if ok then
            ST.restart_ask((pt and "Pro Tools style shortcuts:\n" .. table.concat(rep, "\n") or "REAPER's own shortcuts are back."))
          else reaper.MB("reaper-kb.ini could not be written.", "IYLAV", 0) end
        end
      elseif ch >= 4 and ch <= 6 then
        local m = ({ "auto", "en", "hu" })[ch - 3]
        local chg, e = ST.TB.set_vkb(m); ST.vkb_eff = e
        if chg then ST.restart_ask("Virtual MIDI keyboard layout: " .. (e == "en" and "English (REAPER default)." or "Hungarian Mac.")) end
      end
    end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "VKB – virtual MIDI keyboard", "Show it, send all computer-keyboard input to it, and choose the layout. Automatic (default): Hungarian Mac when macOS uses a Hungarian keyboard, English otherwise.",
        "Layout now: " .. (eff == "en" and "English (QWERTY)" or "Hungarian Mac") .. (mode == "auto" and " (automatic)" or "") }, true)
  end
  u = u + 52
  -- language EN / HU (only on computers with a Hungarian keyboard): one global switch, right before EDUCATION
  local three = ST.LG.hu_keyboard()
  if three then
    -- one key, three states: help OFF → EN → HU → OFF. OFF hides the help bubbles
    -- (warnings still show). English is the base: OFF and EN = English menus and messages, only HU switches them to
    -- Hungarian
    local hu = ST.lang() == "hu"
    local st = not HELP_ON and "OFF" or (hu and "HU" or "EN")
    tkey(u, 12, 46, 40, "globe", HELP_ON, 3, function()
      if not HELP_ON then HELP_ON = true; ST.set_lang("en")
      elseif not hu then ST.set_lang("hu")
      else HELP_ON = false; ST.set_lang("en") end
      reaper.SetExtState("Console", "help", HELP_ON and "1" or "0", true)
    end, false, st)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { hu and "SÚGÓ ÉS NYELV – KI / angol / magyar" or "HELP AND LANGUAGE – OFF / English / Hungarian",
        hu and "Kattintásonként: KI → EN → HU. KI = nincsenek súgóbuborékok, angol menük (a figyelmeztetések látszanak)." or "Each click: OFF → EN → HU. OFF = no help bubbles, English menus (warnings still show).",
        hu and "A nyelv az egész IYLAV-ra vonatkozik (buborékok, Education, menük, üzenetek, INFO)." or "The language is the whole IYLAV's (bubbles, Education, menus, messages, INFO)." })
    u = u + 52
  end
  tkey(u, 12, 46, 40, "book", sheet.open, 3, function() sheet.open = not sheet.open; sheet.scroll = 0 end, false, nil)
  add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
    { "EDUCATION", "Learn cards: mixing cheat sheet, mics, effects and instruments, outboards, glossary, mixing and musician styles." }, true)
  u = u + 52
  tkey(u, 12, 46, 40, "agent", ST.ASU and ST.ASU.S.open, 3, function()
    ST.ASU = ST.ASU or dofile(dir .. "assistant_ui.lua")
    local A_ = ST.ASU.S
    A_.open = not A_.open; A_.q = ""; A_.sel = 1; A_.scroll = 0; A_.tab = "search"
  end, false, nil)
  add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
    { "IYLAV AGENT (Cmd+K)", "Search what you want to do – it shows where it is in IYLAV and does it.",
      "GUIDES walk you through recording, comping, mixing, mastering and exporting step by step." }, true)
  u = u + 52
  if not three then   -- without a Hungarian keyboard: the plain help on / off key
    tkey(u, 12, 46, 40, "help", HELP_ON, 1, function()
      HELP_ON = not HELP_ON
      reaper.SetExtState("Console", "help", HELP_ON and "1" or "0", true)
    end, false, nil)
    add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
      { "HELP BUBBLES", "On: hover over anything in the Console to see what it does." }, true)
    u = u + 52
  end
  tkey(u, 12, 46, 40, "info", ST.INF.open, 3, function()
    ST.INF.open = not ST.INF.open; if ST.INF.open then ST.INFO = dofile(dir .. "info_lib.lua") end; ST.MXP.open = false; ST.PLG.open = false; ST.PRJ.open = false; ST.TRN.open = false; REF.KT.open = false; REF.open = false; sheet.open = false
    ST.INF.scroll = 0
  end, false, nil)
  add_tip(TX(u), TY(12), TX(u + 46), TY(52), HELP_COL,
    { "INFO", "About IYLAV: the technologies it uses, third-party parts and their licences, which modules go online, and its licence." }, true)
  u = u + 52
  TR_END = ST.TVX - spare + (u - ST.TV) * ST.TK + 8
end


-- ======================================================================= GLOBÁLIS ELŐADÓI PRESETEK
-- Egy kattintással: minden sáv Clean Stripje a neve alapján felismert hangszer szerint, a folderek és
-- a GROUP buszok kompresszora, a REVERB / DELAY busz, a reverb / delay send-szintek és a master.
ART.WORDS = {
  { "Drums",  { "drum", "dob", "kick", "lábdob", "labdob", "snare", "pergő", "pergo", " tom", "hihat", "hi-hat", " hat", " hh", "cymbal", "cintányér",
                "overhead", " oh ", "perc", "ütő", "loop", "beat", "808", "909", "linn", "room" } },
  { "Bass",   { "bass", "basszus", " bas ", "sub bass", "basszgit" } },
  { "Guitar", { "guitar", "gitár", "gitar", "gtr", "git ", "strat", "tele", "les paul", "riff", "acoustic", "akusztik" } },
  { "Synth",  { "synth", "szinti", "pad", "keys", "key ", "piano", "zongora", "organ", "orgona", "hammond", "rhodes", "wurli",
                "arp", "string", "vonós", "lead synth", "pluck", "sax", "horn", "brass", "trumpet", "trombita", "fúvós", "fuvos" } },
  { "Vocal",  { "vocal", "vox", "voc", "ének", "enek", "vokál", "vokal", "lead", "bv", "backing", "choir", "kórus", "korus",
                "harmony", "harm", " dal", "sing" } },
}
function ART.inst(name)
  local l = " " .. L.low(name) .. " "
  for _, w in ipairs(ART.WORDS) do
    for _, k in ipairs(w[2]) do if l:find(k, 1, true) then return w[1] end end
  end
end
-- a sáv hangszere: a saját neve, ha nem mond semmit, akkor a folder(ek) neve
ART.CAT = { drums = "Drums", bass = "Bass", guitar = "Guitar", synth = "Synth", keys = "Synth", lead = "Vocal", bgv = "Vocal" }
function ART.track_inst(tr)
  -- the Console's track type (set from the name by the Engine: "Synth Bass" = synth, "Bass Guitar" = bass) comes first
  local _, cat = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
  local ci = ART.CAT[(cat or ""):match("^[^#]*")]
  if ci then return ci end
  local _, nm = reaper.GetTrackName(tr)
  local i = ART.inst(nm)
  local p = reaper.GetParentTrack(tr)
  while not i and p do
    local _, pn = reaper.GetTrackName(p)
    i = ART.inst(pn)
    p = reaper.GetParentTrack(p)
  end
  return i
end
-- name = előadó vagy mérnök; eng = true: mérnök-preset (a mérnök saját presetjeiből)
function ART.apply(name, eng)
  local a = (not eng) and PR.artist(name) or nil
  if not eng and not a then return end
  local function find(kind, inst)
    if eng then return PR.engineer_find(kind, name, inst) end
    -- factory names are "<Artist> Style – …" (since 1.15.0); older user copies may still be "<Artist> – …"
    local function pf(k, rest) return PR.find(k, PR.style(name) .. " – " .. rest) or PR.find(k, name .. " – " .. rest) end
    if kind == "strip" then return pf("strip", inst) end
    if kind == "folder" then return pf("folder", inst .. " Folder") end
    if kind == "group" then return pf("group", ({ Drums = "Drum Group", Bass = "Bass Group",
      Guitar = "Guitar Group", Vocal = "Vocal Group", Synth = "Synth Group" })[inst]) end
    if kind == "reverb" then return PR.find("reverb", a.reverb) end
    if kind == "delay" then return PR.find("delay", a.delay) end
    if kind == "master" then return pf("master", "Master") end
  end
  local n = { strip = 0, folder = 0, group = 0, skip = {} }
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local good, err = pcall(function()
  -- the clean strip always runs with a preset: CONSOLE ON first, then the preset's values
  if not ST.PWR.get() then ST.PWR.set(true) end
  ST.PWR.on = true
  local idx = { Drums = 1, Bass = 2, Guitar = 3, Vocal = 4, Synth = 5 }
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local c = L.find_ctrl(tr)
    if c >= 0 then
      local inst = ART.track_inst(tr)
      local folder = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5
      if folder then
        local gc = G.find_ctrl(tr)
        if gc >= 0 and inst then
          local p = find("folder", inst)
          if p then PR.apply(tr, gc, "folder", p); n.folder = n.folder + 1 end
        end
        if not inst then local _, tn = reaper.GetTrackName(tr); n.skip[#n.skip + 1] = tn end
      elseif inst then
        local p = find("strip", inst)
        if p then
          PR.apply(tr, c, "strip", p)
          -- reverb / delay küldés (strip slider 34 / 35) – csak az előadói preseteknél
          if a then
            for k, l in pairs({ [5] = a.srv, [6] = a.sdl }) do if l[idx[inst]] > A.OFF + 0.5 then n[k] = true end end      -- a send that is on
            reaper.TrackFX_SetParam(tr, c, 33, a.srv[idx[inst]])
            reaper.TrackFX_SetParam(tr, c, 34, a.sdl[idx[inst]])
          end
          n.strip = n.strip + 1
        end
      else
        local _, tn = reaper.GetTrackName(tr); n.skip[#n.skip + 1] = tn
      end
    end
  end
  -- AUX buses. A genre sends to REVERB / DELAY: the bus has to be there now, not only when the Engine makes it a moment later (until 1.101.484
  -- a project without these buses got them empty, without the genre's reverb and delay)
  if a then
    for k = 5, 6 do
      if n[k] then
        local bt = A.bus(k, true)
        if bt and G.find_ctrl(bt) < 0 then G.add_ctrl(bt, k) end
      end
    end
  end
  for k = 1, A.N do
    local bt = A.bus(k, false)
    if bt then
      local gc = G.find_ctrl(bt)
      if gc >= 0 then
        if k == 5 then
          local p = find("reverb"); if p then PR.apply(bt, gc, "reverb", p) end
        elseif k == 6 then
          local p = find("delay"); if p then PR.apply(bt, gc, "delay", p) end
        else
          local _, bn = reaper.GetTrackName(bt)
          local inst = ART.inst(bn)
          if inst then
            local p = find("group", inst)
            if p then PR.apply(bt, gc, "group", p); n.group = n.group + 1 end
          end
        end
      end
    end
  end
  -- master
  local mt = reaper.GetMasterTrack(0)
  local mc = M.find_ctrl(mt)
  if mc >= 0 then local p = find("master"); if p then PR.apply(mt, mc, "master", p) end end
  reaper.SetProjExtState(0, "Console", eng and "engineer" or "artist", name)
  end)
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: " .. (eng and "engineer" or "artist") .. " preset – " .. name, -1)
  if not good then reaper.ShowConsoleMsg("IYLAV – MIX PRESETS: " .. tostring(err) .. "\n") end
  return n
end
-- egy artist / engineer preset alkalmazása megerősítéssel (a MIX PRESETS böngésző és a menük közös része)
-- the compressors of the presets are set for channels at the AUTO level (about -18 dBFS RMS): a line for the question when some are not
function ART.uncal()
  local n = 0
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local c = L.find_ctrl(tr)
    if c >= 0 and reaper.CountTrackMediaItems(tr) > 0 and ART.track_inst(tr) and reaper.TrackFX_GetParam(tr, c, 47) < 0.5 then n = n + 1 end
  end
  return n > 0 and string.format("\n\n%d channel(s) are not calibrated yet (no green lamp): Cancel, AUTO ALL while the song plays, then the preset – its compressors are set for that level.", n) or ""
end
function ART.confirm_apply(name, eng)
  local ok
  if eng then
    ok = reaper.MB("Apply the global '" .. PR.style(name) .. "' mix style?\n\n"
      .. "Every track gets this mix style's channel preset for its instrument (by the track name),\n"
      .. "plus its folder / GROUP bus, REVERB / DELAY bus and Master Channel presets.\n"
      .. "Send levels are not changed. Your current settings are overwritten (one undo step: Cmd+Z)." .. ART.uncal(), "Console – mix style", 1)
  else
    ok = reaper.MB("Apply the global '" .. PR.style(name) .. "' preset?\n\n"
      .. "Every track gets a starting sound by its name (drums, bass, guitar, vocal, synth / keys, sax / horns),\n"
      .. "plus the folder and GROUP bus compressors, the REVERB / DELAY buses, the reverb / delay sends\n"
      .. "and the Master Channel.\n"
      .. "Your current settings are overwritten (one undo step: Cmd+Z)." .. ART.uncal(), "Console – genre preset", 1)
  end
  if ok ~= 1 then return end
  local n = ART.apply(name, eng)
  if n and #n.skip > 0 then
    reaper.MB(string.format("%s applied to %d track(s), %d folder(s), %d group bus(es).\n\n"
      .. "Not recognised (left unchanged):\n%s\n\nTip: name the track e.g. 'Kick', 'Bass', 'Gtr L', 'Lead Vox', 'Synth Pad'.",
      PR.style(name), n.strip, n.folder, n.group, table.concat(n.skip, ", ")), "Console – preset", 0)
  end
end
-- mix-bank elem visszahívása (megerősítéssel, a hozzá mentett referenciával)
function REF.recall_ask(s2)
  if reaper.MB("Recall the mix preset '" .. s2.name .. "' (" .. (s2.full and "full sound: strips, buses, master, faders, pans, sends"
    or "balance: faders, pans, sends") .. ")?\n\nTracks are matched by name, then by instrument. One undo step.", "Console – mix bank", 1) ~= 1 then return end
  REF.recall_mix(s2)
  if s2.ref then
    for _, p in ipairs(REF.bank_load("reference_bank.lua")) do
      if (p.artist .. " – " .. p.title) == s2.ref then
        REF.profile = p
        REF.say("Mix preset recalled; its reference: " .. s2.ref .. " (saved measurement).")
        break
      end
    end
  end
end

function ART.menu()
  local _, cur = reaper.GetProjExtState(0, "Console", "artist")
  local items = {}
  for _, a in ipairs(PR.ARTISTS) do items[#items + 1] = (a[1] == cur and "!" or "") .. PR.style(a[1]):gsub("[|!#<>]", ""):gsub("&", "&&") end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  local a = PR.ARTISTS[r]
  if not a then return end
  local ok = reaper.MB("Apply the global '" .. PR.style(a[1]) .. "' preset?\n\n"
    .. "Every track gets a starting sound by its name (drums, bass, guitar, vocal, synth / keys, sax / horns),\n"
    .. "plus the folder and GROUP bus compressors, the REVERB / DELAY buses, the reverb / delay sends\n"
    .. "and the Master Channel. Your current settings are overwritten (one undo step: Cmd+Z).", "Console – musician preset", 1)
  if ok ~= 1 then return end
  local n = ART.apply(a[1])
  if n and #n.skip > 0 then
    reaper.MB(string.format("%s applied to %d track(s), %d folder(s), %d group bus(es).\n\n"
      .. "Not recognised (left unchanged):\n%s\n\nTip: name the track e.g. 'Kick', 'Bass', 'Gtr L', 'Lead Vox', 'Synth Pad'.",
      PR.style(a[1]), n.strip, n.folder, n.group, table.concat(n.skip, ", ")), "Console – musician preset", 0)
  end
end


-- ======================================================================= REFERENCIA-LEJÁTSZÓ (A/B)
-- A referencia fájl egy külön REFERENCE sávon szól (a REAPER saját codecjeivel: wav, aiff, flac, mp3,
-- ogg, m4a …), a mixtől függetlenül, közvetlenül a hardverkimenetre (1/2) – nem megy át a master
-- processzorain. A/B: MIX = a REFERENCE küldés némítva; REF = a master némítva, a referencia szól.
-- Mérés: Console_RefMeter.jsfx két példánya (slot 0 a master lánc végén, slot 1 a REFERENCE sávon, fader
-- előtt) – ugyanaz az algoritmus mindkét oldalon. Hangerő-illesztés: a referencia sáv fadere követi a
-- mix hallott hangosságát (integrált LUFS, kezdetben short-term), hogy a hangerő ne tévesszen meg.
REF.BANDS = {}
for b = 0, 30 do REF.BANDS[b + 1] = 1000 * 2 ^ ((b - 17) / 3) end
REF.G = { [0] = 5000, [1] = 5300, [2] = 5600 }
REF.mode = "mix"
REF.match = reaper.GetExtState("Console", "ref_match") ~= "0"
REF.msg, REF.msg_t = "", 0
function REF.g(slot, off) return reaper.gmem_read(REF.G[slot] + off) end
function REF.find()
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local _, rf = reaper.GetSetMediaTrackInfo_String(t, "P_EXT:console_ref", "", false)
    if rf == "1" then return t end
  end
end
function REF.meter_idx(tr, name)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
    if nm == name or nm:find("Console_RefMeter", 1, true) or nm:find("Reference Meter", 1, true) then return i end
  end
  return -1
end
function REF.add_meter(tr, name, slot)
  local i = REF.meter_idx(tr, name)
  if i >= 0 then return i end
  for _, n in ipairs({ "JS:Console_RefMeter.jsfx", "JS:Console_RefMeter", "Console_RefMeter.jsfx" }) do
    i = reaper.TrackFX_AddByName(tr, n, false, -1)
    if i and i >= 0 then
      reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", name)
      reaper.TrackFX_SetParam(tr, i, 0, slot)
      return i
    end
  end
  return -1
end
-- a mix mérője a master lánc legvégén (a Console Meter után)
function REF.ensure_mix_meter()
  local mt = reaper.GetMasterTrack(0)
  if REF.meter_idx(mt, "Reference Meter (Mix)") >= 0 then return true end
  local i = REF.add_meter(mt, "Reference Meter (Mix)", 0)
  if i < 0 then
    reaper.MB("Console_RefMeter.jsfx was not found in the REAPER Effects folder.\n\n"
      .. "Copy the new files to Scripts/Console and run Console_Install.lua again.", "Console – reference", 0)
    return false
  end
  return true
end
function REF.hw_send(tr)
  for i = 0, reaper.GetTrackNumSends(tr, 1) - 1 do return i end
  local i = reaper.CreateTrackSend(tr, nil)
  if i and i >= 0 then
    reaper.SetTrackSendInfo_Value(tr, 1, i, "I_DSTCHAN", 0)
    reaper.SetTrackSendInfo_Value(tr, 1, i, "I_SENDMODE", 0)
  end
  return i
end
function REF.item(tr) return tr and reaper.GetTrackMediaItem(tr, 0) end
function REF.file_name(tr)
  local it = REF.item(tr)
  local tk = it and reaper.GetActiveTake(it)
  if not tk then return nil end
  local src = reaper.GetMediaItemTake_Source(tk)
  local fn = reaper.GetMediaSourceFileName(src, "")
  return fn and fn:match("([^/\\]+)$") or fn
end
-- ---------------------------------------------------------------- a referencia neve (előadó / cím)
-- fájl: a beágyazott címkékből (ID3, RIFF INFO, Vorbis, MP4/iTunes, XMP); élő stream: a macOS-ből
-- (Apple Music: az éppen szóló dal; böngésző: a YouTube-lap címe), ahogy az autóhifi is kiírja.
function REF.tags_of_source(src)
  if not (src and reaper.GetMediaFileMetadata) then return nil end
  local list = select(2, reaper.GetMediaFileMetadata(src, "")) or ""
  local artist, title
  for key in list:gmatch("[^\r\n]+") do
    local k = key:lower()
    local function val() local _, v = reaper.GetMediaFileMetadata(src, key); return v and v ~= "" and not v:find("%[Binary") and v or nil end
    if not title and (k:match(":tit2$") or k:match(":inam$") or k:match(":title$") or k:match("nam$") or k:match("dc/title")) then title = val() end
    if not artist and (k:match(":tpe1$") or k:match(":iart$") or k:match(":artist$") or k:match("art$") or k:match("dm/artist")) then artist = val() end
  end
  if artist or title then return artist or "", title or "" end
  return nil
end
function REF.tags_of_track(tr)
  local it = tr and REF.item(tr)
  local tk = it and reaper.GetActiveTake(it)
  if not tk then return nil end
  return REF.tags_of_source(reaper.GetMediaItemTake_Source(tk))
end
-- "(3) Artist - Title (Official Video) - YouTube" -> "Artist", "Title"
function REF.clean_stream_title(t)
  t = (t or ""):gsub("–", "-"):gsub("—", "-")
  t = t:gsub("^%(%d+%)%s*", ""):gsub("%s*[%-|]%s*YouTube%s*$", "")
  local function ci(w)   -- kis- és nagybetű-független minta
    return (w:gsub("%a", function(c) return "[" .. c:lower() .. c:upper() .. "]" end):gsub(" ", "%%s+"))
  end
  for _, w in ipairs({ "official music video", "official video", "official audio", "official lyric video", "official hd video",
                       "lyric video", "lyrics", "audio", "video", "hd", "hq", "4k", "visualizer", "visualiser" }) do
    t = t:gsub("%s*[%(%[]%s*" .. ci(w) .. "%s*[%)%]]", "")
  end
  t = t:gsub("%s*[%(%[]%s*[Oo]fficial[^%)%]]*[%)%]]", "")
  t = t:gsub("^%s+", ""):gsub("%s+$", "")
  local a, b = t:match("^(.-)%s+%-%s+(.+)$")
  if a then return a, b end
  return "", t
end
REF.np = REF.np or {}           -- src ("music" / "browser") -> { artist, title, t }
function REF.np_script()
  local path = REF.LDIR .. "/now_playing.sh"
  if REF.np_written then return path end
  reaper.RecursiveCreateDirectory(REF.LDIR, 0)
  local f = io.open(path, "w")
  if not f then return nil end
  f:write([[#!/bin/sh
# Console: az éppen szóló referencia neve (csak olvas, semmit nem indít el)
OUT="$2"
if [ "$1" = "music" ]; then
  if pgrep -xq Music; then
    osascript -e 'tell application "Music" to if player state is playing then return (artist of current track) & tab & (name of current track)' > "$OUT.tmp" 2>/dev/null
  else : > "$OUT.tmp"; fi
else
  : > "$OUT.tmp"
  if pgrep -xq Safari; then
    osascript -e 'tell application "Safari" to repeat with w in windows
repeat with t in tabs of w
if (URL of t) contains "youtube.com/watch" then return tab & (name of t)
end repeat
end repeat' > "$OUT.tmp" 2>/dev/null
  fi
  for B in "Google Chrome" "Arc" "Brave Browser" "Microsoft Edge" "Vivaldi" "Opera"; do
    [ -s "$OUT.tmp" ] && break
    if pgrep -xq "$B"; then
      osascript -e "tell application \"$B\" to repeat with w in windows
repeat with t in tabs of w
if (URL of t) contains \"youtube.com/watch\" then return tab & (title of t)
end repeat
end repeat" > "$OUT.tmp" 2>/dev/null
    fi
  done
fi
mv -f "$OUT.tmp" "$OUT"
]])
  f:close()
  REF.np_written = true
  return path
end
-- háttérben kérdezi le (nem állítja meg a Console-t), a következő körben olvassa be
function REF.np_tick()
  local now = reaper.time_precise()
  for _, src in ipairs({ "music", "browser" }) do
    local active = (REF.lis_on and REF.lis_src == src) or (REF.B_lis() and REF.B.src == src) or (ST.SNG and ST.SNG.own_src() == src)
    if active then
      local out = REF.LDIR .. "/now_playing_" .. src .. ".txt"
      local f = io.open(out, "r")
      if f then
        local line = (f:read("l") or ""):gsub("[\r\n]+$", "")
        f:close(); os.remove(out)
        if line ~= "" then
          local a, t = line:match("^(.-)\t(.*)$")
          a, t = a or "", t or line
          if src == "browser" then a, t = REF.clean_stream_title(t) end
          if t ~= "" then REF.np[src] = { artist = a, title = t, t = now } end
        end
      end
      REF.np_last = REF.np_last or {}
      if now - (REF.np_last[src] or 0) > 4 and reaper.ExecProcess then
        REF.np_last[src] = now
        local sh = REF.np_script()
        if sh then reaper.ExecProcess('/bin/sh "' .. sh .. '" ' .. src .. ' "' .. out .. '"', -1) end
      end
    end
  end
end
-- a forrás neve kiírásra: "Előadó – Cím" vagy nil
function REF.np_name(src)
  local n = REF.np[src]
  if not n then return nil end
  return (n.artist ~= "" and (n.artist .. " – ") or "") .. n.title
end

function REF.reset(slot)
  if slot == nil then REF.reset(0); REF.reset(1); return end
  if REF.snaps then REF.snaps[slot] = {} end
  if slot == 0 then reaper.gmem_write(3150, reaper.gmem_read(3150) + 1) end      -- the mix is measured by the Console Meter
  if slot == 1 and REF.KT then REF.KT.reset(0) end
  if slot == 1 and REF.lis_on then REF.lis.reset = REF.lis.reset + 1; REF.lis_write() end
  reaper.gmem_write(REF.G[slot] + 100, reaper.gmem_read(REF.G[slot] + 100) + 1)
  if slot == 1 then reaper.gmem_write(REF.G[1] + 4, 0) end      -- the old figures count no more, even before the meter runs again
end
-- a REFERENCE sáv (létrehozza, ha nincs): master-küldés ki, hardverkimenet 1/2, mérő, szín, üres
function REF.ensure_track()
  local tr = REF.find()
  if not tr then
    local n = reaper.CountTracks(0)
    reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(n, false)
    tr = reaper.GetTrack(0, n)
    reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:console_ref", "1", true)
    -- utolsó sáv: ha előtte egy folder nyitva maradna, ne kerüljön bele
    reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
  end
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)
  reaper.SetTrackColor(tr, reaper.ColorToNative(90, 160, 230))
  REF.hw_send(tr)
  REF.add_meter(tr, "Reference Meter (Ref)", 1)
  REF.KT.add(tr, 0)
  do local ki = REF.KT.find(tr); if ki >= 0 then reaper.TrackFX_SetEnabled(tr, ki, not REF.lis_on) end end
  for i = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do reaper.DeleteTrackMediaItem(tr, reaper.GetTrackMediaItem(tr, i)) end
  return tr
end
-- ÉLŐ BEMENET mint referencia (a hangkártya egy bemenete, pl. egy külső lejátszó): a sáv csak monitoroz
-- (felvétel letiltva), a mérő méri, az A/B és a hangerő-illesztés ugyanúgy megy.
function REF.load_input()
  local n = reaper.GetNumAudioInputs()
  if n < 2 then reaper.MB("The current audio device has no stereo input.", "Console – reference", 0); return end
  local items, idx = {}, {}
  for i = 0, n - 2, 2 do
    local a = reaper.GetInputChannelName(i) or ("In " .. (i + 1))
    local b = reaper.GetInputChannelName(i + 1) or ("In " .. (i + 2))
    items[#items + 1] = string.format("In %d/%d:  %s / %s", i + 1, i + 2, a, b):gsub("[|!#<>]", "")
    idx[#idx + 1] = i
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  local i = idx[r]
  if not i then return end
  REF.lis_stop()
  if not REF.ensure_mix_meter() then return end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = REF.ensure_track()
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", i | 1024)   -- sztereó pár
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 2)           -- felvétel letiltva, csak monitorozás
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", string.format("REFERENCE – live input %d/%d", i + 1, i + 2), true)
  REF.set_mode("mix", tr)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: reference from live input", -1)
  REF.profile = nil
  REF.reset()
  REF.say("Live input reference: it is measured live while it plays. SAVE REFERENCE… keeps the measurement.")
end
function REF.load()
  local ok, fn = reaper.GetUserFileNameForRead("", "Console – load reference track", "")
  if not ok or not fn or fn == "" then return end
  REF.lis_stop()
  if not REF.ensure_mix_meter() then return end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = REF.ensure_track()
  -- fájl mód: az élő bemenet (ha volt) kikapcsolva
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 0)
  local src = reaper.PCM_Source_CreateFromFile(fn)
  local it = reaper.AddMediaItemToTrack(tr)
  local tk = reaper.AddTakeToMediaItem(it)
  reaper.SetMediaItemTake_Source(tk, src)
  local len = reaper.GetMediaSourceLength(src)
  reaper.SetMediaItemInfo_Value(it, "D_POSITION", 0)
  reaper.SetMediaItemInfo_Value(it, "D_LENGTH", len)
  local short = fn:match("([^/\\]+)$") or fn
  local ta, tt = REF.tags_of_source(src)
  local nm = (tt and tt ~= "") and ((ta ~= "" and (ta .. " – ") or "") .. tt) or short:gsub("%.[%w]+$", "")
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "REFERENCE – " .. nm, true)
  reaper.UpdateItemInProject(it)
  REF.set_mode("mix", tr)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: load reference track", -1)
  reaper.UpdateArrange()
  REF.profile = nil
  REF.reset()
  REF.say("Reference loaded. Play the song – both sides are measured while playing; A/B to compare.")
end
function REF.at_cursor()
  local it = REF.item(REF.find())
  if not it then return end
  reaper.Undo_BeginBlock()
  reaper.SetMediaItemInfo_Value(it, "D_POSITION", reaper.GetCursorPosition())
  reaper.Undo_EndBlock("Console: move reference to the edit cursor", -1)
  reaper.UpdateArrange()
end
function REF.remove()
  local tr = REF.find()
  if not tr then return end
  if reaper.MB("Remove the REFERENCE track from the project?", "Console – reference", 1) ~= 1 then return end
  REF.set_mode("mix", tr)
  reaper.Undo_BeginBlock(); reaper.DeleteTrack(tr); reaper.Undo_EndBlock("Console: remove reference track", -1)
end
-- A/B: "mix" vagy "ref"
function REF.set_mode(m, tr)
  tr = tr or REF.find()
  local mt = reaper.GetMasterTrack(0)
  if m == "ref" and not tr and not REF.lis_on then m = "mix" end
  if m == "refb" and not REF.B_playable() then m = "mix" end
  REF.mode = m
  if REF.lis_on or REF.B_lis() then REF.lis_write() end
  if tr then
    local si = REF.hw_send(tr)
    if si and si >= 0 then reaper.SetTrackSendInfo_Value(tr, 1, si, "B_MUTE", (m == "ref" and not REF.lis_on) and 0 or 1) end
  end
  local tb = REF.findB()
  if tb then
    local si = REF.hw_send(tb)
    if si and si >= 0 then reaper.SetTrackSendInfo_Value(tb, 1, si, "B_MUTE", (m == "refb" and REF.B_track()) and 0 or 1) end
  end
  reaper.SetMediaTrackInfo_Value(mt, "B_MUTE", m ~= "mix" and 1 or 0)
end
function REF.toggle()
  if not REF.find() and not REF.lis_on and not REF.B_playable() then REF.open = true; return end
  -- MIX → REF (A) → REF B (ha van) → MIX
  local hasA = REF.find() ~= nil or REF.lis_on
  if REF.mode == "mix" then REF.set_mode(hasA and "ref" or "refb")
  elseif REF.mode == "ref" and REF.B_playable() then REF.set_mode("refb")
  else REF.set_mode("mix") end
end
function REF.say(t) REF.msg, REF.msg_t = t, reaper.time_precise() end
-- hallott hangosság: a mérő fader előtt mér, ezért a master / referencia fader hozzáadódik
function REF.loud(slot)
  local t = REF.g(slot, 4)
  if t >= 5 and REF.g(slot, 3) > -70 then return REF.g(slot, 3), "I" end
  local s = REF.g(slot, 2)
  if s > -60 then return s, "S" end
end
-- hangerő-illesztés (minden képkockában)
function REF.loudB() return REF.loud(2) end
function REF.tick()
  if REF.snap_tick then REF.snap_tick() end
  if REF.lis_on or REF.B_lis() then REF.lis_tick(); REF.np_tick() end
  -- REF B fájl: hangerő-illesztés a sáv faderén
  if REF.B_track() and REF.match then
    local tb = REF.findB()
    local mi, rb = REF.loud(0), REF.loudB()
    if tb and mi and rb then
      local mf = lin2db(reaper.GetMediaTrackInfo_Value(reaper.GetMasterTrack(0), "D_VOL"))
      local want = math.max(-40, math.min(12, mi + mf - rb))
      local cur = lin2db(reaper.GetMediaTrackInfo_Value(tb, "D_VOL"))
      if math.abs(want - cur) > 0.05 then reaper.SetMediaTrackInfo_Value(tb, "D_VOL", db2lin(cur + (want - cur) * 0.25)) end
    end
  end
  if REF.mode == "refb" and not REF.B_playable() then REF.set_mode("mix") end
  if REF.lis_on then return end
  local tr = REF.find()
  if not tr then
    if REF.mode == "ref" then REF.set_mode("mix") end
    return
  end
  if not REF.match then return end
  local mi, ri = REF.loud(0), REF.loud(1)
  if not (mi and ri) then return end
  local mt = reaper.GetMasterTrack(0)
  local mf = lin2db(reaper.GetMediaTrackInfo_Value(mt, "D_VOL"))
  local want = math.max(-40, math.min(12, mi + mf - ri))
  local cur = lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL"))
  if math.abs(want - cur) > 0.05 then
    reaper.SetMediaTrackInfo_Value(tr, "D_VOL", db2lin(cur + (want - cur) * 0.25))
  end
end
-- spektrum relatív görbe (100 Hz – 10 kHz átlagához képest)
function REF.rel(slot, off)
  local v, sum, n = {}, 0, 0
  for b = 1, 31 do
    v[b] = REF.g(slot, off + b - 1)
    if REF.BANDS[b] >= 100 and REF.BANDS[b] <= 10000 and v[b] > -95 then sum = sum + v[b]; n = n + 1 end
  end
  local m = n > 0 and sum / n or 0
  for b = 1, 31 do v[b] = v[b] - m end
  return v
end
-- ---------------------------------------------------------------- MATCH MASTER
-- A referencia mért adatai alapján a Master Channel processzorait állítja:
--   EQ: LF / HF polc és egy MID harang a hosszú távú spektrum-különbség szerint (fokozatosan, 70 %)
--   Bus comp: a PLR (true peak – integrált hangosság) különbsége szerint tömörebb / lazább
--   Limiter: a referencia integrált hangossága és true peak plafonja (a kalibráció logikájával)
-- A szélességet csak kiírja (a masteren nincs M/S szélesség-szabályzó).
function REF.match_master()
  local mt = reaper.GetMasterTrack(0)
  local fx = M.find_ctrl(mt)
  if fx < 0 then REF.say("No Master Channel on the master track."); return end
  REF.ensure_mix_meter()
  if REF.g(1, 4) < 10 or REF.g(0, 4) < 10 then
    REF.say("Not enough data – play at least 10 s of both the mix and the reference (the louder parts are best).")
    return
  end
  local mr, rr = REF.rel(0, 60), REF.rel(1, 60)
  local d = {}
  for b = 1, 31 do d[b] = rr[b] - mr[b] end
  local function avg(lo, hi)
    local s, n = 0, 0
    for b = 1, 31 do if REF.BANDS[b] >= lo and REF.BANDS[b] <= hi then s = s + d[b]; n = n + 1 end end
    return n > 0 and s / n or 0
  end
  local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
  local dl, dh = avg(40, 125), avg(6300, 16000)
  local S = M.S
  local cur_lf, cur_hf = P(mt, fx, S.lf_g), P(mt, fx, S.hf_g)
  local new_lf = clamp(cur_lf + 0.7 * dl, -6, 6)
  local new_hf = clamp(cur_hf + 0.7 * dh, -6, 6)
  -- MID: a 200 Hz – 5 kHz közötti legnagyobb maradék eltérés (3 sávos simítással)
  local bi, bv = nil, 0
  for b = 2, 30 do
    local f = REF.BANDS[b]
    if f >= 200 and f <= 5000 then
      local r = (d[b - 1] + d[b] + d[b + 1]) / 3
      if math.abs(r) > math.abs(bv) then bi, bv = b, r end
    end
  end
  local cur_mg, cur_mf = P(mt, fx, S.mid_g), P(mt, fx, S.mid_f)
  local new_mg, new_mf = cur_mg, cur_mf
  if bi and math.abs(bv) > 1 then
    local f = REF.BANDS[bi]
    if math.abs(cur_mg) > 0.05 and math.abs(math.log(f / cur_mf, 2)) < 0.6 then
      new_mg = clamp(cur_mg + 0.6 * bv, -6, 6); new_mf = cur_mf
    else
      new_mg = clamp(0.6 * bv, -6, 6); new_mf = math.floor(f + 0.5)
    end
  end
  -- dinamika: PLR
  local Ir, TPr, Im, TPm = REF.g(1, 3), REF.g(1, 5), REF.g(0, 3), REF.g(0, 5)
  local plr_r, plr_m = TPr - Ir, TPm - Im
  local dd = plr_m - plr_r
  local cur_thr = P(mt, fx, S.c_thr)
  local new_thr = cur_thr
  if dd > 1.5 then new_thr = clamp(cur_thr - math.min(6, dd * 1.2), -30, 0)
  elseif dd < -1.5 then new_thr = clamp(cur_thr + math.min(6, -dd * 1.2), -30, 0) end
  reaper.Undo_BeginBlock()
  SETP(mt, fx, S.eq_in, 1)
  SETP(mt, fx, S.lf_g, new_lf); if math.abs(cur_lf) < 0.05 then SETP(mt, fx, S.lf_f, 100) end
  SETP(mt, fx, S.hf_g, new_hf); if math.abs(cur_hf) < 0.05 then SETP(mt, fx, S.hf_f, 10000) end
  SETP(mt, fx, S.mid_g, new_mg); SETP(mt, fx, S.mid_f, new_mf); SETP(mt, fx, S.mid_q, 0.8)
  if new_thr ~= cur_thr then
    SETP(mt, fx, S.c_in, 1); SETP(mt, fx, S.c_thr, new_thr)
    if dd > 1.5 then SETP(mt, fx, S.c_ratio, 0); SETP(mt, fx, S.c_att, 5); SETP(mt, fx, S.c_rel, 4) end
  end
  -- hangosság + plafon a referencia szerint (a kalibráció logikája)
  local tp_target = clamp(TPr, -3, -0.1)
  CAL.tr, CAL.fx = mt, fx
  local keep = CAL.target
  CAL.targets[#CAL.targets + 1] = { id = "ref", label = "REFERENCE", lufs = Ir, tp = tp_target + 0.1, info = "Reference" }
  CAL.target = "ref"
  -- a kalibráció a Console Meter mérését használja; itt a saját (azonos algoritmusú) mix mérőt adjuk át
  CAL.apply_with = { I = Im, TP = TPm }
  CAL.apply()
  CAL.apply_with = nil
  table.remove(CAL.targets)
  CAL.target = keep
  reaper.Undo_EndBlock("Console: match master to the reference", -1)
  REF.reset(0)
  REF.say(string.format("Matched: LF %+.1f  HF %+.1f  MID %+.1f dB @ %s  |  comp thr %.1f  |  limiter → %.1f LUFS, ceiling %.1f dBTP."
    .. "  Width: ref %d %%, mix %d %%.  Play the mix again to re-measure.",
    new_lf, new_hf, new_mg, new_mf >= 1000 and string.format("%.1fk", new_mf / 1000) or tostring(new_mf),
    new_thr, Ir, tp_target, math.floor(REF.g(1, 10) + 0.5), math.floor(REF.g(0, 10) + 0.5)))
end

-- ---------------------------------------------------------------- TONE MATCH (a ReaEQ in the master inserts since 1.101.482; eq_set_lib.lua)
function REF.tone_fx(mt)
  local E = ST.eqs()
  for _, e in ipairs(M.ins_list(mt) or {}) do
    if e.name ~= "Song Tone" and ((e.name or ""):find("Tone Match", 1, true) or (e.name or ""):find("Match EQ", 1, true)) then
      if L.RU.kind(mt, e.addr) == "reaeq" then return e.addr end
    end
  end
  return nil
end
function REF.match_eq()
  local mt = reaper.GetMasterTrack(0)
  REF.ensure_mix_meter()
  if REF.g(1, 4) < 10 or REF.g(0, 4) < 10 then
    REF.say("Not enough data – play at least 10 s of both the mix and the reference (the louder parts are best).")
    return
  end
  local mr, rr = REF.rel(0, 60), REF.rel(1, 60)
  local d = {}
  for b = 1, 31 do d[b] = (rr[b] > -95 and mr[b] > -95) and (rr[b] - mr[b]) or 0 end
  -- smooth over 3 bands, fade out the extremes (below 30 Hz / above 16 kHz the measurement is unreliable)
  local sm = {}
  for b = 1, 31 do
    local a, c = d[math.max(1, b - 1)], d[math.min(31, b + 1)]
    local v = (a + 2 * d[b] + c) / 4
    local f = REF.BANDS[b]
    if f < 30 or f > 16000 then v = v * 0.5 end
    sm[b] = math.max(-9, math.min(9, v))
  end
  local E = ST.eqs()
  local fx = REF.tone_fx(mt)
  reaper.Undo_BeginBlock()
  if not fx then
    local had = {}
    for _, e in ipairs(M.ins_list(mt) or {}) do had[reaper.TrackFX_GetFXGUID(mt, e.addr) or ""] = true end
    M.ins_add(mt, { name = E.REA, short = "Tone Match" })
    for _, e in ipairs(M.ins_list(mt) or {}) do
      if not had[reaper.TrackFX_GetFXGUID(mt, e.addr) or ""] then reaper.TrackFX_SetNamedConfigParm(mt, e.addr, "renamed_name", "Tone Match") end
    end
    fx = REF.tone_fx(mt)
    if fx then E.set_tone_k(mt, 50) end
  end
  if not fx or not E.tone(mt, fx, sm, E.tone_k(mt), 0) then
    reaper.Undo_EndBlock("Console: Tone Match to the reference", -1)
    REF.say("The Tone Match could not be set: REAPER's ReaEQ did not take the bands."); return
  end
  reaper.Undo_EndBlock("Console: Tone Match to the reference", -1)
  local mx, at = 0, 1
  for b = 1, 31 do if math.abs(sm[b]) > math.abs(mx) then mx, at = sm[b], b end end
  local f = REF.BANDS[at]
  REF.say(string.format("Tone Match set in the master inserts (amount %d %%): biggest difference %+.1f dB at %s. Open it to change it.",
    math.floor(E.tone_k(mt) + 0.5), mx, f >= 1000 and string.format("%.1f kHz", f / 1000) or string.format("%d Hz", math.floor(f + 0.5))))
end
function REF.match_menu()
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local mt = reaper.GetMasterTrack(0)
  local fx = REF.tone_fx(mt)
  local no, k = fx and "" or "#", fx and math.floor(ST.eqs().tone_k(mt) + 0.5)
  local AM = { 25, 50, 75, 100 }
  local l = "Match master (EQ, density, loudness, ceiling on the Master Channel)|Tone Match (a ReaEQ in the master inserts)|" .. no .. "Open the Tone Match|" .. no .. ">Tone Match amount"
  for i, a in ipairs(AM) do l = l .. "|" .. (i == #AM and "<" or "") .. (k == a and "!" or "") .. a .. " %" end
  local r = gfx.showmenu(l)
  if r == 1 then REF.match_master()
  elseif r == 2 then REF.match_eq()
  elseif r == 3 then if fx then L.toggle_window(mt, fx) end
  elseif r >= 4 and AM[r - 3] and fx then
    reaper.Undo_BeginBlock(); ST.eqs().tone_amount(mt, fx, AM[r - 3]); reaper.Undo_EndBlock("Console: Tone Match amount " .. AM[r - 3] .. " %", -1)
  end
end

-- ======================================================================= REFERENCIA: PROFIL, TANÁCSADÓ, PRESET-BANKOK

-- ---------------------------------------------------------------- CONSOLE LISTENER (YouTube / böngésző, meghajtó nélkül)
-- Segédprogram (ConsoleListener.app, a telepítő fordítja): a macOS process tap funkciójával CSAK a
-- böngészők (Safari, Chrome, Firefox, Edge, Arc, Brave …) hangját hallgatja, méri, és A/B-hez
-- visszajátssza (REF: szintillesztett erősítéssel, MIX: néma). Más alkalmazást (QuickTime, FaceTime,
-- Zoom, rendszerhangok) nem érint.
-- Semmit nem rögzít és nem tölt le. Kommunikáció fájlokkal: listener_ctl.txt / listener_meas.txt.
REF.LDIR = (os.getenv("HOME") or reaper.GetResourcePath()) .. "/Reaper/Console"
REF.lis = { reset = 0, gain = 0, d = {}, t = 0, wt = 0, start_t = 0 }
REF.lis_on = false
REF.lis_src = "browser"        -- "browser" (YouTube …) vagy "music" (Apple Music)
function REF.lis_label() return REF.lis_src == "music" and "Apple Music" or "the browser" end
function REF.lis_app() return dir .. "ConsoleListener.app" end
function REF.lis_write(quit)
  reaper.RecursiveCreateDirectory(REF.LDIR, 0)
  local f = io.open(REF.LDIR .. "/listener_ctl.txt.tmp", "w")
  if not f then return end
  local md = (REF.mode == "ref" and REF.lis_on and "ref") or (REF.mode == "refb" and REF.B_lis() and "refb") or "mix"
  -- MIX PRESETS > FROM A SONG borrows the second unit while reference B does not use it (1.101.407)
  local sng = not REF.B_lis() and ST.SNG and ST.SNG.own_src() or nil
  if sng and REF.mode == "mix" then md = "refb" end
  f:write(string.format("mode %s\ngain %.2f\nreset %d\nsource %s\ngainb %.2f\nresetb %d\nsourceb %s\nquit %d\n", md, REF.lis.gain,
    REF.lis.reset, REF.lis_on and REF.lis_src or "none", sng and 0 or REF.B.gain or 0, REF.B.reset or 0, REF.B_lis() and REF.B.src or sng or "none",
    (quit and not sng) and 1 or 0))
  f:close()
  os.rename(REF.LDIR .. "/listener_ctl.txt.tmp", REF.LDIR .. "/listener_ctl.txt")
  REF.lis.wt = reaper.time_precise()
end
function REF.lis_start(src)
  if src and src ~= REF.lis_src and REF.lis_on then
    -- forrásváltás futás közben: a Listener 1 s-on belül átáll, a mérés újraindul
    REF.lis_src = src
    REF.lis.reset = REF.lis.reset + 1
    REF.lis.start_t = reaper.time_precise()
    REF.lis_write(); REF.reset(0)
    REF.say("Listening to " .. REF.lis_label() .. " now.")
    return
  end
  REF.lis_src = src or REF.lis_src
  if REF.B_lis() and REF.B.src == REF.lis_src then REF.B_clear() end
  local app = REF.lis_app()
  if not reaper.file_exists(app .. "/Contents/MacOS/ConsoleListener") then
    reaper.MB("Console Listener is not built yet.\n\n"
      .. "It is compiled on your Mac by Console_Install.lua and needs Apple's Xcode Command Line Tools\n"
      .. "(free; Terminal: xcode-select --install). Install them, then run Console_Install.lua again.\n\n"
      .. "Requires macOS 14.2 or newer.", "Console – YouTube / browser reference", 0)
    return
  end
  if not REF.ensure_mix_meter() then return end
  REF.lis_on = true
  REF.profile = nil
  REF.mode = "mix"
  REF.lis.d = {}
  REF.lis.start_t = reaper.time_precise()
  REF.lis.reset = REF.lis.reset + 1
  REF.lis_write()
  REF.lis_launch()
  REF.reset(0)
  REF.KT.lis_bypass(true)
  REF.say((REF.lis_src == "music" and "Listening to Apple Music only: play the song in the Music app."
      or "Listening to the browser only: play the YouTube video.")
    .. " Its sound now comes through the Console (A/B, LEVEL MATCH); key / tempo / meter are measured too. "
    .. "First time: allow 'Console Listener' to record audio from other apps.")
end
-- a Listener indítása (ha még nem fut) – A és B közös programja
function REF.lis_launch()
  local app = REF.lis_app()
  REF.lis_write()
  if reaper.ExecProcess then reaper.ExecProcess('/usr/bin/open -g "' .. app .. '"', -2) end
  REF.lis.running = true
end
function REF.lis_ensure()
  if not reaper.file_exists(REF.lis_app() .. "/Contents/MacOS/ConsoleListener") then
    reaper.MB("Console Listener is not built yet – run Console_Install.lua (Xcode Command Line Tools needed).", "Console", 0)
    REF.B.src = nil
    return
  end
  if not REF.ensure_mix_meter() then return end
  REF.lis.start_t = reaper.time_precise()
  REF.lis.warned = false
  if REF.lis_alive_any() then REF.lis_write() else REF.lis_launch() end
end
function REF.lis_alive_any()
  local a = math.max(REF.lis.d.alive or 0, (REF.lis.dB or {}).alive or 0)
  return a > 0 and os.time() - a < 3
end
function REF.lis_stop()
  if not REF.lis_on then return end
  if REF.mode == "ref" then REF.mode = "mix" end
  REF.lis_on = false
  if REF.B_lis() then REF.lis_write() else REF.lis_write(true); REF.lis.running = false end
  reaper.SetMediaTrackInfo_Value(reaper.GetMasterTrack(0), "B_MUTE", 0)
  REF.KT.lis_bypass(false)
  REF.say("Stopped listening – " .. REF.lis_label() .. " plays normally again.")
end
function REF.lis_alive() return (REF.lis_on or REF.B_lis()) and REF.lis_alive_any() end
function REF.lis_read(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local d = {}
  for line in f:lines() do
    local k, v = line:match("^(%S+)%s+(.*)$")
    if k == "spec" or k == "speclive" or k == "specmed" or k == "ktchroma" or k == "ktacf" or k == "ktacfl" then
      local t = {}
      for x in v:gmatch("%S+") do t[#t + 1] = tonumber(x) or -100 end
      d[k] = t
    elseif k then d[k] = tonumber(v) end
  end
  f:close()
  return d.alive and d or nil
end
function REF.lis_tick()
  local now = reaper.time_precise()
  if now - REF.lis.t >= 0.1 and REF.B_lis() then
    local d = REF.lis_read(REF.LDIR .. "/listener_meas_b.txt")
    if d then REF.lis.dB = d end
    -- B hangerő-illesztése a mixhez (mint az A-nál)
    local want = REF.B.gain or 0
    if REF.match then
      local mi, rb = REF.loud(0), REF.loudB()
      if mi and rb then
        local mf = lin2db(reaper.GetMediaTrackInfo_Value(reaper.GetMasterTrack(0), "D_VOL"))
        want = math.max(-40, math.min(18, mi + mf - rb))
      end
    else want = 0 end
    local g = (REF.B.gain or 0) + (want - (REF.B.gain or 0)) * 0.25
    if math.abs(g - (REF.B.gain or 0)) > 0.05 then REF.B.gain = g; REF.lis.wt = 0 end
  end
  if not REF.lis_on then
    if now - REF.lis.wt > 1 then REF.lis_write() end
    if now - REF.lis.t >= 0.1 then REF.lis.t = now end
    REF.lis_watch(now)
    return
  end
  if now - REF.lis.t >= 0.1 then
    REF.lis.t = now
    local f = io.open(REF.LDIR .. "/listener_meas.txt", "r")
    if f then
      local d = {}
      for line in f:lines() do
        local k, v = line:match("^(%S+)%s+(.*)$")
        if k == "spec" or k == "speclive" or k == "specmed" or k == "ktchroma" or k == "ktacf" or k == "ktacfl" then
          local t = {}
          for x in v:gmatch("%S+") do t[#t + 1] = tonumber(x) or -100 end
          d[k] = t
        elseif k then d[k] = tonumber(v) end
      end
      f:close()
      if d.alive then
        REF.lis.d = d
        -- hangnem / tempó / ütem: a Listener mérése a referencia KeyTempo-helyére (gmem 6000…), így a
        -- REF.KT.analyze(0) ugyanúgy kiértékeli, mint a fájl / bemenet esetén
        if d.ktchroma and d.ktacf and d.ktacfl then
          local b = REF.KT.base(0)
          reaper.gmem_write(b, reaper.gmem_read(b) + 1)
          reaper.gmem_write(b + 1, d.ktfps or 93.75)
          reaper.gmem_write(b + 2, d.ktsecs or 0)
          for i, v in ipairs(d.ktchroma) do if i <= 12 then reaper.gmem_write(b + 9 + i, v) end end
          for i, v in ipairs(d.ktacf) do if i <= 321 then reaper.gmem_write(b + 29 + i, v) end end
          for i, v in ipairs(d.ktacfl) do if i <= 321 then reaper.gmem_write(b + 399 + i, v) end end
        end
      end
    end
  end
  -- hangerő-illesztés: a Listener erősítése
  local want = 0
  if REF.match then
    local mi, ri = REF.loud(0), REF.loud(1)
    if mi and ri then
      local mf = lin2db(reaper.GetMediaTrackInfo_Value(reaper.GetMasterTrack(0), "D_VOL"))
      want = math.max(-40, math.min(18, mi + mf - ri))
    else want = REF.lis.gain end
  end
  local g = REF.lis.gain + (want - REF.lis.gain) * 0.25
  if math.abs(g - REF.lis.gain) > 0.05 or now - REF.lis.wt > 1 then REF.lis.gain = g; REF.lis_write() end
  REF.lis_watch(now)
end
function REF.lis_watch(now)
  -- őrző: amíg a funkció fut, a Listenernek futnia kell (különben a forrás – YouTube / Apple Music –
  -- némítatlanul szólna a rendszerben). Ha leállt / nem indult el, 4 másodpercenként újraindítjuk.
  if now - REF.lis.start_t > 4 and not REF.lis_alive() and now - (REF.lis.relaunch_t or 0) > 4 then
    REF.lis.relaunch_t = now
    REF.lis.relaunches = (REF.lis.relaunches or 0) + 1
    REF.lis_write()
    local app = REF.lis_app()
    if reaper.ExecProcess then reaper.ExecProcess('/usr/bin/open -g "' .. app .. '"', -2) end
  end
  if REF.lis_alive() then REF.lis.relaunches = 0 end
  -- ha a Listener többszöri újraindítás után sem válaszol
  if now - REF.lis.start_t > 8 and (REF.lis.relaunches or 0) >= 3 and not REF.lis_alive() and not REF.lis.warned then
    REF.lis.warned = true
    REF.say("Console Listener is not responding – allow it in System Settings > Privacy & Security > "
      .. "Screen & System Audio Recording (System Audio Recording Only), then press LISTEN again. Log: ~/Reaper/Console/listener_log.txt")
  end
end
-- a referencia-oldal (slot 1) élő forrása: Listener vagy a REFERENCE sáv mérője
function REF.src1(off)
  if REF.lis_on then
    local d = REF.lis.d
    local map = { [1] = "M", [2] = "S", [3] = "I", [4] = "secs", [5] = "TP", [6] = "SP", [7] = "corrlive", [8] = "corr",
      [9] = "widthlive", [10] = "width", [11] = "Smax", [12] = "TPlive", [150] = "wl", [151] = "wm", [152] = "wh",
      [153] = "wlm", [154] = "wmm", [155] = "whm" }
    if map[off] then return d[map[off]] or (off == 4 and 0 or -100) end
    if off >= 20 and off <= 50 then return (d.speclive or {})[off - 19] or -100 end
    if off >= 60 and off <= 90 then return (d.spec or {})[off - 59] or -100 end
    if off >= 110 and off <= 140 then return (d.specmed or d.spec or {})[off - 109] or -100 end
    if off == 0 then return d.alive or 0 end
    return 0
  end
  return reaper.gmem_read(REF.G[1] + off)
end

-- Mentett referencia-profil: a referencia mért adatai fájl nélkül (előadó + dal). Ha ki van választva,
-- a slot 1 (referencia) helyett ezt használja minden: a panel, a tanácsadó és a MATCH MASTER.
REF.raw = REF.g
function REF.g(slot, off)
  local p = REF.profile
  if slot == 1 and p then
    if off == 3 then return p.I elseif off == 4 then return p.secs elseif off == 5 then return p.TP
    elseif off == 6 then return p.SP elseif off == 8 then return p.corr elseif off == 10 then return p.width
    elseif off == 11 then return p.Smax elseif off == 150 then return p.wl elseif off == 151 then return p.wm
    elseif off == 152 then return p.wh elseif off == 1 or off == 2 or off == 12 then return -100
    elseif off == 7 then return p.corr elseif off == 9 then return p.width
    elseif off >= 20 and off <= 50 then return p.spec[off - 19]
    elseif off >= 60 and off <= 90 then return p.spec[off - 59]
    elseif off >= 110 and off <= 140 then return p.spec[off - 109]
    elseif off == 160 then return p.pw elseif off == 161 then return p.pc elseif off == 162 then return p.kl
    elseif off == 163 then return p.ks end    -- nil in references saved before 1.101.193
    return 0
  end
  if slot == 1 then return REF.src1(off) end
  if slot == 2 then return REF.gB(off) end
  return REF.raw(slot, off)
end
-- Only what was measured is written or drawn: src_on = the side has a source at all (the meter's memory keeps the last song of a
-- removed reference, and is 0 before the first one), measured = something was heard, live = it is heard now (a saved song never is)
function REF.src_on(slot)
  if slot == 1 then return REF.has_ref() end
  if slot == 2 then return REF.B_on() end
  return true
end
function REF.measured(slot, secs)
  local t, tp = REF.g(slot, 4), REF.g(slot, 5)
  return REF.src_on(slot) and (t or 0) > (secs or 0) and (tp or -100) > -90
end
function REF.live(slot)
  local m = REF.g(slot, 1)
  return REF.measured(slot) and m ~= nil and m > -70
end
-- mentett mérés (bank-elem) egy mérő-mezője, a RefMeter gmem-kiosztása szerint
function REF.pget(p, off)
  if not p then return off == 4 and 0 or -100 end
  if off == 3 then return p.I elseif off == 4 then return p.secs elseif off == 5 then return p.TP
  elseif off == 6 then return p.SP elseif off == 8 or off == 7 then return p.corr elseif off == 10 or off == 9 then return p.width
  elseif off == 11 then return p.Smax elseif off == 150 then return p.wl elseif off == 151 then return p.wm
  elseif off == 152 then return p.wh elseif off == 1 or off == 2 or off == 12 then return -100
  elseif off >= 20 and off <= 50 then return p.spec[off - 19]
  elseif off >= 60 and off <= 90 then return p.spec[off - 59]
  elseif off >= 110 and off <= 140 then return p.spec[off - 109] end
  return 0
end
-- a Listener mérésfájljának egy mezője
function REF.dget(d, off)
  d = d or {}
  local map = { [1] = "M", [2] = "S", [3] = "I", [4] = "secs", [5] = "TP", [6] = "SP", [7] = "corrlive", [8] = "corr",
    [9] = "widthlive", [10] = "width", [11] = "Smax", [12] = "TPlive", [150] = "wl", [151] = "wm", [152] = "wh",
    [153] = "wlm", [154] = "wmm", [155] = "whm" }
  if map[off] then return d[map[off]] or (off == 4 and 0 or -100) end
  if off >= 20 and off <= 50 then return (d.speclive or {})[off - 19] or -100 end
  if off >= 60 and off <= 90 then return (d.spec or {})[off - 59] or -100 end
  if off >= 110 and off <= 140 then return (d.specmed or d.spec or {})[off - 109] or -100 end
  if off == 0 then return d.alive or 0 end
  return 0
end

-- ======================================================================= MÁSODIK REFERENCIA (REF B)
-- Két referencia egymás mellett és váltogatva (pl. YouTube és Apple Music, vagy a régi kiadás és a remaster):
-- forrás: "file" (REFERENCE B sáv), "browser" / "music" (Console Listener B egysége) vagy "bank" (mentett mérés).
-- Lejátszás csak gombra: MIX / REF (A) / REF B; a többi forrás közben néma.
REF.B = { src = nil, profile = nil, reset = 0, gain = 0 }
REF.GRN = { 0.45, 0.92, 0.50 }
-- saját, egymástól jól elkülönülő színek a hallgatott / mért forrásokhoz (a modern átfestés nem érinti őket):
-- MIX = narancs, REF A = kék, REF B = zöld
REF.CM = { 0.930, 0.560, 0.340 }
REF.CA = { 0.561, 0.690, 0.800 }
function REF.findB()
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local _, rf = reaper.GetSetMediaTrackInfo_String(t, "P_EXT:console_ref", "", false)
    if rf == "2" then return t end
  end
end
function REF.B_lis() return REF.B.src == "browser" or REF.B.src == "music" end
function REF.B_on() return REF.B.src ~= nil end
function REF.B_track() return REF.B.src == "file" or REF.B.src == "input" end
function REF.B_playable() return REF.B_track() and REF.findB() ~= nil or REF.B_lis() end
function REF.gB(off)
  local B = REF.B
  if B.src == "bank" then return REF.pget(B.profile, off) end
  if REF.B_lis() then return REF.dget(REF.lis.dB, off) end
  if B.src == "file" or B.src == "input" then return reaper.gmem_read(REF.G[2] + off) end
  return off == 4 and 0 or -100
end
function REF.B_name()
  local B = REF.B
  if B.src == "bank" and B.profile then return B.profile.artist .. " – " .. B.profile.title .. " [" .. REF.src_name(B.profile.src) .. "]" end
  if B.src == "file" then return (REF.file_name(REF.findB()) or "file") end
  if B.src == "input" then local tb = REF.findB(); return tb and select(2, reaper.GetTrackName(tb)) or "live input" end
  if B.src == "browser" then return "YouTube (live)" .. (REF.np_name("browser") and (": " .. REF.np_name("browser")) or "") end
  if B.src == "music" then return "Apple Music (live)" .. (REF.np_name("music") and (": " .. REF.np_name("music")) or "") end
  if B.src == "file" then
    local a, t = REF.tags_of_track(REF.findB())
    if t and t ~= "" then return (a ~= "" and (a .. " – ") or "") .. t end
  end
  return nil
end
function REF.B_clear()
  if REF.mode == "refb" then REF.set_mode("mix") end
  local was_lis = REF.B_lis()
  REF.B.src, REF.B.profile = nil, nil
  local tb = REF.findB()
  if tb then
    local si = REF.hw_send(tb)
    if si and si >= 0 then reaper.SetTrackSendInfo_Value(tb, 1, si, "B_MUTE", 1) end
    reaper.SetMediaTrackInfo_Value(tb, "I_RECMON", 0)
    reaper.SetMediaTrackInfo_Value(tb, "I_RECARM", 0)
  end
  if was_lis then
    if REF.lis_on then REF.lis_write() else REF.lis_write(true); REF.lis.running = false end
  end
end
function REF.B_reset()
  REF.B.reset = REF.B.reset + 1
  reaper.gmem_write(REF.G[2] + 100, reaper.gmem_read(REF.G[2] + 100) + 1)
  reaper.gmem_write(REF.G[2] + 4, 0)
  if REF.B_lis() then REF.lis_write() end
end
function REF.ensureB()
  local tr = REF.findB()
  if not tr then
    local n = reaper.CountTracks(0)
    reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(n, false)
    tr = reaper.GetTrack(0, n)
    reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:console_ref", "2", true)
    reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
  end
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)
  reaper.SetTrackColor(tr, reaper.ColorToNative(90, 200, 110))
  local si = REF.hw_send(tr)
  if si and si >= 0 then reaper.SetTrackSendInfo_Value(tr, 1, si, "B_MUTE", 1) end
  REF.add_meter(tr, "Reference Meter (Ref B)", 2)
  for i = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do reaper.DeleteTrackMediaItem(tr, reaper.GetTrackMediaItem(tr, i)) end
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 0)
  return tr
end
function REF.B_loadfile()
  local ok, fn = reaper.GetUserFileNameForRead("", "Console – load reference B (e.g. the other version / remaster)", "")
  if not ok or not fn or fn == "" then return end
  if not REF.ensure_mix_meter() then return end
  REF.B_clear()
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = REF.ensureB()
  local src = reaper.PCM_Source_CreateFromFile(fn)
  local it = reaper.AddMediaItemToTrack(tr)
  local tk = reaper.AddTakeToMediaItem(it)
  reaper.SetMediaItemTake_Source(tk, src)
  reaper.SetMediaItemInfo_Value(it, "D_POSITION", 0)
  reaper.SetMediaItemInfo_Value(it, "D_LENGTH", reaper.GetMediaSourceLength(src))
  local short = fn:match("([^/\\]+)$") or fn
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "REFERENCE B – " .. short:gsub("%.[%w]+$", ""), true)
  reaper.UpdateItemInProject(it)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: load reference B", -1)
  reaper.UpdateArrange()
  REF.B.src = "file"
  REF.B_reset()
  REF.say("Reference B loaded. Play: A/B switches MIX → REF → REF B; both references are measured side by side.")
end
function REF.B_input()
  local n = reaper.GetNumAudioInputs()
  if n < 2 then reaper.MB("The current audio device has no stereo input.", "Console – reference B", 0); return end
  local items, idx = {}, {}
  for i = 0, n - 2, 2 do
    local a = reaper.GetInputChannelName(i) or ("In " .. (i + 1))
    local b = reaper.GetInputChannelName(i + 1) or ("In " .. (i + 2))
    items[#items + 1] = string.format("In %d/%d:  %s / %s", i + 1, i + 2, a, b):gsub("[|!#<>]", "")
    idx[#idx + 1] = i
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local i = idx[gfx.showmenu(table.concat(items, "|"))]
  if not i then return end
  if not REF.ensure_mix_meter() then return end
  REF.B_clear()
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = REF.ensureB()
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", i | 1024)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 2)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", string.format("REFERENCE B – live input %d/%d", i + 1, i + 2), true)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: reference B from live input", -1)
  REF.B.src = "input"
  REF.B_reset()
  REF.say("Reference B: live input " .. (i + 1) .. "/" .. (i + 2) .. " – silent until you press REF B.")
end
function REF.B_listen(src)
  if REF.lis_on and REF.lis_src == src then
    reaper.MB((src == "music" and "Apple Music" or "YouTube") .. " is already reference A. Choose the other streaming source, a file or a saved measurement for B.", "Console – reference B", 0)
    return
  end
  REF.B_clear()
  REF.B.src = src
  REF.B_reset()
  REF.lis_ensure()
  REF.say("Reference B: " .. (src == "music" and "Apple Music – play the song in the Music app." or "the browser – play the YouTube video.")
    .. " It stays silent until you press REF B.")
end
function REF.B_bank()
  local bank = REF.bank_load("reference_bank.lua")
  if #bank == 0 then reaper.MB("The reference bank is empty.", "Console", 0) return end
  local items = {}
  for i, p in ipairs(bank) do
    items[i] = string.format("%s – %s  [%s]   (%.1f LUFS)", p.artist, p.title, REF.src_name(p.src), p.I or 0):gsub("[|!#<>&]", "")
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r > 0 then REF.B_clear(); REF.B.src = "bank"; REF.B.profile = bank[r]; REF.say("Reference B: " .. REF.B_name() .. " (saved measurement – no audio).") end
end
function REF.has_ref() return REF.profile ~= nil or REF.lis_on or REF.find() ~= nil end

-- ---------------------------------------------------------------- fájlok (~/Reaper/Console)
REF.DIR = (os.getenv("HOME") or reaper.GetResourcePath()) .. "/Reaper/Console"
function REF.ser(v, ind)
  ind = ind or ""
  if type(v) == "number" then return string.format("%.6g", v)
  elseif type(v) == "string" then return string.format("%q", v)
  elseif type(v) == "boolean" then return tostring(v)
  elseif type(v) == "table" then
    local out, n = { "{" }, #v
    for i = 1, n do out[#out + 1] = ind .. "  " .. REF.ser(v[i], ind .. "  ") .. "," end
    for k, x in pairs(v) do
      if not (type(k) == "number" and k >= 1 and k <= n and math.floor(k) == k) then
        out[#out + 1] = ind .. "  [" .. REF.ser(k) .. "] = " .. REF.ser(x, ind .. "  ") .. ","
      end
    end
    out[#out + 1] = ind .. "}"
    return table.concat(out, "\n")
  end
  return "nil"
end
function REF.bank_load(name)
  local f = io.open(REF.DIR .. "/" .. name, "r")
  if not f then return {} end
  local src = f:read("a"); f:close()
  local fn = load(src, name, "t", {})
  local ok, t = pcall(fn or function() return {} end)
  t = (ok and type(t) == "table") and t or {}
  if name == "reference_bank.lua" then
    for _, p in ipairs(t) do if type(p) == "table" and not p.src then p.src = (p.file and p.file ~= "") and "file" or "unknown" end end
  end
  return t
end
function REF.bank_save(name, t)
  reaper.RecursiveCreateDirectory(REF.DIR, 0)
  local f = io.open(REF.DIR .. "/" .. name, "w")
  if not f then reaper.MB("Could not write " .. REF.DIR .. "/" .. name, "Console", 0); return false end
  f:write("-- Console preset bank (generated)\nreturn " .. REF.ser(t) .. "\n"); f:close()
  return true
end

-- ---------------------------------------------------------------- referencia preset-bank
-- SAVE REFERENCE…: saves whichever reference is live – asks only when both REF A and REF B are live
function REF.save_any()
  local a_live = REF.find() or REF.lis_on
  local b_live = REF.B_track() or REF.B_lis()
  if a_live and b_live then
    local r = reaper.MB("Both references are live.\n\nYes = save REF A\nNo = save REF B", "Console – reference bank", 3)
    if r == 6 then REF.save_profile() elseif r == 7 then REF.save_profile(true) end
  elseif b_live then REF.save_profile(true)
  else REF.save_profile() end
end
-- PRIVATE: nothing about a reference is written to disk – it is measured while it plays and forgotten
function REF.private() return reaper.GetExtState("Console", "ref_private") == "1" end
function REF.save_profile(isB)
  if REF.private() and isB ~= "mix" then
    reaper.MB("PRIVATE is on: references are only measured while they play – nothing is saved.\n\nSwitch it off in REF BANK ▾ to save this reference's numbers (never its audio).", "Console – reference bank", 0)
    return
  end
  local get = isB and REF.gB or REF.src1
  if isB == "mix" then
    get = function(off) return REF.raw(0, off) end
    if not REF.ensure_mix_meter() then return end
  elseif isB then
    if not (REF.B_track() or REF.B_lis()) then reaper.MB("Reference B is not a live source.", "Console", 0) return end
  elseif not (REF.find() or REF.lis_on) then
    reaper.MB("There is no live reference to measure.\n\nLOAD a song, choose INPUT…, YOUTUBE or APPLE MUSIC, play the song, "
      .. "then save it here.", "Console – reference bank", 0)
    return
  end
  if get(4) < 10 then
    reaper.MB("Play at least 10 seconds of the reference first (the whole song is best) – the bank stores the song average.",
      "Console – reference bank", 0)
    return
  end
  local fn = (isB == "mix") and "" or isB and (REF.B.src == "file" and REF.file_name(REF.findB()) or "") or ((not REF.lis_on and REF.file_name(REF.find())) or "")
  local guess_a, guess_t = fn:gsub("%.[%w]+$", ""):match("^(.-)%s*%-%s*(.+)$")
  -- jobb tipp: a fájl címkéi, illetve az éppen szóló stream (Apple Music / YouTube) neve
  if isB ~= "mix" then
    local lsrc = isB and (REF.B_lis() and REF.B.src) or (not isB and REF.lis_on and REF.lis_src)
    if lsrc and REF.np[lsrc] then
      guess_a, guess_t = REF.np[lsrc].artist, REF.np[lsrc].title
    else
      local ta, tt = REF.tags_of_track(isB and REF.findB() or REF.find())
      if tt and tt ~= "" then guess_a, guess_t = ta, tt end
    end
    if guess_a then guess_a = guess_a:gsub(",", " ") end
    if guess_t then guess_t = guess_t:gsub(",", " ") end
  end
  if isB == "mix" then
    local _, pn = reaper.EnumProjects(-1, "")
    guess_a, guess_t = "My mix", ((pn or ""):match("([^/\\]+)%.[Rr][Pp][Pp]$") or "Mix") .. " " .. os.date("%m-%d %H:%M")
  end
  local ok, csv = reaper.GetUserInputs("Console – save reference measurement", 3,
    "Artist:,Song title:,Collection (optional):,extrawidth=160", (guess_a or "") .. "," .. (guess_t or fn:gsub("%.[%w]+$", ""))
    .. "," .. (REF.last_coll or ""))
  if not ok then return end
  local artist, title, coll = csv:match("^(.-),(.-),(.*)$")
  if not artist then artist, title, coll = csv:match("^(.-),(.*)$"), "", "" end
  artist = (artist or ""):gsub("^%s+", ""):gsub("%s+$", "")
  title = (title or ""):gsub("^%s+", ""):gsub("%s+$", "")
  coll = (coll or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if artist == "" then artist = "Unknown" end
  REF.last_coll = coll
  local p = { artist = artist, title = title ~= "" and title or "Untitled", date = os.date("%Y-%m-%d"), file = fn,
    coll = coll ~= "" and coll or nil, src = (isB == "mix") and "mix" or isB and REF.B.src or (REF.lis_on and REF.lis_src or (fn ~= "" and "file" or "input")),
    I = get(3), TP = get(5), SP = get(6), Smax = get(11), corr = get(8),
    width = get(10), wl = get(150), wm = get(151), wh = get(152), secs = get(4), spec = {},
    pw = get(160), pc = get(161), kl = get(162), ks = get(163) }   -- measured numbers only, never audio
  for b = 1, 31 do p.spec[b] = get(59 + b) end
  local sp = (not isB) and REF.section_profile(1) or (isB == "mix" and REF.section_profile(0)) or nil
  if not isB then
    local r = REF.KT.analyze(0)
    if r and r.secs and r.secs >= 8 then p.key = r.key and r.key.name or nil; p.bpm = r.bpm; p.meter = r.meter end
  end
  if sp then p.sec = { spec = sp.spec, wl = sp.wl, wm = sp.wm, wh = sp.wh, plr = sp.plr, S = sp.S, n = sp.n, at = sp.at } end
  local bank = REF.bank_load("reference_bank.lua")
  -- ugyanilyen előadó + cím: felülírás vagy új példány (a bank mérete nincs korlátozva)
  for i = #bank, 1, -1 do
    if bank[i].artist == p.artist and bank[i].title == p.title and (bank[i].src or "file") == (p.src or "file") then
      local r = reaper.MB("'" .. p.artist .. " – " .. p.title .. "' (" .. REF.src_name(p.src) .. ") is already in the reference bank.\n\n"
        .. "Yes = replace it\nNo = keep both (the new one is saved as a new entry)", "Console – reference bank", 3)
      if r == 2 then return end
      if r == 6 then table.remove(bank, i)
      else
        local n = 2
        local function taken(t) for _, q in ipairs(bank) do if q.artist == p.artist and q.title == t and q.src == p.src then return true end end end
        while taken(p.title .. " (" .. n .. ")") do n = n + 1 end
        p.title = p.title .. " (" .. n .. ")"
      end
      break
    end
  end
  bank[#bank + 1] = p
  table.sort(bank, function(a, b) return ((a.coll or "") .. "\1" .. a.artist .. a.title):lower() < ((b.coll or "") .. "\1" .. b.artist .. b.title):lower() end)
  if REF.bank_save("reference_bank.lua", bank) then
    REF.say("Saved to the reference bank" .. (p.coll and (" (" .. p.coll .. ")") or "") .. ": " .. p.artist .. " – " .. p.title
      .. " [" .. REF.src_name(p.src) .. "]"
      .. "   ·   " .. #bank .. " reference(s) in the bank.")
  end
end
function REF.profile_menu()
  local bank = REF.bank_load("reference_bank.lua")
  local function clean(t) return (tostring(t or ""):gsub("[|!#<>&]", "")) end
  local items, acts = {}, {}
  local function item(label, fn, last) items[#items + 1] = (last and "<" or "") .. label; acts[#acts + 1] = fn end
  local live = REF.lis_on and ("Live: " .. (REF.lis_src == "music" and "Apple Music" or "browser / YouTube") .. " (Console Listener)")
    or ("Live reference track" .. (REF.find() and "" or " (none loaded)"))
  item((REF.profile == nil and "!" or "") .. live, function() REF.profile = nil; REF.say("Using the live reference.") end)
  item((REF.private() and "!" or "") .. "PRIVATE – measure only, never save a reference", function()
    reaper.SetExtState("Console", "ref_private", REF.private() and "" or "1", true)
    REF.say(REF.private() and "PRIVATE on: references are measured while they play, nothing is saved." or "PRIVATE off: SAVE stores a reference's numbers (never its audio).")
  end)
  item((REF.private() and "#" or "") .. "Save the live reference (REF A) to the bank…", REF.save_profile)
  if REF.B_track() or REF.B_lis() then item((REF.private() and "#" or "") .. "Save the live REF B to the bank…", function() REF.save_profile(true) end) end
  item("Save my mix measurement to the bank (to compare with references)…", function() REF.save_profile("mix") end)
  items[#items + 1] = ""
  local function entry(p, last)
    local cur = REF.profile == p or (REF.profile and REF.profile.artist == p.artist and REF.profile.title == p.title and REF.profile.src == p.src)
    item((cur and "!" or "") .. string.format("%s – %s  [%s]   (%.1f LUFS, %.1f dBTP)", clean(p.artist), clean(p.title), REF.src_name(p.src), p.I or 0, p.TP or 0),
      function() REF.profile = p; REF.say("Reference: " .. p.artist .. " – " .. p.title .. " (saved measurement)") end, last)
  end
  -- gyűjtemények almenüként, a gyűjtemény nélküliek közvetlenül
  local colls, order, loose = {}, {}, {}
  for _, p in ipairs(bank) do
    if p.coll and p.coll ~= "" then
      if not colls[p.coll] then colls[p.coll] = {}; order[#order + 1] = p.coll end
      table.insert(colls[p.coll], p)
    else loose[#loose + 1] = p end
  end
  table.sort(order, function(a, b) return a:lower() < b:lower() end)
  for _, c in ipairs(order) do
    items[#items + 1] = ">★ " .. clean(c) .. "  (" .. #colls[c] .. ")"
    for k, p in ipairs(colls[c]) do entry(p, k == #colls[c]) end
  end
  for _, p in ipairs(loose) do entry(p) end
  if #bank == 0 then item("(the bank is empty – play a reference, then save it)", function() end) end
  if #bank > 0 then
    items[#items + 1] = ""
    items[#items + 1] = ">Move to a collection"
    for i, p in ipairs(bank) do
      item(clean(p.artist) .. " – " .. clean(p.title) .. (p.coll and ("   [" .. clean(p.coll) .. "]") or ""), function()
        local ok, c = reaper.GetUserInputs("Console – reference collection", 1, "Collection (empty = none):,extrawidth=120", p.coll or "")
        if not ok then return end
        c = c:gsub("^%s+", ""):gsub("%s+$", "")
        p.coll = c ~= "" and c or nil
        REF.bank_save("reference_bank.lua", bank)
      end, i == #bank)
    end
    items[#items + 1] = ">Set the source (File / YouTube / Apple Music / Input)"
    for i, p in ipairs(bank) do
      item(clean(p.artist) .. " – " .. clean(p.title) .. "   [" .. REF.src_name(p.src) .. "]", function()
        local ids = { "file", "browser", "music", "input", "mix" }
        local its = {}
        for k, id in ipairs(ids) do its[k] = (p.src == id and "!" or "") .. REF.src_name(id) end
        gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
        local r = gfx.showmenu(table.concat(its, "|"))
        if r > 0 then p.src = ids[r]; REF.bank_save("reference_bank.lua", bank) end
      end, i == #bank)
    end
    items[#items + 1] = ">Delete from the bank"
    for i, p in ipairs(bank) do
      item(clean(p.artist) .. " – " .. clean(p.title) .. "   [" .. REF.src_name(p.src) .. "]", function()
        if reaper.MB("Delete '" .. p.artist .. " – " .. p.title .. "' from the reference bank?", "Console", 1) == 1 then
          table.remove(bank, i); REF.bank_save("reference_bank.lua", bank)
          if REF.profile and REF.profile.artist == p.artist and REF.profile.title == p.title then REF.profile = nil end
        end
      end, i == #bank)
    end
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r > 0 and acts[r] then acts[r]() end
end

-- ---------------------------------------------------------------- mix preset-bank (arányok / teljes hangzás)
function REF.fx_params(tr, fx)
  local t = {}
  for i = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, pn = reaper.TrackFX_GetParamName(tr, fx, i, "")
    pn = pn or ""
    local l = pn:lower()
    if not (l:find("internal", 1, true) or l:find("edit request", 1, true) or l:find("version", 1, true)
            or pn == "Bypass" or pn == "Wet" or pn == "Delta") then
      t[#t + 1] = { i, (reaper.TrackFX_GetParam(tr, fx, i)) }
    end
  end
  return t
end
function REF.set_params(tr, fx, t)
  if not t or fx < 0 then return end
  local n = reaper.TrackFX_GetNumParams(tr, fx)
  for _, p in ipairs(t) do if p[1] < n then reaper.TrackFX_SetParam(tr, fx, p[1], p[2]) end end
end
function REF.save_mix()
  local _, pn = reaper.EnumProjects(-1, "")
  local proj = ((pn or ""):match("([^/\\]+)%.[Rr][Pp][Pp]$") or "Mix"):gsub(",", " ")
  local ok, csv = reaper.GetUserInputs("Console – save mix preset", 2,
    "Name:,What to store (1 = balance only, 2 = full sound):,extrawidth=160", proj .. " " .. os.date("%m-%d %H:%M") .. ",2")
  if not ok then return end
  local name, kind = csv:match("^(.-),%s*(%d)")
  if not name or name == "" then return end
  do
    local b0 = REF.bank_load("mix_bank.lua")
    for _, x in ipairs(b0) do
      if x.name == name then
        local r = reaper.MB("A mix preset named '" .. name .. "' already exists.\n\nYes = replace it\nNo = keep both (the new one gets a number)",
          "Console – mix bank", 3)
        if r == 2 then return end
        if r == 7 then
          local n = 2
          local function taken(t) for _, q in ipairs(b0) do if q.name == t then return true end end end
          while taken(name .. " (" .. n .. ")") do n = n + 1 end
          name = name .. " (" .. n .. ")"
        end
        break
      end
    end
  end
  local full = kind ~= "1"
  local snap = { name = name, full = full, date = os.date("%Y-%m-%d %H:%M"), tracks = {}, aux = {} }
  if REF.profile then snap.ref = REF.profile.artist .. " – " .. REF.profile.title
  elseif REF.find() then snap.ref = REF.file_name(REF.find()) end
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local c = L.find_ctrl(tr)
    if c >= 0 then
      local _, nm = reaper.GetTrackName(tr)
      local e = { name = nm, inst = ART.track_inst(tr) or "", folder = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5,
        vol = reaper.GetMediaTrackInfo_Value(tr, "D_VOL"), pan = reaper.GetMediaTrackInfo_Value(tr, "D_PAN"), sends = {} }
      for k = 30, 35 do e.sends[#e.sends + 1] = P(tr, c, k) end
      if full then
        e.strip = REF.fx_params(tr, c)
        local gc = G.find_ctrl(tr)
        if gc >= 0 then e.bus = REF.fx_params(tr, gc) end
      end
      snap.tracks[#snap.tracks + 1] = e
    end
  end
  for k = 1, A.N do
    local bt = A.bus(k, false)
    if bt then
      local a = { k = k, vol = reaper.GetMediaTrackInfo_Value(bt, "D_VOL") }
      local gc = G.find_ctrl(bt)
      if full and gc >= 0 then a.bus = REF.fx_params(bt, gc) end
      snap.aux[#snap.aux + 1] = a
    end
  end
  local mt = reaper.GetMasterTrack(0)
  snap.master_vol = reaper.GetMediaTrackInfo_Value(mt, "D_VOL")
  if full then local mc = M.find_ctrl(mt); if mc >= 0 then snap.master = REF.fx_params(mt, mc) end end
  local bank = REF.bank_load("mix_bank.lua")
  for i = #bank, 1, -1 do if bank[i].name == name then table.remove(bank, i) end end
  bank[#bank + 1] = snap
  if REF.bank_save("mix_bank.lua", bank) then
    REF.say(string.format("Mix preset saved: %s (%s, %d tracks)", name, full and "full sound" or "balance", #snap.tracks))
  end
end
function REF.recall_mix(snap)
  local used, n = {}, 0
  local tracks = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if L.find_ctrl(tr) >= 0 then tracks[#tracks + 1] = tr end
  end
  local function match(e)
    for _, tr in ipairs(tracks) do
      local _, nm = reaper.GetTrackName(tr)
      if not used[tr] and nm == e.name then return tr end
    end
    if e.inst ~= "" then
      for _, tr in ipairs(tracks) do
        local f = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5
        if not used[tr] and f == (e.folder or false) and ART.track_inst(tr) == e.inst then return tr end
      end
    end
  end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  for _, e in ipairs(snap.tracks) do
    local tr = match(e)
    if tr then
      used[tr] = true; n = n + 1
      local c = L.find_ctrl(tr)
      if snap.full and e.strip then REF.set_params(tr, c, e.strip) end
      reaper.SetMediaTrackInfo_Value(tr, "D_VOL", e.vol)
      reaper.SetMediaTrackInfo_Value(tr, "D_PAN", e.pan)
      for k = 1, 6 do if e.sends[k] then SETP(tr, c, 29 + k, e.sends[k]) end end
      if snap.full and e.bus then REF.set_params(tr, G.find_ctrl(tr), e.bus) end
    end
  end
  for _, a in ipairs(snap.aux or {}) do
    local bt = A.bus(a.k, false)
    if bt then
      reaper.SetMediaTrackInfo_Value(bt, "D_VOL", a.vol)
      if snap.full and a.bus then REF.set_params(bt, G.find_ctrl(bt), a.bus) end
    end
  end
  local mt = reaper.GetMasterTrack(0)
  if snap.master_vol then reaper.SetMediaTrackInfo_Value(mt, "D_VOL", snap.master_vol) end
  if snap.full and snap.master then REF.set_params(mt, M.find_ctrl(mt), snap.master) end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: recall mix preset – " .. snap.name, -1)
  REF.say(string.format("Mix preset '%s' recalled on %d of %d tracks (matched by name, then by instrument).", snap.name, n, #snap.tracks))
end
function REF.mix_menu()
  local bank = REF.bank_load("mix_bank.lua")
  local items = { "Save current mix…" }
  for _, s2 in ipairs(bank) do
    items[#items + 1] = string.format("%s   [%s, %s%s]", s2.name:gsub("[|!#<>]", ""), s2.full and "full sound" or "balance",
      s2.date or "", s2.ref and (" · ref: " .. s2.ref:gsub("[|!#<>]", "")) or "")
  end
  if #bank > 0 then
    items[#items + 1] = ">Delete from the bank"
    for i, s2 in ipairs(bank) do items[#items + 1] = (i == #bank and "<" or "") .. s2.name:gsub("[|!#<>]", "") end
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r == 1 then REF.save_mix()
  elseif r >= 2 and r <= #bank + 1 then
    local s2 = bank[r - 1]
    if reaper.MB("Recall the mix preset '" .. s2.name .. "' (" .. (s2.full and "full sound: strips, buses, master, faders, pans, sends"
      or "balance: faders, pans, sends") .. ")?\n\nTracks are matched by name, then by instrument. One undo step.", "Console – mix bank", 1) == 1 then
      REF.recall_mix(s2)
      -- a mixhez mentett referencia (ha a bankban van): kiválasztva, a mérései a REF panelen
      if s2.ref then
        for _, p in ipairs(REF.bank_load("reference_bank.lua")) do
          if (p.artist .. " – " .. p.title) == s2.ref then
            REF.profile = p; REF.open = true; REF.tab = "meters"; sheet.open = false; REF.KT.open = false
            REF.say("Mix preset recalled; its reference: " .. s2.ref .. " (saved measurement).")
            break
          end
        end
      end
    end
  elseif r > #bank + 1 then
    local i = r - #bank - 1
    if bank[i] and reaper.MB("Delete the mix preset '" .. bank[i].name .. "'?", "Console", 1) == 1 then
      table.remove(bank, i); REF.bank_save("mix_bank.lua", bank)
    end
  end
end

-- ---------------------------------------------------------------- TANÁCSADÓ (valós idejű)
-- A referencia dal-átlagát hasonlítja a mix utolsó ~8 másodpercéhez (középtávú mérés), így minden
-- állításod után néhány másodpercen belül látszik, közelebb kerültél-e. Állapot: OK / CLOSE / CHANGE.
REF.REGIONS = {
  { id = "sub",  name = "SUB 20–50 Hz",       lo = 20,   hi = 50 },
  { id = "low",  name = "LOW 63–160 Hz",      lo = 63,   hi = 160 },
  { id = "lmid", name = "LOW-MID 200–500 Hz", lo = 200,  hi = 500 },
  { id = "mid",  name = "MID 630 Hz–1.6 kHz", lo = 630,  hi = 1600 },
  { id = "pres", name = "PRESENCE 2–5 kHz",   lo = 2000, hi = 5000 },
  { id = "air",  name = "AIR 8–16 kHz",       lo = 8000, hi = 16000 },
}
REF.plr_s = nil
function REF.inst_tracks(inst)
  local t = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if L.find_ctrl(tr) >= 0 and ART.track_inst(tr) == inst then t[#t + 1] = tr end
  end
  -- folder elöl (ha van): annak a faderét érdemes mozgatni
  table.sort(t, function(a, b)
    local fa = reaper.GetMediaTrackInfo_Value(a, "I_FOLDERDEPTH") > 0.5
    local fb = reaper.GetMediaTrackInfo_Value(b, "I_FOLDERDEPTH") > 0.5
    if fa ~= fb then return fa end
    return reaper.GetMediaTrackInfo_Value(a, "IP_TRACKNUMBER") < reaper.GetMediaTrackInfo_Value(b, "IP_TRACKNUMBER")
  end)
  return t
end
function REF.names(list, max)
  local o = {}
  for i = 1, math.min(#list, max or 3) do local _, nm = reaper.GetTrackName(list[i]); o[#o + 1] = nm end
  if #list > (max or 3) then o[#o + 1] = "…" end
  return #o > 0 and table.concat(o, ", ") or nil
end
function REF.fader_hint(list, delta)
  local tr = list[1]
  if not tr then return "" end
  local _, nm = reaper.GetTrackName(tr)
  local cur = lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL"))
  if cur < -100 then return "" end
  return string.format("  [%s fader %.1f → %.1f dB]", nm, cur, cur + delta)
end
function REF.send_hint(list, k, delta)
  local tr = list[1]
  if not tr then return "" end
  local c = L.find_ctrl(tr)
  local cur = P(tr, c, 29 + k)
  local _, nm = reaper.GetTrackName(tr)
  if cur <= -59 then return string.format("  [%s %s send is OFF → try %d dB]", nm, k == 5 and "reverb" or "delay", delta > 0 and -18 or -60) end
  return string.format("  [%s %s send %.1f → %.1f dB]", nm, k == 5 and "reverb" or "delay", cur, math.max(-60, math.min(6, cur + delta)))
end

-- ---------------------------------------------------------------- SZAKASZ-PROFIL (stabil összehasonlítás)
-- Lejátszás közben 2 másodpercenként pillanatkép mindkét oldalról (short-term hangosság, ~8 s-os
-- spektrum és sávonkénti szélesség, PLR). A profil a dal 4 jellegzetes részletének átlaga:
-- a LEGHANGOSABB, a LEGHALKABB, a LEGLEVEGŐSEBB (legtöbb 8–16 kHz) és a LEGSŰRŰBB (legkisebb PLR).
-- A tanácsadó a két profilt veti össze, így nem változik attól, hogy a dal épp melyik részénél jársz.
REF.snaps = { [0] = {}, [1] = {} }
REF.snap_t = 0
REF.cmp = reaper.GetExtState("Console", "ref_cmp") == "live" and "live" or "sections"
function REF.snap_take(slot)
  local S = REF.g(slot, 2)
  if S < -45 then return end
  local sp = REF.rel(slot, 110)
  local air, n = 0, 0
  for b = 1, 31 do if REF.BANDS[b] >= 8000 and REF.BANDS[b] <= 16000 then air = air + sp[b]; n = n + 1 end end
  local pos = slot == 0 and reaper.GetPlayPosition() or (REF.lis_on and (reaper.time_precise() - REF.lis.start_t) or reaper.GetPlayPosition())
  local t = { S = S, spec = sp, air = n > 0 and air / n or 0, plr = REF.g(slot, 12) - S,
    wl = REF.g(slot, 153), wm = REF.g(slot, 154), wh = REF.g(slot, 155), pos = pos }
  local L2 = REF.snaps[slot]
  L2[#L2 + 1] = t
  if #L2 > 900 then table.remove(L2, 1) end
end
function REF.snap_tick()
  local now = reaper.time_precise()
  if now - REF.snap_t < 2 then return end
  REF.snap_t = now
  local playing = (reaper.GetPlayState() & 1) == 1
  -- a medium-term (8 s) érték az indulás után még nem jellemző: az első 6 s-ot kihagyjuk
  if playing then
    REF.play_t0 = REF.play_t0 or now
    if now - REF.play_t0 >= 6 then
      REF.snap_take(0)
      if REF.find() and not REF.lis_on and not REF.profile then REF.snap_take(1) end
    end
  else REF.play_t0 = nil end
  if REF.lis_on and not REF.profile and REF.lis_alive() and not REF.lis.d.waiting then
    REF.lis_t0 = REF.lis_t0 or now
    if now - REF.lis_t0 >= 6 then REF.snap_take(1) end
  else REF.lis_t0 = nil end
end
function REF.section_profile(slot)
  if slot == 1 and REF.profile then return REF.profile.sec end
  local L2 = REF.snaps[slot]
  if #L2 < 8 then return nil end
  local maxS = -100
  for _, t in ipairs(L2) do maxS = math.max(maxS, t.S) end
  local loud, quiet, airy, dense
  for _, t in ipairs(L2) do
    if not loud or t.S > loud.S then loud = t end
    if t.S > maxS - 18 and (not quiet or t.S < quiet.S) then quiet = t end
    if t.S > maxS - 12 and (not airy or t.air > airy.air) then airy = t end
    if t.S > maxS - 12 and (not dense or t.plr < dense.plr) then dense = t end
  end
  local picks = { loud, quiet, airy, dense }
  local p = { spec = {}, wl = 0, wm = 0, wh = 0, plr = 0, S = 0, n = #L2,
    at = { loud = loud.pos, quiet = quiet.pos, airy = airy.pos, dense = dense.pos } }
  for b = 1, 31 do
    local v = 0
    for _, t in ipairs(picks) do v = v + t.spec[b] end
    p.spec[b] = v / 4
  end
  for _, k in ipairs({ "wl", "wm", "wh", "plr", "S" }) do
    local v = 0
    for _, t in ipairs(picks) do v = v + t[k] end
    p[k] = v / 4
  end
  return p
end
-- a tanácsadó bemenete: szakasz-profilok (alap) vagy élő (utolsó ~8 s vs. dal-átlag)
function REF.compare_data()
  if REF.cmp == "sections" then
    local mp, rp = REF.section_profile(0), REF.section_profile(1)
    if not rp then
      if REF.profile then rp = nil
      else return nil, string.format("SECTIONS: play the reference (whole song, or at least its loudest and quietest parts). Analysed: %d s.",
        #REF.snaps[1] * 2) end
    end
    if not rp and REF.profile then
      -- régi mentett profil, szakasz-adat nélkül: a dal-átlag
      local P2 = REF.profile
      rp = { spec = REF.rel(1, 60), wl = P2.wl or 0, wm = P2.wm or 0, wh = P2.wh or 0, plr = (P2.TP or 0) - (P2.Smax or P2.I or 0) }
    end
    if not mp then
      return nil, string.format("SECTIONS: play your mix (whole song, or at least its loudest and quietest parts). Analysed: %d s%s.",
        #REF.snaps[0] * 2, REF.applied_wait and " – changes were applied, the mix is measured again" or "")
    end
    REF.applied_wait = nil
    return REF.add_pp({ mm = mp.spec, rr = rp.spec, wl = mp.wl, wm = mp.wm, wh = mp.wh, rl = rp.wl, rm = rp.wm, rh = rp.wh,
      plr_m = mp.plr, plr_r = rp.plr, mp = mp, rp = rp })
  end
  local mS = REF.g(0, 2)
  if mS < -50 then return nil, "LIVE: play your mix – the advice follows the last ~8 seconds of the mix." end
  local plr_now = REF.g(0, 12) - mS
  REF.plr_s = REF.plr_s and (REF.plr_s * 0.97 + plr_now * 0.03) or plr_now
  return REF.add_pp({ mm = REF.rel(0, 110), rr = REF.rel(1, 60), wl = REF.g(0, 153), wm = REF.g(0, 154), wh = REF.g(0, 155),
    rl = REF.g(1, 150), rm = REF.g(1, 151), rh = REF.g(1, 152), plr_m = REF.plr_s, plr_r = REF.g(1, 5) - REF.g(1, 3) })
end
-- presence and punch (Console_RefMeter +160 … +163, song averages): mix (slot 0) and reference (slot 1 / saved profile)
function REF.add_pp(C)
  C.pw_m, C.pc_m, C.kl_m, C.ks_m = REF.g(0, 160), REF.g(0, 161), REF.g(0, 162), REF.g(0, 163)
  C.pw_r, C.pc_r, C.kl_r, C.ks_r = REF.g(1, 160), REF.g(1, 161), REF.g(1, 162), REF.g(1, 163)
  return C
end

-- ---------------------------------------------------------------- automatikus beállítás segédek
-- Clean Strip paraméterek (sidx): 2 HPF, 10 COMP IN, 11 THRESH, 12 RATIO, 16 EQ IN, 17/18 LF g/f,
-- 19/20/21 LMF g/f/Q, 22/23/24 HMF g/f/Q, 25/26 HF g/f, 30–35 AUX send, 37/38/39 DE-ESS in/freq/thr
function REF.sp(tr, sidx, v, lo, hi)
  local c = L.find_ctrl(tr)
  if c < 0 then return end
  if lo then v = math.max(lo, math.min(hi, v)) end
  SETP(tr, c, sidx, v)
end
function REF.gp(tr, sidx) local c = L.find_ctrl(tr); return c >= 0 and P(tr, c, sidx) or 0 end
function REF.tn(tr) local _, n = reaper.GetTrackName(tr); return n end
-- EQ-sáv állítása: ha a sáv már ezen a frekvencián dolgozik, hozzáad, különben átállítja
function REF.eq(tr, gi, fi, qi, freq, delta, flo, fhi, q)
  REF.sp(tr, 16, 1)
  local g, f = REF.gp(tr, gi), REF.gp(tr, fi)
  local near = math.abs(g) > 0.05 and math.abs(math.log(math.max(1, f) / freq, 2)) < 0.7
  local ng = near and g + delta or delta
  REF.sp(tr, gi, ng, -15, 15)
  if not near then REF.sp(tr, fi, freq, flo, fhi) end
  if qi and q then REF.sp(tr, qi, q, 0.5, 3) end
  return string.format("%s %+.1f dB @ %s", REF.tn(tr), ng, freq >= 1000 and string.format("%.1fk", freq / 1000) or tostring(freq))
end
function REF.fader(tr, delta)
  local cur = lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL"))
  if cur < -100 then return nil end
  local nv = math.max(-60, math.min(12, cur + delta))
  reaper.SetMediaTrackInfo_Value(tr, "D_VOL", db2lin(nv))
  return string.format("%s fader %.1f → %.1f dB", REF.tn(tr), cur, nv)
end
function REF.each(list, fn, only_first)
  local done = {}
  for i, tr in ipairs(list) do
    if reaper.ValidatePtr2(0, tr, "MediaTrack*") then
      local r = fn(tr)
      if r then done[#done + 1] = r end
    end
    if only_first then break end
  end
  return done
end

function REF.advice()
  local out = {}
  local function add(cat, status, text, tracks, val, fn)
    -- ha már rendben van, ne javasoljon változtatást
    if status == "ok" and cat ~= "STEREO" and cat ~= "PHASE" and cat ~= "LOUDNESS" then
      local head = text:match("^(.-%d%s*%%?%s*%b())") or text:match("^(.-):") or text
      text = head:gsub("^Mix more %a+ than ref ", "Dynamics ") .. ": in line with the reference – keep it."
      fn = nil
    end
    if status == "ok" then fn = nil end
    out[#out + 1] = { cat = cat, st = status, text = text, tracks = tracks or {}, val = val, fn = fn }
  end
  if not REF.has_ref() then return out, "Load a reference track or choose a saved reference (REFERENCE BANK)." end
  if REF.g(1, 4) < 5 and not REF.profile then return out, "Play the reference for a few seconds (or the whole song) so it can be measured." end
  local C, cmsg = REF.compare_data()
  if not C then return out, cmsg end
  local mS = REF.g(0, 2)
  local function st(d, a, b) d = math.abs(d); return d <= a and "ok" or (d <= b and "warn" or "bad") end
  local mm, rr = C.mm, C.rr
  local function reg(r)
    local s, n = 0, 0
    for b = 1, 31 do local f = REF.BANDS[b]; if f >= r.lo and f <= r.hi then s = s + (rr[b] - mm[b]); n = n + 1 end end
    return n > 0 and s / n or 0
  end
  local D = {}
  for _, r in ipairs(REF.REGIONS) do D[r.id] = reg(r) end
  local drums, bass, gtr, voc, syn = REF.inst_tracks("Drums"), REF.inst_tracks("Bass"), REF.inst_tracks("Guitar"), REF.inst_tracks("Vocal"), REF.inst_tracks("Synth")
  local function cat2(a, b) local t = {}; for _, x in ipairs(a) do t[#t + 1] = x end; for _, x in ipairs(b) do t[#t + 1] = x end; return t end
  local function nonfolder(list)
    local t = {}
    for _, x in ipairs(list) do if reaper.GetMediaTrackInfo_Value(x, "I_FOLDERDEPTH") <= 0.5 then t[#t + 1] = x end end
    return #t > 0 and t or list
  end
  local function kicks()
    local t = {}
    for _, x in ipairs(drums) do
      local l = REF.tn(x):lower()
      if l:find("kick", 1, true) or l:find("lábdob", 1, true) or l:find("labdob", 1, true) or l:find("bd", 1, true) then t[#t + 1] = x end
    end
    return t
  end
  local gs = cat2(gtr, syn)
  local function dd(d) return string.format("%+.1f dB", d) end
  -- ARÁNYOK + EQ (spektrum-régiók)
  local d = D.sub
  if d > 0 then
    add("EQ", st(d, 1.5, 3), "SUB " .. dd(d) .. " vs ref: too little sub – +2…3 dB shelf @ 50 Hz on " .. (REF.names(bass) or "the bass") .. ", or more kick sub.", cat2(bass, drums), d,
      function(x) return REF.each(nonfolder(bass), function(t) return REF.eq(t, 17, 18, nil, 50, math.min(3, x), 30, 450) end) end)
  else
    add("EQ", st(d, 1.5, 3), "SUB " .. dd(d) .. " vs ref: too much sub – HPF 30–40 Hz on " .. (REF.names(bass) or "bass") .. " / kick, cut 50 Hz.", cat2(bass, drums), d,
      function() return REF.each(cat2(nonfolder(bass), kicks()), function(t)
        local h = math.max(REF.gp(t, 2), 35); REF.sp(t, 2, h, 20, 350); return string.format("%s HPF %d Hz", REF.tn(t), h) end) end)
  end
  d = D.low
  add("BALANCE", st(d, 1.5, 3), "LOW " .. dd(d) .. (d > 0 and ": bass / kick body weaker than ref – raise the bass." or (": low end heavier than ref – lower the bass, or cut 100 Hz on " .. (REF.names(gs) or "guitars / synths") .. "."))
    .. REF.fader_hint(bass, d * 0.7), bass, d,
    function(x) return REF.each(bass, function(t) return REF.fader(t, x) end, true) end)
  d = D.lmid
  if d > 0 then
    add("EQ", st(d, 1.5, 3), "LOW-MID " .. dd(d) .. ": thinner than ref – less HPF / +1…2 dB @ 250 Hz on " .. (REF.names(gs) or "guitars / synths") .. ".", gs, d,
      function(x) return REF.each(nonfolder(gs), function(t) return REF.eq(t, 19, 20, 21, 250, math.min(2, x), 200, 2500, 1) end) end)
  else
    add("EQ", st(d, 1.5, 3), "LOW-MID " .. dd(d) .. ": muddy – cut 2…3 dB @ 300 Hz (Q 1) on " .. (REF.names(gs) or "guitars / synths / keys") .. ".", gs, d,
      function(x) return REF.each(nonfolder(gs), function(t) return REF.eq(t, 19, 20, 21, 300, -math.min(3, -x), 200, 2500, 1) end) end)
  end
  d = D.mid
  if d > 0 then
    add("BALANCE", st(d, 1.5, 3), "MID " .. dd(d) .. ": mids weaker than ref – bring up " .. (REF.names(gs) or "guitars / synths") .. "." .. REF.fader_hint(gs, d * 0.7), gs, d,
      function(x) return REF.each(gs, function(t) return REF.fader(t, x) end, true) end)
  else
    add("EQ", st(d, 1.5, 3), "MID " .. dd(d) .. ": honky / boxy – cut 2 dB @ 800 Hz–1 kHz on " .. (REF.names(gs) or "guitars / synths") .. ", or lower them." .. REF.fader_hint(gs, d * 0.5), gs, d,
      function(x) return REF.each(nonfolder(gs), function(t) return REF.eq(t, 22, 23, 24, 900, -math.min(2.5, -x), 600, 7000, 1) end) end)
  end
  d = D.pres
  if d > 0 then
    add("BALANCE", st(d, 1.5, 3), "PRESENCE " .. dd(d) .. ": vocal / attack less forward than ref – raise the lead vocal or +2 dB @ 3 kHz on it." .. REF.fader_hint(voc, d * 0.7), voc, d,
      function(x) return REF.each(voc, function(t) return REF.fader(t, x) end, true) end)
  else
    add("EQ", st(d, 1.5, 3), "PRESENCE " .. dd(d) .. ": harsher than ref – cut 2 dB @ 3 kHz on " .. (REF.names(gtr) or "guitars") .. ", check the vocal de-esser.", cat2(gtr, voc), d,
      function(x)
        local r = REF.each(nonfolder(gtr), function(t) return REF.eq(t, 22, 23, 24, 3000, -math.min(2.5, -x), 600, 7000, 1.2) end)
        for _, s2 in ipairs(REF.each(nonfolder(voc), function(t) REF.sp(t, 37, 1); local th = REF.gp(t, 39) - 3; REF.sp(t, 39, th, -50, 0)
          return string.format("%s de-esser %.0f dB", REF.tn(t), math.max(-50, th)) end)) do r[#r + 1] = s2 end
        return r
      end)
  end
  d = D.air
  if d > 0 then
    add("EQ", st(d, 1.5, 3), "AIR " .. dd(d) .. ": duller than ref – +2 dB HF shelf @ 10 kHz on " .. (REF.names(voc) or "vocal") .. " / overheads (or master HF).", cat2(voc, drums), d,
      function(x) return REF.each(nonfolder(cat2(voc, drums)), function(t) return REF.eq(t, 25, 26, nil, 10000, math.min(2.5, x), 1500, 16000) end) end)
  else
    add("EQ", st(d, 1.5, 3), "AIR " .. dd(d) .. ": brighter than ref – lower hats / overheads, −2 dB HF shelf on drums, de-ess the vocal.", cat2(drums, voc), d,
      function(x) return REF.each(nonfolder(drums), function(t) return REF.eq(t, 25, 26, nil, 10000, -math.min(2.5, -x), 1500, 16000) end) end)
  end
  -- DINAMIKA
  local plr_m, plr_r = C.plr_m, C.plr_r
  d = plr_m - plr_r
  if d > 0 then
    add("DYNAMICS", st(d, 2, 4), string.format("Mix more dynamic than ref (PLR %.1f vs %.1f dB): compress more – drum bus 4:1, bass 4:1 fast, vocal 3:1; then the master limiter.", plr_m, plr_r), cat2(drums, cat2(bass, voc)), d,
      function(x)
        local r = {}
        local function comp(list, ratio)
          for _, s2 in ipairs(REF.each(nonfolder(list), function(t)
            REF.sp(t, 10, 1)
            local th = REF.gp(t, 11) - math.min(4, x)
            REF.sp(t, 11, th, -40, 0); REF.sp(t, 12, math.max(REF.gp(t, 12), ratio), 1, 20)
            return string.format("%s comp %.1f dB, %.0f:1", REF.tn(t), math.max(-40, th), math.max(REF.gp(t, 12), ratio))
          end)) do r[#r + 1] = s2 end
        end
        comp(drums, 4); comp(bass, 4); comp(voc, 3)
        return r
      end)
  else
    add("DYNAMICS", st(d, 2, 4), string.format("Mix more squashed than ref (PLR %.1f vs %.1f dB): ease the master limiter / bus comp, slower attack on drums.", plr_m, plr_r), drums, d,
      function(x)
        local mt = reaper.GetMasterTrack(0)
        local mc = M.find_ctrl(mt)
        if mc < 0 then return {} end
        local lt = math.min(0, P(mt, mc, M.S.l_thr) + math.min(3, -x * 0.7))
        local ct = math.min(0, P(mt, mc, M.S.c_thr) + math.min(3, -x * 0.7))
        SETP(mt, mc, M.S.l_thr, lt); SETP(mt, mc, M.S.c_thr, ct)
        return { string.format("Master limiter thr %.1f dB, bus comp thr %.1f dB", lt, ct) }
      end)
  end
  -- PRESENCE and PUNCH, measured – no separation, nothing stored. The centre carries the lead vocal, snare, kick and bass; the 1 – 4 kHz mid share tells
  -- how forward that zone is. Punch = the crest factor of the lows and of 2 – 5 kHz (how far the hits rise over the body).
  local function okv(v) return v and v > -99 and v ~= 0 end
  local function faders(list, db)
    return REF.each(nonfolder(list), function(t)
      local v = math.min(3.98, reaper.GetMediaTrackInfo_Value(t, "D_VOL") * 10 ^ (db / 20))
      reaper.SetMediaTrackInfo_Value(t, "D_VOL", v)
      return string.format("%s fader %+.1f dB", REF.tn(t), db)
    end)
  end
  if okv(C.pc_m) and okv(C.pc_r) then
    d = C.pc_r - C.pc_m
    if d > 0 then
      add("PRESENCE", st(d, 1.5, 3), string.format("Centre presence (1–4 kHz in the middle) %.1f dB behind the ref: the vocal / snare zone sits back – lead vocal up, or make room at 1–4 kHz on guitars / keys.", d),
        voc, d, function(x) return faders(voc, math.min(3, x * 0.7)) end)
    else
      add("PRESENCE", st(d, 1.5, 3), string.format("Centre presence (1–4 kHz in the middle) %.1f dB ahead of the ref: the vocal sits far forward – a little less vocal, or let guitars / keys into 2 kHz.", -d),
        voc, d, function(x) return faders(voc, -math.min(3, -x * 0.7)) end)
    end
  end
  if okv(C.pw_m) and okv(C.pw_r) then
    d = C.pw_r - C.pw_m
    add("STEREO", (math.abs(d) <= 10) and "ok" or (math.abs(d) <= 20 and "warn" or "bad"),
      string.format("Presence width %d %% (ref %d %%)%s", math.floor(C.pw_m + 0.5), math.floor(C.pw_r + 0.5),
        d > 10 and ": the 1–4 kHz zone is narrower than the ref – spread the doubled guitars / keys, keep the vocal centred."
        or (d < -10 and ": the 1–4 kHz zone is wider than the ref – the centre (vocal, snare) can lose focus; bring wide parts in a little." or ": OK.")), gs, d)
  end
  local function attack(list, dms, dratio)
    return REF.each(nonfolder(list), function(t)
      local a = math.max(0.5, math.min(60, REF.gp(t, 46) + dms))
      REF.sp(t, 46, a)
      if dratio ~= 0 then REF.sp(t, 12, math.max(1.5, math.min(20, REF.gp(t, 12) + dratio))) end
      return string.format("%s comp attack %.1f ms%s", REF.tn(t), a, dratio ~= 0 and string.format(", ratio %.1f:1", math.max(1.5, REF.gp(t, 12))) or "")
    end)
  end
  if okv(C.kl_m) and okv(C.kl_r) then
    d = C.kl_r - C.kl_m
    if d > 0 then
      add("PUNCH", st(d, 1.5, 3), string.format("Low-end punch %.1f dB under the ref (crest %.1f vs %.1f dB): kick / bass are squashed – slower comp attack, a little less ratio.", d, C.kl_m, C.kl_r),
        cat2(kicks(), bass), d, function(x) return attack(cat2(kicks(), bass), math.min(15, x * 5), -1) end)
    else
      add("PUNCH", st(d, 1.5, 3), string.format("Low end jumps %.1f dB more than the ref (crest %.1f vs %.1f dB): the bass is uneven – faster bass comp attack, a little more ratio.", -d, C.kl_m, C.kl_r),
        bass, d, function(x) return attack(bass, -math.min(10, -x * 3), 1) end)
    end
  end
  if okv(C.ks_m) and okv(C.ks_r) then
    d = C.ks_r - C.ks_m
    if d > 0 then
      add("PUNCH", st(d, 1.5, 3), string.format("Snap (2–5 kHz) %.1f dB under the ref (crest %.1f vs %.1f dB): the snare / pick attack is dulled – slower attack on drums.", d, C.ks_m, C.ks_r),
        drums, d, function(x) return attack(drums, math.min(15, x * 5), 0) end)
    else
      add("PUNCH", st(d, 1.5, 3), string.format("Snap (2–5 kHz) %.1f dB sharper than the ref (crest %.1f vs %.1f dB): spiky hits – faster attack on drums.", -d, C.ks_m, C.ks_r),
        drums, d, function(x) return attack(drums, -math.min(10, -x * 3), 0) end)
    end
  end
  -- SZTEREÓ / MODULÁCIÓ / REVERB
  local wl, wm, wh = C.wl, C.wm, C.wh
  local rl, rm, rh = C.rl, C.rm, C.rh
  d = wl - rl
  add("STEREO", (d <= 8) and "ok" or (d <= 16 and "warn" or "bad"), string.format("Low-end width %d %% (ref %d %%)%s", math.floor(wl + 0.5), math.floor(rl + 0.5),
    d > 8 and ": too wide – pan bass & kick to center, no chorus / wideners below 150 Hz." or ": OK – keep bass and kick in the center."), cat2(bass, drums), d,
    function()
      return REF.each(cat2(nonfolder(bass), kicks()), function(t)
        reaper.SetMediaTrackInfo_Value(t, "D_PAN", 0); return REF.tn(t) .. " panned center" end)
    end)
  d = rm - wm
  if d > 0 then
    add("MODULATION", st(d, 8, 16), string.format("Mid width %d %% (ref %d %%): narrower than ref – double-track & pan guitars L/R, chorus / ensemble on %s.", math.floor(wm + 0.5), math.floor(rm + 0.5), REF.names(syn) or "synths / keys"), gs, d,
      function()
        -- a nem-folder gitár / szinti sávok szétterítése (L, R, L, R …); a kórus / ensemble kézi feladat
        local list, r = nonfolder(gs), {}
        local k = 0
        REF.last_pan = nil
        for _, t in ipairs(list) do
          local p = reaper.GetMediaTrackInfo_Value(t, "D_PAN")
          if math.abs(p) < 0.35 and #list >= 2 then
            k = k + 1
            local l = " " .. REF.tn(t):lower() .. " "
            local np = (REF.last_pan or 0.6) > 0 and -0.6 or 0.6
            if l:find("[%s%-_]r[%s%d]") or l:find("right", 1, true) or l:find("jobb", 1, true) then np = 0.6
            elseif l:find("[%s%-_]l[%s%d]") or l:find("left", 1, true) or l:find(" bal", 1, true) then np = -0.6 end
            reaper.SetMediaTrackInfo_Value(t, "D_PAN", np)
            REF.last_pan = np
            r[#r + 1] = string.format("%s pan %s", REF.tn(t), np < 0 and "60 L" or "60 R")
          end
        end
        if #r == 0 then r[1] = "no centred guitar / synth pair to spread – add a chorus / ensemble insert on the synths" end
        return r
      end)
  else
    add("MODULATION", st(d, 8, 16), string.format("Mid width %d %% (ref %d %%): wider than ref – less chorus / wideners, bring doubled parts in.", math.floor(wm + 0.5), math.floor(rm + 0.5)), gs, d,
      function()
        return REF.each(nonfolder(gs), function(t)
          local p = reaper.GetMediaTrackInfo_Value(t, "D_PAN")
          if math.abs(p) < 0.05 then return nil end
          reaper.SetMediaTrackInfo_Value(t, "D_PAN", p * 0.75)
          return string.format("%s pan %d %%", REF.tn(t), math.floor(p * 75 + 0.5))
        end)
      end)
  end
  d = rh - wh
  local function rev(delta)
    return function()
      return REF.each(voc, function(t)
        local cur = REF.gp(t, 34)
        local nv = cur <= -59 and (delta > 0 and -18 or -60) or math.max(-60, math.min(6, cur + delta))
        REF.sp(t, 34, nv)
        return string.format("%s reverb send %.1f dB", REF.tn(t), nv)
      end, true)
    end
  end
  if d > 0 then
    add("REVERB", st(d, 8, 16), string.format("High-band side %d %% (ref %d %%): less ambience than ref – more reverb.", math.floor(wh + 0.5), math.floor(rh + 0.5)) .. REF.send_hint(voc, 5, 3), voc, d, rev(3))
  else
    add("REVERB", st(d, 8, 16), string.format("High-band side %d %% (ref %d %%): more ambience than ref – less reverb or a shorter one.", math.floor(wh + 0.5), math.floor(rh + 0.5)) .. REF.send_hint(voc, 5, -3), voc, d, rev(-3))
  end
  local cor = REF.g(0, 7)
  add("PHASE", cor >= 0.2 and "ok" or (cor >= 0 and "warn" or "bad"), string.format("Correlation %+.2f%s", cor,
    cor >= 0.2 and ": OK." or ": phase problem – check polarity of doubled guitars / overheads, stereo wideners (not changed automatically)."), {}, cor)
  -- LOUDNESS
  local mI = REF.loud(0) or mS
  d = REF.g(1, 3) - mI
  add("LOUDNESS", st(d, 1, 3), string.format("Mix %.1f LUFS vs ref %.1f LUFS%s", mI, REF.g(1, 3),
    math.abs(d) <= 1 and ": matched." or " – the master limiter is set to the reference loudness (LEVEL MATCH already evens it out for listening)."), {}, d,
    function(x)
      local mt = reaper.GetMasterTrack(0)
      local mc = M.find_ctrl(mt)
      if mc < 0 then return {} end
      local lt = math.max(-12, math.min(0, P(mt, mc, M.S.l_thr) - x))
      SETP(mt, mc, M.S.l_in, 1); SETP(mt, mc, M.S.l_thr, lt)
      return { string.format("Master limiter threshold %.1f dB", lt) }
    end)
  return out
end
-- javaslatok alkalmazása: egy sor (item) vagy minden nem-OK sor; egy visszavonási lépés
function REF.apply_advice(items)
  local done = {}
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  for _, a in ipairs(items) do
    if a.fn and a.st ~= "ok" then
      local ok, r = pcall(a.fn, a.val * 0.7)
      if ok and type(r) == "table" then for _, x in ipairs(r) do done[#done + 1] = a.cat .. ": " .. x end end
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: apply mix advisor suggestions", -1)
  if #done == 0 then REF.say("Nothing to change automatically.")
  else
    REF.say(string.format("Applied %d change(s) – listed above. Cmd+Z = undo. Play the mix ~8 s to see the result.", #done))
  end
  REF.applied, REF.applied_t = done, reaper.time_precise()
  -- a mix megváltozott: a szakasz-profilját újra kell mérni (különben a régi adat alapján javasolna tovább)
  if #done > 0 then
    REF.snaps[0] = {}
    REF.applied_wait = true
    REF.play_t0 = reaper.time_precise()
    REF.reset(0)          -- the averages and the Console Meter together
  end
end
-- ---------------------------------------------------------------- VERZIÓK ÖSSZEHASONLÍTÁSA
-- Ugyanannak a dalnak a bankba mentett változatai (helyi fájl, YouTube, Apple Music, bemenet) egymás mellett:
-- hangosság, true peak, PLR, sztereókép, és a spektrumuk eltérése a viszonyítási (alap) változattól.
REF.SRC = { file = { "File", { 1.0, 0.84, 0.30 } }, input = { "Input", { 0.561, 0.769, 0.529 } },
  browser = { "YouTube", { 1.0, 0.30, 0.28 } }, music = { "Apple Music", { 0.98, 0.42, 0.75 } },
  unknown = { "Source?", { 0.60, 0.60, 0.60 } }, mix = { "My mix", { 0.930, 0.560, 0.340 } } }
function REF.src_name(src) return (REF.SRC[src or "file"] or { src or "?" })[1] end
function REF.src_col(src, i)
  local d = REF.SRC[src or "file"]
  if d then return d[2] end
  local alt = { { 0.561, 0.690, 0.800 }, { 0.70, 0.55, 1.0 }, { 0.561, 0.769, 0.529 } }
  return alt[((i or 1) - 1) % 3 + 1]
end
function REF.song_key(p) return ((p.artist or "") .. " – " .. (p.title or ""):gsub("%s*%(%d+%)$", "")):lower() end
function REF.bkey(p) return (p.artist or "") .. "|" .. (p.title or "") .. "|" .. (p.src or "") end
-- élő mérés bank-elem formában (az összehasonlításhoz)
function REF.live_entry(get, src, label)
  if get(4) < 3 then return nil end
  local e = { live = true, artist = "LIVE", title = label, src = src, I = get(3), TP = get(5), SP = get(6), Smax = get(11),
    corr = get(8), width = get(10), wl = get(150), wm = get(151), wh = get(152), secs = get(4), spec = {}, date = "now" }
  for b = 1, 31 do e.spec[b] = get(59 + b) end
  return e
end
function REF.cmp_list()
  local bank = REF.bank_load("reference_bank.lua")
  local out = {}
  local live = {}
  do
    local lm = REF.live_entry(function(off) return REF.raw(0, off) end, "mix", "MY MIX (live)")
    if lm then live[#live + 1] = lm end
    local la = (REF.lis_on or REF.find()) and REF.live_entry(REF.src1, REF.lis_on and REF.lis_src or "file", "REF A (live)")
    if la then live[#live + 1] = la end
    local lb = (REF.B.src == "file" or REF.B_lis()) and REF.live_entry(REF.gB, REF.B.src, "REF B (live)")
    if lb then live[#live + 1] = lb end
  end
  -- kézzel választott változatok (bármelyik két dal / kiadás, bármelyik forrásból)
  local picked = REF.cmp_pick and next(REF.cmp_pick) ~= nil
  if picked then
    for _, p in ipairs(bank) do if REF.cmp_pick[REF.bkey(p)] then out[#out + 1] = p end end
    for k = #live, 1, -1 do table.insert(out, 1, live[k]) end
    return out, bank, true
  end
  if not REF.cmp_song then
    -- alapértelmezés: a kiválasztott (bankból) referencia dala, különben a legtöbb változattal bíró dal
    if REF.profile then REF.cmp_song = REF.song_key(REF.profile)
    else
      local cnt, best, bn = {}, nil, 0
      for _, p in ipairs(bank) do local k = REF.song_key(p); cnt[k] = (cnt[k] or 0) + 1; if cnt[k] > bn then best, bn = k, cnt[k] end end
      REF.cmp_song = best
    end
  end
  for _, p in ipairs(bank) do if REF.song_key(p) == REF.cmp_song then out[#out + 1] = p end end
  -- alap: a helyi fájl (veszteségmentes), ha van
  table.sort(out, function(a, b)
    local ra = (a.src or "file") == "file" and 0 or 1
    local rb = (b.src or "file") == "file" and 0 or 1
    if ra ~= rb then return ra < rb end
    return REF.src_name(a.src) < REF.src_name(b.src)
  end)
  for k = #live, 1, -1 do table.insert(out, 1, live[k]) end
  return out, bank, false
end
function REF.cmp_pick_menu(bank)
  REF.cmp_pick = REF.cmp_pick or {}
  local items = { "Show the versions of one song (SONG ▾)" }
  for _, p in ipairs(bank) do
    items[#items + 1] = (REF.cmp_pick[REF.bkey(p)] and "!" or "") ..
      (string.format("%s – %s  [%s]", p.artist, p.title, REF.src_name(p.src)):gsub("[|!#<>&]", ""))
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r == 1 then REF.cmp_pick = {}
  elseif r > 1 then
    local k = REF.bkey(bank[r - 1])
    REF.cmp_pick[k] = (not REF.cmp_pick[k]) or nil
  end
end
function REF.cmp_song_menu(bank)
  local keys, names, cnt = {}, {}, {}
  for _, p in ipairs(bank) do
    local k = REF.song_key(p)
    if not cnt[k] then keys[#keys + 1] = k; names[k] = (p.artist .. " – " .. p.title:gsub("%s*%(%d+%)$", "")) end
    cnt[k] = (cnt[k] or 0) + 1
  end
  table.sort(keys)
  if #keys == 0 then reaper.MB("The reference bank is empty.", "Console", 0) return end
  local items = {}
  for _, k in ipairs(keys) do
    items[#items + 1] = (k == REF.cmp_song and "!" or "") .. names[k]:gsub("[|!#<>&]", "") .. "   (" .. cnt[k] .. " version" .. (cnt[k] > 1 and "s" or "") .. ")"
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r > 0 then REF.cmp_song = keys[r] end
end
function REF.rel_spec(spec)
  local v, sum, n = {}, 0, 0
  for b = 1, 31 do
    v[b] = spec and spec[b] or -100
    if REF.BANDS[b] >= 100 and REF.BANDS[b] <= 10000 and v[b] > -95 then sum = sum + v[b]; n = n + 1 end
  end
  local m = n > 0 and sum / n or 0
  for b = 1, 31 do v[b] = v[b] - m end
  return v
end
function REF.draw_compare(px, gy, gw, gh, z, f, txt)
  local list, bank, picked = REF.cmp_list()
  local function sbtn(x, y, w, label, fn)
    local hov = gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + 24 * z
    rgb(hov and 0.36 or 0.24, hov and 0.36 or 0.24, hov and 0.38 or 0.26); rect(x, y, w, 24 * z)
    rgb(0.95, 0.95, 0.93)
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (24 * z - th) / 2; gfx.drawstr(label)
    add_hit(x, y, x + w, y + 24 * z, { type = "btn", click = fn })
    return x + w + 8 * z
  end
  f(12, true)
  local first
  for _, p in ipairs(list) do if not p.live then first = p break end end
  local title = picked and "your selection" or (first and (first.artist .. " – " .. first.title:gsub("%s*%(%d+%)$", "")) or "–")
  local x = sbtn(px, gy - 6 * z, 160 * z, "SONG ▾", function() REF.cmp_pick = {}; REF.cmp_song_menu(bank) end)
  x = sbtn(x, gy - 6 * z, 230 * z, "PICK ANY VERSIONS ▾", function() REF.cmp_pick_menu(bank) end)
  txt(x, gy - 2 * z, title, 0.95, 0.95, 0.92)
  f(11, false)
  txt(px, gy + 26 * z, "Live REF A / REF B are compared too. Save versions with SAVE REFERENCE… / SAVE B…; PICK ANY VERSIONS compares "
    .. "different releases (original vs remaster). First row = base.", 0.65, 0.65, 0.63)
  if #list == 0 then
    f(14, false); txt(px, gy + 70 * z, (ST.LG.lang() == "hu" and "Még nincs mentett változat." or "No saved versions yet."), 0.95, 0.8, 0.45)
    return
  end
  -- táblázat
  local ty = gy + 56 * z
  local wide = picked or (#list > 0 and list[1].live)
  local o = wide and 150 or 0
  local cols = { { "VERSION", 0 }, { "LUFS", 170 + o }, { "Δ LUFS", 240 + o }, { "TRUE PEAK", 320 + o }, { "PLR", 420 + o }, { "WIDTH", 490 + o },
    { "LOW / MID / HIGH W", 570 + o }, { "CORR", 740 + o }, { "SPECTRUM vs BASE", 800 + o }, { "SAVED", 1050 + o } }
  if wide then cols[#cols] = nil end
  f(11, true)
  for _, c in ipairs(cols) do txt(px + c[2] * z, ty, c[1], 0.70, 0.70, 0.68) end
  local base = list[1]
  local brel = REF.rel_spec(base.spec)
  local function band_avg(rel, lo, hi)
    local s0, n0 = 0, 0
    for b = 1, 31 do if REF.BANDS[b] >= lo and REF.BANDS[b] <= hi and rel[b] > -90 then s0 = s0 + rel[b]; n0 = n0 + 1 end end
    return n0 > 0 and s0 / n0 or 0
  end
  local notes = {}
  local function num(fmt, x) return x and string.format(fmt, x) or "–" end   -- a value missing from an old save is not 0
  for i, p in ipairs(list) do
    local y = ty + (i * 22) * z
    local col = REF.src_col(p.src, i)
    rgb(col[1], col[2], col[3]); rect(px, y + 3 * z, 10 * z, 10 * z)
    f(12, i == 1)
    local plr = p.sec and p.sec.plr or ((p.TP or 0) - (p.I or 0))
    local rel = REF.rel_spec(p.spec)
    local dlo = band_avg(rel, 20, 120) - band_avg(brel, 20, 120)
    local dhi = band_avg(rel, 8000, 14000) - band_avg(brel, 8000, 14000)
    local dair = band_avg(rel, 15000, 20000) - band_avg(brel, 15000, 20000)
    local vname = REF.src_name(p.src)
    if p.live then vname = p.title .. " · " .. vname
    elseif wide then
      local t0 = (p.title or ""):sub(1, 24)
      vname = t0 .. " · " .. vname
    end
    local vals = {
      vname .. (i == 1 and "  (base)" or ""),
      num("%.1f", p.I),
      i == 1 and "–" or num("%+.1f", p.I and base.I and p.I - base.I),
      num("%.1f dBTP", p.TP),
      num("%.1f", (p.sec and p.sec.plr or (p.TP and p.I)) and plr),
      num("%.0f %%", p.width),
      p.wl and p.wm and p.wh and string.format("%.0f / %.0f / %.0f %%", p.wl, p.wm, p.wh) or "–",
      num("%.2f", p.corr),
      i == 1 and "–" or string.format("low %+.1f · high %+.1f · air %+.1f", dlo, dhi, dair),
      p.date or "",
    }
    for k, c in ipairs(cols) do txt(px + c[2] * z + (k == 1 and 16 * z or 0), y, vals[k], k == 1 and col[1] or 0.92, k == 1 and col[2] or 0.92, k == 1 and col[3] or 0.90) end
    if i > 1 then
      local nm = p.live and (p.title:gsub(" %(live%)", "") .. " (" .. REF.src_name(p.src) .. ")") or (wide and ((p.title or "") .. " (" .. REF.src_name(p.src) .. ")") or REF.src_name(p.src))
      local dI = (p.I or 0) - (base.I or 0)
      if math.abs(dI) >= 1 then notes[#notes + 1] = string.format("%s is %.1f dB %s than the %s (loudness normalisation by the service).", nm, math.abs(dI), dI < 0 and "quieter" or "louder", REF.src_name(base.src)) end
      if dair <= -3 then notes[#notes + 1] = string.format("%s: the top octave (>15 kHz) is %.0f dB lower – the streaming codec cuts the air.", nm, -dair) end
      if math.abs(dlo) >= 1.5 then notes[#notes + 1] = string.format("%s: the lows are %+.1f dB vs the %s (different master or codec).", nm, dlo, REF.src_name(base.src)) end
      local dplr = plr - (base.sec and base.sec.plr or ((base.TP or 0) - (base.I or 0)))
      if math.abs(dplr) >= 1.5 then notes[#notes + 1] = string.format("%s: PLR %+.1f dB – %s dynamics (a different master / normalisation limiter).", nm, dplr, dplr < 0 and "less" or "more") end
      if math.abs((p.width or 0) - (base.width or 0)) >= 8 then notes[#notes + 1] = string.format("%s: stereo width %+d %% (joint-stereo coding narrows / widens the sides).", nm, math.floor((p.width or 0) - (base.width or 0) + 0.5)) end
    end
  end
  -- spektrum (normalizált, egymásra) + eltérés az alaptól
  local cy = ty + (#list + 1) * 22 * z + 14 * z
  local ch = math.max(120 * z, math.min(300 * z, gh - (cy - gy) - 150 * z))
  local cw = gw * 0.62
  rgb(0.06, 0.06, 0.07); rect(px, cy, cw, ch)
  local function fx2x(fq) return px + cw * (math.log(fq / 20) / math.log(1000)) end
  local function db2y(db) return cy + ch * 0.5 - db * ch / 48 end
  f(10, false)
  for _, fq in ipairs({ 50, 100, 200, 500, 1000, 2000, 5000, 10000 }) do
    rgb(1, 1, 1, 0.08); rect(fx2x(fq), cy + 18 * z, 1, ch - 18 * z)
    txt(fx2x(fq) + 3 * z, cy + ch - 16 * z, fq >= 1000 and (fq / 1000 .. "k") or tostring(fq), 0.5, 0.5, 0.5)
  end
  for _, db in ipairs({ -12, 0, 12 }) do rgb(1, 1, 1, db == 0 and 0.18 or 0.07); rect(px, db2y(db), cw, 1) end
  f(11, true); txt(px + 8 * z, cy + 4 * z, "SPECTRUM (song average, equal loudness)", 0.75, 0.75, 0.72)
  local function curve(vals, col, th, y0, scale, lim)
    local a0, b0
    for b = 1, 31 do
      local x1, y1 = fx2x(REF.BANDS[b]), y0(math.max(-lim, math.min(lim, vals[b])) * scale)
      if a0 then rgb(col[1], col[2], col[3], 0.95); for t = 0, th - 1 do gfx.line(a0, b0 + t, x1, y1 + t, 1) end end
      a0, b0 = x1, y1
    end
  end
  for i, p in ipairs(list) do curve(REF.rel_spec(p.spec), REF.src_col(p.src, i), i == 1 and math.max(2, math.floor(2 * z)) or 1, db2y, 1, 24) end
  -- eltérés
  local dx = px + cw + 16 * z
  local dw = gw - cw - 16 * z
  rgb(0.06, 0.06, 0.07); rect(dx, cy, dw, ch)
  f(11, true); txt(dx + 8 * z, cy + 4 * z, "DIFFERENCE vs " .. REF.src_name(base.src):upper() .. "  (±6 dB)", 0.75, 0.75, 0.72)
  local mid = cy + ch / 2
  rgb(1, 1, 1, 0.18); rect(dx, mid, dw, 1)
  local function fx2xd(fq) return dx + dw * (math.log(fq / 20) / math.log(1000)) end
  f(10, false)
  for _, fq in ipairs({ 100, 1000, 10000 }) do
    rgb(1, 1, 1, 0.08); rect(fx2xd(fq), cy + 18 * z, 1, ch - 18 * z)
    txt(fx2xd(fq) + 3 * z, cy + ch - 16 * z, fq >= 1000 and (fq / 1000 .. "k") or tostring(fq), 0.5, 0.5, 0.5)
  end
  for _, db in ipairs({ -3, 3 }) do
    rgb(1, 1, 1, 0.07); rect(dx, mid - db * (ch / 2 - 18 * z) / 6, dw, 1)
    txt(dx + 4 * z, mid - db * (ch / 2 - 18 * z) / 6 - 14 * z, (db > 0 and "+" or "") .. db .. " dB", 0.5, 0.5, 0.5)
  end
  for i = 2, #list do
    local p = list[i]
    local rel = REF.rel_spec(p.spec)
    local col = REF.src_col(p.src, i)
    local a0, b0
    for b = 1, 31 do
      local d = math.max(-6, math.min(6, rel[b] - brel[b]))
      local x1, y1 = fx2xd(REF.BANDS[b]), mid - d * (ch / 2 - 18 * z) / 6
      if a0 then rgb(col[1], col[2], col[3], 0.95); gfx.line(a0, b0, x1, y1, 1); gfx.line(a0, b0 + 1, x1, y1 + 1, 1) end
      a0, b0 = x1, y1
    end
  end
  -- összegzés
  local ny = cy + ch + 14 * z
  f(12, true); txt(px, ny, "WHAT IS DIFFERENT", 0.561, 0.690, 0.800)
  f(12, false)
  if #list < 2 then notes = { "Save at least one more version of this song (e.g. the YouTube or Apple Music stream) to compare." } end
  if #notes == 0 then notes = { "The versions match closely (within 1 dB loudness, 1.5 dB tone and PLR)." } end
  for i, n in ipairs(notes) do
    if ny + (i + 1) * 20 * z > gy + gh then break end
    txt(px, ny + i * 20 * z, "•  " .. n, 0.88, 0.88, 0.85)
  end
end

function REF.draw_advice(px, gy, gw, gh, z, f, txt)
  local list, msg = REF.advice()
  -- összehasonlítás módja: SECTIONS (a dal 4 jellegzetes részletének átlaga, stabil) / LIVE (utolsó ~8 s)
  f(11, true)
  local function tog(x, w, label, on, fn)
    local hov = gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= gy - 6 * z and gfx.mouse_y <= gy + 18 * z
    if on then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, gy - 6 * z, w, 24 * z)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, gy - 6 * z + (24 * z - th) / 2; gfx.drawstr(label)
    add_hit(x, gy - 6 * z, x + w, gy + 18 * z, { type = "btn", click = fn })
    return x + w + 4 * z
  end
  local tx = tog(px, 92 * z, "SECTIONS", REF.cmp == "sections", function() REF.cmp = "sections"; reaper.SetExtState("Console", "ref_cmp", "sections", true) end)
  tx = tog(tx, 60 * z, "LIVE", REF.cmp == "live", function() REF.cmp = "live"; reaper.SetExtState("Console", "ref_cmp", "live", true) end)
  local function mmss(t) t = t or 0; return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60)) end
  local info
  if REF.cmp == "sections" then
    local mp, rp = REF.section_profile(0), REF.section_profile(1)
    local function pk(p) return p and p.at and string.format("loud %s · quiet %s · airy %s · dense %s", mmss(p.at.loud), mmss(p.at.quiet), mmss(p.at.airy), mmss(p.at.dense)) or "–" end
    info = "Mix: " .. pk(mp) .. "   |   Ref: " .. (REF.profile and not REF.profile.sec and "song average (saved)" or pk(rp))
  else
    info = "Reference song average vs. the last ~8 s of your mix (changes as the song goes on)."
  end
  f(10, false)
  info = ST.LG.t(info)
  local maxw = gw - (tx - px) - 280 * z
  while #info > 4 and gfx.measurestr(info) > maxw do info = utf8_chop(info) end
  txt(tx + 10 * z, gy, info, 0.70, 0.70, 0.68)
  if msg then f(13, false); txt(px, gy + 30 * z, msg, 0.95, 0.80, 0.45); return end
  -- minden javaslat alkalmazása
  local nfix = 0
  for _, a in ipairs(list) do if a.fn and a.st ~= "ok" then nfix = nfix + 1 end end
  do
    f(12, true)
    local lbl = nfix > 0 and string.format("APPLY ALL SUGGESTIONS (%d)", nfix) or "ALL OK"
    local bw = gfx.measurestr(lbl) + 30 * z
    local bx, byy, bhh = px + gw - bw, gy - 6 * z, 24 * z
    local hov = gfx.mouse_x >= bx and gfx.mouse_x <= bx + bw and gfx.mouse_y >= byy and gfx.mouse_y <= byy + bhh
    if nfix > 0 then rgb(ST.CB[1], ST.CB[2], ST.CB[3]) else rgb(0.408, 0.745, 0.361) end
    if hov and nfix > 0 then rgb(1.0, 0.80, 0.35) end
    rect(bx, byy, bw, bhh)
    rgb(0.06, 0.06, 0.07)
    local tw, th = gfx.measurestr(lbl)
    gfx.x, gfx.y = bx + (bw - tw) / 2, byy + (bhh - th) / 2; gfx.drawstr(lbl)
    if nfix > 0 then
      add_hit(bx, byy, bx + bw, byy + bhh, { type = "btn", click = function()
        if reaper.MB("Apply all " .. nfix .. " suggestions to the tracks and the master?\n\n"
          .. "Faders, channel EQ / compressor / de-esser, pans, reverb sends and the master limiter are set\n"
          .. "(about 70 % of the measured difference, so you can approach the reference step by step).\n"
          .. "One undo step: Cmd+Z.", "Console – mix advisor", 1) == 1 then REF.apply_advice(list) end
      end })
    end
  end
  local y = gy + 26 * z
  local rh = math.min(30 * z, (gh - 30 * z) / math.max(1, #list))
  local col = { ok = { 0.408, 0.745, 0.361 }, warn = { 0.863, 0.722, 0.396 }, bad = { 1.0, 0.35, 0.30 } }
  local lab = { ok = "OK", warn = "CLOSE", bad = "CHANGE" }
  for _, a in ipairs(list) do
    local c = col[a.st] or col.warn
    rgb(1, 1, 1, 0.04); rect(px, y, gw, rh - 3 * z)
    rgb(c[1], c[2], c[3]); rect(px, y, 5 * z, rh - 3 * z)
    f(11, true)
    txt(px + 12 * z, y + (rh - 3 * z) / 2 - 7 * z, lab[a.st] or "", c[1], c[2], c[3])
    txt(px + 80 * z, y + (rh - 3 * z) / 2 - 7 * z, a.cat, 0.75, 0.75, 0.72)
    f(11, false)
    local text = ST.LG.t(a.text)
    local t = text
    local maxw = gw - 190 * z - (a.fn and 80 * z or 0)
    if a.fn and a.st ~= "ok" then
      local bx, bw2 = px + gw - 72 * z, 66 * z
      local byy, bhh = y + 3 * z, rh - 9 * z
      local hov = gfx.mouse_x >= bx and gfx.mouse_x <= bx + bw2 and gfx.mouse_y >= byy and gfx.mouse_y <= byy + bhh
      if hov then rgb(ST.CB[1], ST.CB[2], ST.CB[3]) else rgb(0.30, 0.30, 0.32) end
      rect(bx, byy, bw2, bhh)
      if hov then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93) end
      f(10, true)
      local tw2, th2 = gfx.measurestr("APPLY")
      gfx.x, gfx.y = bx + (bw2 - tw2) / 2, byy + (bhh - th2) / 2; gfx.drawstr("APPLY")
      local item = a
      REF.row_hits = REF.row_hits or {}
      REF.row_hits[#REF.row_hits + 1] = { bx, byy, bx + bw2, byy + bhh, function() REF.apply_advice({ item }) end }
      f(11, false)
    end
    while #t > 4 and gfx.measurestr(t) > maxw do t = utf8_chop(t) end
    if t ~= text then t = t .. "…" end
    txt(px + 180 * z, y + (rh - 3 * z) / 2 - 7 * z, t, 0.92, 0.92, 0.90)
    if #a.tracks > 0 then
      local trs = a.tracks
      add_hit(px, y, px + gw, y + rh - 3 * z, { type = "btn", click = function()
        reaper.Main_OnCommand(40297, 0)   -- unselect all tracks
        for _, tr in ipairs(trs) do if reaper.ValidatePtr2(0, tr, "MediaTrack*") then reaper.SetTrackSelected(tr, true) end end
        if trs[1] then reaper.SetMixerScroll(trs[1]) end
      end })
    end
    for _, h in ipairs(REF.row_hits or {}) do add_hit(h[1], h[2], h[3], h[4], { type = "btn", click = h[5] }) end
    REF.row_hits = nil
    y = y + rh
  end
  -- az utoljára alkalmazott módosítások listája (1 percig)
  if REF.applied and #REF.applied > 0 and reaper.time_precise() - (REF.applied_t or 0) < 60 then
    y = y + 10 * z
    f(11, true); txt(px, y, "LAST APPLIED", 0.55, 0.95, 0.55)
    f(11, false)
    local colw = gw / 2
    for i, l in ipairs(REF.applied) do
      local cx = px + ((i - 1) % 2) * colw
      local cy = y + 20 * z + math.floor((i - 1) / 2) * 18 * z
      if cy > gy + gh then break end
      local t = "• " .. ST.LG.t(l)
      while #t > 4 and gfx.measurestr(t) > colw - 12 * z do t = utf8_chop(t) end
      txt(cx, cy, t, 0.80, 0.90, 0.80)
    end
  end
end

-- ---------------------------------------------------------------- panel
function REF.draw(tbh)
  local W, Hh = gfx.w, gfx.h - tbh
  -- a panel alatti mixer nem kattintható, a transport igen
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep
  tips = {}
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local pw = math.min(W - 30, 1400 * RET())
  local px, py, ph = math.floor((W - pw) / 2), 12 * RET(), Hh - 24 * RET()
  gfx.set(0.095, 0.10, 0.118)
  rect(px, py, pw, ph)
  rgb(0.561, 0.690, 0.800); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  local z = math.max(RET(), math.min(1.6 * RET(), pw / 1150))
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b) rgb(r or 0.9, g or 0.9, b or 0.88); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local function btn(x, y, w, h, label, on, col, fn)
    local hov = gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(col[1], col[2], col[3]) elseif hov then gfx.set(0.27, 0.28, 0.32) else gfx.set(0.195, 0.205, 0.235) end
    ST.rbox(x, y, w, h, math.min(h * 0.3, 7 * z))
    if on then gfx.set(0.06, 0.06, 0.07) else gfx.set(0.93, 0.94, 0.96) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    add_hit(x, y, x + w, y + h, { type = "btn", click = fn })
    return x + w + 8 * z
  end
  local AMB, BLU = { ST.CB[1], ST.CB[2], ST.CB[3] }, { ST.CA[1], ST.CA[2], ST.CA[3] }
  local tr = REF.find()
  -- fejléc
  f(18, true); txt(px + 18 * z, py + 14 * z, "REFERENCE", ST.CA[1], ST.CA[2], ST.CA[3])
  f(12, false)
  local fname = tr and REF.file_name(tr)
  if REF.lis_on and not REF.profile then
    local ok = REF.lis_alive()
    if ok and REF.lis.d.waiting then
      txt(px + 140 * z, py + 19 * z, REF.lis_src == "music" and "◉  Console Listener is ready – play the song in Apple Music"
        or "◉  Console Listener is ready – start the YouTube video in your browser", 1.0, 0.80, 0.35)
    else
    txt(px + 140 * z, py + 19 * z, ok and ("◉  Listening to " .. REF.lis_label() .. (REF.np_name(REF.lis_src) and (": " .. REF.np_name(REF.lis_src)) or "") .. " (Console Listener) – other apps are not affected")
      or "◉  Starting Console Listener… (first time: allow 'System Audio Recording' for it)", ok and 0.55 or 1.0, ok and 0.95 or 0.75, ok and 0.55 or 0.3)
    end
  elseif REF.profile then
    txt(px + 140 * z, py + 19 * z, "★  " .. REF.profile.artist .. " – " .. REF.profile.title .. "  (saved measurement from the reference bank)", 0.75, 0.85, 1.0)
  else
    local tn = tr and select(2, reaper.GetTrackName(tr))
    txt(px + 140 * z, py + 19 * z, fname and ("♪  " .. fname) or (tn and ("◉  " .. tn)) or "No reference – LOAD a file, INPUT…, YOUTUBE (the browser) or APPLE MUSIC (the Music app).", 0.75, 0.75, 0.72)
  end
  -- ======== rács: 1. sor REF A forrásai, 2. sor REF B forrásai (ugyanazokban az oszlopokban),
  -- 3. sor hallgatás + eszközök, 4. sor lapok (bal) és bankok (jobb). Egyforma gombszélességek.
  local G2 = REF.GRN
  local LX = px + 18 * z                 -- sor-címke
  local C0 = px + 96 * z                 -- az első gomb-oszlop
  local CW, GP = 128 * z, 8 * z          -- gombszélesség, köz
  local bh = 30 * z
  local by = py + 52 * z
  local function col(i) return C0 + (i - 1) * (CW + GP) end
  local live = tr or REF.lis_on
  -- REF A
  f(13, true); txt(LX, by + 8 * z, "REF A", REF.CA[1], REF.CA[2], REF.CA[3])
  f(12, true)
  local yt = REF.lis_on and REF.lis_src == "browser"
  local am = REF.lis_on and REF.lis_src == "music"
  local afile = tr and not REF.lis_on and REF.file_name(tr) ~= nil
  local ain = tr and not REF.lis_on and not afile
  btn(col(1), by, CW, bh, "FILE…", afile, BLU, REF.load)
  btn(col(2), by, CW, bh, "INPUT…", ain, BLU, REF.load_input)
  btn(col(3), by, CW, bh, yt and "■ YOUTUBE" or "YOUTUBE", yt, BLU, function() if yt then REF.lis_stop() else REF.lis_start("browser") end end)
  btn(col(4), by, CW, bh, am and "■ APPLE MUSIC" or "APPLE MUSIC", am, BLU, function() if am then REF.lis_stop() else REF.lis_start("music") end end)
  btn(col(5), by, CW, bh, "FROM BANK…", REF.profile ~= nil, BLU, REF.profile_menu)
  if tr and not REF.lis_on then btn(col(6), by, 40 * z, bh, "✕", false, BLU, REF.remove) end
  -- REF B
  local byb = by + bh + 8 * z
  f(13, true); txt(LX, byb + 8 * z, "REF B", G2[1], G2[2], G2[3])
  f(12, true)
  btn(col(1), byb, CW, bh, "FILE…", REF.B.src == "file", G2, REF.B_loadfile)
  btn(col(2), byb, CW, bh, "INPUT…", REF.B.src == "input", G2, REF.B_input)
  btn(col(3), byb, CW, bh, REF.B.src == "browser" and "■ YOUTUBE" or "YOUTUBE", REF.B.src == "browser", G2,
    function() if REF.B.src == "browser" then REF.B_clear() else REF.B_listen("browser") end end)
  btn(col(4), byb, CW, bh, REF.B.src == "music" and "■ APPLE MUSIC" or "APPLE MUSIC", REF.B.src == "music", G2,
    function() if REF.B.src == "music" then REF.B_clear() else REF.B_listen("music") end end)
  btn(col(5), byb, CW, bh, "FROM BANK…", REF.B.src == "bank", G2, REF.B_bank)
  -- a live REF B (file / input / YouTube / Apple Music) can be saved to the reference bank like REF A
  local bx6 = col(6)
  if (REF.B_track() or REF.B_lis()) and bx6 + 96 * z <= px + pw - 18 * z then   -- only where it fits
    f(12, true)
    btn(bx6, byb, 96 * z, bh, "SAVE B…", false, G2, function() REF.save_profile(true) end)
    bx6 = bx6 + 96 * z + GP
  end
  if REF.B_on() then btn(bx6, byb, 40 * z, bh, "✕", false, G2, REF.B_clear) end
  do
    f(11, false)
    local nm = REF.B_name()
    if nm and REF.B_lis() and not REF.lis_alive_any() then nm = nm .. "  – starting Console Listener…"
    elseif nm and REF.B_lis() and (REF.lis.dB or {}).waiting then nm = nm .. "  – waiting: start playback" end
    txt(bx6 + 52 * z, byb + 9 * z, nm or "second source (other version / remaster)", nm and 0.80 or 0.55, nm and 0.92 or 0.55, nm and 0.80 or 0.53)
  end
  -- hallgatás + eszközök
  local byl = byb + bh + 14 * z
  f(13, true); txt(LX, byl + 8 * z, "LISTEN", 0.75, 0.76, 0.80)
  f(13, true)
  btn(col(1), byl, CW, bh, "MIX", REF.mode == "mix", REF.CM, function() REF.set_mode("mix") end)
  btn(col(2), byl, CW, bh, "REF A", REF.mode == "ref", REF.CA, function() REF.set_mode("ref") end)
  btn(col(3), byl, CW, bh, "REF B", REF.mode == "refb", G2, function() REF.set_mode("refb") end)
  f(12, true)
  local gain = REF.lis_on and REF.lis.gain or (tr and lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL")) or 0)
  btn(col(4), byl, CW, bh, string.format("MATCH %s dB", live and string.format("%+.1f", gain) or "–"), REF.match, BLU, function()
    REF.match = not REF.match
    reaper.SetExtState("Console", "ref_match", REF.match and "1" or "0", true)
    if not REF.match then
      if REF.lis_on then REF.lis.gain = 0; REF.lis_write() elseif tr then reaper.SetMediaTrackInfo_Value(tr, "D_VOL", 1) end
    end
  end)
  btn(col(5), byl, CW, bh, "RESET METERS", false, AMB, function() REF.reset(live and nil or 0) end)
  btn(col(6), byl, CW, bh, "AT CURSOR", false, AMB, REF.at_cursor)
  btn(col(7), byl, CW, bh, "MATCH ▾", false, AMB, REF.match_menu)
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, AMB, function() REF.open = false end)
  -- lapok (bal) + bankok (jobb)
  local by2 = byl + bh + 18 * z
  rgb(1, 1, 1, 0.06); rect(px + 18 * z, by2 - 9 * z, pw - 36 * z, math.max(1, z))
  f(12, true)
  REF.tab = REF.tab or "meters"
  local TW = 120 * z
  btn(LX, by2, TW, 28 * z, "METERS", REF.tab == "meters", BLU, function() REF.tab = "meters" end)
  btn(LX + (TW + GP), by2, TW, 28 * z, "ADVISOR", REF.tab == "advisor", BLU, function() REF.tab = "advisor" end)
  btn(LX + 2 * (TW + GP), by2, TW, 28 * z, "COMPARE", REF.tab == "compare", BLU, function() REF.tab = "compare" end)
  btn(LX + 3 * (TW + GP), by2, 44 * z, 28 * z, "?", REF.tab == "help", BLU, function() REF.tab = "help" end)
  local BW = 150 * z
  local rx = px + pw - 18 * z - 4 * BW - 3 * GP
  btn(rx, by2, BW, 28 * z, "SAVE REFERENCE…", false, AMB, REF.save_any)
  btn(rx + (BW + GP), by2, BW, 28 * z, "REF BANK ▾", false, AMB, REF.profile_menu)
  btn(rx + 2 * (BW + GP), by2, BW, 28 * z, "SAVE MIX…", false, AMB, REF.save_mix)
  btn(rx + 3 * (BW + GP), by2, BW, 28 * z, "MIX BANK ▾", false, AMB, REF.mix_menu)
  by = by2 + 2 * z
  if REF.tab == "compare" then
    REF.draw_compare(px + 18 * z, by + bh + 18 * z, pw - 36 * z, ph - (by + bh + 18 * z - py) - 40 * z, z, f, txt)
    if REF.msg ~= "" and reaper.time_precise() - REF.msg_t < 30 then
      f(12, true); txt(px + 18 * z, py + ph - 26 * z, REF.msg, 0.55, 0.95, 0.55)
    end
    return
  end
  if REF.tab == "help" then
    f(13, false)
    local lines = {
      "How it works:",
      "1.  LOAD a reference song (REFERENCE track, decoded by REAPER), INPUT… an audio input, YOUTUBE (the browser) or APPLE MUSIC (the Music app).",
      "2.  It plays straight to your audio outputs 1/2, NOT through the master processors.",
      "3.  Press play: MIX / REF switches between your mix and the reference at the same position (A/B).",
      "4.  LEVEL MATCH keeps the reference exactly as loud as your mix, so loudness cannot fool you.",
      "5.  Both sides are measured live: LUFS, true / sample peak, spectrum, phase and stereo width.",
      "6.  MATCH ▾ > Match master copies the reference's tone, density, loudness and peak level onto the Master Channel; Tone Match puts a ReaEQ with the difference in tone into the master inserts.",
    }
    lines[#lines + 1] = "7.  ADVISOR tells you what to change on which track, and shows live whether it is OK yet."
    lines[#lines + 1] = "8.  REFERENCE BANK stores the measurement of a song (artist + title); MIX BANK stores your mix balance / sound."
    lines[#lines + 1] = "9.  REF B: a second reference (file, YouTube, Apple Music or a saved one) – MIX / REF / REF B to switch, measured side by side."
    for i, l in ipairs(lines) do txt(px + 24 * z, by + bh + 14 * z + (i - 1) * 24 * z, l, 0.85, 0.85, 0.82) end
    return
  end
  if REF.tab == "advisor" then
    REF.draw_advice(px + 18 * z, by + bh + 18 * z, pw - 36 * z, ph - (by + bh + 18 * z - py) - 40 * z, z, f, txt)
    if REF.msg ~= "" and reaper.time_precise() - REF.msg_t < 30 then
      f(12, true); txt(px + 18 * z, py + ph - 26 * z, REF.msg, 0.55, 0.95, 0.55)
    end
    return
  end
  -- mérőtábla
  local ty = by + bh + 18 * z
  local hasB = REF.B_on()
  local cx1, cx2, cx3 = px + 18 * z, px + 180 * z, px + 270 * z
  local cx4 = px + 360 * z
  if not hasB then cx2, cx3 = px + 200 * z, px + 300 * z end
  f(12, true)
  txt(cx2, ty, "MIX", REF.CM[1], REF.CM[2], REF.CM[3]); txt(cx3, ty, "REF A", REF.CA[1], REF.CA[2], REF.CA[3])
  if hasB then txt(cx4, ty, "REF B", REF.GRN[1], REF.GRN[2], REF.GRN[3]) end
  local function v(slot, off, fmt, lo)
    local x0 = REF.g(slot, off)
    if not REF.measured(slot) or not x0 or (lo and x0 <= lo) then return "–" end
    return string.format(fmt, x0)
  end
  local rows = {
    { "Integrated", function(s) return v(s, 3, "%.1f LUFS", -70) end },
    { "Short-term", function(s) return v(s, 2, "%.1f LUFS", -70) end },
    { "Momentary",  function(s) return v(s, 1, "%.1f LUFS", -70) end },
    { "Short-term max", function(s) return v(s, 11, "%.1f LUFS", -70) end },
    { "True peak max", function(s) return v(s, 5, "%.1f dBTP", -90) end },
    { "Sample peak max", function(s) return v(s, 6, "%.1f dBFS", -90) end },
    { "PLR (TP – I)", function(s) local i, t = REF.g(s, 3), REF.g(s, 5); return REF.measured(s) and i > -70 and string.format("%.1f dB", t - i) or "–" end },
    { "Correlation", function(s) return v(s, 8, "%+.2f") end },
    { "Stereo width", function(s) return v(s, 10, "%.0f %%") end },
    { "Measured", function(s) if not REF.measured(s) then return "–" end; local t = REF.g(s, 4); return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60)) end },
  }
  f(12, false)
  for i, r in ipairs(rows) do
    local yy = ty + i * 22 * z
    if i % 2 == 0 then rgb(1, 1, 1, 0.04); rect(cx1 - 6 * z, yy - 3 * z, (hasB and 450 or 380) * z, 22 * z) end
    if hasB then f(11, false) end
    txt(cx1, yy, r[1], 0.70, 0.70, 0.68)
    txt(cx2, yy, r[2](0), REF.CM[1], REF.CM[2], REF.CM[3])
    txt(cx3, yy, r[3] and r[3](1) or r[2](1), REF.CA[1], REF.CA[2], REF.CA[3])
    if hasB then txt(cx4, yy, r[2](2), REF.GRN[1], REF.GRN[2], REF.GRN[3]) end
  end
  -- élő fázis / szélesség sávok
  local yy = ty + (#rows + 1) * 22 * z + 6 * z
  local function bar(y, label, val, lo, hi, col, mark)
    txt(cx1, y, label, 0.70, 0.70, 0.68)
    local bx, bw2, bh2 = cx2, 180 * z, 12 * z
    rgb(0.05, 0.05, 0.06); rect(bx, y + 2 * z, bw2, bh2)
    if mark then rgb(1, 1, 1, 0.25); rect(bx + bw2 * (mark - lo) / (hi - lo), y, 1, bh2 + 4 * z) end
    if not val then return end             -- nothing is heard now: an empty bar
    local t = math.max(0, math.min(1, (val - lo) / (hi - lo)))
    rgb(col[1], col[2], col[3]); rect(bx + bw2 * t - 2 * z, y + 2 * z, 4 * z, bh2)
  end
  f(11, false)
  bar(yy, "Phase (live) MIX", REF.live(0) and REF.g(0, 7), -1, 1, REF.CM, 0)
  bar(yy + 20 * z, "Phase (live) REF", REF.live(1) and REF.g(1, 7), -1, 1, REF.CA, 0)
  bar(yy + 44 * z, "Width (live) MIX", REF.live(0) and REF.g(0, 9), 0, 150, REF.CM, 100)
  bar(yy + 64 * z, "Width (live) REF", REF.live(1) and REF.g(1, 9), 0, 150, REF.CA, 100)
  if hasB then
    bar(yy + 84 * z, "Width (live) REF B", REF.live(2) and REF.g(2, 9), 0, 150, REF.GRN, 100)
    yy = yy + 20 * z
  end
  -- a referencia hangneme / tempója / üteme (fájl, bemenet, YouTube vagy Apple Music)
  do
    local ky = yy + 96 * z
    f(11, true); txt(cx1, ky, "REFERENCE KEY · TEMPO · METER", 0.561, 0.690, 0.800)
    f(12, true)
    local line
    if not REF.has_ref() then line = "–"
    elseif REF.profile then
      local p = REF.profile
      line = (p.key or p.bpm) and string.format("%s  ·  %s  ·  %s   (saved)", p.key or "–", p.bpm and string.format("%.1f BPM", p.bpm) or "–", p.meter or "–")
        or "– (not in this save: play the reference live and save it again)"
    elseif REF.lis_on and not REF.lis_alive() then line = "– (waiting for Console Listener)"
    else
      local r = REF.KT.analyze(0)
      if r.secs < 4 then line = string.format("analysing… %d / %d s (the result is fixed after %d s)", math.floor(r.secs), REF.KT.LOCK, REF.KT.LOCK)
      else
        line = string.format("%s  ·  %s  ·  %s", r.key and r.key.name or "–", r.bpm and string.format("%.1f BPM", r.bpm) or "–", r.meter or "–")
          .. (r.locked and "   (final)" or string.format("   (analysing… %d / %d s)", math.floor(r.secs), REF.KT.LOCK))
      end
    end
    txt(cx1, ky + 18 * z, line, 0.95, 0.95, 0.92)
  end
  -- spektrum
  local gx, gy = px + (hasB and 490 or 430) * z, by + bh + 18 * z
  local gw, gh = pw - (gx - px) - 18 * z, math.min(ph - (gy - py) - 80 * z, 380 * z)
  rgb(0.06, 0.06, 0.07); rect(gx, gy, gw, gh)
  f(11, true); txt(gx + 8 * z, gy + 6 * z, "SPECTRUM  (thick = song average, thin = live; both normalised to equal loudness)", 0.75, 0.75, 0.72)
  do -- jelmagyarázat: forrásonként saját szín
    local lg = { { "MIX", REF.CM }, { "REF A", REF.CA } }
    if hasB then lg[#lg + 1] = { "REF B", REF.GRN } end
    f(11, true)
    local lx = gx + gw - 8 * z
    for i = #lg, 1, -1 do
      local tw = gfx.measurestr(lg[i][1])
      lx = lx - tw
      txt(lx, gy + 26 * z, lg[i][1], lg[i][2][1], lg[i][2][2], lg[i][2][3])
      gfx.set(lg[i][2][1], lg[i][2][2], lg[i][2][3]); gfx.rect(lx - 18 * z, gy + 32 * z, 14 * z, math.max(2, 3 * z), 1)
      lx = lx - 30 * z
    end
  end
  local function fx2x(fq) return gx + gw * (math.log(fq / 20) / math.log(1000)) end
  local function db2y(db) return gy + gh * 0.5 - db * gh / 48 end
  f(10, false)
  for _, fq in ipairs({ 50, 100, 200, 500, 1000, 2000, 5000, 10000 }) do
    rgb(1, 1, 1, 0.08); rect(fx2x(fq), gy + 22 * z, 1, gh - 22 * z)
    txt(fx2x(fq) + 3 * z, gy + gh - 16 * z, fq >= 1000 and (fq / 1000 .. "k") or tostring(fq), 0.5, 0.5, 0.5)
  end
  for _, db in ipairs({ -12, 0, 12 }) do
    rgb(1, 1, 1, db == 0 and 0.18 or 0.07); rect(gx, db2y(db), gw, 1)
    txt(gx + 4 * z, db2y(db) - 14 * z, (db > 0 and "+" or "") .. db .. " dB", 0.5, 0.5, 0.5)
  end
  local function curve(vals, col, a, thick)
    local px0, py0
    for b = 1, 31 do
      local x1, y1 = fx2x(REF.BANDS[b]), db2y(math.max(-24, math.min(24, vals[b])))
      if px0 then
        rgb(col[1], col[2], col[3], a)
        for t = 0, thick - 1 do gfx.line(px0, py0 + t, x1, y1 + t, 1) end
      end
      px0, py0 = x1, y1
    end
  end
  if REF.live(0) then curve(REF.rel(0, 20), REF.CM, 0.45, 1) end
  if REF.live(1) then curve(REF.rel(1, 20), REF.CA, 0.45, 1) end
  if hasB and REF.live(2) then curve(REF.rel(2, 20), REF.GRN, 0.45, 1) end
  if REF.measured(0, 2) then curve(REF.rel(0, 60), REF.CM, 1, math.max(2, math.floor(2 * z))) end
  if REF.measured(1, 2) then curve(REF.rel(1, 60), REF.CA, 1, math.max(2, math.floor(2 * z))) end
  if hasB and REF.measured(2, 2) then curve(REF.rel(2, 60), REF.GRN, 1, math.max(2, math.floor(2 * z))) end
  -- különbség (REF – MIX) sávonként
  local dy = gy + gh + 14 * z
  local dh2 = math.min(60 * z, ph - (dy - py) - 30 * z)
  if dh2 > 20 * z and REF.measured(0, 2) and REF.measured(1, 2) then
    f(10, true); txt(gx, dy - 2 * z, "REF – MIX  (what MATCH corrects)", 0.7, 0.7, 0.68)
    local mr, rr = REF.rel(0, 60), REF.rel(1, 60)
    local mid = dy + 14 * z + dh2 / 2
    rgb(1, 1, 1, 0.15); rect(gx, mid, gw, 1)
    for b = 1, 31 do
      local d = math.max(-6, math.min(6, rr[b] - mr[b]))
      local bx = fx2x(REF.BANDS[b]) - 4 * z
      local hgt = d / 6 * dh2 / 2
      if d >= 0 then gfx.set(REF.CA[1], REF.CA[2], REF.CA[3], 0.8) else gfx.set(REF.CM[1], REF.CM[2], REF.CM[3], 0.8) end
      rect(bx, hgt >= 0 and mid - hgt or mid, 8 * z, math.abs(hgt))
    end
  end
  -- üzenet
  if REF.msg ~= "" and reaper.time_precise() - REF.msg_t < 30 then
    f(12, true); txt(px + 18 * z, py + ph - 26 * z, REF.msg, 0.55, 0.95, 0.55)
  end
end


-- ======================================================================= HANGNEM / TEMPÓ / ÜTEM FELISMERŐ
-- Console_KeyTempo.jsfx: slot 0 a referencián (REFERENCE sáv), slot 1 egy ötleten (a kijelölt sáv:
-- élőben játszott gitár / billentyű, vagy egy loop). A kiértékelés itt történik:
--   hangnem – Krumhansl–Kessler profilok korrelációja a 12 hangú kromával (24 hangnem)
--   tempó   – az onset-autokorreláció legerősebb periódusa 55–200 BPM között (120 BPM körül súlyozva)
--   ütem    – a hangsúly-autokorreláció 3 és 4 ütésnyi késleltetésnél (3/4 vagy 4/4)
REF.KT = { open = false, sel = {}, name = "Key/Tempo Detector" }
REF.KT.NOTES = { "C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" }
REF.KT.MAJ = { 6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88 }
REF.KT.MIN = { 6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17 }
function REF.KT.base(slot) return 6000 + slot * 800 end
function REF.KT.find(tr)
  if not (tr and reaper.ValidatePtr2(0, tr, "MediaTrack*")) then return -1 end
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
    if nm == REF.KT.name or nm:find("Console_KeyTempo", 1, true) or nm:find("Key / Tempo", 1, true) then return i end
  end
  return -1
end
function REF.KT.add(tr, slot)
  local i = REF.KT.find(tr)
  if i < 0 then
    for _, n in ipairs({ "JS:Console_KeyTempo.jsfx", "JS:Console_KeyTempo", "Console_KeyTempo.jsfx" }) do
      i = reaper.TrackFX_AddByName(tr, n, false, -1)
      if i and i >= 0 then reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", REF.KT.name); break end
    end
  end
  if i and i >= 0 then reaper.TrackFX_SetParam(tr, i, 0, slot); return i end
  return -1
end
function REF.KT.remove(tr)
  local i = REF.KT.find(tr)
  if i >= 0 then reaper.TrackFX_Delete(tr, i) end
end
-- Listener forrás alatt a REFERENCE sáv detektora ne írja felül a slot 0-t (bypass), utána vissza
function REF.KT.lis_bypass(on)
  local tr = REF.find()
  local i = REF.KT.find(tr)
  if i >= 0 then reaper.TrackFX_SetEnabled(tr, i, not on) end
end
function REF.KT.reset(slot)
  local b = REF.KT.base(slot)
  reaper.gmem_write(b + 799, reaper.gmem_read(b + 799) + 1)
end
function REF.KT.pearson(a, b)
  local ma, mb = 0, 0
  for i = 1, 12 do ma = ma + a[i]; mb = mb + b[i] end
  ma, mb = ma / 12, mb / 12
  local n, da, db = 0, 0, 0
  for i = 1, 12 do n = n + (a[i] - ma) * (b[i] - mb); da = da + (a[i] - ma) ^ 2; db = db + (b[i] - mb) ^ 2 end
  return (da > 0 and db > 0) and n / math.sqrt(da * db) or 0
end
function REF.KT.analyze_raw(slot)
  local K = REF.KT
  local b = K.base(slot)
  local secs = reaper.gmem_read(b + 2)
  local r = { secs = secs }
  -- hangnem
  local ch, sum = {}, 0
  for i = 1, 12 do ch[i] = reaper.gmem_read(b + 9 + i); sum = sum + ch[i] end
  r.chroma = ch
  if sum > 0 then
    local cands = {}
    for k = 0, 11 do
      local rot = {}
      for i = 1, 12 do rot[i] = ch[(i - 1 + k) % 12 + 1] end
      cands[#cands + 1] = { name = K.NOTES[k + 1] .. " major", c = K.pearson(rot, K.MAJ), root = k, mode = "major" }
      cands[#cands + 1] = { name = K.NOTES[k + 1] .. " minor", c = K.pearson(rot, K.MIN), root = k, mode = "minor" }
    end
    table.sort(cands, function(x, y) return x.c > y.c end)
    r.key, r.key2 = cands[1], cands[2]
    r.keyconf = math.max(0, math.min(1, (cands[1].c - cands[2].c) * 5 + (cands[1].c - 0.6) * 1.5))
  end
  -- tempó
  local fr = reaper.gmem_read(b + 1)
  local function acf(L) return reaper.gmem_read(b + 30 + L) end
  local function acfl(L) return reaper.gmem_read(b + 400 + L) end
  if fr > 0 and acf(0) > 0 and secs >= 4 then
    local best, bL, bs = -1e30, nil, 0
    local lo, hi = math.floor(60 * fr / 200), math.min(320, math.ceil(60 * fr / 55))
    for L = lo, hi do
      local bpm = 60 * fr / L
      local w = math.exp(-0.5 * (math.log(bpm / 120, 2) / 0.9) ^ 2)
      local s = acf(L) + (2 * L <= 320 and 0.5 * acf(2 * L) or 0)
      if s * w > best then best, bL, bs = s * w, L, s end
    end
    if bL then
      local d = 0
      if bL > lo and bL < 320 then
        local y0, y1, y2 = acf(bL - 1), acf(bL), acf(bL + 1)
        local den = y0 - 2 * y1 + y2
        if den ~= 0 then d = math.max(-0.5, math.min(0.5, 0.5 * (y0 - y2) / den)) end
      end
      r.bpm = 60 * fr / (bL + d)
      r.tempoconf = math.max(0, math.min(1, acf(bL) / acf(0) * 2.5))
      -- ütem: a hangsúly-autokorreláció 3T és 4T késleltetésnél
      local T = 60 * fr / r.bpm
      local function at(l) l = math.floor(l + 0.5); return l <= 320 and acfl(l) or nil end
      local a3, a4 = at(3 * T), at(4 * T)
      if (not a4) and r.bpm < 100 then a3, a4 = at(1.5 * T), at(2 * T) end   -- lassú tempónál fél ütemekkel
      if a3 and a4 and a4 ~= 0 then
        local q = a3 / a4
        if a4 < 0 and a3 > 0 then q = 9 end
        r.meter = q > 1.15 and "3/4" or "4/4"
        r.meterconf = math.max(0, math.min(1, math.abs(math.log(math.abs(q) + 1e-6)) * 1.5))
      end
    end
  end
  return r
end
-- stabilizálás: a nyers becslés másodpercenként többször is változhat (a dal különböző részein más
-- akkordok, tempó-oktávhibák). Szavazás exponenciálisan felejtő súlyokkal (~20 s emlékezet); a kijelzett
-- érték csak akkor vált, ha az új jelölt egyértelműen (15%-kal) erősebb. A tempó a jelenlegi értékhez
-- oktávra igazítva (fél / dupla tempó nem ugrik).
REF.KT.hist = {}
REF.KT.LOCK = 30          -- ennyi másodperc után rögzül az eredmény
function REF.KT.analyze(slot)
  local K = REF.KT
  local r = K.analyze_raw(slot)
  local h = K.hist[slot]
  local now = reaper.time_precise()
  if not h or r.secs < (h.secs or 0) - 1 then
    h = { secs = 0, t = 0, key = {}, bpm = {}, meter = {} }
    K.hist[slot] = h
  end
  h.secs = r.secs
  local function vote(tab, name, w)
    for k, v in pairs(tab) do tab[k] = v * 0.975 end
    tab[name] = (tab[name] or 0) + w
  end
  local function winner(tab, cur)
    local best, bv = nil, -1
    for k, v in pairs(tab) do if v > bv then best, bv = k, v end end
    if cur and tab[cur] and best ~= cur and bv < tab[cur] * 1.15 then return cur end
    return best
  end
  if not h.locked and now - h.t >= 0.5 and r.secs >= 4 then
    h.t = now
    if r.key then vote(h.key, r.key.name, 0.2 + (r.keyconf or 0)); h.keyobj = h.keyobj or {}; h.keyobj[r.key.name] = r.key end
    if r.bpm then
      local b = r.bpm
      if h.bpm_cur then
        while b > h.bpm_cur * 1.5 do b = b / 2 end
        while b < h.bpm_cur / 1.5 do b = b * 2 end
      end
      local bin = string.format("%.1f", math.floor(b * 2 + 0.5) / 2)
      vote(h.bpm, bin, 0.2 + (r.tempoconf or 0))
      h.bpm_sum = h.bpm_sum or {}
      local e = h.bpm_sum[bin] or { s = 0, n = 0 }
      e.s, e.n = e.s * 0.975 + b, e.n * 0.975 + 1; h.bpm_sum[bin] = e
    end
    if r.meter then vote(h.meter, r.meter, 0.2 + (r.meterconf or 0)) end
    h.key_cur = winner(h.key, h.key_cur)
    local bw = winner(h.bpm, h.bpm_bin)
    h.bpm_bin = bw
    if bw then local e = h.bpm_sum[bw]; h.bpm_cur = e and e.n > 0 and e.s / e.n or tonumber(bw) end
    h.meter_cur = winner(h.meter, h.meter_cur)
  end
  -- 30 másodperc után a vizsgálat lezárul: az eredmény rögzített, nem keresgél tovább
  if not h.locked and r.secs >= REF.KT.LOCK and (h.key_cur or h.bpm_cur) then h.locked = true end
  r.locked = h.locked
  -- a stabil értékek a nyers helyett
  if h.key_cur and h.keyobj and h.keyobj[h.key_cur] then r.key = h.keyobj[h.key_cur] end
  if h.bpm_cur then r.bpm = h.bpm_cur end
  if h.meter_cur then r.meter = h.meter_cur end
  return r
end

function REF.KT.project_info()
  local _, bpm, num, den = 0, 120, 4, 4
  if reaper.CountTempoTimeSigMarkers(0) > 0 then
    local _, _, _, _, b2, n2, d2 = reaper.GetTempoTimeSigMarker(0, 0)
    bpm = b2
    if n2 and n2 > 0 then num, den = n2, d2 end
  else
    bpm = reaper.Master_GetTempo()
    local n3, d3 = reaper.TimeMap_GetTimeSigAtTime(0, 0)
    num, den = n3 or 4, d3 or 4
  end
  local _, key = reaper.GetProjExtState(0, "Console", "key")
  return bpm, num, den, key
end
-- a projekt tempója / üteme / hangneme (a hangnem: projekt-jelölő "Key: …" az elején + ProjExtState)
function REF.KT.apply(bpm, meter, key)
  reaper.Undo_BeginBlock()
  local num, den
  if meter then num, den = meter:match("(%d+)/(%d+)"); num, den = tonumber(num), tonumber(den) end
  local cnt = reaper.CountTempoTimeSigMarkers(0)
  if cnt > 0 then
    local _, tp, mp, bp, b0, n0, d0, lin = reaper.GetTempoTimeSigMarker(0, 0)
    reaper.SetTempoTimeSigMarker(0, 0, tp, mp, bp, bpm or b0, num or n0, den or d0, lin)
  else
    reaper.AddTempoTimeSigMarker(0, 0, bpm or reaper.Master_GetTempo(), num or 0, den or 0, false)
  end
  if key then
    reaper.SetProjExtState(0, "Console", "key", key)
    -- a régi "Key:" jelölő törlése, új az elejére
    local i = 0
    while true do
      local ok, isrgn, pos, rend, name, idx = reaper.EnumProjectMarkers(i)
      if ok == 0 then break end
      if not isrgn and name:match("^Key:") then reaper.DeleteProjectMarker(0, idx, false) else i = i + 1 end
    end
    reaper.AddProjectMarker2(0, false, 0, 0, "Key: " .. key, -1, reaper.ColorToNative(255, 174, 46) | 0x1000000)
  end
  reaper.UpdateTimeline()
  reaper.Undo_EndBlock("Console: set project tempo / meter / key", -1)
end
-- ---------------------------------------------------------------- panel (transport: KEY·BPM)
function REF.KT.listen(want)
  local K = REF.KT
  local mt = reaper.GetMasterTrack(0)
  -- a Master is választható: a gombbal, vagy ha a Master van kijelölve
  local tr = want or (reaper.IsTrackSelected(mt) and mt) or reaper.GetSelectedTrack(0, 0)
  if not tr then reaper.MB("Select the track you play the idea on (guitar / keys / loop) first – or use LISTEN ON MASTER for the whole mix.", "Console – key / tempo", 0); return end
  if K.tr and K.tr ~= tr and reaper.ValidatePtr2(0, K.tr, "MediaTrack*") then K.remove(K.tr) end
  reaper.Undo_BeginBlock()
  local i = K.add(tr, 1)
  reaper.Undo_EndBlock("Console: key / tempo detector", -1)
  if i < 0 then
    reaper.MB("Console_KeyTempo.jsfx was not found in the REAPER Effects folder.\n\nRun Console_Install.lua again.", "Console – key / tempo", 0)
    return
  end
  K.tr = tr
  K.reset(1)
  K.choice = {}
end
function REF.KT.stop()
  local K = REF.KT
  if K.tr and reaper.ValidatePtr2(0, K.tr, "MediaTrack*") then
    reaper.Undo_BeginBlock(); K.remove(K.tr); reaper.Undo_EndBlock("Console: remove key / tempo detector", -1)
  end
  K.tr = nil
end
function REF.KT.draw(tbh)
  local K = REF.KT
  local W, Hh = gfx.w, gfx.h - tbh
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep
  tips = {}
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local z = math.max(RET(), math.min(1.6 * RET(), W / 1500))
  local pw, ph = math.min(W - 30, 900 * z), math.min(Hh - 24, 560 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  rgb(0.11, 0.11, 0.12); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b) rgb(r or 0.9, g or 0.9, b or 0.88); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local AMB, BLU = { ST.CA[1], ST.CA[2], ST.CA[3] }, { ST.CB[1], ST.CB[2], ST.CB[3] }
  local function btn(x, y, w, h, label, on, col, fn)
    local hov = gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(col[1], col[2], col[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, y, w, h)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    if fn then add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
    return x + w + 8 * z
  end
  f(18, true); txt(px + 18 * z, py + 14 * z, "KEY · TEMPO · METER", ST.CA[1], ST.CA[2], ST.CA[3])
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, AMB, function() K.open = false end)
  f(12, false)
  txt(px + 18 * z, py + 46 * z, (ST.LG.lang() == "hu" and "Játssz egy ötletet 15–30 másodpercig: gitár vagy billentyű élőben (bekapcsolt bemenet-monitorozással) vagy egy loop." or "Play an idea – guitar or keys live (input monitoring on), or a loop – for 15–30 seconds."), 0.75, 0.75, 0.72)
  txt(px + 18 * z, py + 66 * z, (ST.LG.lang() == "hu" and "A kijelölt sávot vagy a MASTERT (az egész mixet) hallgatja; a BEÁLLÍTÁSA gombok átviszik a hangnemet, a tempót és az ütemet a REAPER-be." or "Listens on the selected track or on the MASTER (the whole mix); APPLY sets the key, tempo and meter in REAPER."), 0.75, 0.75, 0.72)
  local sel = reaper.GetSelectedTrack(0, 0)
  local seln = sel and select(2, reaper.GetTrackName(sel)) or "–"
  local by = py + 96 * z
  f(12, true)
  local onm = K.tr ~= nil and K.tr == reaper.GetMasterTrack(0)
  local x = btn(px + 18 * z, by, 240 * z, 30 * z, (K.tr and not onm) and "LISTEN AGAIN (reset)" or "LISTEN ON SELECTED TRACK", K.tr ~= nil and not onm, AMB, function() K.listen() end)
  x = btn(x, by, 190 * z, 30 * z, onm and "MASTER AGAIN (reset)" or "LISTEN ON MASTER", onm, AMB, function() K.listen(reaper.GetMasterTrack(0)) end)
  if K.tr then x = btn(x, by, 90 * z, 30 * z, "STOP", false, AMB, K.stop) end
  f(12, false)
  local src = K.tr and reaper.ValidatePtr2(0, K.tr, "MediaTrack*") and (K.tr == reaper.GetMasterTrack(0) and "MASTER (the whole mix)" or select(2, reaper.GetTrackName(K.tr)))
  txt(x + 6 * z, by + 8 * z, src and ("Listening on: " .. src) or ("Selected track: " .. seln), src and 0.55 or 0.8, src and 0.95 or 0.8, src and 0.55 or 0.78)
  local pb, pn, pd, pk = K.project_info()
  f(11, false)
  txt(px + 18 * z, by + 40 * z, string.format("Project now: %.2f BPM · %d/%d · key %s", pb, pn, pd, (pk ~= "" and pk) or "–"), 0.65, 0.65, 0.63)
  if not K.tr then return end
  local r = K.analyze(1)
  K.choice = K.choice or {}
  local yy = by + 70 * z
  local col1 = px + 18 * z
  local function conf(x0, y0, c)
    local w0 = 140 * z
    rgb(0.05, 0.05, 0.06); rect(x0, y0, w0, 8 * z)
    local cc = c >= 0.6 and { 0.408, 0.745, 0.361 } or (c >= 0.3 and { 0.863, 0.722, 0.396 } or { 1.0, 0.35, 0.3 })
    rgb(cc[1], cc[2], cc[3]); rect(x0, y0, w0 * c, 8 * z)
  end
  if r.secs < 4 then
    f(14, false); txt(col1, yy, string.format("Listening… %d / %d s – play your idea. The analysis takes %d seconds, then the result is fixed.",
      math.floor(r.secs), REF.KT.LOCK, REF.KT.LOCK), 0.95, 0.8, 0.45)
    return
  end
  f(11, false)
  if r.locked then txt(col1, yy - 22 * z, (ST.LG.lang() == "hu" and "Az elemzés kész, az eredmény rögzítve. Új méréshez: ÚJRA (nulláról)." or "Analysis complete – result fixed. RESET / LISTEN AGAIN for a new measurement."), 0.55, 0.90, 0.55)
  else txt(col1, yy - 22 * z, string.format("Analysing… %d / %d s – the result is fixed after %d seconds.", math.floor(r.secs), REF.KT.LOCK, REF.KT.LOCK), 0.95, 0.8, 0.45) end
  -- HANGNEM
  local key = K.choice.key or (r.key and r.key.name)
  f(11, true); txt(col1, yy, ST.LG.lang() == "hu" and "HANGNEM" or "KEY", 0.7, 0.7, 0.68)
  f(30, true); txt(col1, yy + 16 * z, key or "–", 1.0, 0.85, 0.55)
  if r.key then
    conf(col1, yy + 60 * z, r.keyconf or 0)
    f(11, true)
    local alt = (K.choice.key == r.key2.name) and r.key.name or r.key2.name
    btn(col1, yy + 76 * z, 170 * z, 22 * z, "or " .. alt, false, AMB, function() K.choice.key = alt end)
  end
  -- TEMPÓ
  local c2 = col1 + 290 * z
  local bpm = r.bpm and r.bpm * (K.choice.mult or 1)
  f(11, true); txt(c2, yy, ST.LG.lang() == "hu" and "TEMPÓ" or "TEMPO", 0.7, 0.7, 0.68)
  f(30, true); txt(c2, yy + 16 * z, bpm and string.format("%.1f BPM", bpm) or "–", 1.0, 0.85, 0.55)
  if bpm then
    conf(c2, yy + 60 * z, r.tempoconf or 0)
    f(11, true)
    local xx = btn(c2, yy + 76 * z, 60 * z, 22 * z, "½ ×", false, AMB, function() K.choice.mult = (K.choice.mult or 1) / 2 end)
    xx = btn(xx, yy + 76 * z, 60 * z, 22 * z, "2 ×", false, AMB, function() K.choice.mult = (K.choice.mult or 1) * 2 end)
    btn(xx, yy + 76 * z, 70 * z, 22 * z, "round", K.choice.round, AMB, function() K.choice.round = not K.choice.round end)
    if K.choice.round then bpm = math.floor(bpm + 0.5) end
  end
  -- ÜTEM
  local c3 = c2 + 290 * z
  local meter = K.choice.meter or r.meter
  f(11, true); txt(c3, yy, ST.LG.lang() == "hu" and "ÜTEM" or "METER", 0.7, 0.7, 0.68)
  f(30, true); txt(c3, yy + 16 * z, meter or "–", 1.0, 0.85, 0.55)
  if meter then
    conf(c3, yy + 60 * z, r.meterconf or 0)
    f(11, true)
    local xx = c3
    for _, m in ipairs({ "4/4", "3/4", "6/8" }) do
      xx = btn(xx, yy + 76 * z, 56 * z, 22 * z, m, meter == m, BLU, function() K.choice.meter = m end)
    end
  end
  -- kroma
  local cy = yy + 120 * z
  f(10, true); txt(col1, cy, string.format("PITCH CLASSES  (analysed %d s)", math.floor(r.secs)), 0.7, 0.7, 0.68)
  local mx = 0
  for i = 1, 12 do mx = math.max(mx, r.chroma[i]) end
  local bw = (pw - 36 * z) / 12
  for i = 1, 12 do
    local h = mx > 0 and r.chroma[i] / mx * 70 * z or 0
    local inkey = false
    if r.key then
      local scale = (K.choice.key and K.choice.key:find("minor") or (not K.choice.key and r.key.mode == "minor")) and { 0, 2, 3, 5, 7, 8, 10 } or { 0, 2, 4, 5, 7, 9, 11 }
      local root = r.key.root
      if K.choice.key then for k = 1, 12 do if K.choice.key:match("^(%S+)") == K.NOTES[k] then root = k - 1 end end end
      for _, s2 in ipairs(scale) do if (root + s2) % 12 == i - 1 then inkey = true end end
    end
    if inkey then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) else rgb(0.35, 0.35, 0.37) end
    rect(col1 + (i - 1) * bw + 3 * z, cy + 90 * z - h, bw - 6 * z, h)
    f(10, true); txt(col1 + (i - 1) * bw + bw / 2 - 6 * z, cy + 94 * z, K.NOTES[i], 0.8, 0.8, 0.78)
  end
  -- ALKALMAZÁS
  local ay = py + ph - 46 * z
  f(12, true)
  local xx = col1
  xx = btn(xx, ay, 150 * z, 30 * z, "APPLY TEMPO", false, AMB, bpm and function() K.apply(bpm, nil, nil) end or nil)
  xx = btn(xx, ay, 150 * z, 30 * z, "APPLY METER", false, AMB, meter and function() K.apply(nil, meter, nil) end or nil)
  xx = btn(xx, ay, 140 * z, 30 * z, "APPLY KEY", false, AMB, key and function() K.apply(nil, nil, key) end or nil)
  btn(xx, ay, 200 * z, 30 * z, "APPLY ALL ▶", true, AMB, function()
    local msg = string.format("Set the project to:\n\n  Tempo: %s\n  Meter: %s\n  Key: %s\n\n"
      .. "(tempo / meter at the first tempo marker, the key as a 'Key:' marker at the start). One undo step.",
      bpm and string.format("%.2f BPM", bpm) or "–", meter or "–", key or "–")
    if reaper.MB(msg, "Console – key / tempo", 1) == 1 then K.apply(bpm, meter, key) end
  end)
end

ST.TB = dofile(dir .. "toolbar_lib.lua")
-- REAPER update next to IYLAV's: only a version that has passed IYLAV's
-- compatibility check (extras/reaper_compat.txt "ok"); the engine's daily check leaves it in ExtState rv_ok_new
function ST.rv_menu_item()
  local v = reaper.GetExtState("Console", "rv_ok_new")
  local run = (reaper.GetAppVersion() or ""):match("^(%d+%.%d+)") or "?"
  if v ~= "" and v ~= run then return "Install REAPER " .. v .. " now (checked with IYLAV; you have " .. run .. ")…" end
  return "#REAPER " .. run .. " – no checked newer version"
end
-- the person who approves the releases has this file; nobody else sees the menu item (the key itself is in his Keychain)
function ST.is_approver() return reaper.file_exists((os.getenv("HOME") or "") .. "/Reaper/Console/release/approver.txt") end
function ST.downloads()
  local id = reaper.AddRemoveReaScript(true, 0, dir .. "IYLAV - Downloads.lua", true)
  if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
end
function ST.approve_item()
  local w = reaper.GetExtState("Console", "upd_waiting")
  return "Approve an IYLAV release…" .. (w ~= "" and "  (waiting: " .. w .. ")" or "")
end
function ST.rv_install()
  local v = reaper.GetExtState("Console", "rv_ok_new")
  if v == "" then return end
  if reaper.MB("Install REAPER " .. v .. " now?\n\nIt has passed IYLAV AUDIO Extension's compatibility check. The official installer is downloaded from reaper.fm, "
      .. "REAPER quits (save your project when it asks), the new version replaces the old one and REAPER opens again.\n"
      .. "If anything goes wrong, the old REAPER stays. Log: ~/Reaper/Console/reaper_update.log", "IYLAV – REAPER update", 1) ~= 1 then return end
  reaper.ExecProcess('/usr/bin/nohup /bin/sh "' .. dir .. 'reaper_update.sh" ' .. v, -1)
  reaper.Main_OnCommand(40004, 0)
end
function ST.restart_ask(what)
  if reaper.MB(what .. "\n\nREAPER reads this at start. Restart REAPER now?", "IYLAV", 4) == 6 then
    reaper.ExecProcess('/usr/bin/nohup /bin/sh "' .. dir .. 'restart_reaper.sh"', -1)
    reaper.Main_OnCommand(40004, 0)
  end
end
-- ======================================================================= INFO (névjegy, technológiák, licenszek, online modulok)
ST.INFO = dofile(dir .. "info_lib.lua")
ST.INF = { open = false, tab = 1, scroll = 0 }
function ST.INF.draw(tbh)
  local P, D = ST.INF, ST.INFO
  local W, Hh = gfx.w, gfx.h - tbh
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep
  tips = {}
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local z = math.max(RET(), math.min(1.6 * RET(), W / 1500))
  local pw, ph = math.min(W - 30, 1000 * z), math.min(Hh - 24, 640 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  rgb(0.11, 0.11, 0.12); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b, a) rgb(r or 0.9, g or 0.9, b or 0.88, a); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local function btn(x, y, w, h, label, on, fn)
    local hov = fn and gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, y, w, h)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    if fn then add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
    return x + w + 8 * z
  end
  local function wrap(t, w)
    local out, line = {}, ""
    local function push_word(word)
      while gfx.measurestr(word) > w and #word > 1 do   -- szóköz nélküli hosszú szó (URL, útvonal): karakterenként törjük
        local n = 1
        while n < #word and gfx.measurestr(word:sub(1, utf8.offset(word, n + 1) - 1)) <= w do n = n + 1 end
        local cut = utf8.offset(word, n) - 1
        if cut < 1 then cut = utf8.offset(word, 2) - 1 end
        out[#out + 1] = word:sub(1, cut); word = word:sub(cut + 1)
      end
      return word
    end
    for word in t:gmatch("%S+") do
      local tryl = line == "" and word or (line .. " " .. word)
      if gfx.measurestr(tryl) > w then
        if line ~= "" then out[#out + 1] = line end
        line = push_word(word)
      else line = tryl end
    end
    out[#out + 1] = line
    return out
  end
  f(18, true); txt(px + 18 * z, py + 14 * z, "INFO", ST.CA[1], ST.CA[2], ST.CA[3])
  local fv = io.open(dir .. "VERSION"); local ver = fv and fv:read("l") or "?"; if fv then fv:close() end
  f(12, false); txt(px + 18 * z + 70 * z, py + 19 * z, "IYLAV AUDIO – Extension for REAPER " .. ver, 0.7, 0.7, 0.68)
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, function() P.open = false end)
  local x, ly = px + 18 * z, py + 52 * z
  f(12, true)
  for i, pg in ipairs(D.PAGES) do
    x = btn(x, ly, gfx.measurestr(pg[1]) + 30 * z, 28 * z, pg[1], P.tab == i, function() P.tab = i; P.scroll = 0 end)
  end
  -- tartalom (tördelve)
  local cx, cy, cw2 = px + 22 * z, ly + 42 * z, pw - 56 * z
  local ch = py + ph - 16 * z - cy
  local rows = {}
  for _, it in ipairs(D.PAGES[P.tab][2]) do
    if type(it) == "table" and it[1] == "h" then
      f(14, true); rows[#rows + 1] = { "gap" }
      for _, l in ipairs(wrap(it[2], cw2)) do rows[#rows + 1] = { "h", l } end
    elseif type(it) == "table" and it[1] == "sub" then
      f(12, true); rows[#rows + 1] = { "gap" }
      for _, l in ipairs(wrap(it[2], cw2)) do rows[#rows + 1] = { "sub", l } end
    elseif type(it) == "table" and it[1] == "dt" then
      -- név a bal oszlopban, leírás jobbra tördelve; bejegyzések között kis térköz
      local tw = math.min(190 * z, cw2 * 0.3)
      f(12, true); local tl = wrap(it[2], tw - 10 * z)
      f(12, false); local dl = wrap(it[3], cw2 - tw)
      for k = 1, math.max(#tl, #dl) do rows[#rows + 1] = { "dt", tl[k], dl[k], tw } end
      rows[#rows + 1] = { "small" }
    elseif type(it) == "table" and it[1] == "net" then
      f(12, false)
      for k, l in ipairs(wrap(it[3], cw2 - 110 * z)) do rows[#rows + 1] = { "net", l, k == 1 and it[2] or nil } end
      rows[#rows + 1] = { "small" }
    elseif type(it) == "table" and it[1] == "link" then
      f(12, true)
      local ul = wrap("↗ " .. it[2], cw2 - 24 * z)
      for k, l in ipairs(ul) do rows[#rows + 1] = { "link", l, nil, it[2] } end
      if it[3] then f(11, false); for _, l in ipairs(wrap(it[3], cw2 - 40 * z)) do rows[#rows + 1] = { "note", l } end end
    elseif it == "" then rows[#rows + 1] = { "gap" }
    else
      f(12, false)
      for _, l in ipairs(wrap(it, cw2)) do rows[#rows + 1] = { "t", l } end
    end
  end
  local lh = 19 * z
  local vis = math.floor(ch / lh)
  P.scroll = math.max(0, math.min(P.scroll, math.max(0, #rows - vis)))
  add_hit(cx, cy, cx + cw2, cy + ch, { type = "btn", click = function() end,
    wheel = function(d) P.scroll = math.max(0, math.min(math.max(0, #rows - vis), P.scroll - d * 3)) end })
  local y = cy
  for i = P.scroll + 1, math.min(#rows, P.scroll + vis) do
    local r = rows[i]
    if r[1] == "h" then f(14, true); txt(cx, y, r[2], 1.0, 0.85, 0.55)
    elseif r[1] == "sub" then f(12, true); txt(cx, y, r[2], 0.62, 0.64, 0.68)
    elseif r[1] == "t" then f(12, false); txt(cx, y, r[2], 0.88, 0.88, 0.85)
    elseif r[1] == "dt" then
      if r[2] then f(12, true); txt(cx, y, r[2], 0.97, 0.97, 0.95) end
      if r[3] then f(12, false); txt(cx + r[4], y, r[3], 0.80, 0.80, 0.78) end
    elseif r[1] == "note" then f(11, false); txt(cx + 40 * z, y + 1 * z, r[2], 0.6, 0.6, 0.58)
    elseif r[1] == "link" then
      f(12, true)
      local lw = gfx.measurestr(r[2])
      local hov = gfx.mouse_x >= cx + 24 * z and gfx.mouse_x <= cx + 24 * z + lw and gfx.mouse_y >= y and gfx.mouse_y <= y + lh
      txt(cx + 24 * z, y, r[2], hov and 0.75 or 0.45, hov and 0.88 or 0.7, 1.0)
      rgb(0.561, 0.690, 0.800, hov and 1 or 0.5); rect(cx + 24 * z, y + lh - 4 * z, lw, 1)
      local url = r[4]
      add_hit(cx + 24 * z, y, cx + 24 * z + lw, y + lh, { type = "btn", click = function() ST.PLL.open_url(url) end })
    elseif r[1] == "net" then
      if r[3] then
        local col = r[3] == "ONLINE" and { 0.886, 0.376, 0.290 } or (r[3] == "OFFLINE" and { 0.45, 0.85, 0.45 } or { 0.561, 0.690, 0.800 })
        f(10, true)
        local tw = gfx.measurestr(r[3])
        rgb(col[1], col[2], col[3], 0.18); rect(cx, y, tw + 14 * z, lh - 3 * z)
        txt(cx + 7 * z, y + 2 * z, r[3], col[1], col[2], col[3])
      end
      f(12, false); txt(cx + 110 * z, y, r[2], 0.88, 0.88, 0.85)
    end
    y = y + ((r[1] == "gap" or r[1] == "small") and lh * 0.5 or lh)
  end
  if #rows > vis then
    local bh = math.max(20 * z, ch * vis / #rows)
    local by = cy + (ch - bh) * P.scroll / math.max(1, #rows - vis)
    rgb(ST.CA[1], ST.CA[2], ST.CA[3], 0.6); rect(px + pw - 20 * z, by, 3 * z, bh)
  end
end

-- ======================================================================= MIX PRESETS (preset-böngésző)
ST.MXP = { open = false, tab = reaper.GetExtState("Console", "mxp_tab") ~= "" and reaper.GetExtState("Console", "mxp_tab") or "artist", q = "", scroll = 0 }
-- új előadó / mérnök: a legközelebbi meglévő hangzás másolata a saját fájlba + kérés a hangolt változathoz
function ST.mxp_copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do if k ~= "reverb" and k ~= "delay" and k ~= "pkg" and k ~= "user" then o[k] = ST.mxp_copy(v) end end
  return o
end
function ST.MXP.my_load() local t = PR.load_tbl(PR.MY_FILE); t.artists = t.artists or {}; t.engineers = t.engineers or {}; t.pending = t.pending or {}; return t end
ST.MXP.prune_t = reaper.time_precise()
function ST.MXP.my_save(t)
  reaper.RecursiveCreateDirectory(REF.DIR, 0)
  local f = io.open(PR.MY_FILE, "w"); if not f then reaper.MB("Could not write " .. PR.MY_FILE, "MIX PRESETS", 0) return false end
  f:write("-- IYLAV: your own artist / engineer presets (made in the MIX PRESETS window)\nreturn " .. REF.ser(t) .. "\n"); f:close()
  PR = dofile(dir .. "preset_lib.lua"); PR.L = L   -- a presetek újraépítése, azonnal használható
  return true
end
-- a request whose preset already exists (in the package or your own list) is done: take it off the pending list,
-- otherwise the Console keeps asking GitHub every two minutes for something that has already arrived
function ST.MXP.prune_pending()
  local my = PR.load_tbl(PR.MY_FILE)
  if not (my and my.pending and #my.pending > 0) then return end
  local have = {}
  for _, e in ipairs(PR.ARTISTS or {}) do have["artist:" .. tostring(e[1]):lower()] = true end
  for _, e in ipairs(PR.ENG_PROFILES or {}) do have["engineer:" .. tostring(e[1]):lower()] = true end
  local keep, done = {}, {}
  for _, q in ipairs(my.pending) do
    if have[(q.kind or "artist") .. ":" .. tostring(q[1]):lower()] then done[#done + 1] = q[1] else keep[#keep + 1] = q end
  end
  if #done == 0 then return end
  my.pending = keep
  local f = io.open(PR.MY_FILE, "w")
  if f then f:write("-- IYLAV: your own artist / engineer presets (made in the MIX PRESETS window)\nreturn " .. REF.ser(my) .. "\n"); f:close() end
  for _, nm in ipairs(done) do ST.MXP.request("artist", nm, nil, "arrived – request closed", "done") end
end
function ST.MXP.request(kind, name, base, desc, what)
  local f = io.open(REF.DIR .. "/preset_requests.txt", "a")
  if f then f:write(string.format("%s | %s | %s | %s | closest: %s | %s\n", os.date("%Y-%m-%d %H:%M"), what or "new", kind, name, base or "-", desc or "")); f:close() end
end
function ST.MXP.add(eng)
  local kind = eng and "engineer" or "artist"
  -- genres and mix styles only (2026-12-18): no artist, band or engineer names
  local ok, v = reaper.GetUserInputs("New " .. (eng and "mix style" or "genre"), 2, (eng and "Mix style" or "Genre") .. " (no artist or engineer names):,Sound in a few words (optional):,extrawidth=260", ",")
  if not ok then return end
  local name, desc = v:match("^(.-),(.*)$")
  name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return end
  local list = eng and PR.ENG_PROFILES or PR.ARTISTS
  for _, e in ipairs(list) do if e[1]:lower() == name:lower() then reaper.MB("'" .. PR.style(e[1]) .. "' is already in the list.", "MIX PRESETS", 0) return end end
  local my = ST.MXP.my_load()
  my.pending = my.pending or {}
  for _, q in ipairs(my.pending) do if q[1]:lower() == name:lower() and q.kind == kind then reaper.MB("'" .. q[1] .. "' is already requested.", "MIX PRESETS", 0) return end end
  desc = (desc or ""):gsub("^%s+", ""):gsub("%s+$", "")
  table.insert(my.pending, { name, kind = kind, note = desc ~= "" and desc or nil, date = os.date("%Y-%m-%d") })
  if ST.MXP.my_save(my) then
    ST.MXP.request(kind, name, nil, desc)
    ST.MXP.q = ""
    reaper.MB("'" .. name .. "' is requested.\n\nThe finished " .. (eng and "mix style" or "genre") .. " preset "
      .. "arrives with an update. Until then it is listed as PENDING.", "MIX PRESETS", 0)
  end
end
-- függő kérés törlése / átnevezése
function ST.MXP.pending_edit(kind, name, newname)
  local my = ST.MXP.my_load()
  for i, q in ipairs(my.pending or {}) do
    if q[1] == name and q.kind == kind then
      if newname then q[1] = newname else table.remove(my.pending, i) end
      ST.MXP.request(kind, newname or name, nil, newname and ("renamed from " .. name) or "", newname and "rename" or "cancel")
      return ST.MXP.my_save(my)
    end
  end
end
function ST.MXP.pending_rows(kind, rows_, list)
  local have = {}
  for _, e in ipairs(list) do have[e[1]:lower()] = true end
  local pos = 0
  for _, q in ipairs(ST.MXP.my_load().pending or {}) do
    if q.kind == kind and not have[q[1]:lower()] then
      pos = pos + 1
      table.insert(rows_, pos, { PR.style(q[1]), "PENDING – requested " .. (q.date or "") .. (q.note and ("  ·  " .. q.note) or "") .. "  ·  arrives with an update",
        false, "PENDING", nil,
        function() if reaper.MB("Cancel the request for '" .. PR.style(q[1]) .. "'?", "MIX PRESETS", 1) == 1 then ST.MXP.pending_edit(kind, q[1]) end end,
        function()
          local ok, v = reaper.GetUserInputs("Rename request", 1, "Name:,extrawidth=200", q[1])
          if ok and v:match("%S") and v ~= q[1] then ST.MXP.pending_edit(kind, q[1], v) end
        end })
    end
  end
end
function ST.MXP.my_edit(eng, name, newname)
  local my = ST.MXP.my_load()
  local l = eng and my.engineers or my.artists
  for i, e in ipairs(l) do
    if e[1] == name then
      if newname then e[1] = newname; if eng then e[2] = newname:match("(%S+)%s*$") or newname end
      else table.remove(l, i) end
      ST.MXP.request(eng and "engineer" or "artist", newname or name, nil, newname and ("renamed from " .. name) or "", newname and "rename" or "delete")
      return ST.MXP.my_save(my)
    end
  end
end
function ST.MXP.my_buttons(eng, e)
  if not e.user then return nil, nil end
  local kind = eng and "engineer" or "artist"
  return function()
    if reaper.MB("Delete your " .. kind .. " preset '" .. PR.style(e[1]) .. "'?", "MIX PRESETS", 1) == 1 then ST.MXP.my_edit(eng, e[1]) end
  end, function()
    local ok, v = reaper.GetUserInputs("Rename " .. kind, 1, "Name:,extrawidth=200", e[1])
    if ok and v:match("%S") and v ~= e[1] then ST.MXP.my_edit(eng, e[1], v) end
  end
end
-- a csomag új presetjei (extras/added_presets.lua) újraindítás nélkül: ha a fájl változik, újraépítjük a presetlistát
function ST.MXP.watch()
  local now = reaper.time_precise()
  if ST.MXP.wt and now - ST.MXP.wt < 2 then return end
  ST.MXP.wt = now
  local f = io.open(dir .. "extras/added_presets.lua", "r"); local sig = f and f:read("a") or ""; if f then f:close() end
  if ST.MXP.sig == nil then ST.MXP.sig = sig return end
  if sig == ST.MXP.sig then return end
  ST.MXP.sig = sig
  PR = dofile(dir .. "preset_lib.lua"); PR.L = L
  -- teljesült kérések: kivesszük a függők közül
  local my = ST.MXP.my_load()
  local new, keep = {}, {}
  for _, q in ipairs(my.pending) do
    local list = q.kind == "engineer" and PR.ENGINEERS or PR.ARTISTS
    local found = false
    for _, e in ipairs(list) do if e[1]:lower() == q[1]:lower() then found = true end end
    if found then new[#new + 1] = q[1] else keep[#keep + 1] = q end
  end
  if #new > 0 then
    my.pending = keep
    local fo = io.open(PR.MY_FILE, "w")
    if fo then fo:write("-- IYLAV: your own artist / engineer presets (made in the MIX PRESETS window)\nreturn " .. REF.ser(my) .. "\n"); fo:close() end
    REF.say("New preset ready: " .. table.concat(new, ", ") .. " (MIX PRESETS)")
    ST.MXP.ready = table.concat(new, ", ")
  end
end
function ST.MXP.key(c)
  local P = ST.MXP
  if c == 27 then if P.q ~= "" then P.q = "" else P.open = false end return 0
  elseif c == 8 then P.q = P.q:gsub("[%z\1-\127\194-\244][\128-\191]*$", ""); P.scroll = 0 return 0 end
  local ch
  if c >= 32 and c < 127 then ch = string.char(c)
  elseif (c >> 24) == 0x75 then ch = utf8.char(c & 0xFFFFFF)
  elseif c >= 160 and c < 0x110000 then ch = utf8.char(c) end
  if ch then P.q = P.q .. ch; P.scroll = 0 return 0 end
  return c
end
-- ---------------------------------------------------------------- MIX ADVISOR window (advisor_lib.lua does the checks)
ST.ADV = ST.ADV or { open = false, list = {}, scroll = 0 }
function ST.ADV.scan()
  ST.ADV.lib = ST.ADV.lib or dofile(dir .. "advisor_lib.lua")
  local ok, list, measured = pcall(ST.ADV.lib.scan, { L = L, G = G, M = M, ST = ST, ART = ART, REF = REF, PR = PR, input_state = input_state })
  if not ok then list = { { sev = 3, cat = "ADVISOR", en = "The advisor stopped: " .. tostring(list), hu = "A tanácsadó megállt: " .. tostring(list) } } end
  ST.ADV.list, ST.ADV.measured, ST.ADV.t = list, measured, os.date("%H:%M:%S")
  ST.ADV.scroll = 0
end
function ST.ADV.draw(tbh)
  local A_ = ST.ADV
  -- follow a running master CALIBRATE (started from the advisor's MASTER row): rescan on phase change and every 2 s
  if ST.CAL then
    local ph, now = ST.CAL.phase, reaper.time_precise()
    if ph ~= A_.cal_phase or (ph == "measure" and now - (A_.cal_t or 0) > 2) then
      A_.cal_phase, A_.cal_t = ph, now
      local sc = A_.scroll; ST.ADV.scan(); A_.scroll = sc
    end
  end
  local hu = ST.LG and ST.LG.lang() == "hu"
  local W, Hh = gfx.w, gfx.h - tbh
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep; tips = {}
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local z = math.max(RET(), math.min(1.6 * RET(), W / 1500))
  local pw, ph = math.min(W - 30, 1000 * z), math.min(Hh - 24, 640 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  rgb(0.11, 0.11, 0.12); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b, a) rgb(r or 0.9, g or 0.9, b or 0.88, a); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local function btn(x, y, w, h, label, on, fn)
    local hov = fn and gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, y, w, h)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93, fn and 1 or 0.4) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    if fn then add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
    return x - 8 * z
  end
  -- word wrap into lines of at most w pixels
  local function wrap(t, w)
    local lines, cur = {}, ""
    for word in t:gmatch("%S+") do
      local try = cur == "" and word or (cur .. " " .. word)
      if gfx.measurestr(try) > w and cur ~= "" then lines[#lines + 1] = cur; cur = word else cur = try end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    return lines
  end
  f(18, true); txt(px + 18 * z, py + 14 * z, "MIX ADVISOR", ST.CA[1], ST.CA[2], ST.CA[3])
  local n3, n2, n1 = 0, 0, 0
  for _, it in ipairs(A_.list) do if it.sev == 3 then n3 = n3 + 1 elseif it.sev == 2 then n2 = n2 + 1 else n1 = n1 + 1 end end
  f(12, true)
  txt(px + 18 * z + 150 * z, py + 19 * z, string.format(hu and "%d hiba · %d figyelmeztetés · %d tipp   (%s)" or "%d problems · %d warnings · %d tips   (%s)", n3, n2, n1, A_.t or ""), 0.7, 0.72, 0.76)
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, function() A_.open = false end)
  local rw = gfx.measurestr("RESCAN") + 24 * z
  btn(px + pw - cw - rw - 20 * z, py + 10 * z, rw, 26 * z, "RESCAN", false, function() ST.ADV.scan() end)
  -- the technical faults in one undo step; mixing tips are a matter of taste, each has its own APPLY
  -- (per-channel AUTO runs through AUTO ALL, window-opening rows are left out)
  local nfix = 0
  for _, it in ipairs(A_.list) do if it.fix and it.tech and not it.auto and not it.nav then nfix = nfix + 1 end end
  local al = (hu and "TECHNIKAI HIBÁK JAVÍTÁSA" or "FIX TECHNICAL FAULTS") .. string.format(" (%d)", nfix)
  local aw = gfx.measurestr(al) + 24 * z
  btn(px + pw - cw - rw - aw - 28 * z, py + 10 * z, aw, 26 * z, al, false, nfix > 0 and function()
    reaper.Undo_BeginBlock()
    for _, it in ipairs(A_.list) do if it.fix and it.tech and not it.auto and not it.nav then pcall(it.fix) end end
    reaper.Undo_EndBlock("Console: mix advisor – technical faults", -1)
    ST.ADV.scan()
  end or nil)
  -- the list
  local lx, ly, lw, lh = px + 18 * z, py + 50 * z, pw - 36 * z, ph - 70 * z
  local y = ly - A_.scroll
  -- the scroll area is registered BEFORE the rows: the hits are searched newest first, so the rows' APPLY / SHOW keys
  -- win
  add_hit(lx, ly, lx + lw, ly + lh, { type = "btn", click = function() end,
    wheel = function(d) A_.scroll = math.max(0, math.min(math.max(0, (A_.total or 0) - lh), A_.scroll - d * 40 * z)) end })
  f(12, false)
  local SEV = { [3] = { 1.0, 0.42, 0.35 }, [2] = { 0.863, 0.722, 0.396 }, [1] = { 0.561, 0.690, 0.800 } }
  local total = 0
  for _, it in ipairs(A_.list) do
    local lines = wrap(hu and it.hu or it.en, lw - 420 * z)
    local rh = math.max(40 * z, (#lines * 16 + 12) * z)
    if y + rh > ly and y < ly + lh then
      local c = SEV[it.sev] or SEV[1]
      rgb(0.15, 0.15, 0.17); rect(lx, math.max(ly, y), lw, math.min(rh - 4 * z, ly + lh - math.max(ly, y)))
      rgb(c[1], c[2], c[3]); rect(lx, math.max(ly, y), 4 * z, math.min(rh - 4 * z, ly + lh - math.max(ly, y)))
      if y >= ly and y + rh <= ly + lh + 2 then
        f(11, true); txt(lx + 12 * z, y + 5 * z, it.cat or "", c[1], c[2], c[3])
        f(10, false); txt(lx + 12 * z, y + 20 * z, it.tech and (hu and "technikai" or "technical") or (hu and "ízlés dolga" or "matter of taste"), 0.6, 0.62, 0.66)
        f(12, false)
        for k, ln in ipairs(lines) do txt(lx + 120 * z, y + (5 + (k - 1) * 16) * z, ln, 0.90, 0.90, 0.88) end
        f(11, true)
        local bx = lx + lw - 10 * z
        if it.fix then
          local lab = (hu and "ALKALMAZ: " or "APPLY: ") .. (hu and it.fixlabel[2] or it.fixlabel[1])
          local bw = gfx.measurestr(lab) + 20 * z
          bx = btn(bx - bw, y + 4 * z, bw, 22 * z, lab, false, function()
            reaper.Undo_BeginBlock(); pcall(it.fix); reaper.Undo_EndBlock("Console: mix advisor – " .. (it.cat or ""), -1)
            ST.ADV.scan()
          end)
        end
        if it.tr and reaper.ValidatePtr2(0, it.tr, "MediaTrack*") then
          local lab = hu and "MUTASD" or "SHOW"
          local bw = gfx.measurestr(lab) + 20 * z
          btn(bx - bw, y + 4 * z, bw, 22 * z, lab, false, function()
            reaper.SetOnlyTrackSelected(it.tr); reaper.Main_OnCommand(40913, 0); A_.open = false
          end)
        end
      end
    end
    y = y + rh; total = total + rh
  end
  if #A_.list == 0 then f(14, true); txt(lx, ly + 10 * z, hu and "Nem találtam semmit, amin javítani kellene. 👍" or "Nothing to improve found. 👍", 0.45, 0.85, 0.55) end
  A_.total = total
  f(11, false)
  txt(lx, py + ph - 18 * z, hu and "Lejátszás közben mér: játszd le a dal leghangosabb részét, majd ÚJRA. Minden ALKALMAZ egy visszavonási lépés (Cmd+Z)."
    or "Levels are measured while playing: play the loudest part of the song, then RESCAN. Every APPLY is one undo step (Cmd+Z).", 0.6, 0.62, 0.66)
end
ST.SNG = dofile(dir .. "song_lib.lua").init({ REF = REF, M = M, EQS = ST.eqs() })   -- a preset from a song (1.101.407)
function ST.MXP.draw(tbh)
  local P = ST.MXP
  local W, Hh = gfx.w, gfx.h - tbh
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep
  tips = {}
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local z = math.max(RET(), math.min(1.6 * RET(), W / 1500))
  local pw, ph = math.min(W - 30, 1000 * z), math.min(Hh - 24, 640 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  rgb(0.11, 0.11, 0.12); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  -- smaller text in the browser
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor((sz < 18 and sz * 0.9 or sz) * z + 0.5), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b, a) rgb(r or 0.9, g or 0.9, b or 0.88, a); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local function fit(t, w)
    if gfx.measurestr(t) <= w then return t end
    while #t > 1 and gfx.measurestr(t .. "…") > w do t = t:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
    return t .. "…"
  end
  local AMB = { ST.CA[1], ST.CA[2], ST.CA[3] }
  local function btn(x, y, w, h, label, on, fn)
    local hov = fn and gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(AMB[1], AMB[2], AMB[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, y, w, h)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93, fn and 1 or 0.4) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    if fn then add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
    return x + w + 8 * z
  end
  f(18, true); txt(px + 18 * z, py + 14 * z, "MIX PRESETS", ST.CA[1], ST.CA[2], ST.CA[3])
  if ST.MXP.ready then f(12, true); txt(px + 18 * z + gfx.measurestr("MIX PRESETS") * 1.6, py + 18 * z, "✓ New preset ready: " .. ST.MXP.ready, 0.45, 0.85, 0.45) end
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, function() P.open = false end)
  local lx, ly = px + 18 * z, py + 52 * z
  local tabs = { { "artist", "GENRE" }, { "engineer", "MIX STYLE" }, { "song", ST.SNG.tr("FROM A SONG", "DALBÓL") }, { "ref", "REF BANK" }, { "mix", "MIX BANK" } }   -- 2026-12-18: no artist / engineer presets
  f(12, true)
  local x = lx
  for _, t in ipairs(tabs) do
    x = btn(x, ly, gfx.measurestr(t[2]) + 30 * z, 28 * z, t[2], P.tab == t[1], function()
      P.tab = t[1]; P.scroll = 0; reaper.SetExtState("Console", "mxp_tab", t[1], true) end)
  end
  local sx, sw = x + 10 * z, px + pw - 18 * z - (x + 10 * z)
  rgb(0.05, 0.05, 0.06); rect(sx, ly, sw, 28 * z)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3], 0.6); rect(sx, ly + 28 * z - 2, sw, 2)
  f(13, false)
  local blink = (math.floor(reaper.time_precise() * 2) % 2 == 0) and "|" or ""
  if P.q == "" then txt(sx + 10 * z, ly + 6 * z, (ST.LG.lang() == "hu" and "Írj ide a kereséshez…" or "Type to search…"), 0.5, 0.5, 0.48) else txt(sx + 10 * z, ly + 6 * z, P.q .. blink, 1, 1, 1) end

  -- tételek: { title, sub, cur, act_label, act, del }
  local rows_ = {}
  local _, ca = reaper.GetProjExtState(0, "Console", "artist")
  local _, ce = reaper.GetProjExtState(0, "Console", "engineer")
  if P.tab == "artist" then
    for _, a in ipairs(PR.ARTISTS) do
      local del, ren = ST.MXP.my_buttons(false, a)
      rows_[#rows_ + 1] = { PR.style(a[1]), (a.user and ((ST.LG.lang() == "hu" and "Saját presetem – ebből indult: " or "Your preset – started from ") .. (a.base or "?") .. (a.note and ("  ·  " .. a.note) or "") .. (ST.LG.lang() == "hu" and "  ·  kérésre hangolva" or "  ·  tuned version on request"))
        or (a.pkg and ((ST.LG.lang() == "hu" and "Új" or "New") .. (a.note and ("  ·  " .. a.note) or "")) or (a.about and a.about[ST.LG.lang() == "hu" and 2 or 1]) or (ST.LG.lang() == "hu" and "Kiinduló hangzás minden sávra, a buszokra, a küldésekre és a masterre" or "Starting sound on every track, buses, sends and master"))),
        a[1] == ca, "APPLY", function() ART.confirm_apply(a[1], false) end, del, ren }
    end
    ST.MXP.pending_rows("artist", rows_, PR.ARTISTS)
  elseif P.tab == "engineer" then
    for _, e in ipairs(PR.ENGINEERS) do
      local del, ren = ST.MXP.my_buttons(true, e)
      rows_[#rows_ + 1] = { PR.style(e[1]), (e.user and ((ST.LG.lang() == "hu" and "Saját presetem – ebből indult: " or "Your preset – started from ") .. (e.base or "?") .. (e.note and ("  ·  " .. e.note) or "") .. (ST.LG.lang() == "hu" and "  ·  kérésre hangolva" or "  ·  tuned version on request"))
        or (type(e[2]) == "string" and e[2] or (ST.LG.lang() == "hu" and "Csatorna-, zengető- és visszhang-presetek ebben a keverési stílusban" or "Channel, reverb and delay presets in this mix style"))), e[1] == ce, "APPLY", function() ART.confirm_apply(e[1], true) end, del, ren }
    end
    ST.MXP.pending_rows("engineer", rows_, PR.ENGINEERS)
  elseif P.tab == "song" then
    local SG = ST.SNG
    local cur = SG.has() and SG.cur().name
    for i, p in ipairs(SG.load()) do
      rows_[#rows_ + 1] = { p.name, string.format("%s  ·  %.1f LUFS  ·  %s %d %%", p.date or "", p.I or 0, SG.tr("width", "szélesség"), math.floor((p.width or 0) + 0.5)),
        cur == p.name, (SG.phase == "mix" and SG.want and SG.want.name == p.name) and SG.tr("PLAY…", "JÁTSZD…") or "APPLY", function() SG.apply(p) end,
        function()
          local bank = SG.load()
          if bank[i] and reaper.MB(SG.tr("Delete the preset '", "Törlöd ezt a presetet: '") .. bank[i].name .. "'?", "MIX PRESETS", 1) == 1 then table.remove(bank, i); SG.save_all(bank) end
        end,
        function()
          local bank = SG.load()
          if not bank[i] then return end
          local ok, v = reaper.GetUserInputs(SG.tr("Rename preset", "Preset átnevezése"), 1, SG.tr("Name:", "Név:") .. ",extrawidth=200,separator=\n", bank[i].name)
          if ok and v:match("%S") then bank[i].name = v; SG.save_all(bank) end
        end }
    end
  elseif P.tab == "ref" then
    local live = REF.lis_on and ("Live: " .. (REF.lis_src == "music" and "Apple Music" or "browser / YouTube") .. " (Console Listener)") or ("Live reference track" .. (REF.find() and "" or " (none loaded)"))
    rows_[#rows_ + 1] = { live, (ST.LG.lang() == "hu" and "Összehasonlítás azzal, ami éppen szól" or "Compare against what is playing now"), REF.profile == nil, "USE", function() REF.profile = nil; REF.say("Using the live reference.") end }
    for ri, p in ipairs(REF.bank_load("reference_bank.lua")) do
      local cur = REF.profile and REF.profile.artist == p.artist and REF.profile.title == p.title and REF.profile.src == p.src
      rows_[#rows_ + 1] = { p.artist .. " – " .. p.title, string.format("%s%s  ·  %.1f LUFS  ·  %.1f dBTP", p.coll and p.coll ~= "" and ("★ " .. p.coll .. "  ·  ") or "", REF.src_name(p.src), p.I or 0, p.TP or 0), cur,
        "USE", function() REF.profile = p; REF.open = true; REF.tab = "meters"; P.open = false; REF.say("Reference: " .. p.artist .. " – " .. p.title .. " (saved measurement)") end,
        function()
          local bank = REF.bank_load("reference_bank.lua")
          local b = bank[ri]
          if b and reaper.MB("Delete the reference '" .. b.artist .. " – " .. b.title .. "'?", "MIX PRESETS", 1) == 1 then
            table.remove(bank, ri); REF.bank_save("reference_bank.lua", bank)
            if cur then REF.profile = nil end
          end
        end,
        function()
          local bank = REF.bank_load("reference_bank.lua")
          local b = bank[ri]; if not b then return end
          local ok, v = reaper.GetUserInputs("Rename reference", 3, "Artist:,Title:,Collection:,extrawidth=200",
            (b.artist or ""):gsub(",", ";") .. "," .. (b.title or ""):gsub(",", ";") .. "," .. (b.coll or ""):gsub(",", ";"))
          if not ok then return end
          local na, nt, nc = v:match("^(.-),(.-),(.*)$")
          if not na or (na == "" and nt == "") then return end
          b.artist, b.title, b.coll = na, nt, nc ~= "" and nc or nil
          REF.bank_save("reference_bank.lua", bank)
          if cur then REF.profile = b end
          -- a mix-bankban erre a referenciára mutató hivatkozások is az új nevet kapják
          local old = p.artist .. " – " .. p.title
          local mb, ch = REF.bank_load("mix_bank.lua"), false
          for _, m in ipairs(mb) do if m.ref == old then m.ref = na .. " – " .. nt; ch = true end end
          if ch then REF.bank_save("mix_bank.lua", mb) end
        end }
    end
  else
    for i, s2 in ipairs(REF.bank_load("mix_bank.lua")) do
      rows_[#rows_ + 1] = { s2.name, string.format("%s%s%s", s2.full and "full sound" or "balance", s2.date and ("  ·  " .. s2.date) or "", s2.ref and ("  ·  ref: " .. s2.ref) or ""), false,
        "RECALL", function() REF.recall_ask(s2) end,
        function()
          local bank = REF.bank_load("mix_bank.lua")
          if bank[i] and reaper.MB("Delete the mix preset '" .. bank[i].name .. "'?", "MIX PRESETS", 1) == 1 then table.remove(bank, i); REF.bank_save("mix_bank.lua", bank) end
        end,
        function()
          local bank = REF.bank_load("mix_bank.lua")
          if not bank[i] then return end
          local ok, v = reaper.GetUserInputs("Rename mix preset", 1, "Name:,extrawidth=200", bank[i].name)
          if ok and v:match("%S") then bank[i].name = v; REF.bank_save("mix_bank.lua", bank) end
        end }
    end
  end
  local q = P.q:lower()
  local items = {}
  for _, r in ipairs(rows_) do if q == "" or (r[1] .. " " .. r[2]):lower():find(q, 1, true) then items[#items + 1] = r end end
  local listy = ly + 40 * z
  local rowh = 34 * z
  local foot = (P.tab == "song" and 84 or 50) * z
  local rows = math.max(1, math.floor((py + ph - foot - listy) / rowh))
  P.scroll = math.max(0, math.min(P.scroll, math.max(0, #items - rows)))
  local lw = pw - 36 * z
  rgb(0.08, 0.08, 0.09); rect(lx, listy, lw, rows * rowh)
  add_hit(lx, listy, lx + lw, listy + rows * rowh, { type = "btn", click = function() end,
    wheel = function(d) P.scroll = math.max(0, math.min(math.max(0, #items - rows), P.scroll - d * 3)) end })
  for i = 1, rows do
    local r = items[P.scroll + i]
    if not r then break end
    local y = listy + (i - 1) * rowh
    if r[3] then rgb(0.30, 0.22, 0.08); rect(lx, y, lw, rowh) elseif i % 2 == 0 then rgb(1, 1, 1, 0.025); rect(lx, y, lw, rowh) end
    f(13, true); txt(lx + 12 * z, y + 4 * z, fit((r[3] and "● " or "") .. r[1], lw - 260 * z), r[3] and 1.0 or 0.95, r[3] and 0.85 or 0.95, r[3] and 0.55 or 0.93)
    f(10, false); txt(lx + 12 * z, y + 20 * z, fit(r[2], lw - 260 * z), 0.55, 0.55, 0.53)
    f(11, true)
    local bx = lx + lw - (110 + (r[7] and 98 or 0) + (r[6] and 48 or 0)) * z
    bx = btn(bx, y + 5 * z, 100 * z, rowh - 10 * z, r[4], false, r[5])
    if r[7] then bx = btn(bx - 2 * z, y + 5 * z, 90 * z, rowh - 10 * z, "RENAME", false, r[7]) end
    if r[6] then btn(bx - 2 * z, y + 5 * z, 40 * z, rowh - 10 * z, "✕", false, r[6]) end
    if r[6] then add_tip(bx - 2 * z, y + 5 * z, bx + 38 * z, y + rowh - 5 * z, HELP_COL, { "Delete", "Removes this entry from the bank (asks first)." }, true) end
  end
  if #items == 0 then f(12, false); txt(lx + 14 * z, listy + 14 * z, P.tab == "mix" and (ST.LG.lang() == "hu" and "Még nincs mentett mix: lent a MOSTANI MIX MENTÉSE… gomb." or "No saved mixes yet: SAVE CURRENT MIX below.") or (P.tab == "ref" and (ST.LG.lang() == "hu" and "Még nincs mentett referencia." or "No saved references yet.") or (P.tab == "song" and P.q == "") and ST.SNG.tr("No presets yet: choose where to play the song, below.", "Még nincs preset: válaszd ki lent, hol szóljon a dal.") or "Nothing matches."), 0.7, 0.7, 0.68) end
  -- alsó sor
  local fy = py + ph - foot + 10 * z
  f(11, true)
  if P.tab == "song" then
    ST.song_foot({ btn = btn, f = f, txt = txt, fit = fit, lx = lx, lw = lw, fy = fy, z = z })
  elseif P.tab == "ref" then
    local x2 = btn(lx, fy, 200 * z, 28 * z, "SAVE LIVE REFERENCE…", false, function() REF.save_any() end)
    if REF.B_track() or REF.B_lis() then x2 = btn(x2, fy, 150 * z, 28 * z, "SAVE LIVE B…", false, function() REF.save_profile(true) end) end
    btn(x2, fy, 230 * z, 28 * z, "SAVE MY MIX MEASUREMENT…", false, function() REF.save_profile("mix") end)
  elseif P.tab == "mix" then
    btn(lx, fy, 180 * z, 28 * z, "SAVE CURRENT MIX…", false, function() REF.save_mix() end)
  else
    local x2 = btn(lx, fy, 170 * z, 28 * z, P.tab == "artist" and "+ NEW GENRE…" or "+ NEW MIX STYLE…", false, function() ST.MXP.add(P.tab == "engineer") end)
    f(10, false); txt(x2 + 6 * z, fy + 8 * z, ST.LG.lang() == "hu" and "Az ALKALMAZ felülírja a mostani beállításokat – egy visszavonási lépés (Cmd+Z)." or "APPLY overwrites the current settings – one undo step (Cmd+Z).", 0.55, 0.55, 0.53)
  end
end

-- FROM A SONG: the two rows under the list – what is happening, and the keys for it
function ST.song_foot(U)
  local SG, z, lx, fy, btn = ST.SNG, U.z, U.lx, U.fy, U.btn
  local tr = SG.tr
  local y2 = fy + 34 * z
  local function tip(x0, x1, y, t, a) add_tip(x0, y, x1, y + 28 * z, HELP_COL, { t, a }, true) end
  local function status(t, warn) U.f(11, false); U.txt(lx, fy + 7 * z, U.fit(t, U.lw), warn and 1 or 0.85, warn and 0.6 or 0.88, warn and 0.4 or 0.9) end
  if SG.phase == "song" then
    local s_, enough = math.floor(SG.secs()), SG.secs() >= SG.MIN
    local h = SG.hears()
    status((SG.warn and SG.msg) or (s_ < 1 and tr("Start the song – its sound comes through the Console Listener.", "Indítsd el a dalt – a hangja a Console Listeneren át szól.")
      or string.format(tr("Listening: %d:%02d%s%s", "Hallgatom: %d:%02d%s%s"), s_ // 60, s_ % 60, h and ("  ·  " .. h) or "",
        enough and tr("  ·  enough to save, the whole song is best", "  ·  már menthető, de az egész dal a legjobb") or tr("  ·  at least 10 seconds", "  ·  legalább 10 másodperc"))), SG.warn)
    U.f(11, true)
    local x = btn(lx, y2, 190 * z, 28 * z, tr("SAVE AS A PRESET…", "MENTÉS PRESETNEK…"), enough, enough and function() SG.keep() end or nil)
    if SG.own then
      local x1 = x
      x = btn(x, y2, 130 * z, 28 * z, tr("START AGAIN", "ELÖLRŐL"), false, function() SG.again() end)
      tip(x1, x, y2, "START AGAIN", tr("Measures from here on – use it when an advert or another song was playing.", "Innentől mér újra – reklám vagy másik dal után nyomd meg."))
    end
    btn(x, y2, 100 * z, 28 * z, tr("CANCEL", "MÉGSE"), false, function() SG.cancel() end)
    return
  end
  if SG.phase == "mix" then
    status(string.format(tr("Now play YOUR MIX (the loud part is best): %d of %d seconds", "Most játszd le A SAJÁT MIXEDET (a hangos rész a legjobb): %d / %d másodperc"), math.min(SG.MIN, math.floor(SG.mix_secs())), SG.MIN))
    U.f(11, true)
    btn(lx, y2, 100 * z, 28 * z, tr("CANCEL", "MÉGSE"), false, function() SG.cancel() end)
    return
  end
  status(SG.msg or tr("Type a performer and a song, play it, and IYLAV makes a preset of its sound: tone and density.",
    "Írd be az előadót és a dalt, játszd le, és az IYLAV presetet készít a hangzásából: hangszín és sűrűség."), SG.msg and SG.warn)
  U.f(11, true)
  local x = btn(lx, y2, 150 * z, 28 * z, "+ APPLE MUSIC…", false, function() SG.warn = nil; SG.start("music") end)
  tip(lx, x, y2, tr("A PRESET FROM A SONG", "PRESET EGY DALBÓL"), tr("Opens the search in the Music app. You start the song, IYLAV only measures it.", "Megnyitja a keresést a Zene appban. A dalt te indítod, az IYLAV csak méri."))
  local x1 = x
  x = btn(x, y2, 120 * z, 28 * z, "+ YOUTUBE…", false, function() SG.warn = nil; SG.start("browser") end)
  tip(x1, x, y2, tr("A PRESET FROM A SONG", "PRESET EGY DALBÓL"), tr("Opens the search in your browser. You start the song, IYLAV only measures it.", "Megnyitja a keresést a böngészőben. A dalt te indítod, az IYLAV csak méri."))
  if SG.has() then
    local on, c = SG.on(), SG.cur()
    x = x + 16 * z
    x1 = x
    for _, k in ipairs({ 25, 50, 75, 100 }) do x = btn(x, y2, 52 * z, 28 * z, k .. " %", c.k == k, function() SG.strength(k) end) end
    tip(x1, x, y2, tr("STRENGTH", "ERŐSSÉG"), tr("How far the mix goes towards the song. 50 % is a good start.", "Mennyire közelítsen a mix a dalhoz. Az 50 % jó kiindulás."))
    x = x + 8 * z
    x1 = x
    x = btn(x, y2, 60 * z, 28 * z, on and "ON" or "OFF", on, function() SG.enable(not SG.on()) end)
    tip(x1, x, y2, "ON / OFF", tr("Compare your mix with and without the preset, at about the same loudness.", "Hasonlítsd össze a mixedet a presettel és nélküle, nagyjából azonos hangerőn."))
    x1 = x
    x = btn(x, y2, 90 * z, 28 * z, tr("REMOVE", "LEVÉTEL"), false, function() SG.remove() end)
    tip(x1, x, y2, tr("REMOVE", "LEVÉTEL"), tr("Takes Song Tone, Song Glue and Song Width out of the master.", "Kiveszi a masterből a Song Tone, Song Glue és Song Width betéteket."))
  end
end

-- ======================================================================= installed REAPER / IYLAV plug-ins
ST.PLL = dofile(dir .. "plugins_lib.lua")
ST.PLG = { open = false }
function ST.PLG.key(c) return c end
function ST.PLG.draw() ST.PLG.open = false end

-- ======================================================================= PROJECTS (projekt-indító)
ST.PL = dofile(dir .. "projects_lib.lua")
ST.PRJ = { open = false, tab = reaper.GetExtState("Console", "prj_tab") ~= "" and reaper.GetExtState("Console", "prj_tab") or "recent",
  q = "", sel = 1, scroll = 0, focus = true }
function ST.PRJ.items()
  local P, L = ST.PRJ, ST.PL
  local list
  if P.tab == "recent" then
    if not P.recent_t or reaper.time_precise() - P.recent_t > 3 then P.recent_c, P.recent_t = L.recent(), reaper.time_precise() end
    list = P.recent_c
  elseif P.tab == "favs" then
    list = {}
    for _, path in pairs(L.favs()) do list[#list + 1] = { path = path, name = L.strip_ext(L.basename(path)) } end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
  elseif P.tab == "templates" then
    if not P.tpl_c or reaper.time_precise() - P.tpl_t > 10 then P.tpl_c, P.tpl_t = L.templates(), reaper.time_precise() end
    list = P.tpl_c
  else
    list = L.folders()
  end
  return L.filter(L.alive(list), P.q)
end
-- billentyűk a panelen (keresés, ↑↓, Enter); visszaad 0-t, ha elnyelte
function ST.PRJ.key(c)
  local P, L = ST.PRJ, ST.PL
  local items = P.view or {}
  local cmd = (gfx.mouse_cap & 4) == 4
  if c == 27 then
    if P.q ~= "" then P.q = "" else P.open = false end
    return 0
  elseif c == 13 then
    local it = items[P.sel]
    if it then
      if P.tab == "templates" then L.open_template(it.path, cmd) else L.open(it.path, cmd) end
      P.open = false
    end
    return 0
  elseif c == 30064 then P.sel = math.max(1, P.sel - 1); P.follow = true return 0
  elseif c == 1685026670 then P.sel = math.min(#items, P.sel + 1); P.follow = true return 0
  elseif c == 8 then P.q = P.q:gsub("[%z\1-\127\194-\244][\128-\191]*$", ""); P.sel, P.scroll = 1, 0 return 0
  elseif c == 6 then P.focus = true return 0
  end
  local ch
  if c >= 32 and c < 127 then ch = string.char(c)
  elseif (c >> 24) == 0x75 then ch = utf8.char(c & 0xFFFFFF)
  elseif c >= 160 and c < 0x110000 then ch = utf8.char(c) end
  if ch then P.q = P.q .. ch; P.sel, P.scroll = 1, 0 return 0 end
  return c
end
function ST.PRJ.draw(tbh)
  local P, L = ST.PRJ, ST.PL
  local W, Hh = gfx.w, gfx.h - tbh
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep
  tips = {}
  L.scan_step(0.008)
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local z = math.max(RET(), math.min(1.6 * RET(), W / 1500))
  local pw, ph = math.min(W - 30, 1100 * z), math.min(Hh - 24, 640 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  rgb(0.11, 0.11, 0.12); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b, a) rgb(r or 0.9, g or 0.9, b or 0.88, a); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local function fit(t, w)
    if gfx.measurestr(t) <= w then return t end
    while #t > 1 and gfx.measurestr(t .. "…") > w do t = t:gsub("[%z\1-\127\194-\244][\128-\191]*$", "") end
    return t .. "…"
  end
  local AMB = { ST.CA[1], ST.CA[2], ST.CA[3] }
  local function btn(x, y, w, h, label, on, fn)
    local hov = fn and gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(AMB[1], AMB[2], AMB[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, y, w, h)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93, fn and 1 or 0.4) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    if fn then add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
    return x + w + 8 * z
  end
  f(18, true); txt(px + 18 * z, py + 14 * z, "PROJECTS", ST.CA[1], ST.CA[2], ST.CA[3])
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, function() P.open = false end)

  -- fülek
  local lx, ly = px + 18 * z, py + 52 * z
  local tabs = { { "recent", "RECENT" }, { "favs", "★ FAVOURITES" }, { "templates", "TEMPLATES" }, { "folders", "FOLDERS" } }
  f(12, true)
  local x = lx
  for _, t in ipairs(tabs) do
    x = btn(x, ly, gfx.measurestr(t[2]) + 28 * z, 28 * z, t[2], P.tab == t[1], function()
      P.tab = t[1]; P.sel, P.scroll = 1, 0; reaper.SetExtState("Console", "prj_tab", t[1], true) end)
  end
  -- keresőmező
  local sx, sw = x + 10 * z, px + pw - 18 * z - (x + 10 * z)
  rgb(0.05, 0.05, 0.06); rect(sx, ly, sw, 28 * z)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3], 0.6); rect(sx, ly + 28 * z - 2, sw, 2)
  f(13, false)
  local blink = (math.floor(reaper.time_precise() * 2) % 2 == 0) and "|" or ""
  if P.q == "" then txt(sx + 10 * z, ly + 6 * z, (ST.LG.lang() == "hu" and "Írj ide a kereséshez…" or "Type to search…") , 0.5, 0.5, 0.48) else txt(sx + 10 * z, ly + 6 * z, P.q .. blink, 1, 1, 1) end
  if P.q ~= "" then btn(sx + sw - 26 * z, ly + 3 * z, 22 * z, 22 * z, "✕", false, function() P.q = ""; P.sel = 1 end) end

  -- lista
  local items = ST.PRJ.items()
  P.view = items
  if P.sel > #items then P.sel = math.max(1, #items) end
  local listx, listy = lx, ly + 40 * z
  local listw = pw * 0.56
  local rowh = 30 * z
  local foot = 48 * z
  local listh = ph - (listy - py) - foot
  local rows = math.max(1, math.floor(listh / rowh))
  if P.follow then
    if P.sel < P.scroll + 1 then P.scroll = P.sel - 1 elseif P.sel > P.scroll + rows then P.scroll = P.sel - rows end
    P.follow = false
  end
  P.scroll = math.max(0, math.min(P.scroll, math.max(0, #items - rows)))
  rgb(0.08, 0.08, 0.09); rect(listx, listy, listw, rows * rowh)
  add_hit(listx, listy, listx + listw, listy + rows * rowh, { type = "btn", click = function() end,
    wheel = function(d) P.scroll = math.max(0, math.min(math.max(0, #items - rows), P.scroll - d * 3)) end })
  local favs = L.favs()
  local lastsec
  for i = 1, rows do
    local idx = P.scroll + i
    local it = items[idx]
    if not it then break end
    local y = listy + (i - 1) * rowh
    local on = idx == P.sel
    local hov = gfx.mouse_x >= listx and gfx.mouse_x < listx + listw and gfx.mouse_y >= y and gfx.mouse_y < y + rowh
    if on then rgb(0.30, 0.22, 0.08) elseif hov then rgb(0.16, 0.16, 0.17) end
    if on or hov then rect(listx, y, listw, rowh) end
    local isfav = favs[(it.path):lower()] ~= nil or favs[it.path] ~= nil
    f(13, true)
    txt(listx + 10 * z, y + 3 * z, isfav and "★" or "·", isfav and 1.0 or 0.4, isfav and 0.75 or 0.4, isfav and 0.25 or 0.4)
    local nm = fit(it.name, listw * 0.48)
    txt(listx + 30 * z, y + 3 * z, nm, on and 1.0 or 0.92, on and 0.85 or 0.92, on and 0.55 or 0.9)
    f(10, false)
    local sub = it.section or L.dirname(it.path):gsub("^" .. (os.getenv("HOME") or "~"):gsub("%p", "%%%0"), "~")
    txt(listx + 30 * z, y + 17 * z, fit(sub, listw * 0.9), 0.55, 0.55, 0.53)
    add_hit(listx, y, listx + listw, y + rowh, { type = "btn",
      click = function()
        local now = reaper.time_precise()
        if P.last_click == idx and now - (P.last_t or 0) < 0.4 then
          if P.tab == "templates" then L.open_template(it.path, false) else L.open(it.path, false) end
          P.open = false
        end
        P.sel, P.last_click, P.last_t = idx, idx, now
      end,
      wheel = function(d) P.scroll = math.max(0, math.min(math.max(0, #items - rows), P.scroll - d * 3)) end })
  end
  f(11, false)
  if #items == 0 then
    local msg = P.q ~= "" and "Nothing matches the search."
      or (P.tab == "favs" and "No favourites yet: select a project and press ★ FAVOURITE."
      or (P.tab == "folders" and (#L.roots() == 0 and "Add a folder where you keep your projects (+ ADD FOLDER)." or (L.scan.busy and "Scanning…" or "No projects found in your folders."))
      or (P.tab == "templates" and "No project templates yet (File > Project templates > Save project as template)." or "No recent projects.")))
    txt(listx + 14 * z, listy + 14 * z, msg, 0.7, 0.7, 0.68)
  end
  if #items > rows then
    local bh = math.max(20 * z, rows * rowh * rows / #items)
    local by = listy + (rows * rowh - bh) * P.scroll / math.max(1, #items - rows)
    rgb(ST.CA[1], ST.CA[2], ST.CA[3], 0.6); rect(listx + listw - 4 * z, by, 3 * z, bh)
  end
  txt(listx, listy + rows * rowh + 6 * z, #items .. (#items == 1 and " project" or " projects")
    .. (L.scan.busy and string.format("  ·  scanning folders (%d)…", L.scan.dirs or 0) or ""), 0.55, 0.55, 0.53)

  -- részletek
  local dx, dy = listx + listw + 18 * z, listy
  local dw = px + pw - 18 * z - dx
  local it = items[P.sel]
  if it then
    local d = L.details(it.path)
    f(17, true); txt(dx, dy, fit(it.name, dw), 1.0, 0.85, 0.55)
    f(10, false); txt(dx, dy + 24 * z, fit(L.dirname(it.path), dw), 0.6, 0.6, 0.58)
    local yy = dy + 48 * z
    local function row(k, v) if v and v ~= "" then f(11, true); txt(dx, yy, k, 0.65, 0.65, 0.63); f(12, false); txt(dx + 92 * z, yy, v, 0.92, 0.92, 0.9); yy = yy + 20 * z end end
    if not d.ok then
      f(12, false); txt(dx, yy, (ST.LG.lang() == "hu" and "A fájl hiányzik (áthelyezték, vagy nincs csatlakoztatva a meghajtó)." or "The file is missing (moved or on a disconnected drive)."), 1.0, 0.6, 0.4); yy = yy + 24 * z
    else
      row("MODIFIED", L.fmt_date(d.mtime))
      row("TEMPO", d.bpm and (string.format("%.2f", d.bpm):gsub("%.?0+$", "") .. " BPM" .. (d.num and ("   " .. d.num .. "/" .. d.den) or "")))
      row("TRACKS", tostring(d.tracks) .. (d.items and ("   ·   " .. d.items .. (d.items == 1 and " item" or " items")) or ""))
      row("SAMPLE RATE", d.srate and (d.srate / 1000 .. " kHz"))
      row("FILE SIZE", L.fmt_size(d.size))
      if d.names and #d.names > 0 then
        yy = yy + 6 * z
        f(11, true); txt(dx, yy, "TRACKS", 0.65, 0.65, 0.63); yy = yy + 18 * z
        f(11, false)
        local colw = dw / 2
        local maxr = math.max(1, math.floor((py + ph - foot - 60 * z - yy) / (16 * z)))
        for k, nm in ipairs(d.names) do
          local col = (k - 1) // maxr
          if col > 1 then break end
          txt(dx + col * colw, yy + ((k - 1) % maxr) * 16 * z, fit(nm, colw - 8 * z), 0.85, 0.85, 0.83)
        end
      end
    end
    -- gombok
    local by = py + ph - foot - 40 * z
    f(12, true)
    local bx = dx
    if P.tab == "templates" then
      bx = btn(bx, by, 170 * z, 32 * z, "▶  NEW FROM TEMPLATE", d.ok, d.ok and function() L.open_template(it.path, false); P.open = false end or nil)
      bx = btn(bx, by, 110 * z, 32 * z, "IN NEW TAB", false, d.ok and function() L.open_template(it.path, true); P.open = false end or nil)
      btn(bx, by, 120 * z, 32 * z, "EDIT TEMPLATE", false, d.ok and function() L.open(it.path, false); P.open = false end or nil)
    else
      bx = btn(bx, by, 110 * z, 32 * z, "▶  OPEN", d.ok, d.ok and function() L.open(it.path, false); P.open = false end or nil)
      bx = btn(bx, by, 110 * z, 32 * z, "IN NEW TAB", false, d.ok and function() L.open(it.path, true); P.open = false end or nil)
      bx = btn(bx, by, 120 * z, 32 * z, L.is_fav(it.path) and "★ UNFAVOURITE" or "★ FAVOURITE", L.is_fav(it.path), function() L.toggle_fav(it.path) end)
    end
    local bx2 = btn(dx, by + 40 * z, 140 * z, 26 * z, "SHOW IN FINDER", false, d.ok and function() L.reveal(it.path) end or nil)
    btn(bx2, by + 40 * z, 150 * z, 26 * z, "MOVE TO TRASH", false, d.ok and function()
      if L.is_open(it.path) then
        reaper.MB("This project is open in REAPER. Close it first.", "Projects", 0) return
      end
      local own, inside = L.own_folder(it.path)
      local r
      if own then
        r = reaper.MB("Move to the Trash:\n\n" .. it.name .. "\n" .. own .. "\n\n"
          .. "Yes = the whole project folder with everything in it: " .. inside.files .. " files, " .. L.fmt_size(inside.bytes) .. "\nNo = only the project file (.RPP)\nCancel = nothing\n\n"
          .. "You can get it back from the Trash.", "Projects – move to Trash", 3)
        if r == 2 then return end
        if not L.trash(it.path, r == 6) then
          reaper.MB("It could not be moved to the Trash. Nothing was deleted.", "Projects", 0)
        end
      else
        r = reaper.MB("Move this project file to the Trash?\n\n" .. it.path .. "\n\n"
          .. "Only the project file goes; its folder and the audio files stay. You can get it back from the Trash.", "Projects – move to Trash", 1)
        if r ~= 1 then return end
        if not L.trash(it.path, false) then
          reaper.MB("It could not be moved to the Trash. Nothing was deleted.", "Projects", 0)
        end
      end
      P.recent_t = nil
    end or nil)
  end

  -- alsó sor: mappák kezelése
  local fy = py + ph - foot + 8 * z
  f(11, true)
  if P.tab == "folders" then
    local x2 = btn(lx, fy, 120 * z, 28 * z, "+ ADD FOLDER", false, function()
      local p = L.pick_folder(); if p then L.add_root(p) end end)
    x2 = btn(x2, fy, 90 * z, 28 * z, "RESCAN", false, not L.scan.busy and function() L.scan_start() end or nil)
    f(10, false)
    for _, r in ipairs(L.roots()) do
      local nm = r:gsub("^" .. (os.getenv("HOME") or "~"):gsub("%p", "%%%0"), "~")
      local w = math.min(260 * z, gfx.measurestr(nm) + 40 * z)
      if x2 + w > px + pw - 18 * z then break end
      rgb(0.2, 0.2, 0.22); rect(x2, fy, w, 28 * z)
      txt(x2 + 8 * z, fy + 7 * z, fit(nm, w - 34 * z), 0.85, 0.85, 0.83)
      local rx = x2 + w - 22 * z
      txt(rx + 4 * z, fy + 7 * z, "✕", 1.0, 0.6, 0.5)
      add_hit(rx, fy, x2 + w, fy + 28 * z, { type = "btn", click = function()
        if reaper.MB("Remove this folder from the list?\n\n" .. r .. "\n\n(The files stay where they are.)", "Projects", 1) == 1 then L.remove_root(r) end end })
      x2 = x2 + w + 6 * z
    end
  else
    f(10, false)
    txt(lx, fy + 8 * z, (ST.LG.lang() == "hu" and "Enter = megnyitás   ·   Cmd+Enter = új fül   ·   ↑ ↓ = kijelölés   ·   dupla kattintás = megnyitás   ·   Esc = keresés törlése / bezárás" or "Enter = open   ·   Cmd+Enter = new tab   ·   ↑ ↓ = select   ·   double-click = open   ·   Esc = clear search / close"), 0.55, 0.55, 0.53)
  end
end

-- ======================================================================= TRAINER (gyorsuló gyakorló-loop)
-- A motor a Console_Engine-ben fut (trainer_lib.lua); ez a panel a beállítás és a kijelzés.
ST.TRL = dofile(dir .. "trainer_lib.lua")
ST.TRN = { open = false }
function ST.TRN.draw(tbh)
  local TL, P = ST.TRL, ST.TRN
  local W, Hh = gfx.w, gfx.h - tbh
  local keep = {}
  for _, h in ipairs(hits) do if h[2] >= Hh then keep[#keep + 1] = h end end
  hits = keep
  tips = {}
  rgb(0, 0, 0, 0.6); rect(0, 0, W, Hh)
  local z = math.max(RET(), math.min(1.6 * RET(), W / 1500))
  local pw, ph = math.min(W - 30, 960 * z), math.min(Hh - 24, 560 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  rgb(0.11, 0.11, 0.12); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  add_hit(0, 0, W, Hh, { type = "sheet" })
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  local function txt(x, y, t, r, g, b, a) rgb(r or 0.9, g or 0.9, b or 0.88, a); gfx.x, gfx.y = x, y; gfx.drawstr(t) end
  local AMB, BLU, VIO = { ST.CA[1], ST.CA[2], ST.CA[3] }, { ST.CB[1], ST.CB[2], ST.CB[3] }, { 0.700, 0.600, 0.800 }
  local function btn(x, y, w, h, label, on, col, fn, dim)
    local hov = fn and gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h
    if on then rgb(col[1], col[2], col[3]) elseif hov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(x, y, w, h)
    if on then rgb(0.06, 0.06, 0.07) else rgb(0.95, 0.95, 0.93, (dim or not fn) and 0.4 or 1) end
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
    if fn then add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
    return x + w + 8 * z
  end
  local st = TL.read_state()
  local c = TL.load_cfg()
  local active = st.mode == "running" or st.mode == "paused"
  local function setc(k, v) c[k] = v; local s2 = TL.sanitize(c); c.start, c.target, c.inc, c.loops = s2.start, s2.target, s2.inc, s2.loops; TL.save_cfg(c) end

  f(18, true); txt(px + 18 * z, py + 14 * z, "TRAINER · SPEED PRACTICE", ST.CA[1], ST.CA[2], ST.CA[3])
  f(13, true)
  local cw = gfx.measurestr("✕  CLOSE") + 24 * z
  btn(px + pw - cw - 12 * z, py + 10 * z, cw, 26 * z, "✕  CLOSE", false, AMB, function() P.open = false end)
  f(12, false)
  txt(px + 18 * z, py + 46 * z, (ST.LG.lang() == "hu" and "Jelöld ki a gyakorolt részt (időkijelölés), állítsd be a sebességeket, és nyomd meg az INDÍTÁS gombot." or "Select the section you practise (time selection), set the speeds and press START."), 0.75, 0.75, 0.72)
  txt(px + 18 * z, py + 64 * z, (ST.LG.lang() == "hu" and "A rész körbe megy; N körönként egy lépéssel gyorsul a célig. Csak a lejátszás sebessége változik, a tempótérkép marad." or "The section loops; after every N loops the speed goes up one step until the target. Only the playrate changes – the tempo map stays."), 0.75, 0.75, 0.72)

  -- ---- bal oldal: beállítások
  local lx, ly = px + 18 * z, py + 100 * z
  local rowh = 36 * z
  local function stepper(y, label, key, unit, step)
    f(11, true); txt(lx, y + 8 * z, label, 0.7, 0.7, 0.68)
    local bx = lx + 170 * z
    local can = not active
    local big = function() return (gfx.mouse_cap & 8) == 8 and 10 or step end
    btn(bx, y, 30 * z, 28 * z, "–", false, AMB, can and function() setc(key, c[key] - big()) end or nil)
    rgb(0.05, 0.05, 0.06); rect(bx + 36 * z, y, 84 * z, 28 * z)
    f(16, true)
    local v = tostring(c[key]) .. unit
    local tw = gfx.measurestr(v)
    txt(bx + 36 * z + (84 * z - tw) / 2, y + 4 * z, v, 1.0, 0.85, 0.55, can and 1 or 0.6)
    if can then add_hit(bx + 36 * z, y, bx + 120 * z, y + 28 * z, { type = "btn", click = function() end,
      wheel = function(d) setc(key, c[key] + (d > 0 and 1 or -1)) end }) end
    f(13, true)
    btn(bx + 126 * z, y, 30 * z, 28 * z, "+", false, AMB, can and function() setc(key, c[key] + big()) end or nil)
  end
  stepper(ly, "START SPEED", "start", " %", 5)
  stepper(ly + rowh, "TARGET SPEED", "target", " %", 5)
  stepper(ly + rowh * 2, "STEP", "inc", " %", 1)
  stepper(ly + rowh * 3, "LOOPS PER STEP", "loops", "", 1)
  -- count-in
  local y = ly + rowh * 4
  f(11, true); txt(lx, y + 8 * z, "COUNT-IN", 0.7, 0.7, 0.68)
  f(12, true)
  local bx = lx + 170 * z
  local x = btn(bx, y, 60 * z, 28 * z, c.count_in and "ON" or "OFF", c.count_in, AMB, not active and function() c.count_in = not c.count_in; TL.save_cfg(c) end or nil)
  if c.count_in then
    x = btn(x, y, 28 * z, 28 * z, "–", false, AMB, not active and function() c.count_in_bars = math.max(TL.COUNTIN_MIN, c.count_in_bars - 1); TL.save_cfg(c) end or nil)
    f(13, true); txt(x, y + 6 * z, c.count_in_bars .. (c.count_in_bars == 1 and " bar" or " bars"), 1.0, 0.85, 0.55)
    f(12, true)
    btn(x + 56 * z, y, 28 * z, 28 * z, "+", false, AMB, not active and function() c.count_in_bars = math.min(TL.COUNTIN_MAX, c.count_in_bars + 1); TL.save_cfg(c) end or nil)
  end
  y = y + rowh
  f(11, true); txt(lx, y + 8 * z, "OPTIONS", 0.7, 0.7, 0.68)
  f(11, true)
  x = btn(bx, y, 120 * z, 28 * z, "KEEP PITCH", c.preserve_pitch, BLU, not active and function() c.preserve_pitch = not c.preserve_pitch; TL.save_cfg(c) end or nil)
  x = btn(x, y, 140 * z, 28 * z, "RESTORE ON STOP", c.restore, BLU, function() c.restore = not c.restore; TL.save_cfg(c) end)
  y = y + rowh
  f(11, true); txt(lx, y + 8 * z, "AT THE TARGET", 0.7, 0.7, 0.68)
  x = btn(bx, y, 120 * z, 28 * z, "STOP", c.at_target == "stop", BLU, function() c.at_target = "stop"; TL.save_cfg(c) end)
  btn(x, y, 140 * z, 28 * z, "KEEP PLAYING", c.at_target == "keep", BLU, function() c.at_target = "keep"; TL.save_cfg(c) end)

  -- szakasz-információ
  y = y + rowh + 8 * z
  local ls, le = TL.time_selection()
  f(11, false)
  if ls then
    local info = TL.loop_info(ls, le)
    local steps = TL.build_steps(c.start, c.target, c.inc)
    local secs = TL.session_seconds(steps, c.loops, info.secs)
    local bars = info.bars and string.format("%.2f", info.bars):gsub("0+$", ""):gsub("%.$", "") or "?"
    txt(lx, y, string.format("Section: %s bar%s · %.1f s · %s", bars, bars == "1" and "" or "s", info.secs,
      info.constant and string.format("%.1f BPM", info.bpm) or "tempo changes inside"), 0.75, 0.9, 0.75)
    local pre = {}
    for i, v in ipairs(steps) do if i <= 8 or i == #steps then pre[#pre + 1] = v .. "%" elseif i == 9 then pre[#pre + 1] = "…" end end
    txt(lx, y + 18 * z, string.format("%d step%s: %s · %s", #steps, #steps == 1 and "" or "s", table.concat(pre, " → "), TL.fmt_duration(secs)), 0.75, 0.75, 0.72)
    if c.count_in then
      local _, nofit = TL.count_in_pos(ls, c.count_in_bars)
      if nofit then
        txt(lx, y + 38 * z, (ST.LG.lang() == "hu" and "Nincs hely a beszámolásnak a rész előtt." or "No room for the count-in before the section."), 1.0, 0.6, 0.4)
        f(11, true)
        btn(lx + 300 * z, y + 33 * z, 130 * z, 24 * z, "MAKE ROOM", false, AMB, not active and function() TL.send("insert_space") end or nil)
      end
    end
  else
    txt(lx, y, (ST.LG.lang() == "hu" and "Nincs időkijelölés: előbb húzd végig az egeret a részen a sávnézetben." or "No time selection: drag over the section in the arrange view first."), 1.0, 0.6, 0.4)
  end
  if st.warn ~= "" then f(11, false); txt(lx, y + 58 * z, st.warn, 1.0, 0.6, 0.4) end

  -- ---- jobb oldal: gyűrű
  local rcx, rcy = px + pw - 250 * z, py + 245 * z
  local R0 = 120 * z
  local now = reaper.time_precise()
  rgb(0.2, 0.2, 0.22); ST.arc(rcx, rcy, R0, 0, 2 * math.pi, 10 * z)
  if active or st.mode == "done" then
    local col = st.hold and VIO or ((st.last_loop and not st.counting) and AMB or BLU)
    if st.counting then col = { 0.6, 0.6, 0.6 } end
    local fr = st.mode == "done" and 1 or st.frac
    if fr > 0.002 then rgb(col[1], col[2], col[3]); ST.arc(rcx, rcy, R0, 0, 2 * math.pi * fr, 10 * z) end
    -- külső lépés-szegmensek
    local n = math.max(1, st.nsteps)
    local gap = 0.035
    for i = 1, n do
      local a0 = (i - 1) / n * 2 * math.pi + gap
      local a1 = i / n * 2 * math.pi - gap
      if i < st.idx or st.mode == "done" then rgb(ST.CB[1], ST.CB[2], ST.CB[3], 0.55)
      elseif i == st.idx then rgb(ST.CA[1], ST.CA[2], ST.CA[3])
      else rgb(0.25, 0.25, 0.27) end
      ST.arc(rcx, rcy, R0 + 18 * z, a0, a1, 5 * z)
    end
  end
  -- közép
  local flash = now - st.flash_at < 0.6
  local big = active and (st.rate .. "%") or (st.mode == "done" and (st.rate .. "%") or (c.start .. "%"))
  f(44, true)
  local tw = gfx.measurestr(big)
  if flash then txt(rcx - tw / 2, rcy - 40 * z, big, 1.0, 0.85, 0.4) else txt(rcx - tw / 2, rcy - 40 * z, big, 0.95, 0.95, 0.93) end
  local bpm = ls and TL.loop_info(ls, le).bpm
  f(12, false)
  local sub
  if active and bpm then sub = string.format("%.1f BPM", bpm * st.rate / 100)
  elseif bpm then sub = string.format("%.1f → %.1f BPM", bpm * c.start / 100, bpm * c.target / 100) end
  if sub then tw = gfx.measurestr(sub); txt(rcx - tw / 2, rcy + 12 * z, sub, 0.75, 0.75, 0.72) end
  local line2
  if st.mode == "done" then line2 = "TARGET REACHED"
  elseif st.counting then line2 = "COUNT-IN"
  elseif active then line2 = string.format("STEP %d / %d · LOOP %d / %d", st.idx, st.nsteps, math.min(st.loops_done + 1, st.loops_per), st.loops_per)
  else line2 = "READY" end
  f(11, true); tw = gfx.measurestr(line2)
  txt(rcx - tw / 2, rcy + 32 * z, line2, ST.CA[1], ST.CA[2], ST.CA[3])
  local line3
  if st.mode == "paused" then line3 = st.pause_why == "timesel" and "PAUSED – the selection changed" or (st.pause_why == "transport" and "PAUSED – transport stopped" or "PAUSED")
  elseif st.hold and active then line3 = "HOLD – speed stays"
  elseif st.last_loop and active and st.next_rate > 0 then line3 = "next loop: " .. st.next_rate .. "%"
  elseif active or st.mode == "done" then line3 = TL.fmt_clock(st.elapsed) .. " · " .. st.loops_total .. " loops" end
  if line3 then f(11, false); tw = gfx.measurestr(line3); txt(rcx - tw / 2, rcy + 50 * z, line3, 0.75, 0.75, 0.72) end

  -- ---- vezérlő gombok
  local by = py + ph - 76 * z
  f(13, true)
  local bw = 104 * z
  local x0 = px + pw - 18 * z - (bw * 5 + 32 * z)
  local main = st.mode == "running" and "❚❚  PAUSE" or (st.mode == "paused" and "▶  RESUME" or "▶  START")
  x = btn(x0, by, bw, 36 * z, "◂ BACK", false, AMB, active and function() TL.send("back") end or nil)
  x = btn(x, by, bw, 36 * z, main, st.mode == "running", AMB, (ls or active) and function()
    TL.send(st.mode == "done" and "start" or "startstop") end or nil)
  x = btn(x, by, bw, 36 * z, "HOLD", st.hold, VIO, active and function() TL.send("hold") end or nil)
  x = btn(x, by, bw, 36 * z, "ADVANCE ▸", false, AMB, active and function() TL.send("advance") end or nil)
  btn(x, by, bw, 36 * z, "■  STOP", false, AMB, (active or st.mode == "done") and function() TL.send("stop") end or nil)
  f(10, false)
  txt(px + 18 * z, py + ph - 22 * z, "Keys / footswitch: Actions list > \"Console_Trainer - Start pause resume / Back / Advance / Toggle hold / Stop\".", 0.55, 0.55, 0.53)
end

-- ======================================================================= KEVERÉSI EDUCATION (fedőablak)
-- learn cards (Education) – shared by the Education window and the IYLAV Agent
function ST.lu_env()
  ST.LU = ST.LU or dofile(dir .. "learn_ui.lua")
  ST.LU_ENV = ST.LU_ENV or { rgb = rgb, rect = rect, add_hit = add_hit, rbox = ST.rbox, sheet = sheet, ST = ST, utf8_chop = utf8_chop, dir = dir,
    open_url = function(u) if reaper.ExecProcess then reaper.ExecProcess('/usr/bin/open "' .. u .. '"', -2) end end }
  ST.LU_ENV.HL = HL
  ST.GL = ST.GL or dofile(dir .. "glossary_lib.lua")
  ST.MF = ST.MF or dofile(dir .. "micfig_lib.lua")
  return ST.LU_ENV
end
-- IYLAV Agent (assistant_ui.lua): search + guides; this table connects it to the Console
function ST.as_env()
  if ST.AS_ENV then return ST.AS_ENV end
  local function close_all() ST.ADV.open = false; ST.PRJ.open = false; ST.PLG.open = false; ST.MXP.open = false; ST.INF.open = false; ST.TRN.open = false; REF.KT.open = false; REF.open = false; sheet.open = false end
  local function run_named(name)
    local i = 0
    while true do
      local cid = reaper.kbd_enumerateActions(0, i)
      if not cid or cid == 0 then return false end
      if reaper.kbd_getTextFromCmd(cid, 0) == name then reaper.Main_OnCommand(cid, 0); return true end
      i = i + 1
    end
  end
  local E = { rgb = rgb, rect = rect, rbox = ST.rbox, add_hit = add_hit, utf8_chop = utf8_chop, ST = ST, dir = dir, RET = RET,
    hu = function() return ST.lang() == "hu" end, run_named = run_named, card = function() return ST.CA end }
  function E.open_panel(n)
    close_all()
    if n == "projects" then
      ST.PRJ.open = true; ST.PRJ.q = ""; ST.PRJ.sel = 1; ST.PRJ.scroll = 0; ST.PRJ.recent_t = nil
      if not ST.PL.scan.busy and #ST.PL.roots() > 0 and not ST.PL.scan.done_at then ST.PL.cache_load(); ST.PL.scan_start() end
    elseif n == "mixpresets" then ST.MXP.open = true; ST.MXP.q = ""; ST.MXP.scroll = 0
    elseif n == "ref" then REF.open = true; REF.ensure_mix_meter()
    elseif n == "keybpm" then REF.KT.open = true
    elseif n == "trainer" then ST.TRN.open = true
    elseif n == "education" then sheet.open = true; sheet.classic = false; sheet.L = { screen = "home" }; sheet.scroll = 0
    elseif n == "info" then ST.INF.open = true; ST.INFO = dofile(dir .. "info_lib.lua"); ST.INF.scroll = 0
    elseif n == "tuner" then if not TUN.on then tuner_on() end end
  end
  function E.run_cmd(id) reaper.Main_OnCommand(id, 0) end
  function E.run_script(file)
    if run_named("Script: " .. file) then return end
    local id = reaper.AddRemoveReaScript(true, 0, dir .. file, true)
    if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
  end
  function E.edu_cards(topic)
    local env = ST.lu_env()
    return ST.LU.cards(env, topic, ST.lang() == "hu").list
  end
  function E.open_edu(topic, idx)
    close_all()
    sheet.open = true; sheet.classic = false; sheet.scroll = 0
    if idx then
      local vis = {}
      for i = 1, #E.edu_cards(topic) do vis[i] = i end
      sheet.L = { screen = "card", topic = topic, cat = "all", pos = idx, visible = vis }
    else sheet.L = { screen = "topic", topic = topic, cat = "all" } end
  end
  function E.fn(n)
    if n == "lang" then if ST.LG.hu_keyboard() then ST.set_lang(ST.lang() == "hu" and "en" or "hu") end
    elseif n == "report" then dofile(dir .. "report_lib.lua").run()
    elseif n == "downloads" then ST.downloads()
    elseif n == "update" then reaper.SetExtState("Console", "upd_cmd", "check", false)
    elseif n == "help" then HELP_ON = not HELP_ON; reaper.SetExtState("Console", "help", HELP_ON and "1" or "0", true)
    elseif n == "addtrack" then TK.add_menu()
    elseif n == "looprec" then local P = dofile(dir .. "playlist_lib.lua"); if not P.loop_on() then P.loop_toggle() end end
  end
  ST.AS_ENV = E
  return E
end

-- Education quick tables (MICS, INSTRUMENTS): one row per source, short labels; a row with a figure opens it on click
function ST.quick()
  local lang = ST.lang()
  if ST.QK and ST.QK_lang == lang then return ST.QK end
  local t = dofile(dir .. "quick_lib.lua")
  if lang == "hu" then
    local ok, hu = pcall(dofile, dir .. "quick_lib_hu.lua")
    if ok and hu and #hu.MICS == #t.MICS and #hu.INSTR == #t.INSTR then t = hu end
  end
  ST.QK, ST.QK_lang = t, lang
  return t
end
function ST.draw_quick(head, rows, x, y, w, clipTop, clipBot, z, f, HUL, page)
  local fr = { 0.17, 0.22, 0.18, 0.22, 0.21 }
  local cx, cw = {}, {}
  local xx = x
  for i = 1, 5 do cx[i] = xx; cw[i] = w * fr[i] - 10 * z; xx = xx + w * fr[i] end
  local lh = 16 * z
  local function wrap(txt, maxw)
    local out, rest = {}, txt
    while rest ~= "" do
      if gfx.measurestr(rest) <= maxw then out[#out + 1] = rest; break end
      local best
      for pos in rest:gmatch("()%s") do
        if gfx.measurestr(rest:sub(1, pos - 1)) <= maxw then best = pos else break end
      end
      if not best then out[#out + 1] = rest; break end
      out[#out + 1] = rest:sub(1, best - 1); rest = rest:sub(best):gsub("^%s+", "")
    end
    return out
  end
  -- header
  if y + 22 * z > clipTop and y < clipBot then
    rgb(0.20, 0.20, 0.22); rect(x - 6 * z, math.max(y, clipTop), w + 6 * z, 22 * z)
    f(11, true); rgb(ST.CA[1], ST.CA[2], ST.CA[3])
    for i = 1, 5 do gfx.x, gfx.y = cx[i], y + 4 * z; if y + 4 * z > clipTop then gfx.drawstr(head[i]) end end
  end
  y = y + 26 * z
  sheet.qopen = sheet.qopen or {}
  for r, row in ipairs(rows) do
    local cells, nl = {}, 1
    for i = 1, 5 do
      f(i == 1 and 12 or 11, i == 1)
      cells[i] = wrap(tostring(row[i] or ""), cw[i]); nl = math.max(nl, #cells[i])
    end
    local rh = nl * lh + 10 * z
    local key = page .. ":" .. tostring(row[1])
    local open = row.fig and sheet.qopen[key] and ST.MF
    local figh = open and math.floor(math.min(w * 0.5, 520 * z) * ST.MF.H(row.fig)) or 0
    local tot = rh + (open and figh + 10 * z or 0)
    if y + tot > clipTop and y < clipBot then
      local hov = gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + rh
      if hov and row.fig then rgb(0.22, 0.22, 0.25) elseif r % 2 == 0 then rgb(0.155, 0.155, 0.165) else rgb(0.135, 0.135, 0.145) end
      local ty0 = math.max(y, clipTop)
      rect(x - 6 * z, ty0, w + 6 * z, math.min(y + rh, clipBot) - ty0)
      for i = 1, 5 do
        f(i == 1 and 12 or 11, i == 1)
        if i == 1 then rgb(0.95, 0.93, 0.88) elseif i == 5 then rgb(0.561, 0.769, 0.529) else rgb(0.86, 0.85, 0.82) end
        for k, ln in ipairs(cells[i]) do
          local ly = y + 5 * z + (k - 1) * lh
          if ly > clipTop and ly + lh < clipBot then gfx.x, gfx.y = cx[i], ly; gfx.drawstr((i == 1 and k == 1 and row.fig) and ((open and "▾ " or "▸ ") .. ln) or ln) end
        end
      end
      if row.fig then
        add_hit(x, math.max(y, clipTop), x + w, math.min(y + rh, clipBot), { type = "btn", click = function() sheet.qopen[key] = not sheet.qopen[key] end })
      end
      if open then
        local fw = math.floor(math.min(w * 0.5, 520 * z))
        local fy = y + rh + 4 * z
        if fy + figh > clipTop and fy < clipBot then
          gfx.setimgdim(ST.FIGBUF, fw, figh); gfx.dest = ST.FIGBUF
          ST.MF.draw(row.fig, 0, 0, fw, figh, z, HUL)
          gfx.dest = -1
          local top = math.max(0, clipTop - fy)
          local bot = math.min(figh, clipBot - fy)
          if bot > top then gfx.a = 1; gfx.blit(ST.FIGBUF, 1, 0, 0, top, fw, bot - top, cx[2], fy + top, fw, bot - top) end
        end
      end
    end
    y = y + tot
  end
  return y
end

local function draw_sheet()
  hits = {}                                   -- a fedőablak alatt semmi nem kattintható
  tips = {}
  local W, Hh = gfx.w, gfx.h
  rgb(0, 0, 0, 0.72); rect(0, 0, W, Hh)
  local pw = math.min(W - 40, 1500)
  local px, py, ph = math.floor((W - pw) / 2), 20, Hh - 40
  rgb(0.12, 0.12, 0.13); rect(px, py, pw, ph)
  rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(px, py, pw, 3)
  local z = math.max(RET(), math.min(1.6 * RET(), pw / 1200))
  local function f(sz, bold) gfx.setfont(5, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
  -- kattintás-célok: a sorrend számít (a később felvett van felül). Először a háttér:
  -- a lapon kívüli sötét részre kattintva bezárul, a lapon belül semmi nem kattint át alá.
  add_hit(0, 0, W, Hh, { type = "btn", click = function() sheet.open = false end })
  add_hit(px, py, px + pw, py + ph, { type = "sheet" })
  -- bezáró gomb (legfelül)
  f(13, true)
  local cw, chh = gfx.measurestr("✕  CLOSE") + 24 * z, 26 * z
  local cbx, cby = px + pw - cw - 12 * z, py + 10 * z
  local hov = gfx.mouse_x >= cbx and gfx.mouse_x <= cbx + cw and gfx.mouse_y >= cby and gfx.mouse_y <= cby + chh
  if hov then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) else rgb(0.30, 0.30, 0.32) end
  rect(cbx, cby, cw, chh)
  if hov then rgb(0.08, 0.08, 0.09) else rgb(0.95, 0.95, 0.93) end
  local tw, th = gfx.measurestr("✕  CLOSE")
  gfx.x, gfx.y = cbx + (cw - tw) / 2, cby + (chh - th) / 2; gfx.drawstr("✕  CLOSE")
  add_hit(cbx, cby, cbx + cw, cby + chh, { type = "btn", click = function() sheet.open = false end })
  -- learn view (default) / classic view (the old pages with all texts, the frequency chart and the tables)
  do
    local HU_ = ST.lang() == "hu"
    local lab = sheet.classic and (HU_ and "KÁRTYÁK" or "CARDS") or (HU_ and "KLASSZIKUS NÉZET" or "CLASSIC VIEW")
    f(11, true)
    local lw, lh_ = gfx.measurestr(lab) + 20 * z, 26 * z
    local lx = cbx - lw - 10 * z
    ST.SHEET_TOG_X = lx
    local lhov = gfx.mouse_x >= lx and gfx.mouse_x <= lx + lw and gfx.mouse_y >= cby and gfx.mouse_y <= cby + lh_
    rgb(lhov and 0.36 or 0.22, lhov and 0.36 or 0.22, lhov and 0.38 or 0.24); rect(lx, cby, lw, lh_)
    rgb(0.85, 0.85, 0.83)
    local tw2, th2 = gfx.measurestr(lab)
    gfx.x, gfx.y = lx + (lw - tw2) / 2, cby + (lh_ - th2) / 2; gfx.drawstr(lab)
    add_hit(lx, cby, lx + lw, cby + lh_, { type = "btn", click = function() sheet.classic = not sheet.classic; sheet.scroll = 0 end })
    if not sheet.classic then
      ST.lu_env()
      ST.LU.draw(ST.LU_ENV, px, py, pw, ph, z, HU_)
      return
    end
  end
  -- lapok (fülek); false = no page any more, the others keep their numbers
  local HUL = ST.lang() == "hu"
  local pages = HUL and {
                  { "KEVERÉS", "A hangszerek frekvenciatartományai és a Console mozdulatai, amelyekkel a hangjukat egy irányba viheted." },
                  false,
                  false,
                  { "SZÓJEGYZÉK", "Hangtechnikai fogalmak kategóriánként – mit jelentenek, és hol vannak az IYLAV-ban." },
                  { "EFFEKT ÉS HANGSZER", "Melyik hangszerre mit – kiindulópontok, nem szabályok." },
                  false,
                  { "MIKROFONOZÁS", "Mikrofontípusok, karakterisztikák, sztereótechnikák, elhelyezés hangszerenként, tér, EQ felvétel után, akusztika." } } or
                { { "MIXING", "Frequency ranges of the instruments and Console moves to push their sound in a direction." },
                  false,
                  false,
                  { "GLOSSARY", "Audio terms by category – what they mean and where they are in IYLAV." },
                  { "FX & INSTRUMENTS", "What to use on which instrument – starting points, not rules." },
                  false,
                  { "MICS", "Mic types, patterns, stereo techniques, placement per instrument, room mics, EQ after recording, acoustics." } }
  ST.GL = ST.GL or dofile(dir .. "glossary_lib.lua")
  if not pages[sheet.page] then sheet.page = 1 end
  local tx = px + 20
  -- the tabs must fit between the left edge and the CLOSE button: smaller font / padding when needed
  local tfs, tpad = 13, 26
  while tfs > 8 do
    f(tfs, true)
    local tot = 0
    for i, pg in ipairs(pages) do if pg then tot = tot + gfx.measurestr(pg[1]) + tpad * z + 8 * z end end
    if tx + tot <= (ST.SHEET_TOG_X or cbx) - 10 * z then break end      -- tabs end before the CARDS / CLASSIC VIEW key
    tfs = tfs - 1; tpad = math.max(10, tpad - 3)
  end
  f(tfs, true)
  for i, pg in ipairs(pages) do
   if pg then
    local tw0 = gfx.measurestr(pg[1]) + tpad * z
    local on = sheet.page == i
    local thov = gfx.mouse_x >= tx and gfx.mouse_x <= tx + tw0 and gfx.mouse_y >= py + 10 * z and gfx.mouse_y <= py + 36 * z
    if on then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) elseif thov then rgb(0.36, 0.36, 0.38) else rgb(0.24, 0.24, 0.26) end
    rect(tx, py + 10 * z, tw0, 26 * z)
    if on then rgb(0.08, 0.08, 0.09) else rgb(0.95, 0.95, 0.93) end
    local tw1, th1 = gfx.measurestr(pg[1])
    gfx.x, gfx.y = tx + (tw0 - tw1) / 2, py + 10 * z + (26 * z - th1) / 2; gfx.drawstr(pg[1])
    add_hit(tx, py + 10 * z, tx + tw0, py + 36 * z, { type = "btn", click = function() sheet.page = i; sheet.scroll = 0 end })
    tx = tx + tw0 + 8 * z
   end
  end
  f(12, false); rgb(0.75, 0.75, 0.72); gfx.x, gfx.y = px + 20, py + 44 * z
  gfx.drawstr(pages[sheet.page][2] .. (HUL and "  Görgő = görgetés, Esc = bezárás." or "  Wheel = scroll, Esc = close."))
  -- GLOSSARY: category keys
  local cy0 = py + 66 * z
  local catlist = (sheet.page == 4 and ST.GL.CATS) or (sheet.page == 5 and ST.GL.INSTR_CATS)
    or (sheet.page == 7 and ST.mics().CATS)
  sheet.view = sheet.view or {}
  local qpage = sheet.page == 5 or sheet.page == 7
  local tog_w = 0
  if qpage then
    f(11, true)
    local tl = { { "table", HUL and "TÁBLÁZAT" or "TABLE" }, { "details", HUL and "RÉSZLETEK" or "DETAILS" } }
    for _, t in ipairs(tl) do tog_w = tog_w + gfx.measurestr(t[2]) + 18 * z + 4 * z end
    local tx2 = px + pw - 20 - tog_w
    local cur = sheet.view[sheet.page] or "table"
    for _, t in ipairs(tl) do
      local w0 = gfx.measurestr(t[2]) + 18 * z
      local on = cur == t[1]
      if on then rgb(0.561, 0.769, 0.529) else rgb(0.22, 0.22, 0.24) end
      rect(tx2, cy0, w0, 20 * z)
      if on then rgb(0.070, 0.080, 0.070) else rgb(0.92, 0.92, 0.90) end
      local tw2, th2 = gfx.measurestr(t[2])
      gfx.x, gfx.y = tx2 + (w0 - tw2) / 2, cy0 + (20 * z - th2) / 2; gfx.drawstr(t[2])
      local pg = sheet.page
      add_hit(tx2, cy0, tx2 + w0, cy0 + 20 * z, { type = "btn", click = function() sheet.view[pg] = t[1]; sheet.scroll = 0 end })
      tx2 = tx2 + w0 + 4 * z
    end
    tog_w = tog_w + 10 * z
  end
  if catlist then
    sheet.cats = sheet.cats or {}
    local ck = sheet.page
    sheet.gcat = sheet.cats[ck] or "all"
    local cx = px + 20
    f(11, true)
    local cats = { { "all", HUL and "MIND" or "ALL" } }
    for _, c in ipairs(catlist) do cats[#cats + 1] = c end
    for _, c in ipairs(cats) do
      local w0 = gfx.measurestr(c[2]) + 18 * z
      if cx + w0 > px + pw - 20 - tog_w then cx = px + 20; cy0 = cy0 + 24 * z end
      local on = sheet.gcat == c[1]
      if on then rgb(ST.CA[1], ST.CA[2], ST.CA[3]) else rgb(0.22, 0.22, 0.24) end
      rect(cx, cy0, w0, 20 * z)
      if on then rgb(0.08, 0.08, 0.09) else rgb(0.92, 0.92, 0.90) end
      local tw2, th2 = gfx.measurestr(c[2])
      gfx.x, gfx.y = cx + (w0 - tw2) / 2, cy0 + (20 * z - th2) / 2; gfx.drawstr(c[2])
      add_hit(cx, cy0, cx + w0, cy0 + 20 * z, { type = "btn", click = function() sheet.cats[ck] = c[1]; sheet.scroll = 0 end })
      cx = cx + w0 + 6 * z
    end
    cy0 = cy0 + 30 * z
  end
  -- tartalom (görgethető)
  gfx.set(1, 1, 1, 1)
  local y = cy0 - sheet.scroll
  local x0, x1 = px + 170 * z, px + pw - 30
  local function fx_(hz) return x0 + (math.log(hz, 10) - math.log(20, 10)) / (math.log(20000, 10) - math.log(20, 10)) * (x1 - x0) end
  local clipTop, clipBot = cy0, py + ph - 10
  local function visible(yy, hh) return yy + hh > clipTop and yy < clipBot end

  -- frekvenciasávok
  local bandcol = { { 0.20, 0.20, 0.30 }, { 0.22, 0.26, 0.34 }, { 0.30, 0.26, 0.20 }, { 0.26, 0.30, 0.22 },
                    { 0.32, 0.24, 0.22 }, { 0.24, 0.28, 0.32 }, { 0.28, 0.28, 0.34 } }
  local chart_h = sheet.page == 1 and ((#HL.RANGES) * 22 * z + 70 * z) or 0
  if sheet.page == 1 and visible(y, chart_h) then
    for i, b in ipairs(HL.BANDS) do
      local bx0, bx1 = fx_(b[1]), fx_(b[2])
      local c = bandcol[i]
      rgb(c[1], c[2], c[3], 0.55); rect(bx0, math.max(y, clipTop), bx1 - bx0, math.min(chart_h, clipBot - y))
      f(10, true); rgb(0.9, 0.9, 0.85)
      if y + 2 > clipTop then gfx.x, gfx.y = bx0 + 4, y + 2; gfx.drawstr(b[3]) end
      f(9, false); rgb(0.75, 0.75, 0.70)
      if y + 15 * z > clipTop then gfx.x, gfx.y = bx0 + 4, y + 15 * z; local d = b[4]; while #d > 3 and gfx.measurestr(d) > bx1 - bx0 - 8 do d = utf8_chop(d) end; gfx.drawstr(d) end
    end
    -- frekvencia rács
    f(9, false)
    for _, hz in ipairs({ 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 20000 }) do
      local gx = fx_(hz)
      rgb(1, 1, 1, 0.12); line(gx, math.max(y + 30 * z, clipTop), gx, math.min(y + chart_h - 16 * z, clipBot))
      local lab = hz >= 1000 and (hz / 1000) .. "k" or tostring(hz)
      if y + chart_h - 14 * z > clipTop and y + chart_h - 14 * z < clipBot then
        rgb(0.8, 0.8, 0.75); gfx.x, gfx.y = gx - gfx.measurestr(lab) / 2, y + chart_h - 14 * z; gfx.drawstr(lab)
      end
    end
    -- hangszer-sávok
    for i, r in ipairs(HL.RANGES) do
      local ry = y + 32 * z + (i - 1) * 22 * z
      if ry > clipTop and ry + 16 * z < clipBot then
        f(11, true); rgb(0.92, 0.90, 0.85); gfx.x, gfx.y = px + 20, ry + 2; gfx.drawstr(r[1])
        local c = r[4]
        rgb(c[1], c[2], c[3], 0.45); rect(fx_(r[3][1]), ry + 3, fx_(r[3][2]) - fx_(r[3][1]), 12 * z)
        rgb(c[1], c[2], c[3]); rect(fx_(r[2][1]), ry + 1, fx_(r[2][2]) - fx_(r[2][1]), 16 * z)
      end
    end
    local ly = y + chart_h - 30 * z
    if ly > clipTop and ly < clipBot then
      f(9, false); rgb(0.75, 0.75, 0.70); gfx.x, gfx.y = px + 20, ly
      gfx.drawstr(HUL and "teli = alaphangok   halvány = felharmonikusok / megütés" or "solid = fundamentals   light = harmonics / attack")
    end
  end
  y = y + chart_h + (sheet.page == 1 and 16 * z or 4 * z)

  -- mozdulatok / mérnökök / előadók: blokkok oszlopokban
  local ncol = pw > 1100 and 3 or (pw > 760 and 2 or 1)
  local colw = (pw - 40) / ncol
  local colY = {}
  for i = 1, ncol do colY[i] = y end
  if qpage and (sheet.view[sheet.page] or "table") == "table" then
    local Q = ST.quick()
    ST.MF = ST.MF or dofile(dir .. "micfig_lib.lua")
    local head = sheet.page == 7 and Q.MICS_HEAD or Q.INSTR_HEAD
    local rows = ST.GL.pick(sheet.page == 7 and Q.MICS or Q.INSTR, sheet.gcat)
    local yend = ST.draw_quick(head, rows, px + 26, y, pw - 52, clipTop, clipBot, z, f, HUL, sheet.page)
    local content_h = yend - (cy0 - sheet.scroll)
    sheet.max = math.max(0, content_h - (ph - 76))
    sheet.scroll = math.max(0, math.min(sheet.max, sheet.scroll))
    return
  end
  local blocks = (sheet.page == 4 and ST.GL.blocks(sheet.gcat or "all")) or (sheet.page == 5 and ST.GL.pick(ST.GL.INSTRUMENTS, sheet.gcat))
    or (sheet.page == 7 and ST.GL.pick(ST.mics().BLOCKS, sheet.gcat)) or HL.MOVES
  for _, m in ipairs(blocks) do
    local ci = 1
    for i = 2, ncol do if colY[i] < colY[ci] then ci = i end end
    local cx0 = px + 20 + (ci - 1) * colw
    local yy = colY[ci]
    -- sortördelés: minden sor kiférjen az oszlopba (folytatósor behúzva)
    f(11, false)
    local maxw = colw - 34
    local wrapped = {}
    for _, l in ipairs(m[2]) do
      local first, rest = true, l
      while rest and rest ~= "" do
        local pre = first and "• " or "   "
        local t = pre .. rest
        if gfx.measurestr(t) <= maxw then wrapped[#wrapped + 1] = t; rest = nil
        else
          local cut, best = #rest, nil
          for pos in rest:gmatch("()%s") do
            if gfx.measurestr(pre .. rest:sub(1, pos - 1)) <= maxw then best = pos else break end
          end
          if not best then  -- nincs szóköz: karakterenként
            local tt = t; while #tt > 4 and gfx.measurestr(tt) > maxw do tt = utf8_chop(tt) end
            wrapped[#wrapped + 1] = tt; best = #tt - #pre + 1
          else wrapped[#wrapped + 1] = pre .. rest:sub(1, best - 1) end
          rest = rest:sub(best):gsub("^%s+", "")
        end
        first = false
      end
    end
    -- title wraps too (long names would run into the next column)
    f(12, true)
    local tlines, trest = {}, m[1]
    while trest ~= "" do
      if gfx.measurestr(trest) <= maxw then tlines[#tlines + 1] = trest; break end
      local best
      for pos in trest:gmatch("()%s") do
        if gfx.measurestr(trest:sub(1, pos - 1)) <= maxw then best = pos else break end
      end
      if not best then
        local tt = trest; while #tt > 4 and gfx.measurestr(tt) > maxw do tt = utf8_chop(tt) end
        best = #tt + 1; tlines[#tlines + 1] = tt
      else tlines[#tlines + 1] = trest:sub(1, best - 1):gsub("%s+$", "") end
      trest = trest:sub(best):gsub("^%s+", "")
    end
    local th_ = (#tlines - 1) * 17
    local figh = (m.fig and ST.MF) and math.floor((colw - 40) * ST.MF.H(m.fig)) or 0
    local blockh = (24 + th_ + #wrapped * 17) * z + 10 + (figh > 0 and figh + 8 or 0)
    if visible(yy, blockh) then
      rgb(0.17, 0.17, 0.18); rect(cx0, math.max(yy, clipTop), colw - 14, math.min(blockh - 8, clipBot - math.max(yy, clipTop)))
      if yy + 4 > clipTop then
        rgb(ST.CA[1], ST.CA[2], ST.CA[3]); rect(cx0, yy, 4, math.min(blockh - 8, clipBot - yy))
        f(12, true)
        for k, tl in ipairs(tlines) do
          local ty = yy + 5 + (k - 1) * 17 * z
          if ty + 14 * z < clipBot then gfx.x, gfx.y = cx0 + 12, ty; gfx.drawstr(tl) end
        end
      end
      f(11, false); rgb(0.90, 0.88, 0.84)
      for k, t in ipairs(wrapped) do
        local ty = yy + (22 + th_ + (k - 1) * 17) * z
        if ty > clipTop and ty + 14 * z < clipBot then
          gfx.x, gfx.y = cx0 + 12, ty; gfx.drawstr(t)
        end
      end
      if figh > 0 then
        local fy = yy + (24 + th_ + #wrapped * 17) * z + 2
        if fy + figh > clipTop and fy < clipBot then
          -- drawn off-screen, then copied in: a figure that is only partly visible is cut at the edge, not hidden
          local fw = math.floor(colw - 40)
          gfx.setimgdim(ST.FIGBUF, fw, figh); gfx.dest = ST.FIGBUF
          ST.MF.draw(m.fig, 0, 0, fw, figh, z, HUL)
          gfx.dest = -1
          local top = math.max(0, clipTop - fy)
          local bot = math.min(figh, clipBot - fy)
          if bot > top then gfx.a = 1; gfx.blit(ST.FIGBUF, 1, 0, 0, top, fw, bot - top, cx0 + 12, fy + top, fw, bot - top) end
        end
      end
    end
    colY[ci] = yy + blockh
  end
  local content_h = math.max(table.unpack(colY)) - (cy0 - sheet.scroll)
  sheet.max = math.max(0, content_h - (ph - 76))
  sheet.scroll = math.max(0, math.min(sheet.max, sheet.scroll))
end

-- nyújtási táblák (lásd Y()): a közös rész (MIX / fader) minden oszlopban ugyanoda kerül
-- minden oszlopban a MIX rész (768 nyers egységtől) azonos magasságba kerül
ST.COMMON = { { 760, MIX_SHIFT }, { 790, 6 }, { 825, 10 } }
ST.STRIP  = ST.COMMON
ST.MASTER = ST.COMMON
ST.AUXG   = ST.COMMON
ST.AUXFX  = ST.COMMON
-- master bal fele (METERING / EQ / BUS COMP / COLOR): kis levegő a sűrű sorok közé
ST.MASTER_PRE = { { 80, 4 }, { 125, 10 }, { 170, 10 }, { 210, 14 }, { 250, 8 }, { 340, 10 }, { 380, 14 }, { 420, 18 }, { 455, 8 } }
-- master jobb fele (MULTIBAND 462-től): felhúzva a jobb oldali oszlop tetejére
ST.MASTER_R   = { { 0, -436 }, { 481, 6 }, { 494, 14 }, { 510, 62 }, { 516, 14 }, { 535, 4 }, { 545, 66 }, { 580, 16 } }

-- notice from the engine (notice_lib): top centre of the Console Mixer, click = close, closes by itself
function ST.toast()
  local v = reaper.GetExtState("Console", "notice_mx")
  if v == "" then return end
  local t_end, text = v:match("^([%d%.]+)\t(.*)$")
  if not t_end or reaper.time_precise() > tonumber(t_end) then reaper.SetExtState("Console", "notice_mx", "", false) return end
  local sc = math.max(1, (gfx.ext_retina or 1))
  gfx.setfont(9, "Arial", math.floor(14 * sc), 0)
  local lines, w = {}, 0
  for ln in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = ln; w = math.max(w, gfx.measurestr(ln)) end
  local lh = math.floor(19 * sc)
  local pw, ph = w + 40 * sc, #lines * lh + 24 * sc
  local px, py = math.floor((gfx.w - pw) / 2), math.floor(34 * sc)
  gfx.set(0, 0, 0, 0.35); gfx.rect(px + 3, py + 4, pw, ph, 1)
  gfx.set(30 / 255, 32 / 255, 38 / 255, 1); gfx.rect(px, py, pw, ph, 1)
  gfx.set(62 / 255, 66 / 255, 76 / 255, 1); gfx.rect(px, py, pw, ph, 0)
  gfx.set(26 / 255, 188 / 255, 152 / 255, 1); gfx.rect(px, py, math.floor(4 * sc), ph, 1)
  for i, ln in ipairs(lines) do
    gfx.set(i == 1 and 0.95 or 0.80, i == 1 and 0.96 or 0.82, i == 1 and 0.97 or 0.85, 1)
    gfx.x, gfx.y = px + 20 * sc, py + 12 * sc + (i - 1) * lh
    gfx.drawstr(ln)
  end
  if (gfx.mouse_cap & 1) == 1 and gfx.mouse_x >= px and gfx.mouse_x <= px + pw and gfx.mouse_y >= py and gfx.mouse_y <= py + ph then
    reaper.SetExtState("Console", "notice_mx", "", false)
  end
end

-- PD (1.101.446) = only the channel at this x is drawn again, over the picture that is there: while its fader or knob is moved
local function draw_all(PD)
  local keep = PD and { hits, tips, ST.insdrop, ST.insdrop_rows, ST.MODH, ST.strip_cols, ST.FOLD_U, ST.FOLD_ACC, ST.AUXB }
  hits = {}
  tips = {}
  ST.insdrop, ST.insdrop_rows = {}, {}         -- INSERTS drop zones / rows of this frame (plug-in drag & drop)
  ST.MODH = {}                                 -- strip module headers of this frame (chain order drag)
  ST.YOFF = 0
  ST.FOLD_U, ST.FOLD_ACC = ST.FOLD_ACC or ST.FOLD_U or 0, nil   -- common fader gain = the smallest fold of last frame
  -- the fader's top never goes above the middle of the strip: the room above stays under the cards
  do
    local top = 858
    for _, t in ipairs(ST.STRIP) do if 858 >= t[1] then top = top + t[2] end end
    -- … and grows by at most 110 units (≈ 1.75 × its normal length)
    -- a full strip may need a little of the fader: then every column gives it (1.101.465)
    ST.FOLD_U = math.max(-24, math.min(ST.FOLD_U, top - H_UNITS / 2, ST.FADER_GROW_MAX or 110, 764 + MIX_SHIFT - (ST.AUXB or 0)))
    if not PD then ST.AUXB = nil end
  end
  if PD then ST.FOLD_U = keep[7] end
  ST.strip_cols = {}                           -- channel columns of this frame (strip drag = new order)
  -- a transport mindig kiférjen az ablak szélességébe
  ts = ST.tscale(); tbh = math.floor(TB * ts)
  local avail = gfx.h - 16 * RET() - tbh
  s = math.max(0.55 * RET(), math.min(2.0 * RET(), avail / H_UNITS)) * ZOOM
  vmax = math.max(0, math.floor(H_UNITS * s - avail))
  vscroll = math.max(0, math.min(vmax, vscroll))
  local vtop = -vscroll
  show_txt = s > 0.5
  compute_folder_colors()
  local cols = columns()
  if not PD then
    local q, t = 1, {}
    for _, c in ipairs(cols) do
      local v = c.kind == "strip" and ST.KQT[c.tr]
      if v then t[c.tr] = v; q = math.min(q, v) end
    end
    ST.KQT, ST.KQ = t, math.floor(q * 4 + 0.001) / 4                            -- quarters: few knob pictures, no jitter
  end
  total_w = 0
  -- TCP -> Console: ha a REAPER-ben másik sáv lett aktív, a Console odagörget
  local lt = reaper.GetLastTouchedTrack()
  if lt ~= last_touched then
    last_touched = lt
    if lt and reaper.time_precise() - console_sel_t > 0.5 then
      local xx = 0
      for _, c in ipairs(cols) do
        if c.tr == lt then
          local x0, x1 = xx - scroll, xx - scroll + c.w * s
          if x0 < 0 then scroll = xx - 20 elseif x1 > gfx.w then scroll = xx + c.w * s - gfx.w + 20 end
          break
        end
        xx = xx + (c.w + GAP) * s
      end
    end
  end
  for _, c in ipairs(cols) do total_w = total_w + (c.w + GAP) * s end
  local maxscroll = math.max(0, total_w - gfx.w)
  scroll = math.max(0, math.min(maxscroll, scroll))
  local x = -scroll
  -- the ground: only where no column paints over it (1.101.445 – filling the whole window first cost as much as all the plates)
  if not PD then
    ST._gset(0.031, 0.031, 0.034, 1)              -- 0.10 until 1.101.490
    local H = math.floor(H_UNITS * s) - 1
    if vtop > 0 then rect(0, 0, gfx.w, vtop) end
    if vtop + H < gfx.h then rect(0, vtop + H, gfx.w, gfx.h - vtop - H) end
    local gx = 0
    for _, c in ipairs(cols) do
      local a = math.floor(x) + 1
      if a > gx and gx < gfx.w then rect(gx, 0, a - gx, gfx.h) end
      gx = math.max(gx, math.floor(x + c.w * s) - 2)
      x = x + (c.w + GAP) * s
    end
    if gx < gfx.w then rect(gx, 0, gfx.w - gx, gfx.h) end
    x = -scroll
  end
  if not PD then ST.fold_lbl = {} end
  for _, c in ipairs(cols) do
    local w = c.w * s
    if x + w > 0 and x < gfx.w and (not PD or (PD >= x and PD < x + w)) then
      cx, cy = math.floor(x), vtop
      -- előlap
      -- 1.101.445: under a channel's plate nothing of the panel shows – only its
      -- margins are drawn, and no colour film over the whole column
      local e = ST.PLATE_BOT and (c.kind == "strip" or c.kind == "aux" or c.kind == "master") and ST.LK.back(w, H_UNITS * s)
      if e then
        local hx = c.kind == "strip" and W_STRIP / 160 or (c.kind == "aux" and W_AUX / 160 or W_MASTER / 340)
        local ew, eh = e.w, e.h
        local m = math.ceil(3 * hx * s) + 4
        local top = math.min(eh, math.ceil(S(PB) + S(36)))
        local bot = math.max(top, math.min(eh, math.floor(S(PB) + ST.PLATE_BOT * s - S(8))))
        gfx.a, gfx.mode = 1, 2            -- plain copy, the panel is solid
        gfx.blit(e.id, 1, 0, 0, 0, ew, top, cx, cy, ew, top)
        gfx.blit(e.id, 1, 0, 0, bot, ew, eh - bot, cx, cy + bot, ew, eh - bot)
        gfx.blit(e.id, 1, 0, 0, top, m, bot - top, cx, cy + top, m, bot - top)
        gfx.blit(e.id, 1, 0, ew - m, top, m, bot - top, cx + ew - m, cy + top, m, bot - top)
        gfx.mode = 0
      else
        brushed(w, H_UNITS * s)
        if c.kind == "strip" then
          local own = fcolor[c.tr] ~= nil
          local fc = tcolor[c.tr] or (folder_color_of(c.tr))
          if fc then
            -- folder: erősebb, a hozzá tartozó sávok: halványabb háttér a folder színében
            rgb(fc[1], fc[2], fc[3], own and 0.13 or 0.06)
            rect(cx, vtop, w, H_UNITS * s)
          end
        end
      end
      if c.kind ~= "addtrk" then preset_bar(c) end
      cy = vtop + math.floor(S(PB))
      bus_ctx = false
      LABEL_W = 40
      STRETCH = ((c.kind == "strip" or c.kind == "bare") and ST.STRIP) or (c.kind == "master" or c.kind == "masterplain") and ST.MASTER
                or (c.kind == "aux" and (c.gc and c.bkind == "group" and ST.AUXG or ST.AUXFX)) or ST.COMMON
      local T0 = reaper.time_precise()
      if c.kind == "strip" then draw_strip(c.tr, c.fx); ST.sec("d_strip", T0); ST.SEC.n_strip = (ST.SEC.n_strip or 0) + 1
      elseif c.kind == "aux" then
        STRETCH = ST.mixU(ST.aux_stretch(c, STRETCH))
        ST.cards_begin("aux" .. tostring(c.tr), cx)
        FLOW_HX = W_AUX / 160
        local okc, errc = pcall(draw_aux, c.tr, c.k)
        FLOW_HX = 1
        ST.cards_end()
        if not okc then error(errc, 0) end
      elseif c.kind == "bare" then ST.draw_bare(c.tr)
      elseif c.kind == "auxret" then draw_aux_returns()
      elseif c.kind == "addtrk" then draw_addtrack(c.w)
      elseif c.kind == "master" then
        ST.cards_begin("master", cx)
        FLOW_HX = W_MASTER / 340          -- the master is drawn in 340 design units and spread to its width (buttons keep their size)
        local okc, errc = pcall(draw_master, c.tr, c.fx)
        ST.sec("d_master", T0)
        FLOW_HX = 1
        ST.cards_end()
        if not okc then error(errc, 0) end
      else draw_master_plain(c.tr) end
      STRETCH = nil
      screw(8, H_UNITS - PB - 8); screw(c.w - 8, H_UNITS - PB - 8)
    end
    c.x0, c.x1 = math.floor(x), math.floor(x + c.w * s)
    if c.tr and (c.kind == "strip" or c.kind == "bare" or c.kind == "aux") and reaper.ValidatePtr2(0, c.tr, "MediaTrack*") then
      local sel = reaper.IsTrackSelected(c.tr)
      local act = c.tr == reaper.GetLastTouchedTrack()
      if sel or act then
        local H = math.floor(H_UNITS * s)
        local th = act and math.max(3, math.floor(S(3))) or math.max(2, math.floor(S(1.6)))
        if act then gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3]) else gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3], 0.55) end
        rect(c.x0, vtop, c.x1 - c.x0, th); rect(c.x0, vtop + H - th, c.x1 - c.x0, th)
        rect(c.x0, vtop, th, H); rect(c.x1 - th, vtop, th, H)
      end
      -- bal klikk az oszlop üres részén = sáv kijelölése
      if c.kind == "strip" or c.kind == "bare" then ST.strip_cols[#ST.strip_cols + 1] = { tr = c.tr, x0 = c.x0, x1 = c.x1 } end
      add_hit(c.x0, vtop, c.x1, vtop + math.floor(H_UNITS * s), { type = "colsel", tr = c.tr })
      table.insert(hits, 1, table.remove(hits))      -- a legalsó rétegbe (minden vezérlő alá)
    end
    x = x + (c.w + GAP) * s
  end
  -- folder-keret: a folder és a hozzá tartozó sávok oszlopai köré a folder színével (beágyazva beljebb)
  do
    local H = math.floor(H_UNITS * s)
    for i, c in ipairs(cols) do
      if c.kind == "strip" and c.folder and fcolor[c.tr] then
        local last = i
        if not folded[reaper.GetTrackGUID(c.tr)] then
          for j = i + 1, #cols do
            local cj = cols[j]
            if cj.kind ~= "strip" and cj.kind ~= "bare" then break end
            local p, inside = reaper.GetParentTrack(cj.tr), false
            while p do if p == c.tr then inside = true break end p = reaper.GetParentTrack(p) end
            if not inside then break end
            last = j
          end
        end
        local fc = fcolor[c.tr]
        local inset = 1 + (c.depth or 0) * 4
        local th = math.max(2, math.floor(S(2.5)))
        local x0, x1 = c.x0 - 2 + inset, cols[last].x1 + 1 - inset
        local y0, y1 = vtop + inset, vtop + H - inset
        rgb(fc[1], fc[2], fc[3], 0.95)
        rect(x0, y0, x1 - x0, th)                 -- fent
        rect(x0, y1 - th, x1 - x0, th)            -- lent
        rect(x0, y0, th, y1 - y0)                 -- bal
        rect(x1 - th, y0, th, y1 - y0)            -- jobb
        -- a folder neve: a folder oszlopában, a + PLUGIN és az IN 1 sor között, középre
        local ly = ST.fold_lbl[c.tr]
        if ly then
          -- minden folder-név egy vonalban: a legalacsonyabb insert-sor alatti közös sáv közepén
          local top = ly[1]
          for _, v in pairs(ST.fold_lbl) do top = math.max(top, v[1]) end
          ly = { top, ly[2] }
        end
        if show_txt and ly and (not PD or (PD >= c.x0 and PD < c.x1)) then
          local _, nm = reaper.GetTrackName(c.tr)
          gfx.setfont(2, "Arial", math.max(10, math.floor(11.2 * s * FSE() + 0.5)), string.byte("b"))   -- 8 -> 11.2
          local cw = c.x1 - c.x0 - S(16)
          -- in capitals; the track's own name stays as he wrote it. Accented letters: á–þ and ő, ű
          local t = nm:upper():gsub("\xC3([\xA0-\xB6\xB8-\xBE])", function(b) return "\xC3" .. string.char(b:byte() - 32) end)
            :gsub("\xC5\x91", "\xC5\x90"):gsub("\xC5\xB1", "\xC5\xB0")
          while #t > 1 and gfx.measurestr(t) > cw - S(12) do t = utf8_chop(t) end
          local tw, th2 = gfx.measurestr(t)
          local ph = th2 + S(4)
          if ly[2] - ly[1] >= ph then
            local pw = tw + S(12)
            local px = math.floor((c.x0 + c.x1) / 2 - pw / 2)
            local py = math.floor((ly[1] + ly[2]) / 2 - ph / 2)
            gfx.set(fc[1], fc[2], fc[3], 1); ST.rbox(px, py, pw, ph, ph / 2)
            local lum = 0.299 * fc[1] + 0.587 * fc[2] + 0.114 * fc[3]
            if lum > 0.5 then gfx.set(0.06, 0.06, 0.07) else gfx.set(0.96, 0.96, 0.97) end
            no_flip = true
            gfx.x, gfx.y = px + (pw - tw) / 2, py + (ph - th2) / 2; gfx.drawstr(t)
            no_flip = false
          end
        end
      end
    end
  end

  -- vízszintes görgetősáv
  if maxscroll > 0 then
    local R = RET()
    local bar_y = gfx.h - tbh - 13 * R
    rgb(0.18, 0.18, 0.19); rect(0, bar_y, gfx.w, 12 * R)
    local tw = gfx.w * gfx.w / total_w
    local tx = (gfx.w - tw) * scroll / maxscroll
    rgb(0.55, 0.55, 0.57); rect(tx, bar_y + 2 * R, tw, 8 * R)
    add_hit(0, bar_y, gfx.w, bar_y + 12 * R, { type = "scroll", maxscroll = maxscroll, tw = tw })
  end
  if PD then
    hits, tips, ST.insdrop, ST.insdrop_rows, ST.MODH, ST.strip_cols, ST.FOLD_U, ST.FOLD_ACC, ST.AUXB = table.unpack(keep, 1, 9)
    return
  end
  if vmax > 0 then
    local R = RET()
    local area = gfx.h - tbh - 16 * R
    local bh = area * area / (area + vmax)
    local by = (area - bh) * vscroll / vmax
    rgb(0, 0, 0, 0.35); rect(gfx.w - 8 * R, 0, 8 * R, area)
    rgb(1.0, 0.68, 0.18, 0.75); rect(gfx.w - 7 * R, by, 6 * R, bh)
  end
  local T1 = reaper.time_precise()
  draw_transport(); T1 = ST.sec("d_transport", T1)
  if ST.ASU and ST.ASU.S.open then
    local Hh_ = gfx.h - tbh
    local keep = {}
    for _, h in ipairs(hits) do if h[2] >= Hh_ then keep[#keep + 1] = h end end
    hits = keep; tips = {}
    ST.ASU.draw(ST.as_env(), tbh)
  elseif sheet.open then draw_sheet()
  elseif ST.PRJ.open then ST.PRJ.draw(tbh)
  elseif ST.PLG.open then ST.PLG.draw(tbh)
  elseif ST.MXP.open then ST.MXP.draw(tbh)
  elseif ST.ADV.open then ST.ADV.draw(tbh)
  elseif ST.INF.open then ST.INF.draw(tbh)
  elseif ST.TRN.open then ST.TRN.draw(tbh)
  elseif REF.KT.open then REF.KT.draw(tbh)
  elseif REF.open then REF.draw(tbh)
  else draw_tips() end
  if ST.ASU and ST.ASU.S.guide and not ST.ASU.S.open then ST.ASU.draw_guide(ST.as_env()) end
  ST.sec("d_overlay", T1)
end

local function knob_step(k, dir)
  local v = k.get()
  if k[11] then
    k.set(math.max(k[4], math.min(k[5], math.floor(v + 0.5) + dir)))
  else
    k.set(t2v(v2t(v, k[4], k[5], k[8]) + dir * 0.02, k[4], k[5], k[8]))
  end
end

local function fader_edit(tr)
  local db = lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL"))
  local _, nm = reaper.GetTrackName(tr)
  local ok, txt = reaper.GetUserInputs(TITLE .. " – " .. nm, 1, "Volume (dB; -inf … +12):,extrawidth=40",
    db <= -149 and "-inf" or string.format("%.1f", db))
  if not ok then return end
  local l = txt:lower():gsub(",", ".")
  local v = l:find("inf") and -150 or tonumber(l:match("[-+]?%d*%.?%d+") or "")
  if v then reaper.SetMediaTrackInfo_Value(tr, "D_VOL", db2lin(math.min(12, v))) end
end

local pending_click = nil
-- ---------------------------------------------------------------- inline value entry
-- "a paraméterek számbevitele csak két kattintásra jöjjön elő … és ott ugorjon fel a beviteli mező ahol a paraméter van"
-- Double-click a knob / fader = a small entry field right there, in the Console window (no dialog that opens elsewhere).
-- It reuses each control's own entry logic (units, "off", "1.2k" …): the control's edit function is run with
-- reaper.GetUserInputs answered by the field – once to read the shown value, once with what you typed.
-- Enter / click outside = set, Esc = cancel.
ST.IE = nil
function ST.ie_call(fn, answer)
  local real = reaper.GetUserInputs
  local cap, def
  reaper.GetUserInputs = function(t, n, c, d) cap, def = c, d; if answer then return true, answer end return false, d end
  local ok, err = pcall(fn)
  reaper.GetUserInputs = real
  if not ok then reaper.ShowConsoleMsg("[Console] value entry: " .. tostring(err) .. "\n") end
  return cap, def
end
function ST.ie_open(fn, x, y)
  ST.U.begin("value")
  local cap, def = ST.ie_call(fn, nil)
  ST.U.commit()
  if cap == nil then return end           -- the control acted without asking (e.g. an OFF send jumps to -10 dB)
  ST.IE = { fn = fn, text = def or "", sel = true, x = x, y = y,
            hint = (cap or ""):gsub(",extrawidth=%d+", ""):gsub(":$", ""), t0 = reaper.time_precise() }
end
function ST.ie_commit()
  local e = ST.IE; ST.IE = nil
  if not e then return end
  ST.U.begin("typed value")
  ST.ie_call(e.fn, e.text)
  ST.U.commit()
end
function ST.ie_key(c)
  local e = ST.IE
  if not e then return false end
  if c == 13 then ST.ie_commit()
  elseif c == 27 then ST.IE = nil
  elseif c == 8 then
    if e.sel then e.text = "" else e.text = e.text:sub(1, -2) end; e.sel = false
  elseif c >= 32 and c < 127 then
    if e.sel then e.text = "" end
    e.sel = false; e.text = e.text .. string.char(c)
  else return c ~= 0 end
  return true
end
function ST.ie_draw()
  local e = ST.IE
  if not e then return end
  gfx.setfont(2, "Arial", math.max(11, math.floor(13 * s + 0.5)), string.byte("b"))
  local tw, th = gfx.measurestr(e.text .. "  ")
  gfx.setfont(2, "Arial", math.max(9, math.floor(10 * s + 0.5)))
  local hw = gfx.measurestr(e.hint)
  local w = math.max(tw, hw, 70) + 16
  local h = th * 2 + 14
  local x = math.max(2, math.min(gfx.w - w - 2, e.x - w / 2))
  local y = math.max(2, math.min(gfx.h - h - 2, e.y - h / 2))
  e.box = { x, y, x + w, y + h }
  gfx.set(0, 0, 0, 0.55); gfx.rect(x + 3, y + 3, w, h, 1)
  gfx.set(0.12, 0.13, 0.15); gfx.rect(x, y, w, h, 1)
  gfx.set(ST.ACC and ST.ACC[1] or 0.4, ST.ACC and ST.ACC[2] or 0.8, ST.ACC and ST.ACC[3] or 1); gfx.rect(x, y, w, h, 0)
  gfx.set(0.62, 0.64, 0.70); gfx.x, gfx.y = x + 8, y + 5; gfx.drawstr(e.hint)
  gfx.setfont(2, "Arial", math.max(11, math.floor(13 * s + 0.5)), string.byte("b"))
  local ty = y + h - th - 6
  if e.sel and e.text ~= "" then
    local sw = gfx.measurestr(e.text)
    gfx.set(ST.ACC and ST.ACC[1] or 0.4, ST.ACC and ST.ACC[2] or 0.8, ST.ACC and ST.ACC[3] or 1, 0.45); gfx.rect(x + 7, ty - 1, sw + 2, th + 2, 1)
  end
  gfx.set(0.95, 0.95, 0.97); gfx.x, gfx.y = x + 8, ty; gfx.drawstr(e.text)
  if (math.floor((reaper.time_precise() - e.t0) * 2) % 2) == 0 then
    local cx = x + 8 + gfx.measurestr(e.text) + 1
    gfx.line(cx, ty, cx, ty + th, 1)
  end
end
-- ======================================================================= CONSOLE UNDO / REDO
-- Minden Console-mozdulat (tekerő, fader, gomb, menü, beírt érték, görgetés) visszavonható.
-- Kattintás előtt pillanatkép a Console állapotáról (fader, pan, mute, solo, plugin be/ki, a Console
-- panelek összes paramétere, a 3rd party strip fő paraméterei), utána újra – a különbség egy lépés.
-- A transport UNDO / REDO (és Cmd+Z / Cmd+Shift+Z a Console ablakában) előbb ezt a listát használja,
-- ha a legutóbbi művelet a Console-ban történt; különben a REAPER saját visszavonását.
ST.U = { stack = {}, redo = {}, cur = nil, MAX = 300 }
function ST.U.fxi(tr, guid)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do if reaper.TrackFX_GetFXGUID(tr, i) == guid then return i end end
  return -1
end
function ST.U.snap()
  local out = {}
  local function tracks()
    local t = { reaper.GetMasterTrack(0) }
    for i = 0, reaper.CountTracks(0) - 1 do t[#t + 1] = reaper.GetTrack(0, i) end
    return t
  end
  for _, tr in ipairs(tracks()) do
    local g = reaper.GetTrackGUID(tr)
    for _, k in ipairs({ "D_VOL", "D_PAN", "B_MUTE", "I_SOLO", "B_PHASE", "D_WIDTH" }) do
      out[g .. "|" .. k] = { tr = tr, k = k, v = reaper.GetMediaTrackInfo_Value(tr, k) }
    end
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
      local fg = reaper.TrackFX_GetFXGUID(tr, i)
      out[fg .. "|en"] = { tr = tr, fg = fg, v = reaper.TrackFX_GetEnabled(tr, i) and 1 or 0 }
    end
    local ctrls = { L.find_ctrl(tr), G.find_ctrl(tr) }
    if tr == reaper.GetMasterTrack(0) then ctrls[#ctrls + 1] = M.find_ctrl(tr) end
    for n, c in ipairs(ctrls) do
      if c >= 0 then
        local fg = reaper.TrackFX_GetFXGUID(tr, c)
        for p = 0, math.min(reaper.TrackFX_GetNumParams(tr, c) - 1, 120) do
          out[fg .. "|" .. p] = { tr = tr, fg = fg, p = p, v = (reaper.TrackFX_GetParam(tr, c, p)) }
        end
      end
    end
  end
  return out
end
function ST.U.apply(e, v)
  if not reaper.ValidatePtr2(0, e.tr, "MediaTrack*") then return end
  if e.k then reaper.SetMediaTrackInfo_Value(e.tr, e.k, v); return end
  if e.set then e.set(v); return end
  local i = ST.U.fxi(e.tr, e.fg)
  if i < 0 then return end
  if e.p == nil then reaper.TrackFX_SetEnabled(e.tr, i, v > 0.5)
  elseif e.norm then reaper.TrackFX_SetParamNormalized(e.tr, i, e.p, v)
  else reaper.TrackFX_SetParam(e.tr, i, e.p, v) end
end
-- interakció kezdete (k = a megfogott tekerő, ha az; saját get / set-tel, pl. egy 3rd party plugin paramétere)
function ST.U.begin(desc, k)
  if ST.U.cur then return end
  ST.U.cur = { desc = desc or "Console", s0 = ST.U.snap(), k = k, kv = k and k.get() }
end
function ST.U.commit(merge_key)
  local c = ST.U.cur
  if not c then return end
  ST.U.cur = nil
  local s1 = ST.U.snap()
  local ch = {}
  for key, a in pairs(s1) do
    local b = c.s0[key]
    if b and math.abs((b.v or 0) - (a.v or 0)) > 1e-9 then ch[#ch + 1] = { e = a, old = b.v, new = a.v } end
  end
  if c.k and c.kv ~= nil then
    local nv = c.k.get()
    if nv and math.abs(nv - c.kv) > 1e-9 then
      local k = c.k
      local dup = false
      -- ha a tekerő paramétere már szerepel a pillanatképben, ne kétszer
      if #ch > 0 then for _, x in ipairs(ch) do if math.abs((x.new or 0) - nv) < 1e-9 and math.abs((x.old or 0) - c.kv) < 1e-9 then dup = true end end end
      if not dup then ch[#ch + 1] = { e = { tr = reaper.GetMasterTrack(0), set = function(v) k.set(v) end }, old = c.kv, new = nv } end
    end
  end
  if #ch == 0 then return end
  local now = reaper.time_precise()
  local last = ST.U.stack[#ST.U.stack]
  if merge_key and last and last.mk == merge_key and now - last.t < 1.5 then
    -- görgetés: az egymás utáni lépések egy visszavonási lépésbe kerülnek
    for _, x in ipairs(ch) do
      local found = false
      for _, y in ipairs(last.ch) do if y.e == x.e or (y.e.fg and y.e.fg == x.e.fg and y.e.p == x.e.p and y.e.norm == x.e.norm) or (y.e.k and y.e.k == x.e.k and y.e.tr == x.e.tr) then y.new = x.new; found = true end end
      if not found then last.ch[#last.ch + 1] = x end
    end
    last.t = now
    return
  end
  ST.U.stack[#ST.U.stack + 1] = { ch = ch, desc = c.desc, t = now, mk = merge_key, rd = reaper.Undo_CanUndo2(0) or "" }
  if #ST.U.stack > ST.U.MAX then table.remove(ST.U.stack, 1) end
  ST.U.redo = {}
end
function ST.U.mine()
  -- a legutóbbi művelet a Console-é, ha azóta a REAPER-ben nem keletkezett új visszavonási pont
  local last = ST.U.stack[#ST.U.stack]
  return last and (reaper.Undo_CanUndo2(0) or "") == (last.rd or "")
end
function ST.U.undo()
  ST.U.cur = nil
  if ST.U.mine() then
    local e = table.remove(ST.U.stack)
    for i = #e.ch, 1, -1 do ST.U.apply(e.ch[i].e, e.ch[i].old) end
    ST.U.redo[#ST.U.redo + 1] = e
    ST.U.msg, ST.U.msg_t = "Undo: " .. e.desc, reaper.time_precise()
  else
    reaper.Main_OnCommand(40029, 0)
  end
end
function ST.U.redo_()
  ST.U.cur = nil
  local e = ST.U.redo[#ST.U.redo]
  if e and (reaper.Undo_CanUndo2(0) or "") == (e.rd or "") then
    table.remove(ST.U.redo)
    for _, x in ipairs(e.ch) do ST.U.apply(x.e, x.new) end
    ST.U.stack[#ST.U.stack + 1] = e
    ST.U.msg, ST.U.msg_t = "Redo: " .. e.desc, reaper.time_precise()
  else
    reaper.Main_OnCommand(40030, 0)
  end
end

-- wheel movement -> n: the part of the control's whole range to move by; whole: full steps for values that only jump.
-- Measured on the user's trackpad (1.101.448, trackpad_log.txt, 2026-12-26 20:42): a gentle stroke brings about 1000 units, a
-- wheel notch about 60, a flick up to 2000 in one frame; 8000 = the whole range, at most 260 a frame. Glide: macOS goes on
-- sending an evenly dying movement after the fingers are lifted – two frames together (its events do not fall evenly on the
-- frames) that get smaller four times running are the glide; it ends with a pause, a turn or a new push
function ST.wheel(d, h, now)
  local W, key = ST.WS, h.type == "knob" and h.k[1] or h.type
  if not W or now - W.t > 0.15 or W.h ~= key or W.tr ~= h.tr then
    W = { h = key, tr = h.tr }
    ST.WS = W
  end
  W.t = now
  local up, a = d > 0, math.abs(d)
  if W.up ~= up then W.up, W.a1, W.e1, W.peak, W.down, W.glide, W.acc = up, a, 2 * a, 0, 0, false, 0 end
  local e = a + W.a1
  if e < W.e1 * 0.995 and e > W.e1 * 0.55 then W.down = W.down + 1
  elseif e > W.e1 * 1.06 then
    W.down = 0
    if W.glide then W.glide, W.peak = false, 0 end
  end
  W.peak = math.max(W.peak, e)
  if W.down >= 4 and W.peak > 300 then W.glide = true end
  W.a1, W.e1 = a, e
  if W.glide then return 0, 0 end
  local m = (up and 1 or -1) * math.min(a, 260)
  if (gfx.mouse_cap & 8) == 8 then m = m / 5 end          -- Shift = fine, as when dragging
  W.acc = W.acc + m / 90
  local whole = W.acc >= 1 and math.floor(W.acc) or W.acc <= -1 and math.ceil(W.acc) or 0
  W.acc = W.acc - whole
  return m / 8000, whole
end
local function mouse()
  local mx, my, cap = gfx.mouse_x, gfx.mouse_y, gfx.mouse_cap
  local press_l = (cap & 1) == 1 and (last_cap & 1) == 0
  local press_r = (cap & 2) == 2 and (last_cap & 2) == 0
  local h = find_hit(mx, my)
  if press_l then ST.DRAG_X, ST.DRAG_Y = mx, my end

  -- dupla kattintás tekerőn / faderen = alapérték (0, közép, 0 dB); az egyszeri kattintás
  -- (érték beírása) csak a dupla-katt ablak letelte után nyílik meg
  local now = reaper.time_precise()
  if ST.WU and (now - ST.WU.t > 0.4 or press_l or press_r) then
    if ST.U.cur == ST.WU.u then ST.U.commit(ST.WU.k) end
    ST.WU = nil
  end      -- the wheel gesture before is closed first
  -- the value entry field is open: a click outside it sets the value (a click inside does nothing)
  if press_l and ST.IE then
    local b = ST.IE.box
    if not b or mx < b[1] or mx > b[3] or my < b[2] or my > b[4] then ST.ie_commit() end
    press_l = false
  end
  if press_l and h and pending_click and pending_click.dbl and now < pending_click.t
     and math.abs(mx - pending_click.x) < 6 and math.abs(my - pending_click.y) < 6
     and (h.type == "knob" or h.type == "fader") then
    -- double-click = the value entry field, right here (default value: right-click)
    local f = pending_click.dbl
    pending_click = nil
    f()
    drag = { kind = "none" }
    press_l = false
  end
  if press_l and h and pending_click and now < pending_click.t
     and math.abs(mx - pending_click.x) < 6 and math.abs(my - pending_click.y) < 6
     and (h.type == "knob" or h.type == "fader") then
    pending_click = nil
    ST.U.begin("default value", h.type == "knob" and h.k or nil)
    if h.type == "knob" then
      local k = h.k
      local d = k[6]
      if k.dbl then k.dbl()
      elseif d == nil and k.dflt then
        local nv = k.dflt()
        if nv then k.set(nv) end
      elseif d ~= nil then k.set(d) end
    else
      reaper.SetMediaTrackInfo_Value(h.tr, "D_VOL", 1)
    end
    ST.U.commit()
    drag = { kind = "none" }
    press_l = false
  end
  if ST.RC then
    local q = ST.RC
    if gfx.mouse_wheel ~= 0 or press_l or math.abs(mx - q.x) > 12 or math.abs(my - q.y) > 12 then ST.RC = nil
    elseif now >= q.t then
      ST.RC = nil
      ST.U.begin("default value", q.h.type == "knob" and q.h.k or nil)
      if q.h.type == "knob" then if q.h.k[6] ~= nil then q.h.k.set(q.h.k[6]) end
      elseif reaper.ValidatePtr2(0, q.h.tr, "MediaTrack*") then reaper.SetMediaTrackInfo_Value(q.h.tr, "D_VOL", 1) end
      ST.U.commit()
    end
  end
  if ST.INSCLK and now >= ST.INSCLK.t then
    local q = ST.INSCLK
    ST.INSCLK = nil
    if reaper.ValidatePtr(q.h.tr, "MediaTrack*") then q.h.click() end
  end
  if pending_click and now >= pending_click.t then
    local fn = pending_click.fn
    local pk0 = pending_click.k
    pending_click = nil
    if fn then
      ST.U.begin("typed value", pk0)
      fn()
      ST.U.commit()
    end
  end

  if press_l and h and h.type ~= "hold" and h.type ~= "scroll" and h.type ~= "sheet" and h.type ~= "jog" then
    ST.U.begin(h.type == "knob" and (h.k[9] ~= "" and h.k[9] or "knob") or (h.type == "fader" and "fader" or "button"), h.type == "knob" and h.k or nil)
  end
  if press_l and h then
    if h.type == "colsel" then
      select_track(h.tr)
      -- drag a channel's empty area sideways = a new place in the Console – a folder moves with its tracks
      if h.tr ~= reaper.GetMasterTrack(0) then drag = { kind = "strip", h = h, x0 = mx, y0 = my, moved = false } end
    elseif h.type == "btn" and h.dbl and ST.lastbtn and now - ST.lastbtn.t < 0.35
           and math.abs(mx - ST.lastbtn.x) < 6 and math.abs(my - ST.lastbtn.y) < 6 then
      ST.lastbtn = nil
      h.dbl()
    elseif h.type == "btn" then
      h.click()
      ST.lastbtn = h.dbl and { t = now, x = mx, y = my } or nil
    elseif h.type == "insrow" then
      drag = { kind = "ins", h = h, x0 = mx, y0 = my, moved = false }
    elseif h.type == "modh" then
      drag = { kind = "modh", h = h, x0 = mx, y0 = my, moved = false }
    elseif h.type == "mrow" then
      drag = { kind = "mrow", h = h, x0 = mx, y0 = my, moved = false }
    elseif h.type == "knob" then
      local k = h.k
      drag = { kind = "knob", k = k, t = v2t(k.get(), k[4], k[5], k[8]), y = my, y0 = my, x = mx, x0 = mx, moved = false }
    elseif h.type == "fader" then
      local pos = reaper.DB2SLIDER(lin2db(reaper.GetMediaTrackInfo_Value(h.tr, "D_VOL"))) / 1000
      drag = { kind = "fader", h = h, pos = pos, raw = pos, y = my, y0 = my, moved = false }
    elseif h.type == "scroll" then
      drag = { kind = "scroll", h = h, x = mx, s0 = scroll }
    elseif h.type == "jog" then
      local b = ST.lastbtn
      if b and b.jog and now - b.t < 0.4 and math.abs(mx - b.x) < 6 and math.abs(my - b.y) < 6 then ST.lastbtn = nil; ST.JOG.back(); drag = { kind = "none" }
      else ST.lastbtn = { t = now, x = mx, y = my, jog = true }; drag = { kind = "jog", r = h.r, x = mx, y = my } end
    elseif h.type == "hold" then
      h.fn(); drag = { kind = "hold", fn = h.fn, t = reaper.time_precise() + 0.35 }
    elseif h.type == "tempo" then
      local _, _, bpm = reaper.TimeMap_GetTimeSigAtTime(0, reaper.GetCursorPosition())
      drag = { kind = "tempo", h = h, bpm = bpm, y = my, y0 = my, moved = false }
    end
  elseif press_r then
    if h and h.type ~= "sheet" then ST.U.begin("right-click", h.type == "knob" and h.k or nil) end
    if h and h.rclick then h.rclick()
    elseif h and (h.type == "knob" or h.type == "fader") then
      -- default value – but on a trackpad two fingers that touch down to scroll are often taken for a right-click, and the fader
      -- jumped to 0 dB "by itself": it waits a moment, a scroll cancels it
      if not (ST.WS and now - ST.WS.t < 0.6) then ST.RC = { h = h, t = now + 0.3, x = mx, y = my } end
    elseif h and h.type == "colsel" and h.tr and ST.strip_menu(h.tr) then
      -- strip menu handled (copy / paste strip settings)
    elseif not h or h.type == "colsel" then
      gfx.x, gfx.y = mx, my
      local d = gfx.dock(-1)
      local al = reaper.GetExtState("Console", "auto_layout") ~= "0"
      local rm = reaper.GetExtState("Console", "replace_mcp") ~= "0"
      local lm, ln = ST.lang_menu()
      local aa = reaper.GetExtState("Console", "auto_arm") ~= "0"
      lm = lm .. (aa and "!" or "") .. "Arm the selected track for recording automatically||"; ln = ln + 1
      local na0 = ln
      lm = lm .. "Downloads…|Report a problem…||"; ln = ln + 2
      local keyi = ST.is_approver() or reaper.GetExtState("Console", "upd_key_set") == "1"   -- only the workshop needs a key
      local nl0 = ln      -- (Name tracks from audio moved to the main toolbar in 1.101.24)
      local ch = gfx.showmenu(lm .. ((d & 1) == 1 and "Float window" or "Dock") ..
        "||" .. (al and "!" or "") .. "Auto layout (2 screens: Console on 2nd screen / 1 screen: docked under TCP)" ..
        "|" .. (rm and "!" or "") .. "Replace the REAPER mixer (MCP) with the Console" ..
        "|" .. (TH.enabled() and "!" or "") .. "Console Modern theme for REAPER (TCP in the Console look)" ..
        "|" .. (reaper.GetExtState("Console", "tcp_lock") == "1" and "!" or "") .. "Track view: recording and editing only (tracks are added / deleted in the Console)" ..
        "||>" .. ST.upd_menu_head() .. "|" .. ST.upd_menu_first() .. "||" ..
        (reaper.GetExtState("Console", "upd_auto") ~= "0" and "!" or "") .. "Look for new versions automatically|" ..
        (reaper.GetExtState("Console", "upd_autoinst") ~= "0" and "!" or "") .. "Install new versions automatically|" .. (keyi and "Set GitHub read key…|" or "") .. "<" .. ST.rv_menu_item() ..
        "|>Restore IYLAV defaults|Install IYLAV main toolbar again (yours is backed up)…|<Apply IYLAV default view again (transport bar shown, REAPER mixer closed)" ..
        (ST.is_approver() and "||" .. ST.approve_item() .. "|Sign the helper programs (Apple Developer ID)…" or ""))
      if ch == na0 then ST.set_auto_arm(not aa); ch = 0
      elseif ch == nl0 then dofile(dir .. "report_lib.lua").run(); ch = 0
      elseif ch == nl0 - 1 then ST.downloads(); ch = 0
      elseif nl0 > 1 and ch >= 1 and ch < nl0 - 1 then ST.set_lang(ch == 2 and "hu" or "en"); ch = 0
      elseif ln > 0 and ch > ln then ch = ch - ln end
      if ch >= 6 then ch = ch + 3 end      -- the Console look submenu was retired (2026-12-19): item numbers stay
      if not keyi and ch >= 12 then ch = ch + 1 end
      if ch == 13 then ST.rv_install(); ch = 0 elseif ch > 13 then ch = ch - 1 end   -- 13 = the REAPER update (2026-12-18)
      -- 1 dock | 2 auto layout | 3 replace MCP | 4 theme | 5 track view lock | (6-8 look: retired) |
      -- 9-12 updates | 13-14 restore defaults | 15 approve a release, 16 sign the helpers (only on the approver's Mac)
      if ch == 0 then
      elseif ch == 15 or ch == 16 then
        local id = reaper.AddRemoveReaScript(true, 0, dir .. (ch == 15 and "IYLAV - Approve release.lua" or "IYLAV - Sign helpers.lua"), true)
        if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
      elseif ch == 1 then gfx.dock((d & 1) == 1 and 0 or 1)
      elseif ch == 2 then reaper.SetExtState("Console", "auto_layout", al and "0" or "1", true)
      elseif ch == 3 then reaper.SetExtState("Console", "replace_mcp", rm and "0" or "1", true)
      elseif ch == 4 then TH.set_enabled(not TH.enabled(), dir)
      elseif ch == 5 then
        local lock = reaper.GetExtState("Console", "tcp_lock") ~= "1"
        reaper.SetExtState("Console", "tcp_lock", lock and "1" or "0", true)
        local changed = lock and ST.TB.lock_empty_tcp() or (not lock and ST.TB.unlock_empty_tcp())
        if changed then ST.restart_ask(lock and "The + (add track) button under the tracks is removed." or "The + (add track) button under the tracks is back.") end
      elseif ch == 9 then
        local st, latest = reaper.GetExtState("Console", "upd_state"), reaper.GetExtState("Console", "upd_latest")
        if st:match("^restart ") then
          reaper.SetExtState("Console", "upd_cmd", "restart", false)
        elseif latest ~= "" and not st:match("^installing") then reaper.SetExtState("Console", "upd_cmd", "install", false)
        elseif not st:match("^installing") then reaper.SetExtState("Console", "upd_cmd", "check", false) end
      elseif ch == 10 then ST.upd_auto_toggle()
      elseif ch == 11 then reaper.SetExtState("Console", "upd_autoinst", reaper.GetExtState("Console", "upd_autoinst") ~= "0" and "0" or "1", true)
      elseif ch == 12 then reaper.SetExtState("Console", "upd_cmd", "key", false)
      elseif ch == 13 then
        if reaper.MB("Replace REAPER's main toolbar with IYLAV toolbar?\n\n(Console Mixer, virtual MIDI keyboard, freeze / unfreeze, media explorer, MIDI editor…)\n"
          .. "Your current menus and toolbars are backed up to reaper-menu.backup.ini. The new toolbar appears after a REAPER restart.", "IYLAV – toolbar", 1) == 1 then
          if ST.TB.install_toolbar() then ST.restart_ask("IYLAV toolbar is installed.") else reaper.MB("Could not write reaper-menu.ini.", "IYLAV", 0) end
        end
      elseif ch == 14 then ST.TB.apply_view()

      end
    end
  end

  if press_r then ST.U.commit() end
  -- gombnyomás (nem húzás): a változás azonnal egy lépés
  if press_l and not drag then ST.U.commit() end
  if drag and (cap & 1) == 1 then
    if drag.kind == "none" then
      -- dupla kattintás után (alapérték beállítva): a gomb felengedéséig nincs teendő
    elseif drag.kind == "hold" then
      if reaper.time_precise() >= drag.t then drag.fn(); drag.t = reaper.time_precise() + 0.06 end
    elseif drag.kind == "jog" then
      local px = (mx - drag.x) + (drag.y - my)
      if px ~= 0 then ST.JOG.move(px / (2 * math.pi * drag.r) * ST.JOG.TURN * ((cap & 8) == 8 and 0.1 or 1)); drag.moved = true end
      drag.x, drag.y = mx, my
    elseif drag.kind == "tempo" then
      if math.abs(my - drag.y0) > 3 then drag.moved = true end
      if drag.moved then
        local fine = (cap & 8) == 8
        drag.bpm = math.max(20, math.min(400, drag.bpm + (drag.y - my) * (fine and 0.01 or 0.25)))
        reaper.SetCurrentBPM(0, math.floor(drag.bpm * 100 + 0.5) / 100, true)
        drag.y = my
      end
    elseif drag.kind == "scroll" then
      scroll = drag.s0 + (mx - drag.x) * total_w / gfx.w
    elseif drag.kind == "strip" then
      if math.abs(mx - drag.x0) > 12 then drag.moved = true end
      if drag.moved and ST.strip_cols and #ST.strip_cols > 0 then
        local _, nm = reaper.GetTrackName(drag.h.tr)
        font_small()
        local t = "MOVE  " .. (nm or "")
        local tw, th = gfx.measurestr(t)
        gfx.set(0, 0, 0, 0.75); gfx.rect(mx + 12, my - th - 6, tw + 10, th + 6, 1)
        gfx.set(1, 1, 1, 1); gfx.x, gfx.y = mx + 17, my - th - 3; gfx.drawstr(t)
        local lx = ST.strip_cols[#ST.strip_cols].x1 + 2
        for _, c in ipairs(ST.strip_cols) do if mx < (c.x0 + c.x1) / 2 then lx = c.x0 - 3; break end end
        gfx.set(ST.ACC and ST.ACC[1] or 0.4, ST.ACC and ST.ACC[2] or 0.8, ST.ACC and ST.ACC[3] or 1, 1)
        gfx.rect(lx - 1, 0, 3, gfx.h, 1)
      end
    elseif drag.kind == "mrow" then
      if math.abs(my - drag.y0) > 5 then drag.moved = true end
      local z = ST.mrow_zone
      if drag.moved and z and z.tr == drag.h.tr then
        font_small()
        local t = "MOVE  " .. (drag.h.name or "")
        local tw, th = gfx.measurestr(t)
        gfx.set(0, 0, 0, 0.75); gfx.rect(mx + 12, my - th - 6, tw + 10, th + 6, 1)
        gfx.set(1, 1, 1, 1); gfx.x, gfx.y = mx + 17, my - th - 3; gfx.drawstr(t)
        local ly = z.rows[#z.rows].y1 + 1
        for _, r in ipairs(z.rows) do if my < (r.y0 + r.y1) / 2 then ly = r.y0 - 1; break end end
        gfx.set(ST.ACC and ST.ACC[1] or 0.4, ST.ACC and ST.ACC[2] or 0.8, ST.ACC and ST.ACC[3] or 1, 1)
        gfx.rect(z.x0, ly - 1, z.x1 - z.x0, 2, 1)
      end
    elseif drag.kind == "modh" then
      if math.abs(mx - drag.x0) + math.abs(my - drag.y0) > 6 then drag.moved = true end
      if drag.moved then
        font_small()
        local t = "MOVE IN CHAIN  " .. (drag.h.title or "")
        local tw, th = gfx.measurestr(t)
        gfx.set(0, 0, 0, 0.75); gfx.rect(mx + 12, my - th - 6, tw + 10, th + 6, 1)
        gfx.set(1, 1, 1, 1); gfx.x, gfx.y = mx + 17, my - th - 3; gfx.drawstr(t)
        for _, z in ipairs(ST.MODH) do
          if z.tr == drag.h.tr and z.name ~= drag.h.name and mx >= z.x0 and mx <= z.x1 and my >= z.y0 and my <= z.y1 then
            gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3], 1); gfx.rect(z.x0, z.y1 - 2, z.x1 - z.x0, 2, 1)
          end
        end
      end
    elseif drag.kind == "ins" then
      if math.abs(mx - drag.x0) + math.abs(my - drag.y0) > 6 then drag.moved = true end
      if drag.moved then
        -- ghost label + target line under the mouse
        -- as in REAPER: onto another channel = copy (Option = move); within its own channel = move
        local mv = (cap & 16) == 16
        local t = (mv and "MOVE  " or "COPY  ") .. (drag.h.name or ""):gsub("^%u+%d?i?:%s*", "")
        font_small()
        local tw, th = gfx.measurestr(t)
        gfx.set(0, 0, 0, 0.75); gfx.rect(mx + 12, my - th - 6, tw + 10, th + 6, 1)
        gfx.set(1, 1, 1, 1); gfx.x, gfx.y = mx + 17, my - th - 3; gfx.drawstr(t)
        for _, z in ipairs(ST.insdrop) do
          if mx >= z.x0 and mx <= z.x1 and my >= z.y0 and my <= z.y1 then
            local ly = z.y1 - 2
            for _, r in ipairs(ST.insdrop_rows) do if r.tr == z.tr and my <= r.y1 and r.y0 < ly then ly = r.y0 - 1; break end end
            gfx.set(ST.ACC and ST.ACC[1] or 0.4, ST.ACC and ST.ACC[2] or 0.8, ST.ACC and ST.ACC[3] or 1, 1)
            gfx.rect(z.x0, ly - 1, z.x1 - z.x0, 2, 1)
          end
        end
      end
    else
      if math.abs(my - drag.y0) > 3 or (drag.x0 and math.abs(mx - drag.x0) > 3) then drag.moved = true end
      if drag.moved then
        local fine = (cap & 8) == 8
        if drag.kind == "knob" then
          local k = drag.k
          drag.traw = (drag.traw or drag.t) + (drag.y - my) / (fine and 1000 or 180)      -- goes on past the ends, as with the faders
          drag.t = math.max(0, math.min(1, drag.traw))
          k.set(t2v(drag.t, k[4], k[5], k[8], k[11]))
        else
          local h2 = drag.h
          -- raw goes on past both ends (1.101.449): coming back, the cap waits until the pointer is over it again. It was cut at the
          -- ends, so after every overshoot the cap ran beside the pointer
          drag.raw = drag.raw + (drag.y - my) / ((h2.y1 - h2.y0) * (fine and 5 or 1))
          drag.pos = math.max(0, math.min(1, drag.raw))
          reaper.SetMediaTrackInfo_Value(h2.tr, "D_VOL", db2lin(reaper.SLIDER2DB(drag.pos * 1000)))
        end
        drag.y = my
      end
    end
  elseif drag and (cap & 1) == 0 and drag.kind == "strip" then
    local d = drag
    drag = nil
    if d.moved and reaper.ValidatePtr(d.h.tr, "MediaTrack*") and ST.strip_cols and #ST.strip_cols > 0 then
      local before = reaper.CountTracks(0)
      local last = ST.strip_cols[#ST.strip_cols].tr
      before = math.floor(reaper.GetMediaTrackInfo_Value(last, "IP_TRACKNUMBER"))
      -- after the last channel: behind the last track of its folder
      local depth = 0
      for i = before - 1, reaper.CountTracks(0) - 1 do
        depth = depth + reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_FOLDERDEPTH")
        before = i + 1
        if depth <= 0 then break end
      end
      for _, c in ipairs(ST.strip_cols) do
        if mx < (c.x0 + c.x1) / 2 then before = math.floor(reaper.GetMediaTrackInfo_Value(c.tr, "IP_TRACKNUMBER")) - 1; break end
      end
      -- the track, and if it is a folder, its tracks with it
      local i0 = math.floor(reaper.GetMediaTrackInfo_Value(d.h.tr, "IP_TRACKNUMBER")) - 1
      local i1 = i0
      if reaper.GetMediaTrackInfo_Value(d.h.tr, "I_FOLDERDEPTH") > 0 then
        local dep = 0
        for i = i0, reaper.CountTracks(0) - 1 do
          dep = dep + reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_FOLDERDEPTH")
          i1 = i
          if dep <= 0 then break end
        end
      end
      if before < i0 or before > i1 + 1 then
        reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
        reaper.SetOnlyTrackSelected(reaper.GetTrack(0, i0))
        for i = i0 + 1, i1 do reaper.SetTrackSelected(reaper.GetTrack(0, i), true) end
        reaper.ReorderSelectedTracks(before, 0)
        reaper.SetOnlyTrackSelected(d.h.tr)
        reaper.PreventUIRefresh(-1); reaper.TrackList_AdjustWindows(false)
        reaper.Undo_EndBlock("Console: channel order", -1)
      end
    end
    ST.U.commit()
  elseif drag and (cap & 1) == 0 and drag.kind == "mrow" then
    local d = drag
    drag = nil
    local z = ST.mrow_zone
    if not d.moved then d.h.click()
    elseif z and z.tr == d.h.tr and reaper.ValidatePtr(d.h.tr, "MediaTrack*") then
      local at = #z.rows + 1
      for i, r in ipairs(z.rows) do if my < (r.y0 + r.y1) / 2 then at = i; break end end
      local order = {}
      for i, r in ipairs(z.rows) do
        if i == at then order[#order + 1] = d.h.key end
        if r.key ~= d.h.key then order[#order + 1] = r.key end
      end
      if at > #z.rows then order[#order + 1] = d.h.key end
      reaper.Undo_BeginBlock()
      M.set_colour_order(d.h.tr, order)
      reaper.Undo_EndBlock("Console: master COLOUR order", -1)
    end
    ST.U.commit()
  elseif drag and (cap & 1) == 0 and drag.kind == "modh" then
    local d = drag
    drag = nil
    if not d.moved then d.h.click()
    else
      for _, z in ipairs(ST.MODH) do
        if z.tr == d.h.tr and z.name ~= d.h.name and mx >= z.x0 and mx <= z.x1 and my >= z.y0 and my <= z.y1 then
          ST.mod_move(d.h.tr, d.h.name, z.name); break
        end
      end
    end
  elseif drag and (cap & 1) == 0 and drag.kind == "ins" then
    local d = drag
    drag = nil
    if not d.moved then
      -- double-click = its window at once, for every plug-in (JS too); a single click opens the swap list a moment later
      --  2026-12-20 17:19: one click = its window, every plug-in type (no swap list on a click any more)
      ST.INSCLK = nil
      ST.fx_click(d.h.tr, d.h.idx, cap)
    else
      for _, z in ipairs(ST.insdrop) do
        if mx >= z.x0 and mx <= z.x1 and my >= z.y0 and my <= z.y1 then
          local pos
          for _, r in ipairs(ST.insdrop_rows) do if r.tr == z.tr and my <= r.y1 then pos = r.idx; break end end
          if reaper.ValidatePtr(d.h.tr, "MediaTrack*") then
            IN.drop_fx(d.h.tr, d.h.idx, z.tr, pos, d.h.tr == z.tr or (cap & 16) == 16)   -- another channel = copy, Option = move
          end
          break
        end
      end
    end
    ST.U.commit()
  elseif drag and (cap & 1) == 0 then
    if not drag.moved and drag.kind ~= "none" then
      if drag.kind == "tempo" then drag.h.edit()
      elseif drag.kind == "knob" and drag.k.edit then
        -- double-click = back to the default; Alt+click = type a value
        local ed = drag.k.edit
        if (cap & 16) == 16 then ST.ie_open(ed, mx, my)
        else pending_click = { t = reaper.time_precise() + 0.40, x = mx, y = my } end
      elseif drag.kind == "fader" then
        local trk = drag.h.tr
        if (cap & 16) == 16 then ST.ie_open(function() fader_edit(trk) end, mx, my)
        else pending_click = { t = reaper.time_precise() + 0.40, x = mx, y = my } end
      end
    end
    drag = nil
    ST.U.commit()
  end

  if ST.ASU and ST.ASU.S.open and gfx.mouse_wheel ~= 0 then ST.ASU.wheel(gfx.mouse_wheel); gfx.mouse_wheel = 0 end
  if sheet.open and gfx.mouse_wheel ~= 0 then
    sheet.scroll = sheet.scroll - gfx.mouse_wheel * 0.6
    gfx.mouse_wheel = 0
  end
  -- a level or a knob under the wheel / two fingers: the step follows the size
  -- of the movement, and the glide a trackpad sends after the fingers have left it is dropped
  if gfx.mouse_wheel ~= 0 and ((drag and (drag.kind == "fader" or drag.kind == "knob")) or (h and (h.type == "knob" or h.type == "tempo" or h.type == "fader"))) then
    local n, whole = 0, 0
    if not drag and h then n, whole = ST.wheel(gfx.mouse_wheel, h, now) end
    local function hold(desc, key, k)            -- one gesture = one undo step
      if not ST.WU then ST.U.begin(desc, k); ST.WU = { u = ST.U.cur, k = key } end
      ST.WU.t = now
    end
    if n == 0 then
    elseif h.type == "knob" then
      local k = h.k
      if not k[11] then
        hold("knob", k, k)
        k.set(t2v(math.max(0, math.min(1, v2t(k.get(), k[4], k[5], k[8]) + n)), k[4], k[5], k[8]))
      elseif whole ~= 0 then hold("knob", k, k); knob_step(k, whole) end
    elseif h.type == "tempo" then
      if whole ~= 0 then
        local _, _, bpm = reaper.TimeMap_GetTimeSigAtTime(0, reaper.GetCursorPosition())
        reaper.SetCurrentBPM(0, math.floor((bpm + whole) * 100 + 0.5) / 100, true)
      end
    else
      hold("fader", "fader" .. tostring(h.tr))
      -- in fader positions, not in dB: the cap covers the same way for the same movement everywhere
      -- (and the place is kept for the gesture, not read back in every frame)
      local W = ST.WS
      W.pos = W.pos or reaper.DB2SLIDER(lin2db(reaper.GetMediaTrackInfo_Value(h.tr, "D_VOL"))) / 1000
      W.pos = math.max(0, math.min(1, W.pos + n))
      reaper.SetMediaTrackInfo_Value(h.tr, "D_VOL", db2lin(reaper.SLIDER2DB(W.pos * 1000)))
    end
    gfx.mouse_wheel = 0
  end
  if h and h.type == "jog" and (gfx.mouse_wheel ~= 0 or (gfx.mouse_hwheel or 0) ~= 0) then      -- (Shift makes it sideways on a Mac)
    local w = gfx.mouse_wheel + (gfx.mouse_hwheel or 0)
    ST.JOG.move(math.max(-600, math.min(600, w)) / 120 * 0.25 * ((gfx.mouse_cap & 8) == 8 and 0.1 or 1))
    gfx.mouse_wheel = 0; gfx.mouse_hwheel = 0
  end
  if gfx.mouse_wheel ~= 0 then
    if h and h.wheel then
      h.wheel(gfx.mouse_wheel > 0 and 1 or -1)
    else
      if vmax > 0 and (gfx.mouse_cap & 8) == 0 then vscroll = vscroll - gfx.mouse_wheel * 0.5
      else scroll = scroll - gfx.mouse_wheel * 0.5 end
    end
    gfx.mouse_wheel = 0
  end
  if gfx.mouse_hwheel and gfx.mouse_hwheel ~= 0 then scroll = scroll + gfx.mouse_hwheel * 0.5; gfx.mouse_hwheel = 0 end
  last_cap = cap
end

-- ======================================================================= ablak
local ext = "ConsoleMixer"
local dock = tonumber(reaper.GetExtState(ext, "dock")) or 0
local ww = tonumber(reaper.GetExtState(ext, "w")) or 1200
local wh = tonumber(reaper.GetExtState(ext, "h")) or 900
-- automatikus elrendezés: 2 monitornál a Console a kiegészítő monitoron (lebegő, teljes méret),
-- 1 monitornál ablakként a fő képernyőn (a felső eszköztár Console view gombja dokkolhatja). Kikapcsolás: jobb klikk > Auto layout.
local auto_layout = reaper.GetExtState("Console", "auto_layout") ~= "0"
local wx, wy
if auto_layout then
  local prim, sec = WL.monitors()
  if sec then
    dock = 0
    -- fills the whole second monitor (only the window's title bar, ~28 pt, is taken off the height)
    wx, wy, ww, wh = sec[1], sec[2], sec[3] - sec[1], sec[4] - sec[2] - 28
  else
    -- one screen: the Console is the main view at every start (a studio console and its tape machine); EDIT docks
    -- it under the TCP, the Console view button or EDIT again brings it back
    reaper.SetExtState("Console", "single_mode", "window", true)
    -- egy monitor: alapból külön ablakként tölti ki a fő képernyőt (a dokkolóba nem fér el)
    dock = 0
    wx, wy, ww, wh = prim[1] + 10, prim[2] + 40, prim[3] - prim[1] - 20, prim[4] - prim[2] - 70
  end
end
gfx.ext_retina = 1        -- HiDPI: éles rajzolás Retina kijelzőn (a REAPER 2-re állítja, ha Retina)
ST.TCP_START = auto_layout   -- EDIT is off at start: two screens = the main window (TCP) is hidden once the Console is up
if wx then gfx.init(TITLE, ww, wh, dock, wx, wy) else gfx.init(TITLE, ww, wh, dock) end

local _, _, sec, cmd = reaper.get_action_context()
if reaper.set_action_options then reaper.set_action_options(1) end
reaper.SetToggleCommandState(sec, cmd, 1); reaper.RefreshToolbar2(sec, cmd)
reaper.atexit(function()
  reaper.SetExtState(ext, "dock", tostring(gfx.dock(-1)), true)
  if gfx.dock(-1) & 1 == 0 then
    reaper.SetExtState(ext, "w", tostring(gfx.w), true)
    reaper.SetExtState(ext, "h", tostring(gfx.h), true)
  end
  reaper.SetToggleCommandState(sec, cmd, 0); reaper.RefreshToolbar2(sec, cmd)
  -- the Console view button goes dark when the Console closes
  local vid = tonumber(reaper.GetExtState("Console", "view_cmd_id")) or 0
  if vid == 0 then local vn = reaper.GetExtState("Console", "view_cmd_name"); vid = vn ~= "" and reaper.NamedCommandLookup("_" .. vn) or 0 end
  if vid ~= 0 then reaper.SetToggleCommandState(0, vid, 0); reaper.RefreshToolbar2(0, vid) end
  reaper.SetExtState("ConsoleMixer", "alive_t", "0", false)
  -- the track view comes back when the Console closes (never leave REAPER without its main window)
  if reaper.GetExtState("Console", "tcp_hidden") == "1" then
    reaper.SetExtState("Console", "tcp_hidden", "0", false)
    if reaper.JS_Window_Show then reaper.JS_Window_Show(reaper.GetMainHwnd(), "SHOW") end
  end
  WL.unpublish()
  tuner_off()
  -- referencia: a Listener leáll, a master / referencia-küldés némítása feloldva
  ST.SNG.quit()
  if REF.lis_on then REF.lis_stop() end
  if REF.B_lis() then REF.B_clear() end
  if REF.mode ~= "mix" then REF.set_mode("mix") end
  gfx.quit()
end)

if not WL.HAS_JS and reaper.GetExtState("ConsoleMixer", "js_hint") ~= "1" then
  reaper.SetExtState("ConsoleMixer", "js_hint", "1", true)
  reaper.MB("Opening plugin windows on the Console Mixer's screen requires the js_ReaScriptAPI extension.\n\n" ..
    "Install: Extensions > ReaPack > Browse packages… > \"js_ReaScriptAPI\" > Install, then restart REAPER.\n\n" ..
    "Everything else works without it; windows just open where REAPER would open them.", "IYLAV Console Mixer", 0)
end

local frame = 0
-- induláskor a referencia (fájl / bemenet) csak a funkción át szólhat: a hardver-küldése némítva
-- (pl. ha a REAPER korábban REF állásban állt le), a MIX / REF gomb kapcsolja
function REF.startup_safe()
  local tb = REF.findB()
  if tb then
    local si = REF.hw_send(tb)
    if si and si >= 0 then reaper.SetTrackSendInfo_Value(tb, 1, si, "B_MUTE", 1) end
    reaper.SetMediaTrackInfo_Value(tb, "B_MAINSEND", 0)
  end
  local tr = REF.find()
  if tr then
    local si = REF.hw_send(tr)
    if si and si >= 0 then reaper.SetTrackSendInfo_Value(tr, 1, si, "B_MUTE", 1) end
    reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)
  end
end

-- ======================================================================= saját (modern) felugró menük
-- A gfx.showmenu natív macOS-menüt nyit, ami nem követi a Console kinézetét. Modern stílusban a
-- kattintás-kezelő coroutine-ban fut: a gfx.showmenu hívás itt felfüggeszti, a menüt a Console
-- maga rajzolja (ugyanazzal a REAPER menüszintaxissal: | elválasztó, # szürke, ! pipa, > almenü, <
-- almenü vége), és a választás után a kezelő pontosan ott folytatódik. Ha a menü nem férne el
-- az ablakban (pl. alacsony dokkolt ablak), a natív menü nyílik.
ST.MENU = { native = gfx.showmenu }
function ST.MENU.parse(str)
  local root = { items = {} }
  local stack, cur, id = {}, root, 0
  for raw in (str .. "|"):gmatch("([^|]*)|") do
    local t, gray, chk, sub, last = raw, false, false, false, false
    while true do
      local c = t:sub(1, 1)
      if c == "#" then gray = true elseif c == "!" then chk = true
      elseif c == ">" then sub = true elseif c == "<" then last = true else break end
      t = t:sub(2)
    end
    if raw == "" then
      cur.items[#cur.items + 1] = { sep = true }
    elseif sub then
      local node = { text = t, gray = gray, items = {} }
      cur.items[#cur.items + 1] = node
      stack[#stack + 1] = cur; cur = node
    else
      id = id + 1
      -- "—" closing a submenu whose last entry is itself a submenu (gfx.showmenu needs a leaf there): not shown
      cur.items[#cur.items + 1] = { text = t, id = id, gray = gray, chk = chk, filler = (t == "—" and last) or nil }
      if last and #stack > 0 then cur = table.remove(stack) end
    end
  end
  return root
end
-- a macOS rendszerbetűje (San Francisco); ahol nincs, a REAPER a saját alapbetűjét adja
ST.MENU.OS = reaper.GetOS and reaper.GetOS() or ""
ST.MENU.FACE = "Arial"          -- = the panel font of IYLAV (look_lib), as everywhere else in the Console (1.101.452)
-- smaller menu text: 11.5 → 10, rows 21 → 18
function ST.MENU.font() gfx.setfont(9, ST.MENU.FACE, math.max(9, math.floor(10 * s * FSE() + 0.5))) end
function ST.MENU.ih(it) if it.filler then return 0 end return it.sep and math.floor(S(8)) or math.floor(S(18)) end
function ST.MENU.measure(node)
  ST.MENU.font()
  local w, h = 0, math.floor(S(8))
  for _, it in ipairs(node.items) do
    if not it.sep then w = math.max(w, (gfx.measurestr((tostring(it.text or ""):gsub("&", ""))))) end
    h = h + ST.MENU.ih(it)
  end
  -- túl magas menü: görgethető (a doboz az ablakba fér, a tartalom görgőzhető)
  node.w, node.ch, node.scroll = math.floor(w + S(52)), h, 0
  node.h = math.min(h, math.floor(gfx.h - S(10)))
  local maxh = node.h
  for _, it in ipairs(node.items) do if it.items then maxh = math.max(maxh, ST.MENU.measure(it)) end end
  return maxh
end
function ST.MENU.place(node, x, y)
  local m = math.floor(S(4))
  if x + node.w > gfx.w - m then x = gfx.w - m - node.w end
  if y + node.h > gfx.h - m then y = gfx.h - m - node.h end
  node.x, node.y = math.max(m, math.floor(x)), math.max(m, math.floor(y))
end
-- igaz, ha éppen a Console kattintás-coroutine-jában futunk
function ST.MENU.inside() return ST.MENU.cur ~= nil and coroutine.running() == ST.MENU.cur end
gfx.showmenu = function(str)
  if ST.LG.lang() == "hu" then str = ST.LG.trmenu(str) end
  if not ST.MENU.inside() then return ST.MENU.native(str) end
  local root = ST.MENU.parse(str)
  return coroutine.yield({ root = root, x = gfx.x, y = gfx.y })      -- measured in the main loop: text widths are not reliable here
end
-- a modális párbeszédek (beviteli ablak, üzenet, fájlválasztó) szintén a fő ciklusból futnak
function ST.MENU.wrap_dialogs()
  for _, name in ipairs({ "GetUserInputs", "MB", "ShowMessageBox", "GetUserFileNameForRead",
                          "JS_Dialog_BrowseForSaveFile", "JS_Dialog_BrowseForOpenFiles", "JS_Dialog_BrowseForFolder" }) do
    local orig = reaper[name]
    if orig then
      reaper[name] = function(...)
        if not ST.MENU.inside() then return orig(...) end
        return coroutine.yield({ call = orig, args = table.pack(...) })
      end
    end
  end
end
ST.MENU.wrap_dialogs()

function ST.MENU.draw_panel(node, lvl, mx, my)
  -- a szélességet a rajzoláskor, a ténylegesen használt betűvel is ellenőrizzük (a doboz mindig
  -- akkora, hogy a leghosszabb sor is beleférjen)
  ST.MENU.font()
  local need = 0
  for _, it in ipairs(node.items) do
    if not it.sep then need = math.max(need, (gfx.measurestr((tostring(it.text or ""):gsub("&", ""))))) end
  end
  need = math.floor(need + S(24) + S(30))
  if node.w < need then
    node.w = need
    if node.x + node.w > gfx.w - S(4) then node.x = math.max(math.floor(S(4)), math.floor(gfx.w - S(4) - node.w)) end
  end
  local x, y, w, h = node.x, node.y, node.w, node.h
  gfx.set(0, 0, 0, 0.35); ST.rbox(x + S(2), y + S(4), w, h, S(7))
  gfx.set(0.30, 0.32, 0.37); ST.rbox(x - 1, y - 1, w + 2, h + 2, S(7) + 1)
  gfx.set(0.125, 0.135, 0.16); ST.rbox(x, y, w, h, S(7))
  ST.MENU.font()
  local sc = node.scroll or 0
  local yy = y + math.floor(S(4)) - sc
  local top, bot = y + math.floor(S(4)), y + h - math.floor(S(4))
  node.hover = nil
  for i, it in ipairs(node.items) do
    local ih = ST.MENU.ih(it)
    if it.filler or yy < top - 1 or yy + ih > bot + 1 then
      it.y0, it.y1 = nil, nil
    elseif it.sep then
      gfx.set(1, 1, 1, 0.09); gfx.rect(x + S(10), yy + math.floor(ih / 2), w - S(20), 1, 1)
    else
      local over = mx >= x and mx < x + w and my >= yy and my < yy + ih
      local open = ST.MENU.levels[lvl + 1] == it
      if (over or open) and not it.gray then
        node.hover = over and i or node.hover
        gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3]); ST.rbox(x + S(4), yy + 1, w - S(8), ih - 2, S(5))
      elseif over then node.hover = i end
      it.y0, it.y1 = yy, yy + ih
      local hi = (over or open) and not it.gray
      if it.gray then gfx.set(0.42, 0.44, 0.48) elseif hi then gfx.set(0.05, 0.06, 0.08) else gfx.set(0.86, 0.88, 0.92) end
      local txt = (it.text or ""):gsub("&&", "\0"):gsub("&", ""):gsub("%z", "&")
      local tw, th = gfx.measurestr(txt)
      no_flip = true
      gfx.x, gfx.y = x + S(24), yy + math.floor((ih - th) / 2); gfx.drawstr(txt)
      if it.chk then
        local cxx, cyy, r = x + S(13), yy + ih / 2, S(3)
        if not hi then gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3]) end
        gfx.circle(cxx, cyy, r, 1, 1)
      end
      if it.items then
        local ax, ay = x + w - S(14), yy + ih / 2
        gfx.triangle(ax, ay - S(3.5), ax, ay + S(3.5), ax + S(4), ay)
      end
      no_flip = false
    end
    yy = yy + ih
  end
  if (node.ch or h) > h then
    gfx.set(ST.ACC[1], ST.ACC[2], ST.ACC[3], 0.9)
    local cx = x + w / 2
    if sc > 0 then gfx.triangle(cx - S(5), y + S(5), cx + S(5), y + S(5), cx, y + S(1)) end
    if sc < node.ch - h then gfx.triangle(cx - S(5), y + h - S(5), cx + S(5), y + h - S(5), cx, y + h - S(1)) end
    -- görgetősáv
    local bh = math.max(S(20), h * h / node.ch)
    local by = y + (h - bh) * sc / (node.ch - h)
    gfx.set(1, 1, 1, 0.18); gfx.rect(x + w - S(5), by, S(3), bh, 1)
  end
end

-- egy képkocka: rajzolás + egér; visszaad: nil (még nyitva) vagy a választott sorszám (0 = mégse)
function ST.MENU.frame(ch)
  local M = ST.MENU
  local mx, my, cap = gfx.mouse_x, gfx.mouse_y, gfx.mouse_cap
  local L = M.levels
  -- görgetés (egérgörgő / trackpad) a hosszú menüben, amely fölött az egér van
  local wh = gfx.mouse_wheel
  if wh ~= 0 then
    for i = #L, 1, -1 do
      local n = L[i]
      if mx >= n.x and mx < n.x + n.w and my >= n.y and my < n.y + n.h then
        if (n.ch or 0) > n.h then
          n.scroll = math.max(0, math.min(n.ch - n.h, (n.scroll or 0) - wh / 120 * S(21) * 3))
          for j = #L, i + 1, -1 do L[j] = nil end
        end
        break
      end
    end
  end
  for i = 1, #L do M.draw_panel(L[i], i, mx, my) end
  gfx.mouse_wheel = 0
  if ch == 27 then M.result = 0 end
  -- melyik szinten van az egér (a legmélyebb elöl)
  local lv
  for i = #L, 1, -1 do
    local n = L[i]
    if mx >= n.x and mx < n.x + n.w and my >= n.y and my < n.y + n.h then lv = i break end
  end
  if lv then
    local n = L[lv]
    local it = n.hover and n.items[n.hover]
    if it and it.items and not it.gray then
      if L[lv + 1] ~= it then
        for j = #L, lv + 1, -1 do L[j] = nil end
        local nx = n.x + n.w - S(4)
        if nx + it.w > gfx.w - S(4) then nx = n.x - it.w + S(4) end
        M.place(it, nx, it.y0 - S(4))
        L[lv + 1] = it
      end
    elseif it and lv < #L then
      for j = #L, lv + 1, -1 do L[j] = nil end
    end
  end
  local down = (cap & 3) ~= 0
  local press = down and not M.down
  local rel = (not down) and M.down
  M.down = down
  if M.result == nil then
    if press then
      M.armed = true
      if not lv then M.result = 0 end            -- kattintás a menün kívül = bezárás
    elseif rel and M.armed and lv then
      local n = L[lv]
      local it = n.hover and n.items[n.hover]
      if it and it.id and not it.gray then M.result = it.id end
    end
  end
  -- csak akkor zárjuk, ha már minden egérgomb fel van engedve (különben a kattintás "átesne")
  if M.result ~= nil and not down then
    local r = M.result
    M.result, M.armed, M.levels = nil, false, nil
    return r
  end
  return nil
end

function ST.MENU.run(fn, ch)
  local M = ST.MENU
  local co = M.co
  local ok, res
  if co then
    local r = M.frame(ch)
    if r == nil then return true end
    M.cur = co; ok, res = coroutine.resume(co, r); M.cur = nil
  else
    co = coroutine.create(fn)
    M.cur = co; ok, res = coroutine.resume(co); M.cur = nil
  end
  while true do
    if not ok then M.co, M.levels = nil, nil; error(debug.traceback(co, res), 0) end
    if coroutine.status(co) ~= "suspended" or type(res) ~= "table" then M.co = nil return false end
    if res.call then
      -- modális hívás a fő ciklusból, aztán folytatás
      local out = table.pack(res.call(table.unpack(res.args, 1, res.args.n)))
      M.cur = co; ok, res = coroutine.resume(co, table.unpack(out, 1, out.n)); M.cur = nil
    elseif res.root then
      M.measure(res.root); M.place(res.root, res.x, res.y)
      M.co, M.levels, M.down, M.armed = co, { res.root }, (gfx.mouse_cap & 3) ~= 0, false
      M.frame(0)
      return true
    else
      M.co = nil return false
    end
  end
end

REF.startup_safe()

-- the transport's pop-up cards follow the look: Classic = the amber cards, Modern = the
-- blue ones; CB is the other colour, for the second kind of key on a card
function ST.card_cols()
  ST.CA, ST.CB = ST.ACC, { 1.0, 0.68, 0.18 }
end
ST.card_cols()
function ST.idle_draw(c)
  gfx.clear = -1                       -- keep the last frame when a frame is not drawn (draw_all paints the whole window)
  local now = reaper.time_precise()
  local mx, my = gfx.mouse_x, gfx.mouse_y
  -- (1.101.381) the mouse / keys / menus get every frame, playing or an armed track alone (meters) fewer
  local busy = c ~= 0 or mx ~= ST.lmx or my ~= ST.lmy or gfx.mouse_cap ~= 0 or gfx.mouse_wheel ~= 0 or ST.MENU.co or ST.IE
    or now - reaper.gmem_read(900030) < 0.3   -- a control is being turned in a plug-in window: its knob here moves smoothly (1.101.472)
  local meters = reaper.GetPlayState() ~= 0
  ST.lmx, ST.lmy = mx, my
  if now - (ST.arm_t or 0) > 1 then      -- an armed track (live input on the meters) counts as busy
    ST.arm_t, ST.armed = now, false
    for i = 0, reaper.CountTracks(0) - 1 do
      local t = reaper.GetTrack(0, i)
      -- armed by being selected: only when something comes in, or the Console would draw at full speed all the time
      if reaper.GetMediaTrackInfo_Value(t, "I_RECARM") == 1 and (reaper.GetMediaTrackInfo_Value(t, "B_AUTO_RECARM") < 0.5 or reaper.Track_GetPeakInfo(t, 0) > 0.001) then ST.armed = true; break end
    end
  end
  if busy then ST.busy_t = now end
  if now - (ST.busy_t or 0) < 1.5 then ST.draw_t = now; return true end
  -- 1.101.391: while the virtual MIDI keyboard is open its notes go through this same UI thread –
  -- then 15 frames a second while playing / armed, otherwise 25
  -- 1.101.408: at rest a change in the project (a knob turned in a plug-in window, a track renamed …) is drawn at once,
  -- otherwise 8 frames a second with a panel open and 4 without – nothing moves on the Console then
  if not meters then
    local st = reaper.GetProjectStateChangeCount(0)
    if st ~= ST.state_n then ST.state_n, ST.draw_t = st, now; return true end
  end
  if ST.VKB_CMD == nil then
    local t = reaper.kbd_getTextFromCmd and reaper.kbd_getTextFromCmd(40377, 0) or ""
    ST.VKB_CMD = t:lower():find("virtual midi keyboard", 1, true) and 40377 or false
  end
  local vkb = ST.VKB_CMD and reaper.GetToggleCommandState(ST.VKB_CMD) == 1
  local panel = REF.open or sheet.open or ST.PRJ.open or ST.PLG.open or ST.MXP.open or ST.INF.open or ST.TRN.open or REF.KT.open
    or (ST.ASU and ST.ASU.S.open) or CAL.phase == "measure"
  local gap = (meters or ST.armed) and (vkb and 0.066 or 0.04) or panel and 0.12 or 0.25
  if now - (ST.draw_t or 0) >= gap then ST.draw_t = now; return true end
  return false
end

ST.PF = { t = 0, sum = 0, max = 0, n = 0 }
-- profiler: when
-- ~/Reaper/Console/mixer_profile_request.txt appears, every reaper.* and gfx.* function is timed for 5 seconds; the
-- result (calls and ms per frame for each function, and the Lua time outside them) goes to mixer_profile.txt
function ST.prof_tick()
  local home = os.getenv("HOME") or ""
  local rq = home .. "/Reaper/Console/mixer_profile_request.txt"
  local now = reaper.time_precise()
  local P = ST.PROF
  if not P then
    if now - (ST.prof_chk or 0) < 1 then return end
    ST.prof_chk = now
    if not reaper.file_exists(rq) then return end
    P = { t0 = now, stat = {}, orig = {}, frames0 = ST.PROF_FR or 0, loop0 = ST.PROF_LOOP or 0 }
    local tp = reaper.time_precise
    for _, lib in ipairs({ { "reaper", reaper }, { "gfx", gfx } }) do
      local name, tbl = lib[1], lib[2]
      for k, f in pairs(tbl) do
        if type(f) == "function" and k ~= "time_precise" then
          local key = name .. "." .. k
          local st = { n = 0, t = 0 }
          P.stat[key] = st
          P.orig[#P.orig + 1] = { tbl, k, f }
          tbl[k] = function(...)
            local a = tp()
            local r = table.pack(f(...))
            st.n = st.n + 1; st.t = st.t + (tp() - a)
            return table.unpack(r, 1, r.n)
          end
        end
      end
    end
    ST.PROF = P
    return
  end
  if now - P.t0 < 5 then return end
  for _, o in ipairs(P.orig) do o[1][o[2]] = o[3] end
  ST.PROF = nil
  local frames = math.max(1, (ST.PROF_FR or 0) - P.frames0)
  local loops = math.max(1, (ST.PROF_LOOP or 0) - P.loop0)
  local rows, api = {}, 0
  for k, st in pairs(P.stat) do if st.n > 0 then rows[#rows + 1] = { k, st.n, st.t }; api = api + st.t end end
  table.sort(rows, function(a, b) return a[3] > b[3] end)
  local f = io.open(home .. "/Reaper/Console/mixer_profile.txt", "w")
  if f then
    f:write(string.format("Console Mixer profile, %.1f s, %d loops, %d frames drawn, loop time total %.1f ms, in reaper/gfx calls %.1f ms\n",
      now - P.t0, loops, frames, (ST.PROF_LT or 0) * 1000, api * 1000))
    f:write("function                                     calls/frame   ms/frame   ms total\n")
    for i = 1, math.min(45, #rows) do
      local r = rows[i]
      f:write(string.format("%-44s %10.1f %10.3f %10.1f\n", r[1], r[2] / frames, r[3] * 1000 / frames, r[3] * 1000))
    end
    f:close()
  end
  os.remove(rq)
  ST.PROF_LT = 0
end
-- input log: while
-- ~/Reaper/Console/mixer_input_request.txt is there at a start, 40 seconds of frames in which the mouse did something are written to
-- mixer_input_log.txt: time, frame gap, time spent in the frame, mouse, wheel, what is dragged, its fader, Lua memory
function ST.inlog(t0, dt)
  local I = ST.IL
  local home = (os.getenv("HOME") or "") .. "/Reaper/Console/"
  if not I then
    if t0 - (ST.il_chk or 0) < 1 then return end
    ST.il_chk = t0
    if not reaper.file_exists(home .. "mixer_input_request.txt") then return end
    os.rename(home .. "mixer_input_request.txt", home .. "mixer_input_request_done.txt")
    ST.IL = { t0 = t0, last = t0, out = { string.format("mixer input log, window %.0f x %.0f, retina %s, %.0f tracks", gfx.w, gfx.h, tostring(gfx.ext_retina), reaper.CountTracks(0)) } }
    return
  end
  local mx, my, cap, wh = gfx.mouse_x, gfx.mouse_y, gfx.mouse_cap, ST.il_wh or 0
  if mx ~= I.mx or my ~= I.my or cap ~= I.cap or wh ~= 0 or cap ~= 0 or t0 - I.last > 0.045 or dt > 0.03 then
    local tr = drag and drag.h and drag.h.tr or (ST.WU and ST.WS and ST.WS.tr) or nil
    local db = tr and reaper.ValidatePtr2(0, tr, "MediaTrack*") and lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL")) or 999
    I.out[#I.out + 1] = string.format("%.3f gap %.1f work %.1f m %.0f %.0f cap %.0f wheel %.0f drag %s pos %.4f db %.2f %s glide %s kb %.0f", t0 - I.t0, (t0 - I.last) * 1000,
      dt * 1000, mx, my, cap, wh, drag and drag.kind or "-", drag and drag.pos or -1, db, ST.il_part and "part" or "full", tostring(ST.WS and ST.WS.glide or false), collectgarbage("count"))
  end
  I.mx, I.my, I.cap, I.last = mx, my, cap, t0
  ST.il_wh, ST.il_part = 0, nil
  if t0 - I.t0 > 40 then
    local f = io.open(home .. "mixer_input_log.txt", "w")
    if f then f:write(table.concat(I.out, "\n"), "\nEND\n"); f:close() end
    ST.IL = nil
  end
end
local function loop()
  ST.prof_tick()
  local t0 = reaper.time_precise()
  if ST.IL then ST.il_wh = gfx.mouse_wheel end
  -- one faulty function must not end the whole Console: the error goes to
  -- ~/Reaper/Console/mixer_error.txt (once per message), a notice says so, and the next cycle carries on. Only a fault
  -- that comes back 60 times in a row stops it, with REAPER's error window
  local ok, again = xpcall(ST.loop_body, debug.traceback)
  if ok then ST.ERR_N = 0
  else
    local err = tostring(again)
    ST.ERR_N = (ST.ERR_N or 0) + 1; ST.ERR_SEEN = ST.ERR_SEEN or {}
    local key = err:match("^[^\n]*") or "?"
    if not ST.ERR_SEEN[key] then
      ST.ERR_SEEN[key] = true
      local f = io.open((os.getenv("HOME") or "") .. "/Reaper/Console/mixer_error.txt", "a")
      if f then f:write(os.date("%Y-%m-%d %H:%M:%S"), "  ", err, "\n\n"); f:close() end
      pcall(ST.notice, "A function of the Console failed – the Console carries on.\nPlease send it: Console right-click > Report a problem…")
    end
    if ST.ERR_N >= 60 then error(err, 0) end
    gfx.dest = -1
    again = true
  end
  local dt, P = reaper.time_precise() - t0, ST.PF
  pcall(ST.inlog, t0, dt)
  ST.PROF_LOOP = (ST.PROF_LOOP or 0) + 1
  if ST.PROF then ST.PROF_LT = (ST.PROF_LT or 0) + dt end
  P.sum, P.n = P.sum + dt, P.n + 1; if dt > P.max then P.max = dt end
  if t0 - P.t >= 1 then
    local bd = {}
    for k, v in pairs(ST.SEC or {}) do if k ~= "frames" and k ~= "n_strip" then bd[#bd + 1] = string.format("%s %.1f", k, v * 1000) end end
    table.sort(bd)
    reaper.SetExtState("Console", "perf_mixer", string.format("%.2f ms avg, %.2f ms max, %d cycles/s, %d frames drawn, %d strips drawn; ms per second: %s", P.sum / P.n * 1000, P.max * 1000, P.n, (ST.SEC and ST.SEC.frames) or 0, (ST.SEC and ST.SEC.n_strip) or 0, table.concat(bd, ", ")), false)
    ST.SEC = {}
    P.t, P.sum, P.max, P.n = t0, 0, 0, 0
  end
  if again then reaper.defer(loop) end
end
ST.SEC = ST.SEC or {}
function ST.sec(name, t0) local d = reaper.time_precise() - t0; ST.SEC[name] = (ST.SEC[name] or 0) + d; return reaper.time_precise() end
-- may only the channel under the hand be drawn? Nothing may lie over the mixer then
function ST.pd_ok()
  if not (drag and drag.moved and (drag.kind == "fader" or drag.kind == "knob") and ST.DRAG_X) then return false end
  if vmax > 0 or ST.DRAG_Y >= gfx.h - tbh - 16 * RET() or ST.MENU.co or ST.IE or reaper.GetExtState("Console", "notice_mx") ~= "" then return false end
  return not (sheet.open or ST.PRJ.open or ST.PLG.open or ST.MXP.open or ST.ADV.open or ST.INF.open or ST.TRN.open or REF.KT.open or REF.open
    or (ST.ASU and (ST.ASU.S.open or ST.ASU.S.guide)))
end
ST.loop_body = function()
  local T = reaper.time_precise()
  ST.card_cols(); T = ST.sec("cols", T)
  if IN and IN.pick_poll then pcall(IN.pick_poll) end
  ST.JOG.tick()
  ST.tuner_clean()
  if ST.auto_tick then pcall(ST.auto_tick) end; T = ST.sec("auto", T)   -- AUTO on every channel: the folder buses after their channels   -- a tape / character plug-in chosen in REAPER's FX browser
  -- close preset requests whose preset has arrived (5 s after start, then every 10 minutes)
  if ST.MXP and ST.MXP.prune_t and reaper.time_precise() - ST.MXP.prune_t > (ST.MXP.prune_done and 600 or 5) then
    ST.MXP.prune_t, ST.MXP.prune_done = reaper.time_precise(), true
    pcall(ST.MXP.prune_pending)
  end
  local c = gfx.getchar()
  if c < 0 then return false end
  if ST.IE and ST.ie_key(c) then c = 0 end      -- typing into the value field: the keys are not shortcuts
  -- induláskor a fókusz visszakerül a REAPER főablakára (különben macOS-en a kiegészítő
  -- monitoron lévő Console ablak viszi el a menüsort, és a fő monitoron nem lehet kattintani)
  frame = frame + 1
  -- safety for the hidden track view: if the Console's own window is not visible a moment after start (a system that hides
  -- it together with REAPER's main window), the track view comes back and the Console docks under it
  if frame == 90 and reaper.GetExtState("Console", "tcp_hidden") == "1" and gfx.dock(-1) & 1 == 0 and reaper.JS_Window_IsVisible then
    local h = WL.floating(TITLE)
    if not h or not reaper.JS_Window_IsVisible(h) then ST.TCP.set(true) end
  end
  if wx and (frame == 3 or frame == 40) then
    if ST.single_screen() and gfx.dock(-1) & 1 == 0 then
      -- egy monitor, ablak mód: a Console az aktív felület (a REAPER sávnézete mögötte rögzít / szerkeszt)
      local h = WL.floating(TITLE)
      if h and reaper.JS_Window_SetForeground then reaper.JS_Window_SetForeground(h); reaper.JS_Window_SetFocus(h) end
    elseif ST.TCP_START and ST.TCP.can() then
      -- two screens, EDIT off at start: the track view is hidden, the Console is the active surface
      if frame == 40 and reaper.GetExtState("Console", "tcp_hidden") ~= "1" then ST.TCP_START = false; ST.TCP.set(false) end
      local h = WL.floating(TITLE)
      if h and reaper.JS_Window_SetForeground then reaper.JS_Window_SetForeground(h); reaper.JS_Window_SetFocus(h) end
    else
      WL.focus_main()            -- két monitor: a fő monitor menüsora maradjon aktív
    end
  end
  T = ST.sec("pre", T); ST.MXP.watch(); T = ST.sec("mxp", T)
  -- "IYLAV - Console view" (felső eszköztár): egy monitornál dokkolt / ablak nézet
  reaper.SetExtState("ConsoleMixer", "alive_t", tostring(reaper.time_precise()), false)
  local vcmd = reaper.GetExtState("Console", "view_cmd")
  if vcmd ~= "" then
    reaper.SetExtState("Console", "view_cmd", "", false)
    if ST.single_screen() then ST.set_win_mode(vcmd) end
  end
  if frame % 30 == 0 then ST.view_light() end
  if c > 0 and not ST.MENU.co then                                   -- IYLAV Agent: Cmd+K, "/" , its own keys
    local nothing = not (ST.PRJ.open or ST.PLG.open or ST.MXP.open or ST.INF.open or ST.TRN.open or REF.KT.open or REF.open or sheet.open)
    if c == 11 or (c == 47 and nothing) or (ST.ASU and ST.ASU.S.open) then
      ST.ASU = ST.ASU or dofile(dir .. "assistant_ui.lua")
      if c == 47 and not ST.ASU.S.open then c = 11 end
      c = ST.ASU.key(ST.as_env(), c)
    end
  end
  if ST.PRJ.open and c > 0 and not ST.MENU.co then c = ST.PRJ.key(c) end   -- PROJECTS: keresés, ↑↓, Enter
  if ST.PLG.open and c > 0 and not ST.MENU.co and not ST.PRJ.open then c = ST.PLG.key(c) end
  if ST.MXP.open and c > 0 and not ST.MENU.co and not ST.PRJ.open and not ST.PLG.open then c = ST.MXP.key(c) end
  if c == 27 and ST.MENU.co then -- Esc: csak a nyitott menüt zárja (a menü kezeli)
  elseif sheet.open and not sheet.classic and ST.LU and ST.LU_ENV and c > 0 and ST.LU.key(ST.LU_ENV, c) then  -- learn view: ← → Esc
  elseif c == 27 and sheet.open then sheet.open = false             -- Esc = Education bezárása
  elseif c == 27 and ST.TRN.open then ST.TRN.open = false
  elseif c == 27 and REF.KT.open then REF.KT.open = false
  elseif c == 27 and REF.open then REF.open = false end
  if c == 32 then reaper.Main_OnCommand(40044, 0) end          -- szóköz = play / stop
  -- Cmd+Z = visszavonás, Cmd+Shift+Z / Cmd+Y = újra (a Console ablakában)
  if c == 26 then if (gfx.mouse_cap & 8) == 8 then ST.U.redo_() else ST.U.undo() end end
  if c == 25 then ST.U.redo_() end
  -- idle redraw: the whole window was
  -- drawn ~30 times a second even when nothing moved. Now full speed while playing / recording, while a track is armed,
  -- while the mouse moves or a key / menu is in use, and for 1.5 s after; otherwise about 6 frames a second.
  T = ST.sec("keys", T)
  if ST.idle_draw(c) then
    -- a fader / knob is being moved: only its channel is drawn, right after the
    -- mouse was read, so the control follows the hand in the same frame; the whole window about 8 times a second
    local now = reaper.time_precise()
    if not (ST.pd_ok() and now - (ST.full_t or 0) < 0.12) then ST.full_t = now; draw_all() end
    T = ST.sec("draw", T); ST.SEC.frames = (ST.SEC.frames or 0) + 1; ST.PROF_FR = (ST.PROF_FR or 0) + 1
    ST.MENU.run(mouse, c)
    if ST.pd_ok() then draw_all(ST.DRAG_X); ST.il_part = true end   -- modern: saját menük (a natív helyett)
    ST.ie_draw()                                -- the value entry field on top
    ST.toast()                                  -- the engine's notices (update check, REAPER version…) here too
  end
  T = ST.sec("menu", T)
  CAL.tick(); T = ST.sec("cal", T)
  REF.tick(); ST.SNG.tick(); T = ST.sec("ref", T)
  -- az ablak helye a képernyőn (a plugin-ablakok ide nyílnak)
  local ax, ay = gfx.clienttoscreen(0, 0)
  local bx, by = gfx.clienttoscreen(gfx.w, gfx.h)
  WL.publish(ax, ay, bx, by)
  ST.GC.frame()                                 -- the next frame sets its first font for real
  gfx.update()
  return true
end
ST.LG.hook_gfx()                               -- Hungarian: whatever is drawn or measured goes through msg_hu.lua
loop()
