-- rea_ui_lib.lua – IYLAV's own faces for REAPER's plug-ins. This file knows the parameters, "IYLAV - Plug-in window.lua" draws them.
-- The sound stays REAPER's: every value is read from and written to the plug-in in the unit it shows itself. Parameters are found by NAME,
-- never by number; one this file does not know (a newer REAPER) still gets a knob, in the group MORE, with the name REAPER gives it.
--   RU = dofile(dir.. "rea_ui_lib.lua").init(L);  m = RU.model(tr, fx)
local RU = {}
local L

RU.KINDS = { "reaeq", "reacomp", "reagate", "reaxcomp", "realimit", "reaverbate", "readelay" }
RU.TITLE = { reaeq = "ReaEQ", reacomp = "ReaComp", reagate = "ReaGate", reaxcomp = "ReaXcomp", realimit = "ReaLimit", reaverbate = "ReaVerbate", readelay = "ReaDelay" }
function RU.kind(tr, fx)
  if not fx or fx < 0 then return nil end
  local ok, id = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
  id = (ok and id or ""):lower():match("([^/\\]*)$") or ""
  -- an offline plug-in (the limiter while it is switched off) reports no file: its original name tells what it is
  if id == "" then
    local ok2, on = reaper.TrackFX_GetNamedConfigParm(tr, fx, "original_name")
    on = ok2 and on:lower():match("^vst3?i?: (%w+) %(cockos%)") or ""
    for _, k in ipairs(RU.KINDS) do if on == k then return k end end
  end
  for _, k in ipairs(RU.KINDS) do if id:find(k .. ".", 1, true) == 1 then return k end end
  return nil
end

