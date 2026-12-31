-- preset_lib.lua  –  csatorna-presetek a Console paneljeihez (Channel Strip, Bus Channel, Master Channel).
-- Egy preset a panel összes hangszín-paraméterét tartalmazza (a teljes FX lánc beállítását; a reverb /
-- delay buszon a ReaVerbate / ReaDelay beállításait is), az AUX
-- send szinteket és a belső vezérlő-csúszkákat nem. Gyári presetek + saját presetek, amelyek ide kerülnek:
--   <REAPER erőforrás-mappa>/Data/Console_Presets/<kind>.txt
local P = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""

-- ---------------------------------------------------------------- új előadók / mérnökök
-- extras/added_presets.lua: a csomagba hangolt új profilok; ~/Reaper/Console/my_presets.lua: a MIX PRESETS ablakban
-- felvett saját profilok (a legközelebbi meglévő hangzás másolata). Azonos néven a csomag változata az érvényes.
P.MY_FILE = (os.getenv("HOME") or reaper.GetResourcePath()) .. "/Reaper/Console/my_presets.lua"
function P.load_tbl(path)
  local f = io.open(path, "r"); if not f then return {} end
  local src = f:read("a"); f:close()
  local fn = load(src, "presets", "t", {})
  local ok, t = pcall(fn or function() return {} end)
  return (ok and type(t) == "table") and t or {}
