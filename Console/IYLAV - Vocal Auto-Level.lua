-- IYLAV – Vocal Auto-Level: rides the level of the selected vocal track(s) against the music and writes it as
-- Trim Volume automation (your own fader automation stays free). Quiet words come up, loud ones go down,
-- within the range you set; breaths and gaps are left alone (the gain holds).
-- Method: RMS level of the vocal (50 ms frames) and of the music (the other unmuted tracks with audio, each
-- weighted by its fader) → wanted gain = (music + balance) − vocal, limited to ±range, smoothed with separate
-- rise / fall times, only while the vocal sings. The balance defaults to the current average, so the overall
-- mix stays where you put it – only the ups and downs are evened out.
-- Since 1.101.484 in a window (win_lib.lua): measured once, then every setting shows its result at once; nothing is written before APPLY.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local W = dofile(dir .. "win_lib.lua")
local H = W.H
local TITLE, ID = "IYLAV – Vocal Auto-Level", "IYLAVVocalLevel"
local SR, HOP = 4000, 200               -- 50 ms frames
local FR = SR / HOP

local P = { range = 6, speed = 2, bal = nil, ts = false }
do
  local a, b, c, d = reaper.GetExtState(ID, "set"):match("^([%d%.]+)|(%d)|([%-%d%.]*)|(%d)$")
  if a then P.range, P.speed, P.bal, P.ts = tonumber(a), math.max(1, math.min(3, tonumber(b))), tonumber(c), d == "1" end
end
local function save() reaper.SetExtState(ID, "set", string.format("%g|%d|%s|%d", P.range, P.speed, P.bal and string.format("%g", P.bal) or "", P.ts and 1 or 0), true) end

-- ---------------------------------------------------------------- measuring (in pieces, the window stays alive)
local R, JOB, MSG, ERR = nil, nil, nil, nil
local function db(ms) return 10 * math.log(ms + 1e-12, 10) end
-- mean square per frame of one track (pre-FX audio of its items), times gain²
local function track_ms(tr, gain2, into, len, step)
  local acc = reaper.CreateTrackAudioAccessor(tr)
  local CH = 8000
  local pos, fi, e, c = 0, 1, 0, 0
  local total = math.floor(len * SR)
  while pos < total do
    local n = math.min(CH, total - pos)
    local a = coroutine.yield({ acc, pos / SR, n })       -- the main loop reads: REAPER's audio reading gives nothing inside a coroutine
    for i = 1, n do
      local x = (a[2 * i - 1] + a[2 * i]) * 0.5
      e = e + x * x; c = c + 1
      if c == HOP then into[fi] = (into[fi] or 0) + e / HOP * gain2; fi = fi + 1; e, c = 0, 0 end
    end
    pos = pos + n
    if step(pos / total) == false then reaper.DestroyAudioAccessor(acc) return false end
  end
  reaper.DestroyAudioAccessor(acc)
  return true
end
local function has_audio(tr)
  for j = 0, reaper.CountTrackMediaItems(tr) - 1 do
    local tk = reaper.GetActiveTake(reaper.GetTrackMediaItem(tr, j))
    if tk and not reaper.TakeIsMIDI(tk) then return true end
  end
  return false
