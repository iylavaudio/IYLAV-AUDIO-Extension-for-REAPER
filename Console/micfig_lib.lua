-- micfig_lib.lua  –  schematic figures for Education > MICS (drawn with gfx, scale with the window, no image files).
-- F.draw(name, x, y, w, h, z, hu) draws figure `name` into the box; F.H(name) gives the relative height (× width).
local F = {}
local pi = math.pi
local S = 1
local HU = false
local function c_line() gfx.set(0.62, 0.62, 0.60, 1) end
local function c_src() gfx.set(1.0, 0.68, 0.18, 1) end
local function c_mic() gfx.set(0.561, 0.769, 0.529, 1) end
local function c_dim() gfx.set(0.40, 0.40, 0.42, 1) end
local function c_txt() gfx.set(0.85, 0.85, 0.82, 1) end
local function T(en, hu) return HU and hu or en end

local function label(x, y, s, center)
  gfx.setfont(6, "Arial", math.max(9, math.floor(10 * S)), 0); c_txt()
  local w = gfx.measurestr(s)
  gfx.x, gfx.y = center and (x - w / 2) or x, y; gfx.drawstr(s)
end
local function circ(x, y, r, fill) gfx.circle(x, y, r, fill and 1 or 0, 1) end
local function line(x1, y1, x2, y2) gfx.line(x1, y1, x2, y2, 1) end
local function dashed(x1, y1, x2, y2)
  local n = math.max(2, math.floor(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / (6 * S)))
  for i = 0, n - 1, 2 do
    local a, b = i / n, math.min(1, (i + 1) / n)
    line(x1 + (x2 - x1) * a, y1 + (y2 - y1) * a, x1 + (x2 - x1) * b, y1 + (y2 - y1) * b)
  end
end
-- a microphone: capsule at (x, y), pointing at angle ang (0 = right, -pi/2 = up), body behind it
local function mic(x, y, ang, num)
  local L, r = 16 * S, 4 * S
  c_mic()
  local bx, by = x - math.cos(ang) * L, y - math.sin(ang) * L
  for o = -1, 1 do
    local ox, oy = -math.sin(ang) * o * 1.2 * S, math.cos(ang) * o * 1.2 * S
    line(x + ox, y + oy, bx + ox, by + oy)
  end
  circ(x, y, r, true)
  -- aim line
  gfx.set(0.561, 0.769, 0.529, 0.45)
  line(x, y, x + math.cos(ang) * 14 * S, y + math.sin(ang) * 14 * S)
  if num then label(bx - 4 * S, by - 14 * S, tostring(num)) end
end
-- polar lobe r(θ) = a + (1 - a) cos θ around (x, y), radius R, rotated by ang
local function lobe(x, y, R, a, ang)
  local px, py
  for i = 0, 72 do
    local t = i / 72 * 2 * pi
    local r = math.abs(a + (1 - a) * math.cos(t)) * R
    local qx, qy = x + math.cos(t + ang) * r, y + math.sin(t + ang) * r
    if px then line(px, py, qx, qy) end
    px, py = qx, qy
  end
end
local function stage(x, y, w, txt)
  c_src(); gfx.rect(x, y, w, 6 * S, 1)
  label(x + w / 2, y - 14 * S, txt or T("source", "forrás"), true)
end
-- drum kit (top view) centred at (cx, cy); returns positions
local function kit(cx, cy, k)
  local P = {
    kick = { cx, cy + 6 * k, 20 * k }, snare = { cx - 30 * k, cy + 18 * k, 11 * k }, hat = { cx - 52 * k, cy + 4 * k, 10 * k },
    tom1 = { cx - 12 * k, cy - 14 * k, 9 * k }, tom2 = { cx + 12 * k, cy - 14 * k, 10 * k }, floor = { cx + 34 * k, cy + 18 * k, 13 * k },
    crash = { cx - 40 * k, cy - 26 * k, 13 * k }, ride = { cx + 44 * k, cy - 14 * k, 15 * k }, seat = { cx, cy + 46 * k, 9 * k },
  }
  for n, p in pairs(P) do
    if n == "crash" or n == "ride" or n == "hat" then c_dim() elseif n == "seat" then gfx.set(0.3, 0.3, 0.32, 1) else c_line() end
    circ(p[1], p[2], p[3], false)
  end
  label(P.kick[1], P.kick[2] - 4 * k, T("kick", "lábdob"), true)
  label(P.snare[1], P.snare[2] - 5 * k, T("snare", "pergő"), true)
  label(P.seat[1], P.seat[2] + 10 * k, T("drummer", "dobos"), true)
  return P
end

local H = { polar = 0.36, xy = 0.5, ortf = 0.5, ab = 0.5, ms = 0.5, blumlein = 0.5, decca = 0.55, drum_kit = 0.7,
  glynjohns = 0.7, recorderman = 0.7, cab = 0.55, bass_di = 0.42, acoustic = 0.5, grand = 0.6, upright = 0.5, horn = 0.42,
  sax = 0.55, violin = 0.55, cello = 0.6, vocal = 0.42, room = 0.6 }
function F.H(name) return H[name] or 0 end