-- { name pattern (lower case, without the band number), label, unit, lowest, highest, scale, default, group, English, Hungarian }
-- scale: lin, log (frequencies, times, ratios); key = on / off. lowest / highest = the knob's range, the plug-in may take more (type a value)
local FR = { "^freq", "FREQ", "Hz", 20, 20000, "log", nil, "band", "Frequency of the band.", "A sáv frekvenciája." }
RU.SPEC = {
  reacomp = {
    { "^thresh", "THRESHOLD", "dB", -60, 0, "lin", 0, "COMPRESSOR", "Above this level the sound is turned down.", "E fölött a szint fölött halkít." },
    { "^ratio", "RATIO", ": 1", 1, 20, "log", 2, "COMPRESSOR", "How strongly: 4 : 1 = 4 dB more in, 1 dB more out.", "Milyen erősen: 4 : 1 = 4 dB-lel több bemenetből 1 dB-lel több kimenet." },
    { "^attack", "ATTACK", "ms", 0.1, 200, "log", 3, "COMPRESSOR", "How fast it turns down. Slow lets the hit through.", "Milyen gyorsan halkít. A lassú átengedi az ütést." },
    { "^release", "RELEASE", "ms", 5, 2000, "log", 100, "COMPRESSOR", "How fast it lets go again.", "Milyen gyorsan enged vissza." },
    { "^knee", "KNEE", "dB", 0, 24, "lin", 0, "COMPRESSOR", "Soft start around the threshold.", "Lágy átmenet a küszöb körül." },
    { "^auto release", "AUTO RELEASE", "", 0, 1, "key", 0, "COMPRESSOR", "The release follows the material.", "A visszaengedés az anyaghoz igazodik." },
    { "^wet", "WET / MAKE-UP", "dB", -60, 24, "lin", 0, "COMPRESSOR", "Level of the compressed sound – the make-up gain.", "A kompresszált hang szintje – ez a make-up gain." },
    { "^dry", "DRY", "dB", -60, 12, "lin", -math.huge, "COMPRESSOR", "The untouched sound mixed in (parallel compression).", "A hozzákevert eredeti hang (párhuzamos kompresszió)." },
    { "^auto make", "AUTO MAKE-UP", "", 0, 1, "key", 0, "COMPRESSOR", "Makes up for the lost level by itself.", "Magától pótolja az elvett szintet." },
    { "^signin", "DETECTOR INPUT", "", 0, 1084, "choice", 0, "DETECTOR", "What the detector listens to: the sound itself, or channels 3/4 (sidechain).", "Mit figyel a detektor: magát a hangot, vagy a 3/4. csatornát (sidechain)." },
    { "^pre%-comp", "PRE-COMP", "ms", 0, 50, "lin", 0, "DETECTOR", "Look-ahead: sees the hit earlier, adds latency.", "Előretekintés: előbb látja az ütést, késleltetést ad." },
    { "^rms", "RMS SIZE", "ms", 0, 100, "lin", 5, "DETECTOR", "0 = reacts to peaks, more = to the average level.", "0 = a csúcsokra figyel, több = az átlagos szintre." },
    { "^hipass", "HIGH-PASS", "Hz", 0, 2000, "lin", 0, "DETECTOR", "The detector does not hear below this – the bass no longer pumps.", "A detektor ez alatt nem hall – a mély nem pumpál." },
    { "^lowpass", "LOW-PASS", "Hz", 200, 20000, "log", 20000, "DETECTOR", "The detector does not hear above this.", "A detektor e fölött nem hall." },
    { "preview", "LISTEN", "", 0, 1, "key", 0, "DETECTOR", "Hear what the detector hears.", "Azt hallod, amit a detektor." } },
  reagate = {
    { "^thresh", "THRESHOLD", "dB", -80, 0, "lin", -60, "GATE", "Below this level it closes.", "E szint alatt zár." },
    { "^hyst", "HYSTERESIS", "dB", -40, 0, "lin", 0, "GATE", "It closes this much lower than it opens – no chatter.", "Ennyivel lejjebb zár, mint ahol nyit – nem kattog." },
    { "^attack", "ATTACK", "ms", 0.1, 200, "log", 3, "GATE", "How fast it opens.", "Milyen gyorsan nyit." },
    { "^hold", "HOLD", "ms", 0, 1000, "lin", 0, "GATE", "Stays open at least this long.", "Legalább ennyi ideig nyitva marad." },
    { "^release", "RELEASE", "ms", 5, 2000, "log", 100, "GATE", "How slowly it closes.", "Milyen lassan zár." },
    { "^pre%-open", "PRE-OPEN", "ms", 0, 50, "lin", 0, "GATE", "Opens before the hit, adds latency.", "Az ütés előtt nyit, késleltetést ad." },
    { "^wet", "WET", "dB", -60, 12, "lin", 0, "OUTPUT", "Level of the gated sound.", "A kapuzott hang szintje." },
    { "^dry", "DRY / RANGE", "dB", -60, 0, "lin", -math.huge, "OUTPUT", "What stays when it is closed: -20 = only 20 dB quieter.", "Ami zárva is szól: -20 = csak 20 dB-lel halkabb." },
    { "^noise level", "NOISE", "dB", -120, 0, "lin", -math.huge, "OUTPUT", "Noise added while it is open.", "Nyitott állapotban hozzáadott zaj." },
    { "^invert wet", "INVERT WET", "", 0, 1, "key", 0, "OUTPUT", "Turns the polarity of the gated sound.", "Megfordítja a kapuzott hang polaritását." },
    { "^signin", "DETECTOR INPUT", "", 0, 1084, "choice", 0, "DETECTOR", "What the detector listens to: the sound itself, or channels 3/4 (sidechain).", "Mit figyel a detektor: magát a hangot, vagy a 3/4. csatornát (sidechain)." },
    { "^rms", "RMS SIZE", "ms", 0, 100, "lin", 0, "DETECTOR", "0 = reacts to peaks, more = to the average level.", "0 = a csúcsokra figyel, több = az átlagos szintre." },
    { "^hipass", "HIGH-PASS", "Hz", 0, 2000, "lin", 0, "DETECTOR", "The detector does not hear below this.", "A detektor ez alatt nem hall." },
    { "^lowpass", "LOW-PASS", "Hz", 200, 20000, "log", 20000, "DETECTOR", "The detector does not hear above this.", "A detektor e fölött nem hall." },
    { "^preview", "LISTEN", "", 0, 1, "key", 0, "DETECTOR", "Hear what the detector hears.", "Azt hallod, amit a detektor." },
    { "^send midi", "SEND MIDI", "", 0, 1, "key", 0, "MIDI", "Sends a note every time it opens.", "Minden nyitáskor küld egy hangot." },
    { "^midi note", "NOTE", "", 0, 127, "lin", 69, "MIDI", "The note it sends.", "A küldött hang." },
    { "^midi chan", "CHANNEL", "", 1, 16, "lin", 1, "MIDI", "Its MIDI channel.", "A MIDI-csatornája." } },
  reaxcomp = {
    { "top freq", "UP TO", "Hz", 20, 20000, "log", nil, "band", "Upper edge of the band (the last one goes to the top).", "A sáv felső széle (az utolsó a tetejéig tart)." },
    { "^thresh", "THRESHOLD", "dB", -60, 0, "lin", 0, "band", "Above this level the band is turned down.", "E fölött halkítja a sávot." },
    { "^ratio", "RATIO", ": 1", 1, 20, "log", 2, "band", "How strongly.", "Milyen erősen." },
    { "^knee", "KNEE", "dB", 0, 24, "lin", 0, "band", "Soft start around the threshold.", "Lágy átmenet a küszöb körül." },
    { "^attack", "ATTACK", "ms", 0.1, 200, "log", 15, "band", "How fast it turns down.", "Milyen gyorsan halkít." },
    { "^release", "RELEASE", "ms", 5, 2000, "log", 150, "band", "How fast it lets go again.", "Milyen gyorsan enged vissza." },
    { "^rms", "RMS", "ms", 0, 100, "lin", 5, "band", "0 = peaks, more = the average level.", "0 = csúcsok, több = átlagos szint." },
    { "^gain", "GAIN", "dB", -24, 24, "lin", 0, "band", "Level of the band after the compressor.", "A sáv szintje a kompresszor után." },
    { "^active", "ON", "", 0, 1, "key", 1, "band", "The band's compressor on / off.", "A sáv kompresszora be / ki." },
    { "^make", "MAKE-UP", "", 0, 1, "key", 0, "band", "Makes up for the lost level by itself.", "Magától pótolja az elvett szintet." },
    { "^auto rel", "AUTO REL", "", 0, 1, "key", 0, "band", "The release follows the material.", "A visszaengedés az anyaghoz igazodik." },
    { "^feedback", "FEEDBACK", "", 0, 1, "key", 0, "band", "The detector listens to the output – softer, older way.", "A detektor a kimenetet figyeli – lágyabb, régebbi mód." } },
  realimit = {
    { "^thresh", "THRESHOLD", "dB", -24, 0, "lin", 0, "LIMITER", "Lower = louder: the sound is raised by this much.", "Lejjebb = hangosabb: ennyivel emeli a hangot." },
    { "^ceil", "CEILING", "dB", -12, 0, "lin", -1, "LIMITER", "No peak goes above this.", "Egy csúcs sem megy e fölé." },
    { "brickwall", "CEILING", "dB", -12, 0, "lin", -1, "LIMITER", "No peak goes above this.", "Egy csúcs sem megy e fölé." },
    { "^release", "RELEASE", "ms", 1, 1000, "log", 15, "LIMITER", "Short = louder and rougher, long = calmer.", "Rövid = hangosabb és érdesebb, hosszú = nyugodtabb." } },
  reaverbate = {
    { "^room", "ROOM SIZE", "", 0, 100, "lin", 50, "ROOM", "Bigger = longer reverb.", "Nagyobb = hosszabb zengés." },
    { "^damp", "DAMPENING", "", 0, 100, "lin", 50, "ROOM", "How fast the highs die away.", "Milyen gyorsan halnak el a magasak." },
    { "width", "WIDTH", "", -1, 1, "lin", 1, "ROOM", "1 = wide, 0 = mono, below 0 = sides swapped.", "1 = széles, 0 = mono, 0 alatt = felcserélt oldalak." },
    { "delay", "PRE-DELAY", "ms", 0, 250, "lin", 0, "ROOM", "Time before the reverb starts – keeps the voice in front.", "A zengés kezdete előtti idő – elöl tartja az éneket." },
    { "^hipass", "HIGH-PASS", "Hz", 0, 2000, "lin", 0, "TONE", "No reverb below this.", "Ez alatt nincs zengés." },
    { "^lowpass", "LOW-PASS", "Hz", 200, 20000, "log", 20000, "TONE", "No reverb above this.", "E fölött nincs zengés." },
    { "^wet", "WET", "dB", -60, 12, "lin", 0, "OUTPUT", "Level of the reverb.", "A zengés szintje." },
    { "^dry", "DRY", "dB", -60, 12, "lin", -math.huge, "OUTPUT", "The original sound (off on a bus).", "Az eredeti hang (buszon kikapcsolva)." } },
  readelay = {
    { "^wet", "WET", "dB", -60, 12, "lin", 0, "OUTPUT", "Level of the repeats.", "Az ismétlések szintje." },
    { "^dry", "DRY", "dB", -60, 12, "lin", -math.huge, "OUTPUT", "The original sound (off on a bus).", "Az eredeti hang (buszon kikapcsolva)." },
    { "enabled", "ON", "", 0, 1, "key", 1, "band", "This tap on / off.", "Ez a leütés be / ki." },
    { "length.*time", "TIME", "ms", 0, 2000, "lin", 0, "band", "Time of a repeat; the musical length is added to it.", "Egy ismétlés ideje; a zenei hossz hozzáadódik." },
    { "length.*mus", "MUSICAL", "", 0, 16, "lin", 4, "band", "Length in the song's tempo (REAPER counts eighth notes).", "Hossz a dal tempójában (a REAPER nyolcadokban számol)." },
    { "feedback", "FEEDBACK", "dB", -60, 0, "lin", -math.huge, "band", "How much of a repeat is repeated again.", "Mennyi ismétlődik újra egy ismétlésből." },
    { "hipass", "HIGH-PASS", "Hz", 0, 2000, "lin", 0, "band", "The repeats lose their lows.", "Az ismétlések mélyei fogynak." },
    { "lowpass", "LOW-PASS", "Hz", 200, 20000, "log", 20000, "band", "The repeats lose their highs.", "Az ismétlések magasai fogynak." },
    { "width", "WIDTH", "", -1, 1, "lin", 1, "band", "1 = wide, 0 = mono.", "1 = széles, 0 = mono." },
    { "volume", "LEVEL", "dB", -60, 12, "lin", 0, "band", "Level of this tap.", "Ennek a leütésnek a szintje." },
    { "pan", "PAN", "", -1, 1, "lin", 0, "band", "Left – right.", "Bal – jobb." } },
  reaeq = {
    FR,
    { "^gain", "GAIN", "dB", -18, 18, "lin", 0, "band", "How much the band is raised or lowered.", "Mennyit emel vagy vág a sáv." },
    { "^bw", "WIDTH", "oct", 0.05, 4, "log", 2, "band", "Width in octaves; small = narrow.", "Szélesség oktávban; kicsi = keskeny." },
    { "^global gain", "OUTPUT", "dB", -24, 12, "lin", 0, "OUTPUT", "Level after the EQ.", "Szint az EQ után." } },
}
-- the bubble's third line: usual values, { English, Hungarian }; "kind:LABEL", for the master and the de-esser with the place in front
RU.STARTS = {
  ["reacomp:THRESHOLD"] = { "Usual: 3 – 6 dB of gain reduction (GR) on the peaks.", "Szokásos: a csúcsokon 3 – 6 dB szintcsökkentés (GR)." },
  ["reacomp:RATIO"] = { "Usual: vocals 3 – 6, bass 4, drum bus 2 – 4, above 8 it works like a limiter.", "Szokásos: ének 3 – 6, basszus 4, dob busz 2 – 4, 8 fölött már limiterként fog." },
  ["reacomp:ATTACK"] = { "Usual: kick and snare 10 – 30 ms, bass 5 – 15 ms, vocals 3 – 10 ms.", "Szokásos: lábdob és pergő 10 – 30 ms, basszus 5 – 15 ms, ének 3 – 10 ms." },
  ["reacomp:RELEASE"] = { "Short (50 – 150 ms) is punchy and can pump, long (over 300 ms) is even.", "A rövid (50 – 150 ms) ütős és pumpálhat, a hosszú (300 ms fölött) egyenletes." },
  ["reacomp:WET / MAKE-UP"] = { "Set it as loud as with the module off, so you judge the sound and not the loudness.", "Állítsd olyan hangosra, mint kikapcsolva, hogy a hangot ítéld meg, ne a hangerőt." },
  ["reacomp:HIGH-PASS"] = { "Usual on a bus: 80 – 150 Hz.", "Buszon szokásos: 80 – 150 Hz." },
  ["reagate:THRESHOLD"] = { "Set it just above the bleed or noise, so the instrument opens it every time.", "Épp az áthallás vagy a zaj fölé állítsd, hogy a hangszer mindig kinyissa." },
  ["reagate:HYSTERESIS"] = { "Usual: -3 … -6 dB.", "Szokásos: -3 … -6 dB." },
  ["reagate:ATTACK"] = { "Drums: as short as possible. Bass and vocals: 1 – 5 ms, no clicks.", "Dob: minél rövidebb. Basszus és ének: 1 – 5 ms, így nem kattan." },
  ["reagate:HOLD"] = { "Usual: toms 50 – 150 ms, snare 20 – 60 ms, kick 20 – 50 ms.", "Szokásos: tamok 50 – 150 ms, pergő 20 – 60 ms, lábdob 20 – 50 ms." },
  ["reagate:RELEASE"] = { "Usual: toms 150 – 400 ms, snare 80 – 150 ms, kick 50 – 120 ms, guitar amp 100 – 300 ms.", "Szokásos: tamok 150 – 400 ms, pergő 80 – 150 ms, lábdob 50 – 120 ms, gitárerősítő 100 – 300 ms." },
  ["reagate:DRY / RANGE"] = { "-10 … -15 dB sounds natural, OFF is complete silence.", "A -10 … -15 dB természetes, az OFF teljes csend." },
  ["reaxcomp:THRESHOLD"] = { "On a bus or the master 1 – 3 dB of reduction is plenty.", "Buszon vagy a masteren 1 – 3 dB csökkentés bőven elég." },
  ["reaxcomp:RATIO"] = { "On a bus or the master: 1.5 – 3.", "Buszon vagy a masteren: 1,5 – 3." },
  ["reaxcomp:ATTACK"] = { "Lows slower (20 – 50 ms), highs faster (3 – 10 ms).", "A mélyek lassabban (20 – 50 ms), a magasak gyorsabban (3 – 10 ms)." },
  ["reaxcomp:RELEASE"] = { "Lows longer (150 – 300 ms), highs shorter (50 – 100 ms).", "A mélyek hosszabban (150 – 300 ms), a magasak rövidebben (50 – 100 ms)." },
  ["DS:UP TO"] = { "The de-esser works above this: male vocals 5 – 7 kHz, female vocals 6 – 9 kHz.", "A de-esser e fölött dolgozik: férfiének 5 – 7 kHz, női ének 6 – 9 kHz." },
  ["DS:THRESHOLD"] = { "Only until the \"s\" stops poking out; too much makes a lisp.", "Csak addig, amíg az „sz” nem szúr ki; a túl soktól selypít." },
  ["DS:RATIO"] = false, ["DS:ATTACK"] = false, ["DS:RELEASE"] = false,
  ["realimit:THRESHOLD"] = { "Up to about 3 dB of GR stays clean.", "Kb. 3 dB GR-ig tiszta marad." },
  ["realimit:CEILING"] = { "-1 dB is the usual value for streaming.", "Streaminghez a -1 dB a szokásos." },
  ["reaverbate:PRE-DELAY"] = { "Usual on vocals: 20 – 60 ms.", "Éneken szokásos: 20 – 60 ms." },
  ["reaverbate:HIGH-PASS"] = { "Usual: 200 – 400 Hz, the lows stay clean.", "Szokásos: 200 – 400 Hz, így tiszta marad a mély." },
  ["reaverbate:LOW-PASS"] = { "6 – 9 kHz puts the reverb behind the mix.", "A 6 – 9 kHz a keverés mögé teszi a zengést." },
  ["reaverbate:WET"] = { "On a bus leave it at 0 dB and use the sends.", "Buszon hagyd 0 dB-en, és a sendekkel állítsd." },
  ["readelay:WET"] = { "On a bus leave it at 0 dB and use the sends.", "Buszon hagyd 0 dB-en, és a sendekkel állítsd." },
  ["readelay:MUSICAL"] = { "2 = a quarter note, 1 = an eighth, 1.5 = a dotted eighth.", "2 = negyed, 1 = nyolcad, 1,5 = pontozott nyolcad." },
  ["readelay:HIGH-PASS"] = { "300 – 500 Hz keeps the low end clean.", "A 300 – 500 Hz tisztán tartja a mélyeket." },
  ["readelay:LOW-PASS"] = { "2.5 – 5 kHz sounds darker and stays out of the way.", "A 2,5 – 5 kHz sötétebb, és nincs útban." },
  ["reaeq:WIDTH"] = { "Cut narrow (0.3 – 1), boost wide (1 – 2).", "Vágni keskenyen (0,3 – 1), emelni szélesen (1 – 2)." },
}
function RU.start(kind, label, slot)
  if slot and slot ~= "" and (slot == L.DS or slot:find("De%-esser")) then local s = RU.STARTS["DS:" .. label]; if s ~= nil then return s or nil end end
  return RU.STARTS[kind .. ":" .. label] or nil
