-- learn_ui.lua  –  the Education window as "learn cards": big topic tiles → a grid of short cards → one card at a time
-- (a diagram, 3–4 key facts with icons, "good to know" in a few lines, the rest behind MORE). Made to be scanned fast.
-- Drawn by the Console Mixer: U.draw(E) with E = { rgb, rect, add_hit, rbox, sheet, ST, HL, dir, RET, utf8_chop }.
local U = {}

local ACC = { cheat = { 0.95, 0.85, 0.35 }, mix = { 1.0, 0.68, 0.18 }, mics = { 0.561, 0.769, 0.529 }, instr = { 0.561, 0.690, 0.800 },
  terms = { 0.75, 0.55, 0.95 } }

local TOPICS = {
  { id = "cheat", en = { "MIXING CHEAT SHEET", "Frequency chart + quick mix moves" },  hu = { "MIXING CHEAT SHEET", "Frekvenciatábla + gyors keverési mozdulatok" } },
  { id = "mics",  en = { "MICS", "Which mic, where, how" },               hu = { "MIKROFONOZÁS", "Melyik mikrofon, hova, hogyan" } },
  { id = "instr", en = { "EFFECTS AND INSTRUMENTS", "Filters, EQ, compression, FX" },  hu = { "EFFEKTEK ÉS HANGSZEREK", "Szűrő, EQ, kompresszió, effekt" } },
  { id = "mix",   en = { "MIXING", "Frequencies and quick moves" },        hu = { "KEVERÉS", "Frekvenciák és gyors mozdulatok" } },
  { id = "terms", en = { "GLOSSARY", "Audio words in plain language" },    hu = { "SZÓJEGYZÉK", "Hangtechnikai szavak érthetően" } },
}
local FACTS = {
  mics  = { { "mic", "MIC", "MIKROFON" }, { "ruler", "DISTANCE", "TÁVOLSÁG" }, { "target", "AIM", "CÉLZÁS" }, { "eq", "EQ AFTERWARDS", "EQ UTÁNA" } },
  instr = { { "filter", "FILTERS", "SZŰRŐK" }, { "eq", "EQ", "EQ" }, { "comp", "COMPRESSION", "KOMPRESSZIÓ" }, { "fx", "EFFECTS", "EFFEKTEK" } },
}

-- ------------------------------------------------------------------ data: every topic becomes a list of cards
-- card = { title, key (one line), facts = { {icon, label, value} }, fig, more = { lines }, cat }
local function first_sentence(s)
  s = tostring(s or "")
  local a = s:match("^(.-[%.!?])%s") or s
  if #a > 110 then a = a:sub(1, 107):gsub("[^%s]*$", "") .. "…" end
  return a
end
-- a figure for every card: its own diagram, else one picked by words in the title, else by topic / category
local KW = {
  { "sidechain", "sidechain" }, { "duck", "sidechain" }, { "pump", "sidechain" },
  { "gate", "gate" }, { "expander", "gate" }, { "kapu", "gate" },
  { "attack", "envelope" }, { "release", "envelope" }, { "transient", "envelope" }, { "envelope", "envelope" }, { "burkol", "envelope" },
  { "compress", "comp_curve" }, { "kompressz", "comp_curve" }, { "limit", "comp_curve" }, { "ratio", "comp_curve" }, { "threshold", "comp_curve" }, { "knee", "comp_curve" },
  { "high-pass", "hpf" }, { "low-pass", "hpf" }, { "hpf", "hpf" }, { "filter", "hpf" }, { "szűrő", "hpf" }, { "felüláteresztő", "hpf" },
  { "eq", "eq_curve" }, { "shelf", "eq_curve" }, { "bell", "eq_curve" }, { "polc", "eq_curve" },
  { "harmonic", "harmonics" }, { "felhang", "harmonics" }, { "overtone", "harmonics" },
  { "frequen", "spectrum" }, { "frekven", "spectrum" }, { "spectr", "spectrum" }, { "spektr", "spectrum" }, { "octave", "spectrum" }, { "oktáv", "spectrum" },
  { "phase", "phase" }, { "fázis", "phase" }, { "polarit", "phase" }, { "comb", "phase" }, { "fésű", "phase" },
  { "reverb", "reverb" }, { "zeng", "reverb" }, { "plate", "reverb" }, { "hall", "reverb" }, { "room", "reverb" },
  { "delay", "delay" }, { "echo", "delay" }, { "visszhang", "delay" }, { "slap", "delay" },
  { "tape", "tape" }, { "szalag", "tape" },
  { "saturat", "saturation" }, { "telít", "saturation" }, { "distort", "saturation" }, { "torzí", "saturation" }, { "clip", "saturation" }, { "tube", "saturation" }, { "csöves", "saturation" },
  { "chorus", "lfo" }, { "flang", "lfo" }, { "phaser", "lfo" }, { "tremolo", "lfo" }, { "vibrato", "lfo" }, { "lfo", "lfo" }, { "modul", "lfo" },
  { "pitch", "pitch" }, { "tune", "pitch" }, { "hangol", "pitch" }, { "hangmagas", "pitch" },
  { "pan", "stereo" }, { "stereo", "stereo" }, { "sztereó", "stereo" }, { "width", "stereo" }, { "mono", "stereo" }, { "mid/side", "stereo" },
  { "lufs", "loudness" }, { "loud", "loudness" }, { "hangos", "loudness" }, { "true peak", "loudness" }, { "master", "loudness" },
  { "midi", "midi" }, { "velocity", "midi" }, { "quantiz", "midi" }, { "kvantál", "midi" },
  { "dither", "digital" }, { "bit", "digital" }, { "sample rate", "digital" }, { "mintavé", "digital" }, { "latency", "digital" }, { "késleltetés", "digital" }, { "buffer", "digital" },
  { "db", "meter" }, { "headroom", "meter" }, { "gain", "meter" }, { "level", "meter" }, { "szint", "meter" },
  { "acoust", "acoustics" }, { "akuszt", "acoustics" }, { "treatment", "acoustics" }, { "kezelés", "acoustics" },
}
local CATFIG = {
  terms = { basics = "meter", dynamics = "comp_curve", eq = "eq_curve", space = "reverb", colour = "saturation", modulation = "lfo",
            mixing = "stereo", mastering = "loudness", recording = "mic_types", midi = "midi" },
  instr = { drums = "drum_kit", bass = "bass_di", guitars = "cab", keys = "grand", vocals = "vocal", winds = "horn", strings = "violin",
            genres = "faders", mixbus = "loudness" },
  mics  = { types = "mic_types", patterns = "polar", drums = "drum_kit", amps = "cab", piano = "grand", perc = "drum_kit",
            winds = "horn", strings = "violin", vocals = "vocal", room = "room", eq = "eq_curve", acoustics = "acoustics" },
}
local function auto_fig(topic, c)
  if c.fig then return c.fig end
  local t = (c.title or ""):lower()
  if topic ~= "instr" then for _, k in ipairs(KW) do if t:find(k[1], 1, true) then return k[2] end end end
  local m = CATFIG[topic]
  if m and c.cat and m[c.cat] then return m[c.cat] end
  if topic == "mix" then return "eq_curve" end
  return "spectrum"