local D = {}
D.polar = function(x, y, w, h)
  local n = { { 1, T("omni", "gömb") }, { 0.5, T("cardioid", "vese") }, { 0.37, T("supercardioid", "szuperkardioid") }, { 0, T("figure-8", "nyolcas") } }
  local cw = w / 4
  for i, p in ipairs(n) do
    local cx, cy, R = x + cw * (i - 0.5), y + h * 0.46, math.min(cw, h) * 0.36
    c_dim(); circ(cx, cy, R, false); line(cx - R, cy, cx + R, cy); line(cx, cy - R, cx, cy + R)
    c_mic(); lobe(cx, cy, R, p[1], -pi / 2)
    c_src(); circ(cx, cy - R - 4 * S, 2.5 * S, true)
    label(cx, y + h - 14 * S, p[2], true)
  end
end
local function pair(x, y, w, h, sep, ang, txt, fig8)
  stage(x + w * 0.15, y + 16 * S, w * 0.7)
  local cx, cy = x + w / 2, y + h * 0.72
  local a1, a2 = -pi / 2 - ang, -pi / 2 + ang
  if fig8 then c_dim(); lobe(cx, cy, h * 0.22, 0, a1); lobe(cx, cy, h * 0.22, 0, a2) end
  mic(cx - sep / 2, cy, a1); mic(cx + sep / 2, cy, a2)
  label(cx, y + h - 14 * S, txt, true)
end
D.xy = function(x, y, w, h) pair(x, y, w, h, 2 * S, pi / 4, T("X/Y: capsules together, 90°", "X/Y: kapszulák együtt, 90°")) end
D.ortf = function(x, y, w, h) pair(x, y, w, h, 34 * S, 55 * pi / 180, T("ORTF: 17 cm apart, 110°", "ORTF: 17 cm távolság, 110°")) end
D.blumlein = function(x, y, w, h) pair(x, y, w, h, 2 * S, pi / 4, T("Blumlein: two figure-8s at 90°", "Blumlein: két nyolcas 90°-ban"), true) end
D.ab = function(x, y, w, h)
  stage(x + w * 0.15, y + 16 * S, w * 0.7)
  local cy, l, r = y + h * 0.66, x + w * 0.3, x + w * 0.7
  mic(l, cy, -pi / 2); mic(r, cy, -pi / 2)
  c_dim(); dashed(l, cy + 12 * S, r, cy + 12 * S)
  label((l + r) / 2, cy + 16 * S, T("40 cm – 1.5 m  (≈ 1/3 of the distance to the source)", "40 cm – 1,5 m  (≈ a forrástól mért távolság 1/3-a)"), true)
end
D.ms = function(x, y, w, h)
  stage(x + w * 0.15, y + 16 * S, w * 0.7)
  local cx, cy = x + w / 2, y + h * 0.66
  c_dim(); lobe(cx, cy, h * 0.24, 0, 0)
  c_mic(); lobe(cx, cy, h * 0.2, 0.5, -pi / 2)
  mic(cx, cy, -pi / 2)
  label(cx + h * 0.26, cy - 6 * S, "S (8)"); label(cx - 8 * S, cy - h * 0.34, "M")
  label(cx, y + h - 14 * S, T("L = M + S   R = M − S", "B = M + S   J = M − S"), true)
end
D.decca = function(x, y, w, h)
  c_src()
  for i = 0, 20 do local t = pi + i / 20 * pi; circ(x + w / 2 + math.cos(t) * w * 0.38, y + h * 0.42 + math.sin(t) * h * 0.3, 1.5 * S, true) end
  label(x + w / 2, y + 4 * S, T("orchestra", "zenekar"), true)
  local cx, cy = x + w / 2, y + h * 0.66
  c_dim(); line(cx - w * 0.16, cy, cx + w * 0.16, cy); line(cx, cy, cx, cy - h * 0.14)
  mic(cx - w * 0.16, cy, -pi / 2 - 0.3); mic(cx + w * 0.16, cy, -pi / 2 + 0.3); mic(cx, cy - h * 0.14, -pi / 2)
  label(cx, y + h - 14 * S, T("3 omnis: L–R ≈ 2 m, centre 1–1.5 m forward", "3 gömb: B–J ≈ 2 m, közép 1–1,5 m-rel előrébb"), true)
end
D.drum_kit = function(x, y, w, h)
  local k = math.min(w / 150, h / 120)
  local P = kit(x + w / 2, y + h * 0.42, k)
  mic(P.kick[1], P.kick[2] - 30 * k, pi / 2); mic(P.snare[1] - 14 * k, P.snare[2] + 12 * k, -pi / 4)
  mic(P.hat[1] - 6 * k, P.hat[2] - 14 * k, pi / 3); mic(P.tom1[1] - 4 * k, P.tom1[2] - 14 * k, pi / 2.4); mic(P.tom2[1] + 6 * k, P.tom2[2] - 14 * k, pi / 1.7)
  mic(P.floor[1] + 16 * k, P.floor[2] - 8 * k, pi * 0.85)
  mic(x + w / 2 - 34 * k, y + 6 * S, pi / 2); mic(x + w / 2 + 34 * k, y + 6 * S, pi / 2)
  label(x + w / 2, y + 2 * S, "OH  L  —  R", true)