end
-- what lives around a frequency: English, Hungarian
RU.REGIONS = {
  { 40, "deepest lows, felt more than heard", "a legmélyebb tartomány, inkább érezni, mint hallani" },
  { 100, "weight of kick and bass", "a lábdob és a basszus súlya" },
  { 250, "warmth and body, too much is muddy", "melegség és test, a sok belőle maszatos" },
  { 500, "mud and boxiness, often a cut", "maszatosság és dobozhang, gyakran vágni kell" },
  { 1000, "honk of vocals and guitars", "az ének és a gitár orrhangja" },
  { 2000, "attack of bass and guitar", "a basszus és a gitár megszólalása" },
  { 5000, "presence and clarity, too much is harsh", "jelenlét és érthetőség, a sok belőle éles" },
  { 9000, "\"s\" sounds and cymbals", "„sz” hangok és cintányérok" },
  { 1e9, "air", "levegősség" },
}
function RU.region(f) for _, r in ipairs(RU.REGIONS) do if f < r[1] then return r[2], r[3] end end end
RU.GROUPS = { "COMPRESSOR", "GATE", "LIMITER", "ROOM", "TONE", "OUTPUT", "DETECTOR", "MIDI", "band", "HOST", "MORE" }
RU.GROUPS_BANDS = { "band", "OUTPUT", "HOST", "MORE" }                          -- ReaEQ, ReaXcomp, ReaDelay: the bands first
local HOST = {
  wet = { "", "PLUG-IN MIX", "%", 0, 100, "lin", 100, "HOST", "REAPER's own mix knob: 100 = only the plug-in.", "A REAPER saját keverője: 100 = csak a plugin." },
  delta = { "", "DELTA", "", 0, 1, "key", 0, "HOST", "Hear only what the plug-in changes.", "Csak azt hallod, amit a plugin változtat." },
}
-- the rest of REAPER's own list, with short names (the help line gives the full one)
local SHORT = { ["legacy attack/knee options"] = "LEGACY ATK", ["deprecated broken anti-alias"] = "OLD ALIAS",
  ["multichannel mode"] = "MULTICH.", ["metering index"] = "METER CH.", ["resolution"] = "RESOLUTION" }
