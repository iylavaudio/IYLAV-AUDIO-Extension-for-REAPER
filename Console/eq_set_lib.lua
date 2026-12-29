-- eq_set_lib.lua – fills REAPER's ReaEQ with a whole curve (1.101.482): the headphone correction (headphone_lib.lua), Tone Match and FROM A SONG.
-- The sound is ReaEQ's. A band = { type, frequency, gain dB, width }; types as in REAPER's API: 0 high-pass, 1 low shelf, 2 bell, 3 notch, 4 high shelf, 5 low-pass
--   E = dofile(dir .. "eq_set_lib.lua").init(L, RU)
local E = {}
local L, RU
-- ReaEQ's own numbers for the types in its state (REAPER 7.86)
local CODE = { [0] = 4, 0, 8, 6, 1, 3 }

-- widths for ReaEQ: from the Q of the cookbook's filters to octaves (bells), to the slope number of its shelves
function E.bw_bell(q, f, sr)
  local w = 2 * math.pi * math.min(f, sr * 0.45) / sr
  local x = 1 / (2 * q)
  return math.log(x + math.sqrt(x * x + 1)) * 2 / math.log(2) * math.sin(w) / w
end
function E.bw_shelf(q, g)
  local A = 10 ^ (g / 40)
  return math.sqrt(math.max(1 / 1.2, (1 / (q * q) - 2) / (A + 1 / A) + 1))
end
function E.rate()
  local sr = tonumber(select(2, reaper.GetAudioDeviceInfo("SRATE", "")))
  if not sr or sr < 8000 then sr = reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false) end
  return sr and sr >= 8000 and sr or 48000
end
function E.db(bands, f, sr)
  local s = 0
  for _, b in ipairs(bands) do s = s + RU.eq_mag(RU.eq_coef(b[1], b[2], b[3], b[4], sr), f, sr) end
  return s
end