end
D.glynjohns = function(x, y, w, h)
  local k = math.min(w / 150, h / 120)
  local P = kit(x + w / 2, y + h * 0.42, k)
  local m1x, m1y = P.snare[1], P.snare[2] - 8 * k
  local m2x, m2y = P.floor[1] + 26 * k, P.floor[2] + 6 * k
  mic(m1x, m1y, pi / 2, 1); mic(m2x, m2y, math.atan(P.snare[2] - m2y, P.snare[1] - m2x), 2)
  c_src(); dashed(m2x, m2y, P.snare[1], P.snare[2])
  label(x + 4 * S, y + h - 14 * S, T("1: above the snare ≈ 1 m · 2: floor-tom side · same distance to the snare", "1: a pergő fölött ≈ 1 m · 2: az álló tam mellett · azonos távolság a pergőtől"))
end
D.recorderman = function(x, y, w, h)
  local k = math.min(w / 150, h / 120)
  local P = kit(x + w / 2, y + h * 0.42, k)
  local m1x, m1y = P.snare[1] + 4 * k, P.snare[2] - 6 * k
  local m2x, m2y = P.seat[1] + 22 * k, P.seat[2] - 2 * k
  mic(m1x, m1y, pi / 2, 1); mic(m2x, m2y, math.atan(P.snare[2] - m2y, P.snare[1] - m2x), 2)
  c_src(); dashed(m2x, m2y, P.snare[1], P.snare[2]); dashed(m2x, m2y, P.kick[1], P.kick[2])
  label(x + 4 * S, y + h - 14 * S, T("same distance from both mics to snare AND kick", "mindkét mikrofon ugyanolyan távol a pergőtől ÉS a lábdobtól"))
end
D.cab = function(x, y, w, h)
  local cx, cy, R = x + w * 0.32, y + h * 0.48, h * 0.38
  c_line(); circ(cx, cy, R, false); circ(cx, cy, R * 0.28, false)
  local pos = { { cx, cy, "1" }, { cx + R * 0.28, cy, "2" }, { cx + R * 0.65, cy, "3" } }
  for _, p in ipairs(pos) do c_mic(); circ(p[1], p[2], 3.5 * S, true); label(p[1] - 3 * S, p[2] + 6 * S, p[3]) end
  local tx = x + w * 0.62
  label(tx, y + h * 0.18, T("1  centre of the cap: brightest", "1  kupak közepe: legfényesebb"))
  label(tx, y + h * 0.36, T("2  cap edge: balanced – start", "2  kupak széle: kiegyensúlyozott"))
  label(tx, y + h * 0.54, T("3  on the cone: darker", "3  membrán: sötétebb"))
  label(tx, y + h * 0.72, T("angled 30–45°: softer top", "30–45°-ban: lágyabb magas"))
  label(tx, y + h * 0.88, T("distance: 0–5 cm", "távolság: 0–5 cm"))
end
D.bass_di = function(x, y, w, h)
  local yy = y + h * 0.35
  c_src(); gfx.rect(x + 6 * S, yy - 6 * S, 46 * S, 12 * S, 0); label(x + 29 * S, yy + 10 * S, T("bass", "basszus"), true)
  c_line(); gfx.rect(x + w * 0.3, yy - 8 * S, 30 * S, 16 * S, 0); label(x + w * 0.3 + 15 * S, yy + 10 * S, "DI", true)
  line(x + 52 * S, yy, x + w * 0.3, yy)
  gfx.rect(x + w * 0.58, yy - 22 * S, 40 * S, 44 * S, 0); circ(x + w * 0.58 + 20 * S, yy, 13 * S, false)
  label(x + w * 0.58 + 20 * S, yy + 26 * S, T("amp", "erősítő"), true)
  line(x + w * 0.3 + 30 * S, yy, x + w * 0.58, yy)
  mic(x + w * 0.58 + 58 * S, yy, pi)
  label(x + 4 * S, y + h - 14 * S, T("record both · align the mic to the DI (Phase align)", "mindkettőt vedd fel · a mikrofont igazítsd a DI-hoz (Phase align)"))
end
D.acoustic = function(x, y, w, h)
  local cx, cy = x + w * 0.32, y + h * 0.5
  c_line(); circ(cx, cy, h * 0.3, false); circ(cx + h * 0.36, cy, h * 0.22, false)
  gfx.rect(cx + h * 0.55, cy - 4 * S, w * 0.35, 8 * S, 0); circ(cx + h * 0.2, cy, h * 0.08, false)
  local fx = cx + h * 0.62
  mic(fx, cy - h * 0.36, pi / 2); c_src(); circ(fx, cy, 2.5 * S, true)
  label(fx - 10 * S, y + 2 * S, T("12th–14th fret, 15–30 cm", "12–14. bund, 15–30 cm"))
  c_dim(); label(cx - h * 0.1, cy + h * 0.32, T("not the sound hole", "ne a hanglyuk"))
