-- chord_lib.lua  –  Console CHORD: akkordfelismerés a MIDI-ből (lejátszófej / szerkesztőkurzor / MIDI-bemenet),
-- akkordsáv és export markerként / régióként.
-- Az akkordnév-táblázat és a felismerés módszere FeedTheCat (Ilias-Timon Poulakis) "Chordbox" scriptjéből
-- származik (MIT licenc, lásd THIRD_PARTY_NOTICES.txt); a Console-hoz átdolgozva.
local C = {}
local EXT = "Console"

local N = {}

-- Single notes
N['1'] = {expanded = ' note', compact = ' note'}
-- Dyads
N['1 2'] = {expanded = ' minor 2nd', compact = ' m2'}
N['1 3'] = {expanded = ' major 2nd', compact = ' M2'}
N['1 4'] = {expanded = ' minor 3rd', compact = ' m3'}
N['1 5'] = {expanded = ' major 3rd', compact = ' M3'}
N['1 6'] = {expanded = ' perfect 4th', compact = ' P4'}
N['1 7'] = {expanded = ' dim 5th', compact = ' d5'}
N['1 8'] = {expanded = '5', compact = '5'}
N['1 9'] = {expanded = ' minor 6th', compact = ' m6'}
N['1 10'] = {expanded = ' major 6th', compact = ' M6'}
N['1 11'] = {expanded = ' minor 7th', compact = ' m7'}
N['1 12'] = {expanded = ' major 7th', compact = ' M7'}
N['1 13'] = {expanded = ' octave', compact = ' P8'}
-- Compound intervals
N['1 14'] = {expanded = ' minor 9th', compact = ' m9'}
N['1 15'] = {expanded = ' major 9th', compact = ' M9'}
N['1 16'] = {expanded = ' minor 10th', compact = ' m10'}
N['1 17'] = {expanded = ' major 10th', compact = ' M10'}
N['1 18'] = {expanded = ' perfect 11th', compact = ' P11'}
N['1 19'] = {expanded = ' dim 12th', compact = ' d12'}
N['1 20'] = {expanded = ' perfect 12th', compact = ' P12'}
N['1 21'] = {expanded = ' minor 13th', compact = ' m13'}
N['1 22'] = {expanded = ' major 13th', compact = ' M13'}
N['1 23'] = {expanded = ' minor 14th', compact = ' m14'}
N['1 24'] = {expanded = ' major 14th', compact = ' M14'}

-- Major chords
N['1 5 8'] = {expanded = 'maj', compact = 'M'}
N['1 5 7'] = {expanded = '(b5)', compact = '(b5)'}
N['1 8 12'] = {expanded = 'maj7 omit3', compact = 'M7(no3)'}
N['1 5 12'] = {expanded = 'maj7 omit5', compact = 'M7(no5)'}
N['1 5 8 12'] = {expanded = 'maj7', compact = 'M7'}
N['1 3 5 12'] = {expanded = 'maj9 omit5', compact = 'M9(no5)'}
N['1 3 5 8 12'] = {expanded = 'maj9', compact = 'M9'}
N['1 3 5 6 12'] = {expanded = 'maj11 omit5', compact = 'M11(no5)'}
N['1 5 6 8 12'] = {expanded = 'maj11 omit9', compact = 'M11(no9)'}
N['1 3 5 6 8 12'] = {expanded = 'maj11', compact = 'M11'}
N['1 3 5 6 10 12'] = {expanded = 'maj13 omit5', compact = 'M13(no5)'}
N['1 5 6 8 10 12'] = {expanded = 'maj13 omit9', compact = 'M13(no9)'}
N['1 3 5 6 8 10 12'] = {expanded = 'maj13', compact = 'M13'}
N['1 8 10'] = {expanded = '6 omit3', compact = '6(no3)'}
N['1 5 8 10'] = {expanded = '6', compact = '6'}
N['1 3 5 10'] = {expanded = '6/9 omit5', compact = '6/9(no5)'}
N['1 3 5 8 10'] = {expanded = '6/9', compact = '6/9'}
N['1 5 7 12'] = {expanded = 'maj7b5', compact = 'M7b5'}
N['1 5 7 8 12'] = {expanded = 'maj7#11', compact = 'M7#11'}
N['1 3 5 7 12'] = {expanded = 'maj9b5', compact = 'M9b5'}
N['1 3 5 7 8 12'] = {expanded = 'maj9#11', compact = 'M9#11'}

-- Dominant/Seventh
N['1 8 11'] = {expanded = '7 omit3', compact = '7(no3)'}
N['1 5 11'] = {expanded = '7 omit5', compact = '7(no5)'}
N['1 5 8 11'] = {expanded = '7', compact = '7'}
N['1 3 8 11'] = {expanded = '9 omit3', compact = '9(no3)'}
N['1 3 5 11'] = {expanded = '9 omit5', compact = '9(no5)'}
N['1 3 5 8 11'] = {expanded = '9', compact = '9'}
N['1 3 5 10 11'] = {expanded = '13 omit5', compact = '13(no5)'}
N['1 5 8 10 11'] = {expanded = '13 omit9', compact = '13(no9)'}
N['1 3 5 8 10 11'] = {expanded = '13', compact = '13'}
N['1 5 7 11'] = {expanded = '7b5', compact = '7b5'}
N['1 5 7 8 11'] = {expanded = '7#11', compact = '7#11'}
N['1 3 5 7 11'] = {expanded = '9b5', compact = '9b5'}
N['1 3 5 7 8 11'] = {expanded = '9#11', compact = '9#11'}

-- Altered
N['1 2 5 11'] = {expanded = '7b9 omit5', compact = '7b9(no5)'}
N['1 2 5 8 11'] = {expanded = '7b9', compact = '7b9'}
N['1 2 5 7 8 11'] = {expanded = '7b9#11', compact = '7b9#11'}
N['1 4 5 11'] = {expanded = '7#9 omit5', compact = '7#9(no5)'}
N['1 4 5 8 11'] = {expanded = '7#9', compact = '7#9'}
N['1 4 5 9 11'] = {expanded = '7#5#9', compact = '7#5#9'}
N['1 4 5 7 8 11'] = {expanded = '7#9#11', compact = '7#9#11'}
N['1 2 5 8 10 11'] = {expanded = '13b9', compact = '13b9'}
N['1 3 5 7 8 10 11'] = {expanded = '13#11', compact = '13#11'}
N['1 4 5 8 10 11'] = {expanded = '13#9', compact = '13#9'}
N['1 3 5 9 11'] = {expanded = '9#5', compact = '9#5'}

-- Suspended
N['1 6 8'] = {expanded = 'sus4', compact = 'sus4'}
N['1 3 8'] = {expanded = 'sus2', compact = 'sus2'}
N['1 6 11'] = {expanded = '7sus4 omit5', compact = '7sus4(no5)'}
N['1 6 8 11'] = {expanded = '7sus4', compact = '7sus4'}
N['1 3 6 11'] = {expanded = '11 omit5', compact = '11(no5)'}
N['1 3 6 8 11'] = {expanded = '11', compact = '11'}

-- Minor
N['1 4 8'] = {expanded = 'm', compact = 'm'}
N['1 4 11'] = {expanded = 'm7 omit5', compact = 'm7(no5)'}
N['1 4 8 11'] = {expanded = 'm7', compact = 'm7'}
N['1 4 12'] = {expanded = 'm(maj7) omit5', compact = 'mM7(no5)'}
N['1 4 8 12'] = {expanded = 'm(maj7)', compact = 'mM7'}
N['1 3 4 12'] = {expanded = 'm(maj9) omit5', compact = 'mM9(no5)'}
N['1 3 4 8 12'] = {expanded = 'm(maj9)', compact = 'mM9'}
N['1 3 4 11'] = {expanded = 'm9 omit5', compact = 'm9(no5)'}
N['1 3 4 8 11'] = {expanded = 'm9', compact = 'm9'}
N['1 3 4 6 11'] = {expanded = 'm11 omit5', compact = 'm11(no5)'}
N['1 4 6 8 11'] = {expanded = 'm11 omit9', compact = 'm11(no9)'}
N['1 3 4 6 8 11'] = {expanded = 'm11', compact = 'm11'}
N['1 3 4 6 10 11'] = {expanded = 'm13 omit5', compact = 'm13(no5)'}
N['1 4 6 8 10 11'] = {expanded = 'm13 omit9', compact = 'm13(no9)'}
N['1 3 4 6 8 10 11'] = {expanded = 'm13', compact = 'm13'}
N['1 4 8 10'] = {expanded = 'm6', compact = 'm6'}
N['1 3 4 10'] = {expanded = 'm6/9 omit5', compact = 'm6/9(no5)'}
N['1 3 4 8 10'] = {expanded = 'm6/9', compact = 'm6/9'}

-- Diminished
N['1 4 7'] = {expanded = 'dim', compact = 'dim'}
N['1 4 7 10'] = {expanded = 'dim7', compact = 'dim7'}
N['1 4 7 11'] = {expanded = 'm7b5', compact = 'm7b5'}
N['1 4 7 12'] = {expanded = 'dim(maj7)', compact = 'dimM7'}
N['1 2 4 8 11'] = {expanded = 'm7b9', compact = 'm7b9'}
N['1 2 4 7 11'] = {expanded = 'm7b5b9', compact = 'm7b5b9'}
N['1 2 4 11'] = {expanded = 'm7b9 omit5', compact = 'm7b9(no5)'}
N['1 3 4 7 11'] = {expanded = 'm9b5', compact = 'm9b5'}
N['1 3 4 6 7 11'] = {expanded = 'm11b5', compact = 'm11b5'}
N['1 3 5 7 10 11'] = {expanded = '13b5', compact = '13b5'}

-- Augmented
N['1 5 9'] = {expanded = 'aug', compact = 'aug'}
N['1 5 9 11'] = {expanded = '7#5', compact = '7#5'}
N['1 5 9 12'] = {expanded = 'maj7#5', compact = 'M7#5'}

-- Additions
N['1 3 4'] = {expanded = 'm add9 omit5', compact = 'm add9(no5)'}
N['1 3 4 8'] = {expanded = 'm add9', compact = 'm add9'}
N['1 3 5'] = {expanded = 'maj add9 omit5', compact = 'M add9(no5)'}
N['1 3 5 8'] = {expanded = 'maj add9', compact = 'M add9'}
N['1 4 6 8'] = {expanded = 'm add11', compact = 'm add11'}
N['1 5 6 8'] = {expanded = 'maj add11', compact = 'M add11'}
N['1 5 10 11'] = {expanded = '7 add13 omit5', compact = '7 add13(no5)'}


local SHARP = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
local FLAT  = { "C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B" }

-- beállítások (ExtState "Console" chord_*)
local function opt(k, d) local v = reaper.GetExtState(EXT, "chord_" .. k); if v == "" then return d end return v == "1" end
function C.set_opt(k, on) reaper.SetExtState(EXT, "chord_" .. k, on and "1" or "0", true); C.cache_key = nil end
function C.src() local v = reaper.GetExtState(EXT, "chord_src"); return v ~= "" and v or "auto" end
function C.set_src(v) reaper.SetExtState(EXT, "chord_src", v, true); C.cache_key = nil end