-- the whole curve into a ReaEQ. Its state is read, the records are exchanged, the rest of it stays; true only when REAPER shows the bands afterwards
function E.write(tr, fx, bands, out)
  local m = RU.model(tr, fx)
  if not m or m.kind ~= "reaeq" or #bands < 2 then return false end
  local ok, c = reaper.TrackFX_GetNamedConfigParm(tr, fx, "vst_chunk")
  if not ok or not c or c == "" then return false end
  local fr = {}
  for i, b in ipairs(m.bands) do RU.read(tr, fx, b.FREQ); fr[i] = b.FREQ.v end
  local s = RU.b64d(c)
  local cp, r0, st = RU.eq_records(s, fr)
  if not cp or st ~= 33 then return false end
  local rec = {}
  for i, b in ipairs(bands) do rec[i] = string.pack("<i4i4dddB", CODE[b[1]] or 8, 1, b[2], 10 ^ (b[3] / 20), b[4], 1) end
  s = s:sub(1, cp - 1) .. string.pack("<i4", #bands) .. table.concat(rec) .. s:sub(r0 + #fr * st)
  reaper.TrackFX_SetNamedConfigParm(tr, fx, "vst_chunk", RU.b64e(s))
  local n = RU.model(tr, fx)
  local good = n and #n.bands == #bands
  if good then
    for i, b in ipairs(bands) do
      RU.read(tr, fx, n.bands[i].FREQ); RU.read(tr, fx, n.bands[i].GAIN)
      if math.abs((n.bands[i].FREQ.v or 0) - b[2]) > 0.06 + b[2] * 1e-3 or math.abs((n.bands[i].GAIN.v or 99) - b[3]) > 0.06 then good = false end
    end
  end
  if not good then reaper.TrackFX_SetNamedConfigParm(tr, fx, "vst_chunk", c) return false end
  E.out(tr, fx, out or 0)
  return true
end
function E.out(tr, fx, db)
  local m = RU.model(tr, fx)
  local it = m and RU.find(m, "OUTPUT", "OUTPUT")
  if it then L.set_value(tr, fx, it.p, math.max(-24, math.min(12, db))) end
end
-- the gains of every band × r (another AMOUNT): what was changed by hand stays in proportion. Written into the state, not through the knobs: those
-- round to 0.1 dB, and going back and forth would creep
function E.scale(tr, fx, r)
  local m = RU.model(tr, fx); if not m or m.kind ~= "reaeq" then return false end
  local ok, c = reaper.TrackFX_GetNamedConfigParm(tr, fx, "vst_chunk")
  if not ok or not c or c == "" then return false end
  local fr = {}
  for i, b in ipairs(m.bands) do RU.read(tr, fx, b.FREQ); fr[i] = b.FREQ.v end
  local s = RU.b64d(c)
  local cp, r0, st = RU.eq_records(s, fr)
  if not cp or st ~= 33 then return false end
  for i = 1, #fr do
    local a = r0 + (i - 1) * st
    local code, g = string.unpack("<i4", s, a), string.unpack("<d", s, a + 16)
    if (code == CODE[1] or code == CODE[2] or code == CODE[4]) and g > 0.0001 then
      local db = math.max(-18, math.min(18, 20 * math.log(g, 10) * r))
      s = s:sub(1, a + 15) .. string.pack("<d", 10 ^ (db / 20)) .. s:sub(a + 24)
    end
  end
  reaper.TrackFX_SetNamedConfigParm(tr, fx, "vst_chunk", RU.b64e(s))
  local n = RU.model(tr, fx)
  if n and #n.bands == #fr then return true end
  reaper.TrackFX_SetNamedConfigParm(tr, fx, "vst_chunk", c)
  return false
end

-- a wanted curve in third-octave bands → at most n broad bands: a shelf at each end, bells in between. Starts where the difference is largest,
-- then every value is moved in ever smaller steps as long as the difference (30 Hz – 16 kHz) gets smaller
function E.fit(gains, freqs, n, sr)
  n, sr = n or 8, sr or 48000
  local P = {}
  for i, f in ipairs(freqs) do if f >= 28 and f <= 17000 then P[#P + 1] = { f, gains[i] or 0 } end end
  local function resp(b) local o = {}; local k = RU.eq_coef(b[1], b[2], b[3], b[4], sr); for i, p in ipairs(P) do o[i] = RU.eq_mag(k, p[1], sr) end return o end
  local B, R = {}, {}
  local PEN = 0.12                                      -- large gains cost a little, so two bands do not work against each other
  local function sum(skip) local s = {}; for i = 1, #P do s[i] = 0; for k, r in ipairs(R) do if k ~= skip then s[i] = s[i] + r[i] end end end return s end
  local function err(base, r) local e = 0; for i, p in ipairs(P) do local d = p[2] - base[i] - r[i]; e = e + d * d end return e end
  local function put(b) B[#B + 1] = b; R[#R + 1] = resp(b) end
  local function mean(a, b) local s, c = 0, 0; for _, p in ipairs(P) do if p[1] >= a and p[1] <= b then s = s + p[2]; c = c + 1 end end return c > 0 and s / c or 0 end
  put({ 1, 90, mean(28, 70), 1 }); put({ 4, 9000, mean(11000, 17000), 1 })
  local function polish(rounds)
    local st = { 0.35, 1.5, 0.35 }
    for _ = 1, rounds do
      local better = false
      for k, b in ipairs(B) do
        local base = sum(k); local e0 = err(base, R[k]) + PEN * b[3] * b[3]
        for q = 1, 3 do
          for _, d in ipairs({ 1, -1 }) do
            local t = { b[1], b[2], b[3], b[4] }
            if q == 1 then t[2] = t[2] * 2 ^ (d * st[1]) elseif q == 2 then t[3] = t[3] + d * st[2] else t[4] = t[4] * 2 ^ (d * st[3]) end
            if t[1] == 1 then t[2] = math.max(40, math.min(300, t[2])) elseif t[1] == 4 then t[2] = math.max(5000, math.min(14000, t[2])) else t[2] = math.max(35, math.min(12000, t[2])) end
            t[3] = math.max(-12, math.min(12, t[3])); t[4] = math.max(t[1] == 2 and 0.4 or 0.92, math.min(t[1] == 2 and 3 or 2, t[4]))
            local r = resp(t); local e = err(base, r) + PEN * t[3] * t[3]
            if e < e0 - 1e-6 then B[k], R[k], e0, better = t, r, e, true; b = t end
          end
        end
      end
      if not better then st[1], st[2], st[3] = st[1] * 0.5, st[2] * 0.5, st[3] * 0.5; if st[2] < 0.03 then break end end
    end
  end
  polish(30)
  while #B < n do
    local s, at, mx = sum(), 1, 0
    for i, p in ipairs(P) do local d = p[2] - s[i]; if math.abs(d) > math.abs(mx) then mx, at = d, i end end
    if math.abs(mx) < 0.3 then break end
    put({ 2, math.min(12000, math.max(35, P[at][1])), mx, 1 }); polish(25)
  end
  polish(60)
  local out = {}
  for _, b in ipairs(B) do if math.abs(b[3]) >= 0.15 or b[1] ~= 2 then out[#out + 1] = { b[1], math.floor(b[2] * 10 + 0.5) / 10, math.floor(b[3] * 10 + 0.5) / 10, math.floor(b[4] * 100 + 0.5) / 100 } end end
  table.sort(out, function(a, b) return a[2] < b[2] end)
  return out
end
-- the bands as they stand in the plug-in now
function E.read(tr, fx)
  local m, o = RU.model(tr, fx), {}
  if not m or m.kind ~= "reaeq" then return o end
  for i, b in ipairs(m.bands) do
    RU.read(tr, fx, b.FREQ); RU.read(tr, fx, b.GAIN); RU.read(tr, fx, b.WIDTH)
    if L.eq_band_on(tr, fx, b.idx) then o[#o + 1] = { RU.eq_type(tr, fx, b), b.FREQ.v or 1000, math.max(-90, b.GAIN.v or 0), b.WIDTH.v or 1 } end
  end
  return o
end
function E.amount(bands, k) local o = {}; for i, b in ipairs(bands) do o[i] = { b[1], b[2], b[3] * k, b[4] } end return o end
-- ---------------------------------------------------------------- Tone Match: 31 wanted differences → a ReaEQ with a few broad bands
E.REA = "ReaEQ (Cockos)"
E.B31 = {}; for b = 0, 30 do E.B31[b + 1] = 1000 * 2 ^ ((b - 17) / 3) end
function E.tone(tr, fx, gains, k, out) return E.write(tr, fx, E.amount(E.fit(gains, E.B31, 8, E.rate()), k / 100), out) end
function E.tone_k(tr) local _, v = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleTone", "", false); return tonumber(v) or 50 end
function E.set_tone_k(tr, k) reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleTone", string.format("%g", k), true) end
-- another AMOUNT (1 … 100 %): every gain in proportion, so what was changed by hand stays
function E.tone_amount(tr, fx, k)
  k = math.max(1, math.min(100, k))
  if not E.scale(tr, fx, k / math.max(1, E.tone_k(tr))) then return end
  E.set_tone_k(tr, k)
end
function E.init(l, ru) L, RU = l, ru; return E end
return E
