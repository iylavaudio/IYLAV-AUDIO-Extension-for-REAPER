-- plugin_info.lua  –  type and short description of REAPER's and IYLAV's own plug-ins (for the + PLUGIN menu
-- "By type" grouping and the amp detection). Third-party plug-ins are not described.
local I = {}

-- típusok (szűrő) – sorrend a menüben
I.TYPES = { "EQ", "Dynamics", "Reverb", "Delay", "Modulation", "Saturation / Tape", "Amp / Guitar", "Channel strip",
  "Instrument", "MIDI", "Pitch / Vocal", "Mastering", "Analyzer / Utility", "Other" }

-- price: "free", "paid", "free + paid" (a gyártónak van ingyenes és fizetős terméke is)
I.VENDORS = {
  ["reaper (cockos)"]     = { url = "https://www.reaper.fm", price = "free", note = "Included with REAPER (Cockos). JS effects come with their source code." },
  ["the flow"]            = { price = "free", note = "Part of IYLAV AUDIO Extension." },
}

-- egyes pluginek (név-szavak, kisbetűvel) – felülírja a gyártói adatot
I.PLUGINS = {
  -- REAPER (Cockos)
  { words = { "reaeq" }, type = "EQ", desc = "Parametric EQ with unlimited bands and a spectrum view." },
  { words = { "reacomp" }, type = "Dynamics", desc = "Versatile compressor with sidechain, lookahead and RMS / peak detection." },
  { words = { "reaxcomp" }, type = "Dynamics", desc = "Multiband compressor." },
  { words = { "reagate" }, type = "Dynamics", desc = "Noise gate with sidechain and filters." },
  { words = { "realimit" }, type = "Mastering", desc = "Brickwall / true-peak limiter." },
  { words = { "readelay" }, type = "Delay", desc = "Multi-tap delay with filters and tempo sync." },
  { words = { "reaverbate" }, type = "Reverb", desc = "Simple algorithmic reverb." },
  { words = { "reaverb" }, type = "Reverb", desc = "Convolution reverb (impulse responses) with generated tails." },
  { words = { "reapitch" }, type = "Pitch / Vocal", desc = "Pitch shifter with formant control." },
  { words = { "reatune" }, type = "Pitch / Vocal", desc = "Tuner and automatic / manual pitch correction." },
  { words = { "reafir" }, type = "EQ", desc = "FFT EQ, dynamics and noise reduction (subtract mode)." },
  { words = { "reavocode" }, type = "Modulation", desc = "Vocoder." },
  { words = { "reavoice" }, type = "Pitch / Vocal", desc = "MIDI-controlled voice / harmony generator." },
  { words = { "reasynth" }, type = "Instrument", desc = "Simple subtractive synth." },
  { words = { "reasyndr" }, type = "Instrument", desc = "Simple drum synth." },
  { words = { "reasamplomatic" }, type = "Instrument", desc = "Sampler (one-shots, multisampling, drum pads)." },
  { words = { "reacontrolmidi" }, type = "MIDI", desc = "Sends MIDI CC / program changes; MIDI filtering." },
  { words = { "reainsert" }, type = "Analyzer / Utility", desc = "Hardware insert: send to and return from outboard gear." },
  { words = { "reastream" }, type = "Analyzer / Utility", desc = "Streams audio / MIDI between computers or REAPER instances." },
  { words = { "reasurround" }, type = "Analyzer / Utility", desc = "Surround panner." },
  { words = { "reacast" }, type = "Analyzer / Utility", desc = "Internet radio broadcaster." },
  { words = { "reaninjam" }, type = "Analyzer / Utility", desc = "NINJAM online jamming client." },
  { words = { "reaaudiounit", "reavsthost" }, type = "Analyzer / Utility", desc = "Hosts another plug-in." },
}

-- típus a Console-integráció kategóriájából
I.FROM_CAT = { dyn = "Dynamics", eq = "EQ", tape = "Saturation / Tape", delay = "Delay", reverb = "Reverb", guitar = "Amp / Guitar" }