local function names()
  local key = opt("compact", true) and "compact" or "expanded"
  local single = opt("single", true)
  local out, map = {}, {}
  for k, v in pairs(N) do
    if k ~= "1" or single then out[k] = v[key]; map[v[key]] = true end
  end
  return out, map
end

-- előjegyzés: "auto" = a hangnem szerint (keresztes / bés hangnem), "sharp", "flat"
function C.acc_mode()
  local v = reaper.GetExtState(EXT, "chord_acc")
  if v ~= "" then return v end
  return reaper.GetExtState(EXT, "chord_sharps") == "1" and "sharp" or "auto"
end
function C.set_acc(v) reaper.SetExtState(EXT, "chord_acc", v, true); C.cache_key = nil end
C.key = { pc = 0, minor = false }
local SHARP_MAJ = { [0] = true, [7] = true, [2] = true, [9] = true, [4] = true, [11] = true, [6] = true }
local function use_sharps()
  local m = C.acc_mode()
  if m == "sharp" then return true elseif m == "flat" then return false end
  local maj = C.key.minor and (C.key.pc + 3) % 12 or C.key.pc
  return SHARP_MAJ[maj] == true
end
local function pname(p) return (use_sharps() and SHARP or FLAT)[p % 12 + 1] end
C.pname = pname

-- hangnem-felismerés (Krumhansl–Schmuckler), a hangok hossza szerint súlyozva
local PMAJ = { 6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88 }
local PMIN = { 6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17 }
local function corr(h, prof, t)
  local mh, mp = 0, 0
  for i = 1, 12 do mh = mh + h[i]; mp = mp + prof[i] end
  mh, mp = mh / 12, mp / 12
  local num, dh, dp = 0, 0, 0
  for i = 0, 11 do
    local a, b = h[(i + t) % 12 + 1] - mh, prof[i + 1] - mp
    num, dh, dp = num + a * b, dh + a * a, dp + b * b
  end
  if dh == 0 then return -2 end
  return num / math.sqrt(dh * dp)
end
function C.detect_key(notes)
  local h, tot = {}, 0
  for i = 1, 12 do h[i] = 0 end
  for _, n in ipairs(notes) do
    local d = (n.eqn and n.sqn) and math.max(0.05, math.min(8, n.eqn - n.sqn)) or 1
    h[n.pitch % 12 + 1] = h[n.pitch % 12 + 1] + d; tot = tot + d
  end
  if tot == 0 then return C.key end
  local best, bk = -3, nil
  for t = 0, 11 do
    local a = corr(h, PMAJ, t); if a > best then best, bk = a, { pc = t, minor = false } end
    local b = corr(h, PMIN, t); if b > best then best, bk = b, { pc = t, minor = true } end
  end
  if bk then C.key = bk end
  return C.key
end
function C.key_name(k)
  k = k or C.key
  return pname(k.pc) .. (k.minor and " minor" or " major")
end