-- the detector's inputs: REAPER's own numbers and the names of ReaComp's list
RU.DET = { { 0, "Main Inputs" }, { 2, "Auxiliary Inputs" }, { 1024, "Main Input Channel L" }, { 1025, "Main Input Channel R" },
  { 1026, "Auxiliary Input Channel L" }, { 1027, "Auxiliary Input Channel R" }, { 999, "Feedback (pre-fader)" }, { 1000, "Output (Feedback, Deprecated)" } }
RU.DET_TOP = 1084
function RU.choice(it, hu)
  local n = math.floor((it.v or 0) + 0.5)
  for _, d in ipairs(RU.DET) do if d[1] == n then return d[2] end end
  return (hu and "Más bemenet (" or "Other input (") .. n .. ")"
end
local HIDE = { "^resvd", "^reserved" }           -- does nothing in REAPER

local function parse(s) return L.parse(s) end
-- the name without its band: "1-Gain" → 1, "Gain";  "Gain-Low Shelf 2" → 2, "Gain";  "2: Feedback" → 2, "Feedback"
function RU.split(kind, nm, p)
  if kind == "reaeq" then                          -- three parameters per band; REAPER leaves the number out at times ("Freq-Low Shelf"): the place counts
    local a = nm:match("^(%a+)%-"); if a then return (p or 0) // 3 + 1, a end
  elseif kind == "reaxcomp" or kind == "readelay" then
    local n, r = nm:match("^(%d+)%s*[%-:%.%s]%s*(.+)$"); if n then return tonumber(n), r end
  end
  return nil, nm