end
D.grand = function(x, y, w, h)
  local x0, y0 = x + w * 0.2, y + h * 0.18
  c_line()
  line(x0, y0, x0 + w * 0.45, y0); line(x0, y0, x0, y0 + h * 0.62)
  line(x0, y0 + h * 0.62, x0 + w * 0.2, y0 + h * 0.62)
  line(x0 + w * 0.45, y0, x0 + w * 0.6, y0 + h * 0.34); line(x0 + w * 0.6, y0 + h * 0.34, x0 + w * 0.2, y0 + h * 0.62)
  c_dim(); line(x0 + 4 * S, y0 + 10 * S, x0 + w * 0.43, y0 + 10 * S)
  label(x0, y0 - 14 * S, T("keys / hammers", "billentyűk / kalapácsok"))
  mic(x0 + w * 0.12, y0 + h * 0.2, pi / 2); mic(x0 + w * 0.32, y0 + h * 0.2, pi / 2)
  label(x0 + w * 0.06, y0 + h * 0.3, T("inside 15–30 cm", "belül 15–30 cm"))
  mic(x0 + w * 0.7, y0 + h * 0.62, pi * 1.2); mic(x0 + w * 0.76, y0 + h * 0.52, pi * 1.2)
  label(x0 + w * 0.6, y0 + h * 0.7, T("outside 1–3 m", "kívül 1–3 m"))
end
D.upright = function(x, y, w, h)
  local x0, y0 = x + w * 0.25, y + h * 0.35
  c_line(); gfx.rect(x0, y0, w * 0.5, h * 0.45, 0); c_dim(); line(x0, y0 + h * 0.3, x0 + w * 0.5, y0 + h * 0.3)
  label(x0 + w * 0.25, y0 + h * 0.33, T("keys", "billentyűk"), true)
  mic(x0 + w * 0.15, y0 - 18 * S, pi / 2); mic(x0 + w * 0.35, y0 - 18 * S, pi / 2)
  label(x0 + w * 0.25, y + 2 * S, T("open top · 20–30 cm above", "nyitott tető · 20–30 cm fölötte"), true)
end
D.horn = function(x, y, w, h)
  local cx, cy = x + w * 0.35, y + h * 0.5
  c_src(); line(x + 10 * S, cy, cx, cy - 2 * S); line(x + 10 * S, cy, cx, cy + 2 * S)
  line(cx, cy - 2 * S, cx + 30 * S, cy - 16 * S); line(cx, cy + 2 * S, cx + 30 * S, cy + 16 * S); line(cx + 30 * S, cy - 16 * S, cx + 30 * S, cy + 16 * S)
  c_dim(); dashed(cx + 30 * S, cy, x + w - 10 * S, cy)
  local mx, my = cx + 30 * S + w * 0.3, cy - w * 0.3 * math.tan(25 * pi / 180)
  mic(mx, my, math.atan(cy - my, cx + 30 * S - mx))
  label(mx - 30 * S, my - 18 * S, T("30–60 cm, 20–30° off the bell axis", "30–60 cm, 20–30°-kal a tölcsér tengelyén kívül"))
end
D.sax = function(x, y, w, h)
  local cx, cy = x + w * 0.35, y + h * 0.15
  c_src(); line(cx, cy, cx, cy + h * 0.55); line(cx, cy + h * 0.55, cx + 18 * S, cy + h * 0.7); line(cx + 18 * S, cy + h * 0.7, cx + 30 * S, cy + h * 0.45)
  for i = 1, 5 do circ(cx + 3 * S, cy + h * 0.1 * i, 2 * S, false) end
  local tx, ty = cx + 12 * S, cy + h * 0.5
  mic(tx + w * 0.3, ty, pi)
  label(tx + w * 0.3 - 20 * S, ty + 14 * S, T("20–40 cm · between bell and lower keys", "20–40 cm · tölcsér és alsó billentyűk közé"))
end
D.violin = function(x, y, w, h)
  local cx, cy = x + w * 0.4, y + h * 0.75
  c_src(); gfx.rect(cx - 30 * S, cy - 6 * S, 60 * S, 12 * S, 0); line(cx + 30 * S, cy, cx + 70 * S, cy)
  mic(cx, y + 18 * S, pi / 2); c_dim(); dashed(cx, y + 30 * S, cx, cy - 8 * S)
  label(cx + 10 * S, y + h * 0.4, T("50–150 cm above, aimed at the bridge", "50–150 cm-rel fölötte, a húrlábra"))
end
D.cello = function(x, y, w, h)
  local cx, cy = x + w * 0.35, y + h * 0.5
  c_src(); circ(cx, cy + h * 0.12, h * 0.16, false); circ(cx, cy - h * 0.1, h * 0.12, false); line(cx, cy - h * 0.22, cx, y + 6 * S)
  line(cx, cy + h * 0.28, cx, y + h - 6 * S)
  mic(cx + w * 0.3, cy + h * 0.05, pi)
  label(cx + w * 0.3 - 10 * S, cy + h * 0.12, T("30–60 cm, bridge height", "30–60 cm, húrláb magasság"))
