-- backing_lib.lua – IYLAV: writes a bass and a keys part to any drum groove (Backing Track player / maker).
-- Pure Lua, no REAPER calls: tools/sim/backing_test.lua runs it offline.
--   1. read the drum groove (MIDI), find its grid (straight 16ths or triplets) and its steadiest bars;
--   2. rhythm: the bass plays with the drummer's bass drum, its ghost notes sit where his soft snare notes are, the keys
--      leave room for the snare; every note takes over his distance from the grid (his feel) and part of his dynamics;
--   3. harmony: a progression in the chosen key; the bass leads into the next chord, the keys move by the shortest way.
-- Everything is IYLAV's own rules – no recorded or copied lines.
local B = {}

-- ---------------------------------------------------------------- MIDI file
function B.parse_midi(s)
  if s:sub(1, 4) ~= "MThd" then return nil, "not a MIDI file" end
  local ntrk, div = string.unpack(">I2I2", s, 11)
  local p, out, bpm, num, den = 15, {}, 120, 4, 4
  for _ = 1, ntrk do
    if s:sub(p, p + 3) ~= "MTrk" then break end
    local len = string.unpack(">I4", s, p + 4)
    local i, e, t, st = p + 8, p + 8 + len, 0, 0
    local function var() local v = 0; while true do local b = s:byte(i); i = i + 1; v = v * 128 + b % 128; if b < 128 then return v end end end
    while i < e do
      t = t + var()
      local b = s:byte(i)
      if b >= 128 then st = b; i = i + 1 end
      if st == 0xFF then
        local ty = s:byte(i); i = i + 1; local l = var()
        if ty == 0x51 then local a, c, d = s:byte(i, i + 2); bpm = 60000000 / (a * 65536 + c * 256 + d)
        elseif ty == 0x58 then num, den = s:byte(i), 2 ^ s:byte(i + 1) end
        i = i + l
      elseif st == 0xF0 or st == 0xF7 then local l = var(); i = i + l
      else
        local h = st & 0xF0
        if h == 0xC0 or h == 0xD0 then i = i + 1
        else
          local a, v = s:byte(i, i + 1); i = i + 2
          if h == 0x90 and v > 0 then out[#out + 1] = { t / div, a, v } end
        end
      end
    end
    p = e
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  return { notes = out, bpm = bpm, num = num, den = math.floor(den) }
end
function B.read(path)
  local f = io.open(path, "rb"); if not f then return nil, "cannot open " .. tostring(path) end
  local s = f:read("a"); f:close(); return B.parse_midi(s)
end

-- ---------------------------------------------------------------- the drummer
local KICK = { [35] = true, [36] = true }
local SNARE = { [37] = true, [38] = true, [40] = true }
local HAT = { [42] = true, [44] = true, [46] = true, [51] = true, [53] = true, [59] = true }
-- nb = wanted number of bars; returns the loop: notes from bar 1, kicks / snares / ghosts per step, feel per step
-- name = the file's name: a shuffle / swing is played in triplets, whatever the statistics say
function B.analyse(d, nb, name)
  if not d or #d.notes == 0 then return nil, "empty groove" end
  local function err(S)
    local q, e = 4 / S, 0
    for _, n in ipairs(d.notes) do local x = n[1] / q; e = e + math.abs(x - math.floor(x + 0.5)) * q end
    return e / #d.notes
  end
  -- a triplet grid only when it fits clearly better (its steps are wider, so chance favours the finer grid)
  local nm = (name or ""):lower()
  local S = ((nm:find("shuffle") or nm:find("swing")) and err(12) < 0.075 or err(12) < err(16) * 0.92) and 12 or 16
  local q = 4 / S
  local nbars = math.max(1, math.floor(d.notes[#d.notes][1] / 4 + 0.9))
  local bars = {}
  for b = 0, nbars - 1 do bars[b] = { on = {}, n = 0, notes = {} } end
  for _, n in ipairs(d.notes) do
    local s = math.floor(n[1] / q + 0.5); local b = s // S
    if bars[b] then
      local k = (KICK[n[2]] and "k" or SNARE[n[2]] and (n[3] < 45 and "g" or "s") or HAT[n[2]] and "h" or "t") .. (s % S)
      if not bars[b].on[k] then bars[b].on[k] = true; bars[b].n = bars[b].n + 1 end
      bars[b].notes[#bars[b].notes + 1] = { n[1] - b * 4, n[2], n[3], s % S }
    end
  end
  local function sim(a, b)
    local c = 0; for k in pairs(a.on) do if b.on[k] then c = c + 1 end end
    return c / math.max(1, a.n + b.n - c)
  end
  -- the steadiest run of bars: like each other and like the whole take, no fills (toms), no empty bars
  local avg = {}
  for b = 0, nbars - 1 do
    local s, c = 0, 0
    for o = math.max(0, b - 16), math.min(nbars - 1, b + 16) do if o ~= b then s = s + sim(bars[b], bars[o]); c = c + 1 end end
    local toms = 0; for k in pairs(bars[b].on) do if k:sub(1, 1) == "t" then toms = toms + 1 end end
    avg[b] = (c > 0 and s / c or 1) - 0.04 * toms - (bars[b].n < 4 and 1 or 0)
  end
  local n = 1; for _, c in ipairs({ 8, 4, 2, 1 }) do if c <= nb and c <= nbars then n = c; break end end
  local best, b0 = -99, 0
  for b = 0, nbars - n do local s = 0; for o = b, b + n - 1 do s = s + avg[o] end; if s > best then best, b0 = s, b end end
  local A = { S = S, bars = n, from = b0, bpm = d.bpm, kick = {}, snare = {}, ghost = {}, notes = {}, feel = {}, vel = {}, steady = best / n }
  local cls, all = {}, {}
  for b = 0, n - 1 do
    A.kick[b], A.snare[b], A.ghost[b] = {}, {}, {}
    for _, x in ipairs(bars[b0 + b].notes) do
      local s = x[4]
      A.notes[#A.notes + 1] = { math.max(0, b * 4 + x[1]), x[2], x[3] }
      local off = x[1] - s * q
      if KICK[x[2]] then A.kick[b][s] = x[3]; A.feel[b * S + s] = off
      elseif SNARE[x[2]] then
        if x[3] < 45 then A.ghost[b][s] = x[3] else A.snare[b][s] = x[3] end
        A.feel[b * S + s] = A.feel[b * S + s] or off
      end
      local c = s % (S // 4); cls[c] = cls[c] or {}; cls[c][#cls[c] + 1] = off; all[#all + 1] = off
    end
  end
  table.sort(A.notes, function(a, b) return a[1] < b[1] end)
  local function med(t) if not t or #t == 0 then return 0 end table.sort(t); return t[#t // 2 + 1] end
  local m = med(all)
  for c = 0, S // 4 - 1 do A.vel[c] = cls[c] and med(cls[c]) or m end      -- usual distance of each part of the beat
  -- how much of the eighths the hi-hat / ride plays, and where the backbeat is
  local h8, back = 0, 0
  for b = 0, n - 1 do
    for s = 0, S - 1 do if bars[b0 + b].on["h" .. s] then h8 = h8 + 1 end end
    if A.snare[b][S // 4] or A.snare[b][3 * S // 4] then back = back + 1 end
  end
  A.hats, A.backbeat = h8 / n, back / n
  return A
end
-- where step s of bar b is really played (quarter notes from the start of the loop)
function B.at(A, b, s)
  local lb, S = b % A.bars, A.S
  while s >= S do s = s - S; b = b + 1; lb = b % A.bars end
  local o = A.feel[lb * S + s] or A.vel[s % (S // 4)] or 0
  return math.max(0, b * 4 + s * 4 / S + math.max(-0.09, math.min(0.09, o)))
end

-- ---------------------------------------------------------------- harmony
local DEG = { I = 0, II = 2, III = 4, IV = 5, V = 7, VI = 9, VII = 11 }
local Q = {                                                                -- intervals: triad, colour notes for richer styles
  maj = { 0, 4, 7 }, min = { 0, 3, 7 }, ["7"] = { 0, 4, 7, 10 }, m7 = { 0, 3, 7, 10 }, maj7 = { 0, 4, 7, 11 }, dim = { 0, 3, 6 },
  m7b5 = { 0, 3, 6, 10 }, sus4 = { 0, 5, 7 }, ["9"] = { 0, 4, 7, 10, 14 }, m9 = { 0, 3, 7, 10, 14 }, maj9 = { 0, 4, 7, 11, 14 }, ["6"] = { 0, 4, 7, 9 },
}
B.Q = Q
-- "I bVII IV/V ii7 Vsus4": one word = one bar, "/" splits a bar into halves; small letters = minor
function B.parse_prog(txt, key)
  local bars = {}
  for w in txt:gmatch("%S+") do
    local bar = {}
    for c in w:gmatch("[^/]+") do
      local acc, r, suf = c:match("^([b#]?)([IViv]+)(.*)$")
      local d = r and DEG[r:upper()]
      if not d then return nil, "unknown chord: " .. c end
      local minor = r == r:lower()
      local ql = suf == "" and (minor and "min" or "maj") or minor and ({ ["7"] = "m7", ["9"] = "m9", b5 = "dim", ["7b5"] = "m7b5" })[suf] or suf
      if not Q[ql] then return nil, "unknown chord: " .. c end
      bar[#bar + 1] = { root = (key + d + (acc == "b" and -1 or acc == "#" and 1 or 0)) % 12, q = ql }
    end
    bars[#bars + 1] = bar
  end
  if #bars == 0 then return nil, "empty progression" end
  return bars
end
-- a chord by its name ("F#m7", "Bb", "Asus4") as a step of the key; nil = not a chord name
function B.to_roman(n, key)
  local l, a, suf = n:match("^%s*([A-G])([b#]?)(.-)%s*$"); if not l then return nil end
  local r = (({ C = 0, D = 2, E = 4, F = 5, G = 7, A = 9, B = 11 })[l] + (a == "#" and 1 or a == "b" and -1 or 0) - key) % 12
  local d = ({ [0] = "I", "bII", "II", "bIII", "III", "IV", "#IV", "V", "bVI", "VI", "bVII", "VII" })[r]
  if suf == "dim" then return d:gsub("[IV]+", string.lower) .. "b5" end
  if suf == "m" or suf:match("^m%d") or suf == "min" then return (d:gsub("[IV]+", string.lower)) .. (suf:match("^m(%d.*)$") or "") end
  return d .. suf
end
local NAMES = { [0] = "C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" }
B.NAMES = NAMES
local QN = { maj = "", min = "m", dim = "dim" }
function B.chord_name(c) return NAMES[c.root] .. (QN[c.q] or c.q) end

-- progressions: name, chords, major / minor
B.PROGS = {
  { "I – V – vi – IV", "I V vi IV", "maj" }, { "I – IV – V – IV", "I IV V IV", "maj" }, { "I – bVII – IV – I", "I bVII IV I", "maj" },
  { "I – vi – IV – V", "I vi IV V", "maj" }, { "vi – IV – I – V", "vi IV I V", "maj" }, { "ii – V – I", "ii7 V7 Imaj7 Imaj7", "maj" },
  { "I – vi – ii – V", "Imaj7 vi7 ii7 V7", "maj" }, { "One chord (I7)", "I7 I7 I7 I7", "maj" }, { "I7 – IV7", "I7 I7 IV7 IV7", "maj" },
  { "12-bar blues", "I7 IV7 I7 I7 IV7 IV7 I7 I7 V7 IV7 I7 V7", "maj" },
  { "i – bVII – bVI – bVII", "i bVII bVI bVII", "min" }, { "i – bVI – bIII – bVII", "i bVI bIII bVII", "min" }, { "i – iv – V – i", "i iv V7 i", "min" },
  { "i – bVII – bVI – V", "i bVII bVI V7", "min" }, { "i7 – IV7 (Dorian)", "i7 i7 IV7 IV7", "min" }, { "One chord (i7)", "i7 i7 i7 i7", "min" },
  { "ii – V – i", "ii7b5 V7 i7 i7", "min" }, { "Minor blues", "i7 i7 i7 i7 iv7 iv7 i7 i7 bVI7 V7 i7 V7", "min" },
}

-- ---------------------------------------------------------------- styles
-- bass / keys = the rule set, inst = IYLAV – Keys instrument (0 piano, 1 e-piano, 2 organ, 3 clav), bass_inst = 0 DARK / 1 GROWL,
-- rich = colour notes in the chords, ghost = share of the drummer's ghost notes the bass answers, prog = defaults (major, minor)
B.STYLES = {
  Rock = { bass = "rock", keys = "rock", inst = 0, bass_inst = 1, ghost = 0.25, prog = { 2, 11 } },
  Punk = { bass = "eighths", keys = "rock", inst = 2, bass_inst = 1, ghost = 0, prog = { 1, 12 } },
  Pop = { bass = "lock", keys = "pop", inst = 0, bass_inst = 0, ghost = 0.15, prog = { 1, 12 } },
  Funk = { bass = "funk", keys = "funk", inst = 3, bass_inst = 1, rich = true, ghost = 0.7, prog = { 8, 15 } },
  Soul = { bass = "soul", keys = "soul", inst = 1, bass_inst = 0, rich = true, ghost = 0.4, prog = { 7, 15 } },
  Gospel = { bass = "soul", keys = "sustain", inst = 2, bass_inst = 0, rich = true, ghost = 0.3, prog = { 7, 13 } },
  ["Hip-Hop"] = { bass = "sparse", keys = "sustain", inst = 1, bass_inst = 0, rich = true, ghost = 0.2, prog = { 7, 16 } },
  Blues = { bass = "boogie", keys = "blues", inst = 2, bass_inst = 0, rich = true, ghost = 0.2, prog = { 10, 18 } },
  Jazz = { bass = "walk", keys = "jazz", inst = 0, bass_inst = 0, rich = true, ghost = 0, prog = { 7, 17 } },
  Latin = { bass = "tumbao", keys = "latin", inst = 0, bass_inst = 0, rich = true, ghost = 0, prog = { 6, 13 } },
  ["Afro-Cuban"] = { bass = "tumbao", keys = "latin", inst = 0, bass_inst = 0, ghost = 0, prog = { 2, 13 } },
  Reggae = { bass = "reggae", keys = "skank", inst = 2, bass_inst = 0, ghost = 0, prog = { 2, 11 } },
  Country = { bass = "two", keys = "chick", inst = 0, bass_inst = 0, ghost = 0, prog = { 2, 12 } },
  Dance = { bass = "disco", keys = "off", inst = 1, bass_inst = 1, rich = true, ghost = 0, prog = { 5, 12 } },
  ["New Orleans"] = { bass = "soul", keys = "blues", inst = 0, bass_inst = 0, rich = true, ghost = 0.3, prog = { 9, 13 } },
  Afrobeat = { bass = "soul", keys = "funk", inst = 2, bass_inst = 0, rich = true, ghost = 0.2, prog = { 8, 16 } },
  Highlife = { bass = "soul", keys = "off", inst = 0, bass_inst = 0, ghost = 0, prog = { 2, 12 } },
  ["Middle Eastern"] = { bass = "sparse", keys = "sustain", inst = 2, bass_inst = 0, ghost = 0, prog = { 2, 14 } },
}
function B.style(folder, file)
  local st = B.STYLES[folder] or B.STYLES.Rock
  local f = (file or ""):lower()
  if f:find("bossa") or f:find("samba") then return setmetatable({ bass = "bossa", keys = "latin", inst = 1 }, { __index = st }) end
  if f:find("half") then return setmetatable({ bass = "sparse" }, { __index = st }) end
  return st
end

local function rnd(seed)                                                   -- small repeatable generator: same settings = same track
  local x = (seed * 7919 + 104729) % 2147483647
  return function() x = (x * 48271) % 2147483647; return x / 2147483647 end
end

-- ---------------------------------------------------------------- bass
local function low(root) local n = 24 + root; return n < 28 and n + 12 or n end       -- E1 … D#2
local function near(pc, ref) local n = ref - ((ref - pc) % 12); return (ref - n) > 6 and n + 12 or n end
local function approach(r, nx, u)                                          -- the note that leads into the next root
  local t = near(nx, r); if t < 28 then t = t + 12 end
  if u < 0.45 then return t - 1 elseif u < 0.75 then return t + (t - 2 < 28 and 2 or -2) else return t + 1 end
end
-- one bar -> list of { step, pitch, length in steps, technique (n s g h) }
local function bass_bar(A, st, lb, ch, half, nx, U, last)
  local S, k = A.S, st.bass
  local B4, out = S // 4, {}
  local r, q = low(ch.root), Q[ch.q]
  local r2 = half and low(half.root) or r
  local third, fifth = q[2], q[3]
  local sev = q[4] and q[4] < 12 and q[4] or (third == 3 and 10 or 9)
  if fifth + r > 45 then fifth = fifth - 12 end
  local function R(s) return s >= S // 2 and r2 or r end
  local function add(s, p, l, t) out[#out + 1] = { s, p, l, t or "n" } end
  local kicks = {}
  for s = 0, S - 1 do if A.kick[lb][s] then kicks[#kicks + 1] = s end end
  if k == "boogie" then
    local iv = last and { 0, third, 5, 6 } or ({ { 0, third, 7, 9 }, { 10, 9, 7, third } })[(lb % 2) + 1]
    for i = 0, 3 do
      local s, p = i * B4, R(i * B4) + iv[i + 1]
      if last and i == 3 then p = approach(r2, nx.root, U()) end
      add(s, p, B4 - 1); if S == 12 then add(s + 2, p, 1, (i == 1 or i == 3) and U() < 0.5 and "g" or "s") elseif U() < 0.6 then add(s + 2, p, 1, "s") end
    end
    return out
  elseif k == "walk" then
    local p2 = U() < 0.5 and third or fifth
    add(0, r, B4); add(B4, r + p2, B4)
    add(2 * B4, half and r2 or r + (p2 == third and fifth or (U() < 0.5 and 12 or sev)), B4); add(3 * B4, approach(r2, nx.root, U()), B4)
    if S == 12 and U() < 0.3 then add(B4 + 2, r + p2, 1, "s") end
    return out
  elseif k == "tumbao" or k == "bossa" then
    local a = S == 16 and { 0, 6, 8, 14 } or { 0, 5, 6, 11 }
    if k == "bossa" then add(a[1], r, a[2]); add(a[2], r + fifth, 2, "s"); add(a[3], r2 + (half and 0 or fifth), a[4] - a[3]); add(a[4], half and r2 or r, 2, "s")
    else
      if lb % 2 == 0 then add(0, r, a[2] - 1) end
      add(a[2], r2 + fifth, 3 * B4 - a[2]); add(3 * B4, near(nx.root, r) < 28 and near(nx.root, r) + 12 or near(nx.root, r), B4)
    end
    return out
  elseif k == "two" then
    add(0, r, B4 + 1); add(2 * B4, half and r2 or r + fifth, B4 + 1)
    if last or U() < 0.3 then local t = approach(r2, nx.root, U()); add(3 * B4, r2 + third, B4 // 2, "s"); add(3 * B4 + B4 // 2, t, B4 // 2, "s") end
    return out
  elseif k == "disco" then
    for i = 0, 3 do
      local s = i * B4; add(s, R(s), B4 // 2); add(s + (S == 12 and 2 or 2), R(s) + 12, 1, "s")
    end
    if last then out[#out][2] = approach(r2, nx.root, U()); out[#out][4] = "n" end
    return out
  elseif k == "eighths" or (k == "rock" and A.bpm >= 118 and S == 16) then
    for s = 0, S - 1, S == 16 and 2 or 3 do add(s, R(s), S == 16 and 2 or 3) end
    if S == 16 and (last or U() < 0.35) then out[8][2] = approach(r2, nx.root, U()); if last then out[7][2] = r2 + fifth end end
    return out
  end
  -- the styles that play with the bass drum
  if k == "reggae" then
    -- the drummer's one is free: rest there when he leaves it out
    if #kicks < 2 then kicks = S == 16 and { 4, 6, 8, 12 } or { 3, 5, 6, 9 } end
    if #kicks < 3 then
      local add_ = S == 16 and { 6, 10, 12, 14 } or { 5, 8, 9, 11 }
      for _, s in ipairs(add_) do if #kicks < 4 and not A.kick[lb][s] and U() < 0.8 then kicks[#kicks + 1] = s end end
      table.sort(kicks)
    end
  elseif not A.kick[lb][0] then table.insert(kicks, 1, 0) end
  if k == "sparse" then
    local t = {}; for _, s in ipairs(kicks) do if #t == 0 or s - t[#t] >= B4 // 2 then t[#t + 1] = s end end; kicks = t
  end
  while #kicks > (k == "funk" and 8 or 6) do                               -- a very busy foot: the weakest hits stay with the drummer
    local w, wi = 999, nil
    for i, s in ipairs(kicks) do if s % B4 ~= 0 and (A.kick[lb][s] or 0) < w then w, wi = A.kick[lb][s] or 0, i end end
    if not wi then break end; table.remove(kicks, wi)
  end
  if #kicks < 3 and k ~= "sparse" and k ~= "reggae" then                   -- a very quiet one: a pick-up of our own
    local s = S == 16 and (U() < 0.5 and 10 or 14) or 8
    if not A.kick[lb][s] then kicks[#kicks + 1] = s; table.sort(kicks) end
  end
  for i, s in ipairs(kicks) do
    local nxs = kicks[i + 1] or S
    local p, t, u = R(s), "n", U()
    local strong = s % (S // 2) == 0
    if i > 1 and not strong then
      if k == "funk" then
        if u < 0.32 then p = p + 12; t = "s" elseif u < 0.5 then p = p + sev; t = "s" elseif u < 0.62 then p = p + fifth end
      elseif k == "soul" then if u < 0.25 then p = p + fifth elseif u < 0.42 then p = p + sev elseif u < 0.52 then p = p + 12; t = "s" end
      elseif k == "reggae" then if u < 0.3 then p = p + third elseif u < 0.6 then p = p + fifth end
      elseif k == "sparse" then if u < 0.25 then p = p + fifth end
      else if u < 0.18 then p = p + fifth elseif u < 0.28 then p = p + 12 end end
    end
    local lead = i == #kicks and i > 1 and s >= S * 5 // 8 and nx.root ~= (half or ch).root
    if lead and (last or U() < 0.6) then p = approach(R(s), nx.root, U()); t = "n" end
    -- let the snare speak: a long note stops at the next backbeat
    local len = nxs - s
    if k ~= "sparse" and k ~= "reggae" then for z = s + 2, nxs - 1 do if A.snare[lb][z] and z % B4 == 0 then len = math.min(len, z - s); break end end end
    if k == "funk" and len > B4 then len = B4 end
    add(s, p, math.max(1, len), t)
  end
  if last and k ~= "sparse" and k ~= "reggae" and out[#out][1] <= S - (S == 16 and 4 or 3) then   -- end of the phrase: walk into the next one
    local t = approach(r2, nx.root, U()); local s = S - (S == 16 and 2 or 1)
    out[#out][3] = math.min(out[#out][3], s - out[#out][1]); add(s, t, S == 16 and 2 or 1)
  end
  -- a hammer-on now and then: seventh to octave
  if (k == "funk" or k == "soul") and U() < 0.4 then
    for i = 2, #out do
      local a, b = out[i - 1], out[i]
      if b[4] == "s" and b[2] - r == 12 and b[1] - a[1] >= 2 and a[4] == "n" then
        a[3] = math.min(a[3], b[1] - a[1] - 1); table.insert(out, i, { b[1] - 1, r + 10, 1, "n" }); out[i + 1][4] = "h"; out[i + 1][3] = 2; break
      end
    end
  end
  -- his soft snare notes: the bass answers some of them with a dead note
  local ng = 0
  for s = 1, S - 1 do
    if ng < 3 and A.ghost[lb][s] and U() < (st.ghost or 0) then
      local free, prev = true, nil
      for _, o in ipairs(out) do if math.abs(o[1] - s) < 1 then free = false end; if o[1] < s then prev = o end end
      if free then
        if prev and prev[1] + prev[3] > s then prev[3] = s - prev[1] end
        out[#out + 1] = { s, prev and prev[2] or r, 1, "g" }; ng = ng + 1
        table.sort(out, function(a, b) return a[1] < b[1] end)
      end
    end
  end
  return out
end

-- ---------------------------------------------------------------- keys
-- the voicing closest to the one before: every inversion between C3 and C5, the root may stay with the bass
local function voicing(ch, prev, rich)
  local pcs, q = {}, Q[ch.q]
  if rich and #q == 3 and ch.q ~= "dim" and ch.q ~= "sus4" then q = ch.q == "min" and Q.m7 or q end
  for i, v in ipairs(q) do if not (#q >= 4 and i == 1) then pcs[#pcs + 1] = (ch.root + v) % 12 end end
  if rich and #q == 4 and (ch.q == "7" or ch.q == "m7" or ch.q == "maj7" or ch.q == "min") then pcs[#pcs + 1] = (ch.root + 14) % 12 end
  local best, bv
  for base = 53, 65 do
    for st = 1, #pcs do
      if base % 12 == pcs[st] then
        local v, n = { base }, base
        for j = 1, #pcs - 1 do local pc = pcs[(st + j - 1) % #pcs + 1]; n = n + ((pc - n) % 12); if n == v[#v] then n = n + 12 end; v[#v + 1] = n end
        table.sort(v)
        local cost, tight = 0, 0
        for i = 1, #v do cost = cost + math.abs(v[i] - (prev and prev[math.min(i, #prev)] or 60 + (i - 1) * 4)) end
        for i = 2, #v do if v[i] - v[i - 1] == 1 then tight = tight + (i == #v and 4 or 1.5) end end
        cost = cost + tight + math.max(0, v[#v] - 76) * 2
        if not best or cost < best then best, bv = cost, v end
      end
    end
  end
  return bv
end
-- one bar -> list of { step, length in steps, accent, part of the chord ("all" / "top") }
local function keys_bar(A, st, lb, U, last)
  local S, k = A.S, st.keys
  local T, B4, out = S == 12, S // 4, {}
  local function add(s, l, a, w) out[#out + 1] = { s, l, a or 0, w } end
  if k == "sustain" then
    add(0, S // 2, 0); if last or U() < 0.4 then add(S // 2, T and 3 or 4, -4); add(T and 9 or 12, T and 3 or 4, 0) else add(S // 2, S // 2, -6) end
  elseif k == "pop" then
    for i = 0, 3 do add(i * B4, B4 - 0.3, i % 2 == 0 and 2 or -4) end
    if last and not T then out[4][2] = 1.6; add(14, 2, 2) end
  elseif k == "rock" then
    add(0, T and 5 or 6, 6)
    local hit                                                              -- the chord changes with his pushed bass drum
    for s = S // 2 - 2, S // 2 + 2 do if A.kick[lb][s] and not hit then hit = s end end
    hit = hit or S // 2; out[1][2] = hit - 0.3; add(hit, S - hit - (last and B4 or 0.4), 2)
    if last then add(S - B4 // 2, B4 // 2, 4) end
  elseif k == "funk" then
    -- short stabs in the holes: never on his bass drum or snare
    local want = T and { 2, 5, 8, 11 } or { 2, 3, 6, 7, 10, 11, 13, 14 }
    local n = 0
    for _, s in ipairs(want) do
      if n < 4 and not A.kick[lb][s] and not A.snare[lb][s] and U() < 0.62 and (#out == 0 or s - out[#out][1] >= 2) then add(s, 0.8, s % 2 == 0 and 4 or -6); n = n + 1 end
    end
    if n < 2 then add(T and 5 or 6, 0.8, 4); add(T and 11 or 14, 0.8, 2) end
  elseif k == "soul" then
    add(0, T and 4 or 5, 2); add(T and 5 or 7, T and 3 or 3, -4); if U() < 0.6 then add(T and 9 or (A.kick[lb][10] and 10 or 11), T and 2 or 3, 2) end
  elseif k == "blues" then
    if lb % 2 == 0 then add(0, B4, 2); add(T and 5 or 6, 1.2, 4); add(T and 11 or 14, 1, 0) else add(T and 2 or 2, 1, 0); add(T and 5 or 6, 1.2, 4); add(T and 9 or 12, T and 2.6 or 3.6, -2) end
  elseif k == "jazz" then
    local v = ({ { 0, 5 }, { 5, 9 }, { 2, 8 }, { 0, 5, 11 } })[math.floor(U() * 4) + 1]
    for i, s in ipairs(v) do s = T and s or math.floor(s * 4 / 3 + 0.5); add(s, i == 1 and U() < 0.5 and B4 or 1, s % B4 == 0 and -2 or 4) end
  elseif k == "latin" then
    local v = lb % 2 == 0 and { 0, 6, 10 } or { 2, 6, 12 }
    for i, s in ipairs(v) do s = T and math.floor(s * 3 / 4) or s; add(s, i == 3 and 3 or 1.6, s % 4 == 0 and 0 or 4) end
  elseif k == "skank" then
    -- one drop (snare / kick together on three): chords on two and four; else on every off-beat eighth
    local drop = (A.kick[lb][S // 2] or A.snare[lb][S // 2]) and not A.snare[lb][B4]
    if drop then add(B4, 1, 4); add(3 * B4, 1, 4) else for i = 0, 3 do add(i * B4 + (T and 2 or 2), 0.9, i % 2 == 0 and 4 or 0) end end
  elseif k == "chick" then add(B4, 1.4, 2); add(3 * B4, 1.4, 2)
  elseif k == "off" then for i = 0, 3 do add(i * B4 + 2, T and 0.8 or 1.2, i % 2 == 1 and 4 or 0) end
  end
  return out
end

-- ---------------------------------------------------------------- the track
-- o = { style, prog (text), key 0..11, bars, seed }; A = B.analyse(...)
-- returns { drums = {{qn, end, note, vel}…}, bass = {… + technique}, keys = {…}, chords = {{qn, name}…}, bars, bpm }
function B.build(A, o)
  local st = o.style or B.STYLES.Rock
  local prog, e = B.parse_prog(o.prog, o.key or 0); if not prog then return nil, e end
  local N, S, q = o.bars or 8, A.S, 4 / A.S
  local T = { drums = {}, bass = {}, keys = {}, chords = {}, bars = N, bpm = A.bpm }
  local L = N * 4
  for b = 0, N - 1, A.bars do
    for _, n in ipairs(A.notes) do local t = b * 4 + n[1]; if t < L - 0.02 then T.drums[#T.drums + 1] = { t, math.min(L, t + 0.1), n[2], n[3] } end end
  end
  local prev
  for b = 0, N - 1 do
    local lb, bar, nxt = b % A.bars, prog[b % #prog + 1], prog[(b + 1) % #prog + 1]
    local c1, c2, last = bar[1], bar[2], (b % 4 == 3)
    T.chords[#T.chords + 1] = { b * 4, B.chord_name(c1) }; if c2 then T.chords[#T.chords + 1] = { b * 4 + 2, B.chord_name(c2) } end
    -- the same two-bar motif comes back (bars 1 = 3, 2 = next 2); the end of the phrase is its own
    local seed = (o.seed or 1) * 31 + (last and 7 + (b // 4) % 2 or b % 2)
    local ev = bass_bar(A, st, lb, c1, c2, nxt[1], rnd(seed), last)
    for i, n in ipairs(ev) do
      local s, p, l, t = n[1], n[2], n[3], n[4]
      while p > 50 do p = p - 12 end; while p < 28 do p = p + 12 end
      local on = B.at(A, b, s); local kv = A.kick[lb][s]
      local v = ({ n = 92, s = 90, h = 82, g = 56 })[t] + (s == 0 and 8 or s == S // 2 and 4 or 0)
      if t ~= "g" then v = v + (kv and math.floor((kv - 80) * 0.15 + 0.5) or -4) end
      local off = on + l * q * (t == "s" and 0.5 or t == "g" and 0.6 or 0.93)
      T.bass[#T.bass + 1] = { on, math.min(off, L), p, math.max(30, math.min(118, v)), t }
    end
    local kv = keys_bar(A, st, lb, rnd(seed + 500), last)
    local v1 = voicing(c1, prev, st.rich); prev = v1
    local v2 = c2 and voicing(c2, v1, st.rich) or v1; if c2 then prev = v2 end
    for _, n in ipairs(kv) do
      local s, l, a = n[1], n[2], n[3]
      local on = B.at(A, b, s); local v = s >= S // 2 and v2 or v1
      local len = l * q; if c2 and s < S // 2 then len = math.min(len, (S // 2 - s) * q) end
      for i, p in ipairs(v) do
        T.keys[#T.keys + 1] = { on + (i - 1) * 0.004, math.min(L, math.max(on + 0.06, on + len * 0.95)), p, math.max(30, math.min(110, 70 + a * 2 + (i == #v and 5 or 0))) }
      end
    end
  end
  -- bass: one string – a note ends before the next one starts, only a hammer-on overlaps
  table.sort(T.bass, function(a, b) return a[1] < b[1] end)
  for i = 2, #T.bass do
    local a, n = T.bass[i - 1], T.bass[i]
    if n[1] <= a[1] then n[1] = a[1] + 0.02 end
    if n[5] == "h" then a[2] = n[1] + 0.06 else a[2] = math.min(a[2], n[1] - 0.006) end
    if a[2] <= a[1] then a[2] = a[1] + 0.01 end
  end
  -- keys: the same key cannot sound twice
  local lastk = {}
  table.sort(T.keys, function(a, b) return a[1] < b[1] end)
  for _, n in ipairs(T.keys) do local p = lastk[n[3]]; if p and p[2] > n[1] - 0.01 then p[2] = math.max(p[1] + 0.03, n[1] - 0.01) end; lastk[n[3]] = n end
  return T
end
-- techniques of the bass as CC 20 (Flow_BassGuitar.jsfx): { {qn, value}… }
function B.bass_cc(T)
  local out, last = { { 0, 32 } }, "n"
  for _, n in ipairs(T.bass) do
    local t = n[5] == "h" and "n" or n[5]
    if t ~= last then out[#out + 1] = { math.max(0, n[1] - 0.004), ({ n = 32, s = 64, g = 96 })[t] }; last = t end
  end
  out[#out + 1] = { T.bars * 4 - 0.004, 0 }
  return out
end
return B
