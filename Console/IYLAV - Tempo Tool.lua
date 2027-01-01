-- IYLAV – Tempo Tool (formerly Smart tempo): a freely played recording (no click) sets the project tempo map, so the grid,
-- the metronome, MIDI and loops follow the performance. Select the audio item that carries the rhythm
-- (drums, rhythm guitar, piano …) and run it.
-- Method: onset envelope (log energy flux of the pre-emphasised signal) → global tempo by autocorrelation
-- with a log-Gaussian tempo prior, then the local tempo every 2 seconds → dynamic-programming beat tracking (D. P. W. Ellis,
-- "Beat Tracking by Dynamic Programming", 2007) → one tempo marker per beat (or per bar). The audio does not move: existing items
-- are kept in time while the markers are written. One undo step.
-- Since 1.101.484 in a window (win_lib.lua): the beats are shown on the waveform first, nothing is written before APPLY.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local W = dofile(dir .. "win_lib.lua")
local H = W.H
local TITLE, ID = "IYLAV – Tempo Tool", "IYLAVTempoTool"
local SR, HOP = 11025, 128
local FR = SR / HOP

local P = { bpb = math.floor(reaper.TimeMap_GetTimeSigAtTime(0, 0) or 4), bar = false, smooth = 3, one = 0, hint = 0 }
do
  local a, b = reaper.GetExtState(ID, "set"):match("^(%d)|(%d+)$")
  if a then P.bar, P.smooth = a == "1", math.max(1, math.min(9, tonumber(b))) end
end
local function save() reaper.SetExtState(ID, "set", string.format("%d|%d", P.bar and 1 or 0, P.smooth), true) end

-- D = the item's analysis { item, take, name, pos, len, env, pk, N }, B = the beats { t = times, sm = seconds per beat, avg, lo, hi }
local D, B, JOB, ERR, MSG
local function breathe(f) JOB.f = f; coroutine.yield() end