end
D.vocal = function(x, y, w, h)
  local hx, hy = x + w * 0.2, y + h * 0.45
  c_src(); circ(hx, hy, h * 0.2, false)
  local px = hx + h * 0.2 + w * 0.22
  c_dim(); line(px, hy - h * 0.2, px, hy + h * 0.2)
  local mx = px + w * 0.1
  mic(mx, hy, pi)
  label(hx + h * 0.2 + 4 * S, hy + h * 0.24, T("15–25 cm", "15–25 cm"))
  label(px - 4 * S, hy - h * 0.34, T("pop filter", "popszűrő"))
  label(px + 4 * S, hy + h * 0.24, "5–10 cm")
end
D.room = function(x, y, w, h)
  c_line(); gfx.rect(x + 4 * S, y + 4 * S, w - 8 * S, h - 8 * S, 0)
  local sx, sy = x + w * 0.5, y + h * 0.2
  c_src(); circ(sx, sy, 8 * S, false); label(sx, sy - 22 * S, T("source", "forrás"), true)
  mic(sx + 14 * S, sy + 12 * S, pi * 1.25)
  mic(sx - 20 * S, y + h * 0.48, -pi / 2); mic(sx + 20 * S, y + h * 0.48, -pi / 2)
  label(sx + 30 * S, y + h * 0.46, T("near room 1–2 m", "közeli tér 1–2 m"))
  mic(x + w * 0.18, y + h * 0.82, -pi / 3); mic(x + w * 0.82, y + h * 0.82, -pi * 2 / 3)
  label(x + w * 0.5, y + h * 0.84, T("far room 3–8 m · 3 ms per metre", "távoli tér 3–8 m · méterenként 3 ms"), true)
end


-- ------------------------------------------------------------------ concept figures (Education cards)
local function tanh(v) local e = math.exp(2 * v); return (e - 1) / (e + 1) end
local function axes(x, y, w, h)
  c_dim(); line(x, y + h, x + w, y + h); line(x, y, x, y + h)
end
local function curve(x, y, w, h, fn, n)
  local px, py
  for i = 0, (n or 60) do
    local t = i / (n or 60)
    local qx, qy = x + t * w, y + h - fn(t) * h
    if px then line(px, py, qx, qy) end
    px, py = qx, qy
  end
end
local function cap(x, y, w, h, txt) label(x + w / 2, y + h - 12 * S, txt, true) end
D.comp_curve = function(x, y, w, h)
  local s_ = math.min(w * 0.6, h - 24 * S)
  local ox, oy = x + (w - s_) / 2, y + 4 * S
  axes(ox, oy, s_, s_)
  c_dim(); dashed(ox, oy + s_, ox + s_, oy)
  c_mic(); curve(ox, oy, s_, s_, function(t) return t < 0.55 and t or 0.55 + (t - 0.55) / 4 end)
  c_src(); circ(ox + s_ * 0.55, oy + s_ * 0.45, 3 * S, true)
  label(ox + s_ * 0.58, oy + s_ * 0.42, T("threshold", "küszöb")); label(ox + s_ * 0.72, oy + s_ * 0.2, T("ratio 4:1", "arány 4:1"))
  cap(x, y, w, h + 8 * S, T("input →   output ↑", "bemenet →   kimenet ↑"))
end
D.envelope = function(x, y, w, h)
  local hh = h - 26 * S
  axes(x + 10 * S, y, w - 20 * S, hh)
  c_mic(); curve(x + 10 * S, y, w - 20 * S, hh, function(t) if t < 0.1 then return t / 0.1 elseif t < 0.6 then return 1 - (t - 0.1) * 0.6 else return 0.7 * math.exp(-(t - 0.6) * 8) end end)
  label(x + w * 0.08, y + hh + 2 * S, T("attack", "attack")); label(x + w * 0.62, y + hh + 2 * S, T("release", "release"))
end
D.gate = function(x, y, w, h)
  local hh = h - 26 * S
  c_dim(); dashed(x, y + hh * 0.55, x + w, y + hh * 0.55); label(x + 4 * S, y + hh * 0.55 - 14 * S, T("threshold", "küszöb"))
  c_mic()
  for i = 0, 200 do
    local t = i / 200
    local a = (t > 0.25 and t < 0.65) and 0.9 or 0.12
    local yy = y + hh / 2 + math.sin(t * 90) * a * hh / 2
    line(x + t * w, y + hh / 2, x + t * w, yy)
  end
  cap(x, y, w, h, T("closed · open · closed", "zárva · nyitva · zárva"))
end
D.sidechain = function(x, y, w, h)
  local hh = (h - 26 * S) / 2
  c_src(); for i = 0, 3 do local xx = x + w * (0.1 + i * 0.25); line(xx, y + hh, xx, y + 4 * S); line(xx + 1, y + hh, xx + 1, y + 4 * S) end
  label(x, y, T("kick", "lábdob"))
  c_mic(); curve(x, y + hh + 4 * S, w, hh, function(t) local f = (t - 0.1) % 0.25 / 0.25; return 0.2 + 0.8 * (1 - math.exp(-f * 6)) end, 120)
  cap(x, y, w, h, T("the bass ducks on every kick", "a basszus minden lábdobra lehalkul"))