end
local function measure()
  local voc, mus, sel = {}, {}, {}
  for i = 0, reaper.CountSelectedTracks(0) - 1 do local tr = reaper.GetSelectedTrack(0, i); sel[tr] = true; if has_audio(tr) then voc[#voc + 1] = tr end end
  if #voc == 0 then ERR = H("Select the vocal track (or several) with a recording on it, then press MEASURE.", "Jelöld ki az énekesávot (vagy többet), amelyen felvétel van, aztán nyomd meg a MÉRÉS gombot.") return end
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if not sel[tr] and reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") == 0 and has_audio(tr) then mus[#mus + 1] = tr end
  end
  if #mus == 0 then ERR = H("There is no other track with a recording to level the vocal against.", "Nincs másik felvétel, amelyhez az éneket igazítani lehetne.") return end
  local len = reaper.GetProjectLength(0)
  local NF = math.floor(len * FR)
  if NF < 20 then ERR = H("The project is too short.", "Túl rövid a projekt.") return end
  local n, k = #voc + #mus, 0
  local proj = reaper.EnumProjects(-1, "")
  local function step(f)
    JOB.f = (k + f) / n
    coroutine.yield()
    if reaper.EnumProjects(-1, "") ~= proj then ERR = H("The project was changed. Press MEASURE.", "Másik projekt lett aktív. Nyomd meg a MÉRÉS gombot."); return false end
    return true
  end
  local r = { NF = NF, len = len, voc = {}, nmus = #mus, proj = proj }
  local music = {}
  for _, tr in ipairs(mus) do
    if not reaper.ValidatePtr2(0, tr, "MediaTrack*") then ERR = H("A track was deleted meanwhile. Press MEASURE.", "Közben törlődött egy sáv. Nyomd meg a MÉRÉS gombot.") return end
    local v = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
    if not track_ms(tr, v * v, music, len, step) then return end
    k = k + 1
  end
  -- smooth the music level (it is the reference, it should not flutter)
  local sm; r.mdb = {}
  for i = 1, NF do
    local v = db(music[i] or 0)
    sm = sm and (sm + (v - sm) * ((v > sm) and 0.3 or 0.08)) or v
    r.mdb[i] = sm
  end
  for _, tr in ipairs(voc) do
    if not reaper.ValidatePtr2(0, tr, "MediaTrack*") then ERR = H("A track was deleted meanwhile. Press MEASURE.", "Közben törlődött egy sáv. Nyomd meg a MÉRÉS gombot.") return end
    local ms, d = {}, {}
    if not track_ms(tr, 1, ms, len, step) then return end
    for i = 1, NF do d[i] = db(ms[i] or 0) end
    local _, tn = reaper.GetTrackName(tr)
    r.voc[#r.voc + 1] = { tr = tr, name = tn, d = d }
    k = k + 1
  end
  R = r
end
local show, calc = 1, nil
local function start() R, ERR, MSG = nil, nil, nil; show = 1; JOB = { f = 0, co = coroutine.create(measure) } end

-- ---------------------------------------------------------------- the ride of every vocal with the present settings
local function range()
  if P.ts then
    local a, b = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
    a, b = math.max(0, a), math.min(R.len, b)
    if b - a > 0.5 then return a, b, true end
    return 0, R.len, false
  end
  return 0, R.len, false
end
local function compute()
  local RISE, FALL, LOOK = ({ 0.25, 0.5, 1.0 })[P.speed], ({ 0.4, 0.8, 1.6 })[P.speed], ({ 3, 2, 1 })[P.speed]     -- dB per frame, look-ahead frames
  local t0, t1, part = range()
  R.t0, R.t1, R.part = t0, t1, part
  R.a, R.b = math.floor(t0 * FR) + 1, math.max(math.floor(t0 * FR) + 1, math.min(R.NF, math.floor(t1 * FR)))
  for _, v in ipairs(R.voc) do
    local d, m, peak = v.d, R.mdb, -200
    for k = R.a, R.b do if d[k] > peak then peak = d[k] end end
    local gate = math.max(peak - 30, -60)               -- singing = within 30 dB of the vocal's loudest frames and above -60 dBFS
    local diffs = {}
    for k = R.a, R.b do if d[k] > gate then diffs[#diffs + 1] = d[k] - m[k] end end
    v.g, v.gate = nil, gate
    if #diffs >= 10 then
      table.sort(diffs)
      v.own = diffs[math.floor((#diffs + 1) / 2)]
      local bal = P.bal or v.own
      local function want(k) if d[k] > gate then return math.max(-P.range, math.min(P.range, m[k] + bal - d[k])) end end
      local g, gains, mn, mx = 0, {}, 0, 0
      for k = R.a, R.b do
        local w
        for j = k, math.min(R.b, k + LOOK) do w = want(j); if w then break end end
        if w then if w > g then g = math.min(w, g + RISE) else g = math.max(w, g - FALL) end end
        gains[k] = g; mn, mx = math.min(mn, g), math.max(mx, g)
      end
      v.g, v.mn, v.mx, v.bal = gains, mn, mx, bal
    end
  end
end

-- ---------------------------------------------------------------- writing it: the Trim Volume envelope
local function trim_env(tr, make)
  local env = reaper.GetTrackEnvelopeByChunkName(tr, "<VOLENV3")
  if env or not make then return env end
  local _, ch = reaper.GetTrackStateChunk(tr, "", false)
  local block = "<VOLENV3\nEGUID " .. reaper.genGuid("") .. "\nACT 1 -1\nVIS 1 1 1\nLANEHEIGHT 0 0\nARM 0\nDEFSHAPE 0 -1 -1\nPT 0 1 0\n>\n"
  local at = ch:find("\n<FXCHAIN") or ch:find("\n<ITEM") or ch:find("\n>%s*$")
  if not at then return nil end
  reaper.SetTrackStateChunk(tr, ch:sub(1, at) .. block .. ch:sub(at + 1), false)
  return reaper.GetTrackEnvelopeByChunkName(tr, "<VOLENV3")
end
local function write(remove)
  local rep, n = {}, 0
  reaper.Undo_BeginBlock2(0)
  reaper.PreventUIRefresh(1)
  for _, v in ipairs(R.voc) do
    local tr = v.tr
    local env = reaper.ValidatePtr2(0, tr, "MediaTrack*") and (v.g or remove) and trim_env(tr, not remove)
    if env then
      local mode = reaper.GetEnvelopeScalingMode(env)
      local function lin(d) return reaper.ScaleToEnvelopeMode(mode, 10 ^ (d / 20)) end
      -- only in the time selection: the envelope keeps its own values before and after it
      local v0, v1
      if R.part then
        local _, a = reaper.Envelope_Evaluate(env, math.max(0, R.t0 - 0.002), 0, 0)
        local _, b = reaper.Envelope_Evaluate(env, R.t1 + 0.002, 0, 0)
        v0, v1 = a, b
      end
      reaper.DeleteEnvelopePointRange(env, R.t0 - (v0 and 0.0025 or 0.001), R.t1 + (v1 and 0.0025 or 0.001))
      if v0 and R.t0 > 0.002 then reaper.InsertEnvelopePoint(env, R.t0 - 0.002, v0, 0, 0, false, true) end
      if v1 then reaper.InsertEnvelopePoint(env, R.t1 + 0.002, v1, 0, 0, false, true) end
      local pts = 0
      if remove then
        reaper.InsertEnvelopePoint(env, R.t0, lin(0), 0, 0, false, true)
        if R.part then reaper.InsertEnvelopePoint(env, R.t1, lin(0), 0, 0, false, true) end
      else
        local lastv, lastk
        for k = R.a, R.b do
          local gd = v.g[k]
          if not lastv or math.abs(gd - lastv) >= 0.25 or (k - lastk) > FR * 2 or k == R.b then
            reaper.InsertEnvelopePoint(env, math.max(R.t0, (k - 1) / FR), lin(gd), 0, 0, false, true)
            lastv, lastk, pts = gd, k, pts + 1
          end
        end
      end
      reaper.Envelope_SortPoints(env)
      n = n + 1
      rep[#rep + 1] = remove and v.name or string.format("%s: %+.1f … %+.1f dB", v.name, v.mn, v.mx)
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock2(0, "IYLAV: vocal auto-level" .. (remove and " removed" or ""), -1)
  if n == 0 then MSG = remove and H("There was nothing to remove.", "Nem volt mit levenni.") or H("Nothing was written: no singing was found.", "Semmi nem íródott be: nem találtam éneket.")
  elseif remove then MSG = H("Removed, 0 dB again: ", "Levéve, újra 0 dB: ") .. table.concat(rep, ", ")
  else MSG = H("Written – ", "Beírva – ") .. table.concat(rep, "   ") .. H("   (Cmd+Z takes it back)", "   (Cmd+Z visszavonja)") end
end

-- ---------------------------------------------------------------- the window
local WW, HH = 900, 492
local GX, GY, GW, GH, G2 = 20, 64, 860, 150, 70          -- levels above, the ride below
local C_VOC, C_MUS, C_G = { 0.52, 0.19, 0.13 }, { 1.0, 0.80, 0.42 }, { 1.0, 0.37, 0.24 }
local function graph(U)
  U.well(GX, GY, GW, GH); U.well(GX, GY + GH + 6, GW, G2)
  local LO, HI = -60, 0
  local function Y(d) return U.py(GY + GH - (math.max(LO, math.min(HI, d)) - LO) / (HI - LO) * GH) end
  local gm = GY + GH + 6 + G2 / 2
  local function YG(g) return U.py(gm - g / 15 * (G2 / 2 - 3)) end
  U.font(12)
  for d = -48, -12, 12 do U.col(U.GRID); gfx.line(U.px(GX), Y(d), U.px(GX + GW), Y(d), 0); U.col(U.GTXT); U.text(d, GX + 4, GY + GH - (d - LO) / (HI - LO) * GH - 14) end
  U.col(U.GRID); gfx.line(U.px(GX), YG(0), U.px(GX + GW), YG(0), 0)
  for _, g in ipairs({ -10, 10 }) do U.col(U.GRID, 0.6); gfx.line(U.px(GX), YG(g), U.px(GX + GW), YG(g), 0); U.col(U.GTXT); U.text(string.format("%+d dB", g), GX + 4, gm - g / 15 * (G2 / 2 - 3) - 7) end
  if not R then
    U.col(U.CREAM); U.font(19, true)
    local t = JOB and string.format(H("Measuring …  %d %%", "Mérés …  %d %%"), math.floor(JOB.f * 100)) or ERR or ""
    U.note(t, GX + 40, GY + 54, GW - 80, 19, U.CREAM)
    if JOB then U.col(U.GRID); U.box(GX + 40, GY + 92, GW - 80, 8); U.col(C_G); U.box(GX + 40, GY + 92, (GW - 80) * JOB.f, 8) end
    return
  end
  local v = R.voc[show]
  local n = math.floor(GW * U.S())
  local x0, bot = U.px(GX), U.py(GY + GH)
  local ly, lg
  for i = 0, n - 1 do
    local k0, k1 = math.floor(i / n * R.NF) + 1, math.max(math.floor(i / n * R.NF) + 1, math.floor((i + 1) / n * R.NF))
    local a, m, g = -200, 0, nil
    for k = k0, math.min(k1, R.NF) do a = math.max(a, v.d[k]); m = m + R.mdb[k]; if v.g and v.g[k] then g = (g and math.abs(g) > math.abs(v.g[k])) and g or v.g[k] end end
    m = m / (math.min(k1, R.NF) - k0 + 1)
    if a > LO then U.col(C_VOC, (v.gate and a > v.gate) and 0.95 or 0.40); gfx.line(x0 + i, Y(a), x0 + i, bot - 1, 0) end
    local y = Y(m); if ly then U.col(C_MUS); gfx.line(x0 + i - 1, ly, x0 + i, y, 1); gfx.line(x0 + i - 1, ly + 1, x0 + i, y + 1, 1) end; ly = y
    if g then
      local yg, z = YG(g), YG(0)
      U.col(C_G, 0.30); gfx.line(x0 + i, z, x0 + i, yg, 0)
      U.col(C_G); if lg then gfx.line(x0 + i - 1, lg, x0 + i, yg, 1); gfx.line(x0 + i - 1, lg + 1, x0 + i, yg + 1, 1) end; lg = yg
    else lg = nil end
  end
  if R.part then
    U.col({ 1, 1, 1 }, 0.07); U.box(GX + R.t0 / R.len * GW, GY, (R.t1 - R.t0) / R.len * GW, GH + 6 + G2)
  end
  local pos = (reaper.GetPlayState() & 1) == 1 and reaper.GetPlayPosition() or reaper.GetCursorPosition()
  if pos <= R.len then U.col({ 1, 0.95, 0.8 }, 0.8); local x = U.px(GX + pos / R.len * GW); gfx.line(x, U.py(GY), x, U.py(GY + GH + 6 + G2), 0) end
  U.font(13, true)
  local x = GX + GW - 10
  for _, e in ipairs({ { H("VOLUME RIDE", "HANGERŐGÖRBE"), C_G }, { H("MUSIC", "ZENE"), C_MUS }, { H("VOCAL", "ÉNEK"), C_VOC } }) do
    local w = gfx.measurestr(e[1]) / U.S(); x = x - w; U.col(e[2]); U.text(e[1], x, GY + 5); x = x - 16
  end
  if U.over(GX, GY, GW, GH + 6 + G2) then
    local m = U.mouse()
    local _, _, _, pr = U.mouse()
    if pr then reaper.SetEditCurPos(math.max(0, (m - GX) / GW * R.len), true, true) end
    U.tip(GX, GY, GW, GH + 6 + G2, { H("PREVIEW", "ELŐNÉZET"), H("Dark red = the vocal (brighter where it sings), yellow = the music, bright red = the volume ride that APPLY writes. Click = the cursor goes there.",
      "Sötétvörös = az ének (világosabb, ahol énekel), sárga = a zene, élénkvörös = a hangerőgörbe, amelyet az ALKALMAZ beír. Kattintás = oda ugrik a kurzor.") })
  end
end
local function set(k, v) P[k] = v; save(); MSG = nil; calc = nil end
local function draw(U)
  if R and not calc then compute(); calc = true end
  graph(U)
  local y = 313
  U.knob({ id = "range", label = "RANGE", v = P.range, lo = 1, hi = 15, def = 6, step = 0.5, show = function(v) return string.format("± %.1f dB", v) end, set = function(v) set("range", v) end,
    tip = { "RANGE", H("How much the ride may turn the vocal up or down at most. 4 – 6 dB is natural, 8 – 10 dB for a very uneven take.", "Legfeljebb ennyivel emelheti vagy halkíthatja az éneket. 4 – 6 dB természetes, 8 – 10 dB nagyon egyenetlen felvételhez.") } }, 80, y + 52, 32)
  local own = R and R.voc[show] and R.voc[show].own
  local shown = P.bal or own or 0
  U.knob({ id = "bal", label = "BALANCE", v = math.max(-20, math.min(20, shown)), lo = -20, hi = 20, def = nil, step = 0.5, show = function() return P.bal and string.format("%+.1f dB", P.bal) or H("KEEP", "MARAD") end,
    set = function(v) set("bal", v) end, dead = not R,
    tip = { "BALANCE", H("How far the vocal stands above the music. KEEP = as it is on average now, only the ups and downs are evened out. Double-click = KEEP.",
      "Mennyivel szóljon az ének a zene fölött. MARAD = átlagban ahogy most, csak az egyenetlenséget simítja. Dupla kattintás = MARAD."),
      own and string.format(H("Now: %+.1f dB on average (before the plug-ins and the vocal's fader).", "Most: átlagban %+.1f dB (a pluginek és az ének faderje előtt mérve)."), own) or nil } }, 220, y + 52, 32)
  U.title(H("SPEED", "SEBESSÉG"), 320, y, 230)
  local s = U.choice(320, y + 34, 230, 30, { { 1, H("SLOW", "LASSÚ") }, { 2, H("MEDIUM", "KÖZEPES") }, { 3, H("FAST", "GYORS") } }, P.speed, { H("SPEED", "SEBESSÉG"),
    H("How quickly the ride follows. SLOW = whole lines, MEDIUM = words, FAST = syllables (can sound nervous).", "Milyen gyorsan követi az éneket. LASSÚ = sorok, KÖZEPES = szavak, GYORS = szótagok (nyugtalanul szólhat).") })
  if s then set("speed", s) end
  if U.key(320, y + 74, 230, 30, H("TIME SELECTION ONLY", "CSAK AZ IDŐKIJELÖLÉS"), P.ts, { H("TIME SELECTION ONLY", "CSAK AZ IDŐKIJELÖLÉS"),
    H("Lit = only the selected part is written, the rest of the envelope stays. Without a time selection the whole song is taken.", "Világít = csak a kijelölt rész íródik be, a görbe többi része marad. Időkijelölés nélkül az egész dalt veszi.") }) then set("ts", not P.ts) end
  if U.key(590, y, 140, 30, H("MEASURE", "MÉRÉS"), false, { H("MEASURE", "MÉRÉS"), H("Measures again: after another vocal track was selected, or the music, its faders or mutes were changed.", "Újra mér: ha másik énekesávot jelöltél ki, vagy a zene, a faderei vagy a némításai változtak.") }, JOB ~= nil) then W.after = start end
  if U.key(740, y, 140, 30, H("REMOVE", "TÖRLÉS"), false, { H("REMOVE", "TÖRLÉS"), H("Sets the Trim Volume envelope of the vocal back to 0 dB (in the time selection only, when that key is lit).", "0 dB-re állítja vissza az ének Trim Volume görbéjét (csak az időkijelölésben, ha az a gomb világít).") }, not R) then write(true) end
  if U.key(590, y + 40, 290, 64, H("APPLY", "ALKALMAZ"), R ~= nil, { H("APPLY", "ALKALMAZ"), H("Writes the volume ride (bright red) into the vocal's Trim Volume envelope. Your fader and its automation stay free. One undo step; APPLY again replaces it.",
    "Beírja a hangerőgörbét (élénkvörös) az ének Trim Volume automatizálásába. A fader és a saját automatizálása szabad marad. Egy visszavonási lépés; az újabb ALKALMAZ felülírja.") }, not R) then write(false) end
  if R and #R.voc > 1 then
    if U.key(20, HH - 46, 28, 26, "‹") then show = (show - 2) % #R.voc + 1 end
    if U.key(52, HH - 46, 28, 26, "›") then show = show % #R.voc + 1 end
  end
  local t = MSG
  if not t and R then
    local v = R.voc[show]
    t = v.g and string.format(H("Not written yet: %+.1f … %+.1f dB, vocal %+.1f dB against the music.", "Még nincs beírva: %+.1f … %+.1f dB, az ének %+.1f dB a zenéhez képest."), v.mn, v.mx, v.bal)
      or H("No singing was found on this track.", "Ezen a sávon nem találtam éneket.")
    if P.ts and not R.part then t = t .. "  " .. H("(No time selection: the whole song.)", "(Nincs időkijelölés: az egész dal.)") end
  end
  if t then U.font(16); U.col(U.INK); U.text(t, R and #R.voc > 1 and 92 or 20, HH - 43, 0, WW - (R and #R.voc > 1 and 112 or 40)) end
end
local last, tsa, tsb = 0, 0, 0
W.open({ title = TITLE, id = ID, head = "VOCAL AUTO-LEVEL", w = WW, h = HH, accent = C_G, draw = draw,
  sub = function() return R and (R.voc[show].name .. (#R.voc > 1 and string.format("  (%d / %d)", show, #R.voc) or "") .. "  ·  " .. string.format(H("against %d tracks", "%d sávhoz mérve"), R.nmus)) or "" end,
  tick = function(now)
    if JOB then
      local t0 = reaper.time_precise()
      repeat
        local ok, err = coroutine.resume(JOB.co, JOB.a)
        JOB.a = nil
        if ok and type(err) == "table" then
          JOB.buf = JOB.buf or reaper.new_array(16000)
          JOB.buf.clear()
          reaper.GetAudioAccessorSamples(err[1], SR, 2, err[2], err[3], JOB.buf)
          JOB.a = JOB.buf.table(1, err[3] * 2)
        end
        if not ok then ERR = tostring(err); JOB = nil return true end
        if coroutine.status(JOB.co) == "dead" then JOB = nil; calc = nil return true end
      until reaper.time_precise() - t0 > 0.03
      return true
    end
    if R and reaper.EnumProjects(-1, "") ~= R.proj then R = nil; ERR = H("The project was changed. Press MEASURE.", "Másik projekt lett aktív. Nyomd meg a MÉRÉS gombot.") return true end
    if R and P.ts then
      local a, b = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
      if a ~= tsa or b ~= tsb then tsa, tsb, calc = a, b, nil return true end
    end
    if R and now - last > 0.06 then
      local p = (reaper.GetPlayState() & 1) == 1 and reaper.GetPlayPosition() or reaper.GetCursorPosition()
      if p ~= W.pos then W.pos = p; last = now return true end
    end
  end })
start()
