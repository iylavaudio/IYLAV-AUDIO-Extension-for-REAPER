-- chord_extract_lib.lua  –  IYLAV: chord recognition from notes (Basic Pitch output).
-- Method: per time unit (half a beat) a 12-step pitch-class profile (chroma) and a bass profile are built
-- from the detected notes; each unit is scored against chord templates (major, minor, 7, maj7, m7, sus2,
-- sus4, dim, aug, power chord), with a bonus when the bass note is the root and a small bonus for chords
-- that belong to the song's key (Krumhansl–Kessler key profiles). A Viterbi pass (hidden Markov model)
-- then picks the most likely chord sequence: changing the chord costs a penalty, smaller on beats and
-- smallest on downbeats, so the result does not flicker. Pure Lua, no REAPER calls (testable on its own).
local C = {}

C.NAMES_SHARP = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
C.NAMES_FLAT  = { "C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B" }

-- quality: intervals with weights, name suffix, prior (simpler chords are slightly preferred)
C.QUAL = {
  { id = "maj",  iv = { 0, 4, 7 },     w = { 1, 0.9, 0.8 },      suf = "",     prior = 0.00 },
  { id = "min",  iv = { 0, 3, 7 },     w = { 1, 0.9, 0.8 },      suf = "m",    prior = 0.00 },
  { id = "7",    iv = { 0, 4, 7, 10 }, w = { 1, 0.9, 0.7, 0.7 }, suf = "7",    prior = -0.05 },
  { id = "maj7", iv = { 0, 4, 7, 11 }, w = { 1, 0.9, 0.7, 0.7 }, suf = "maj7", prior = -0.06 },
  { id = "m7",   iv = { 0, 3, 7, 10 }, w = { 1, 0.9, 0.7, 0.7 }, suf = "m7",   prior = -0.05 },
  { id = "sus4", iv = { 0, 5, 7 },     w = { 1, 0.9, 0.8 },      suf = "sus4", prior = -0.07 },
  { id = "sus2", iv = { 0, 2, 7 },     w = { 1, 0.9, 0.8 },      suf = "sus2", prior = -0.07 },
  { id = "dim",  iv = { 0, 3, 6 },     w = { 1, 0.9, 0.8 },      suf = "dim",  prior = -0.09 },
  { id = "aug",  iv = { 0, 4, 8 },     w = { 1, 0.9, 0.8 },      suf = "aug",  prior = -0.11 },
  { id = "5",    iv = { 0, 7 },        w = { 1, 0.9 },           suf = "5",    prior = -0.04 },
}

-- Krumhansl–Kessler key profiles (published listening-test data)
C.KK_MAJ = { 6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88 }
C.KK_MIN = { 6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17 }

local function corr(a, b)
  local n, ma, mb = 12, 0, 0
  for i = 1, n do ma = ma + a[i]; mb = mb + b[i] end
  ma, mb = ma / n, mb / n
  local sab, saa, sbb = 0, 0, 0
  for i = 1, n do
    local x, y = a[i] - ma, b[i] - mb
    sab = sab + x * y; saa = saa + x * x; sbb = sbb + y * y
  end
  if saa <= 0 or sbb <= 0 then return 0 end
  return sab / math.sqrt(saa * sbb)
end

-- key from a total chroma: returns tonic pitch class (0–11), "maj"/"min", and the correlation
function C.key(chroma)
  local best, bt, bm = -2, 0, "maj"
  for t = 0, 11 do
    local rot = {}
    for i = 0, 11 do rot[i + 1] = chroma[((i + t) % 12) + 1] end
    local cM, cm = corr(rot, C.KK_MAJ), corr(rot, C.KK_MIN)
    if cM > best then best, bt, bm = cM, t, "maj" end
    if cm > best then best, bt, bm = cm, t, "min" end
  end
  return bt, bm, best
end

-- flats or sharps for this key
function C.use_flats(tonic, mode)
  local rel = mode == "min" and (tonic + 3) % 12 or tonic    -- relative major
  return rel == 5 or rel == 10 or rel == 3 or rel == 8 or rel == 1 or rel == 6
end
function C.pc_name(pc, flats) return (flats and C.NAMES_FLAT or C.NAMES_SHARP)[(pc % 12) + 1] end
function C.key_name(tonic, mode)
  local flats = C.use_flats(tonic, mode)
  if tonic == 6 and mode == "maj" then flats = false end      -- F# major rather than Gb
  return C.pc_name(tonic, flats) .. (mode == "min" and " minor" or " major")
end