end
-- "Label: text" lines become facts (with an icon); the rest stays "good to know"
local FICON = { history = "clock", ["történet"] = "clock", use = "target", mire = "target", start = "knob", ["kezdés"] = "knob",
  controls = "knob", ["szabályzók"] = "knob", technology = "chip", ["technológia"] = "chip", method = "eq", ["módszer"] = "eq",
  tricks = "fx", ["trükkök"] = "fx", console = "faders", reference = "disc", referencia = "disc", ["referencialemezek"] = "disc" }
local function split_sentences(txt)
  local out = {}
  local rest = tostring(txt or "")
  while rest ~= "" do
    local a, b = rest:find("[%.!?]%s+%u")
    if not a or a < 25 then out[#out + 1] = rest; break end
    out[#out + 1] = rest:sub(1, a); rest = rest:sub(b)
  end
  return out
end
local function from_blocks(blocks, topic)
  local out = {}
  for _, b in ipairs(blocks or {}) do
    local lines = b[2] or {}
    local facts, more = {}, {}
    for _, ln in ipairs(lines) do
      local lab, txt = tostring(ln):match("^([^:]+):%s+(.+)$")
      if lab and #lab <= 32 and #facts < 4 and not lab:find("%d") then
        local fs = first_sentence(txt)
        facts[#facts + 1] = { FICON[lab:lower()] or "dot", lab:upper(), fs }
        local rest = txt:sub(#fs + 1):gsub("^%s+", "")
        local cut = fs:sub(-3) == "…"
        if cut then more[#more + 1] = txt elseif rest ~= "" then more[#more + 1] = rest end
      else
        for _, sn in ipairs(split_sentences(ln)) do more[#more + 1] = sn end
      end
    end
    local key = facts[1] and facts[1][3] or first_sentence(lines[1])
    if not facts[1] and more[1] == key then table.remove(more, 1) end
    local c = { title = b[1], key = key, facts = facts[1] and facts or nil, more = more, cat = b.cat, fig = b.fig }
    c.fig = auto_fig(topic, c)
    out[#out + 1] = c
  end
  return out
end
local CACHE = {}
function U.cards(E, topic, hu)
  local k = topic .. (hu and ":hu" or ":en")
  if CACHE[k] then return CACHE[k] end
  local ST, HL = E.ST, E.HL
  local list, cats = {}, nil
  if topic == "mics" or topic == "instr" then
    local Q = ST.quick()
    local rows = topic == "mics" and Q.MICS or Q.INSTR
    local F = FACTS[topic]
    for _, r in ipairs(rows) do
      local facts = {}
      for i = 1, 4 do facts[i] = { F[i][1], hu and F[i][3] or F[i][2], r[i + 1] } end
      local c = { title = r[1], key = r[2] .. "  ·  " .. r[3], facts = facts, fig = r.fig, cat = r.cat }
      c.fig = auto_fig(topic, c)
      list[#list + 1] = c
    end
    if topic == "mics" then
      local M = ST.mics()
      for _, c in ipairs(from_blocks(M.BLOCKS, topic)) do c.basics = true; list[#list + 1] = c end
      cats = M.CATS
    else
      for _, c in ipairs(from_blocks(ST.GL.INSTRUMENTS, topic)) do c.basics = true; list[#list + 1] = c end
      cats = ST.GL.INSTR_CATS
    end
  elseif topic == "mix" then list = from_blocks(HL.MOVES, topic)
  elseif topic == "terms" then
    local bl = {}
    for _, t in ipairs(ST.GL.TERMS) do bl[#bl + 1] = { t[2], { t[3] }, cat = t[1] } end
    list = from_blocks(bl, topic); cats = ST.GL.CATS
  end
  -- a Wikipedia link on every card (search terms in English, same index in both languages)
  local okW, W = pcall(dofile, (E.dir or "") .. "wiki_terms.lua")
  if okW and type(W) == "table" and W[topic] then
    for i, c in ipairs(list) do c.wiki = W[topic][i] or c.wiki end
  end
  CACHE[k] = { list = list, cats = cats }
  return CACHE[k]
end
function U.reset() CACHE = {} end

-- ------------------------------------------------------------------ small drawing helpers
local E, z, HU
local function font(sz, bold) gfx.setfont(7, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
local function col(c, k) k = k or 1; E.rgb(c[1] * k, c[2] * k, c[3] * k) end
local function wrap(txt, maxw, maxl)
  local out, rest = {}, tostring(txt or "")
  while rest ~= "" do
    if maxl and #out == maxl - 1 then
      local t = rest
      if gfx.measurestr(t) > maxw then
        while #t > 1 and gfx.measurestr(t .. "…") > maxw do t = E.utf8_chop(t) end
        t = t .. "…"
      end
      out[#out + 1] = t; break
    end
    if gfx.measurestr(rest) <= maxw then out[#out + 1] = rest; break end
    local best
    for pos in rest:gmatch("()%s") do
      if gfx.measurestr(rest:sub(1, pos - 1)) <= maxw then best = pos else break end
    end
    if not best then
      local t = rest; while #t > 1 and gfx.measurestr(t) > maxw do t = E.utf8_chop(t) end
      out[#out + 1] = t; rest = rest:sub(#t + 1)
    else out[#out + 1] = rest:sub(1, best - 1); rest = rest:sub(best):gsub("^%s+", "") end
  end
  return out
end
local LOW = { ["Á"] = "á", ["É"] = "é", ["Í"] = "í", ["Ó"] = "ó", ["Ö"] = "ö", ["Ő"] = "ő", ["Ú"] = "ú", ["Ü"] = "ü", ["Ű"] = "ű" }
local function cap1(s)          -- "DRUMS & PERCUSSION" -> "Drums & percussion" (Hungarian accents too)
  local first, rest = s:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
  rest = (rest or ""):lower():gsub("[\195\197][\128-\191]", function(ch) return LOW[ch] or ch end)
  return (first or "") .. rest
end
local function fit(txt, maxw)
  txt = tostring(txt or "")
  if gfx.measurestr(txt) <= maxw then return txt end
  while #txt > 1 and gfx.measurestr(txt .. "…") > maxw do txt = E.utf8_chop(txt) end
  return txt .. "…"
end
local function hover(x, y, w, h) return gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h end
local function button(x, y, label, c, fn, solid)
  font(13, true)
  local w, h = gfx.measurestr(label) + 26 * z, 30 * z
  local hv = hover(x, y, w, h)
  if solid or hv then col(c) else E.rgb(0.22, 0.22, 0.24) end
  E.rbox(x, y, w, h, 15 * z)
  if solid or hv then E.rgb(0.07, 0.07, 0.08) else E.rgb(0.93, 0.93, 0.91) end
  local tw, th = gfx.measurestr(label)
  gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
  E.add_hit(x, y, x + w, y + h, { type = "btn", click = fn })
  return w
end
-- tiny line icons for the facts
local function icon(kind, x, y, s, c)
  col(c)
  local cx, cy = x + s / 2, y + s / 2
  if kind == "mic" then gfx.circle(cx, y + s * 0.3, s * 0.22, 1, 1); gfx.line(cx, y + s * 0.5, cx, y + s * 0.95); gfx.line(cx - s * 0.2, y + s * 0.95, cx + s * 0.2, y + s * 0.95)
  elseif kind == "ruler" then gfx.rect(x, cy - s * 0.15, s, s * 0.3, 0); for i = 1, 4 do gfx.line(x + i * s / 5, cy - s * 0.15, x + i * s / 5, cy) end
  elseif kind == "target" then gfx.circle(cx, cy, s * 0.45, 0, 1); gfx.circle(cx, cy, s * 0.25, 0, 1); gfx.circle(cx, cy, s * 0.08, 1, 1)
  elseif kind == "eq" then local px, py; for i = 0, 20 do local t = i / 20; local qx, qy = x + t * s, cy - math.sin(t * math.pi * 2) * s * 0.3; if px then gfx.line(px, py, qx, qy) end; px, py = qx, qy end
  elseif kind == "filter" then gfx.line(x, y + s * 0.85, x + s * 0.35, y + s * 0.3); gfx.line(x + s * 0.35, y + s * 0.3, x + s, y + s * 0.3)
  elseif kind == "comp" then gfx.line(x, y + s * 0.8, x + s * 0.5, y + s * 0.3); gfx.line(x + s * 0.5, y + s * 0.3, x + s, y + s * 0.15); gfx.line(x, y + s * 0.8, x + s, y + s * 0.8)
  elseif kind == "fx" then for i = 0, 3 do gfx.circle(cx, cy, s * (0.12 + i * 0.12), 0, 1) end
  elseif kind == "clock" then gfx.circle(cx, cy, s * 0.45, 0, 1); gfx.line(cx, cy, cx, cy - s * 0.3); gfx.line(cx, cy, cx + s * 0.22, cy)
  elseif kind == "knob" then gfx.circle(cx, cy, s * 0.42, 0, 1); gfx.line(cx, cy, cx + s * 0.25, cy - s * 0.3)
  elseif kind == "chip" then gfx.rect(x + s * 0.2, y + s * 0.2, s * 0.6, s * 0.6, 0); for i = 1, 3 do gfx.line(x + s * (0.2 + i * 0.15), y, x + s * (0.2 + i * 0.15), y + s * 0.2); gfx.line(x + s * (0.2 + i * 0.15), y + s * 0.8, x + s * (0.2 + i * 0.15), y + s) end
  elseif kind == "faders" then for i = 0, 2 do local fx_ = x + s * (0.2 + i * 0.3); gfx.line(fx_, y, fx_, y + s); gfx.rect(fx_ - s * 0.1, y + s * (0.2 + i * 0.25), s * 0.2, s * 0.12, 1) end
  elseif kind == "disc" then gfx.circle(cx, cy, s * 0.45, 0, 1); gfx.circle(cx, cy, s * 0.12, 1, 1)
  else gfx.circle(cx, cy, s * 0.18, 1, 1)
  end
end

-- ------------------------------------------------------------------ screens
local function home(px, py, pw, ph)
  local L = E.sheet.L
  font(28, true); E.rgb(0.96, 0.96, 0.94)
  gfx.x, gfx.y = px + 30 * z, py + 22 * z; gfx.drawstr("EDUCATION")
  font(14, false); E.rgb(0.70, 0.70, 0.68)
  gfx.x, gfx.y = px + 30 * z, py + 62 * z
  gfx.drawstr(HU and "Válassz témát – minden kártya egy rövid lecke." or "Pick a topic – every card is a short lesson.")
  local cols = pw > 1100 * z and 4 or (pw > 700 * z and 3 or 2)
  local gap = 18 * z
  local tw = (pw - 60 * z - gap * (cols - 1)) / cols
  local th = 130 * z
  for i, t in ipairs(TOPICS) do
    local c = ACC[t.id]
    local r, k = (i - 1) // cols, (i - 1) % cols
    local x, y = px + 30 * z + k * (tw + gap), py + 100 * z + r * (th + gap)
    local hv = hover(x, y, tw, th)
    E.rgb(hv and 0.23 or 0.18, hv and 0.23 or 0.18, hv and 0.25 or 0.20); E.rbox(x, y, tw, th, 14 * z)
    col(c); E.rbox(x, y, 8 * z, th, 4 * z)
    local n = t.id == "cheat" and #(E.HL.MOVES or {}) or #U.cards(E, t.id, HU).list
    local lab = HU and t.hu or t.en
    -- one title size for every tile: the size at which the longest title fits (then two lines if even that is too wide)
    local fs = 20
    for _, t2 in ipairs(TOPICS) do
      local l2 = (HU and t2.hu or t2.en)[1]
      font(fs, true)
      while fs > 13 and gfx.measurestr(l2) > tw - 40 * z do fs = fs - 1; font(fs, true) end
    end
    font(fs, true)
    col(c)
    local tl = wrap(lab[1], tw - 40 * z, 2)
    for j, ln in ipairs(tl) do gfx.x, gfx.y = x + 24 * z, y + (#tl > 1 and 14 or 26) * z + (j - 1) * (fs + 3) * z; gfx.drawstr(ln) end
    font(13, false); E.rgb(0.80, 0.80, 0.78)
    for j, ln in ipairs(wrap(lab[2], tw - 40 * z, 2)) do gfx.x, gfx.y = x + 24 * z, y + 56 * z + (j - 1) * 17 * z; gfx.drawstr(ln) end
    font(12, true); E.rgb(0.55, 0.55, 0.53); gfx.x, gfx.y = x + 24 * z, y + th - 30 * z
    gfx.drawstr(t.id == "cheat" and (HU and "tábla + " .. n .. " blokk  →" or "chart + " .. n .. " blocks  →") or (n .. (HU and " kártya  →" or " cards  →")))
    E.add_hit(x, y, x + tw, y + th, { type = "btn", click = function()
      if t.id == "cheat" then L.screen = "cheat" else L.screen, L.topic, L.cat = "topic", t.id, "all" end
      E.sheet.scroll = 0 end })
  end
end


-- the cheat sheet: the frequency chart of the instruments and the quick mix moves (one page, scrolls)
local function cheat_screen(px, py, pw, ph)
  local L = E.sheet.L
  local c = ACC.cheat
  local HL = E.HL
  local bx = px + 30 * z
  bx = bx + button(bx, py + 18 * z, HU and "←  Témák" or "←  Topics", c, function() L.screen = "home"; E.sheet.scroll = 0 end) + 16 * z
  font(24, true); col(c); gfx.x, gfx.y = bx, py + 20 * z; gfx.drawstr("MIXING CHEAT SHEET")
  local top, bot = py + 66 * z, py + ph - 10 * z
  local y = top + 6 * z - E.sheet.scroll
  local x0, x1 = px + 200 * z, px + pw - 40 * z
  local function fx_(hz) return x0 + (math.log(hz, 10) - math.log(20, 10)) / (math.log(20000, 10) - math.log(20, 10)) * (x1 - x0) end
  local function vis(yy, hh) return yy >= top and yy + hh <= bot end
  -- chart
  local rows = HL.RANGES or {}
  local rh = 24 * z
  local chart_h = #rows * rh + 76 * z
  local bandcol = { { 0.20, 0.20, 0.30 }, { 0.22, 0.26, 0.34 }, { 0.30, 0.26, 0.20 }, { 0.26, 0.30, 0.22 },
                    { 0.32, 0.24, 0.22 }, { 0.24, 0.28, 0.32 }, { 0.28, 0.28, 0.34 } }
  for i, b in ipairs(HL.BANDS or {}) do
    local b0, b1 = fx_(b[1]), fx_(b[2])
    local cc = bandcol[i] or bandcol[1]
    local yy0, yy1 = math.max(y, top), math.min(y + chart_h, bot)
    if yy1 > yy0 then E.rgb(cc[1], cc[2], cc[3]); E.rect(b0, yy0, b1 - b0, yy1 - yy0) end
    if vis(y + 2 * z, 30 * z) then
      font(12, true); E.rgb(0.95, 0.95, 0.90); gfx.x, gfx.y = b0 + 5 * z, y + 4 * z; gfx.drawstr(fit(b[3], b1 - b0 - 8 * z))
      font(10, false); E.rgb(0.78, 0.78, 0.74)
      local d = b[4]; while #d > 3 and gfx.measurestr(d) > b1 - b0 - 10 * z do d = E.utf8_chop(d) end
      gfx.x, gfx.y = b0 + 5 * z, y + 20 * z; gfx.drawstr(d)
    end
  end
  font(10, false)
  for _, hz in ipairs({ 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 20000 }) do
    local gx = fx_(hz)
    local a0, a1 = math.max(y + 40 * z, top), math.min(y + chart_h - 20 * z, bot)
    if a1 > a0 then E.rgb(0.30, 0.30, 0.32); gfx.line(gx, a0, gx, a1) end
    local lab = hz >= 1000 and (hz / 1000) .. "k" or tostring(hz)
    if vis(y + chart_h - 16 * z, 14 * z) then E.rgb(0.8, 0.8, 0.75); gfx.x, gfx.y = gx - gfx.measurestr(lab) / 2, y + chart_h - 16 * z; gfx.drawstr(lab) end
  end
  for i, r in ipairs(rows) do
    local ry = y + 42 * z + (i - 1) * rh
    if vis(ry, rh) then
      font(13, true); E.rgb(0.94, 0.92, 0.88); gfx.x, gfx.y = px + 30 * z, ry + 3 * z; gfx.drawstr(fit(r[1], x0 - px - 40 * z))
      local cc = r[4]
      E.rgb(cc[1] * 0.55, cc[2] * 0.55, cc[3] * 0.55); E.rect(fx_(r[3][1]), ry + 5 * z, fx_(r[3][2]) - fx_(r[3][1]), 12 * z)
      E.rgb(cc[1], cc[2], cc[3]); E.rect(fx_(r[2][1]), ry + 3 * z, fx_(r[2][2]) - fx_(r[2][1]), 16 * z)
    end
  end
  if vis(y + chart_h - 34 * z, 14 * z) then
    font(10, false); E.rgb(0.75, 0.75, 0.70); gfx.x, gfx.y = px + 30 * z, y + chart_h - 34 * z
    gfx.drawstr(HU and "teli = alaphangok   halvány = felharmonikusok / megütés" or "solid = fundamentals   light = harmonics / attack")
  end
  y = y + chart_h + 18 * z
  -- quick moves: compact blocks in columns
  local cols = pw > 1100 * z and 3 or 2
  local gap = 14 * z
  local cw = (pw - 60 * z - gap * (cols - 1)) / cols
  local colY = {}
  for i = 1, cols do colY[i] = y end
  for _, m in ipairs(HL.MOVES or {}) do
    local ci = 1
    for i = 2, cols do if colY[i] < colY[ci] then ci = i end end
    local x = px + 30 * z + (ci - 1) * (cw + gap)
    local yy = colY[ci]
    font(13, false)
    local lines = {}
    for _, ln in ipairs(m[2] or {}) do for j, w in ipairs(wrap(ln, cw - 40 * z)) do lines[#lines + 1] = { w, j == 1 } end end
    font(15, true)
    local tls = wrap(m[1], cw - 28 * z, 2)
    local th_ = (#tls - 1) * 20 * z
    local hh = 34 * z + th_ + #lines * 19 * z + 10 * z
    local a0, a1 = math.max(yy, top), math.min(yy + hh - 8 * z, bot)
    if a1 > a0 then E.rgb(0.165, 0.165, 0.18); E.rbox(x, a0, cw, a1 - a0, 10 * z) end
    for j, tl_ in ipairs(tls) do
      if vis(yy + 8 * z + (j - 1) * 20 * z, 20 * z) then font(15, true); col(c); gfx.x, gfx.y = x + 14 * z, yy + 10 * z + (j - 1) * 20 * z; gfx.drawstr(tl_) end
    end
    for k, ln in ipairs(lines) do
      local ly = yy + 36 * z + th_ + (k - 1) * 19 * z
      if vis(ly, 18 * z) then
        font(13, false)
        if ln[2] then col(c); gfx.circle(x + 18 * z, ly + 8 * z, 2.5 * z, 1, 1) end
        E.rgb(0.90, 0.90, 0.87); gfx.x, gfx.y = x + 28 * z, ly; gfx.drawstr(ln[1])
      end
    end
    colY[ci] = yy + hh
  end
  local yend = y
  for i = 1, cols do yend = math.max(yend, colY[i]) end
  local content = yend + E.sheet.scroll - top
  E.sheet.max = math.max(0, content - (bot - top) + 20 * z)
  E.sheet.scroll = math.max(0, math.min(E.sheet.max, E.sheet.scroll))
end

local function topic_screen(px, py, pw, ph)
  local L = E.sheet.L
  local t
  for _, x in ipairs(TOPICS) do if x.id == L.topic then t = x end end
  local c = ACC[t.id]
  local D = U.cards(E, t.id, HU)
  -- header: back + title
  local bx = px + 30 * z
  bx = bx + button(bx, py + 18 * z, HU and "←  Témák" or "←  Topics", c, function() L.screen = "home"; E.sheet.scroll = 0 end) + 16 * z
  do
    local ttl, fs = (HU and t.hu or t.en)[1], 24
    font(fs, true)
    while fs > 14 and gfx.measurestr(ttl) > px + pw - bx - 30 * z do fs = fs - 1; font(fs, true) end
    col(c); gfx.x, gfx.y = bx, py + 20 * z; gfx.drawstr(ttl)
  end
  -- category pills
  local y0 = py + 64 * z
  local cx = px + 30 * z
  if D.cats then
    local pills = { { "all", HU and "Mind" or "All" } }
    for _, ct in ipairs(D.cats) do pills[#pills + 1] = ct end
    font(12, true)
    for _, p in ipairs(pills) do
      local lab = cap1(p[2])
      local w = gfx.measurestr(lab) + 22 * z
      if cx + w > px + pw - 30 * z then cx = px + 30 * z; y0 = y0 + 32 * z end
      local on = (L.cat or "all") == p[1]
      if on then col(c) elseif hover(cx, y0, w, 26 * z) then E.rgb(0.30, 0.30, 0.33) else E.rgb(0.20, 0.20, 0.22) end
      E.rbox(cx, y0, w, 26 * z, 13 * z)
      if on then E.rgb(0.07, 0.07, 0.08) else E.rgb(0.88, 0.88, 0.86) end
      local tw, th = gfx.measurestr(lab)
      gfx.x, gfx.y = cx + (w - tw) / 2, y0 + (26 * z - th) / 2; gfx.drawstr(lab)
      E.add_hit(cx, y0, cx + w, y0 + 26 * z, { type = "btn", click = function() L.cat = p[1]; E.sheet.scroll = 0 end })
      cx = cx + w + 8 * z
    end
    y0 = y0 + 40 * z
  end
  -- cards grid (scrolls)
  local list = {}
  for i, cd in ipairs(D.list) do if (L.cat or "all") == "all" or cd.cat == L.cat then list[#list + 1] = i end end
  L.visible = list
  local cols = pw > 1200 * z and 4 or (pw > 800 * z and 3 or 2)
  local gap = 16 * z
  local cw = (pw - 60 * z - gap * (cols - 1)) / cols
  local ch = 112 * z
  local clipTop, clipBot = y0, py + ph - 10 * z
  local y = y0 - E.sheet.scroll
  local section
  for n, idx in ipairs(list) do
    local cd = D.list[idx]
    local r, k = (n - 1) // cols, (n - 1) % cols
    local x, yy = px + 30 * z + k * (cw + gap), y + r * (ch + gap)
    if yy + ch > clipTop and yy < clipBot then
      local hv = hover(x, yy, cw, ch) and gfx.mouse_y > clipTop
      local top = math.max(yy, clipTop)
      E.rgb(hv and 0.22 or 0.165, hv and 0.22 or 0.165, hv and 0.24 or 0.18); E.rbox(x, top, cw, math.min(yy + ch, clipBot) - top, 12 * z)
      if yy >= clipTop - 1 and yy + ch <= clipBot then
        col(c, cd.basics and 0.6 or 1); E.rbox(x + 14 * z, yy + 16 * z, 6 * z, 6 * z, 3 * z)
        font(15, true); E.rgb(0.96, 0.96, 0.94)
        local tl = wrap(cd.title, cw - 40 * z, 2)
        for j, ln in ipairs(tl) do gfx.x, gfx.y = x + 28 * z, yy + 10 * z + (j - 1) * 19 * z; gfx.drawstr(ln) end
        font(12, false); E.rgb(0.72, 0.72, 0.70)
        local ky = yy + 36 * z + (#tl - 1) * 19 * z
        for j, ln in ipairs(wrap(cd.key, cw - 32 * z, #tl > 1 and 2 or 3)) do gfx.x, gfx.y = x + 16 * z, ky + (j - 1) * 17 * z; gfx.drawstr(ln) end
        if cd.fig then font(11, true); col(c); gfx.x, gfx.y = x + cw - 70 * z, yy + ch - 22 * z; gfx.drawstr(HU and "ábra ▸" or "diagram ▸") end
      end
      E.add_hit(x, top, x + cw, math.min(yy + ch, clipBot), { type = "btn", click = function() L.screen, L.pos = "card", n; E.sheet.scroll = 0 end })
    end
  end
  local rows = math.ceil(#list / cols)
  local content = rows * (ch + gap)
  E.sheet.max = math.max(0, content - (clipBot - clipTop))
  E.sheet.scroll = math.max(0, math.min(E.sheet.max, E.sheet.scroll))
end

local function card_screen(px, py, pw, ph)
  local L = E.sheet.L
  local t
  for _, x in ipairs(TOPICS) do if x.id == L.topic then t = x end end
  local c = ACC[t.id]
  local D = U.cards(E, t.id, HU)
  local list = L.visible or {}
  if #list == 0 then L.screen = "topic" return end
  L.pos = math.max(1, math.min(#list, L.pos or 1))
  local cd = D.list[list[L.pos]]
  -- header: back, counter, prev / next
  local bx = px + 30 * z
  font(13, true)
  local backlab = "←  " .. fit((HU and t.hu or t.en)[1], math.max(80 * z, pw * 0.25))
  bx = bx + button(bx, py + 18 * z, backlab, c, function() L.screen = "topic"; E.sheet.scroll = 0 end) + 14 * z
  font(13, true); E.rgb(0.6, 0.6, 0.58)
  local cnt = L.pos .. " / " .. #list
  local nx = px + pw - 30 * z
  font(13, true)
  local wN = gfx.measurestr(HU and "Következő  →" or "Next  →") + 26 * z
  button(nx - wN, py + 18 * z, HU and "Következő  →" or "Next  →", c, function() L.pos = L.pos % #list + 1; L.more = false; E.sheet.scroll = 0 end, true)
  local wP = gfx.measurestr(HU and "←  Előző" or "←  Back") + 26 * z
  button(nx - wN - wP - 10 * z, py + 18 * z, HU and "←  Előző" or "←  Back", c, function() L.pos = (L.pos - 2) % #list + 1; L.more = false; E.sheet.scroll = 0 end)
  font(13, true); E.rgb(0.6, 0.6, 0.58)
  local cw_ = gfx.measurestr(cnt)
  gfx.x, gfx.y = nx - wN - wP - 24 * z - cw_, py + 25 * z; gfx.drawstr(cnt)
  if cd.wiki and E.open_url then
    local lab = "Wikipedia  ↗"
    font(13, true)
    local wW = gfx.measurestr(lab) + 26 * z
    local term = cd.wiki
    button(nx - wN - wP - 40 * z - cw_ - wW, py + 18 * z, lab, c, function()
      E.open_url("https://en.wikipedia.org/w/index.php?search=" .. term:gsub("[^%w%-%._ ]", function(ch) return string.format("%%%02X", ch:byte()) end):gsub(" ", "+") .. "&go=Go")
    end)
  end
  -- body (scrolls)
  local top, bot = py + 66 * z, py + ph - 10 * z
  local y = top + 10 * z - E.sheet.scroll
  local x = px + 40 * z
  local W = pw - 80 * z
  local function vis(yy, hh) return yy >= top and yy + hh <= bot end
  font(30, true); col(c)
  for _, ln in ipairs(wrap(cd.title, W)) do if vis(y, 36 * z) then gfx.x, gfx.y = x, y; gfx.drawstr(ln) end; y = y + 38 * z end
  y = y + 8 * z
  -- figure left, facts right (or facts full width)
  local figw = (cd.fig and E.ST.MF) and math.min(W * 0.48, 560 * z) or 0
  local figh = figw > 0 and math.floor(figw * E.ST.MF.H(cd.fig)) or 0
  local fx = x + (figw > 0 and figw + 30 * z or 0)
  local fw = W - (fx - x)
  local yF = y
  if figw > 0 and y + figh > top and y < bot then
    gfx.setimgdim(E.ST.FIGBUF, figw, figh); gfx.dest = E.ST.FIGBUF
    E.ST.MF.draw(cd.fig, 0, 0, figw, figh, z, HU)
    gfx.dest = -1
    local a = math.max(0, top - y); local b = math.min(figh, bot - y)
    if b > a then gfx.a = 1; gfx.blit(E.ST.FIGBUF, 1, 0, 0, a, figw, b - a, x, y + a, figw, b - a) end
  end
  if cd.facts then
    for _, f in ipairs(cd.facts) do
      local lines
      font(17, true); lines = wrap(f[3], fw - 50 * z)
      local hh = 24 * z + #lines * 24 * z + 10 * z
      if vis(yF, hh) then
        E.rgb(0.17, 0.17, 0.19); E.rbox(fx, yF, fw, hh - 6 * z, 10 * z)
        icon(f[1], fx + 14 * z, yF + 12 * z, 20 * z, c)
        font(11, true); col(c); gfx.x, gfx.y = fx + 48 * z, yF + 10 * z; gfx.drawstr(fit(f[2], fw - 60 * z))
        font(17, true); E.rgb(0.96, 0.96, 0.94)
        for j, ln in ipairs(lines) do gfx.x, gfx.y = fx + 48 * z, yF + 28 * z + (j - 1) * 24 * z; gfx.drawstr(ln) end
      end
      yF = yF + hh + 4 * z
    end
  end
  y = math.max(y + figh + 20 * z, yF + 10 * z)
  -- good to know: the first 3 points, the rest behind MORE
  local more = cd.more or {}
  if #more > 0 then
    font(13, true); col(c)
    if vis(y, 20 * z) then gfx.x, gfx.y = x, y; gfx.drawstr(HU and "JÓ TUDNI" or "GOOD TO KNOW") end
    y = y + 26 * z
    local show = L.more and #more or math.min(8, #more)
    for i = 1, show do
      font(15, false)
      local lines = wrap(more[i], W - 30 * z)
      for j, ln in ipairs(lines) do
        if vis(y, 22 * z) then
          if j == 1 then col(c); gfx.circle(x + 6 * z, y + 9 * z, 3.5 * z, 1, 1) end
          E.rgb(0.90, 0.90, 0.87); gfx.x, gfx.y = x + 22 * z, y; gfx.drawstr(ln)
        end
        y = y + 22 * z
      end
      y = y + 10 * z
    end
    if #more > 8 then
      if y + 30 * z > top and y + 30 * z < bot then
        button(x, y, L.more and (HU and "Kevesebb ▴" or "Less ▴") or (HU and ("Még " .. (#more - 8) .. " pont ▾") or ((#more - 8) .. " more ▾")), c,
          function() L.more = not L.more end)
      end
      y = y + 44 * z
    end
  end
  local content = y + E.sheet.scroll - top
  E.sheet.max = math.max(0, content - (bot - top) + 20 * z)
  E.sheet.scroll = math.max(0, math.min(E.sheet.max, E.sheet.scroll))
end

function U.draw(env, px, py, pw, ph, zz, hu)
  E, z, HU = env, zz, hu
  E.sheet.L = E.sheet.L or { screen = "home" }
  local L = E.sheet.L
  if L.screen == "cheat" then cheat_screen(px, py, pw, ph)
  elseif L.screen == "topic" then topic_screen(px, py, pw, ph)
  elseif L.screen == "card" then card_screen(px, py, pw, ph)
  else home(px, py, pw, ph) end
end
-- keys while the window is open: ← / → = previous / next card, Esc = one level back (returns true when used)
function U.key(env, c)
  local L = env.sheet.L; if not L then return false end
  if L.screen == "card" and L.visible and #L.visible > 0 then
    if c == 1818584692 then L.pos = ((L.pos or 1) - 2) % #L.visible + 1; env.sheet.scroll = 0; L.more = false; return true end
    if c == 1919379572 then L.pos = (L.pos or 1) % #L.visible + 1; env.sheet.scroll = 0; L.more = false; return true end
  end
  if c == 27 then
    if L.screen == "card" then L.screen = "topic"; env.sheet.scroll = 0; return true end
    if L.screen == "topic" or L.screen == "cheat" then L.screen = "home"; env.sheet.scroll = 0; return true end
  end
  return false
end

return U
