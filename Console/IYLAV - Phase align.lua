-- IYLAV – Phase align: time- and polarity-align several microphones of the same source
-- (kick in / out, snare top / bottom, overheads to the snare, DI + amp mic, bass DI + amp).
-- The first selected track is the reference. For every other selected track the script finds the delay
-- (cross-correlation, ±15 ms, sub-sample peak) and the polarity, then sets the track's media playback offset
-- (track routing > "Media playback offset") and polarity (Ø). Nothing in the audio files is changed;
-- "Reset" sets the offsets back. Analysis window: the time selection, or the loudest part of the reference.
-- Hungarian menus when the user chose HU (lang_lib); sorszámok nem változnak
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _sm = gfx.showmenu; gfx.showmenu = function(s) return _sm(_LG.trmenu(s)) end
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
local TITLE = "IYLAV – Phase align"
local MAXMS, N = 15, 16384

local trs = {}
for i = 0, reaper.CountSelectedTracks(0) - 1 do trs[#trs + 1] = reaper.GetSelectedTrack(0, i) end

-- the Console Mixer passes the track whose menu was used as the reference
do
  local g = reaper.GetExtState("Console", "phase_ref")
  reaper.DeleteExtState("Console", "phase_ref", false)
  if g ~= "" then
    for k, tr in ipairs(trs) do
      if reaper.GetTrackGUID(tr) == g and k > 1 then table.remove(trs, k); table.insert(trs, 1, tr); break end
    end
  end
end

local function tname(tr) local _, n = reaper.GetTrackName(tr); return n end

local function menu()
  local x, y = reaper.GetMousePosition()
  gfx.init(TITLE, 0, 0, 0, x, y)
  if reaper.JS_Window_Find then
    local h = reaper.JS_Window_Find(TITLE, true)
    if h then reaper.JS_Window_SetOpacity(h, "ALPHA", 0) end
  end
  gfx.x, gfx.y = 0, 0
  local r = gfx.showmenu("#PHASE ALIGN – first selected track = reference||Align the selected tracks to the first one|Reset the offsets / polarity of the selected tracks")
  gfx.quit()
  return r
end

if #trs < 2 then
  reaper.MB("Select the reference track first (e.g. Kick In, Snare Top, the DI), then Cmd/Ctrl-click the other microphones of the same source, and run this again.", TITLE, 0)
  return
end
local pick = menu()
if pick == 3 then
  reaper.Undo_BeginBlock2(0)
  for k = 2, #trs do
    reaper.SetMediaTrackInfo_Value(trs[k], "D_PLAY_OFFSET", 0)
    reaper.SetMediaTrackInfo_Value(trs[k], "I_PLAY_OFFSET_FLAG", 1)
    reaper.SetMediaTrackInfo_Value(trs[k], "B_PHASE", 0)
  end
  reaper.Undo_EndBlock2(0, "IYLAV: phase align reset", -1)
  return
elseif pick ~= 2 then return end

local sr = tonumber(reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false)) or 0
if sr < 8000 then sr = 48000 end
local LAG = math.floor(MAXMS / 1000 * sr)

-- analysis without the current offsets
local saved = {}
for k, tr in ipairs(trs) do
  saved[k] = reaper.GetMediaTrackInfo_Value(tr, "I_PLAY_OFFSET_FLAG")
  reaper.SetMediaTrackInfo_Value(tr, "I_PLAY_OFFSET_FLAG", (math.floor(saved[k]) | 1))
end

local function read_mono(tr, t0, n)
  local acc = reaper.CreateTrackAudioAccessor(tr)
  local ch = 2
  local buf = reaper.new_array(n * ch)
  reaper.GetAudioAccessorSamples(acc, sr, ch, t0, n, buf)
  reaper.DestroyAudioAccessor(acc)
  local t = buf.table()
  local out, mean = {}, 0
  for i = 1, n do local v = (t[2 * i - 1] + t[2 * i]) * 0.5; out[i] = v; mean = mean + v end
  mean = mean / n
  for i = 1, n do out[i] = out[i] - mean end
  return out
end