end
local function host_index(tr, fx, n)              -- REAPER's own three: Bypass, Wet, Delta (always the last ones)
  local h = {}
  for k, id in pairs({ bypass = ":bypass", wet = ":wet", delta = ":delta" }) do
    local p = reaper.TrackFX_GetParamFromIdent and reaper.TrackFX_GetParamFromIdent(tr, fx, id)
    if p and p >= 0 then h[k] = p end
  end
  if not h.bypass then
    local want = { "Bypass", "Wet", "Delta" }
    for k = 1, 3 do local _, nm = reaper.TrackFX_GetParamName(tr, fx, n - 4 + k, ""); if nm ~= want[k] then return {} end end
    h = { bypass = n - 3, wet = n - 2, delta = n - 1 }
  end
  return h
end

-- the model: { kind, list = { item … }, groups = { name → items }, bands = { { n, items } … } }
function RU.model(tr, fx)
  local kind = RU.kind(tr, fx)
  if not kind then return nil end
  local n = reaper.TrackFX_GetNumParams(tr, fx)
  local h = host_index(tr, fx, n)
  local m = { kind = kind, n = n, list = {}, groups = {}, bands = {}, by = {} }
  local eqb = 0
  for p = 0, n - 1 do
    local _, nm = reaper.TrackFX_GetParamName(tr, fx, p, "")
    local band, base = RU.split(kind, nm or "", p)
    local low, spec = base:lower(), nil
    local hidden = p == h.bypass
    for _, x in ipairs(HIDE) do if low:find(x) then hidden = true end end
    if p == h.wet then spec = HOST.wet elseif p == h.delta then spec = HOST.delta
    elseif not hidden then
      for i, s in ipairs(RU.SPEC[kind]) do
        if low:find(s[1]) and (s[8] == "band") == (band ~= nil) then spec = s; spec.i = i break end
      end
    end
    if not hidden then
      local it = { p = p, name = nm, band = band, known = spec ~= nil }
      if spec then
        it.label, it.unit, it.lo, it.hi, it.scale, it.def, it.group, it.en, it.hu, it.ord = spec[2], spec[3], spec[4], spec[5], spec[6], spec[7], spec[8], spec[9], spec[10], spec.i or 0
      else
        it.label, it.unit, it.group, it.ord = SHORT[low] or base:upper(), "", band and "band" or "MORE", 100 + p
        local _, st, _, _, tog = reaper.TrackFX_GetParameterStepSizes(tr, fx, p)
        if tog == true then it.scale = "key" end
      end
      m.list[#m.list + 1] = it
      if it.group == "band" and band then
        local b = m.by[band]
        if not b then b = { n = band, items = {}, idx = eqb }; eqb = eqb + 1; m.by[band] = b; m.bands[#m.bands + 1] = b end
        b.items[#b.items + 1] = it; b[it.label] = it
      else
        local g = m.groups[it.group]; if not g then g = {}; m.groups[it.group] = g end
        g[#g + 1] = it; g[it.label] = it
      end
    end
  end
  local function ord(a, b) return a.ord < b.ord or (a.ord == b.ord and a.p < b.p) end
  for _, g in pairs(m.groups) do table.sort(g, ord) end
  table.sort(m.bands, function(a, b) return a.n < b.n end)
  for _, b in ipairs(m.bands) do table.sort(b.items, ord) end
  return m
end
function RU.find(m, group, label, band)
  local g = band and m.bands[band] or m.groups[group]
  return g and g[label] or nil
end

-- what an item shows now; formatted again only when the raw value changed. true = something is new
function RU.read(tr, fx, it)
  local raw = reaper.TrackFX_GetParam(tr, fx, it.p)
  if it.raw == raw then return false end
  it.raw = raw
  it.norm = reaper.TrackFX_GetParamNormalized(tr, fx, it.p)
  local _, s = reaper.TrackFX_GetFormattedParamValue(tr, fx, it.p, "")
  s = (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
  it.text, it.v = s, parse(s)
  if it.scale == "key" then
    local l = s:lower()
    it.on = it.norm > 0.5
    if l == "on" or l == "enabled" then it.on = true elseif l == "off" or l == "disabled" then it.on = false end
  end
  return true
end
-- the knob's place 0 … 1 for a value, and back
function RU.pos(it, v)
  v = v or it.v
  if not it.lo or not v then return math.max(0, math.min(1, it.norm or 0)) end
  if v == -math.huge then return 0 elseif v == math.huge then return 1 end
  if it.scale == "log" then
    v = math.max(v, it.lo)
    return math.max(0, math.min(1, math.log(v / it.lo) / math.log(it.hi / it.lo)))
  end
  return math.max(0, math.min(1, (v - it.lo) / (it.hi - it.lo)))
end
function RU.value(it, t)
  t = math.max(0, math.min(1, t))
  if it.scale == "log" then return it.lo * (it.hi / it.lo) ^ t end
  if t <= 0 and it.unit == "dB" and it.def == -math.huge then return -math.huge end       -- a level that can be off: fully left = off
  return it.lo + (it.hi - it.lo) * t
end
function RU.show(it)
  local s = it.text or ""
  if it.v == -math.huge then return "OFF" end
  if it.unit == "Hz" and it.v and it.v >= 1000 then return (string.format(it.v >= 10000 and "%.1f" or "%.2f", it.v / 1000):gsub("(%.%d-)0+$", "%1"):gsub("%.$", "")) .. " kHz" end
  if it.unit == "" or it.unit == nil then return s end
  if s:lower():find(it.unit:lower(), 1, true) then return s end
  return s .. " " .. it.unit
end
function RU.set(tr, fx, it, v)                    -- in the unit the plug-in shows
  if v == -math.huge then reaper.TrackFX_SetParamNormalized(tr, fx, it.p, 0)
  elseif it.lo then L.set_value(tr, fx, it.p, v)
  else reaper.TrackFX_SetParamNormalized(tr, fx, it.p, math.max(0, math.min(1, v))) end
  it.raw = nil
end
function RU.set_choice(tr, fx, it, n) reaper.TrackFX_SetParamNormalized(tr, fx, it.p, n / RU.DET_TOP); it.raw = nil end
function RU.set_pos(tr, fx, it, t) RU.set(tr, fx, it, it.lo and RU.value(it, t) or t) end
function RU.toggle(tr, fx, it) reaper.TrackFX_SetParamNormalized(tr, fx, it.p, it.on and 0 or 1); it.raw = nil end

-- ---------------------------------------------------------------- ReaEQ: types and the curve (RBJ Audio EQ Cookbook)
RU.TYPES = { [0] = "HIGH-PASS", "LOW SHELF", "BELL", "NOTCH", "HIGH SHELF", "LOW-PASS" }
function RU.eq_type(tr, fx, b)                    -- b = { FREQ = item, … }
  local ok, t = reaper.TrackFX_GetEQParam(tr, fx, b.FREQ.p)
  return ok and t or 2
end
function RU.eq_coef(ty, f, g, bw, sr)
  f = math.max(5, math.min(f, sr * 0.49)); bw = math.max(0.02, bw)
  local w = 2 * math.pi * f / sr
  local s, c = math.sin(w), math.cos(w)
  local A = 10 ^ (g / 40)
  -- measured on ReaEQ in REAPER 7.86 (tools/sim/reaper/eq_measure.lua): the cookbook's bandwidth formula with its w / sin w for every type but the
  -- shelves; there the width is a slope, S = 1 / width², never steeper than 1.2. Agrees within 0.01 dB
  local al
  if ty == 1 or ty == 4 then al = s / 2 * math.sqrt((A + 1 / A) * (math.max(1 / 1.2, bw * bw) - 1) + 2)
  else local x = math.log(2) / 2 * bw * w / s; al = s * (math.exp(x) - math.exp(-x)) / 2 end
  if ty == 0 then return { (1 + c) / 2, -(1 + c), (1 + c) / 2, 1 + al, -2 * c, 1 - al }
  elseif ty == 5 then return { (1 - c) / 2, 1 - c, (1 - c) / 2, 1 + al, -2 * c, 1 - al }
  elseif ty == 3 then return { 1, -2 * c, 1, 1 + al, -2 * c, 1 - al }
  elseif ty == 1 or ty == 4 then
    local r, k = 2 * math.sqrt(A) * al, ty == 1 and 1 or -1
    return { A * ((A + 1) - k * (A - 1) * c + r), k * 2 * A * ((A - 1) - k * (A + 1) * c), A * ((A + 1) - k * (A - 1) * c - r),
             (A + 1) + k * (A - 1) * c + r, -k * 2 * ((A - 1) + k * (A + 1) * c), (A + 1) + k * (A - 1) * c - r }
  end
  return { 1 + al * A, -2 * c, 1 - al * A, 1 + al / A, -2 * c, 1 - al / A }
end
function RU.eq_mag(k, f, sr)
  local w = 2 * math.pi * f / sr
  local c1, s1, c2, s2 = math.cos(w), math.sin(w), math.cos(2 * w), math.sin(2 * w)
  local function e(a, b, c) local r, i = a + b * c1 + c * c2, b * s1 + c * s2; return r * r + i * i end
  return 10 * math.log(math.max(1e-12, e(k[1], k[2], k[3])) / math.max(1e-12, e(k[4], k[5], k[6])), 10)
end
function RU.eq_phase(k, f, sr)                    -- radians, -pi … pi
  local w = 2 * math.pi * f / sr
  local c1, s1, c2, s2 = math.cos(w), math.sin(w), math.cos(2 * w), math.sin(2 * w)
  local function a(x, y, z) return math.atan(-(y * s1 + z * s2), x + y * c1 + z * c2) end
  local p = a(k[1], k[2], k[3]) - a(k[4], k[5], k[6])
  while p > math.pi do p = p - 2 * math.pi end
  while p < -math.pi do p = p + 2 * math.pi end
  return p
end

-- ---------------------------------------------------------------- ReaEQ: a new band / a band less. REAPER has no function for it, so the plug-in's
-- own state is read (vst_chunk), one band's record is copied or cut out and the state is given back. Nothing about the state is taken for
-- granted: the records are found by the frequencies the plug-in shows, and the result is checked – if anything differs, the old state returns
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DEC
local function b64d(s)
  if not DEC then DEC = {}; for i = 1, 64 do DEC[B64:byte(i)] = i - 1 end end
  s = s:gsub("[^%w%+/]", "")
  local o = {}
  for i = 1, #s, 4 do
    local a, b, c, d = s:byte(i, i + 3)
    if not b then break end
    local n = DEC[a] << 18 | DEC[b] << 12 | (c and DEC[c] or 0) << 6 | (d and DEC[d] or 0)
    o[#o + 1] = string.char(n >> 16 & 255) .. (c and string.char(n >> 8 & 255) or "") .. (d and string.char(n & 255) or "")
  end
  return table.concat(o)
end
local function b64e(s)
  local o = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a << 16 | (b or 0) << 8 | (c or 0)
    local function ch(k) local q = (n >> k & 63) + 1; return B64:sub(q, q) end
    o[#o + 1] = ch(18) .. ch(12) .. (b and ch(6) or "=") .. (c and ch(0) or "=")
  end
  return table.concat(o)
end
RU.b64d, RU.b64e = b64d, b64e
-- where the bands lie in the state: position of the count, of the first record, length of a record
function RU.eq_records(s, freqs)
  local n = #freqs
  if n < 2 then return nil end
  local function near(o, f) if o < 1 or o + 7 > #s then return false end local v = string.unpack("<d", s, o); return v == v and math.abs(v - f) <= 0.051 + f * 1e-6 end
  for o1 = 5, #s - 8 do
    if near(o1, freqs[1]) then
      for st = 24, 80 do
        local good = true
        for i = 2, n do if not near(o1 + (i - 1) * st, freqs[i]) then good = false break end end
        if good then
          for back = math.min(st, o1 - 1), 4, -1 do                  -- the count stands right before the first record
            if string.unpack("<i4", s, o1 - back) == n and o1 - back + 4 + n * st - 1 <= #s then return o1 - back, o1 - back + 4, st end
          end
        end
      end
    end
  end
end
local function eq_state(tr, fx, m)
  local ok, c = reaper.TrackFX_GetNamedConfigParm(tr, fx, "vst_chunk")
  if not ok or not c or c == "" then return nil end
  local fr = {}
  for i, b in ipairs(m.bands) do RU.read(tr, fx, b.FREQ); fr[i] = b.FREQ.v end
  local s = b64d(c)
  local cp, r0, st = RU.eq_records(s, fr)
  if not cp then return nil end
  return c, s, cp, r0, st, #fr
end
local function eq_put(tr, fx, old, s, n)          -- n = the number of bands it must have then
  reaper.TrackFX_SetNamedConfigParm(tr, fx, "vst_chunk", b64e(s))
  local m = RU.model(tr, fx)
  if m and #m.bands == n then return m end
  reaper.TrackFX_SetNamedConfigParm(tr, fx, "vst_chunk", old)
  return nil
end
-- true = done; false = this ReaEQ's state is not understood (its own window can do it)
function RU.eq_add(tr, fx, m, f, g)
  local old, s, cp, r0, st, n = eq_state(tr, fx, m)
  if not old then return false end
  local src = n
  for i, b in ipairs(m.bands) do if RU.eq_type(tr, fx, b) == 2 then src = i end end
  local rec = s:sub(r0 + (src - 1) * st, r0 + src * st - 1)
  local e = r0 + n * st
  local new = eq_put(tr, fx, old, s:sub(1, cp - 1) .. string.pack("<i4", n + 1) .. s:sub(cp + 4, e - 1) .. rec .. s:sub(e), n + 1)
  if not new then return false end
  local b = new.bands[n + 1]
  L.set_band_type(tr, fx, n, 2); L.band_on(tr, fx, n, true)
  RU.set(tr, fx, b.GAIN, g or 0); RU.set(tr, fx, b.FREQ, f or 1000); RU.set(tr, fx, b.WIDTH, 1)
  return true
end
function RU.eq_remove(tr, fx, m, i)               -- i = 1 …
  local old, s, cp, r0, st, n = eq_state(tr, fx, m)
  if not old or n < 3 then return false end
  local a = r0 + (i - 1) * st
  return eq_put(tr, fx, old, s:sub(1, cp - 1) .. string.pack("<i4", n - 1) .. s:sub(cp + 4, a - 1) .. s:sub(a + st), n - 1) ~= nil
end

-- in → out (dB) of the dynamics plug-ins
function RU.comp_out(x, thr, ratio, knee)
  local o, sl = x - thr, 1 / math.max(1, ratio) - 1
  if knee > 0 and 2 * math.abs(o) <= knee then return x + sl * (o + knee / 2) ^ 2 / (2 * knee) end
  return o > 0 and x + sl * o or x
end
function RU.limit_out(x, thr, ceil) return math.min(x, thr) + ceil - thr end

function RU.init(lib) L = lib; return RU end
return RU