-- típus a névből (szavak)
I.KEYWORDS = {
  { "Analyzer / Utility", { "analy", "meter", "scope", "spectrum", "loudness", "lufs", "tuner", "utility", "correl" } },
  { "Mastering", { "master", "maximi" } },
  { "Channel strip", { "channel strip", "strip", "console" } },
  { "Amp / Guitar", { "amp", "cab", "guitar", "bass amp", "pedal", "fuzz", "overdrive" } },
  { "Reverb", { "verb", "reverb", "hall", "plate", "room", "chamber", "spring" } },
  { "Modulation", { "chorus", "flang", "phase", "phaser", "tremolo", "vibrato", "rotary", "leslie", "ensemble", "dimension", "modul" } },
  { "Delay", { "delay", "echo", "dly" } },
  { "Saturation / Tape", { "tape", "satur", "drive", "distort", "tube", "warm", "crush", "lofi", "lo-fi", "color" } },
  { "Pitch / Vocal", { "pitch", "tune", "vocal", "voice", "harmon", "de-ess", "deess", "doubler" } },
  { "EQ", { "eq", "equal", "filter" } },
  { "Dynamics", { "comp", "limit", "gate", "expand", "transient", "dynamic", "leveler", "leveling", "bus", "clip" } },
  { "Instrument", { "synth", "piano", "keys", "organ", "drum", "sampler", "strings", "rompler" } },
}

local function has(s, w)
  if #w >= 4 then return s:find(w, 1, true) ~= nil end   -- hosszabb szó: bárhol (pl. "reaverbate", "somechorus")
  local i = s:find(w, 1, true)
  while i do
    local b, a = s:sub(i - 1, i - 1), s:sub(i + #w, i + #w)
    if (i == 1 or not b:match("[%w]")) and (#w >= 4 or not a:match("[%w]")) then return true end
    i = s:find(w, i + 1, true)
  end
  return false
end

function I.vendor(v) return v and I.VENDORS[v:lower()] end
function I.plugin(name)
  local n = name:lower()
  for _, p in ipairs(I.PLUGINS) do for _, w in ipairs(p.words) do if has(n, w) then return p end end end
end

-- it = { name, vendor, formats, entries } → type, desc, price, url
function I.info(it)
  local p = I.plugin(it.name) or {}
  local v = I.vendor(it.vendor) or {}
  local t = p.type
  if not t and it.entries then for _, e in ipairs(it.entries) do t = t or I.FROM_CAT[e.cat] end end
  t = t or it.jstype
  if not t then
    for _, f in ipairs(it.formats or {}) do if f:match("I$") then t = "Instrument" end end
  end
  if not t then
    local n = it.name:lower()
    for _, k in ipairs(I.KEYWORDS) do
      for _, w in ipairs(k[2]) do if has(n, w) then t = k[1] break end end
      if t then break end
    end
  end
  t = t or "Other"
  local desc = p.desc
  if not desc and it.entries and it.entries[1] then
    local lab = it.entries[1].label or ""
    local what = lab:match("%(([^()]+)%)%s*$")
    desc = t .. (what and (" – " .. what) or "") .. (it.vendor ~= "" and (" by " .. it.vendor) or "") .. "."
  end
  if not desc then
    local kind = ({ MIDI = "A MIDI tool", EQ = "An equalizer", Dynamics = "A dynamics processor (compressor / limiter / gate)", Reverb = "A reverb",
      Delay = "A delay / echo", Modulation = "A modulation effect (chorus, flanger, phaser…)", ["Saturation / Tape"] = "A saturation / tape-colour effect",
      ["Amp / Guitar"] = "A guitar / bass amp or pedal", ["Channel strip"] = "A channel strip (EQ, dynamics and more in one)",
      Instrument = "A virtual instrument", ["Pitch / Vocal"] = "A pitch / vocal processor", Mastering = "A mastering tool",
      ["Analyzer / Utility"] = "An analyzer / utility", Other = "A plug-in" })[t]
    desc = kind .. (it.vendor ~= "" and (" by " .. it.vendor) or "") .. "."
  end
  local price = p.price or v.price
  local rom = p.rom or v.rom
  local url = v.url
  if not p.desc and (it.formats or {})[1] == "JS" then desc = desc:gsub("%.$", "") .. " (JSFX – source code included)." end
  return { type = t, desc = desc, vnote = v.note, price = price, rom = rom, url = url, generic = (p.desc == nil and not it.entries) }
end

return I