end
D.eq_curve = function(x, y, w, h)
  local hh = h - 26 * S
  axes(x, y, w, hh)
  c_dim(); dashed(x, y + hh / 2, x + w, y + hh / 2)
  c_mic(); curve(x, y, w, hh, function(t) return 0.5 + 0.28 * math.exp(-((t - 0.3) / 0.08) ^ 2) - 0.22 * math.exp(-((t - 0.65) / 0.05) ^ 2) + 0.15 / (1 + math.exp(-(t - 0.88) * 30)) end, 100)
  label(x, y + hh + 2 * S, "20 Hz"); label(x + w - 40 * S, y + hh + 2 * S, "20 kHz")
  label(x + w * 0.42, y + hh + 2 * S, T("boost · cut · shelf", "emelés · vágás · polc"), true)
end
D.hpf = function(x, y, w, h)
  local hh = h - 26 * S
  axes(x, y, w, hh)
  c_mic(); curve(x, y, w, hh, function(t) return 0.75 / (1 + math.exp(-(t - 0.22) * 28)) end, 100)
  label(x + w * 0.22, y + hh + 2 * S, T("high-pass: the low end goes", "felüláteresztő: a mély kimegy"), true)
end
D.spectrum = function(x, y, w, h)
  local hh = h - 30 * S
  local bands = { { "sub", 0.12 }, { T("bass", "mély"), 0.12 }, { T("low mid", "alsó közép"), 0.16 }, { T("mid", "közép"), 0.2 }, { T("presence", "jelenlét"), 0.18 }, { T("air", "levegő"), 0.22 } }
  local xx = x
  for i, b in ipairs(bands) do
    local bw = w * b[2]
    gfx.set(0.25 + i * 0.08, 0.55, 0.85 - i * 0.08, 0.35); gfx.rect(xx, y, bw - 2 * S, hh, 1)
    label(xx + bw / 2, y + hh / 2 - 6 * S, b[1], true)
    xx = xx + bw
  end
  label(x, y + hh + 4 * S, "20 Hz"); label(x + w * 0.35, y + hh + 4 * S, "250 Hz"); label(x + w * 0.6, y + hh + 4 * S, "2 kHz"); label(x + w - 44 * S, y + hh + 4 * S, "20 kHz")
end
D.harmonics = function(x, y, w, h)
  local hh = h - 26 * S
  axes(x, y, w, hh)
  for k = 1, 8 do c_mic(); local xx = x + w * k / 9; line(xx, y + hh, xx, y + hh - hh * 0.9 / k); line(xx + 1, y + hh, xx + 1, y + hh - hh * 0.9 / k) end
  label(x + w / 9, y + hh + 2 * S, "1×", true); label(x + 2 * w / 9, y + hh + 2 * S, "2×", true); label(x + 3 * w / 9, y + hh + 2 * S, "3×", true)
  label(x + w * 0.65, y + hh + 2 * S, T("fundamental + harmonics", "alaphang + felhangok"), true)
end
D.phase = function(x, y, w, h)
  local hh = h - 26 * S
  c_mic(); curve(x, y, w, hh, function(t) return 0.5 + 0.4 * math.sin(t * math.pi * 4) end)
  c_src(); curve(x, y, w, hh, function(t) return 0.5 + 0.4 * math.sin(t * math.pi * 4 + 2.2) end)
  cap(x, y, w, h, T("two mics, shifted in time → frequencies cancel", "két mikrofon időben eltolva → frekvenciák kioltódnak"))
end
D.reverb = function(x, y, w, h)
  local hh = h - 26 * S
  axes(x, y, w, hh)
  c_src(); line(x + 6 * S, y + hh, x + 6 * S, y + 4 * S)
  c_mic()
  for i = 1, 70 do local t = i / 70; local a = math.exp(-t * 3.5); local xx = x + 14 * S + t * (w - 20 * S); line(xx, y + hh, xx, y + hh - a * hh * (0.5 + 0.5 * math.abs(math.sin(i * 1.7)))) end
  label(x + 2 * S, y + hh + 2 * S, T("dry", "száraz")); label(x + w * 0.2, y + hh + 2 * S, T("early reflections → decay", "korai visszaverődések → lecsengés"))
end
D.delay = function(x, y, w, h)
  local hh = h - 26 * S
  axes(x, y, w, hh)
  for i = 0, 5 do
    local a = 0.9 * 0.6 ^ i
    if i == 0 then c_src() else c_mic() end
    local xx = x + 10 * S + i * (w - 20 * S) / 6
    gfx.rect(xx, y + hh - a * hh, 8 * S, a * hh, 1)
  end
  cap(x, y, w, h, T("repeats, each one quieter (feedback)", "ismétlések, egyre halkabban (visszacsatolás)"))
end
D.saturation = function(x, y, w, h)
  local hh = h - 26 * S
  c_dim(); curve(x, y, w / 2 - 8 * S, hh, function(t) return 0.5 + 0.45 * math.sin(t * math.pi * 4) end)
  c_src(); curve(x + w / 2 + 8 * S, y, w / 2 - 8 * S, hh, function(t) return 0.5 + 0.45 * tanh(2.5 * math.sin(t * math.pi * 4)) / tanh(2.5) end)
  label(x + w / 4, y + hh + 2 * S, T("clean", "tiszta"), true); label(x + w * 0.75, y + hh + 2 * S, T("saturated (rounded)", "telített (lekerekített)"), true)