-- window: time selection, else the loudest of the first 3 minutes of the reference
local ts0, ts1 = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
local t0
if ts1 - ts0 > 0.05 then t0 = ts0
else
  local best, bt = -1, 0
  local plen = math.min(reaper.GetProjectLength(0), 180)
  local step = N / sr
  local tt = 0
  while tt + step < plen do
    local x = read_mono(trs[1], tt, 2048)
    local e = 0
    for i = 1, #x do e = e + x[i] * x[i] end
    if e > best then best, bt = e, tt end
    tt = tt + step / 2
  end
  t0 = math.max(0, bt - 0.02)
end

local ref = read_mono(trs[1], t0, N + 2 * LAG)
local res = {}
for k = 2, #trs do
  local y = read_mono(trs[k], t0, N + 2 * LAG)
  local ex, ey = 0, 0
  for i = LAG + 1, LAG + N do ex = ex + ref[i] * ref[i]; ey = ey + y[i] * y[i] end
  local norm = math.sqrt(ex * ey)
  local bestv, bestl, cs = 0, 0, {}
  for l = -LAG, LAG do
    local s = 0
    for i = LAG + 1, LAG + N do s = s + ref[i] * y[i + l] end
    cs[l] = s
    if math.abs(s) > math.abs(bestv) then bestv, bestl = s, l end
  end
  -- sub-sample peak (parabola through the three points around the maximum)
  local frac = 0
  if cs[bestl - 1] and cs[bestl + 1] then
    local a, b, c = math.abs(cs[bestl - 1]), math.abs(cs[bestl]), math.abs(cs[bestl + 1])
    local den = a - 2 * b + c
    if den ~= 0 then frac = 0.5 * (a - c) / den end
  end
  local lag = bestl + frac
  res[#res + 1] = { tr = trs[k], lag = lag, ms = lag / sr * 1000, flip = bestv < 0,
    corr = (norm > 0) and math.abs(bestv) / norm or 0, silent = norm == 0 }
end
for k, tr in ipairs(trs) do reaper.SetMediaTrackInfo_Value(tr, "I_PLAY_OFFSET_FLAG", saved[k]) end

local lines = { "Reference: " .. tname(trs[1]) .. string.format("   (window at %.2f s)", t0), "" }
for _, r in ipairs(res) do
  if r.silent then lines[#lines + 1] = tname(r.tr) .. ": no audio in the window – skipped"
  else
    lines[#lines + 1] = string.format("%s: %+.2f ms (%+.1f samples)%s, match %d %%%s", tname(r.tr), r.ms, r.lag,
      r.flip and ", polarity flipped" or "", math.floor(r.corr * 100 + 0.5),
      (math.abs(r.ms) >= MAXMS - 0.05) and "  – at the search limit, check by ear" or "")
  end
end
lines[#lines + 1] = ""
lines[#lines + 1] = "Apply? (media playback offset + polarity of each track; Reset sets them back)"
if reaper.MB(table.concat(lines, "\n"), TITLE, 4) ~= 6 then return end

-- the reference may be shifted itself: the others follow it (flag bit 1 = off, bit 2 = the value is in samples)
local refofs = 0
do
  local fl = math.floor(reaper.GetMediaTrackInfo_Value(trs[1], "I_PLAY_OFFSET_FLAG"))
  if fl & 1 == 0 then
    refofs = reaper.GetMediaTrackInfo_Value(trs[1], "D_PLAY_OFFSET")
    if fl & 2 ~= 0 then refofs = refofs / sr end
  end
end
reaper.Undo_BeginBlock2(0)
for _, r in ipairs(res) do
  if not r.silent then
    -- the track arrives r.lag samples late → play it r.lag samples earlier
    reaper.SetMediaTrackInfo_Value(r.tr, "I_PLAY_OFFSET_FLAG", 0)       -- active, in seconds
    reaper.SetMediaTrackInfo_Value(r.tr, "D_PLAY_OFFSET", refofs - r.lag / sr)
    -- the analysis reads the audio before the polarity switch, so the result is relative to the reference's own Ø
    local refph = reaper.GetMediaTrackInfo_Value(trs[1], "B_PHASE") == 1
    local want = (refph ~= r.flip)
    reaper.SetMediaTrackInfo_Value(r.tr, "B_PHASE", want and 1 or 0)
  end
end
reaper.Undo_EndBlock2(0, "IYLAV: phase align", -1)