end
function P.added(kind)
  local out, seen = {}, {}
  for _, e in ipairs(P.load_tbl(dir .. "extras/added_presets.lua")[kind] or {}) do
    if type(e) == "table" and e[1] then e.pkg = true; out[#out + 1] = e; seen[e[1]] = true end
  end
  for _, e in ipairs(P.load_tbl(P.MY_FILE)[kind] or {}) do
    if type(e) == "table" and e[1] and not seen[e[1]] then e.user = true; out[#out + 1] = e; seen[e[1]] = true end
  end
  return out
end

-- ---------------------------------------------------------------- panel-fajták
local function range(a, b, t) t = t or {}; for i = a, b do t[#t + 1] = i end; return t end
-- user = a saját presetek fájlneve; plugin = a buszon lévő effekt, amelynek a paramétereit is tárolja
-- base = a gyári presetek közös kiindulópontja (az alapértékek fölött)
P.KINDS = {
  strip  = { file = "Channel_Strip.jsfx",  idx = range(37, 39, range(1, 27)), user = "strip" },
  group  = { file = "Group_Bus.jsfx",      idx = range(12, 23, range(1, 8)),  user = "bus" },
  reverb = { file = "Group_Bus.jsfx",      idx = range(12, 23, range(1, 8)),  user = "reverb", plugin = "reaverbate", base = { [1] = 0 } },
  delay  = { file = "Group_Bus.jsfx",      idx = range(12, 23, range(1, 8)),  user = "delay",  plugin = "readelay",   base = { [1] = 0 } },
  master = { file = "Master_Channel.jsfx", idx = range(1, 23), user = "master" },
  -- folder sáv busz-kompresszora (Bus Channel panel a Channel Strip után); külön preset-név tárolóval
  folder = { file = "Group_Bus.jsfx", idx = range(12, 23, range(1, 8)), user = "bus", base = { [12] = 0 },
             extkey = "ConsolePresetFolder" },
}

-- alapértékek a JSFX slider-soraiból (a Scripts/Console mappában lévő példányból)
local defaults = {}
function P.defaults(kind)
  if defaults[kind] then return defaults[kind] end
  local d = {}
  local paths = { dir .. P.KINDS[kind].file, reaper.GetResourcePath() .. "/Effects/" .. P.KINDS[kind].file }
  for _, p in ipairs(paths) do
    local f = io.open(p, "r")
    if f then
      for ln in f:lines() do
        local i, v = ln:match("^slider(%d+):[%w_]+=([%-%d%.]+)<")
        if i then d[tonumber(i)] = tonumber(v) end
      end
      f:close()
      break
    end
  end
  defaults[kind] = d
  return d
end

-- ---------------------------------------------------------------- gyári presetek (INXS-jellegű kiindulópontok)
P.FACTORY = {
  strip = {
    { "Default", {} },
    { "Vocal – Lead", { [2]=100, [3]=15000, [10]=1, [11]=-18, [12]=4, [13]=150, [14]=0, [15]=4,
        [17]=-1.5, [18]=120, [19]=-2.5, [20]=350, [21]=1.2, [22]=2, [23]=3000, [24]=0.8, [25]=3, [26]=10000,
        [27]=1, [37]=1, [38]=6500, [39]=-24 } },
    { "Vocal – Backing", { [2]=150, [3]=14000, [10]=1, [11]=-20, [12]=6, [13]=200, [15]=5,
        [19]=-3, [20]=400, [21]=1, [22]=1.5, [23]=3500, [24]=0.8, [25]=2, [26]=9000,
        [37]=1, [38]=7000, [39]=-26 } },
    { "Bass", { [2]=35, [3]=7000, [10]=1, [11]=-16, [12]=4, [13]=300, [15]=4,
        [17]=3, [18]=80, [19]=-3, [20]=250, [21]=1, [22]=2, [23]=900, [24]=1.5, [27]=1 } },
    { "Guitar – Riff", { [2]=90, [3]=12000, [10]=1, [11]=-12, [12]=3, [13]=200, [15]=2,
        [19]=-2, [20]=300, [21]=1, [22]=2, [23]=2500, [24]=1, [25]=1.5, [26]=8000 } },
    { "Guitar – Funk", { [2]=120, [3]=11000, [10]=1, [11]=-16, [12]=4, [13]=120, [14]=1, [15]=3,
        [19]=-3, [20]=350, [21]=1, [22]=3, [23]=2000, [24]=1.2, [25]=2, [26]=9000 } },
    { "Synth – Pad", { [2]=80, [3]=16000, [10]=1, [11]=-8, [12]=2, [13]=600, [15]=1,
        [19]=-2, [20]=300, [21]=0.8, [25]=1.5, [26]=10000 } },
    { "Synth – Lead / Stab", { [2]=100, [10]=1, [11]=-14, [12]=3, [13]=150, [15]=2,
        [22]=2, [23]=2500, [24]=1, [25]=2, [26]=8000 } },
    { "Keys – Piano", { [2]=40, [10]=1, [11]=-12, [12]=2, [13]=250, [15]=1.5,
        [19]=-1.5, [20]=280, [21]=1, [22]=1, [23]=3000, [24]=0.8, [25]=1, [26]=10000 } },
    { "Drums – Stereo Bus", { [2]=30, [10]=1, [11]=-14, [12]=4, [13]=150, [14]=0, [15]=3,
        [17]=2, [18]=60, [19]=-2.5, [20]=400, [21]=1, [22]=1.5, [23]=4000, [24]=0.8, [25]=2, [26]=12000, [27]=1 } },
    { "Sax / Horns", { [2]=120, [3]=14000, [10]=1, [11]=-16, [12]=3, [13]=200, [15]=3,
        [19]=-2, [20]=500, [21]=1, [22]=2, [23]=2500, [24]=1, [25]=1, [26]=8000,
        [37]=1, [38]=6000, [39]=-22 } },
  },
  -- AUX GROUP buszok (GROUP 1–4): csoport-presetek
  group = {
    { "Default", {} },
    { "Drum Group – Glue", { [1]=1, [2]=-12, [3]=1, [4]=3, [5]=4, [6]=3, [7]=80, [8]=100,
        [13]=30, [14]=1.5, [15]=60, [16]=-1.5, [17]=400, [18]=0.8, [19]=1.5, [20]=10000 } },
    { "Drum Group – Parallel (NY)", { [1]=1, [2]=-24, [3]=2, [4]=1, [5]=0, [6]=6, [7]=20, [8]=50,
        [13]=40, [14]=2, [15]=80, [19]=2, [20]=9000 } },
    { "Guitar Group", { [1]=1, [2]=-10, [3]=0, [4]=4, [5]=2, [6]=2, [7]=100, [8]=100,
        [13]=80, [16]=-2, [17]=300, [18]=0.8, [19]=1, [20]=8000 } },
    { "Guitar Group – Wall (Doubled Guitars)", { [1]=1, [2]=-14, [3]=1, [4]=4, [5]=1, [6]=3, [7]=120, [8]=100,
        [13]=100, [16]=-2.5, [17]=400, [18]=1.0, [19]=1.5, [20]=6000 } },
    { "Vocal Group", { [1]=1, [2]=-8, [3]=0, [4]=4, [5]=4, [6]=1.5, [7]=100, [8]=100,
        [13]=100, [16]=-1.5, [17]=350, [18]=0.8, [19]=1.5, [20]=10000, [21]=1, [22]=6500, [23]=-26 } },
    { "Backing Vocal Group", { [1]=1, [2]=-14, [3]=1, [4]=3, [5]=2, [6]=3, [7]=120, [8]=100,
        [13]=150, [16]=-2.5, [17]=400, [18]=0.8, [19]=2, [20]=11000, [21]=1, [22]=7000, [23]=-28 } },
    { "Bass Group", { [1]=1, [2]=-10, [3]=1, [4]=4, [5]=2, [6]=2, [7]=20, [8]=100,
        [13]=30, [14]=1, [15]=70, [16]=-2, [17]=250, [18]=1.0, [19]=0, [20]=8000 } },
    { "Synth / Keys Group", { [1]=1, [2]=-8, [3]=0, [4]=4, [5]=4, [6]=1, [7]=100, [8]=100,
        [13]=80, [16]=-1.5, [17]=300, [18]=0.7, [19]=1, [20]=12000 } },
    { "Horns / Sax Group", { [1]=1, [2]=-10, [3]=0, [4]=3, [5]=2, [6]=2, [7]=120, [8]=100,
        [13]=120, [16]=-2, [17]=500, [18]=0.8, [19]=1, [20]=8000, [21]=1, [22]=6000, [23]=-24 } },
  },
  -- REVERB busz: a ReaVerbate beállításai + a Bus Channel (comp ki, EQ, de-esser) a zengető előtt
  -- fx = { room, damp, width, pre-delay ms, LP Hz, HP Hz }
  -- REVERB / DELAY buses: filled in below from flow_fx_presets.lua
  reverb = {},
  delay = {},
  master = {
    { "Default", {} },
    { "Mix Bus – Default (recommended)", { [2]=25, [8]=0.5, [9]=12000,
        [10]=1, [11]=-8, [12]=0, [13]=5, [14]=4, [15]=1, [16]=80, [17]=100,
        [18]=0, [19]=1, [20]=-2, [21]=-1, [22]=100, [23]=1 } },
    { "Streaming (approx. -14 LUFS)", { [2]=25, [10]=1, [11]=-8, [12]=0, [13]=5, [14]=4, [15]=1, [16]=80,
        [19]=1, [20]=-2.5, [21]=-1, [22]=120, [23]=1 } },
    { "Rock – Punchy", { [2]=30, [3]=1, [4]=60, [5]=-1, [6]=300, [7]=0.8, [8]=1, [9]=10000,
        [10]=1, [11]=-12, [12]=1, [13]=5, [14]=1, [15]=2.5, [16]=100, [17]=100,
        [19]=1, [20]=-4, [21]=-1, [22]=80, [23]=1 } },
    { "Pop – Modern Bright", { [2]=30, [3]=1, [4]=50, [5]=-0.8, [6]=350, [7]=0.7, [8]=2, [9]=14000,
        [10]=1, [11]=-10, [12]=0, [13]=4, [14]=4, [15]=1.5, [16]=90, [17]=100,
        [18]=1, [19]=1, [20]=-5, [21]=-1, [22]=80, [23]=1 } },
    { "Ballad – Dynamic", { [2]=25, [8]=1, [9]=14000,
        [10]=1, [11]=-5, [12]=0, [13]=5, [14]=3, [15]=0.5, [16]=60, [17]=100,
        [19]=1, [20]=-1, [21]=-1, [22]=200, [23]=1 } },
    { "Warm – Soft Top", { [2]=25, [3]=1, [4]=90, [8]=-0.5, [9]=16000,
        [10]=1, [11]=-8, [12]=0, [13]=5, [14]=2, [15]=1, [16]=60, [17]=80,
        [19]=1, [20]=-2, [21]=-1, [22]=150, [23]=1 } },
    { "Reference – Limiter Only", { [1]=0, [10]=0, [18]=0, [19]=1, [20]=-1, [21]=-1, [22]=100, [23]=0 } },
    { "Bright 80s", { [2]=30, [3]=1, [4]=80, [5]=-0.5, [6]=400, [7]=0.7, [8]=1.5, [9]=12000,
        [10]=1, [11]=-10, [12]=0, [13]=3, [14]=4, [15]=1.5, [16]=80, [17]=100,
        [19]=1, [20]=-3, [21]=-1, [22]=100, [23]=1 } },
    { "Soft Glue", { [10]=1, [11]=-6, [12]=0, [13]=4, [14]=4, [15]=1, [16]=60, [17]=100,
        [19]=1, [20]=-1.5, [21]=-1, [22]=150 } },
    { "Loud (approx. -9 LUFS)", { [10]=1, [11]=-14, [12]=1, [13]=3, [14]=4, [15]=3, [16]=80,
        [19]=1, [20]=-6, [21]=-1, [22]=80, [23]=1 } },
    { "Check – Everything Off", { [1]=0, [10]=0, [18]=0, [19]=0, [23]=0 } },

  },
}

-- ---------------------------------------------------------------- REVERB / DELAY: one list
-- One list (tools/flow_fx_presets.json); the values are translated to ReaVerbate / ReaDelay (fx = …). A bus preset = these + the bus panel
-- (low cut; de-esser on the vocal ones).
P.FLOWFX = P.load_tbl(dir .. "flow_fx_presets.lua")
P.FLOWFX.reverb = P.FLOWFX.reverb or {}; P.FLOWFX.echo = P.FLOWFX.echo or {}
local function clampv(v, a, b) return math.max(a, math.min(b, v)) end
local SYNC_BEATS = { [1] = 2, [2] = 1, [3] = 0.75, [4] = 0.5, [5] = 1.5, [6] = 0.25, [7] = 2 / 3 }
for _, f in ipairs(P.FLOWFX.reverb) do
  local v = f.v
  local panel = { [13] = clampv(v[6], 10, 250) }
  if f.cat == "Vocals" then panel[19] = -1; panel[20] = 9000; panel[21] = 1; panel[22] = 6500; panel[23] = -26 end
  table.insert(P.FACTORY.reverb, { f[1], panel, cat = f.cat,
    fx = { clampv((v[2] - 0.4) / 4.2 * 100, 0, 100), v[5], math.min(100, v[8]), v[4], v[7], v[6] } })
end
for _, f in ipairs(P.FLOWFX.echo) do
  local v = f.v
  local panel = { [13] = clampv(v[6], 10, 250) }
  if f.cat == "Vocals" then panel[19] = -2; panel[20] = 8000; panel[21] = 1; panel[22] = 6500; panel[23] = -26 end
  local beats = SYNC_BEATS[math.floor(v[2] + 0.5)]
  table.insert(P.FACTORY.delay, { f[1], panel, cat = f.cat,
    fx = { beats = beats, ms = (not beats) and v[3] or nil, fb = v[4] > 0 and 20 * math.log(v[4] / 100, 10) or -150,
           lp = v[7], hp = v[6], width = v[10] } })
end
-- a whole-mix preset prefers the general categories; an instrument / use word in the idea's name pulls to that preset
function P.word_bonus(nm, f, general)
  local d = general[f.cat] and 0 or 2
  for w in f[1]:lower():gmatch("%a%a%a+") do
    if w ~= "and" and nm:find(w, 1, true) then d = d - 0.6 end
  end
  return d
end
-- a mix style's own reverb / delay idea (ReaVerbate / ReaDelay values) → the nearest factory preset of the list
function P.nearest_reverb(rv)
  local nm = (rv[1] or ""):lower()
  local typ = (nm:find("plate") and 0) or (nm:find("chamber") and 2) or (nm:find("hall") and 3) or (nm:find("room") and 1) or 3
  local decay = 0.4 + rv[2] / 100 * 4.2
  local best, bd
  for _, f in ipairs(P.FLOWFX.reverb) do
    local v = f.v
    local d = math.abs(math.log(v[2] / decay)) * 2 + math.abs(v[5] - rv[3]) / 50 + math.abs(math.log(v[7] / rv[6])) + math.abs(v[4] - rv[5]) / 80
      + (v[1] == typ and 0 or 3) + P.word_bonus(nm, f, { Vocals = true, Spaces = true })
    if not bd or d < bd then best, bd = f[1], d end
  end
  return best
end
function P.nearest_delay(dl)
  local nm = (dl[1] or ""):lower()
  local mode = (nm:find("dotted") and 1) or nil
  local best, bd
  for _, f in ipairs(P.FLOWFX.echo) do
    local v = f.v
    local beats = SYNC_BEATS[math.floor(v[2] + 0.5)]
    local fbdb = v[4] > 0 and 20 * math.log(v[4] / 100, 10) or -150
    local d = (dl.beats and (beats and math.abs(beats - dl.beats) * 4 or 4)) or (beats and 4 or math.abs(v[3] - (dl.ms or 100)) / 40)
    d = d + math.abs(math.max(fbdb, -40) - math.max(dl.fb or -150, -40)) / 10 + math.abs(math.log(v[7] / (dl.lp or 5000)))
      + ((mode and v[1] ~= mode) and 1.5 or 0) + P.word_bonus(nm, f, { Vocals = true, Guitars = true, ["Spaces & FX"] = true })
    if not bd or d < bd then best, bd = f[1], d end
  end
  return best
end

-- ---------------------------------------------------------------- mérnök-stílus presetbankok
-- Minden mérnöknek: Drums, Bass, Guitar, Vocal, Synth (Channel Strip), Reverb és Delay (busz) preset.
-- A hangszer-alapbeállításokat a mérnök "stílus-profilja" alakítja (kompresszió erőssége, fényesség,
-- mély, közép-kivágás, EQ-mérték, tape, de-esser). A kézzel írt presetek (fent) megmaradnak, a
-- hiányzó hangszereket ez a rész egészíti ki. Értelmezések, nem az adott mérnök saját beállításai.
do
  -- g   = how many dB the compressor takes off the loudest moments at c = 1 (the style's c multiplies it); qf = more of it lost with the fast attack
  -- lv  = the level those moments have in ReaComp's detector when the channel's input is set by AUTO (about -18 dBFS RMS)
  -- q   = how much of g is lost in loudness; w = what 1 dB of LF / LMF / HMF / HF changes in loudness; w0 = the filters' part
  -- So the threshold follows from g and lv, and the make-up gives back exactly what was lost: a preset changes the sound, not the balance.
  -- Measured in REAPER 7.86 with the five parts of a real song (tools/sim/reaper/preset_strips.lua, 2026-12-28).
  local BASE = {
    Drums  = { hpf = 30,  lpf = 22000, g = 4, lv = -7, q = 0.6, qf = 0.2, w = { 0.29, 0.01, 0.03, 0.04 }, w0 = -0.1,
               ratio = 4,   rel = 150, lf = 2, lff = 60,  lmf = -2.5, lmff = 400, lmq = 1,
               hmf = 1.5, hmff = 4000, hmq = 0.9, hf = 2, hff = 10000 },
    Bass   = { hpf = 35,  lpf = 8000,  g = 5, lv = -9.5, q = 0.62, qf = 0.12, w = { 0.32, 0.2, 0, 0 }, w0 = -0.15,
               ratio = 4,   rel = 300, lf = 2, lff = 80,  lmf = -2,   lmff = 250, lmq = 1,
               hmf = 2,   hmff = 900,  hmq = 1.5, hf = 0, hff = 8000 },
    Guitar = { hpf = 90,  lpf = 12000, g = 3, lv = -9.5, q = 0.45, w = { 0.04, 0.24, 0, 0.1 }, w0 = -0.4,
               ratio = 3,   rel = 200, lf = 0, lff = 120, lmf = -2,   lmff = 300, lmq = 1,
               hmf = 2,   hmff = 2500, hmq = 1,   hf = 1.5, hff = 8000 },
    Vocal  = { hpf = 100, lpf = 22000, g = 6, lv = -12.5, q = 0.7, qf = 0.06, w = { 0, 0.08, 0.03, 0.17 }, w0 = -0.1,
               ratio = 4,   rel = 150, lf = 0, lff = 150, lmf = -2,   lmff = 300, lmq = 1,
               hmf = 1.5, hmff = 3000, hmq = 0.9, hf = 3, hff = 11000, ds = -24, dsf = 6500 },
    Synth  = { hpf = 80,  lpf = 22000, g = 2.5, lv = -9, q = 0.45, w = { 0, 0.45, 0.09, 0 }, w0 = -0.3,
               ratio = 2.5, rel = 300, lf = 0, lff = 100, lmf = -1.5, lmff = 350, lmq = 0.8,
               hmf = 0,   hmff = 2500, hmq = 1,   hf = 1.5, hff = 10000 },
  }
  local INST = { "Drums", "Bass", "Guitar", "Vocal", "Synth" }
  -- c: kompresszió-szorzó (0 = kikapcsolva), fast: gyors attack, br: fényesség (dB), lo: mély (dB),
  -- sc: közép-kivágás (dB), eq: EQ-mérték, tape, dark: LPF-szorzó, ds: de-esser küszöb eltolás
  -- rv = { room, damp, width, pre-delay ms, LP, HP }, dl = { beats | ms, fb dB, LP, HP, width }
  -- an = (unused since 2026-12-19, ANALOG mode archived) ANALOG on with this preset – on where the sound is built on console colour (vintage, warm, parallel, live, dark / punchy rock),
  -- off for the clean, polished and modern styles and for mastering-friendly / untouched mixes. Missing = off.
  local ENG = {
    { "Polished Rock", "Polished", c = 1.0, fast = 0, br = 1,    lo = 0.5, sc = 0.5, eq = 1.0, an = 0, tape = 0,
      rv = { "Plate and Room", 55, 40, 100, 40, 9000, 250 },  dl = { "1/4 Vocal Throw", beats = 1, fb = -14, lp = 6000, hp = 300, width = 100 } },
    { "Natural", "Natural", c = 0.4, fast = 0, br = 0, lo = 0, sc = 0, eq = 0.5, an = 0, tape = 0,
      rv = { "Natural Hall", 75, 55, 100, 25, 8000, 150 },   dl = { "Subtle Ambience (80 ms)", ms = 80, fb = -150, lp = 7000, hp = 200, width = 60 } },
    { "Big 80s", "Big 80s", c = 1.2, fast = 0, br = 1.5, lo = 1, sc = 1, eq = 1.1, an = 0, tape = 0,
      rv = { "Big Bright Room (80s)", 70, 25, 100, 10, 11000, 200 }, dl = { "Dotted 1/8 (80s stadium)", beats = 0.75, fb = -8, lp = 5000, hp = 250, width = 100 } },
    { "Dark Industrial", "Dark", c = 1.6, fast = 1, br = 0.5, lo = 1.5, sc = 1.5, eq = 1.2, an = 1, tape = 1, dark = 0.8,
      rv = { "Dark Long Hall", 90, 70, 100, 30, 5000, 300 }, dl = { "1/8 Dark Repeats", beats = 0.5, fb = -6, lp = 3000, hp = 300, width = 100 } },
    { "Punchy Rock", "Punchy", c = 1.5, fast = 1, br = 2, lo = 1.5, sc = 1.5, eq = 1.3, an = 1, tape = 0, ds = -2,
      rv = { "Bright Plate", 60, 25, 100, 60, 10000, 300 },  dl = { "1/8 Slap Throw", beats = 0.5, fb = -12, lp = 5000, hp = 400, width = 100 } },
    { "Aggressive Bright", "Aggressive", c = 1.7, fast = 1, br = 2.5, lo = 1, sc = 2, eq = 1.4, an = 0, tape = 1, ds = -3,
      rv = { "Short Bright Plate", 45, 20, 100, 30, 11000, 350 }, dl = { "1/4 Aggressive", beats = 1, fb = -10, lp = 6000, hp = 400, width = 100 } },
    { "Warm Parallel", "Warm", c = 1.5, fast = 0, br = 0.5, lo = 1.5, sc = 0.5, eq = 1.0, an = 1, tape = 1,
      rv = { "Dark Chamber", 60, 65, 90, 20, 6000, 250 },    dl = { "1/4 Dark", beats = 1, fb = -6, lp = 2500, hp = 300, width = 80 } },
    { "Smooth R&B", "Smooth", c = 1.1, fast = 0, br = 1.5, lo = 0, sc = 1, eq = 1.0, an = 1, tape = 0, ds = -2,
      rv = { "Smooth Vocal Plate", 65, 40, 100, 80, 8500, 300 }, dl = { "Dotted 1/8 Smooth", beats = 0.75, fb = -14, lp = 6000, hp = 400, width = 100 } },
    { "Open Acoustic", "Open", c = 0.4, fast = 0, br = 0.5, lo = 0, sc = 0, eq = 0.5, an = 1, tape = 0,
      rv = { "Real Chamber", 65, 50, 100, 20, 7500, 200 },   dl = { "Slap (120 ms)", ms = 120, fb = -150, lp = 6000, hp = 200, width = 50 } },
    { "Clean Dynamic", "Clean", c = 0.7, fast = 0, br = 1, lo = 0.5, sc = 0.3, eq = 0.9, an = 0, tape = 0,
      rv = { "Big Hall", 85, 45, 100, 40, 9000, 200 },       dl = { "1/4 Clean", beats = 1, fb = -16, lp = 7000, hp = 300, width = 100 } },
    { "Modern Pop", "Modern", c = 1.3, fast = 1, br = 2, lo = 1, sc = 1, eq = 1.1, an = 0, tape = 0, ds = -3,
      rv = { "Short Pre-delayed Plate", 50, 35, 100, 90, 9000, 350 }, dl = { "1/8 Pop Throw", beats = 0.5, fb = -16, lp = 7000, hp = 500, width = 100 } },
    { "Vintage Live", "Vintage", c = 1.1, fast = 0, br = -0.5, lo = 1.5, sc = 0.5, eq = 1.0, an = 1, tape = 1, dark = 0.75,
      rv = { "Live Room", 40, 50, 80, 10, 8000, 150 },        dl = { "Slapback", ms = 100, fb = -18, lp = 4000, hp = 200, width = 60 } },
    { "Raw / Untouched", "Raw", c = 0, fast = 0, br = 0, lo = 0, sc = 0, eq = 0, an = 0, tape = 1,
      rv = { "Small Natural Room", 25, 55, 60, 0, 7000, 100 }, dl = { "Short Slap (90 ms)", ms = 90, fb = -150, lp = 5000, hp = 150, width = 40 } },
    { "Mastering-Friendly", "Mastering", c = 0.7, fast = 0, br = 0.5, lo = 0.5, sc = 0.3, eq = 0.8, an = 0, tape = 0,   -- no colour on every channel: the mastering engineer adds it
      rv = { "Subtle Hall", 70, 60, 100, 20, 7000, 200 },     dl = { "1/4 Subtle", beats = 1, fb = -18, lp = 6000, hp = 300, width = 100 } },
  }
  for _, e in ipairs(P.added("engineers")) do ENG[#ENG + 1] = e end   -- új mérnökök (csomag + saját)
  P.ENG_PROFILES = ENG
  local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
  local function r1(v) return math.floor(v * 10 + 0.5) / 10 end
  local function inst_of(name)
    local l = name:lower()
    if l:find("drum") then return "Drums" end
    if l:find("bass") then return "Bass" end
    if l:find("guitar") then return "Guitar" end
    if l:find("vocal") then return "Vocal" end
    if l:find("synth") then return "Synth" end
  end
  local function strip_preset(e, inst)
    local b = BASE[inst]
    local v = {}
    if e.c <= 0 then
      v[10] = 0
    else
      v[10] = 1
      v[12] = r1(clamp(1 + (b.ratio - 1) * e.c, 1.5, 20))
      v[11] = r1(clamp(b.lv - b.g * e.c / (1 - 1 / v[12]), -40, 0))
      v[13] = clamp(math.floor(b.rel / math.max(0.6, e.c * 0.9)), 100, 4000)
      v[14] = (e.fast == 1 and inst ~= "Synth") and 1 or 0
    end
    v[1] = 1                                   -- the clean strip always runs: filters in (a preset never leaves it bypassed)
    v[2] = clamp(b.hpf, 20, 350)
    v[3] = b.lpf >= 22000 and 22000 or clamp(math.floor(b.lpf * (e.dark or 1)), 3000, 22000)
    if e.eq <= 0 then
      v[16] = 0
    else
      v[16] = 1
      v[17] = r1(clamp(b.lf * e.eq + e.lo * ((inst == "Drums" or inst == "Bass") and 1 or 0.4), -15, 15)); v[18] = b.lff
      v[19] = r1(clamp(b.lmf * e.eq - e.sc, -15, 15)); v[20] = b.lmff; v[21] = b.lmq
      v[22] = r1(clamp(b.hmf * e.eq + e.br * 0.4, -15, 15)); v[23] = b.hmff; v[24] = b.hmq
      v[25] = r1(clamp(b.hf * e.eq + e.br, -15, 15)); v[26] = b.hff
    end
    if e.c > 0 then                            -- the make-up: what the compressor, the EQ and the filters took
      local lost = (b.q + (e.fast == 1 and b.qf or 0)) * b.g * e.c - b.w0
      if e.eq > 0 then lost = lost - b.w[1] * v[17] - b.w[2] * v[19] - b.w[3] * v[22] - b.w[4] * v[25] end
      v[15] = r1(clamp(lost, -6, 12))
    end
    v[27] = e.tape
    if b.ds then v[37] = 1; v[38] = b.dsf; v[39] = clamp(b.ds + (e.ds or 0), -50, 0) end
    return v
  end
  local have = {}
  for _, p in ipairs(P.FACTORY.strip) do
    if p.group then
      local i = inst_of(p[1])
      if i then have[p.group .. i] = true end
    end
  end
  for _, e in ipairs(ENG) do
    for _, inst in ipairs(INST) do
      if not have[e[1] .. inst] then
        table.insert(P.FACTORY.strip, { e[2] .. " – " .. inst, strip_preset(e, inst), group = e[1] })
      end
    end
    -- reverb / delay: the nearest factory preset of the one list (no style-own copies since 1.101.204)
    P.ENG_FX = P.ENG_FX or {}
    P.ENG_FX[e[1]] = { reverb = P.nearest_reverb(e.rv), delay = P.nearest_delay(e.dl) }
  end
  -- AUX GROUP buszok (és a Bus Channel panel): hangszer-csoportonként a mérnök stílusában
  -- 1 c_in, 2 thr, 3 ratio (0 2:1, 1 4:1, 2 10:1), 4 attack (0 .1 / 1 .3 / 2 1 / 3 3 / 4 10 / 5 30 ms),
  -- 5 release (0 .1 / 1 .3 / 2 .6 / 3 1.2 s / 4 auto), 6 make-up, 7 SC HPF, 8 mix,
  -- 12 EQ in, 13 HPF, 14/15 LF, 16/17/18 MID, 19/20 HF, 21 de-ess in, 22 freq, 23 thr
  -- g, lv, q, w, w0 as in the channel presets above; lv is 2 dB higher, because several channels meet on a bus
  local GBASE = {
    Drums  = { g = 2.5, lv = -5,   q = 0.6,  w = { 0.29, 0.01, 0.04 }, w0 = -0.1, ratio = 1, att = 5, rel = 4, sc = 80,  hpf = 30,  lf = 1.5, lff = 60, mid = -1.5, midf = 400, midq = 0.8, hf = 1.5, hff = 10000 },
    Bass   = { g = 2,   lv = -7.5, q = 0.6,  w = { 0.32, 0.2, 0 },     w0 = -0.1, ratio = 1, att = 4, rel = 2, sc = 20,  hpf = 30,  lf = 1,   lff = 70, mid = -1.5, midf = 250, midq = 1.0, hf = 0,   hff = 8000 },
    Guitar = { g = 2,   lv = -7.5, q = 0.45, w = { 0.04, 0.24, 0.1 },  w0 = -0.2, ratio = 0, att = 4, rel = 2, sc = 100, hpf = 80,  lf = 0,   lff = 100, mid = -2,  midf = 300, midq = 0.8, hf = 1,   hff = 8000 },
    Vocal  = { g = 2.5, lv = -10.5, q = 0.55, w = { 0, 0.08, 0.17 },   w0 = -0.1, ratio = 0, att = 4, rel = 4, sc = 100, hpf = 100, lf = 0,   lff = 100, mid = -1.5, midf = 350, midq = 0.8, hf = 1.5, hff = 10000, ds = -26 },
    Synth  = { g = 1.5, lv = -7,   q = 0.45, w = { 0, 0.45, 0 },       w0 = -0.2, ratio = 0, att = 5, rel = 4, sc = 80,  hpf = 60,  lf = 0,   lff = 100, mid = -1,  midf = 350, midq = 0.7, hf = 1,   hff = 12000 },
  }
  local GNAME = { Drums = "Drum Group", Bass = "Bass Group", Guitar = "Guitar Group", Vocal = "Vocal Group", Synth = "Synth Group" }
  local PAR = { ["Warm Parallel"] = 50 }                                     -- MIX % of the bus compressor (100 = no parallel)
  local function make_group(e, inst)
      local b = GBASE[inst]
      local v = {}
      if e.c <= 0 then
        v[1] = 0
      else
        v[1] = 1
        local ri = b.ratio + ((e.c >= 1.4) and 1 or 0) - ((e.c < 0.6) and 1 or 0)
        v[3] = clamp(ri, 0, 2)
        v[2] = r1(clamp(b.lv - b.g * e.c / (1 - 1 / ({ 2, 4, 10 })[v[3] + 1]), -30, 0))
        v[4] = clamp(b.att - ((e.fast == 1) and 1 or 0), 0, 5)
        v[5] = b.rel
        v[7] = b.sc
        v[8] = PAR[e[1]] or 100
      end
      if e.eq <= 0 then
        v[12] = 0
      else
        v[12] = 1
        v[13] = clamp(b.hpf, 10, 250)
        v[14] = r1(clamp(b.lf * e.eq + e.lo * ((inst == "Drums" or inst == "Bass") and 0.6 or 0.2), -12, 12)); v[15] = b.lff
        v[16] = r1(clamp(b.mid * e.eq - e.sc * 0.5, -12, 12)); v[17] = b.midf; v[18] = b.midq
        v[19] = r1(clamp(b.hf * e.eq + e.br * 0.6, -12, 12)); v[20] = b.hff
      end
      if e.c > 0 then
        local lost = b.q * b.g * e.c - b.w0
        if e.eq > 0 then lost = lost - b.w[1] * v[14] - b.w[2] * v[16] - b.w[3] * v[19] end
        v[6] = r1(clamp(lost, -6, 10))
      end
      if b.ds and e.eq > 0 then v[21] = 1; v[22] = 6500; v[23] = clamp(b.ds + (e.ds or 0), -50, 0) else v[21] = 0 end
      return v
  end
  for _, e in ipairs(ENG) do
    for _, inst in ipairs(INST) do
      table.insert(P.FACTORY.group, { e[2] .. " – " .. GNAME[inst], make_group(e, inst), group = e[1] })
    end
  end


  -- FOLDER tracks: the same rule as the GROUP buses. (Until 1.101.484 the mix styles' folder presets did nothing: their table
  -- was still filed under names that had been retired on 2026-12-18.)
  local FNAME = { Drums = "Drum Folder", Guitar = "Guitar Folder", Vocal = "Vocal Stack", Synth = "Synth / Keys Folder" }
  P.FACTORY.folder = {
    { "Default", {} },
    { "Drum Folder – Glue",         { [1]=1, [2]=-12, [3]=1, [4]=5, [5]=4, [6]=3, [7]=100, [8]=100 } },
    { "Drum Folder – Parallel",     { [1]=1, [2]=-24, [3]=2, [4]=2, [5]=1, [6]=6, [7]=30, [8]=50 } },
    { "Rhythm Section – Glue",      { [1]=1, [2]=-8, [3]=0, [4]=5, [5]=4, [6]=1.5, [7]=80, [8]=100 } },
    { "Guitar Folder – Glue",       { [1]=1, [2]=-10, [3]=0, [4]=4, [5]=2, [6]=2, [7]=120, [8]=100 } },
    { "Vocal Stack – Glue",         { [1]=1, [2]=-10, [3]=0, [4]=4, [5]=4, [6]=2, [7]=150, [8]=100, [21]=1, [22]=6500, [23]=-26 } },
    { "Synth / Keys Folder – Glue", { [1]=1, [2]=-8, [3]=0, [4]=5, [5]=4, [6]=1, [7]=100, [8]=100 } },
  }
  for _, e in ipairs(ENG) do
    for _, inst in ipairs({ "Drums", "Guitar", "Vocal", "Synth" }) do
      table.insert(P.FACTORY.folder, { e[2] .. " – " .. FNAME[inst], make_group(e, inst), group = e[1] })
    end
  end


  -- ---------------------------------------------------------------- GLOBÁLIS ELŐADÓI PRESETEK
  -- Minden előadóhoz: Channel Strip hangszerenként, GROUP busz és folder hangszerenként, REVERB, DELAY,
  -- MASTER, és a sávok reverb / delay send-szintjei (dB, sorrend: Drums, Bass, Guitar, Vocal, Synth).
  -- A profil mezői ugyanazok, mint a mérnököknél (c, fast, br, lo, sc, eq, tape, dark, ds, rv, dl);
  -- m = master { lo, br, glue, limiter thr, multiband, tape }
  P.ARTISTS = {
    -- the six general ones
    { "Pop", about = { "Even, bright and close: quick compression, short plate", "Egyenletes, fényes, közeli: gyors kompresszió, rövid plate" }, c = 1.0, fast = 1, br = 1.5, lo = 0.5, sc = 0.7, eq = 1.0, an = 0, tape = 0, ds = -1,
      reverb = "Pop Vocal – Short Plate", delay = "Vocal Dotted 1/8 – Soft",
      m = { 0.5, 1, 1.5, -3, 0, 0 }, srv = { -26, -60, -22, -17, -19 }, sdl = { -60, -60, -26, -22, -24 } },
    { "Rock", about = { "Punchy drums and bass, room around the drums", "Ütős dob és basszus, tér a dob körül" }, c = 1.0, fast = 0, br = 1, lo = 1, sc = 0.7, eq = 1.0, an = 0, tape = 0,
      reverb = "Studio Live Room", delay = "Lead Guitar – Dark 1/4",
      m = { 1, 0.5, 1.5, -3, 0, 0 }, srv = { -20, -60, -22, -18, -20 }, sdl = { -60, -60, -22, -24, -26 } },
    { "Blues", about = { "Little compression, warm top, echo chamber and slapback", "Kevés kompresszió, meleg magasak, zengetőkamra és slapback" }, c = 0.6, fast = 0, br = 0, lo = 0.7, sc = 0.2, eq = 0.7, an = 0, tape = 0, dark = 0.9,
      reverb = "Vintage Echo Chamber", delay = "Slapback – 50s",
      m = { 0.5, 0, 1, -2, 0, 0 }, srv = { -22, -60, -19, -20, -21 }, sdl = { -60, -60, -22, -24, -28 } },
    { "Country", about = { "Clear and open, light compression, slap on the guitar", "Tiszta és nyitott, enyhe kompresszió, slap a gitáron" }, c = 0.8, fast = 0, br = 1, lo = 0.3, sc = 0.5, eq = 0.8, an = 0, tape = 0,
      reverb = "Vocal Plate – Bright", delay = "Slapback – 50s",
      m = { 0.3, 0.7, 1, -2.5, 0, 0 }, srv = { -26, -60, -22, -18, -22 }, sdl = { -60, -60, -20, -23, -28 } },
    { "Funk", about = { "Tight and dry, firm bass, very short room", "Feszes és száraz, határozott basszus, nagyon rövid szoba" }, c = 1.0, fast = 1, br = 1, lo = 1, sc = 0.7, eq = 1.0, an = 0, tape = 0,
      reverb = "Drum Room – Tight", delay = "Vocal Slap – Dark",
      m = { 1, 0.7, 1.5, -2.5, 0, 0 }, srv = { -27, -60, -27, -21, -23 }, sdl = { -60, -60, -28, -25, -27 } },
    { "Jazz", about = { "Almost untouched: natural dynamics, natural room, no echo", "Szinte érintetlen: természetes dinamika és tér, visszhang nélkül" }, c = 0.3, fast = 0, br = 0, lo = 0, sc = 0, eq = 0.35, an = 0, tape = 0,
      reverb = "Jazz Club", delay = "Vocal Slap – Dark",
      m = { 0, 0, 0.5, -1, 0, 0 }, srv = { -20, -38, -21, -20, -20 }, sdl = { -60, -60, -60, -60, -60 } },
    { "80s Pop Rock", c = 1.2, fast = 0, br = 2, lo = 1, sc = 1, eq = 1.1, an = 1, tape = 0,
      rv = { "Bright Plate", 60, 30, 100, 40, 10000, 250 }, dl = { "Dotted 1/8 Guitar", beats = 0.75, fb = -10, lp = 5000, hp = 300, width = 100 },
      m = { 1, 1.5, 2, -4, 0, 0 }, srv = { -20, -60, -20, -16, -18 }, sdl = { -60, -60, -18, -22, -24 } },
    { "Anthemic Rock", c = 1.1, fast = 0, br = 1.5, lo = 1, sc = 1, eq = 1.1, an = 1, tape = 0,
      rv = { "Big Ambient Hall", 85, 40, 100, 30, 9000, 250 }, dl = { "Dotted 1/8 (chiming guitar)", beats = 0.75, fb = -6, lp = 5000, hp = 300, width = 100 },
      m = { 1, 1.5, 1.5, -3, 0, 0 }, srv = { -18, -60, -16, -14, -14 }, sdl = { -60, -60, -10, -22, -22 } },
    { "Sophisticated Pop", c = 0.9, fast = 0, br = 1, lo = 0.5, sc = 0.5, eq = 0.9, an = 0, tape = 0,
      rv = { "Lush Plate", 65, 45, 100, 50, 9000, 200 }, dl = { "1/4 Clean", beats = 1, fb = -16, lp = 6000, hp = 300, width = 100 },
      m = { 0.5, 1, 1, -2, 0, 0 }, srv = { -22, -60, -18, -16, -16 }, sdl = { -60, -60, -24, -20, -22 } },
    { "Synth Pop – Dark", c = 1.4, fast = 1, br = 0.5, lo = 1.5, sc = 1.5, eq = 1.2, an = 1, tape = 1, dark = 0.85,
      rv = { "Dark Long Hall", 85, 65, 100, 30, 5500, 300 }, dl = { "1/8 Dark Repeats", beats = 0.5, fb = -8, lp = 3500, hp = 300, width = 100 },
      m = { 1.5, 0.5, 2, -4, 1, 0 }, srv = { -20, -60, -20, -16, -14 }, sdl = { -60, -60, -20, -20, -18 } },
    { "Classic Rock – Big", c = 1.0, fast = 0, br = 1.5, lo = 1, sc = 0.5, eq = 1.0, an = 1, tape = 1,
      rv = { "Big Room / Hall", 75, 40, 100, 30, 9000, 200 }, dl = { "1/4 Guitar Echo", beats = 1, fb = -10, lp = 5000, hp = 300, width = 100 },
      m = { 1, 1, 1.5, -3, 0, 1 }, srv = { -18, -60, -18, -14, -18 }, sdl = { -60, -60, -18, -24, -24 } },
    { "Funk Pop", c = 1.2, fast = 1, br = 2, lo = 1, sc = 1, eq = 1.1, an = 0, tape = 0,
      rv = { "Short Bright Room", 30, 30, 100, 10, 10000, 300 }, dl = { "1/8 Slap", beats = 0.5, fb = -18, lp = 6000, hp = 400, width = 100 },
      m = { 1, 1.5, 2, -4, 0, 0 }, srv = { -26, -60, -26, -22, -22 }, sdl = { -60, -60, -26, -24, -26 } },
    { "Synthwave", c = 1.1, fast = 0, br = 1, lo = 1.5, sc = 1, eq = 1.0, an = 1, tape = 1, dark = 0.9,
      rv = { "80s Snare Hall", 80, 45, 100, 40, 8000, 250 }, dl = { "Dotted 1/8 Synth", beats = 0.75, fb = -8, lp = 4500, hp = 300, width = 100 },
      m = { 1.5, 1, 2, -4, 0, 1 }, srv = { -16, -60, -16, -14, -12 }, sdl = { -60, -60, -18, -18, -16 } },
    { "80s Pop – Dance", c = 0.8, fast = 0, br = 1.5, lo = 1, sc = 0.5, eq = 1.0, an = 0, tape = 0,
      rv = { "Big Clean Hall", 80, 45, 100, 40, 9000, 200 }, dl = { "1/4 Clean", beats = 1, fb = -16, lp = 7000, hp = 300, width = 100 },
      m = { 1, 1.5, 1, -3, 0, 0 }, srv = { -24, -60, -22, -16, -18 }, sdl = { -60, -60, -26, -20, -24 } },
    { "90s Alternative Rock", c = 1.2, fast = 0, br = 0.5, lo = 1.5, sc = 0.5, eq = 1.0, an = 1, tape = 1,
      rv = { "Rock Room / Plate", 55, 50, 100, 20, 8000, 200 }, dl = { "Slapback", ms = 110, fb = -150, lp = 5000, hp = 200, width = 60 },
      m = { 1.5, 0.5, 1.5, -4, 0, 1 }, srv = { -20, -60, -20, -16, -20 }, sdl = { -60, -60, -24, -22, -26 } },
    { "Synth Pop – Bright", c = 1.1, fast = 0, br = 2, lo = 0.5, sc = 1, eq = 1.1, an = 0, tape = 0,
      rv = { "Bright 80s Hall", 75, 30, 100, 40, 11000, 250 }, dl = { "1/8 Pop Throw", beats = 0.5, fb = -14, lp = 7000, hp = 400, width = 100 },
      m = { 0.5, 2, 1.5, -3, 0, 0 }, srv = { -18, -60, -18, -14, -14 }, sdl = { -60, -60, -22, -18, -20 } },
    { "Britpop", c = 1.6, fast = 0, br = 1, lo = 1, sc = 1, eq = 1.2, an = 1, tape = 1,
      rv = { "Small Rock Room", 35, 50, 100, 10, 8000, 200 }, dl = { "1/4 Guitar", beats = 1, fb = -14, lp = 5000, hp = 300, width = 100 },
      m = { 1, 1, 3, -8, 1, 1 }, srv = { -22, -60, -22, -18, -22 }, sdl = { -60, -60, -26, -22, -26 } },
    { "80s Art Pop", c = 1.1, fast = 0, br = 1.5, lo = 1, sc = 1, eq = 1.1, an = 0, tape = 0,
      rv = { "Big 80s Hall", 85, 40, 100, 40, 9500, 250 }, dl = { "1/4 Wide", beats = 1, fb = -12, lp = 6000, hp = 300, width = 100 },
      m = { 1, 1.5, 1.5, -3, 0, 0 }, srv = { -18, -60, -18, -14, -14 }, sdl = { -60, -60, -20, -20, -20 } },
    { "70s Soft Rock", c = 0.8, fast = 0, br = 0, lo = 1, sc = 0.5, eq = 0.9, an = 1, tape = 1, dark = 0.85,
      rv = { "Warm Plate / Chamber", 55, 55, 100, 30, 7000, 200 }, dl = { "Slap", ms = 100, fb = -18, lp = 4000, hp = 200, width = 60 },
      m = { 1, 0, 1, -2, 0, 1 }, srv = { -28, -60, -22, -18, -20 }, sdl = { -60, -60, -26, -24, -26 } },
    { "70s Hard Rock", c = 1.1, fast = 0, br = -0.5, lo = 1.5, sc = 0.5, eq = 1.0, an = 1, tape = 1, dark = 0.8,
      rv = { "Big Stone Room", 60, 50, 100, 10, 7000, 150 }, dl = { "Slapback", ms = 100, fb = -16, lp = 4000, hp = 200, width = 60 },
      m = { 1.5, 0, 1.5, -3, 0, 1 }, srv = { -14, -60, -20, -16, -20 }, sdl = { -60, -60, -22, -18, -26 } },
    { "80s Ballad", c = 1.3, fast = 1, br = 1.5, lo = 1.5, sc = 1, eq = 1.2, an = 0, tape = 0,
      rv = { "Gated-Style Room", 50, 30, 100, 0, 10000, 200 }, dl = { "1/4 Vocal Echo", beats = 1, fb = -14, lp = 6000, hp = 300, width = 100 },
      m = { 1.5, 1.5, 2, -3, 0, 0 }, srv = { -12, -60, -20, -16, -16 }, sdl = { -60, -60, -24, -20, -22 } },
    { "Funk / Soul – Horns", c = 0.8, fast = 0, br = 1.5, lo = 1, sc = 0.5, eq = 1.0, an = 1, tape = 0,
      rv = { "Studio Plate", 60, 40, 100, 30, 10000, 200 }, dl = { "1/8 Clean", beats = 0.5, fb = -18, lp = 7000, hp = 300, width = 100 },
      m = { 1, 1.5, 1, -2, 0, 0 }, srv = { -24, -60, -24, -16, -18 }, sdl = { -60, -60, -26, -22, -24 } },
    { "Singer-Songwriter – Blues", c = 0.9, fast = 0, br = 0.5, lo = 1, sc = 0.5, eq = 0.9, an = 1, tape = 1,
      rv = { "Warm Room / Plate", 55, 50, 100, 25, 8000, 200 }, dl = { "1/4 Warm", beats = 1, fb = -12, lp = 3500, hp = 300, width = 100 },
      m = { 1, 0.5, 1, -2, 0, 1 }, srv = { -24, -60, -20, -18, -20 }, sdl = { -60, -60, -22, -22, -24 } },
    { "Blues Rock – Live", c = 0.7, fast = 0, br = 0.5, lo = 1, sc = 0, eq = 0.8, an = 1, tape = 1,
      rv = { "Live Club Room", 35, 50, 100, 10, 8000, 150 }, dl = { "Slapback", ms = 110, fb = -150, lp = 5000, hp = 200, width = 60 },
      m = { 1, 0.5, 1, -2, 0, 1 }, srv = { -24, -60, -20, -20, -22 }, sdl = { -60, -60, -20, -24, -26 } },
  }
  for _, a in ipairs(P.added("artists")) do P.ARTISTS[#P.ARTISTS + 1] = a end   -- új előadók (csomag + saját)
  for _, a in ipairs(P.ARTISTS) do
    local nm = a[1]
    for _, inst in ipairs(INST) do
      table.insert(P.FACTORY.strip,  { nm .. " – " .. inst, strip_preset(a, inst), artist = nm })
      table.insert(P.FACTORY.group,  { nm .. " – " .. GNAME[inst], make_group(a, inst), artist = nm })
      table.insert(P.FACTORY.folder, { nm .. " – " .. inst .. " Folder", make_group(a, inst), artist = nm })
    end
    local m = a.m
    local glue = m[3]
    local gr = glue + 0.5                        -- dB off the loudest moments of a mix at about -14 LUFS (its peaks reach -7 dB in the detector)
    table.insert(P.FACTORY.master, { nm .. " – Master", { [1] = 1, [2] = 25, [3] = m[1], [4] = 70, [5] = 0, [8] = m[2], [9] = 12000,
      [10] = 1, [11] = r1(-7 - gr / (glue >= 3 and 0.75 or 0.5)), [12] = glue >= 3 and 1 or 0, [13] = glue >= 2 and 4 or 5, [14] = 4, [15] = r1(gr * 0.4),
      [16] = 80, [17] = 100, [18] = m[5], [19] = 1, [20] = m[4], [21] = -1, [22] = 100, [23] = m[6] }, artist = nm })
    a.reverb = a.reverb or P.nearest_reverb(a.rv)       -- by name, or the nearest one of the list
    a.delay = a.delay or P.nearest_delay(a.dl)
  end
  function P.artist(name) for _, a in ipairs(P.ARTISTS) do if a[1] == name then return a end end end

  -- GLOBÁLIS MÉRNÖK-PRESETEK: a mérnök meglévő presetjeiből válogat hangszerenként
  P.ENGINEERS = {}
  for _, e in ipairs(ENG) do P.ENGINEERS[#P.ENGINEERS + 1] = { e[1], e[2], user = e.user, pkg = e.pkg, base = e.base, note = e.note, an = e.an } end
  function P.engineer_find(kind, eng, inst)
    if (kind == "reverb" or kind == "delay") and P.ENG_FX and P.ENG_FX[eng] then return P.find(kind, P.ENG_FX[eng][kind]) end
    local best
    for _, p in ipairs(P.FACTORY[kind]) do
      if p.group == eng then
        if not inst then return p end
        if inst_of(p[1]) == inst then
          if not p[1]:lower():find("backing", 1, true) then return p end
          best = best or p
        end
      end
    end
    if best then return best end
    if kind == "folder" then return P.engineer_find("group", eng, inst) end
  end

  -- 2026-12-18: the artist / engineer presets were retired: the profiles are now genres and mix styles, shown by
  -- their own names (no "<name> Style").
  function P.style(n) return n end

  -- almenükön belüli sorrend: Drums, Bass, Guitar, Vocal, Synth, a többi
  P.INST_RANK = function(name)
    local i = inst_of(name)
    local r = { Drums = 1, Bass = 2, Guitar = 3, Vocal = 4, Synth = 5 }
    local l = name:lower()
    return (i and r[i] or 6) + ((l:find("backing") and 0.5) or 0)
  end
end

-- ---------------------------------------------------------------- saját presetek (fájl)
local function user_path(kind)
  local d = reaper.GetResourcePath() .. "/Data/Console_Presets"
  reaper.RecursiveCreateDirectory(d, 0)
  return d .. "/" .. (P.KINDS[kind].user or kind) .. ".txt"
end

local ucache = {}
function P.user(kind)
  local uk = P.KINDS[kind].user or kind
  if ucache[uk] then return ucache[uk] end
  local list = {}
  local f = io.open(user_path(kind), "r")
  if f then
    for ln in f:lines() do
      local name, data, fxd, fxnm = ln:match("^(.-)\t([^\t]*)\t?([^\t]*)\t?(.*)$")
      if name and name ~= "" then
        local v = {}
        for i, x in data:gmatch("(%d+)=([%-%d%.e]+)") do v[tonumber(i)] = tonumber(x) end
        local fxn
        if fxd and fxd ~= "" then
          fxn = {}
          for i, x in fxd:gmatch("(%d+)=([%-%d%.e]+)") do fxn[tonumber(i)] = tonumber(x) end
        end
        list[#list + 1] = { name, v, user = true, fxn = fxn, fxname = fxnm }
      end
    end
    f:close()
  end
  ucache[uk] = list
  return list
end

local function write_user(kind)
  local f = io.open(user_path(kind), "w")
  if not f then reaper.MB("The preset file cannot be written:\n" .. user_path(kind), "Console", 0) return end
  for _, p in ipairs(P.user(kind)) do
    local parts = {}
    for _, i in ipairs(P.KINDS[kind].idx) do
      if p[2][i] then parts[#parts + 1] = i .. "=" .. string.format("%.6g", p[2][i]) end
    end
    local fparts = {}
    if p.fxn then
      local ks = {}
      for i in pairs(p.fxn) do ks[#ks + 1] = i end
      table.sort(ks)
      for _, i in ipairs(ks) do fparts[#fparts + 1] = i .. "=" .. string.format("%.6g", p.fxn[i]) end
    end
    f:write(p[1], "\t", table.concat(parts, ";"), "\t", table.concat(fparts, ";"), "\t", p.fxname or "", "\n")
  end
  f:close()
end

-- gyári + saját presetek egy listában
function P.all(kind)
  local t = {}
  for _, p in ipairs(P.FACTORY[kind]) do t[#t + 1] = p end
  for _, p in ipairs(P.user(kind)) do t[#t + 1] = p end
  return t
end

-- teljes értéktábla (alapértékekkel kiegészítve)
function P.values(kind, preset)
  local d, v = P.defaults(kind), {}
  local base = (not preset.user) and P.KINDS[kind].base or {}
  for _, i in ipairs(P.KINDS[kind].idx) do
    v[i] = preset[2][i]
    if v[i] == nil then v[i] = base[i] end
    if v[i] == nil then v[i] = d[i] end
  end
  return v
end

-- ---------------------------------------------------------------- sávhoz kötött állapot
local function ekey(kind) return "P_EXT:" .. ((kind and P.KINDS[kind] and P.KINDS[kind].extkey) or "ConsolePreset") end
function P.current(tr, kind)
  local _, n = reaper.GetSetMediaTrackInfo_String(tr, ekey(kind), "", false)
  return n ~= "" and n or nil
end

function P.find(kind, name)
  if not name then return nil end
  for _, p in ipairs(P.user(kind)) do if p[1] == name then return p end end
  for _, p in ipairs(P.FACTORY[kind]) do if p[1] == name then return p end end
end

local function read(tr, fx, kind)
  local v = {}
  for _, i in ipairs(P.KINDS[kind].idx) do v[i] = (reaper.TrackFX_GetParam(tr, fx, i - 1)) end
  return v
end

P.read = read          -- a strip's current values (strip settings copy / paste in the Console)

-- ---------------------------------------------------------------- a busz effektje (ReaVerbate / ReaDelay)
function P.plugin(tr, kind)
  local key = P.KINDS[kind].plugin
  if not key then return -1 end
  local _, g = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleBusFX", "", false)
  if g ~= "" then                                   -- a Console Mixerből cserélt plugin
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
      if reaper.TrackFX_GetFXGUID(tr, i) == g then return i end
    end
  end
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, n = reaper.TrackFX_GetFXName(tr, i, "")
    local l = (n or ""):lower()
    if l:find(key, 1, true) then return i end
  end
  return -1
end

local function num(s)
  if not s or s == "" then return nil end
  local l = s:lower()
  if l:find("inf", 1, true) then return l:find("-inf", 1, true) and -math.huge or math.huge end
  local n = tonumber((l:match("%-?%d*%.?%d+") or ""))
  if n and l:match("%d%s*k") then n = n * 1000 end
  return n
end
local function topfmt(tr, fx, p)
  local ok, s = reaper.TrackFX_FormatParamValueNormalized(tr, fx, p, 1, "")
  return ok and s or ""
end
-- valódi érték beállítása paraméternév-minta alapján; kind: "pct" (0..100), "wet", "dry", "zero"
local function setp(tr, fx, pattern, value, kind)
  local L = P.L
  local p = L.param(tr, fx, pattern)
  if not p then return end
  if kind == "zero" then reaper.TrackFX_SetParamNormalized(tr, fx, p, 0) return end
  local top = topfmt(tr, fx, p)
  if kind == "pct" then
    local hi = num(top)
    if hi and hi <= 1.01 then value = value / 100 end
  elseif kind == "wet" or kind == "dry" then
    if top:find("%%") then value = (kind == "wet") and 100 or 0
    else value = (kind == "wet") and 0 or -math.huge end
  end
  if value == -math.huge then value = -1e9 end
  L.set_value(tr, fx, p, value)
end

local function fxname(tr, fx)
  local _, n = reaper.TrackFX_GetFXName(tr, fx, "")
  return (n or "")
end

local function apply_fx(tr, kind, preset)
  local fx = P.plugin(tr, kind)
  if fx < 0 then return end
  if preset.fxn then
    -- saját preset: csak ugyanarra a pluginra töltjük vissza
    if preset.fxname and preset.fxname ~= "" and preset.fxname ~= fxname(tr, fx) then return end
    for p, v in pairs(preset.fxn) do reaper.TrackFX_SetParamNormalized(tr, fx, p, v) end
    return
  end
  local f = preset.fx
  if not f then return end
  -- a gyári beállítások a ReaVerbate / ReaDelay paramétereire vonatkoznak
  if not fxname(tr, fx):lower():find(P.KINDS[kind].plugin, 1, true) then return end
  setp(tr, fx, "^wet", 0, "wet"); setp(tr, fx, "^dry", 0, "dry")
  if kind == "reverb" then
    setp(tr, fx, "room", f[1], "pct"); setp(tr, fx, "damp", f[2], "pct"); setp(tr, fx, "width", f[3], "pct")
    setp(tr, fx, "delay", f[4]); setp(tr, fx, "lo.*pass", f[5]); setp(tr, fx, "hi.*pass", f[6])
  elseif kind == "delay" then
    local _, _, bpm = reaper.TimeMap_GetTimeSigAtTime(0, reaper.GetCursorPosition())
    local ms = f.ms or (60000 / bpm * f.beats)
    setp(tr, fx, "length.*mus", 0, "zero")
    setp(tr, fx, "length.*time", ms)
    setp(tr, fx, "feedback", f.fb)
    setp(tr, fx, "lo.*pass", f.lp); setp(tr, fx, "hi.*pass", f.hp)
    setp(tr, fx, "width", f.width, "pct")
  end
end

-- ReaVerbate / ReaDelay values without a preset (convert_lib.lua)
function P.set_busfx(tr, kind, f) apply_fx(tr, kind, { fx = f }) end

-- a plugin normalizált értékei (mentéshez / módosítás-figyeléshez)
local function fx_snapshot(tr, kind)
  local fx = P.plugin(tr, kind)
  if fx < 0 then return nil end
  local t = {}
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, nm = reaper.TrackFX_GetParamName(tr, fx, p, "")
    local l = (nm or ""):lower()
    if l ~= "bypass" and l ~= "wet" and l ~= "delta" then t[p] = reaper.TrackFX_GetParamNormalized(tr, fx, p) end
  end
  return t
end
local function snap_str(t)
  if not t then return "" end
  local ks, o = {}, {}
  for i in pairs(t) do ks[#ks + 1] = i end
  table.sort(ks)
  for _, i in ipairs(ks) do o[#o + 1] = i .. "=" .. string.format("%.5f", t[i]) end
  return table.concat(o, ";")
end

-- eltér-e a panel egy adott presettől (csak a panel-értékek)?
function P.differs(tr, fx, kind, preset)
  local want, have = P.values(kind, preset), read(tr, fx, kind)
  for _, i in ipairs(P.KINDS[kind].idx) do
    if want[i] and have[i] and math.abs(want[i] - have[i]) > math.max(0.011, math.abs(want[i]) * 0.002) then return true end
  end
  return false
end

-- eltér-e a panel (és a busz effektje) a betöltött presettől?
function P.modified(tr, fx, kind)
  local p = P.find(kind, P.current(tr, kind))
  if not p then return false end
  local want, have = P.values(kind, p), read(tr, fx, kind)
  for _, i in ipairs(P.KINDS[kind].idx) do
    if want[i] and have[i] and math.abs(want[i] - have[i]) > math.max(0.011, math.abs(want[i]) * 0.002) then return true end
  end
  if P.KINDS[kind].plugin then
    local _, saved = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsolePresetFX", "", false)
    if saved ~= "" and saved ~= snap_str(fx_snapshot(tr, kind)) then return true end
  end
  return false
end

function P.apply(tr, fx, kind, preset)
  reaper.Undo_BeginBlock()
  local v = P.values(kind, preset)
  -- no tape on single tracks (it clouds the mix); folder / group buses keep the preset's tape
  local track_only = kind == "strip" and reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") < 1
  for _, i in ipairs(P.KINDS[kind].idx) do
    -- TAPE switches are never turned on by a preset: since 2026-12-19 the slot holds only the user's own plug-in
    if (kind == "strip" and i == 27) or (kind == "master" and i == 23) then reaper.TrackFX_SetParam(tr, fx, i - 1, 0)
    elseif track_only and i == 27 then reaper.TrackFX_SetParam(tr, fx, 26, 0)
    elseif v[i] then reaper.TrackFX_SetParam(tr, fx, i - 1, v[i]) end
  end
  if P.KINDS[kind].plugin then
    apply_fx(tr, kind, preset)
    reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsolePresetFX", snap_str(fx_snapshot(tr, kind)), true)
  end
  reaper.GetSetMediaTrackInfo_String(tr, ekey(kind), preset[1], true)
  reaper.Undo_EndBlock("Console: preset – " .. preset[1], -1)
end

-- léptetés a listában (dir = 1 / -1)
function P.step(tr, fx, kind, dir)
  local all = P.all(kind)
  local cur, pos = P.current(tr, kind), 0
  for i, p in ipairs(all) do if p[1] == cur then pos = i end end
  pos = pos + dir
  if pos < 1 then pos = #all elseif pos > #all then pos = 1 end
  P.apply(tr, fx, kind, all[pos])
end

function P.save_as(tr, fx, kind, name)
  if not name then
    local ok, txt = reaper.GetUserInputs("Save preset", 1, "Name:,extrawidth=160", P.current(tr, kind) or "")
    if not ok or txt == "" then return end
    name = txt
  end
  for _, p in ipairs(P.FACTORY[kind]) do
    if p[1] == name then name = name .. " (user)" break end
  end
  local list = P.user(kind)
  local vals = read(tr, fx, kind)
  local snap = P.KINDS[kind].plugin and fx_snapshot(tr, kind) or nil
  local pfx = P.KINDS[kind].plugin and P.plugin(tr, kind) or -1
  local snapname = pfx >= 0 and fxname(tr, pfx) or nil
  local found = false
  for _, p in ipairs(list) do
    if p[1] == name then
      if reaper.MB("A user preset with this name already exists:\n" .. name .. "\n\nOverwrite it?", "Save preset", 4) ~= 6 then return end
      p[2] = vals; p.fxn = snap; p.fxname = snapname; found = true
    end
  end
  if not found then list[#list + 1] = { name, vals, user = true, fxn = snap, fxname = snapname } end
  table.sort(list, function(a, b) return a[1]:lower() < b[1]:lower() end)
  write_user(kind)
  reaper.GetSetMediaTrackInfo_String(tr, ekey(kind), name, true)
  if snap then reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsolePresetFX", snap_str(snap), true) end
end

function P.delete(tr, kind, name)
  if reaper.MB("Delete this user preset?\n" .. name, "Delete preset", 4) ~= 6 then return end
  local list = P.user(kind)
  for i = #list, 1, -1 do if list[i][1] == name then table.remove(list, i) end end
  write_user(kind)
  if P.current(tr, kind) == name then reaper.GetSetMediaTrackInfo_String(tr, ekey(kind), "", true) end
end

-- menü (gfx ablakból hívható)
function P.menu(tr, fx, kind)
  local items, acts = {}, {}
  local cur = P.current(tr, kind)
  local function add(label, act, sep, checked)
    label = label:gsub("[|!#<>]", "")
    items[#items + 1] = (sep and "|" or "") .. (checked and "!" or "") .. label
    acts[#acts + 1] = act
  end
  -- csoport nélküli gyári presetek
  for _, p in ipairs(P.FACTORY[kind]) do
    if not p.group and not p.artist and not p.cat then add(p[1], function() P.apply(tr, fx, kind, p) end, false, p[1] == cur) end
  end
  -- REVERB / DELAY: the plug-in's factory presets in the same categories as its own preset list
  local cats, corder = {}, {}
  for _, p in ipairs(P.FACTORY[kind]) do
    if p.cat then
      if not cats[p.cat] then cats[p.cat] = {}; corder[#corder + 1] = p.cat end
      table.insert(cats[p.cat], p)
    end
  end
  for _, c in ipairs(corder) do
    local mark = ""
    for _, p in ipairs(cats[c]) do if p[1] == cur then mark = "  ●" end end
    items[#items + 1] = ">" .. c:gsub("[|!#<>]", "") .. mark
    for k, p in ipairs(cats[c]) do
      items[#items + 1] = (k == #cats[c] and "<" or "") .. (p[1] == cur and "!" or "") .. p[1]:gsub("[|!#<>]", "")
      acts[#acts + 1] = function() P.apply(tr, fx, kind, p) end
    end
  end
  -- mérnök-stílusok: almenü mérnökönként
  local groups, gorder = {}, {}
  for _, p in ipairs(P.FACTORY[kind]) do
    if p.group then
      if not groups[p.group] then groups[p.group] = {}; gorder[#gorder + 1] = p.group end
      table.insert(groups[p.group], p)
    end
  end
  for _, g in ipairs(gorder) do
    table.sort(groups[g], function(a, b)
      local ra, rb = P.INST_RANK(a[1]), P.INST_RANK(b[1])
      if ra ~= rb then return ra < rb end
      return a[1] < b[1]
    end)
  end
  local firstg = true
  -- előadói presetek: "Artist sound" almenü, benne előadónként
  local arts, aorder = {}, {}
  for _, p in ipairs(P.FACTORY[kind]) do
    if p.artist then
      if not arts[p.artist] then arts[p.artist] = {}; aorder[#aorder + 1] = p.artist end
      table.insert(arts[p.artist], p)
    end
  end
  if #aorder > 0 then
    items[#items + 1] = "|>Musician sound (global presets)"
    for ai, an in ipairs(aorder) do
      local list = arts[an]
      local mark = ""
      for _, p in ipairs(list) do if p[1] == cur then mark = "  ●" end end
      if #list == 1 then
        local p = list[1]
        items[#items + 1] = p[1]:gsub("[|!#<>]", "") .. mark
        acts[#acts + 1] = function() P.apply(tr, fx, kind, p) end
      else
        items[#items + 1] = ">" .. P.style(an):gsub("[|!#<>]", "") .. mark
        for k, p in ipairs(list) do
          items[#items + 1] = (k == #list and "<" or "") .. p[1]:gsub("[|!#<>]", "") .. (p[1] == cur and "  ●" or "")
          acts[#acts + 1] = function() P.apply(tr, fx, kind, p) end
        end
      end
    end
    items[#items + 1] = "<(starting points – genres and mix styles)"
    acts[#acts + 1] = function() end
  end
  for _, g in ipairs(gorder) do
    local mark = ""
    for _, p in ipairs(groups[g]) do if p[1] == cur then mark = "  ●" end end
    items[#items + 1] = (firstg and "|" or "") .. ">" .. P.style(g):gsub("[|!#<>]", "") .. mark
    firstg = false
    for k, p in ipairs(groups[g]) do
      local last = k == #groups[g]
      items[#items + 1] = (last and "<" or "") .. p[1]:gsub("[|!#<>]", "") .. (p[1] == cur and "  ●" or "")
      acts[#acts + 1] = function() P.apply(tr, fx, kind, p) end
    end
  end
  local first = true
  for _, p in ipairs(P.user(kind)) do
    add("★ " .. p[1], function() P.apply(tr, fx, kind, p) end, first, p[1] == cur)
    first = false
  end
  add("Save as new preset…", function() P.save_as(tr, fx, kind) end, true)
  local cp = P.find(kind, cur)
  if cp and cp.user then
    add("Overwrite: " .. cur, function() P.save_as(tr, fx, kind, cur) end)
    add("Delete: " .. cur, function() P.delete(tr, kind, cur) end)
  end
  if cp and P.modified(tr, fx, kind) then
    add("Revert: " .. cur, function() P.apply(tr, fx, kind, cp) end)
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r > 0 and acts[r] then acts[r]() end
end

return P