-- diatonic triad roots / qualities of a key (for the small in-key bonus)
local function diatonic(tonic, mode)
  local d = {}
  local steps = mode == "min" and { { 0, "min" }, { 2, "dim" }, { 3, "maj" }, { 5, "min" }, { 7, "min" }, { 7, "maj" }, { 8, "maj" }, { 10, "maj" } }
                              or { { 0, "maj" }, { 2, "min" }, { 4, "min" }, { 5, "maj" }, { 7, "maj" }, { 9, "min" }, { 11, "dim" } }
  for _, s in ipairs(steps) do d[((tonic + s[1]) % 12) .. s[2]] = true end
  return d
end

-- templates: list of { root, q (quality table), vec (12, unit length) }
local function templates()
  local T = {}
  for _, q in ipairs(C.QUAL) do
    for r = 0, 11 do
      local v = {}
      for i = 1, 12 do v[i] = 0 end
      for k, iv in ipairs(q.iv) do v[((r + iv) % 12) + 1] = q.w[k] end
      local n = 0
      for i = 1, 12 do n = n + v[i] * v[i] end
      n = math.sqrt(n)
      for i = 1, 12 do v[i] = v[i] / n end
      T[#T + 1] = { root = r, q = q, vec = v }
    end
  end
  return T
end

local function unitlen(v)
  local n = 0
  for i = 1, 12 do n = n + v[i] * v[i] end
  return math.sqrt(n)
end

-- notes: { {t0, t1, p, v, bass = bool|nil}, ... } (seconds), units: { {t0, t1, beat = bool, down = bool}, ... }
-- opts.bass_split: MIDI pitch at or below which a note counts as bass (when the note has no .bass flag)
-- returns: segments { {t0, t1, name, root, qual, bass, nochord}, ... }, key info { tonic, mode, name }
function C.analyze(notes, units, opts)
  opts = opts or {}
  local split = opts.bass_split or 52
  local nu = #units
  if nu == 0 then return {}, nil end
  local H, B, E = {}, {}, {}
  for u = 1, nu do
    H[u], B[u] = {}, {}
    for i = 1, 12 do H[u][i] = 0; B[u][i] = 0 end
  end
  -- units are in time order: find the first unit of each note by binary search
  local function first_unit(t)
    local lo, hi = 1, nu
    while lo < hi do
      local mid = (lo + hi) // 2
      if units[mid].t1 <= t then lo = mid + 1 else hi = mid end
    end
    return lo
  end
  local total = {}
  for i = 1, 12 do total[i] = 0 end
  for _, n in ipairs(notes) do
    local pc = (n.p % 12) + 1
    local isbass = n.bass
    if isbass == nil then isbass = n.p <= split end
    local w = (n.v or 100) / 127
    local u = first_unit(n.t0)
    while u <= nu and units[u].t0 < n.t1 do
      local ov = math.min(n.t1, units[u].t1) - math.max(n.t0, units[u].t0)
      if ov > 0 then
        local d = ov / math.max(1e-6, units[u].t1 - units[u].t0)
        if isbass then
          B[u][pc] = B[u][pc] + w * d
          H[u][pc] = H[u][pc] + 0.5 * w * d
        else
          H[u][pc] = H[u][pc] + w * d
        end
      end
      u = u + 1
    end
  end
  local emax = 0
  for u = 1, nu do
    local e = 0
    for i = 1, 12 do e = e + H[u][i]; total[i] = total[i] + H[u][i] + B[u][i] end
    E[u] = e
    if e > emax then emax = e end
  end
  local tonic, mode = C.key(total)
  local dia = diatonic(tonic, mode)
  local T = templates()
  local S = #T + 1                       -- last state: no chord
  local NOCH = S
  -- emission scores
  local K = opts.sharpness or 9
  local em = {}
  for u = 1, nu do
    local h, b = H[u], B[u]
    local hl, bl = unitlen(h), unitlen(b)
    local row = {}
    local quiet = E[u] < 0.08 * math.max(emax, 1e-6)
    for s, t in ipairs(T) do
      local sc = t.q.prior
      if hl > 0 then
        local dot = 0
        for i = 1, 12 do dot = dot + h[i] * t.vec[i] end
        sc = sc + dot / hl
      end
      if bl > 0 then
        local br = b[t.root + 1] / bl
        sc = sc + 0.22 * br
        -- bass on a note outside the chord: small penalty
        local bmax, bpc = 0, 0
        for i = 1, 12 do if b[i] > bmax then bmax, bpc = b[i], i - 1 end end
        if bmax > 0 and t.vec[bpc + 1] == 0 then sc = sc - 0.08 end
      end
      if dia[t.root .. t.q.id] or (t.q.id ~= "maj" and t.q.id ~= "min" and (dia[t.root .. "maj"] or dia[t.root .. "min"])) then sc = sc + 0.04 end
      row[s] = K * sc
    end
    row[NOCH] = K * (quiet and 1.0 or 0.35)
    em[u] = row
  end
  -- Viterbi: staying is free; changing costs less on beats and least on downbeats
  local P_ANY, P_BEAT, P_DOWN = opts.pen_any or 3.2, opts.pen_beat or 2.0, opts.pen_down or 1.2
  local score, back = {}, {}
  for s = 1, S do score[s] = em[1][s] end
  for u = 2, nu do
    local pen = units[u].down and P_DOWN or (units[u].beat and P_BEAT or P_ANY)
    local best, bs = -math.huge, 1
    for s = 1, S do if score[s] > best then best, bs = score[s], s end end
    local ns, bk = {}, {}
    for s = 1, S do
      local stay, jump = score[s], best - pen
      if stay >= jump then ns[s] = stay + em[u][s]; bk[s] = s
      else ns[s] = jump + em[u][s]; bk[s] = bs end
    end
    score = ns; back[u] = bk
  end
  local path = {}
  local best, bs = -math.huge, 1
  for s = 1, S do if score[s] > best then best, bs = score[s], s end end
  path[nu] = bs
  for u = nu, 2, -1 do path[u - 1] = back[u][path[u]] end
  -- segments
  local flats = C.use_flats(tonic, mode)
  local segs = {}
  local u = 1
  while u <= nu do
    local s = path[u]
    local v = u
    while v < nu and path[v + 1] == s do v = v + 1 end
    local seg = { t0 = units[u].t0, t1 = units[v].t1 }
    if s == NOCH then
      seg.nochord = true; seg.name = "N.C."
    else
      local t = T[s]
      seg.root, seg.qual = t.root, t.q.id
      seg.pcs = {}
      for _, iv in ipairs(t.q.iv) do seg.pcs[#seg.pcs + 1] = (t.root + iv) % 12 end
      -- slash chord: the strongest bass note over the segment, if it is a chord tone other than the root
      local bsum = {}
      for i = 1, 12 do bsum[i] = 0 end
      local btot = 0
      for x = u, v do for i = 1, 12 do bsum[i] = bsum[i] + B[x][i]; btot = btot + B[x][i] end end
      local bmax, bpc = 0, nil
      for i = 1, 12 do if bsum[i] > bmax then bmax, bpc = bsum[i], i - 1 end end
      seg.bass = t.root
      if bpc and bpc ~= t.root and bmax > 0.5 * btot and t.vec[bpc + 1] > 0 then seg.bass = bpc end
      seg.name = C.pc_name(t.root, flats) .. t.q.suf .. (seg.bass ~= t.root and ("/" .. C.pc_name(seg.bass, flats)) or "")
    end
    segs[#segs + 1] = seg
    u = v + 1
  end
  -- very short no-chord gaps between two chords: join to the previous chord
  local out = {}
  for _, sg in ipairs(segs) do
    local prev = out[#out]
    if prev and sg.nochord and (sg.t1 - sg.t0) < (opts.min_nc or 1.0) and not prev.nochord then
      prev.t1 = sg.t1
    elseif prev and not sg.nochord and prev.name == sg.name then
      prev.t1 = sg.t1
    else
      out[#out + 1] = sg
    end
  end
  -- a beatnél rövidebb villanások: a hosszabb szomszédhoz csatoljuk
  local ulen = (units[nu].t1 - units[1].t0) / nu
  local minlen = opts.min_len or (ulen * 1.9)
  local i = 1
  while i <= #out do
    local sg = out[i]
    if #out > 1 and sg.t1 - sg.t0 < minlen then
      local p, n = out[i - 1], out[i + 1]
      local to = p
      if not p or (n and (n.t1 - n.t0) > (p.t1 - p.t0)) then to = n end
      if to == p then p.t1 = sg.t1 else n.t0 = sg.t0 end
      table.remove(out, i)
      -- az összevonás után a szomszédok egyezhetnek
      if out[i - 1] and out[i] and out[i - 1].name == out[i].name then out[i - 1].t1 = out[i].t1; table.remove(out, i) end
      i = math.max(1, i - 1)
    else
      i = i + 1
    end
  end
  return out, { tonic = tonic, mode = mode, name = C.key_name(tonic, mode) }
end

-- a playable voicing: bass in octave 2–3, chord tones around middle C
function C.voicing(seg)
  local notes = {}
  if seg.nochord then return notes end
  notes[#notes + 1] = 36 + seg.bass
  for _, pc in ipairs(seg.pcs) do
    local p = 60 + pc
    if p > 67 then p = p - 12 end
    if p < 55 then p = p + 12 end
    notes[#notes + 1] = p
  end
  table.sort(notes)
  return notes
end

return C