end
D.tape = function(x, y, w, h)
  local cy, r = y + h * 0.42, math.min(w * 0.16, h * 0.32)
  c_line(); circ(x + w * 0.3, cy, r, false); circ(x + w * 0.7, cy, r, false)
  circ(x + w * 0.3, cy, r * 0.25, false); circ(x + w * 0.7, cy, r * 0.25, false)
  c_src(); line(x + w * 0.3, cy + r, x + w * 0.7, cy + r)
  c_mic(); gfx.rect(x + w * 0.48, cy + r - 6 * S, 10 * S, 8 * S, 1)
  cap(x, y, w, h, T("tape: soft peaks, warmth, a little wow", "szalag: lágy csúcsok, melegség, kis nyávogás"))
end
D.lfo = function(x, y, w, h)
  local hh = h - 26 * S
  c_mic(); curve(x, y, w, hh, function(t) return 0.5 + 0.35 * math.sin(t * math.pi * 6) end)
  cap(x, y, w, h, T("LFO: a slow wave moves the sound", "LFO: lassú hullám mozgatja a hangot"))
end
D.pitch = function(x, y, w, h)
  local hh = h - 26 * S
  for i = 0, 6 do c_dim(); line(x, y + i * hh / 6, x + w, y + i * hh / 6) end
  local notes = { 1, 2, 3, 2, 4, 5 }
  for i, n in ipairs(notes) do c_src(); circ(x + w * i / 7, y + hh - n * hh / 6, 5 * S, true) end
  cap(x, y, w, h, T("pitch: higher = faster vibration", "hangmagasság: magasabb = gyorsabb rezgés"))
end
D.stereo = function(x, y, w, h)
  local cx, cy = x + w / 2, y + h * 0.82
  c_dim(); line(cx - w * 0.4, cy, cx + w * 0.4, cy)
  local pts = { { -0.35, T("L", "B") }, { -0.15, "" }, { 0, T("C", "K") }, { 0.18, "" }, { 0.36, T("R", "J") } }
  for _, p in ipairs(pts) do c_src(); circ(cx + p[1] * w, cy - h * (0.25 + 0.3 * (1 - math.abs(p[1]) * 2)), 6 * S, true); if p[2] ~= "" then label(cx + p[1] * w, cy + 4 * S, p[2], true) end end
  c_mic(); mic(cx - 10 * S, y + h * 0.18, -pi / 2); label(cx, y + 2 * S, T("listener", "hallgató"), true)
end
D.loudness = function(x, y, w, h)
  local hh = h - 26 * S
  local v = { 0.55, 0.7, 0.62, 0.8, 0.74, 0.9, 0.66, 0.78 }
  for i, a in ipairs(v) do if a > 0.85 then c_src() else c_mic() end; gfx.rect(x + (i - 1) * w / 8 + 2 * S, y + hh - a * hh, w / 8 - 4 * S, a * hh, 1) end
  c_src(); dashed(x, y + hh * 0.12, x + w, y + hh * 0.12); label(x + 4 * S, y + hh * 0.12 + 2 * S, "-1 dBTP")
  cap(x, y, w, h, T("loudness (LUFS) and the true-peak ceiling", "hangosság (LUFS) és a true peak plafon"))
end
D.midi = function(x, y, w, h)
  local hh = h - 26 * S
  for i = 0, 8 do c_dim(); line(x, y + i * hh / 8, x + w, y + i * hh / 8) end
  local n = { { 0, 5, 2 }, { 2, 3, 1 }, { 3, 4, 2 }, { 5, 2, 3 } }
  for _, q in ipairs(n) do c_mic(); gfx.rect(x + q[1] * w / 8, y + q[2] * hh / 8, q[3] * w / 8 - 2 * S, hh / 8 - 2 * S, 1) end
  for i = 0, 7 do c_src(); local a = 0.3 + 0.6 * math.abs(math.sin(i)); line(x + i * w / 8 + 4 * S, y + hh, x + i * w / 8 + 4 * S, y + hh - a * 18 * S) end
  cap(x, y, w, h + 4 * S, T("notes + velocity", "hangok + dinamika (velocity)"))
end
D.digital = function(x, y, w, h)
  local hh = h - 26 * S
  c_dim(); curve(x, y, w, hh, function(t) return 0.5 + 0.4 * math.sin(t * math.pi * 2) end)
  c_mic()
  local px, py
  for i = 0, 24 do local t = i / 24; local v = math.floor((0.5 + 0.4 * math.sin(t * math.pi * 2)) * 8 + 0.5) / 8
    local qx, qy = x + t * w, y + hh - v * hh
    if px then line(px, py, qx, py); line(qx, py, qx, qy) end; px, py = qx, qy end
  cap(x, y, w, h, T("sample rate (→) and bit depth (↑)", "mintavétel (→) és bitmélység (↑)"))