-- hangok (pitch lista) -> akkord-kulcs, alaphang, (fordításnál) basszus
function C.identify(notes)
  local cn = names()
  local root = math.huge
  for _, n in ipairs(notes) do if n.pitch < root then root = n.pitch end end
  local iv = {}
  for _, n in ipairs(notes) do iv[(n.pitch - root) % 12 + 1] = true end
  local key, cnt = "1", 0
  for i = 2, 12 do if iv[i] then key = key .. " " .. i; cnt = cnt + 1 end end
  if cnt <= 1 then
    local ci = {}
    for _, n in ipairs(notes) do
      local d = n.pitch - root
      if d >= 12 then ci[d % 12 + 13] = true elseif d > 0 then ci = {} break end
    end
    local ck = "1"
    for i = 12, 24 do if ci[i] then ck = ck .. " " .. i end end
    if ck ~= "1" and cn[ck] then return ck, root end
  end
  if cn[key] then return key, root end
  local nums = {}
  for k in key:gmatch("%d+") do nums[#nums + 1] = tonumber(k) end
  for n = 2, #nums do
    local diff = nums[n] - nums[1]
    local inv = {}
    for i = 1, #nums do inv[(nums[i] - diff - 1) % 12 + 1] = true end
    local ik = "1"
    for i = 2, 12 do if inv[i] then ik = ik .. " " .. i end end
    if cn[ik] then return ik, root + diff, root end
  end
end

function C.build(notes)
  if #notes == 0 then return end
  local key, root, inv = C.identify(notes)
  if not key then return end
  local ch = { notes = notes, root = root, key = key, inv = inv }
  if notes[1].sqn then
    local mn, mx = math.huge, -math.huge
    for _, n in ipairs(notes) do
      if n.eqn < mn then mn = n.eqn end
      if n.sqn > mx then mx = n.sqn end
    end
    ch.sqn, ch.eqn = mx, mn
  end
  return ch
end

function C.name(ch)
  if not ch then return "" end
  local cn, map = names()
  local compact = opt("compact", true)
  local add = cn[ch.key] or ""
  if not opt("omit", false) then add = add:gsub(compact and "%(no%d+%)" or " omit%d+", "") end
  if not opt("major", false) and not ch.key:match("^1 %d+$") then
    local na = add:gsub(compact and "^M(%s?)" or "^(%s?)majo?r?", "%1")
    local base = na:gsub(compact and "%(no%d+%)" or " omit%d+", "")
    if not map[na] and not map[base] then add = na end
  end
  add = add:gsub("^ add", "add")
  local rn = pname(ch.root)
  if ch.key == "1" then return rn .. (ch.root // 12 - 1) end   -- egyetlen hang: név + oktáv
  local s = rn .. add
  if opt("inversions", true) and ch.inv then s = s .. "/" .. pname(ch.inv) end
  return s
end

-- kiírt név, pl. "D flat major" – a súgóbuborékhoz
local function root_words(p)
  local n = pname(p)
  if C.hu and C.hu() then return #n > 1 and n .. " (" .. (use_sharps() and FLAT or SHARP)[p % 12 + 1] .. ")" or n end
  local w = n:gsub("b$", " flat"):gsub("#$", " sharp")
  if #n > 1 then
    local o = (use_sharps() and FLAT or SHARP)[p % 12 + 1]
    w = w .. " (" .. o:gsub("b$", " flat"):gsub("#$", " sharp") .. ")"
  end
  return w
end
local function ord(n)
  n = tonumber(n)
  local t = n % 100
  if t >= 11 and t <= 13 then return n .. "th" end
  local u = n % 10
  return n .. (u == 1 and "st" or u == 2 and "nd" or u == 3 and "rd" or "th")
end
-- the same words in Hungarian ("moll 7", "dúr", "domináns 9")
local function hu_words(s)
  if s:find("^power chord") then return "power chord (alaphang + kvint)" end
  if s:find("^half%-dim") then return "félszűkített szeptim (m7b5)" end
  if s == "major with flat 5th" then return "dúr, leszállított kvinttel" end
  s = s:gsub("minor%-major", "moll-dúr"):gsub("major", "dúr"):gsub("minor", "moll"):gsub("dominant", "domináns")
    :gsub("diminished", "szűkített"):gsub("^dim ", "szűkített "):gsub("augmented", "bővített"):gsub("perfect", "tiszta"):gsub("suspended", "sus")
    :gsub("without (%w+)", "%1 nélkül"):gsub("flat ", "b"):gsub("sharp ", "#"):gsub("(%d+)[snrt][tdh]", "%1"):gsub("octave", "oktáv")
  return s
end
local function is_hu() return C.hu ~= nil and C.hu() end
function C.quality_words(key)
  local e = N[key] and N[key].expanded or ""
  if key == "1 8" then return "power chord (root + 5th)" end
  if key == "1 4 7 11" then return "half-diminished 7th (m7b5)" end
  if key == "1 5 7" then return "major with flat 5th" end
  local s = e
  s = s:gsub("m%(maj(%d+)%)", "minor-major %1")
  s = s:gsub("^maj(%d+)", "major %1"):gsub("^maj$", "major"):gsub("^maj ", "major ")
  s = s:gsub("^m(%d)", "minor %1"):gsub("^m$", "minor"):gsub("^m ", "minor ")
  s = s:gsub("^dim7", "diminished 7"):gsub("^dim$", "diminished"):gsub("^aug", "augmented")
  s = s:gsub("(%d?)sus(%d)", "%1 suspended %2")
  s = s:gsub("omit(%d+)", "without %1")
  s = s:gsub("b(%d+)", " flat %1"):gsub("#(%d+)", " sharp %1")
  s = s:gsub("[%(%)]", " ")
  s = s:gsub("(%d+)(%a*)", function(n, r) if r ~= "" then return n .. r end return ord(n) end)
  s = s:gsub("^%s*(%d)", "dominant %1")
  s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if s:match("^dominant 6th") then s = s:gsub("^dominant ", "major ") end
  if s == "" then s = "major" end
  return s
end
-- az akkord hangjai a kulcsból (alaphangtól)
function C.tones(ch)
  local out = {}
  for k in ch.key:gmatch("%d+") do
    local iv = tonumber(k) - 1
    out[#out + 1] = ch.root + iv
  end
  return out
end
local MAJ_DEG = { 0, 2, 4, 5, 7, 9, 11 }
local MIN_DEG = { 0, 2, 3, 5, 7, 8, 10 }
local ROM = { "I", "II", "III", "IV", "V", "VI", "VII" }
function C.roman(ch, k)
  k = k or C.key
  local d = (ch.root - k.pc) % 12
  for i, v in ipairs(k.minor and MIN_DEG or MAJ_DEG) do
    if v == d then
      local q = ch.key
      local r = ROM[i]
      if q:match("^1 4 7") then return r:lower() .. (q == "1 4 7 11" and "ø" or "°")
      elseif q:match("^1 4 ") then return r:lower() end
      return r
    end
  end
end
function C.long_name(ch)
  if not ch then return "" end
  if ch.key == "1" then return root_words(ch.root) .. " " .. (ch.root // 12 - 1) .. (is_hu() and " (egy hang)" or " (single note)") end
  local s = root_words(ch.root) .. " " .. (is_hu() and hu_words(C.quality_words(ch.key)) or C.quality_words(ch.key))
  if ch.inv then s = s .. (is_hu() and ", basszus: " .. pname(ch.inv) or ", " .. pname(ch.inv) .. " in the bass") end
  local t = {}
  for _, p in ipairs(C.tones(ch)) do t[#t + 1] = pname(p) end
  local r = C.roman(ch)
  if is_hu() then
    local kn = C.key_name():gsub(" minor", "-moll"):gsub(" major", "-dúr")
    return s .. "\nHangok: " .. table.concat(t, " ") .. "\nHangnem: " .. kn .. "  ·  " .. (r or "nem a hangnem része")
  end
  s = s .. "\nNotes: " .. table.concat(t, " ")
  s = s .. "\nKey: " .. C.key_name() .. (r and ("  ·  " .. r) or "  ·  outside the key")
  return s
end

-- ---------------------------------------------------------------- hangok a MIDI-tételekből
C.take_cache = {}
local function take_notes(take)
  local _, guid = reaper.GetSetMediaItemTakeInfo_String(take, "GUID", "", false)
  local tr = reaper.GetMediaItemTake_Track(take)
  local _, hash = reaper.MIDI_GetTrackHash(tr, false)
  local pitch = reaper.GetMediaItemTakeInfo_Value(take, "D_PITCH")
  local c = C.take_cache[guid]
  if c and c.hash == hash and c.pitch == pitch then return c end
  local notes = {}
  local po = math.floor(pitch + 0.5)
  local item = reaper.GetMediaItemTake_Item(take)
  local p0 = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local p1 = p0 + reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local s_ppq = reaper.MIDI_GetPPQPosFromProjTime(take, p0)
  local e_ppq = reaper.MIDI_GetPPQPosFromProjTime(take, p1)
  local loops, src_ppq = 1, 0
  if reaper.GetMediaItemInfo_Value(item, "B_LOOPSRC") == 1 then
    local len = reaper.GetMediaSourceLength(reaper.GetMediaItemTake_Source(take))
    local q0 = reaper.MIDI_GetProjQNFromPPQPos(take, 0)
    src_ppq = reaper.MIDI_GetPPQPosFromProjQN(take, q0 + len)
    local iq = reaper.TimeMap_timeToQN(p1) - reaper.TimeMap_timeToQN(p0)
    if len > 0 then loops = math.ceil(iq / len) end
  end
  local _, cnt = reaper.MIDI_CountEvts(take)
  for l = 1, loops do
    for i = 0, cnt - 1 do
      local _, sel, mute, sp, ep, _, p = reaper.MIDI_GetNote(take, i)
      local o = src_ppq * (l - 1)
      sp, ep = sp + o, ep + o
      if sp >= e_ppq then break end
      if not mute and ep > s_ppq then
        if sp < s_ppq then sp = s_ppq end
        notes[#notes + 1] = { pitch = p + po, sel = sel and l == 1, sqn = reaper.MIDI_GetProjQNFromPPQPos(take, sp), eqn = reaper.MIDI_GetProjQNFromPPQPos(take, ep) }
      end
    end
  end
  c = { hash = hash, pitch = pitch, notes = notes, take = take }
  C.take_cache[guid] = c
  return c
end

-- akkordok a (QN szerint rendezett) hangokból – a Chordbox módszerével
function C.chords(notes)
  local chords, cur = {}, {}
  local minn = opt("single", true) and 1 or 2
  local mineqn
  local function push(ch) if ch then chords[#chords + 1] = ch end end
  for i = 1, #notes do
    local nt = notes[i]
    local sqn, eqn = nt.sqn, nt.eqn
    mineqn = mineqn or eqn
    if eqn < mineqn then mineqn = eqn end
    if sqn >= mineqn then
      local nw = {}
      if #cur >= minn then
        push(C.build(cur))
        for _ = minn + 1, #cur do
          for _, n in ipairs(cur) do if n.eqn > mineqn then nw[#nw + 1] = n end end
          local ch = C.build(nw)
          if ch then
            ch.sqn = mineqn; ch.eqn = math.min(ch.eqn, sqn)
            if ch.eqn - ch.sqn >= 0.25 then chords[#chords + 1] = ch end
            mineqn = ch.eqn
          end
          nw = {}
        end
        mineqn = eqn
        for _, n in ipairs(cur) do
          if n.eqn > sqn then nw[#nw + 1] = n; if n.eqn < mineqn then mineqn = n.eqn end end
        end
      else
        mineqn = eqn
      end
      cur = nw
    else
      if #cur >= minn then
        local ch = C.build(cur)
        if ch then
          ch.eqn = math.min(ch.eqn, sqn)
          if ch.eqn - ch.sqn >= 0.1875 then chords[#chords + 1] = ch end
        end
      end
    end
    cur[#cur + 1] = nt
  end
  if #cur >= minn then
    push(C.build(cur))
    for _ = minn + 1, #cur do
      local nw = {}
      for _, n in ipairs(cur) do if n.eqn > mineqn then nw[#nw + 1] = n end end
      local ch = C.build(nw)
      if ch then
        ch.sqn = mineqn
        if ch.eqn - ch.sqn >= 0.25 then chords[#chords + 1] = ch end
        mineqn = ch.eqn
      end
    end
  end
  return chords
end

-- melyik sávokból: kijelölt sávok; ha nincs, minden nem némított sáv, amin MIDI van
function C.source_tracks()
  local out = {}
  local ns = reaper.CountSelectedTracks(0)
  if ns > 0 and C.src() ~= "all" then
    for i = 0, ns - 1 do out[#out + 1] = reaper.GetSelectedTrack(0, i) end
  else
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      if reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") == 0 then out[#out + 1] = tr end
    end
  end
  return out
end

local function takes_of(tr, t0, t1)
  local out = {}
  for i = 0, reaper.CountTrackMediaItems(tr) - 1 do
    local it = reaper.GetTrackMediaItem(tr, i)
    local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
    if t1 and p >= t1 then break end
    local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
    if (not t0 or e > t0) and reaper.GetMediaItemInfo_Value(it, "B_MUTE") == 0 then
      local lp = reaper.GetMediaItemInfo_Value(it, "C_LANEPLAYS")
      if not lp or lp > 0 then
        local tk = reaper.GetActiveTake(it)
        if tk and reaper.TakeIsMIDI(tk) then out[#out + 1] = tk end
      end
    end
  end
  return out
end

-- akkordlista a pozíció körül (néhány ütemnyi ablak), gyorsítótárazva
function C.chords_near(pos)
  local _, meas = reaper.TimeMap2_timeToBeats(0, pos)
  local t0 = reaper.TimeMap2_beatsToTime(0, 0, meas - 1)
  local t1 = reaper.TimeMap2_beatsToTime(0, 0, meas + 2)
  local parts, key = {}, { tostring(meas) }
  for _, tr in ipairs(C.source_tracks()) do
    for _, tk in ipairs(takes_of(tr, t0, t1)) do
      local c = take_notes(tk)
      parts[#parts + 1] = c.notes
      key[#key + 1] = tostring(c)
    end
  end
  key = table.concat(key, "|")
  if key == C.cache_key then return C.cache_chords end
  local all = {}
  for _, ns in ipairs(parts) do for _, n in ipairs(ns) do all[#all + 1] = n end end
  table.sort(all, function(a, b) return a.sqn < b.sqn end)
  C.cache_key, C.cache_chords = key, (#all > 0) and C.chords(all) or {}
  return C.cache_chords
end

-- MIDI-bemenet: a lenyomott billentyűk akkordja
C.inmap, C.incnt, C.susmap, C.ped = {}, 0, {}, false
C.IN_HOLD = 2.5   -- ennyi ideig marad kint a lefogott akkord a felengedés után
function C.input_chord()
  local idx, buf = reaper.MIDI_GetRecentInputEvent(0)
  C.previdx = C.previdx or idx
  if idx > C.previdx then
    local newidx, i, ev = idx, 0, {}
    repeat
      if #buf == 3 then
        local s, d1, d2 = buf:byte(1), buf:byte(2), buf:byte(3)
        local on, off = (s & 0xF0) == 0x90, (s & 0xF0) == 0x80
        if on and d2 == 0 then on, off = false, true end
        if on or off then ev[#ev + 1] = { d1, on }
        elseif (s & 0xF0) == 0xB0 and d1 == 64 then ev[#ev + 1] = { -1, d2 >= 64 } end   -- sustain pedal
      end
      i = i + 1
      idx, buf = reaper.MIDI_GetRecentInputEvent(i)
    until idx == C.previdx or idx == 0
    C.previdx = newidx
    for k = #ev, 1, -1 do
      local p, on = ev[k][1], ev[k][2]
      if p < 0 then
        -- pedál: lenyomva a felengedett billentyűk szólnak tovább, felengedve elengedjük őket
        C.ped = on
        if not on then
          for q in pairs(C.susmap) do if C.inmap[q] then C.inmap[q] = nil; C.incnt = C.incnt - 1 end end
          C.susmap = {}
        end
      elseif on then
        C.susmap[p] = nil
        if not C.inmap[p] then C.inmap[p] = true; C.incnt = C.incnt + 1 end
      elseif C.inmap[p] then
        if C.ped then C.susmap[p] = true
        else C.inmap[p] = nil; C.incnt = C.incnt - 1 end
      end
    end
    if C.incnt < 0 then C.incnt = 0 end
  end
  if C.incnt >= (opt("single", true) and 1 or 2) then
    local notes = {}
    for n = 0, 127 do if C.inmap[n] then notes[#notes + 1] = { pitch = n } end end
    return C.build(notes)
  end
end

-- a kijelzett akkord: MIDI-bemenet (kis ideig kitart), különben lejátszófej / szerkesztőkurzor
function C.current()
  local now = reaper.time_precise()
  if C.cur_t and now - C.cur_t < 0.08 then return C.cur_name, C.cur_mode end
  C.cur_t = now
  C.cur_name, C.cur_mode = C.current_raw(now)
  return C.cur_name, C.cur_mode
end
function C.current_raw(now)
  if opt("input", true) then
    local ic = C.input_chord()
    if ic then C.in_name, C.in_t = C.name(ic), now end
    if C.in_t and now - C.in_t < C.IN_HOLD then return C.in_name, "input" end
  end
  local playing = reaper.GetPlayState() & 1 == 1
  local pos = playing and reaper.GetPlayPosition() or reaper.GetCursorPosition()
  pos = pos + 0.0001
  local list = C.chords_near(pos)
  local qn = reaper.TimeMap_timeToQN(pos)
  local cur
  for _, ch in ipairs(list) do
    if ch.sqn > qn then break end
    cur = ch
  end
  C.list, C.cur = list, cur
  return cur and C.name(cur) or "", playing and "play" or "edit"
end

-- előző / következő akkordra ugrás (a teljes forrásanyagban)
function C.all_chords()
  local all = {}
  for _, tr in ipairs(C.source_tracks()) do
    for _, tk in ipairs(takes_of(tr)) do for _, n in ipairs(take_notes(tk).notes) do all[#all + 1] = n end end
  end
  table.sort(all, function(a, b) return a.sqn < b.sqn end)
  if #all > 0 then C.detect_key(all) end
  return (#all > 0) and C.chords(all) or {}
end
function C.jump(dir)
  local qn = reaper.TimeMap_timeToQN(reaper.GetCursorPosition()) + (dir > 0 and 0.001 or -0.001)
  local list, target = C.all_chords(), nil
  if dir > 0 then
    for _, ch in ipairs(list) do if ch.sqn > qn then target = ch break end end
  else
    for _, ch in ipairs(list) do if ch.sqn < qn then target = ch end end
  end
  if target then reaper.SetEditCurPos(reaper.TimeMap_QNToTime(target.sqn), true, false) end
end

-- ---------------------------------------------------------------- export
local function merged(list)
  -- azonos nevű, egymást követő akkordok összevonása
  local out = {}
  for _, ch in ipairs(list) do
    local nm = C.name(ch)
    local last = out[#out]
    if last and last.name == nm and ch.sqn - last.eqn < 0.01 then last.eqn = math.max(last.eqn, ch.eqn)
    else out[#out + 1] = { name = nm, sqn = ch.sqn, eqn = ch.eqn } end
  end
  return out
end

function C.export(kind)
  local list = merged(C.all_chords())
  if #list == 0 then reaper.MB("No chords found in the MIDI items of the selected tracks (or of all tracks).", "Chords", 0) return end
  reaper.Undo_BeginBlock()
  if kind == "track" then
    local name = "Chords"
    local tr
    for i = 0, reaper.CountTracks(0) - 1 do
      local t = reaper.GetTrack(0, i)
      local _, n = reaper.GetSetMediaTrackInfo_String(t, "P_NAME", "", false)
      if n == name then tr = t break end
    end
    if tr then
      for i = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do reaper.DeleteTrackMediaItem(tr, reaper.GetTrackMediaItem(tr, i)) end
    else
      reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(0, true)
      tr = reaper.GetTrack(0, 0)
      reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name, true)
      reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:IYLAVAutoArm", "-", true)      -- nothing is recorded on it
      reaper.SetMediaTrackInfo_Value(tr, "I_HEIGHTOVERRIDE", 28)
      pcall(reaper.SetMediaTrackInfo_Value, tr, "B_TCPPIN", 1)
    end
    for _, ch in ipairs(list) do
      local it = reaper.AddMediaItemToTrack(tr)
      local p0, p1 = reaper.TimeMap_QNToTime(ch.sqn), reaper.TimeMap_QNToTime(ch.eqn)
      reaper.SetMediaItemInfo_Value(it, "D_POSITION", p0)
      reaper.SetMediaItemInfo_Value(it, "D_LENGTH", math.max(0.05, p1 - p0))
      reaper.GetSetMediaItemInfo_String(it, "P_NOTES", ch.name, true)
    end
  elseif kind == "markers" or kind == "regions" then
    for _, ch in ipairs(list) do
      local p0, p1 = reaper.TimeMap_QNToTime(ch.sqn), reaper.TimeMap_QNToTime(ch.eqn)
      reaper.AddProjectMarker2(0, kind == "regions", p0, p1, ch.name, -1, 0)
    end
  end
  reaper.Undo_EndBlock("Console: chords → " .. kind, -1)
  reaper.UpdateArrange()
end

function C.menu()
  local items, acts = {}, {}
  local function add(t, on, fn) items[#items + 1] = (on and "!" or "") .. t; acts[#items] = fn end
  local function sep() items[#items + 1] = "" end
  local function head(t) items[#items + 1] = "#" .. t; acts[#items] = false end
  head("DETECT FROM")
  add("Selected tracks (or all tracks when none is selected)", C.src() == "auto", function() C.set_src("auto") end)
  add("All tracks", C.src() == "all", function() C.set_src("all") end)
  add("MIDI keyboard input (what you play)", opt("input", true), function() C.set_opt("input", not opt("input", true)) end)
  sep(); head("NOTATION")
  add("Compact (Cm7, CM7)", opt("compact", true), function() C.set_opt("compact", not opt("compact", true)) end)
  add("Show inversions (C/E)", opt("inversions", true), function() C.set_opt("inversions", not opt("inversions", true)) end)
  add("Show omissions (no5)", opt("omit", false), function() C.set_opt("omit", not opt("omit", false)) end)
  add("Explicit major (CM instead of C)", opt("major", false), function() C.set_opt("major", not opt("major", false)) end)
  add("Sharps or flats by key (auto)", C.acc_mode() == "auto", function() C.set_acc("auto") end)
  add("Always sharps (C#)", C.acc_mode() == "sharp", function() C.set_acc("sharp") end)
  add("Always flats (Db)", C.acc_mode() == "flat", function() C.set_acc("flat") end)
  add("Single notes and intervals", opt("single", true), function() C.set_opt("single", not opt("single", true)) end)
  add("Chord box in the MIDI editor", C.box_enabled(), function() C.set_box_enabled(not C.box_enabled()) end)
  sep(); head("EXPORT CHORDS")
  add("Create / update chord track", false, function() C.export("track") end)
  add("Create project markers", false, function() C.export("markers") end)
  add("Create project regions", false, function() C.export("regions") end)
  sep()
  add("◂ Previous chord", false, function() C.jump(-1) end)
  add("Next chord ▸", false, function() C.jump(1) end)
  local r = gfx.showmenu(table.concat(items, "|"))
  local n = 0
  for i, it in ipairs(items) do
    if it ~= "" then
      n = n + 1
      if n == r then if acts[i] then acts[i]() end return end
    end
  end
end

-- ---------------------------------------------------------------- akkorddoboz a MIDI-szerkesztőben
-- A MIDI-szerkesztő bal felső részén (a zongorabillentyűk fölötti panelen) egy kis dobozban mutatja az
-- akkordot: kijelölt hangoknál azok akkordját (■), lejátszáskor a lejátszófejnél (▶), különben a
-- szerkesztőkurzornál; MIDI-billentyűn játszva azt, amit játszol (●). Kattintás = akkordmenü.
-- js_ReaScriptAPI kell hozzá (a Console csomagja tartalmazza). Az elhelyezés a FeedTheCat "Lil Chordbox"
-- scriptjét követi (MIT).
local MB = {}
C.MB = MB
local okl, LG = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "lang_lib.lua")
function C.hu() return okl and LG and LG.hu() or false end
function C.L(t) return okl and LG and LG.t(t) or t end          -- Hungarian (msg_hu.lua)
local OSN = (reaper.GetOS and reaper.GetOS()) or ""
local IS_WIN, IS_MAC = OSN:match("Win"), (OSN:match("OSX") or OSN:match("mac"))
local function geom()
  local v7 = (tonumber(((reaper.GetAppVersion and reaper.GetAppVersion()) or "7"):match("^(%d+)")) or 7) >= 7
  local pane1 = IS_WIN and 128 or IS_MAC and 145 or 161
  if v7 then
    return pane1, (IS_WIN and 46 or IS_MAC and 52 or 57), (IS_WIN and 11 or IS_MAC and 13 or 15), 8,
           (IS_WIN and 12 or IS_MAC and 14 or 16), 34, 22
  end
  return pane1, (IS_WIN and 52 or IS_MAC and 60 or 68), 5, 4, 7, 28, 18
end
local function argb(r, g, b) return 0xFF000000 | (r << 16) | (g << 8) | b end
local function theme_rgb(key, dr, dg, db)
  local c = reaper.GetThemeColor and reaper.GetThemeColor(key, 0) or -1
  if not c or c < 0 then return argb(dr, dg, db) end
  local r, g, b = reaper.ColorFromNative(c)
  return argb(r, g, b)
end

function C.box_enabled() return reaper.GetExtState(EXT, "chord_box") ~= "0" end
function C.set_box_enabled(on) reaper.SetExtState(EXT, "chord_box", on and "1" or "0", true); if not on then C.box_release() end end

local ICPT = "WM_LBUTTONDOWN,WM_LBUTTONUP,WM_LBUTTONDBLCLK"
local function icpt(on)
  if not MB.pane then MB.icpt = nil return end
  if on and not MB.icpt then
    local ok = true
    for m in ICPT:gmatch("[^,]+") do
      local r = reaper.JS_WindowMessage_Intercept and reaper.JS_WindowMessage_Intercept(MB.pane, m, false)
      if r ~= 1 then ok = false end
    end
    MB.icpt = ok or nil
    if not ok and reaper.JS_WindowMessage_Release then reaper.JS_WindowMessage_Release(MB.pane, ICPT) end
  elseif not on and MB.icpt then
    if reaper.ValidatePtr(MB.pane, "HWND*") then reaper.JS_WindowMessage_Release(MB.pane, ICPT) end
    MB.icpt = nil
  end
end
-- súgóbuborék: saját rajz a MIDI-szerkesztő hangterületén (nem a REAPER tooltip-ablaka, mert az a
-- macOS-en "mindig felül" ablakként a Színpadkezelővel visszahozhatja a REAPER-t)
local function tip_hide()
  if MB.tbm then
    if MB.twnd and reaper.ValidatePtr(MB.twnd, "HWND*") then reaper.JS_Composite_Unlink(MB.twnd, MB.tbm, true) end
    reaper.JS_LICE_DestroyBitmap(MB.tbm)
  end
  if MB.tfont then reaper.JS_LICE_DestroyFont(MB.tfont) end
  MB.tbm, MB.tfont, MB.twnd, MB.tip, MB.tpos = nil, nil, nil, nil, nil
end
local function tip(t, x, y)
  if not t or t == "" then if MB.tip or MB.tbm then tip_hide() end return end
  t = C.L(t)
  local wnd = MB.view
  if not wnd then return end
  if not x then x, y = reaper.GetMousePosition(); x, y = x + 14, y + 18 end
  local cx, cy = reaper.JS_Window_ScreenToClient(wnd, x, y)
  local _, vw, vh = reaper.JS_Window_GetClientSize(wnd)
  local fs = math.max(15, math.floor((MB.fs or 14) * 1.1))
  gfx.setfont(1, "Arial", fs)
  local lines, tw, lh = {}, 0, 0
  for ln in (t .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = ln
    local w, h = gfx.measurestr(ln)
    if w > tw then tw = w end
    if h > lh then lh = h end
  end
  local pad = 6
  local w, h = math.floor(tw) + pad * 2, #lines * lh + pad * 2
  cx = math.max(2, math.min(cx, (vw or 800) - w - 2))
  cy = math.max(2, math.min(cy, (vh or 600) - h - 2))
  local key = t .. "|" .. w .. "|" .. h
  if key ~= MB.tip or not MB.tbm then
    if MB.tbm and (MB.tw ~= w or MB.th ~= h) then tip_hide() end
    if not MB.tbm then
      MB.tbm, MB.tw, MB.th = reaper.JS_LICE_CreateBitmap(true, w, h), w, h
      MB.tfont = reaper.JS_LICE_CreateFont()
      local gdi = reaper.JS_GDI_CreateFont(fs, 0, 0, 0, 0, 0, "Arial")
      reaper.JS_LICE_SetFontFromGDI(MB.tfont, gdi, "")
      reaper.JS_GDI_DeleteObject(gdi)
    end
    local bm = MB.tbm
    reaper.JS_LICE_Clear(bm, 0)
    reaper.JS_LICE_FillRect(bm, 0, 0, w, h, argb(26, 28, 34), 1, 0)
    reaper.JS_LICE_FillRect(bm, 0, 0, w, 1, argb(102, 204, 255), 1, 0)
    reaper.JS_LICE_FillRect(bm, 0, h - 1, w, 1, argb(60, 64, 74), 1, 0)
    reaper.JS_LICE_FillRect(bm, 0, 0, 1, h, argb(60, 64, 74), 1, 0)
    reaper.JS_LICE_FillRect(bm, w - 1, 0, 1, h, argb(60, 64, 74), 1, 0)
    for i, ln in ipairs(lines) do
      reaper.JS_LICE_SetFontColor(MB.tfont, i == 1 and argb(255, 255, 255) or argb(190, 196, 208))
      reaper.JS_LICE_DrawText(bm, MB.tfont, ln, #ln, pad, pad + (i - 1) * lh, w, h)
    end
    MB.tip = key
    MB.tpos = nil
  end
  local pos = cx .. "," .. cy
  if pos ~= MB.tpos then
    MB.tpos, MB.twnd = pos, wnd
    reaper.JS_Composite(wnd, cx, cy, w, h, MB.tbm, 0, 0, w, h)
    local o = MB.trect
    if o then reaper.JS_Window_InvalidateRect(wnd, o[1], o[2], o[3], o[4], false) end
    MB.trect = { cx, cy, cx + w, cy + h }
    reaper.JS_Window_InvalidateRect(wnd, cx, cy, cx + w, cy + h, false)
  end
end
local function pal_close()
  if MB.pbm then
    if MB.pane and reaper.ValidatePtr(MB.pane, "HWND*") then reaper.JS_Composite_Unlink(MB.pane, MB.pbm, true) end
    reaper.JS_LICE_DestroyBitmap(MB.pbm)
  end
  if MB.pfont then reaper.JS_LICE_DestroyFont(MB.pfont) end
  MB.pbm, MB.pfont, MB.popen, MB.plast = nil, nil, nil, nil
  icpt(false)
end
function C.box_release()
  if C.audition_release then C.audition_release() end
  pal_close()
  if MB.tip then tip("") end
  if MB.pane and MB.bm and reaper.ValidatePtr(MB.pane, "HWND*") then
    reaper.JS_Composite_Unlink(MB.pane, MB.bm, true)
  end
  if MB.bm then reaper.JS_LICE_DestroyBitmap(MB.bm) end
  if MB.font then reaper.JS_LICE_DestroyFont(MB.font) end
  MB.bm, MB.font, MB.pane, MB.ed, MB.pw, MB.last, MB.drag = nil, nil, nil, nil, nil, nil, nil
end

local function editor_notes(ed)
  local takes, i = {}, 0
  while true do
    local tk = reaper.MIDIEditor_EnumTakes and reaper.MIDIEditor_EnumTakes(ed, i, true)
    if not tk then break end
    if reaper.ValidatePtr(tk, "MediaItem_Take*") then takes[#takes + 1] = tk end
    i = i + 1
  end
  if #takes == 0 then
    local tk = reaper.MIDIEditor_GetTake(ed)
    if tk and reaper.ValidatePtr(tk, "MediaItem_Take*") then takes[1] = tk end
  end
  local all, key = {}, {}
  for _, tk in ipairs(takes) do
    local c = take_notes(tk)
    key[#key + 1] = tostring(c)
    for _, n in ipairs(c.notes) do all[#all + 1] = n end
  end
  table.sort(all, function(a, b) return a.sqn < b.sqn end)
  return all, table.concat(key, "|"), takes[1]
end

local function colors()
  return theme_rgb("col_main_editbk", 18, 19, 23), theme_rgb("col_main_3dhl", 70, 74, 84),
         theme_rgb("col_main_3dsh", 10, 11, 13), theme_rgb("col_main_text", 225, 228, 235), argb(102, 204, 255)
end
local function frame(bm, x, y, w, h, bg, hl, sh)
  reaper.JS_LICE_FillRect(bm, x, y, w, h, bg, 1, 0)
  reaper.JS_LICE_Line(bm, x, y, x + w, y, sh, 1, 0, false); reaper.JS_LICE_Line(bm, x, y, x, y + h, sh, 1, 0, false)
  reaper.JS_LICE_Line(bm, x, y + h - 1, x + w, y + h - 1, hl, 1, 0, false)
  reaper.JS_LICE_Line(bm, x + w - 1, y, x + w - 1, y + h, hl, 1, 0, false)
end
local function measure(font_px, t)
  gfx.setfont(1, "Arial", font_px)
  return gfx.measurestr(t)
end

-- a doboz: balra az akkordnév (kattintás = menü), jobb szélen a harmóniák gombja (▦)
local function draw(name, mode)
  local bm, w, h = MB.bm, MB.w, MB.h
  reaper.JS_LICE_Clear(bm, 0)
  local bg, hl, sh, tx, acc = colors()
  local bw = MB.bw
  frame(bm, 0, 0, w - bw - 1, h, bg, hl, sh)
  frame(bm, w - bw, 0, bw, h, MB.popen and argb(40, 70, 95) or bg, hl, sh)
  -- harmóniák ikon: 2×2 kis négyzet
  local q = math.max(2, (h - 8) // 4)
  local gx, gy = w - bw + (bw - (2 * q + 2)) // 2, (h - (2 * q + 2)) // 2
  for a = 0, 1 do for b = 0, 1 do
    reaper.JS_LICE_FillRect(bm, gx + a * (q + 2), gy + b * (q + 2), q, q, MB.popen and acc or tx, 1, 0)
  end end
  reaper.JS_LICE_SetFontColor(MB.font, tx)
  local tw, th = measure(MB.fs, name)
  local aw = w - bw - 1
  local tx0 = (aw - tw) // 2
  local ty0 = (h - th) // 2 + (IS_MAC and 1 or 0)
  if mode ~= "edit" and name ~= "" then
    local s = math.max(7, h // 2 - 1)
    local gap = math.floor(5 * MB.sc)
    tx0 = math.floor((aw - (tw + s + gap)) / 2) + s + gap
    local ix = tx0 - s - gap
    local y1 = (h - s) // 2
    if mode == "play" then
      reaper.JS_LICE_FillTriangle(bm, ix, y1, ix, y1 + s, ix + s, y1 + s // 2, acc, 1, 0)
    elseif mode == "sel" then
      local r = math.max(2, s // 3)
      local hx, hy = ix + r, y1 + s - r
      reaper.JS_LICE_FillCircle(bm, hx, hy, r, acc, 1, 0, true)
      local sx = hx + r - 1
      reaper.JS_LICE_FillRect(bm, sx, y1, math.max(1, r // 2 + 1), hy - y1, acc, 1, 0)
      reaper.JS_LICE_Line(bm, sx, y1, sx + r + 1, y1 + r + 1, acc, 1, 0, true)
      reaper.JS_LICE_Line(bm, sx + 1, y1, sx + r + 2, y1 + r + 1, acc, 1, 0, true)
    elseif mode == "input" then
      reaper.JS_LICE_FillCircle(bm, ix + s // 2, h // 2, math.max(2, s // 3), argb(255, 90, 80), 1, 0, true)
    end
  end
  reaper.JS_LICE_DrawText(bm, MB.font, name, #name, tx0, ty0, aw, h)
  reaper.JS_Window_InvalidateRect(MB.pane, MB.x, MB.y, MB.x + w, MB.y + h, false)
end

-- ---------------------------------------------------------------- harmóniák panel
-- A hangnem (a szerkesztőben lévő hangokból) skálafokain álló hármashangzatok és szeptimakkordok.
-- Egy akkord a MIDI-szerkesztőbe húzható: oda kerül, ahova elengeded (az alaphang az egér magasságán,
-- az idő a szerkesztő rácsán), a szerkesztő hanghossz-beállításával. Kattintás = csak előhallgatás.
local MAJ_T = { "1 5 8", "1 4 8", "1 4 8", "1 5 8", "1 5 8", "1 4 8", "1 4 7" }
local MAJ_7 = { "1 5 8 12", "1 4 8 11", "1 4 8 11", "1 5 8 12", "1 5 8 11", "1 4 8 11", "1 4 7 11" }
local MIN_T = { "1 4 8", "1 4 7", "1 5 8", "1 4 8", "1 5 8", "1 5 8", "1 5 8" }
local MIN_7 = { "1 4 8 11", "1 4 7 11", "1 5 8 12", "1 4 8 11", "1 5 8 11", "1 5 8 12", "1 5 8 11" }
function C.palette(k)
  k = k or C.key
  local deg = k.minor and MIN_DEG or MAJ_DEG
  local tri, sev = k.minor and MIN_T or MAJ_T, k.minor and MIN_7 or MAJ_7
  local out = {}
  for i = 1, 7 do
    local r = (k.pc + deg[i]) % 12 + 60
    out[#out + 1] = { { root = r, key = tri[i] }, { root = r, key = sev[i] } }
  end
  return out
end

-- összes akkord egy alaphangra (ALL fül)
local ALL_Q = { { "1 5 8", "1 4 8" }, { "1 5 8 11", "1 5 8 12" }, { "1 4 8 11", "1 5 8 10" },
  { "1 4 8 10", "1 3 5 8 11" }, { "1 3 5 8 12", "1 3 4 8 11" }, { "1 3 5 8", "1 3 4 8" },
  { "1 3 8", "1 6 8" }, { "1 6 8 11", "1 4 7" }, { "1 4 7 10", "1 4 7 11" }, { "1 5 9", "1 8" } }
function C.all_palette(pc)
  local out = {}
  for _, q in ipairs(ALL_Q) do out[#out + 1] = { { root = 60 + pc, key = q[1] }, { root = 60 + pc, key = q[2] } } end
  return out
end

-- hangnem kézi rögzítése (nil = automatikus, a hangokból)
function C.key_fixed()
  local v = reaper.GetExtState(EXT, "chord_keyfix")
  local pc, m = v:match("^(%d+)(m?)$")
  if pc then return { pc = tonumber(pc), minor = m == "m" } end
end
function C.set_key_fixed(k)
  reaper.SetExtState(EXT, "chord_keyfix", k and (k.pc .. (k.minor and "m" or "")) or "", true)
  if k then C.key = { pc = k.pc, minor = k.minor } end
  MB.kkey = nil
end

-- egy lenyomott hang = akkord (Console_ChordPlay.jsfx a sáv bemeneti FX láncában)
local CP_NAME = "JS:Console_ChordPlay.jsfx"
local function cp_find(tr)
  if not tr then return end
  local i = reaper.TrackFX_AddByName(tr, CP_NAME, true, 0)
  if i and i >= 0 then return i >= 0x1000000 and i or (i + 0x1000000) end
end
local function ed_track()
  local take = MB.ed and reaper.MIDIEditor_GetTake(MB.ed)
  if take and reaper.ValidatePtr(take, "MediaItem_Take*") then return reaper.GetMediaItemTake_Track(take) end
end
-- arm / disarm without losing REAPER's "arm when selected" option (a change of the arm switches it off); such a track goes back to its selection
local function set_arm(tr, a)
  local auto = reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") > 0.5
  if auto then reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", 0) end
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", a)
  if auto then reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", 1) end
end
local function arm_back(tr, a)
  if reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") > 0.5 then a = reaper.IsTrackSelected(tr) and 1 or 0 end
  set_arm(tr, a)
end
local function cp_sync(tr, fx)
  fx = fx or cp_find(tr)
  if not fx then return end
  if reaper.TrackFX_GetParam(tr, fx, 1) ~= C.key.pc then reaper.TrackFX_SetParam(tr, fx, 1, C.key.pc) end
  local m = C.key.minor and 1 or 0
  if reaper.TrackFX_GetParam(tr, fx, 2) ~= m then reaper.TrackFX_SetParam(tr, fx, 2, m) end
end
function C.chordplay_on(tr)
  local fx = cp_find(tr)
  return fx and reaper.TrackFX_GetEnabled(tr, fx)
end
function C.chordplay_toggle(tr)
  if not tr then return end
  local fx = cp_find(tr)
  local on = fx and reaper.TrackFX_GetEnabled(tr, fx)
  reaper.Undo_BeginBlock()
  if on then
    reaper.TrackFX_Delete(tr, fx)
  else
    if not fx then
      local i = reaper.TrackFX_AddByName(tr, CP_NAME, true, -1000)
      if not i or i < 0 then
        reaper.Undo_EndBlock("Console: chord keys", -1)
        reaper.MB("Console_ChordPlay.jsfx was not found. Run Install IYLAV AUDIO Extension.command again, then restart REAPER.", "Console", 0)
        return
      end
      fx = i >= 0x1000000 and i or (i + 0x1000000)
    end
    -- ha korábban kikapcsolva maradt (pl. megszakadt előhallgatás után), most bekapcsoljuk – nem töröljük
    reaper.TrackFX_SetEnabled(tr, fx, true)
    reaper.TrackFX_SetOffline(tr, fx, false)
    cp_sync(tr, fx)
    -- élő játékhoz: élesítés, monitorozás, MIDI-bemenet (ha nem MIDI volt beállítva: minden MIDI-bemenet)
    -- csak a virtuális billentyűzet volt a bemenet (pl. egy megszakadt előhallgatás után): a MIDI-billentyűzet is kell
    local inp = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT"))
    if inp < 4096 or ((inp - 4096) >> 5) == 62 then
      reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", 4096 + (63 << 5))
    end
    if reaper.GetMediaTrackInfo_Value(tr, "I_RECMON") == 0 then reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1) end
    set_arm(tr, 1)
  end
  reaper.Undo_EndBlock("Console: chord keys " .. (on and "off" or "on"), -1)
end
-- az "IYLAV - Chord keys" akció kérése (sáv GUID) és a gomb kijelzése
local CK = {}
function C.chordkeys_tick()
  local rq = reaper.GetExtState(EXT, "chordkeys_req")
  if rq ~= "" then
    reaper.DeleteExtState(EXT, "chordkeys_req", false)
    for i = 0, reaper.CountTracks(0) - 1 do
      local t = reaper.GetTrack(0, i)
      if reaper.GetTrackGUID(t) == rq then
        if not C.key_fixed() then
          local ed = reaper.MIDIEditor_GetActive()
          local tk = ed and reaper.MIDIEditor_GetTake(ed)
          if tk and reaper.ValidatePtr(tk, "MediaItem_Take*") then
            local notes = editor_notes(ed)
            if #notes > 0 then C.detect_key(notes) end
          end
        end
        C.chordplay_toggle(t); CK.t = nil
        break
      end
    end
  end
  local now = reaper.time_precise()
  if CK.t and now - CK.t < 0.3 then return end
  CK.t = now
  local nm = reaper.GetExtState(EXT, "chordkeys_cmd")
  local cmd = nm ~= "" and reaper.NamedCommandLookup("_" .. nm) or 0
  if cmd == 0 then return end
  local ed = reaper.MIDIEditor_GetActive()
  local tk = ed and reaper.MIDIEditor_GetTake(ed)
  local tr = (tk and reaper.ValidatePtr(tk, "MediaItem_Take*")) and reaper.GetMediaItemTake_Track(tk) or reaper.GetSelectedTrack(0, 0)
  local on = (tr and C.chordplay_on(tr)) and 1 or 0
  if on ~= CK.on then CK.on = on; reaper.SetToggleCommandState(32060, cmd, on); reaper.RefreshToolbar2(32060, cmd) end
end
function C.chordplay_sevenths(tr)
  local fx = cp_find(tr)
  return fx and reaper.TrackFX_GetParam(tr, fx, 0) == 1
end
function C.chordplay_set_sevenths(tr, on)
  local fx = cp_find(tr)
  if fx then reaper.TrackFX_SetParam(tr, fx, 0, on and 1 or 0) end
end

-- a panel sorai: fülek, választó, akkordok, (Chord keys)
local function pal_rows()
  local rows = { { t = "tabs" }, { t = "sel" } }
  local list = MB.tab == "all" and C.all_palette(MB.aroot or 0) or MB.pal or {}
  for _, r in ipairs(list) do rows[#rows + 1] = { t = "ch", r[1], r[2] } end
  rows[#rows + 1] = { t = "play" }
  return rows
end
local function pal_geom()
  local rh = math.floor(MB.h * 0.95)
  local px, py = MB.x, MB.y + MB.h + math.floor(3 * MB.sc)
  local pw = MB.w
  local n = #(MB.rows or {})
  return px, py, pw, rh, rh * n + 2
end
-- visszaad: akkord (vagy nil), a panel fölött van-e, a sor típusa, oszlop
local function pal_cell(cx, cy)
  local px, py, pw, rh, ph = pal_geom()
  if cx < px or cx >= px + pw or cy < py or cy >= py + ph then return nil, false end
  local row = (cy - py - 1) // rh + 1
  local col = (cx - px) < pw // 2 and 1 or 2
  local r = (MB.rows or {})[row]
  if not r then return nil, true end
  if r.t == "ch" then return r[col], true, "ch", col end
  return nil, true, r.t, col
end
local function pal_draw()
  local px, py, pw, rh, ph = pal_geom()
  if not MB.pbm or MB.pbw ~= pw or MB.pbh ~= ph then
    if MB.pbm then reaper.JS_Composite_Unlink(MB.pane, MB.pbm, true); reaper.JS_LICE_DestroyBitmap(MB.pbm) end
    MB.pbm, MB.pbw, MB.pbh = reaper.JS_LICE_CreateBitmap(true, pw, ph), pw, ph
    if not MB.pfont then
      MB.pfont = reaper.JS_LICE_CreateFont()
      MB.pfs = math.max(8, math.floor(MB.fs * 0.82))
      local gdi = reaper.JS_GDI_CreateFont(MB.pfs, 0, 0, 0, 0, 0, "Arial")
      reaper.JS_LICE_SetFontFromGDI(MB.pfont, gdi, "")
      reaper.JS_GDI_DeleteObject(gdi)
    end
    reaper.JS_Composite(MB.pane, px, py, pw, ph, MB.pbm, 0, 0, pw, ph)
    reaper.JS_Window_InvalidateRect(MB.pane, px, py, px + pw, py + math.max(ph, MB.pbh_old or 0), false)
  end
  local bm = MB.pbm
  local bg, hl, sh, tx, acc = colors()
  local dim = argb(130, 136, 148)
  reaper.JS_LICE_Clear(bm, 0)
  frame(bm, 0, 0, pw, ph, bg, hl, sh)
  local function put(t, x, y, w, h, col)
    reaper.JS_LICE_SetFontColor(MB.pfont, col)
    local tw, th = measure(MB.pfs, t)
    reaper.JS_LICE_DrawText(bm, MB.pfont, t, #t, x + (w - tw) // 2, y + (h - th) // 2 + (IS_MAC and 1 or 0), x + w, y + h)
  end
  local function fill(x, y, w, h, col) reaper.JS_LICE_FillRect(bm, x + 1, y + 1, w - 2, h - 2, col, 1, 0) end
  local cw = (pw - 2) // 2
  local cur = MB.cur_ch
  local tr = ed_track()
  for i, r in ipairs(MB.rows) do
    local y = 1 + (i - 1) * rh
    if r.t == "tabs" then
      local k = MB.tab ~= "all"
      if k then fill(1, y, cw, rh, argb(35, 85, 120)) else fill(1 + cw, y, cw, rh, argb(35, 85, 120)) end
      put("IN KEY", 1, y, cw, rh, k and argb(255, 255, 255) or dim)
      put("ALL", 1 + cw, y, cw, rh, k and dim or argb(255, 255, 255))
    elseif r.t == "sel" then
      if MB.hrow == "sel" then fill(1, y, pw - 2, rh, argb(45, 48, 56)) end
      local t = MB.tab == "all" and ("Root: " .. pname(MB.aroot or 0) .. " ▾") or (C.key_name() .. (C.key_fixed() and "" or " (auto)") .. " ▾")
      put(t, 1, y, pw - 2, rh, acc)
    elseif r.t == "play" then
      local on = tr and C.chordplay_on(tr)
      reaper.JS_LICE_Line(bm, 2, y, pw - 3, y, sh, 1, 0, false)
      if on then fill(1, y, cw, rh, argb(150, 45, 40)) end
      put("Chord keys", 1, y, cw, rh, on and argb(255, 255, 255) or tx)
      local sev = tr and C.chordplay_sevenths(tr)
      put(sev and "7ths" or "Triads", 1 + cw, y, cw, rh, on and tx or dim)
    else
      for c = 1, 2 do
        local ch = r[c]
        local x = 1 + (c - 1) * cw
        local on = cur and (cur.root % 12 == ch.root % 12) and cur.key == ch.key
        local hov = MB.phov == ch
        if on or hov then fill(x, y, cw, rh, on and argb(35, 85, 120) or argb(45, 48, 56)) end
        put(C.name(ch), x, y, cw, rh, on and argb(255, 255, 255) or tx)
      end
    end
  end
  reaper.JS_Window_InvalidateRect(MB.pane, px, py, px + pw, py + ph, false)
end

local function showmenu(items)
  local r = gfx.showmenu(table.concat(items, "|"))
  return r
end
local function key_menu()
  local items = { (C.key_fixed() and "" or "!") .. "Auto (from the notes in the editor)", "" }
  local keys = {}
  for _, minor in ipairs({ false, true }) do
    items[#items + 1] = ">" .. (minor and "Minor keys" or "Major keys")
    for pc = 0, 11 do
      local k = { pc = pc, minor = minor }
      local f = C.key_fixed()
      local on = f and f.pc == pc and f.minor == minor
      items[#items + 1] = (pc == 11 and "<" or "") .. (on and "!" or "") .. (FLAT[pc + 1] == SHARP[pc + 1] and FLAT[pc + 1] or (SHARP[pc + 1] .. " / " .. FLAT[pc + 1])) .. (minor and " minor" or " major")
      keys[#keys + 1] = k
    end
  end
  local r = showmenu(items)
  if r == 1 then C.set_key_fixed(nil)
  elseif r >= 2 and keys[r - 1] then C.set_key_fixed(keys[r - 1]) end
end
local function root_menu()
  local items = {}
  for pc = 0, 11 do
    items[#items + 1] = ((MB.aroot or 0) == pc and "!" or "") .. (FLAT[pc + 1] == SHARP[pc + 1] and FLAT[pc + 1] or (SHARP[pc + 1] .. " / " .. FLAT[pc + 1]))
  end
  local r = showmenu(items)
  if r >= 1 then MB.aroot = r - 1 end
end

-- akkord beszúrása: a hangok egy ütem hosszan, kijelölve
local function bar_end_ppq(take, sppq)
  local sqn = reaper.MIDI_GetProjQNFromPPQPos(take, sppq)
  local t = reaper.TimeMap_QNToTime(sqn)
  local num, den = reaper.TimeMap_GetTimeSigAtTime(0, t)
  local bar = (num or 4) * 4 / (den or 4)
  return reaper.MIDI_GetPPQPosFromProjQN(take, sqn + bar)
end
local function insert_chord(take, ch, sppq, root, chan, vel, eppq)
  eppq = eppq or bar_end_ppq(take, sppq)
  reaper.MIDI_SelectAll(take, false)
  for _, p in ipairs(C.tones(ch)) do
    local pp = p - ch.root + root
    while pp > 127 do pp = pp - 12 end
    reaper.MIDI_InsertNote(take, true, false, sppq, eppq, chan or 0, pp, vel or 96, true)
  end
  reaper.MIDI_Sort(take)
end
local function note_set(take)
  local set = {}
  local _, cnt = reaper.MIDI_CountEvts(take)
  for i = 0, cnt - 1 do
    local _, _, _, sp, ep, ch, p = reaper.MIDI_GetNote(take, i)
    local k = sp .. ":" .. ep .. ":" .. ch .. ":" .. p
    set[k] = (set[k] or 0) + 1
  end
  return set, cnt
end
-- ejtés a MIDI-szerkesztő hangterületére: a REAPER "Insert note at mouse cursor" (40001) parancsával
-- kapjuk meg az egér alatti időt (rácsra igazítva) és hangmagasságot, majd azt a hangot akkordra cseréljük
local function drop_chord(ed, ch)
  local take = reaper.MIDIEditor_GetTake(ed)
  if not (take and reaper.ValidatePtr(take, "MediaItem_Take*")) then return end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local before, n0 = note_set(take)
  reaper.MIDIEditor_OnCommand(ed, 40001)
  local _, n1 = reaper.MIDI_CountEvts(take)
  local done = false
  if n1 > n0 then
    for i = 0, n1 - 1 do
      local _, _, _, sp, ep, chn, p, vel = reaper.MIDI_GetNote(take, i)
      local k = sp .. ":" .. ep .. ":" .. chn .. ":" .. p
      if (before[k] or 0) > 0 then before[k] = before[k] - 1
      else
        reaper.MIDI_DeleteNote(take, i)
        insert_chord(take, ch, sp, p, chn, vel, ep)
        done = true
        break
      end
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: insert chord " .. C.name(ch), -1)
  return done
end

-- előhallgatás a sáv hangszerén: a sávot rövid időre élesíti a virtuális MIDI-billentyűzet bemenetével
-- és bemenet-monitorozással, a hangokat a virtuális billentyűzet sorába küldi, utána visszaállít mindent
local AU = {}
local VKB_IN = 4096 + (62 << 5)
-- "Step sequencing: use all MIDI inputs for step recording" (régi neve: "Options: MIDI inputs as step input mode"): ha be van kapcsolva, a szerkesztő beírná az előhallgatott hangokat,
-- ezért előhallgatás alatt kikapcsoljuk, utána vissza. A parancs számát a neve alapján keressük meg.
local STEP_ID
local function step_id()
  if STEP_ID ~= nil then return STEP_ID end
  STEP_ID = false
  local sec = reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(32060)
  if sec and reaper.kbd_getTextFromCmd then
    for id = 40000, 42500 do
      local t = reaper.kbd_getTextFromCmd(id, sec)
      local l = t and t:lower() or ""
      if l:match("midi inputs as step input") or l:match("midi inputs for step record") then STEP_ID = id break end
    end
  end
  return STEP_ID
end
local function au_restore()
  if AU.step and AU.ed and reaper.ValidatePtr(AU.ed, "HWND*") then
    if reaper.GetToggleCommandStateEx(32060, AU.step) == 0 then reaper.MIDIEditor_OnCommand(AU.ed, AU.step) end
  end
  AU.step, AU.ed = nil, nil
  if AU.tr and reaper.ValidatePtr(AU.tr, "MediaTrack*") then
    arm_back(AU.tr, AU.arm)
    reaper.SetMediaTrackInfo_Value(AU.tr, "I_RECINPUT", AU.inp)
    reaper.SetMediaTrackInfo_Value(AU.tr, "I_RECMON", AU.mon)
    if AU.cp then reaper.TrackFX_SetEnabled(AU.tr, AU.cp, true) end
  end
  if AU.tr and reaper.ValidatePtr(AU.tr, "MediaTrack*") then
    reaper.GetSetMediaTrackInfo_String(AU.tr, "P_EXT:FlowAudition", "", true)
  end
  AU.cp = nil
  AU.tr, AU.rt, AU.t0 = nil, nil, nil
end
-- az előhallgatás előtti állapot a sávon is (P_EXT): ha közben újraindul a Console (frissítés, REAPER-kilépés),
-- a következő indításkor visszaállítjuk – különben a sáv bemenete a virtuális billentyűzeten ragadna
local function au_save(tr)
  AU.t0 = reaper.time_precise()
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowAudition",
    string.format("%d %d %d", AU.arm, AU.inp, AU.mon), true)
end
function C.audition_recover()
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local ok, v = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowAudition", "", false)
    if ok and v ~= "" then
      local a, inp, m = v:match("^(%-?%d+) (%-?%d+) (%-?%d+)$")
      if a then
        arm_back(tr, tonumber(a))
        reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", tonumber(inp))
        reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", tonumber(m))
      end
      reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowAudition", "", true)
      local fx = cp_find(tr)
      if fx then reaper.TrackFX_SetEnabled(tr, fx, true) end
    end
  end
end
local function au_off()
  if AU.notes then
    for _, p in ipairs(AU.notes) do reaper.StuffMIDIMessage(0, 0x80 + (AU.ch or 0), p, 0) end
    AU.ch = nil
    AU.notes = nil
    AU.rt = reaper.time_precise() + 0.25
  end
end
local function au_on(take, ch, root)
  au_off()
  if reaper.GetPlayState() & 4 == 4 then return end -- felvétel közben nem
  local tr = take and reaper.GetMediaItemTake_Track(take)
  if not tr then return end
  if AU.tr and AU.tr ~= tr then au_restore() end
  if not AU.tr then
    AU.tr = tr
    AU.arm = reaper.GetMediaTrackInfo_Value(tr, "I_RECARM")
    AU.inp = reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT")
    AU.mon = reaper.GetMediaTrackInfo_Value(tr, "I_RECMON")
    reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", VKB_IN)
    reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
    set_arm(tr, 1)
    local cp = cp_find(tr)
    if cp and reaper.TrackFX_GetEnabled(tr, cp) then reaper.TrackFX_SetEnabled(tr, cp, false); AU.cp = cp end
    au_save(tr)
  end
  local sid = step_id()
  if sid and not AU.step and reaper.GetToggleCommandStateEx(32060, sid) == 1 and MB.ed then
    reaper.MIDIEditor_OnCommand(MB.ed, sid)
    AU.step, AU.ed = sid, MB.ed
  end
  AU.rt = nil
  AU.notes = {}
  for _, p in ipairs(C.tones(ch)) do
    local pp = p - ch.root + root
    if pp <= 127 then AU.notes[#AU.notes + 1] = pp; reaper.StuffMIDIMessage(0, 0x90, pp, 96) end
  end
end
function C.audition_release() au_off(); au_restore() end
-- a step recording ("use all MIDI inputs for step recording") alapból kikapcsolva: REAPER-indításonként egyszer,
-- az első megnyitott MIDI-szerkesztőnél kikapcsoljuk; ha utána kézzel bekapcsolod, úgy marad
function C.step_rec_off_once()
  if C.srec_done then return end
  local ed = reaper.MIDIEditor_GetActive()
  if not ed then return end
  C.srec_done = true
  local sid = step_id()
  if sid and reaper.GetToggleCommandStateEx(32060, sid) == 1 then reaper.MIDIEditor_OnCommand(ed, sid) end
end
-- előhallgatás tetszőleges hangokkal (a step sequencer használja): ugyanaz a módszer, mint az akkordoknál
function C.audition_pitches(take, pitches, vel, chn)
  au_off()
  if reaper.GetPlayState() & 4 == 4 then return end
  local tr = take and reaper.GetMediaItemTake_Track(take)
  if not tr then return end
  if AU.tr and AU.tr ~= tr then au_restore() end
  if not AU.tr then
    AU.tr = tr
    AU.arm = reaper.GetMediaTrackInfo_Value(tr, "I_RECARM")
    AU.inp = reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT")
    AU.mon = reaper.GetMediaTrackInfo_Value(tr, "I_RECMON")
    reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", VKB_IN)
    reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
    set_arm(tr, 1)
    local cp = cp_find(tr)
    if cp and reaper.TrackFX_GetEnabled(tr, cp) then reaper.TrackFX_SetEnabled(tr, cp, false); AU.cp = cp end
    au_save(tr)
  end
  local ed = reaper.MIDIEditor_GetActive()
  local sid = step_id()
  if sid and not AU.step and ed and reaper.GetToggleCommandStateEx(32060, sid) == 1 then
    reaper.MIDIEditor_OnCommand(ed, sid)
    AU.step, AU.ed = sid, ed
  end
  AU.rt = nil
  AU.notes = {}
  local c = (chn or 0) & 15
  AU.ch = c
  for _, p in ipairs(pitches) do
    AU.notes[#AU.notes + 1] = p
    reaper.StuffMIDIMessage(0, 0x90 + c, p, vel or 100)
  end
end
function C.audition_off() au_off() end
-- az előhallgatás utáni visszaállítás akkor is, ha az akkorddoboz ki van kapcsolva
function C.audition_tick()
  local now = reaper.time_precise()
  if AU.rt and now > AU.rt then au_restore()
  elseif AU.tr and not AU.notes and not AU.rt then AU.rt = now + 0.25    -- nincs szóló hang, de nem állt vissza
  elseif AU.tr and AU.t0 and now - AU.t0 > 20 then au_off(); au_restore() end   -- végső biztosíték
end
local function au_root(ch) local r = 60 + ch.root % 12; if r > 66 then r = r - 12 end return r end

-- a REAPER nincs elöl: előhallgatás és súgóbuborék le, egérkezelés szünetel
function C.box_idle()
  if AU.notes then au_off() end
  if AU.rt and reaper.time_precise() > AU.rt then au_restore() end
  if MB.tip then tip("") end
  if MB.drag then MB.drag = nil end
  MB.btn = nil
  if MB.icpt then icpt(false) end
end

function C.box_tick()
  if AU.rt and reaper.time_precise() > AU.rt then au_restore() end
  if not (reaper.JS_Composite and reaper.JS_LICE_CreateBitmap) or not C.box_enabled() then
    if MB.bm then C.box_release() end
    return
  end
  local ed = reaper.MIDIEditor_GetActive()
  if not ed then if MB.bm then C.box_release() end return end
  if ed ~= MB.ed then
    C.box_release()
    MB.ed = ed
    MB.pane = reaper.JS_Window_FindChildByID(ed, 1003)
    MB.view = reaper.JS_Window_FindChildByID(ed, 1001)
  end
  if not MB.pane then return end
  local _, pw = reaper.JS_Window_GetClientSize(MB.pane)
  if pw ~= MB.pw then
    local was_open = MB.popen
    pal_close()
    MB.pw = pw
    local pane1, ebw, bm_m, bp, bx, by, bh = geom()
    local sc = pw / pane1
    MB.sc = sc
    MB.w = math.ceil(ebw * sc) * 2 + math.floor(bm_m * sc)
    MB.h = math.floor(bh * sc)
    MB.bw = MB.h
    MB.x = math.floor(bx * sc)
    MB.y = math.floor(by * sc)
    local maxh = MB.h - math.floor(bp * sc) + (IS_MAC and 2 or 0)
    MB.fs = 1
    for i = 1, 100 do
      local _, fh = measure(i, "F")
      if fh > maxh then break end
      MB.fs = i
    end
    if MB.bm then reaper.JS_Composite_Unlink(MB.pane, MB.bm, true); reaper.JS_LICE_DestroyBitmap(MB.bm) end
    if MB.font then reaper.JS_LICE_DestroyFont(MB.font) end
    MB.bm = reaper.JS_LICE_CreateBitmap(true, MB.w, MB.h)
    MB.font = reaper.JS_LICE_CreateFont()
    local gdi = reaper.JS_GDI_CreateFont(MB.fs, 0, 0, 0, 0, 0, "Arial")
    reaper.JS_LICE_SetFontFromGDI(MB.font, gdi, "")
    reaper.JS_GDI_DeleteObject(gdi)
    reaper.JS_Composite(MB.pane, MB.x, MB.y, MB.w, MB.h, MB.bm, 0, 0, MB.w, MB.h)
    reaper.JS_Composite_Delay(MB.pane, 0.03, 0.03, 2)
    MB.last = nil
    MB.popen = was_open
  end

  -- egér
  local mx, my = reaper.GetMousePosition()
  local wnd = reaper.JS_Window_FromPoint(mx, my)
  local cx, cy = reaper.JS_Window_ScreenToClient(MB.pane, mx, my)
  local in_pane = wnd == MB.pane
  local over_box = in_pane and cx >= MB.x and cy >= MB.y and cx < MB.x + MB.w - MB.bw - 1 and cy < MB.y + MB.h
  local over_btn = in_pane and cx >= MB.x + MB.w - MB.bw and cy >= MB.y and cx < MB.x + MB.w and cy < MB.y + MB.h
  local cell, over_pal, rtype, rcol = nil, false, nil, nil
  if MB.popen then
    local kn = C.key.pc .. tostring(C.key.minor)
    if kn ~= MB.palk then MB.palk, MB.pal = kn, C.palette() end
    MB.rows = pal_rows()
    if in_pane then cell, over_pal, rtype, rcol = pal_cell(cx, cy) end
  end
  -- a doboz, a gomb és a panel fölött a kattintást mi kapjuk (a REAPER nem): így egy kattintás elég
  icpt(over_box or over_btn or (MB.popen and (over_pal or MB.drag ~= nil)) or false)
  local btn = reaper.JS_Mouse_GetState(1) & 1 == 1
  local press = btn and not MB.btn
  local release = MB.btn and not btn
  -- egy gyors koppintás (trackpad) rövidebb lehet egy ütemnél: az elfogott kattintás-üzenet a biztos jel
  if MB.icpt and reaper.JS_WindowMessage_Peek then
    MB.pt = MB.pt or {}
    local seen = false
    for _, msg in ipairs({ "WM_LBUTTONDOWN", "WM_LBUTTONDBLCLK" }) do
      local ok, _, t = reaper.JS_WindowMessage_Peek(MB.pane, msg)
      if ok then
        if MB.pt[msg] == nil then MB.pt[msg] = t
        elseif t ~= MB.pt[msg] then MB.pt[msg] = t; seen = true end
      end
    end
    local now = reaper.time_precise()
    if press then MB.pt_t = now
    elseif seen and not (MB.pt_t and now - MB.pt_t < 0.15) then press = true; MB.pt_t = now end
  elseif not MB.icpt then
    MB.pt = nil
  end
  MB.btn = btn

  if press then
    if over_box then
      tip("")
      C.menu()
      if reaper.ValidatePtr(MB.ed, "HWND*") then reaper.JS_Window_SetFocus(MB.ed) end
      MB.last, MB.plast = nil, nil
      C.inmap, C.incnt = {}, 0
      return
    elseif over_btn then
      if MB.popen then pal_close()
      else
        MB.popen = true
        MB.tab = ((MB.nnotes or 0) == 0 and not C.key_fixed()) and "all" or "key"
        MB.aroot = MB.aroot or C.key.pc
      end
      MB.last = nil
    elseif rtype == "tabs" then
      MB.tab = rcol == 1 and "key" or "all"
      MB.plast = nil
    elseif rtype == "sel" then
      tip("")
      if MB.tab == "all" then root_menu() else key_menu() end
      if reaper.ValidatePtr(MB.ed, "HWND*") then reaper.JS_Window_SetFocus(MB.ed) end
      MB.plast, MB.t = nil, nil
      return
    elseif rtype == "play" then
      local tr = ed_track()
      if rcol == 1 then C.chordplay_toggle(tr)
      elseif tr and cp_find(tr) then C.chordplay_set_sevenths(tr, not C.chordplay_sevenths(tr)) end
      MB.plast = nil
    elseif cell then
      MB.au_until = nil
      MB.drag = { ch = cell, x = mx, y = my, t0 = reaper.time_precise() }
      au_on(reaper.MIDIEditor_GetTake(MB.ed), cell, au_root(cell))
    end
  end
  if MB.drag then
    local d = MB.drag
    if btn then
      if math.abs(mx - d.x) + math.abs(my - d.y) > 6 then d.moved = true end
      if wnd ~= MB.pane then d.left = true end
      if d.moved then
        local ok = MB.view and wnd == MB.view
        tip(C.name(d.ch) .. (ok and "  ↓ release to insert" or "  → drag into the note area"), mx + 14, my + 18)
      end
    end
    if release or not btn then
      -- rövid koppintás: a hang még egy kicsit szól (különben csak egy pattanás lenne)
      if not d.moved and reaper.time_precise() - (d.t0 or 0) < 0.35 then MB.au_until = (d.t0 or 0) + 0.45
      else au_off() end
      tip("")
      MB.drag = nil
      if d.moved and d.left and MB.view and wnd == MB.view then drop_chord(MB.ed, d.ch) end
      MB.t, MB.plast = nil, nil
    end
  end

  -- mit mutasson
  local now = reaper.time_precise()
  if MB.au_until and now > MB.au_until and not MB.drag then MB.au_until = nil; au_off() end
  local name, mode = "", "edit"
  if opt("input", true) then
    local ic = C.input_chord()
    if ic then MB.in_name, MB.in_ch, MB.in_t = C.name(ic), ic, now end
    if MB.in_t and now - MB.in_t < C.IN_HOLD then name, mode = MB.in_name, "input"; MB.cur_ch = MB.in_ch end
  end
  if mode ~= "input" and (not MB.t or now - MB.t > 0.05) then
    MB.t = now
    local notes, nkey = editor_notes(ed)
    MB.nnotes = #notes
    if nkey ~= MB.kkey then
      MB.kkey = nkey
      local f = C.key_fixed()
      if f then C.key = f elseif #notes > 0 then C.detect_key(notes) end
    end
    local sel = {}
    for _, n in ipairs(notes) do if n.sel then sel[#sel + 1] = { pitch = n.pitch } end end
    local cur
    if #sel > 0 then
      cur = C.build(sel)
      name, mode = cur and C.name(cur) or "?", "sel"
    else
      local playing = reaper.GetPlayState() & 1 == 1
      local pos = (playing and reaper.GetPlayPosition() or reaper.GetCursorPosition()) + 0.0001
      local qn = reaper.TimeMap_timeToQN(pos)
      local ok = nkey .. "|" .. reaper.GetExtState(EXT, "chord_single") .. reaper.GetExtState(EXT, "chord_compact")
      if ok ~= MB.ckey then MB.ckey, MB.clist = ok, C.chords(notes) end
      for _, ch in ipairs(MB.clist) do
        if ch.sqn > qn + 1e-6 then break end
        if qn <= ch.eqn + 1e-6 or not playing then cur = ch end
      end
      name, mode = cur and C.name(cur) or "", playing and "play" or "edit"
      -- a szerkesztőben itt nincs akkord: a legutóbb lefogott (még be nem írt) harmónia marad kint
      if not cur and MB.in_name and opt("input", true) then name, mode, cur = MB.in_name, "input", MB.in_ch end
    end
    MB.cname, MB.cmode, MB.cur_ch = name, mode, cur
  elseif mode ~= "input" then
    name, mode = MB.cname or "", MB.cmode or "edit"
  end
  local acc = C.acc_mode() .. (use_sharps() and "#" or "b")
  local key = name .. "|" .. mode .. "|" .. tostring(MB.popen) .. acc
  if key ~= MB.last then MB.last = key; draw(name, mode) end

  -- harmóniák panel
  if not MB.cpt or now - MB.cpt > 0.5 then
    MB.cpt = now
    local tr = ed_track()
    if tr then cp_sync(tr) end
  end
  if MB.popen then
    local kn = C.key.pc .. tostring(C.key.minor)
    if kn ~= MB.palk then MB.palk, MB.pal = kn, C.palette() end
    MB.rows = pal_rows()
    local tr = ed_track()
    MB.hrow = rtype
    MB.phov = (not MB.drag) and cell or (MB.drag and MB.drag.ch)
    local pk = C.key_name() .. acc .. tostring(MB.phov and C.name(MB.phov)) .. tostring(MB.cur_ch and (MB.cur_ch.root % 12 .. MB.cur_ch.key))
      .. reaper.GetExtState(EXT, "chord_compact") .. reaper.GetExtState(EXT, "chord_major")
      .. tostring(MB.tab) .. tostring(MB.aroot) .. tostring(rtype) .. tostring(C.key_fixed() ~= nil)
      .. tostring(tr and C.chordplay_on(tr)) .. tostring(tr and C.chordplay_sevenths(tr))
    if pk ~= MB.plast then MB.plast = pk; pal_draw() end
  end

  -- súgóbuborék: kiírt harmónia
  if not MB.drag then
    if over_box and MB.cur_ch then tip(C.long_name(MB.cur_ch))
    elseif over_box then tip("Chord box – click for options")
    elseif over_btn then tip(MB.popen and "Hide the harmonies" or "Harmonies in the key – drag one into the editor")
    elseif cell then tip(C.long_name(cell) .. "\nClick to listen, drag into the note area to insert")
    elseif rtype == "tabs" then tip("IN KEY: the chords of the key  ·  ALL: every chord type on one root")
    elseif rtype == "sel" then tip(MB.tab == "all" and "Click to choose the root" or ((C.key_fixed() and "Key chosen by you." or "Key found from the notes in the editor.") .. " Click to choose a key."))
    elseif rtype == "play" and rcol == 1 then tip("Chord keys: one key on your MIDI keyboard (or the virtual keyboard)\nplays a chord of the key on this track. Turning it on arms the track.")
    elseif rtype == "play" then tip("Chord keys play triads or seventh chords")
    elseif MB.tip then tip("") end
  end
end
return C