-- ---------------------------------------------------------------- 1. audio → onset envelope (and the peaks for the picture)
local function listen()
  local item = reaper.GetSelectedMediaItem(0, 0)
  local take = item and reaper.GetActiveTake(item)
  if not take or reaper.TakeIsMIDI(take) then
    ERR = H("Select one audio item that carries the rhythm (drums, rhythm guitar, piano…), recorded without a click, then press FIND BEATS.",
      "Jelölj ki egy audio elemet, amely a ritmust hordozza (dob, ritmusgitár, zongora…), metronóm nélkül játszva, aztán nyomd meg a ÜTÉSEK KERESÉSE gombot.")
    return
  end
  local pos, len = reaper.GetMediaItemInfo_Value(item, "D_POSITION"), reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  if len < 8 then ERR = H("The item is too short (at least 8 seconds are needed).", "Túl rövid az elem (legalább 8 másodperc kell).") return end
  local acc = reaper.CreateTakeAudioAccessor(take)
  local env, pk, prev, last = {}, {}, 0, 0
  local e, c, m, total, nsmp = 0, 0, 0, 0, math.floor(len * SR)
  while total < nsmp do
    local n = math.min(8192, nsmp - total)
    local a = coroutine.yield({ acc, total / SR, n })      -- the main loop reads: REAPER's audio reading gives nothing inside a coroutine
    for i = 1, n do
      local x = (a[2 * i - 1] + a[2 * i]) * 0.5
      local y = x - 0.97 * last; last = x                   -- pre-emphasis: transients count more than sustain
      if x < 0 then x = -x end; if x > m then m = x end
      e = e + y * y; c = c + 1
      if c == HOP then
        local le = math.log(e / HOP + 1e-10)
        local d = le - prev; prev = le
        env[#env + 1] = d > 0 and d or 0; pk[#pk + 1] = m
        e, c, m = 0, 0, 0
      end
    end
    total = total + n; JOB.f = total / nsmp * 0.6
  end
  reaper.DestroyAudioAccessor(acc)
  local N = #env
  if N < FR * 8 then ERR = H("Not enough audio in the item.", "Kevés a hang az elemben.") return end
  -- remove the slow trend and normalise
  local w = math.floor(FR * 0.5)
  local cs = { [0] = 0 }
  for i = 1, N do cs[i] = cs[i - 1] + env[i] end
  local o, sd, top = {}, 0, 0
  for i = 1, N do
    local a, b = math.max(1, i - w), math.min(N, i + w)
    local v = env[i] - (cs[b] - cs[a - 1]) / (b - a + 1); o[i] = v > 0 and v or 0; sd = sd + o[i] * o[i]; top = math.max(top, pk[i])
  end
  sd = math.sqrt(sd / N); if sd == 0 then sd = 1 end
  for i = 1, N do o[i] = o[i] / sd; pk[i] = pk[i] / math.max(top, 1e-6) end
  local _, nm = reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", "", false)
  D = { item = item, name = nm ~= "" and nm or H("audio item", "audio elem"), pos = pos, len = len, env = o, pk = pk, N = N, proj = reaper.EnumProjects(-1, ""), view = 0, span = math.min(len, 16) }
end

-- ---------------------------------------------------------------- 2. tempo, 3. beats
local function smooth_tempo()                             -- 4. the beats evened out (T = where the grid will stand) and the seconds between them
  -- the TIMES are averaged, not the tempo: a smoothed tempo adds up its errors and the grid walks away from the playing
  local T, sm, h = {}, {}, math.floor(P.smooth / 2)
  for k = 1, #B.t do
    local r, s = math.min(h, k - 1, #B.t - k), 0
    for j = k - r, k + r do s = s + B.t[j] end
    T[k] = s / (2 * r + 1)
  end
  local s, lo, hi = 0, 1e9, 0
  for k = 1, #T - 1 do sm[k] = T[k + 1] - T[k]; local v = 60 / sm[k]; s = s + v; lo = math.min(lo, v); hi = math.max(hi, v) end
  B.T, B.sm, B.avg, B.lo, B.hi = T, sm, s / #sm, lo, hi
end
local function beats()
  local env, N = D.env, D.N
  -- autocorrelation weighted around 120 BPM (or closely around the wanted tempo)
  local hint = P.hint > 20 and P.hint or nil
  local lo, hi = math.floor(FR * 60 / 260), math.ceil(FR * 60 / 40)
  if not hint then lo, hi = math.floor(FR * 60 / 220), math.ceil(FR * 60 / 50) end
  local tau, bestv = 0, 0
  for lag = lo, hi do
    local s = 0
    for i = 1, N - lag do s = s + env[i] * env[i + lag] end
    s = s / (N - lag) * math.exp(-0.5 * (math.log(60 * FR / lag / (hint or 120), 2) / (hint and 0.12 or 1.0)) ^ 2)
    if s > bestv then bestv, tau = s, lag end
    if lag % 4 == 0 then breathe(0.6 + 0.2 * (lag - lo) / (hi - lo)) end
  end
  if tau == 0 then ERR = H("No steady rhythm was found in this item.", "Ebben az elemben nem találtam állandó ritmust.") return end
  -- the playing speeds up and slows down: the tempo every 2 seconds (12 s windows, within 22 % of the global one; the path that
  -- jumps least wins), then the beats are looked for around the tempo of their own place
  local STEP, HALF = math.floor(FR * 2), math.floor(FR * 6)
  local l0, l1 = math.max(2, math.floor(tau / 1.22)), math.ceil(tau * 1.22)
  local cost, from, centre = {}, {}, {}
  for c = 1, math.max(1, math.ceil(N / STEP)) do
    local at = math.min(N, math.floor((c - 0.5) * STEP)); centre[c] = at
    local a, b = math.max(1, at - HALF), math.min(N, at + HALF)
    local s, top = {}, 1e-9
    for lag = l0, l1 do
      local q = 0
      for x = a, b - 2 * lag do local e = env[x]; if e > 0 then q = q + e * (env[x + lag] + 0.5 * env[x + 2 * lag]) end end
      s[lag] = q / math.max(1, b - a - 2 * lag); if s[lag] > top then top = s[lag] end
    end
    cost[c], from[c] = {}, {}
    for lag = l0, l1 do
      local v, w = 0, lag
      if c > 1 then
        v = -math.huge
        for d = -4, 4 do local z = cost[c - 1][lag + d]; if z then z = z - 0.06 * d * d; if z > v then v, w = z, lag + d end end end
      end
      cost[c][lag] = v + s[lag] / top; from[c][lag] = w
    end
    breathe(0.8 + 0.08 * c / (N / STEP))
  end
  local path, bl, bv = {}, tau, -math.huge
  for lag = l0, l1 do if cost[#cost][lag] > bv then bv, bl = cost[#cost][lag], lag end end
  for c = #cost, 1, -1 do path[c] = bl; bl = from[c][bl] end
  -- dynamic-programming beat tracking
  local ALPHA = 400
  local score, back, ln = {}, {}, {}
  local pmin, pmax = math.max(1, math.floor(tau / 2)), math.floor(tau * 2)
  for q = 1, pmax do ln[q] = math.log(q) end
  local c = 1
  for i = 1, N do
    while c < #path - 1 and i > centre[c + 1] do c = c + 1 end
    local a, b = centre[c], centre[math.min(#path, c + 1)]
    local f = b > a and math.max(0, math.min(1, (i - a) / (b - a))) or 0
    local lt = math.log(path[c] + (path[math.min(#path, c + 1)] - path[c]) * f)
    local best, bp = 0, 0
    for q = math.min(pmax, i - 1), pmin, -1 do
      local r = ln[q] - lt
      local v = score[i - q] - ALPHA * r * r
      if v > best or bp == 0 then best, bp = v, i - q end
    end
    score[i] = env[i] + (bp > 0 and best or 0); back[i] = bp
    if i % 1500 == 0 then breathe(0.88 + 0.12 * i / N) end
  end
  local last_i, lv = N, -math.huge
  for i = math.max(1, N - tau), N do if score[i] > lv then lv, last_i = score[i], i end end
  local bt, i = {}, last_i
  while i and i > 0 do bt[#bt + 1] = i; i = back[i] end
  for a = 1, #bt // 2 do bt[a], bt[#bt + 1 - a] = bt[#bt + 1 - a], bt[a] end
  -- drop weak leading and closing beats (count-in noise / silence)
  local ev = {}
  for k, b in ipairs(bt) do ev[k] = env[b] end
  table.sort(ev)
  local med = ev[math.floor((#ev + 1) / 2)] or 0
  while #bt > 4 and env[bt[1]] < 0.3 * med do table.remove(bt, 1) end
  while #bt > 4 and env[bt[#bt]] < 0.3 * med do table.remove(bt) end
  if #bt < 8 then ERR = H("Too few beats were found – try another item (drums work best).", "Túl kevés ütést találtam – próbáld másik elemmel (a dob a legjobb).") return end
  local b = { t = {} }
  for k, v in ipairs(bt) do
    -- finer than the 12 ms frames: the top of the parabola through the onset and its two neighbours
    local l, c, r, f = env[v - 1] or 0, env[v], env[v + 1] or 0, 0
    if c > l and c >= r and c > 0 then f = 0.5 * (l - r) / (l - 2 * c + r) end
    b.t[k] = D.pos + (v - 1 + f) / FR + HOP / SR * 0.5
  end
  B = b; smooth_tempo()
end
local function job(fn) ERR, MSG = nil, nil; JOB = { f = 0, co = coroutine.create(fn) } end
local function start() D, B = nil, nil; P.one, P.hint = 0, 0; job(function() listen(); if D then beats() end end) end
local function again(bpm) if D and bpm >= 40 and bpm <= 260 then B = nil; P.one, P.hint = 0, bpm; job(beats) end end

-- ---------------------------------------------------------------- 5. write the markers
local function write()
  if not (reaper.ValidatePtr2(0, D.item, "MediaItem*") and math.abs(reaper.GetMediaItemInfo_Value(D.item, "D_POSITION") - D.pos) < 0.001) then
    MSG = H("The item was moved or deleted. Press FIND BEATS again.", "Az elem elmozdult vagy törlődött. Nyomd meg újra a ÜTÉSEK KERESÉSE gombot.") return
  end
  local bt, sm = {}, {}
  for k = 1 + P.one, #B.t do bt[#bt + 1] = B.T[k] end        -- the beats before the "one" belong to the lead-in
  for k = 1 + P.one, #B.sm do sm[#sm + 1] = B.sm[k] end
  local BPB = P.bpb
  reaper.Undo_BeginBlock2(0)
  reaper.PreventUIRefresh(1)
  -- keep every item where it is in time while the tempo changes
  local keep = {}
  for k = 0, reaper.CountMediaItems(0) - 1 do
    local it = reaper.GetMediaItem(0, k)
    keep[#keep + 1] = { it, reaper.GetMediaItemInfo_Value(it, "C_BEATATTACHMODE") }
    reaper.SetMediaItemInfo_Value(it, "C_BEATATTACHMODE", 0)
  end
  for k = reaper.CountTempoTimeSigMarkers(0) - 1, 0, -1 do reaper.DeleteTempoTimeSigMarker(0, k) end
  -- before the first beat: whole beats at a steady tempo; when they do not fill whole bars, a short pickup bar
  -- (e.g. 2/4) comes right before the first found beat, so the first beat is the "one" of a bar
  local t0 = bt[1]
  local nb = math.floor(t0 / sm[1] + 0.5)
  if nb == 0 and t0 > 0.02 and 60 / t0 <= 600 then nb = 1 end
  local r = nb % BPB
  local sig_at_first = 0
  if nb == 0 then
    reaper.SetTempoTimeSigMarker(0, -1, 0, -1, -1, 60 / sm[1], BPB, 4, false)
  else
    local pre = 60 * nb / t0
    if r == 0 then
      reaper.SetTempoTimeSigMarker(0, -1, 0, -1, -1, pre, BPB, 4, false)
    else
      local tp = t0 - r * t0 / nb                     -- start of the pickup bar
      if tp > 0.0005 then reaper.SetTempoTimeSigMarker(0, -1, 0, -1, -1, pre, BPB, 4, false) end
      reaper.SetTempoTimeSigMarker(0, -1, math.max(0, tp), -1, -1, pre, r, 4, false)
      sig_at_first = BPB
    end
  end
  local step, n = P.bar and BPB or 1, 0
  for k = 1, #sm, step do
    -- between two markers the grid takes exactly the played time, so it does not drift away from the beats
    local e = math.min(#bt, k + step)
    local bpm = 60 * (e - k) / (bt[e] - bt[k])
    reaper.SetTempoTimeSigMarker(0, -1, bt[k], -1, -1, bpm, k == 1 and sig_at_first or 0, (k == 1 and sig_at_first > 0) and 4 or 0, false)
    n = n + 1
  end
  for _, kv in ipairs(keep) do
    if reaper.ValidatePtr2(0, kv[1], "MediaItem*") then reaper.SetMediaItemInfo_Value(kv[1], "C_BEATATTACHMODE", kv[2]) end
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateTimeline()
  reaper.Undo_EndBlock2(0, "IYLAV: Tempo Tool", -1)
  MSG = string.format(H("Written: %d tempo markers. The grid and the metronome follow the playing. (Cmd+Z takes it back)", "Beírva: %d tempójelölő. A rács és a metronóm követi a játékot. (Cmd+Z visszavonja)"), n)
end

-- ---------------------------------------------------------------- the window
local WW, HH = 900, 500
local GX, GY, GW, GH, G2 = 20, 64, 860, 150, 76
local C_B, C_T = { 1.0, 0.37, 0.24 }, { 1.0, 0.80, 0.42 }
local function pos() return (reaper.GetPlayState() & 1) == 1 and reaper.GetPlayPosition() or reaper.GetCursorPosition() end
local function graph(U)
  U.well(GX, GY, GW, GH); U.well(GX, GY + GH + 6, GW, G2)
  if not D or JOB then
    local t = JOB and string.format(H("Listening …  %d %%", "Figyelem …  %d %%"), math.floor(JOB.f * 100)) or ERR or ""
    U.note(t, GX + 40, GY + 50, GW - 80, 19, U.CREAM)
    if JOB then U.col(U.GRID); U.box(GX + 40, GY + 88, GW - 80, 8); U.col(C_B); U.box(GX + 40, GY + 88, (GW - 80) * JOB.f, 8) end
    return
  end
  local n, x0, S = math.floor(GW * U.S()), U.px(GX), U.S()
  local mid = U.py(GY + GH / 2 + 8)
  -- the waveform in view
  U.col({ 0.52, 0.19, 0.13 })
  for i = 0, n - 1 do
    local a = math.floor((D.view + i / n * D.span) * FR) + 1
    local b, m = math.max(a, math.floor((D.view + (i + 1) / n * D.span) * FR)), 0
    for k = a, math.min(b, D.N) do m = math.max(m, D.pk[k]) end
    local h = m * (GH / 2 - 14) * S
    gfx.line(x0 + i, mid - h, x0 + i, mid + h, 0)
  end
  local function X(t) return (t - D.pos - D.view) / D.span * GW end
  if B then
    U.font(12.5, true)
    local px_beat = GW / D.span * 60 / B.avg
    for k, t in ipairs(B.T) do
      local x = X(t)
      if x >= 0 and x <= GW then
        local j = k - 1 - P.one
        local one = j >= 0 and j % P.bpb == 0
        U.col(C_B, j < 0 and 0.25 or one and 1 or 0.55)
        if one or px_beat > 4 then gfx.line(x0 + x * S, U.py(GY + (one and 18 or 30)), x0 + x * S, U.py(GY + GH), 0); if one then gfx.line(x0 + x * S + 1, U.py(GY + 18), x0 + x * S + 1, U.py(GY + GH), 0) end end
        if one and px_beat * P.bpb > 26 then U.text(j // P.bpb + 1, GX + x - 10, GY + 3, 1, 21) end
      end
    end
    -- the tempo of the whole item; the lighter part = what the waveform shows
    local g0 = GY + GH + 6
    U.col({ 1, 1, 1 }, 0.09); U.box(GX + D.view / D.len * GW, g0, math.max(2, D.span / D.len * GW), G2)
    local lo, hi = B.lo, B.hi
    if hi - lo < 6 then local c = (hi + lo) / 2; lo, hi = c - 3, c + 3 end
    local function Y(v) return U.py(g0 + G2 - 10 - (v - lo) / (hi - lo) * (G2 - 26)) end
    U.col(C_T)
    local lx, ly
    for k, v in ipairs(B.sm) do
      local x, y = x0 + (B.T[k] - D.pos) / D.len * GW * S, Y(60 / v)
      if lx then gfx.line(lx, ly, x, y, 1); gfx.line(lx, ly + 1, x, y + 1, 1) end
      lx, ly = x, y
    end
    U.font(12); U.col(U.GTXT)
    U.text(string.format("%.1f BPM", B.hi), GX + 4, g0 + 2); U.text(string.format("%.1f BPM", B.lo), GX + 4, g0 + G2 - 16)
  end
  local p = pos()
  U.col({ 1, 0.95, 0.8 }, 0.85)
  local x = X(p); if x >= 0 and x <= GW then gfx.line(x0 + x * S, U.py(GY), x0 + x * S, U.py(GY + GH), 0) end
  local q = (p - D.pos) / D.len; if q >= 0 and q <= 1 then gfx.line(x0 + q * GW * S, U.py(GY + GH + 6), x0 + q * GW * S, U.py(GY + GH + 6 + G2), 0) end
  local m, _, cap, pr = U.mouse()
  local function view(v) D.view = math.max(0, math.min(D.len - D.span, v)) end
  if U.over(GX, GY, GW, GH) then
    if pr then reaper.SetEditCurPos(D.pos + D.view + (m - GX) / GW * D.span, true, true) end
    U.tip(GX, GY, GW, GH, { H("BEATS", "ÜTÉSEK"), H("The lines are the found beats, the numbered ones the bars. Mouse wheel = zoom, click = the cursor goes there: play and see whether the lines fall on the beat.",
      "A vonalak a megtalált ütések, a számozottak az ütemek. Görgő = nagyítás, kattintás = oda ugrik a kurzor: játszd le, és nézd, az ütésekre esnek-e a vonalak.") })
  elseif U.over(GX, GY + GH + 6, GW, G2) then
    if (cap & 1) == 1 then view((m - GX) / GW * D.len - D.span / 2) end
    U.tip(GX, GY + GH + 6, GW, G2, { H("TEMPO", "TEMPÓ"), H("The tempo through the whole recording. Click or drag = the part shown above.", "A tempó az egész felvételen. Kattintás vagy húzás = a fent látható rész.") })
  end
  D.zoom = function(w)
    local f = (m - GX) / GW
    local at = D.view + f * D.span
    D.span = math.max(2, math.min(D.len, D.span * (w > 0 and 0.8 or 1.25))); view(at - f * D.span)
  end
end
local function draw(U)
  graph(U)
  local y, ok = 316, B ~= nil and not JOB
  U.title(H("BEATS IN A BAR", "ÜTÉS EGY ÜTEMBEN"), 20, y, 250)
  local v = U.choice(20, y + 34, 250, 30, { { 2, "2" }, { 3, "3" }, { 4, "4" }, { 5, "5" }, { 6, "6" }, { 7, "7" } }, P.bpb, { H("BEATS IN A BAR", "ÜTÉS EGY ÜTEMBEN"), H("4 = four-four, 3 = waltz, 6 = six-eight counted in six.", "4 = négynegyed, 3 = keringő, 6 = hatnyolcad hatra számolva.") })
  if v then P.bpb = v; P.one = P.one % v; MSG = nil end
  if U.key(20, y + 74, 60, 30, "‹ 1", false, { H("WHERE IS THE ONE?", "HOL AZ EGY?"), H("Moves the bar lines back by one beat.", "Egy ütéssel előbbre teszi az ütemvonalakat.") }, not ok) then P.one = (P.one - 1) % P.bpb; MSG = nil end
  if U.key(210, y + 74, 60, 30, "1 ›", false, { H("WHERE IS THE ONE?", "HOL AZ EGY?"), H("Moves the bar lines on by one beat – until the numbered lines fall on the first beat of the bar.", "Egy ütéssel hátrébb teszi az ütemvonalakat – addig nyomd, amíg a számozott vonalak az ütem első ütésére esnek.") }, not ok) then P.one = (P.one + 1) % P.bpb; MSG = nil end
  U.font(14); U.col(U.INK2); U.text(H("move the one", "az egy helye"), 84, y + 80, 1, 122)
  U.title(H("TEMPO", "TEMPÓ"), 300, y, 150)
  if U.key(300, y + 34, 72, 30, "÷ 2", false, { "÷ 2", H("Found twice too fast? This looks for the beats again at half the tempo.", "Kétszer olyan gyorsnak találta? Ez fele tempóval keresi újra az ütéseket.") }, not ok or B.avg / 2 < 40) then local v = B.avg / 2; W.after = function() again(v) end end
  if U.key(378, y + 34, 72, 30, "× 2", false, { "× 2", H("Found half as fast? This looks for the beats again at double the tempo.", "Fele olyan gyorsnak találta? Ez dupla tempóval keresi újra az ütéseket.") }, not ok or B.avg * 2 > 260) then local v = B.avg * 2; W.after = function() again(v) end end
  if U.key(300, y + 74, 150, 30, H("TYPE THE TEMPO", "TEMPÓ BEÍRÁSA"), false, { H("TYPE THE TEMPO", "TEMPÓ BEÍRÁSA"), H("You know roughly how fast it is: the beats are looked for close to that.", "Ha nagyjából tudod, milyen gyors: annak a közelében keresi az ütéseket.") }, not D or JOB ~= nil) then
    W.after = function()
      local r, s = reaper.GetUserInputs(TITLE, 1, H("Tempo is about (BPM):", "A tempó kb. (BPM):"), B and string.format("%.0f", B.avg) or "120")
      local b = r and tonumber((s:gsub(",", "."):match("%d+%.?%d*")))
      if b then again(b) end
    end
  end
  U.title(H("MARKERS", "JELÖLŐK"), 480, y, 130)
  local mk = U.choice(480, y + 34, 130, 30, { { false, H("BEAT", "ÜTÉS") }, { true, H("BAR", "ÜTEM") } }, P.bar, { H("MARKERS", "JELÖLŐK"), H("BEAT = a tempo marker on every beat, follows the playing closely. BAR = one per bar, calmer.", "ÜTÉS = tempójelölő minden ütésen, szorosan követi a játékot. ÜTEM = ütemenként egy, nyugodtabb.") })
  if mk ~= nil then P.bar = mk; save(); MSG = nil end
  U.font(14); U.col(U.INK2); U.text(H("Smoothing", "Simítás"), 480, y + 80, 0, 62)
  if U.key(544, y + 74, 20, 30, "−", false, { H("SMOOTHING", "SIMÍTÁS"), H("Over how many beats the tempo is evened out. 1 = every beat exactly as played.", "Hány ütésen át simítsa a tempót. 1 = minden ütés pontosan úgy, ahogy játszottad.") }) then P.smooth = math.max(1, P.smooth - 2); save(); if B then smooth_tempo() end end
  U.font(16, true); U.col(U.INK); U.text(P.smooth, 564, y + 80, 1, 26)
  if U.key(590, y + 74, 20, 30, "+", false, { H("SMOOTHING", "SIMÍTÁS"), H("Over how many beats the tempo is evened out. 1 = every beat exactly as played.", "Hány ütésen át simítsa a tempót. 1 = minden ütés pontosan úgy, ahogy játszottad.") }) then P.smooth = math.min(9, P.smooth + 2); save(); if B then smooth_tempo() end end
  if U.key(640, y, 240, 30, H("FIND BEATS", "ÜTÉSEK KERESÉSE"), false, { H("FIND BEATS", "ÜTÉSEK KERESÉSE"), H("Listens to the selected audio item from the start.", "Elölről meghallgatja a kijelölt audio elemet.") }, JOB ~= nil) then W.after = start end
  if U.key(640, y + 40, 240, 64, H("APPLY", "ALKALMAZ"), ok, { H("APPLY", "ALKALMAZ"), H("Writes these beats as the project's tempo. The recordings stay where they are; the old tempo markers are replaced. One undo step.",
    "Ezeket az ütéseket írja be a projekt tempójának. A felvételek a helyükön maradnak, a régi tempójelölőket lecseréli. Egy visszavonási lépés.") }, not ok) then write() end
  local t = MSG or (ok and string.format(H("%d beats, about %.1f BPM (%.1f – %.1f). Not written yet.", "%d ütés, kb. %.1f BPM (%.1f – %.1f). Még nincs beírva."), #B.t, B.avg, B.lo, B.hi)) or (D and not JOB and ERR) or ""
  U.font(16); U.col(U.INK); U.text(t, 20, HH - 44, 0, WW - 40)
end
local last, lp = 0, -1
W.open({ title = TITLE, id = ID, head = "TEMPO TOOL", w = WW, h = HH, accent = C_B, draw = draw, sub = function() return D and D.name or "" end,
  tick = function(now)
    if JOB then
      local t0 = reaper.time_precise()
      repeat
        local ok, err = coroutine.resume(JOB.co, JOB.a)
        JOB.a = nil
        if not ok then ERR = tostring(err); JOB = nil return true end
        if type(err) == "table" then
          JOB.buf = JOB.buf or reaper.new_array(16384)
          JOB.buf.clear()
          reaper.GetAudioAccessorSamples(err[1], SR, 2, err[2], err[3], JOB.buf)
          JOB.a = JOB.buf.table(1, err[3] * 2)
        end
        if coroutine.status(JOB.co) == "dead" then JOB = nil return true end
      until reaper.time_precise() - t0 > 0.03
      return true
    end
    if D and reaper.EnumProjects(-1, "") ~= D.proj then D, B = nil, nil; ERR = H("The project was changed. Press FIND BEATS.", "Másik projekt lett aktív. Nyomd meg a ÜTÉSEK KERESÉSE gombot.") return true end
    if D and now - last > 0.04 then
      local p = pos()
      if p ~= lp then
        lp, last = p, now
        if (reaper.GetPlayState() & 1) == 1 and D.span < D.len then          -- the view follows the playback
          local q = p - D.pos
          if q >= 0 and q <= D.len and (q < D.view or q > D.view + D.span * 0.95) then D.view = math.max(0, math.min(D.len - D.span, q - D.span * 0.05)) end
        end
        return true
      end
    end
  end,
  wheel = function(w) if D and D.zoom and W.U.over(GX, GY, GW, GH) then D.zoom(w) return true end end })
start()