end
D.meter = function(x, y, w, h)
  local hh = h - 26 * S
  local mk = { { 0, "0 dBFS" }, { 0.2, "-6" }, { 0.45, "-18" }, { 0.75, "-40" } }
  gfx.set(0.2, 0.7, 0.4, 1); gfx.rect(x + w * 0.4, y + hh * 0.45, w * 0.1, hh * 0.55, 1)
  gfx.set(0.9, 0.7, 0.2, 1); gfx.rect(x + w * 0.4, y + hh * 0.2, w * 0.1, hh * 0.25, 1)
  gfx.set(0.9, 0.3, 0.25, 1); gfx.rect(x + w * 0.4, y, w * 0.1, hh * 0.2, 1)
  for _, m in ipairs(mk) do c_dim(); line(x + w * 0.52, y + m[1] * hh, x + w * 0.56, y + m[1] * hh); label(x + w * 0.58, y + m[1] * hh - 6 * S, m[2]) end
  cap(x, y, w, h, T("record around -18 dBFS, peaks below -6", "felvétel kb. -18 dBFS-en, csúcsok -6 alatt"))
end
D.mic_types = function(x, y, w, h)
  local names = { T("dynamic", "dinamikus"), T("condenser", "kondenzátor"), T("ribbon", "szalag") }
  for i = 1, 3 do
    local cx, cy = x + w * (i - 0.5) / 3, y + h * 0.35
    c_mic()
    if i == 1 then circ(cx, cy, 14 * S, false); line(cx - 6 * S, cy + 14 * S, cx - 4 * S, cy + 44 * S); line(cx + 6 * S, cy + 14 * S, cx + 4 * S, cy + 44 * S)
    elseif i == 2 then gfx.rect(cx - 12 * S, cy - 22 * S, 24 * S, 40 * S, 0); line(cx - 12 * S, cy - 2 * S, cx + 12 * S, cy - 2 * S); line(cx, cy + 18 * S, cx, cy + 44 * S)
    else gfx.rect(cx - 14 * S, cy - 18 * S, 28 * S, 36 * S, 0); c_src(); line(cx, cy - 14 * S, cx, cy + 14 * S); c_mic(); line(cx, cy + 18 * S, cx, cy + 44 * S) end
    label(cx, y + h - 16 * S, names[i], true)
  end
end
D.acoustics = function(x, y, w, h)
  c_line(); gfx.rect(x + 4 * S, y + 4 * S, w - 8 * S, h - 30 * S, 0)
  local sx, sy, mx, my = x + w * 0.25, y + h * 0.4, x + w * 0.7, y + h * 0.45
  c_src(); circ(sx, sy, 6 * S, true); mic(mx, my, pi)
  c_src(); line(sx, sy, mx, my)
  c_dim(); line(sx, sy, x + w * 0.48, y + 4 * S); line(x + w * 0.48, y + 4 * S, mx, my)
  line(sx, sy, x + w * 0.45, y + h - 26 * S); line(x + w * 0.45, y + h - 26 * S, mx, my)
  cap(x, y, w, h + 6 * S, T("direct sound + reflections from walls, ceiling, floor", "közvetlen hang + visszaverődések falról, mennyezetről, padlóról"))
end
D.faders = function(x, y, w, h)
  local n = 6
  for i = 1, n do
    local xx = x + w * (i - 0.5) / n
    c_dim(); line(xx, y + 8 * S, xx, y + h - 30 * S)
    c_src(); gfx.rect(xx - 9 * S, y + 8 * S + (h - 50 * S) * (0.2 + 0.6 * math.abs(math.sin(i * 1.3))), 18 * S, 10 * S, 1)
  end
  cap(x, y, w, h, T("balance, space, character", "egyensúly, tér, karakter"))
end
D.disc = function(x, y, w, h)
  local cx, cy, r = x + w / 2, y + (h - 20 * S) / 2, math.min(w, h - 20 * S) * 0.42
  c_line(); circ(cx, cy, r, false); circ(cx, cy, r * 0.7, false); circ(cx, cy, r * 0.45, false)
  c_src(); circ(cx, cy, r * 0.25, true)
  cap(x, y, w, h + 6 * S, T("reference records", "referencialemezek"))
end
local more_h = { comp_curve = 0.55, envelope = 0.42, gate = 0.42, sidechain = 0.45, eq_curve = 0.42, hpf = 0.42, spectrum = 0.4,
  harmonics = 0.42, phase = 0.42, reverb = 0.42, delay = 0.42, saturation = 0.4, tape = 0.45, lfo = 0.36, pitch = 0.42,
  stereo = 0.5, loudness = 0.42, midi = 0.45, digital = 0.42, meter = 0.5, mic_types = 0.45, acoustics = 0.5, faders = 0.45,
  disc = 0.5 }
for k, v in pairs(more_h) do H[k] = v end

function F.draw(name, x, y, w, h, z, hu)
  S, HU = z or 1, hu and true or false
  gfx.set(0.13, 0.13, 0.14, 1); gfx.rect(x, y, w, h, 1)
  local d = D[name]; if d then d(x + 6 * S, y + 6 * S, w - 12 * S, h - 12 * S) end
end

return F
