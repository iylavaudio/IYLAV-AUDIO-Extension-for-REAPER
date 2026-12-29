-- maker_lib.lua – IYLAV, Backing Track MAKER: from a few bars you play to a band that fits them.
-- Input: the notes Basic Pitch hears in the recording (or a MIDI take). Output: tempo, where the bars begin, straight or
-- triplet feel, key, the chords bar by bar, the rhythm you accent, and which of the drum grooves goes with it.
-- Pure Lua, no REAPER calls: tools/sim/maker_test.lua runs it offline. IYLAV's own rules; the chords come from
-- chord_extract_lib.lua.
local K = {}

-- strums and chords: notes that start together are one stroke { t, w = strength, low = lowest pitch, first }
function K.strokes(notes)
  local n = {}
  for _, x in ipairs(notes) do if (x.v or 80) >= 18 then n[#n + 1] = x end end
  table.sort(n, function(a, b) return a.t0 < b.t0 end)
  local out = {}
  for _, x in ipairs(n) do
    local s = out[#out]
    if s and x.t0 - s.t < 0.055 then
      s.sum = s.sum + (x.v or 80) / 127; s.n = s.n + 1; if x.p < s.low then s.low = x.p end
    else out[#out + 1] = { t = x.t0, sum = (x.v or 80) / 127, n = 1, low = x.p } end
  end
  local m = 0
  for _, s in ipairs(out) do s.w = math.sqrt(s.sum) * (s.low < 52 and 1.25 or 1); if s.w > m then m = s.w end end
  local r = {}
  for _, s in ipairs(out) do s.w = s.w / math.max(m, 1e-6); if s.w > 0.18 then r[#r + 1] = s end end    -- faint single notes: mostly errors
  return r
end

-- how well strokes sit on a beat grid (period P s, phase f s). tri = triplet grid
local function fit(st, P, f, tri)
  local sum, tot = 0, 0
  local sg = math.max(0.016, math.min(0.035, P * 0.045))
  for _, s in ipairs(st) do
    local x = (s.t - f) / P; x = x - math.floor(x)
    local best = -0.35
    local function at(pos, val)
      local d = math.abs(x - pos); if d > 0.5 then d = 1 - d end
      local g = d * P / sg; local v = val * math.exp(-0.5 * g * g); if v > best then best = v end
    end
    at(0, 1)
    if tri then at(2 / 3, 0.62); at(1 / 3, 0.36) else at(0.5, 0.62); at(0.25, 0.28); at(0.75, 0.36) end
    sum = sum + s.w * best; tot = tot + s.w
  end
  return sum / math.max(tot, 1e-6)
end
local function refine(st, P, f, tri)
  -- least squares: every stroke at its nearest grid step, twice
  local D = tri and 3 or 4
  for _ = 1, 3 do
    local sx, sy, sxx, sxy, sw = 0, 0, 0, 0, 0
    for _, s in ipairs(st) do
      local g = math.floor((s.t - f) / P * D + 0.5) / D; local e = s.t - (f + g * P)
      if math.abs(e) < 0.06 then local w = s.w; sw = sw + w; sx = sx + w * g; sy = sy + w * s.t; sxx = sxx + w * g * g; sxy = sxy + w * g * s.t end
    end
    local d = sw * sxx - sx * sx
    if sw <= 0 or d <= 1e-9 then break end
    local P2 = (sw * sxy - sx * sy) / d
    if P2 < P * 0.94 or P2 > P * 1.06 then break end
    P = P2; f = (sy - P * sx) / sw
  end
  return P, f
end

-- the sound of a stretch of time as 12 tones, from the notes that begin in it (slots of an eighth note)
local function slots(notes, one, P, nb)
  local C = {}
  for h = -8, nb * 2 + 1 do local c = { e = 0, low = 0 }; for i = 0, 11 do c[i] = 0 end; C[h] = c end
  for _, n in ipairs(notes) do
    local c = C[math.floor((n.t0 - one) / P * 2 + 0.2)]
    if c then
      local v = (n.v or 80) / 127 * (n.p < 50 and 1.6 or 1)
      c[n.p % 12] = c[n.p % 12] + v; c.e = c.e + v; if n.p < 50 then c.low = c.low + v end
    end
  end
  return C
end
local function add(C, a, b) local r = { e = 0 }; for i = 0, 11 do r[i] = 0 end
  for h = a, b do local c = C[h]; if c then for i = 0, 11 do r[i] = r[i] + c[i] end; r.e = r.e + c.e end end return r end
local function nov(a, b)
  local d, x, y = 0, 0, 0
  for i = 0, 11 do d = d + a[i] * b[i]; x = x + a[i] * a[i]; y = y + b[i] * b[i] end
  if x < 1e-6 or y < 1e-6 then return nil end
  return 1 - d / math.sqrt(x * y)
end
-- how well bars of four beats of P seconds, the first at time one, explain what was played; also the number of bars
local function bars_fit(st, notes, P, one, last)
  local nb = math.max(1, math.floor((last - one) / P + 0.5))
  local C = slots(notes, one, P, nb)
  local on, nn, off, no = 0, 0, 0, 0
  for h = 1, nb * 2 - 1 do
    local v = nov(add(C, h - 4, h - 1), add(C, h, h + 3))
    if v then if h % 8 == 0 then on = on + v; nn = nn + 1 else off = off + v; no = no + 1 end end
  end
  local change = (nn > 0 and on / nn or 0) - (no > 0 and off / no or 0)            -- chords change on the bar lines, not between
  local low, ln, all = 0, 0, 0
  for h = 0, nb * 2 - 1 do all = all + C[h].low; if h % 8 == 0 then low = low + C[h].low; ln = ln + 1 end end
  local bass = all > 0 and low / ln / (all / (nb * 2)) or 1                        -- the low strings mark the one
  -- strokes before the first bar: a pick-up at most
  local pre = 0; for _, s in ipairs(st) do if s.t < one - 0.1 * P then pre = pre + 1 end end
  -- length: the last stroke lies in the last bar; 2, 4, 8 … bars are what people play
  local lt = st[#st].t
  local n = math.max(1, math.floor((lt - one) / (4 * P) + 0.12) + 1)
  local tail = 0; for _, s in ipairs(st) do if s.t >= one + (n - 1) * 4 * P - 0.1 * P then tail = tail + 1 end end
  if n > 1 and tail <= 1 and (n - 1) % 2 == 0 then n = n - 1 end                   -- only the closing stroke
  local len = ({ [1] = -0.04, [2] = 0.05, [4] = 0.10, [8] = 0.10, [12] = 0.06, [16] = 0.08 })[n] or (n % 2 == 0 and 0 or -0.05)
  return 0.75 * change + 0.10 * math.min(2.5, bass) + len - 0.10 * math.min(3, pre), n
end

-- tempo, beat, bar line, straight / triplet: { bpm, P, one, bars, tri, score }
-- o.bpm = known tempo; o.one = known bar line (a recording made to the project's click)
function K.grid(notes, o)
  o = o or {}
  local st = K.strokes(notes)
  if #st < 3 then return nil, "too few notes" end
  local last = 0; for _, n in ipairs(notes) do if n.t1 > last then last = n.t1 end end
  last = math.max(st[#st].t, math.min(last, st[#st].t + 4))
  local cand = {}
  local function try(P, tri, wide)
    local n, top, tf = math.max(12, math.ceil(P / 0.02)), -99, 0
    for i = 0, n - 1 do
      local f = st[1].t + i * P / n; local c = fit(st, P, f, tri)
      if i == 0 then c = c + 0.05 end                                              -- people begin on a beat
      if c > top then top, tf = c, f end
    end
    if not o.bpm then local q = math.log(P / 0.56, 2) / 0.8; top = top - 0.13 * q * q end
    cand[#cand + 1] = { s = top - (tri and 0.03 or 0), P = P, f = tf, tri = tri }
  end
  if o.bpm then
    local P = 60 / o.bpm
    for _, tri in ipairs({ false, true }) do
      if o.one then cand[#cand + 1] = { s = fit(st, P, o.one, tri) - (tri and 0.03 or 0), P = P, f = o.one, tri = tri } else try(P, tri) end
    end
  else
    local b = 56; while b <= 190 do try(60 / b, false); try(60 / b, true); b = b * 1.012 end
  end
  table.sort(cand, function(a, b) return a.s > b.s end)
  -- the best few different tempos, each with every possible bar line
  local keep = {}
  for _, c in ipairs(cand) do
    local new = true
    for _, k in ipairs(keep) do if math.abs(math.log(c.P / k.P)) < 0.035 and c.tri == k.tri then new = false; break end end
    if new then keep[#keep + 1] = c; if #keep >= 10 then break end end
  end
  local best
  for _, c in ipairs(keep) do
    local P, f = c.P, c.f
    if not o.bpm then P, f = refine(st, P, f, c.tri) end
    local fs = c.s
    if o.one then
      local v, n = bars_fit(st, notes, P, o.one, last)
      if not best or fs > best.fs then best = { score = fs, fs = fs, P = P, one = o.one, bars = n, tri = c.tri } end
    else
      local h0 = math.floor((st[1].t - f) / P * 2 + 0.5)
      for h = 0, 7 do
        local one = f + (h0 + h) * P / 2
        local on_beat = (h0 + h) % 2 == 0
        local v, n = bars_fit(st, notes, P, one, last)
        -- half a beat later than the strokes say: the fit of that phase counts
        local q = on_beat and fs or fs - (fit(st, P, f, c.tri) - fit(st, P, f + P / 2, c.tri))
        local sc = q + 0.9 * v + (h == 0 and 0.16 or 0)
        if not best or sc > best.score then best = { score = sc, fs = q, P = P, one = one, bars = n, tri = c.tri } end
      end
    end
  end
  best.bpm = 60 / best.P; best.strokes = st
  return best
end

-- ---------------------------------------------------------------- chords, key, rhythm
local DEG = { [0] = "I", "bII", "II", "bIII", "III", "IV", "#IV", "V", "bVI", "VI", "bVII", "VII" }
-- a chord of chord_extract_lib in the way backing_lib writes progressions ("ii7", "bVII", "V7sus…" become plain ones)
function K.roman(root, qual, key, third)
  local d = DEG[(root - key) % 12]
  if qual == "5" or qual == "sus2" then qual = third or "maj" end                    -- a power chord takes the key's third
  local low = d:gsub("[IV]+", string.lower)
  local m = { maj = { d, "" }, min = { low, "" }, ["7"] = { d, "7" }, m7 = { low, "7" }, maj7 = { d, "maj7" }, sus4 = { d, "sus4" }, dim = { low, "b5" }, aug = { d, "" } }
  local x = m[qual] or m.maj
  return x[1] .. x[2]
end
local SCALE = { maj = { [0] = "maj", [2] = "min", [4] = "min", [5] = "maj", [7] = "maj", [9] = "min", [11] = "min" },
                min = { [0] = "min", [2] = "min", [3] = "maj", [5] = "min", [7] = "min", [8] = "maj", [10] = "maj" } }

-- everything at once. o = { bpm, one, CL = chord_extract_lib, bars }; returns the grid with key, mode, prog, bars_text, accents
function K.listen(notes, o)
  o = o or {}
  local g, e = K.grid(notes, o); if not g then return nil, e end
  local P, nb = g.P, o.bars or g.bars
  local U = {}
  for h = 0, nb * 8 - 1 do U[#U + 1] = { t0 = g.one + h * P / 2 - 0.03, t1 = g.one + (h + 1) * P / 2 - 0.03, beat = h % 2 == 0, down = h % 8 == 0 } end
  local segs, key = o.CL.analyze(notes, U, { pen_down = 0.8, pen_beat = 2.6, pen_any = 4.5, min_nc = 99 })
  g.segs = segs
  -- the chord of a stretch: the one that covers most of it
  local function at(a, b)
    local sum, best, bv = {}, nil, 0
    for _, s in ipairs(segs) do if not s.nochord then
      local ov = math.min(b, s.t1) - math.max(a, s.t0)
      if ov > 0 then local k = s.root .. s.qual; sum[k] = (sum[k] or 0) + ov; if sum[k] > bv then bv, best = sum[k], s end end
    end end
    return best, bv / (b - a)
  end
  -- the key: the tones, and the first and the last chord as home (a loop turns round its first chord)
  local tones = {}; for i = 1, 12 do tones[i] = 0 end
  for _, n in ipairs(notes) do local pc = n.p % 12 + 1; tones[pc] = tones[pc] + (n.v or 80) / 127 * math.min(2, n.t1 - n.t0) end
  local tot = 0; for i = 1, 12 do tot = tot + tones[i] end
  local bars, prev = {}, nil
  for b = 0, nb - 1 do
    local a = g.one + b * 4 * P
    local c1, v1 = at(a, a + 2 * P); local c2, v2 = at(a + 2 * P, a + 4 * P)
    c1 = c1 or c2 or prev; c2 = (c2 and v2 > 0.6) and c2 or c1
    bars[b + 1] = { c1, c2 }; prev = c2 or prev
  end
  local bk, bm, bs = key.tonic, key.mode, -99
  for k = 0, 11 do for _, m in ipairs({ "maj", "min" }) do
    local v = 0
    for i = 0, 11 do if SCALE[m][i] or (m == "min" and i == 11) then v = v + tones[(k + i) % 12 + 1] / math.max(tot, 1e-6) end end
    for b, c in ipairs(bars) do local s = c[1]; if s then
      local want = SCALE[m][(s.root - k) % 12]
      local mi = s.qual == "min" or s.qual == "m7" or s.qual == "dim"
      if want then v = v + (((want == "min") == mi or s.qual == "5" or s.qual:find("sus")) and 0.35 or 0.05) / #bars end
      if s.root == k and (m == "min") == mi then v = v + (b == 1 and 0.28 or b == #bars and 0.08 or 0) + 0.10 / #bars end
      if s.qual == "7" and (s.root - k) % 12 == 7 then v = v + 0.10 / #bars end
    end end
    if v > bs then bs, bk, bm = v, k, m end
  end end
  g.key, g.mode = bk, bm
  g.key_name = o.CL.key_name(bk, bm == "min" and "min" or "maj")
  g.chords, g.words = {}, {}
  local function word(c) return c and K.roman(c.root, c.qual, bk, SCALE[bm][(c.root - bk) % 12]) or (bm == "min" and "i" or "I") end
  for b, c in ipairs(bars) do
    local w1, w2 = word(c[1]), word(c[2])
    g.words[b] = w1 == w2 and w1 or w1 .. "/" .. w2
  end
  -- the shortest pattern that repeats: four bars played twice are four bars; a last bar with only the closing stroke in it
  -- does not count
  g.loop = nb
  for _, L in ipairs({ 1, 2, 4, 8 }) do
    local whole = nb % L == 0
    if L < nb and (whole or nb >= 2 * L) then
      local same = true; for b = L + 1, whole and nb or nb - 1 do if g.words[b] ~= g.words[b - L] then same = false; break end end
      if same then g.loop = L; break end
    end
  end
  if g.loop == nb and nb > 2 and nb % 2 == 1 then g.loop = nb - 1 end
  g.prog = table.concat(g.words, " ", 1, g.loop)
  -- the rhythm: how strongly each step of the bar is played
  g.S = g.tri and 12 or 16; g.acc = {}
  for s = 0, g.S - 1 do g.acc[s] = 0 end
  for _, s in ipairs(g.strokes) do
    local x = math.floor((s.t - g.one) / (4 * P) * g.S + 0.5)
    if x >= 0 then g.acc[x % g.S] = g.acc[x % g.S] + s.w end
  end
  g.density = #g.strokes / math.max(1, nb)
  return g
end

-- ---------------------------------------------------------------- which drummer goes with it
-- A = backing_lib.analyse(…) of one groove; higher = better: the same accents, the same feel, a tempo close by
function K.match(A, g)
  local v = {}
  for s = 0, A.S - 1 do
    local k, n = 0, 0
    for b = 0, A.bars - 1 do k = k + (A.kick[b][s] or 0) / 127; n = n + (A.snare[b][s] or 0) / 127 end
    v[s] = k / A.bars + 0.45 * n / A.bars
  end
  local d, x, y = 0, 0, 0
  if A.S == g.S then for s = 0, A.S - 1 do d = d + v[s] * g.acc[s]; x = x + v[s] ^ 2; y = y + g.acc[s] ^ 2 end end
  local c = (x > 0 and y > 0) and d / math.sqrt(x * y) or 0
  local r = math.abs(math.log(A.bpm / g.bpm, 2))
  -- busy playing wants a busy drummer: eighths against the hi-hat
  local busy = math.min(1, g.density / 10); local hats = math.min(1, (A.hats or 8) / 12)
  return c - 1.1 * math.max(0, r - 0.08) - 0.25 * math.abs(busy - hats) + 0.15 * (A.steady or 0) + 0.10 * math.min(1, A.backbeat or 0) - (A.S ~= g.S and 0.6 or 0)
end
return K
