-- advisor_lib.lua – IYLAV: MIX ADVISOR
-- A.scan(E) looks at the project as it is now and returns a list of findings, most important first:
--   { sev = 3 error | 2 warning | 1 tip, cat = "LEVEL" …, en = "…", hu = "…", tr = track or nil,
--     fix = function() … end or nil, fixlabel = { en, hu } }
-- E = what the Console gives: L, G, M (strip / bus / master libraries), ST (Console state: PWR, AN), ART (instrument of a
-- track), input_state(tr, fx) (the strip's input calibration state), REF (reference window).
-- Everything is read from the project and the meters – nothing is sent anywhere. Own code.
local A = {}

local function name(tr) local _, n = reaper.GetTrackName(tr); return n end
local function P(tr, fx, s) return (reaper.TrackFX_GetParam(tr, fx, s - 1)) end
local function SETP(tr, fx, s, v) reaper.TrackFX_SetParam(tr, fx, s - 1, v) end
local function items(tr) return reaper.CountTrackMediaItems(tr) end

-- ---------------------------------------------------------------- measured mix picture
-- Each strip publishes six band levels of its trimmed signal from the last playback (Channel_Strip.jsfx, gmem
-- 20000 + slot·200 + 161…168). Here the strip's own EQ / filter settings and the fader are added back in (an
-- approximation of each curve), so the numbers describe what the channel sends into the mix.
A.BANDS = { 63, 160, 400, 1000, 2500, 6300 }
-- what the strip's filters and EQ do at f: the curves of ReaEQ as it makes them (rea_ui_lib.lua, measured), with the widths L.setup_rea sets
local function eq_gain(E, tr, fx, f)
  local L, RU = E.L, E.L.RU
  if not RU then RU = dofile((debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "rea_ui_lib.lua").init(L); L.RU = RU end
  local g, sr = 0, 48000
  local function band(ty, f0, gdb, q) g = g + RU.eq_mag(RU.eq_coef(ty, f0, gdb, L.q2bw(q), sr), f, sr) end
  if P(tr, fx, 1) > 0.5 then
    local hp, lp = P(tr, fx, 2), P(tr, fx, 3)
    if hp > 20.5 then band(0, hp, 0, L.FILTER_Q) end
    if lp < 21990 then band(5, lp, 0, L.FILTER_Q) end
  end
  if P(tr, fx, 16) > 0.5 then
    band(1, P(tr, fx, 18), P(tr, fx, 17), L.SHELF_Q)
    band(2, P(tr, fx, 20), P(tr, fx, 19), P(tr, fx, 21))
    band(2, P(tr, fx, 23), P(tr, fx, 22), P(tr, fx, 24))
    band(4, P(tr, fx, 26), P(tr, fx, 25), L.SHELF_Q)
  end
  return g
end
A.eq_gain = eq_gain
-- ReaComp on the strip, estimated from its settings: how far the loudest moments lie above the mean level (first number), g = what is taken
-- off them, and how much of it is lost in loudness (second) – measured per instrument in REAPER 7.86, the same numbers the presets use
-- (preset_lib.lua BASE); the make-up (WET) comes on top. Returns g and the change of the channel's level. Checked against REAPER's render
-- with seven presets on five parts: tools/sim/reaper/advisor_picture.lua.
A.COMP = { Drums = { 11, 0.6 }, Bass = { 8.5, 0.62 }, Guitar = { 8.5, 0.45 }, Vocal = { 5.5, 0.7 }, Synth = { 9, 0.45 } }
local function comp_est(tr, fx, lvl, inst)
  if P(tr, fx, 10) < 0.5 then return 0, 0, 0.6 end
  local c = A.COMP[inst or ""] or { 9, 0.6 }
  local g = math.max(0, lvl + c[1] - P(tr, fx, 11)) * (1 - 1 / math.max(1, P(tr, fx, 12)))
  return g, P(tr, fx, 15) - c[2] * g, c[2]
end
A.comp_est = comp_est
-- { tr, fx, nm, inst, b = { six dB values into the mix }, lvl = mean level into the mix, sec = seconds sounded }
local function picture(E, tr, fx, slot, inst)
  if slot <= 0 then return nil end
  local gb = 20000 + slot * 200
  local sec = reaper.gmem_read(gb + 168)
  if sec < 5 then return nil end
  local vol = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
  local fd = vol > 0.0000001 and 20 * math.log(vol, 10) or -150
  local b, e0, e1 = {}, 0, 0
  for k, f in ipairs(A.BANDS) do
    local x = reaper.gmem_read(gb + 160 + k)
    b[k] = x + eq_gain(E, tr, fx, f)
    e0, e1 = e0 + 10 ^ (x / 10), e1 + 10 ^ (b[k] / 10)
  end
  -- the mean level follows the EQ as the six bands do, then the compressor
  local lvl = reaper.gmem_read(gb + 167) + (e0 > 0 and e1 > 0 and 10 * math.log(e1 / e0, 10) or 0)
  local g, d = comp_est(tr, fx, reaper.gmem_read(gb + 167), inst)
  for k = 1, 6 do b[k] = b[k] + d + fd end
  return { b = b, lvl = lvl + d + fd, sec = sec, fd = fd, g = g }
end
A.picture = picture
-- who gives way when two channels share a band: the lower number keeps it
local RANK = { Vocal = 1, Bass = 2, Drums = 3, Kick = 3, Snare = 3, Guitar = 4, Keys = 5, Piano = 5, Synth = 6 }
local function rank(inst) return RANK[inst or ""] or 7 end

-- technical = a fault that is wrong in every mix (a solo left on, clipping, no limiter, an input that was never set); everything else is
-- a mixing tip, a matter of taste: applied one by one
local TECH = { CONSOLE = true, SOLO = true, RECORD = true, MASTER = true, ["TRUE PEAK"] = true, LEVEL = true }
function A.scan(E)
  local L, M, ST, ART = E.L, E.M, E.ST, E.ART
  local out = {}
  local function add(sev, cat, en, hu, tr, fix, fen, fhu)
    local it = { tech = TECH[cat] or nil, sev = sev, cat = cat, en = en, hu = hu, tr = tr, fix = fix, fixlabel = fix and { fen or "FIX", fhu or "JAVÍT" } }
    out[#out + 1] = it
    return it
  end
  -- APPLY ALL runs these rows' fixes in one undo step – except per-channel AUTO (AUTO ALL does
  -- those together) and the rows that only open a window (nav)
  local function auto(it) it.auto = true; return it end
  local function nav(it) it.nav = true; return it end
  local n_tr = reaper.CountTracks(0)
  if n_tr == 0 then
    add(1, "PROJECT", "The project has no tracks yet – there is nothing to advise on.", "A projektben még nincs sáv – nincs mire tanácsot adni.")
    return out, false
  end

  -- ---------------------------------------------------------------- project
  if ST.PWR and not ST.PWR.get() then
    add(3, "CONSOLE", "CONSOLE is OFF: the channel strips, buses and the master do nothing – you are mixing without the console.",
      "A CONSOLE KI van kapcsolva: a stripek, buszok és a master nem dolgoznak – pult nélkül keversz.",
      nil, function() ST.PWR.set(true); ST.PWR.on = true end, "CONSOLE ON", "CONSOLE BE")
  end
  if reaper.AnyTrackSolo(0) then
    add(2, "SOLO", "A track is soloed – you are not hearing the whole mix.", "Egy sáv szólóban van – nem a teljes mixet hallod.",
      nil, function() reaper.Main_OnCommand(40340, 0) end, "UNSOLO ALL", "SZÓLÓK KI")
  end
  local armed = {}
  for i = 0, n_tr - 1 do local tr = reaper.GetTrack(0, i); if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") > 0.5 and (reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") < 0.5 or not reaper.IsTrackSelected(tr)) then armed[#armed + 1] = name(tr) end end
  if #armed > 0 and reaper.GetPlayState() & 4 == 0 then
    add(1, "RECORD", "Record-armed while mixing: " .. table.concat(armed, ", ") .. " – input monitoring can add noise and latency.",
      "Felvételre élesítve keverés közben: " .. table.concat(armed, ", ") .. " – a bemeneti monitorozás zajt és késést hozhat.",
      nil, function() reaper.Main_OnCommand(40491, 0) end, "DISARM ALL", "ÉLESÍTÉS KI")
  end

  -- master: peaks since the last reset (play the loudest part first)
  local mt = reaper.GetMasterTrack(0)
  local mpk = math.max(reaper.Track_GetPeakHoldDB(mt, 0, false), reaper.Track_GetPeakHoldDB(mt, 1, false)) * 100
  local measured = mpk > -140
  local mc = M.find_ctrl(mt)
  -- LIMITER ON: the panel key, written straight into the limiter too (no wait for the engine's next pass), and the
  -- master's peak hold cleared – the old peak otherwise kept the advice on screen as if nothing had happened
  local function clear_peaks() reaper.Track_GetPeakHoldDB(mt, 0, true); reaper.Track_GetPeakHoldDB(mt, 1, true) end
  local function lim_on()
    SETP(mt, mc, 19, 1); SETP(mt, mc, 20, -1)
    if M.apply and M.read_ctrl then pcall(M.apply, mt, M.read_ctrl(mt, mc), { [19] = true, [20] = true }) end
    clear_peaks()
  end
  local lim_is_on = mc >= 0 and P(mt, mc, 19) > 0.5
  if measured and mpk > -0.1 and lim_is_on then
    add(2, "MASTER", string.format("The master peaked at %+.1f dBFS – the LIMITER is on now; play the loudest part again, then RESCAN.", mpk),
      string.format("A master csúcsa %+.1f dBFS volt – a LIMITER már be van kapcsolva; játszd le újra a leghangosabb részt, majd RESCAN.", mpk),
      nil, clear_peaks, "RESET PEAKS", "CSÚCSOK TÖRLÉSE")
  elseif measured and mpk > -0.1 then
    add(3, "MASTER", string.format("The master clips (peak %+.1f dBFS). Pull the faders down together, or switch the master LIMITER on.", mpk),
      string.format("A master túlvezérel (csúcs %+.1f dBFS). Húzd le együtt a fadereket, vagy kapcsold be a master LIMITER-t.", mpk),
      nil, mc >= 0 and lim_on or nil, "LIMITER ON", "LIMITER BE")
  elseif measured and mpk > -1 and mc >= 0 and not lim_is_on then
    add(2, "MASTER", string.format("The master peaks at %+.1f dBFS with no limiter – no room for true-peak overs after encoding.", mpk),
      string.format("A master csúcsa %+.1f dBFS limiter nélkül – kódolás után nincs hely a true-peak túllövéseknek.", mpk),
      nil, lim_on, "LIMITER ON", "LIMITER BE")
  elseif measured and mpk < -12 then
    add(1, "MASTER", string.format("The mix peaks at only %.1f dBFS – plenty of headroom; fine for mixing, but check the level before the master chain.", mpk),
      string.format("A mix csúcsa csak %.1f dBFS – bőven van tartalék; keveréshez jó, de a master lánc előtt nézd meg a szintet.", mpk))
  end

  -- ---------------------------------------------------------------- master loudness vs the platform target
  -- – integrated loudness and true peak from the Console Meter (Console_Meter, gmem 3102 / 3103) against
  -- the target chosen on the master (HI-RES / SPOTIFY / APPLE / YOUTUBE); FIX = CALIBRATE for that target.
  do
    local CAL = E.ST and E.ST.CAL
    if CAL and mc >= 0 then
      local t = CAL.cur()
      local I, TP = reaper.gmem_read(3102), reaper.gmem_read(3103)
      local lim_f = L.find_fx(mt, M.FX.lim)
      local own_lim = lim_f >= 0 and M.is_builtin and not M.is_builtin(mt, "lim", lim_f)
      -- the advisor stays open; the MASTER row
      -- follows the measurement and shows the result (the window rescans when CAL.phase changes)
      local function cal() CAL.start(mt, mc) end
      local fen, fhu = "CALIBRATE " .. t.label, "KALIBRÁLÁS " .. t.label
      -- after a calibration the row only confirms it (no key) until the whole song (or the measured time selection) has
      -- played again; a partial playback resets the meter and must not bring the suggestion back
      local last = CAL.last
      local after_cal = last and last.target and last.target.id == t.id and CAL.done_t and not CAL.err
      local verified = after_cal and CAL.full_t and CAL.full_t > CAL.done_t
      if CAL.phase == "measure" then
        local now = (I and I > -70) and string.format(" Now %.1f LUFS, %.1f dBTP.", I, TP or -150) or ""
        local nowhu = (I and I > -70) and string.format(" Most %.1f LUFS, %.1f dBTP.", I, TP or -150) or ""
        nav(add(1, "MASTER", "Calibrating for " .. t.label .. " – the song is playing and being measured." .. now .. " Stop the playback to finish early.",
          "Kalibrálás (" .. t.label .. ") – a dal szól, mérés folyamatban." .. nowhu .. " A lejátszás leállításával korábban befejezheted."))
      elseif CAL.phase == "fast" then
        nav(add(1, "MASTER", "Calibrating for " .. t.label .. " – REAPER is working through the song.", "Kalibrálás (" .. t.label .. ") – a REAPER végigszámolja a dalt."))
      elseif CAL.err and CAL.done_t and reaper.time_precise() - CAL.done_t < 300 then
        nav(add(2, "MASTER", "Calibration did not finish: " .. CAL.err,
          "A kalibrálás nem fejeződött be: " .. (CAL.err_hu or CAL.err), nil, not own_lim and cal or nil, fen, fhu))
      elseif after_cal and not verified then
        nav(add(1, "MASTER", string.format("Calibrated for %s: measured %.1f LUFS / %.1f dBTP, %+.1f dB set on the master. Nothing more to do – the advisor checks it again after the next full playback.", t.label, last.I, last.TP or -150, last.delta),
          string.format("Kalibrálva (%s): mért %.1f LUFS / %.1f dBTP, %+.1f dB beállítva a masteren. Nincs több teendő – a tanácsadó a következő teljes lejátszás után újra ellenőrzi.", t.label, last.I, last.TP or -150, last.delta)))
      elseif not (I and I > -70) then
        nav(add(1, "MASTER", string.format("Master loudness not measured yet. Target: %s (%d LUFS, %d dBTP). CALIBRATE measures the song (faster than it plays) and sets the master to the target.", t.label, t.lufs, t.tp),
          string.format("A master hangossága még nincs mérve. Cél: %s (%d LUFS, %d dBTP). A KALIBRÁLÁS a lejátszásnál gyorsabban megméri a dalt, és a mastert a célra állítja.", t.label, t.lufs, t.tp),
          nil, not own_lim and cal or nil, fen, fhu))
      elseif math.abs(I - t.lufs) > 1 or (TP and TP > t.tp + 0.2) then
        nav(add(2, "MASTER", string.format("Master: %.1f LUFS, %.1f dBTP – the %s target is %d LUFS, %d dBTP.%s", I, TP or -150, t.label, t.lufs, t.tp,
            own_lim and " CALIBRATE needs the built-in limiter." or " CALIBRATE sets it (the platform would turn the song " .. (I > t.lufs and "down" or "up") .. " otherwise)."),
          string.format("Master: %.1f LUFS, %.1f dBTP – a %s cél %d LUFS, %d dBTP.%s", I, TP or -150, t.label, t.lufs, t.tp,
            own_lim and " A KALIBRÁLÁS a beépített limiterrel működik." or " A KALIBRÁLÁS beállítja (különben a platform " .. (I > t.lufs and "lehalkítja" or "felhangosítja") .. " a dalt)."),
          nil, not own_lim and cal or nil, fen, fhu))   -- nav: APPLY ALL does not start a calibration
      end
    end
  end

  -- ---------------------------------------------------------------- TRUE PEAK from the Analyzer
  -- The Analyzer (last on the master, after the limiter) publishes its TRUE PEAK counters (gmem 900610 – 900616, since
  -- its last reset); 900617 is the reset request. Overs between the samples clip in converters and MP3 / AAC encoding.
  do
    local an = M.FX and M.FX.thd and L.find_fx(mt, M.FX.thd) or -1
    local tpm, spm = reaper.gmem_read(900611), reaper.gmem_read(900612)
    if an >= 0 and reaper.gmem_read(900610) > 0 and tpm > -149 then
      local isx, nov, nisp, ceil = reaper.gmem_read(900613), reaper.gmem_read(900614), reaper.gmem_read(900615), reaper.gmem_read(900616)
      local function tp_reset() reaper.gmem_write(900617, reaper.gmem_read(900617) + 1) end
      local CAL = E.ST and E.ST.CAL
      local want = ceil
      if CAL and CAL.cur then want = math.min(want, CAL.cur().tp) end
      -- ReaLimit holds the samples under its ceiling; what the waveform rises between them (isx, measured) is taken off the ceiling.
      -- (Its true-peak switch cannot be set by a script: until 1.101.489 this fix promised a mode that never came on.)
      -- limiter on: its ceiling goes down by the overshoot; off: by the largest rise measured
      local lim_now = mc >= 0 and P(mt, mc, M.S.l_in) > 0.5
      if lim_now then want = P(mt, mc, M.S.l_ceil) - math.max(0, tpm - want) - 0.1
      else want = want - 0.1 - math.max(0, isx) end
      want = math.max(-6, math.min(0, math.floor(want * 10 + 0.01) / 10))
      local lim_f = L.find_fx(mt, M.FX.lim)
      local own_lim = lim_f >= 0 and M.is_builtin and not M.is_builtin(mt, "lim", lim_f)
      -- FIX: the built-in limiter on, its ceiling under the target by the measured inter-sample rise; the counters start again
      local function tp_fix()
        SETP(mt, mc, M.S.l_in, 1)
        SETP(mt, mc, M.S.l_ceil, want)
        if lim_f >= 0 then reaper.TrackFX_SetEnabled(mt, lim_f, true) end
        if M.apply and M.read_ctrl then pcall(M.apply, mt, M.read_ctrl(mt, mc), { [M.S.l_in] = true, [M.S.l_ceil] = true }) end
        tp_reset(); clear_peaks()
      end
      local fix = (mc >= 0 and not own_lim) and tp_fix or nil
      local how_en = own_lim and " Switch your limiter to true-peak mode or lower its ceiling, then play the loudest part again."
        or string.format(" FIX: the master LIMITER on with its ceiling at %.1f dBFS; then play the loudest part again.", want)
      local how_hu = own_lim and " Kapcsold a limitered true-peak módba, vagy vedd lejjebb a plafonját, majd játszd le újra a leghangosabb részt."
        or string.format(" JAVÍTÁS: a master LIMITER bekapcsolva, a plafonja %.1f dBFS; utána játszd le újra a leghangosabb részt.", want)
      if nisp > 0.5 then
        add(3, "TRUE PEAK", string.format("%d inter-sample over(s): the samples stay under the %.1f dBTP ceiling, but the waveform between them goes over (true peak %.1f dBTP, up to %.1f dB above the samples). A converter or MP3 / AAC encoding clips there.%s",
            math.floor(nisp + 0.5), ceil, tpm, isx, how_en),
          string.format("%d mintaközi túllövés: a minták a %.1f dBTP plafon alatt maradnak, de a köztük lévő hullámforma fölé megy (true peak %.1f dBTP, legfeljebb %.1f dB-lel a minták fölött). Egy D/A átalakító vagy az MP3 / AAC kódolás ott torzít.%s",
            math.floor(nisp + 0.5), ceil, tpm, isx, how_hu),
          nil, fix, "LOWER CEILING", "PLAFON LEJJEBB")
      elseif nov > 0.5 then
        add(3, "TRUE PEAK", string.format("%d over(s) above the %.1f dBTP ceiling (true peak %.1f dBTP, sample peak %.1f dBFS).%s", math.floor(nov + 0.5), ceil, tpm, spm, how_en),
          string.format("%d túllövés a %.1f dBTP plafon fölött (true peak %.1f dBTP, mintacsúcs %.1f dBFS).%s", math.floor(nov + 0.5), ceil, tpm, spm, how_hu),
          nil, fix, "LOWER CEILING", "PLAFON LEJJEBB")
      elseif isx >= 1 and tpm > ceil - 1.5 then
        add(1, "TRUE PEAK", string.format("The true peak rises up to %.1f dB above the samples (hard clipping or very bright limiting). No over yet, but the margin under %.1f dBTP is small.", isx, ceil),
          string.format("A true peak legfeljebb %.1f dB-lel emelkedik a minták fölé (kemény vágás vagy nagyon fényes limitálás). Túllövés még nincs, de kevés a tartalék a %.1f dBTP alatt.", isx, ceil))
      end
    end
  end

  -- ---------------------------------------------------------------- a finished mix
  -- The advisor checks a multitrack project: per-channel rules and the PROJECT PROFILE need separate channels. On a single
  -- stereo mix it cannot know the instruments, so it says so plainly instead of guessing.
  local content = 0
  for i = 0, n_tr - 1 do if items(reaper.GetTrack(0, i)) > 0 then content = content + 1 end end
  if content <= 1 then
    local it = add(2, "FINISHED MIX",
      "This project has a single track with audio – it looks like a finished mix. The advisor checks multitrack projects (each channel's settings, levels, masking between channels) and cannot tell the instruments from one stereo file. For a finished mix: the Analyzer (LOUDNESS, TRUE PEAK, LIVE SPECTRUM, STEREO) measures it, and REFERENCE > ADVISOR compares it with a reference track.",
      "A projektben egyetlen hangot tartalmazó sáv van – ez kész mixnek tűnik. A tanácsadó többsávos projekteket ellenőriz (a csatornák beállításait, szintjeit, a csatornák közti takarást), egyetlen sztereó fájlból nem tudja megállapítani a hangszereket. Kész mixhez: az Analyzer (LOUDNESS, TRUE PEAK, LIVE SPECTRUM, STEREO) megméri, a REFERENCE > ADVISOR pedig egy referenciához hasonlítja.")
    it.top = 3
    return out, false
  end

  -- ---------------------------------------------------------------- channels
  local unnamed, empty, centred, n_strip, sends = {}, {}, 0, 0, 0
  local space = {}   -- vocals and snares: the first sends to the REVERB bus
  local pics = {}    -- measured channels (see picture())
  local seen = {}    -- { inst, lower-case name } of every channel with content (for PROJECT PROFILE)
  for i = 0, n_tr - 1 do
    local tr = reaper.GetTrack(0, i)
    local fx = L.find_ctrl(tr)
    local nm = name(tr)
    local folder = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5
    if fx >= 0 and not folder then
      n_strip = n_strip + 1
      local inst = ART.track_inst(tr)
      local l = L.low(nm)
      local has = items(tr) > 0
      if not has and reaper.GetTrackNumSends(tr, -1) == 0 then empty[#empty + 1] = nm end
      if not inst and has then unnamed[#unnamed + 1] = nm end
      -- input calibration (the strip's own meter)
      local st, rms, pk, fd, op = E.input_state(tr, fx)
      if st == "clip" then
        auto(add(3, "LEVEL", string.format("%s clips (%+.1f dBFS at the channel out). Lower TRIM or calibrate with AUTO while it plays.", nm, op),
          string.format("%s túlvezérel (%+.1f dBFS a csatorna kimenetén). Vedd le a TRIM-et, vagy kalibráld AUTO-val lejátszás közben.", nm, op),
          tr, function() SETP(tr, fx, 45, 1) end, "AUTO (play)", "AUTO (lejátszás)"))
      elseif st == "hot" then
        auto(add(2, "LEVEL", string.format("%s comes in hot (%.1f dBFS RMS) – the comp and EQ are pushed too hard. Calibrate: AUTO while it plays (target about −18 dBFS RMS).", nm, rms),
          string.format("%s túl forrón jön (%.1f dBFS RMS) – a kompresszor és az EQ túl erősen kapja. Kalibráld: AUTO lejátszás közben (cél kb. −18 dBFS RMS).", nm, rms),
          tr, function() SETP(tr, fx, 45, 1) end, "AUTO (play)", "AUTO (lejátszás)"))
      elseif has and P(tr, fx, 48) < 0.5 and reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") < 0.5
          and reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND") > 0.5   -- not the MIDI track of a multi-output instrument
          and not (ST.AUTOSILENT and ST.AUTOSILENT[reaper.GetTrackGUID(tr)]) then
        -- not calibrated yet
        auto(add(2, "LEVEL", nm .. " is not calibrated yet – press AUTO and play: the level going into the console is set once.",
          nm .. " még nincs kalibrálva – nyomd meg az AUTO-t és játszd le: a pultba menő szint egyszer áll be.",
          tr, function() SETP(tr, fx, 45, 1) end, "AUTO (play)", "AUTO (lejátszás)"))
      elseif st == "fhi" then
        add(1, "GAIN STAGING", string.format("%s: fader at %+.1f dB – raise TRIM / AUTO instead and keep the fader near 0.", nm, fd),
          string.format("%s: a fader %+.1f dB-en – inkább a TRIM-et / AUTO-t emeld, a fader maradjon 0 körül.", nm, fd), tr, function()
            local t = math.max(-24, math.min(24, P(tr, fx, 44) + fd))
            SETP(tr, fx, 44, t); reaper.SetMediaTrackInfo_Value(tr, "D_VOL", 1)
          end, "FADER 0 · TRIM", "FADER 0 · TRIM")
      elseif st == "flo" then
        add(1, "GAIN STAGING", string.format("%s: fader at %.1f dB – the channel is far too hot for its place; lower TRIM so the fader can work near 0.", nm, fd),
          string.format("%s: a fader %.1f dB-en – a csatorna túl erős a helyéhez; vedd le a TRIM-et, hogy a fader 0 körül dolgozhasson.", nm, fd), tr, function()
            local t = math.max(-24, math.min(24, P(tr, fx, 44) + fd))
            SETP(tr, fx, 44, t); reaper.SetMediaTrackInfo_Value(tr, "D_VOL", 1)
          end, "FADER 0 · TRIM", "FADER 0 · TRIM")
      end
      -- low cut on the instruments that do not need the lows
      if has and (inst == "Vocal" or inst == "Guitar" or inst == "Synth") and not l:find("bass", 1, true) then
        local hp = P(tr, fx, 2)
        if P(tr, fx, 1) < 0.5 or hp <= 30 then
          local f = inst == "Synth" and 60 or (inst == "Vocal" and 90 or 80)
          add(1, "FILTERS", string.format("%s has no low cut – its rumble and mic handling noise muddy the bass. A HPF around %d Hz is a safe start.", nm, f),
            string.format("%s-on nincs mélyvágás – a dübörgés és a mikrofonzaj sárossá teszi a basszust. %d Hz körüli HPF biztonságos kiindulás.", nm, f),
            tr, function() SETP(tr, fx, 1, 1); SETP(tr, fx, 2, f) end, "HPF " .. f, "HPF " .. f)
        end
      end
      -- EQ: very big boosts
      if has and P(tr, fx, 16) > 0.5 then
        local big = 0
        for _, s in ipairs({ 17, 19, 22, 25 }) do big = math.max(big, P(tr, fx, s)) end
        if big >= 9 then
          add(2, "EQ", string.format("%s: EQ boost of %+.1f dB – the source may be the problem (mic, part, or another track masking it). Try cutting elsewhere first.", nm, big),
            string.format("%s: %+.1f dB-es EQ-kiemelés – lehet, hogy a forrással van baj (mikrofon, szólam, vagy egy másik sáv takarja). Előbb máshol vágj.", nm, big),
            tr, function() for _, s in ipairs({ 17, 19, 22, 25 }) do if P(tr, fx, s) > 6 then SETP(tr, fx, s, 6) end end end,
            "BOOST → +6", "KIEMELÉS → +6")
        end
      end
      -- compression: very heavy = 12 dB or more off the loudest moments (no preset goes there), from the level going in
      if has and P(tr, fx, 10) > 0.5 and (st == "ok" or P(tr, fx, 48) > 0.5) then
        local sl = math.floor(P(tr, fx, L.INSLOT) + 0.5)
        local lv = sl > 0 and reaper.gmem_read(20000 + sl * 200 + 168) >= 5 and reaper.gmem_read(20000 + sl * 200 + 167) or -18
        local gr, _, lost = comp_est(tr, fx, lv, inst)
        if gr >= 12 then
          local ratio = math.max(1.1, P(tr, fx, 12))
          local up = (gr - 8) / (1 - 1 / ratio)
          add(1, "DYNAMICS", string.format("%s: the compressor takes about %.0f dB off the loudest moments (%.1f:1 at %.0f dB) – very heavy; check that it still breathes (A/B with COMP IN).", nm, gr, ratio, P(tr, fx, 11)),
            string.format("%s: a kompresszor kb. %.0f dB-t vesz le a leghangosabb részekből (%.1f:1, %.0f dB) – nagyon erős; ellenőrizd, hogy még lélegzik-e (A/B a COMP IN-nel).", nm, gr, ratio, P(tr, fx, 11)),
            tr, function()
              SETP(tr, fx, 11, math.min(0, P(tr, fx, 11) + up))
              SETP(tr, fx, 15, P(tr, fx, 15) - lost * (gr - 8))        -- as loud as before
            end, "LESS (8 dB)", "KEVESEBB (8 dB)")
        end
      end
      -- vocals: de-esser
      if has and inst == "Vocal" and P(tr, fx, 37) < 0.5 then
        add(1, "VOCAL", nm .. ": the DE-ESSER is off – bright, compressed vocals usually need it.",
          nm .. ": a DE-ESSER ki van kapcsolva – a fényes, tömörített ének általában igényli.",
          tr, function()
            -- never set: the values of the vocal presets (measured with ReaXcomp at the AUTO level); set by hand: they stay
            if math.abs(P(tr, fx, 39) + 20) < 0.05 and math.abs(P(tr, fx, 38) - 6000) < 1 then SETP(tr, fx, 38, 6500); SETP(tr, fx, 39, -24) end
            SETP(tr, fx, 37, 1)
          end, "DE-ESSER ON", "DE-ESSER BE")
      end
      -- low end in the centre
      local pan = reaper.GetMediaTrackInfo_Value(tr, "D_PAN")
      if math.abs(pan) < 0.05 then centred = centred + 1 end
      if has and (inst == "Bass" or l:find("kick", 1, true) or l:find("lábdob", 1, true)) and math.abs(pan) > 0.2 then
        add(2, "PAN", string.format("%s is panned %s – bass and kick belong in the centre (the low end, and vinyl / mono playback).", nm, pan < 0 and "left" or "right"),
          string.format("%s %s felé van panorámázva – a basszus és a lábdob középre való (a mély, és a vinyl / mono lejátszás miatt).", nm, pan < 0 and "bal" or "jobb"),
          tr, function() reaper.SetMediaTrackInfo_Value(tr, "D_PAN", 0) end, "CENTRE", "KÖZÉPRE")
      end
      -- muted with content
      if has and reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") > 0.5 then
        nav(add(1, "MUTE", nm .. " is muted – fine if on purpose; otherwise it is missing from the mix.",
          nm .. " némítva van – ha szándékos, rendben; különben hiányzik a mixből.", tr,
          function() reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", 0) end, "UNMUTE", "NÉMÍTÁS KI"))
      end
      if has and (inst == "Vocal" or l:find("snare", 1, true) or l:find("pergő", 1, true)) then space[#space + 1] = { tr, fx } end
      if has and reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") < 0.5 then seen[#seen + 1] = { inst or "", l } end
      if has and reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND") > 0.5 then
        local pic = picture(E, tr, fx, math.floor(P(tr, fx, L.INSLOT) + 0.5), inst)
        if pic then pic.tr, pic.fx, pic.nm, pic.inst = tr, fx, nm, inst; pics[#pics + 1] = pic end
      end
      if P(tr, fx, 34) > -59.9 or P(tr, fx, 35) > -59.9 then sends = sends + 1 end
    end
  end
  -- ---------------------------------------------------------------- masking: two channels fighting for one band
  -- Both are among the loudest in that band (within 6 dB of the loudest), within 4 dB of each other, and it is one of
  -- the main bands of both (within 6 dB of their own strongest band). The lower-ranked one gives way (−3 dB bell).
  local HU_B = { "63 Hz (sub)", "160 Hz (low)", "400 Hz (low-mid)", "1 kHz (mid)", "2.5 kHz (presence)", "6.3 kHz (air)" }
  local nmask = 0
  -- masking already handled: the meters measure the signal BEFORE the strip EQ, so a cut never changes the numbers and
  -- the same tip came back – a pair + band whose fix was applied is remembered in the project and not shown again
  local _, mdone = reaper.GetProjExtState(0, "Console", "adv_mask_done")
  local function mkey(t1, t2, band)
    local g1, g2 = reaper.GetTrackGUID(t1), reaper.GetTrackGUID(t2)
    if g1 > g2 then g1, g2 = g2, g1 end
    return g1 .. g2 .. band
  end
  local function mark(key)
    local _, cur = reaper.GetProjExtState(0, "Console", "adv_mask_done")
    if not cur:find(key, 1, true) then reaper.SetProjExtState(0, "Console", "adv_mask_done", cur .. key .. ";") end
  end
  local taken = {}   -- one cut per EQ band of a channel in one scan (APPLY ALL must not overwrite its own cut)
  for k = 1, 6 do
    local top = -200
    for _, p in ipairs(pics) do top = math.max(top, p.b[k]) end
    for i = 1, #pics do
      for j = i + 1, #pics do
        local a, c = pics[i], pics[j]
        local amax, cmax = math.max(table.unpack(a.b)), math.max(table.unpack(c.b))
        if nmask < 6 and not mdone:find(mkey(pics[i].tr, pics[j].tr, k), 1, true) and a.b[k] > top - 6 and c.b[k] > top - 6 and math.abs(a.b[k] - c.b[k]) < 4
          and a.b[k] > amax - 6 and c.b[k] > cmax - 6 then
          local keep, give = a, c
          if rank(c.inst) < rank(a.inst) or (rank(c.inst) == rank(a.inst) and c.b[k] > a.b[k]) then keep, give = c, a end
          local f = A.BANDS[k]
          local fix, fen, fhu
          if k >= 2 then
            -- LMF covers 200…2500 Hz, HMF 600…7000 Hz: the free one of the two (gain 0) takes the cut
            local gt, ft, qt, fr = 19, 20, 21, math.max(200, f)
            local function free(s) return math.abs(P(give.tr, give.fx, s)) < 0.05 and not taken[tostring(give.tr) .. s] end
            if f >= 2500 or not free(19) then gt, ft, qt, fr = 22, 23, 24, math.max(600, f) end
            -- the band of the other mid bell, when the first choice is taken (both reach 600…2500 Hz)
            if not free(gt) and f >= 600 and f <= 2500 then
              if gt == 22 and free(19) then gt, ft, qt, fr = 19, 20, 21, f elseif gt == 19 and free(22) then gt, ft, qt, fr = 22, 23, 24, f end
            end
            if not free(gt) and not ((k == 2 and free(17)) or (k == 6 and free(25))) then
              -- every band is in use: the band covering the frequency,
              -- closest to it, is cut 3 dB further; its frequency moves only when it is more than an octave away
              local B = { { 17, 18, nil, 30, 450 }, { 19, 20, 21, 200, 2500 }, { 22, 23, 24, 600, 7000 }, { 25, 26, nil, 1500, 16000 } }
              local best_b, bd
              for _, bb in ipairs(B) do
                if f >= bb[4] and f <= bb[5] and not taken[tostring(give.tr) .. bb[1]] then
                  local d = math.abs(math.log(math.max(1, P(give.tr, give.fx, bb[2])) / f))
                  if not bd or d < bd then best_b, bd = bb, d end
                end
              end
              if best_b then
                taken[tostring(give.tr) .. best_b[1]] = true
                local gtr, gfx, bb, d = give.tr, give.fx, best_b, bd
                local g0 = P(gtr, gfx, bb[1])
                fix = function()
                  SETP(gtr, gfx, 16, 1); SETP(gtr, gfx, bb[1], math.max(-15, g0 - 3))
                  if d > math.log(2) then SETP(gtr, gfx, bb[2], f) end
                end
                fen = string.format("%s −3 dB @ %s", give.nm, f >= 1000 and string.format("%.1fk", f / 1000) or tostring(f))
                fhu = fen
              end
            elseif free(gt) then
              taken[tostring(give.tr) .. gt] = true
              local gtr, gfx = give.tr, give.fx
              fix = function() SETP(gtr, gfx, 16, 1); SETP(gtr, gfx, gt, -3); SETP(gtr, gfx, ft, fr); SETP(gtr, gfx, qt, 1.4) end
              fen, fhu = string.format("%s −3 dB @ %s", give.nm, f >= 1000 and string.format("%.1fk", fr / 1000) or tostring(fr)),
                         string.format("%s −3 dB @ %s", give.nm, f >= 1000 and string.format("%.1fk", fr / 1000) or tostring(fr))
            elseif (k == 2 and free(17)) or (k == 6 and free(25)) then
              -- both bells taken: the low shelf (160 Hz) or the high shelf (6.3 kHz) makes the room
              local sg, sf = k == 2 and 17 or 25, k == 2 and 18 or 26
              taken[tostring(give.tr) .. sg] = true
              local gtr, gfx = give.tr, give.fx
              fix = function() SETP(gtr, gfx, 16, 1); SETP(gtr, gfx, sg, -2); SETP(gtr, gfx, sf, f) end
              fen = string.format("%s −2 dB shelf @ %s", give.nm, f >= 1000 and string.format("%.1fk", f / 1000) or tostring(f))
              fhu = fen
            end
          else
            -- the sub: the channel that gives way gets its high-pass at 60 Hz (never lowered if it is already higher)
            local gtr, gfx = give.tr, give.fx
            if P(gtr, gfx, 2) < 60 and not taken[tostring(gtr) .. "hpf"] then
              taken[tostring(gtr) .. "hpf"] = true
              fix = function() SETP(gtr, gfx, 1, 1); SETP(gtr, gfx, 2, 60) end
              fen = string.format("%s high-pass 60 Hz", give.nm)
              fhu = string.format("%s mélyvágó 60 Hz", give.nm)
            end
          end
          local hz = HU_B[k]
          if k == 1 then
            add(2, "MASKING", string.format("%s and %s fight for the sub at %s (%.1f / %.1f dB). Decide which one owns the lowest octave: cut the other below ~60 Hz, or duck the bass with the kick (sidechain).", a.nm, c.nm, hz, a.b[k], c.b[k]),
              string.format("%s és %s ugyanazért a mélyért harcol: %s (%.1f / %.1f dB). Döntsd el, melyiké a legmélyebb oktáv: a másikat vágd 60 Hz alatt, vagy a lábdob nyomja le a basszust (sidechain).", a.nm, c.nm, hz, a.b[k], c.b[k]), give.tr, fix, fen, fhu)
          else
            add(2, "MASKING", string.format("%s and %s cover each other at %s (%.1f / %.1f dB). Make room: cut %s there (−3 dB, wide) and %s comes through.", a.nm, c.nm, hz, a.b[k], c.b[k], give.nm, keep.nm),
              string.format("%s és %s takarja egymást itt: %s (%.1f / %.1f dB). Csinálj helyet: %s-on vágj ott (−3 dB, széles), és %s átjön.", a.nm, c.nm, hz, a.b[k], c.b[k], give.nm, keep.nm),
              give.tr, fix, fen, fhu)
          end
          if fix then
            local f0, key = fix, mkey(a.tr, c.tr, k)
            fix = function() f0(); mark(key) end
            out[#out].fix = fix
          end
          nmask = nmask + 1
        end
      end
    end
  end

  -- ---------------------------------------------------------------- lead vocal against the rest
  -- the loudest vocal against the power sum of everything else (mean levels while each one sounds, faders included)
  local voc, rest = nil, 0
  for _, p in ipairs(pics) do if p.inst == "Vocal" and (not voc or p.lvl > voc.lvl) then voc = p end end
  if voc then
    for _, p in ipairs(pics) do if p ~= voc and p.inst ~= "Vocal" then rest = rest + 10 ^ (p.lvl / 10) end end
    if rest > 0 then
      local rel = voc.lvl - 10 * math.log(rest, 10)
      local vtr = voc.tr
      local function to(target) return function()
        -- at most 6 dB per APPLY (a bigger gap is a gain-staging matter), never past the fader's +12 dB
        local step = math.max(-6, math.min(6, target - rel))
        local v = math.min(3.98, reaper.GetMediaTrackInfo_Value(vtr, "D_VOL") * 10 ^ (step / 20))
        reaper.SetMediaTrackInfo_Value(vtr, "D_VOL", v)
      end end
      if rel < -6 then
        add(2, "VOCAL", string.format("%s sits %.1f dB under the band – it is buried. Most mixes keep the lead vocal between about −4 and +1 dB against the rest.", voc.nm, -rel),
          string.format("%s %.1f dB-lel a zenekar alatt ül – elveszik. A legtöbb mixben a főének a többihez képest kb. −4 és +1 dB között van.", voc.nm, -rel),
          vtr, to(-2), "VOCAL UP (max 6 dB)", "ÉNEK FEL (max 6 dB)")
      elseif rel > 3 then
        add(1, "VOCAL", string.format("%s sits %.1f dB over the band – it floats on top like karaoke. Most mixes keep the lead vocal between about −4 and +1 dB against the rest.", voc.nm, rel),
          string.format("%s %.1f dB-lel a zenekar fölött ül – karaoke-szerűen lebeg. A legtöbb mixben a főének a többihez képest kb. −4 és +1 dB között van.", voc.nm, rel),
          vtr, to(0), "VOCAL DOWN", "ÉNEK LE")
      end
    end
  end

  -- ---------------------------------------------------------------- song sections: does the song move?
  -- the master's short-term loudness per second (Console_Meter, gmem 950000 + s); named regions are compared, otherwise
  -- the spread of the whole song (10th to 95th percentile, like the loudness range)
  local tl = {}
  for s = 0, 3599 do local v = reaper.gmem_read(950000 + s); if v > -70 then tl[s] = v end end
  local function mean(s0, s1)
    local e, n = 0, 0
    for s = math.floor(s0), math.floor(s1) do if tl[s] then e = e + 10 ^ (tl[s] / 10); n = n + 1 end end
    return n >= 3 and 10 * math.log(e / n, 10) or nil
  end
  local vs, ch = {}, {}
  local i = 0
  while true do
    local ok, isrgn, pos, rend, rname = reaper.EnumProjectMarkers(i)
    if ok == 0 then break end
    if isrgn then
      local l = (rname or ""):lower()
      local m = mean(pos + 3, rend)
      if m then
        if l:find("chorus", 1, true) or l:find("refr", 1, true) or l:find("hook", 1, true) then ch[#ch + 1] = m
        elseif l:find("verse", 1, true) or l:find("vers", 1, true) then vs[#vs + 1] = m end
      end
    end
    i = i + 1
  end
  local function avg(t) local s = 0; for _, v in ipairs(t) do s = s + v end; return s / #t end
  if #vs > 0 and #ch > 0 then
    local d = avg(ch) - avg(vs)
    if d < 1 then
      add(2, "SECTIONS", string.format("The chorus is only %+.1f dB against the verse – it does not lift. Typical: +1.5 to +3 dB, from the arrangement (more parts, wider guitars, doubles) more than from the faders.", d),
        string.format("A refrén csak %+.1f dB-lel szól a verzéhez képest – nem emelkedik. Jellemző: +1,5…+3 dB, inkább a hangszerelésből (több szólam, szélesebb gitárok, duplázás), mint a faderekből.", d))
    elseif d > 6 then
      add(1, "SECTIONS", string.format("The chorus jumps %+.1f dB over the verse – a big step; check that the verse does not sound weak, or that the chorus does not hit the limiter.", d),
        string.format("A refrén %+.1f dB-t ugrik a verzéhez képest – nagy lépés; nézd meg, nem gyenge-e a verze, és nem a limiterbe ütközik-e a refrén.", d))
    end
  else
    local v = {}
    for _, x in pairs(tl) do v[#v + 1] = x end
    if #v >= 30 then
      table.sort(v)
      local range = v[math.floor(#v * 0.95)] - v[math.max(1, math.floor(#v * 0.10))]
      if range < 3 then
        add(1, "SECTIONS", string.format("The whole song stays within %.1f LU – the sections hardly differ in level. Name the regions Verse / Chorus and the advisor compares them.", range),
          string.format("Az egész dal %.1f LU-n belül marad – a részek szintje alig tér el. Nevezd el a régiókat Verse / Chorus névvel, és a tanácsadó összeveti őket.", range))
      end
    end
  end

  local ncal = 0
  for _, it in ipairs(out) do if it.cat == "LEVEL" and it.tr then ncal = ncal + 1 end end
  if ncal >= 2 and ST.auto_all then
    add(2, "LEVEL", string.format("%d channels need calibrating – AUTO on every channel at once (it plays the song; folder buses follow when their channels are done).", ncal),
      string.format("%d csatornát kell kalibrálni – AUTO minden csatornán egyszerre (elindítja a dalt; a folder buszok akkor jönnek, amikor a csatornáik készen vannak).", ncal),
      nil, function() ST.auto_all() end, "AUTO ALL", "AUTO MIND")
  end
  if #unnamed > 0 then
    add(1, "NAMES", "Not recognised by name: " .. table.concat(unnamed, ", ") .. ". Name them (e.g. Kick, Bass, Gtr L, Lead Vox, Synth Pad) – presets and these tips follow the names.",
      "Név alapján fel nem ismert: " .. table.concat(unnamed, ", ") .. ". Nevezd el őket (pl. Kick, Bass, Gtr L, Lead Vox, Synth Pad) – a presetek és ezek a tanácsok a nevet követik.")
  end
  if #empty > 0 then
    add(1, "PROJECT", "Empty tracks (no audio, no sends): " .. table.concat(empty, ", ") .. " – remove them or hide them to keep the console tidy.",
      "Üres sávok (nincs hang, nincs küldés): " .. table.concat(empty, ", ") .. " – töröld vagy rejtsd el őket, hogy átlátható maradjon a pult.")
  end
  if n_strip >= 6 and centred >= n_strip - 1 then
    add(1, "STEREO", string.format("%d of %d channels sit in the centre – the mix is narrow. Pan the doubles, guitars, keys and backing vocals out.", centred, n_strip),
      string.format("%d / %d csatorna középen ül – a mix szűk. A duplázásokat, gitárokat, billentyűket és vokálokat panorámázd szét.", centred, n_strip))
  end
  if n_strip >= 3 and sends == 0 then
    add(1, "SPACE", "No channel sends to the REVERB or DELAY bus – the mix may sound dry and flat. Start with the vocal and the snare.",
      "Egyik csatorna sem küld a REVERB vagy a DELAY buszra – a mix szárazon, laposan szólhat. Kezdd az énekkel és a pergővel.",
      nil, #space > 0 and function() for _, v in ipairs(space) do SETP(v[1], v[2], 34, -18) end end or nil,
      "REVERB SEND −18", "REVERB KÜLDÉS −18")
  end
  -- the chosen style
  do
    local _, ce = reaper.GetProjExtState(0, "Console", "engineer")
    local _, ca = reaper.GetProjExtState(0, "Console", "artist")
    if ce == "" and ca == "" then
      nav(add(1, "STYLE", "No genre or mix style chosen – MIX PRESETS gives every channel, bus and the master a starting point.",
        "Nincs választott műfaj vagy keverési stílus – a MIX PRESETS minden csatornának, busznak és a masternek kiindulópontot ad.",
        nil, ST.MXP and function() ST.MXP.open = true; ST.MXP.q = ""; ST.MXP.scroll = 0; ST.ADV.open = false end or nil, "MIX PRESETS", "MIX PRESETS"))
    end
  end
  -- reference: the tonal-balance advisor
  if E.REF and (E.REF.profile or (E.REF.find and E.REF.find())) then
    nav(add(1, "TONE", "A reference is loaded – REFERENCE > ADVISOR compares your tonal balance with it and can apply the EQ moves.",
      "Van betöltött referencia – a REFERENCE > ADVISOR összeveti vele a hangszínegyensúlyt, és el is végzi az EQ-lépéseket.",
      nil, function() E.REF.open = true; E.REF.tab = "advisor"; ST.ADV.open = false end, "OPEN", "MEGNYIT"))
  end
  if not measured then
    add(1, "LEVEL", "No playback measured yet – play the loudest part of the song, then RESCAN: the level, clip and calibration checks need it.",
      "Még nincs mért lejátszás – játszd le a dal leghangosabb részét, majd RESCAN: a szint-, túlvezérlés- és kalibrációs ellenőrzésnek kell.")
  end
  -- ---------------------------------------------------------------- PROJECT PROFILE
  A.character(E, add, seen, pics, tl)
  table.sort(out, function(a, b)
    if (a.top or 0) ~= (b.top or 0) then return (a.top or 0) > (b.top or 0) end
    if a.top and a.order ~= b.order then return (a.order or 0) < (b.order or 0) end
    if a.sev ~= b.sev then return a.sev > b.sev end
    return (a.cat or "") < (b.cat or "")
  end)
  return out, measured
end

-- ---------------------------------------------------------------- PROJECT PROFILE: the kind of mix, and the presets that fit
--  Not listening in the human sense: seven measurable features – tempo, guitars, synths / keys, horns, acoustic
-- instruments (from the track names), the tonal tilt (the channels' six bands summed: 2.5–6.3 kHz against 160–400 Hz)
-- and the density (the spread of the master's short-term loudness) – are compared with a profile written for each
-- GENRE and MIX STYLE preset. The best matches are offered; APPLY asks before it changes anything. Own rules.
-- profile: t = { lo, hi } BPM, g guitars, s synths / keys, h horns, a acoustic (0…1), b brightness, d density (−1…+1)
A.GENRE_PROF = {
  ["Pop"] = { t = { 90, 130 }, g = 0.4, s = 0.6, h = 0.1, a = 0.1, b = 0.4, d = 0.4 },
  ["Rock"] = { t = { 95, 150 }, g = 1, s = 0.2, h = 0, a = 0.1, b = 0.1, d = 0.4 },
  ["Blues"] = { t = { 55, 125 }, g = 0.9, s = 0.2, h = 0.1, a = 0.3, b = -0.2, d = -0.3 },
  ["Country"] = { t = { 80, 140 }, g = 0.8, s = 0.2, h = 0, a = 0.7, b = 0.2, d = 0 },
  ["Funk"] = { t = { 90, 120 }, g = 0.6, s = 0.5, h = 0.4, a = 0, b = 0.2, d = 0.2 },
  ["Jazz"] = { t = { 60, 220 }, g = 0.3, s = 0.5, h = 0.7, a = 0.6, b = -0.3, d = -0.8 },
  ["80s Pop Rock"] = { t = { 110, 140 }, g = 0.7, s = 0.6, h = 0, a = 0, b = 0.5, d = 0.5 },
  ["Anthemic Rock"] = { t = { 100, 140 }, g = 1, s = 0.2, h = 0, a = 0, b = 0.3, d = 0.8 },
  ["Sophisticated Pop"] = { t = { 85, 120 }, g = 0.3, s = 0.5, h = 0.3, a = 0.1, b = 0, d = 0 },
  ["Synth Pop – Dark"] = { t = { 100, 130 }, g = 0, s = 1, h = 0, a = 0, b = -0.5, d = 0.5 },
  ["Classic Rock – Big"] = { t = { 100, 145 }, g = 1, s = 0.1, h = 0, a = 0.1, b = 0.1, d = 0.5 },
  ["Funk Pop"] = { t = { 100, 125 }, g = 0.5, s = 0.5, h = 0.5, a = 0, b = 0.4, d = 0.3 },
  ["Synthwave"] = { t = { 80, 120 }, g = 0.1, s = 1, h = 0, a = 0, b = 0, d = 0.6 },
  ["80s Pop – Dance"] = { t = { 115, 135 }, g = 0.2, s = 0.9, h = 0, a = 0, b = 0.6, d = 0.7 },
  ["90s Alternative Rock"] = { t = { 90, 140 }, g = 1, s = 0, h = 0, a = 0.1, b = -0.1, d = 0.6 },
  ["Synth Pop – Bright"] = { t = { 110, 135 }, g = 0.1, s = 1, h = 0, a = 0, b = 0.7, d = 0.6 },
  ["Britpop"] = { t = { 95, 140 }, g = 0.9, s = 0.2, h = 0, a = 0.2, b = 0.2, d = 0.5 },
  ["80s Art Pop"] = { t = { 90, 130 }, g = 0.3, s = 0.8, h = 0.1, a = 0, b = 0.2, d = 0.2 },
  ["70s Soft Rock"] = { t = { 70, 110 }, g = 0.6, s = 0.4, h = 0, a = 0.5, b = -0.3, d = -0.3 },
  ["70s Hard Rock"] = { t = { 100, 150 }, g = 1, s = 0, h = 0, a = 0, b = -0.2, d = 0.3 },
  ["80s Ballad"] = { t = { 60, 90 }, g = 0.4, s = 0.7, h = 0, a = 0.1, b = 0.3, d = -0.2 },
  ["Funk / Soul – Horns"] = { t = { 90, 120 }, g = 0.5, s = 0.4, h = 1, a = 0, b = 0, d = 0 },
  ["Singer-Songwriter – Blues"] = { t = { 60, 110 }, g = 0.7, s = 0, h = 0, a = 0.9, b = -0.2, d = -0.6 },
  ["Blues Rock – Live"] = { t = { 70, 130 }, g = 1, s = 0.1, h = 0, a = 0.2, b = -0.1, d = -0.3 },
  ["French House / Disco"] = { t = { 115, 128 }, g = 0.3, s = 0.8, h = 0.2, a = 0, b = 0.5, d = 0.8 },
}
A.STYLE_PROF = {
  ["Polished Rock"] = { g = 0.8, b = 0.4, d = 0.6 },
  ["Natural"] = { a = 0.5, b = 0, d = -0.4 },
  ["Big 80s"] = { s = 0.7, b = 0.4, d = 0.4 },
  ["Dark Industrial"] = { s = 0.8, b = -0.6, d = 0.8 },
  ["Punchy Rock"] = { g = 1, b = 0.2, d = 0.7 },
  ["Aggressive Bright"] = { g = 0.7, b = 0.9, d = 0.9 },
  ["Warm Parallel"] = { b = -0.5, d = 0.4 },
  ["Smooth R&B"] = { t = { 60, 100 }, s = 0.6, g = 0.2, b = -0.2, d = 0.1 },
  ["Open Acoustic"] = { a = 1, b = 0.2, d = -0.6 },
  ["Clean Dynamic"] = { b = 0, d = -0.8 },
  ["Modern Pop"] = { t = { 95, 130 }, s = 0.7, b = 0.6, d = 0.8 },
  ["Vintage Live"] = { g = 0.6, b = -0.4, d = -0.5 },
}
local W = { t = 1, g = 1, s = 1, h = 0.7, a = 0.7, b = 0.6, d = 0.6 }
local function score(f, p)
  local d, w = 0, 0
  for k, wk in pairs(W) do
    if p[k] ~= nil and f[k] ~= nil then
      if k == "t" then d = d + wk * math.min(1, math.max(0, p.t[1] - f.t, f.t - p.t[2]) / 20)
      else d = d + wk * math.abs(f[k] - p[k]) / ((k == "b" or k == "d") and 2 or 1) end
      w = w + wk
    end
  end
  return w > 0 and math.floor(100 * (1 - d / w) + 0.5) or 0
end
function A.character(E, add, seen, pics, tl)
  if #seen < 2 then return end
  local n = { Drums = 0, Bass = 0, Guitar = 0, Synth = 0, Vocal = 0, horn = 0, ac = 0 }
  for _, s in ipairs(seen) do
    if n[s[1]] then n[s[1]] = n[s[1]] + 1 end
    local l = s[2]
    if l:find("sax", 1, true) or l:find("horn", 1, true) or l:find("trump", 1, true) or l:find("brass", 1, true)
      or l:find("trombon", 1, true) or l:find("fúvós", 1, true) then n.horn = n.horn + 1 end
    if l:find("acous", 1, true) or l:find("akuszt", 1, true) or l:find("nylon", 1, true) or l:find("^ac ") or l:find(" ac ")
      or l:find("piano", 1, true) or l:find("zongora", 1, true) then n.ac = n.ac + 1 end
  end
  local f = { t = reaper.Master_GetTempo(), g = math.min(1, n.Guitar / 2), s = math.min(1, n.Synth / 2), h = math.min(1, n.horn),
              a = math.min(1, n.ac / math.max(1, n.Guitar + n.Synth)) }
  if n.Drums == 0 then f.a = math.min(1, f.a + 0.4) end
  -- tonal tilt of the summed channels
  local tilt
  if #pics >= 2 then
    local e = { 0, 0, 0, 0, 0, 0 }
    for _, p in ipairs(pics) do for k = 1, 6 do e[k] = e[k] + 10 ^ (p.b[k] / 10) end end
    local function L(x) return 10 * math.log(math.max(x, 1e-20), 10) end
    tilt = L((e[5] + e[6]) / 2) - L((e[2] + e[3]) / 2)
    f.b = math.max(-1, math.min(1, (tilt + 12) / 8))
  end
  -- density from the master's loudness spread
  local v = {}
  for _, x in pairs(tl) do v[#v + 1] = x end
  local range
  if #v >= 30 then
    table.sort(v)
    range = v[math.floor(#v * 0.95)] - v[math.max(1, math.floor(#v * 0.10))]
    f.d = math.max(-1, math.min(1, (6 - range) / 4))
  end
  -- the description
  local parts_en, parts_hu = {}, {}
  local function cnt(k, en, hu) if n[k] > 0 then parts_en[#parts_en + 1] = n[k] .. " " .. en; parts_hu[#parts_hu + 1] = n[k] .. " " .. hu end end
  cnt("Drums", "drum tracks", "dobsáv"); cnt("Bass", "bass", "basszus"); cnt("Guitar", n.Guitar > 1 and "guitars" or "guitar", "gitár")
  cnt("Synth", "synth / keys", "szinti / bill."); cnt("horn", "horns", "fúvós"); cnt("Vocal", n.Vocal > 1 and "vocals" or "vocal", "ének")
  local ben, bhu = "tone not measured yet", "a hangszín még nincs mérve"
  if tilt then
    if f.b > 0.35 then ben, bhu = "bright top", "fényes felső"
    elseif f.b < -0.35 then ben, bhu = "dark, warm balance", "sötét, meleg egyensúly"
    else ben, bhu = "balanced tone", "kiegyensúlyozott hangszín" end
  end
  local den, dhu = "dynamics not measured yet", "a dinamika még nincs mérve"
  if range then
    if f.d > 0.35 then den, dhu = string.format("dense, even level (%.1f LU spread)", range), string.format("sűrű, egyenletes szint (%.1f LU szórás)", range)
    elseif f.d < -0.35 then den, dhu = string.format("open, dynamic (%.1f LU spread)", range), string.format("nyitott, dinamikus (%.1f LU szórás)", range)
    else den, dhu = string.format("moderate dynamics (%.1f LU spread)", range), string.format("mérsékelt dinamika (%.1f LU szórás)", range) end
  end
  local kind_en = (n.Guitar >= 2 and n.Synth <= 1) and "a guitar band" or (n.Synth >= 2 and n.Guitar <= 1) and "a synth-based production"
    or (n.Drums == 0) and "an acoustic / sparse arrangement" or "a mixed band and keys production"
  local kind_hu = (n.Guitar >= 2 and n.Synth <= 1) and "gitáros zenekari" or (n.Synth >= 2 and n.Guitar <= 1) and "szintetizátor-alapú"
    or (n.Drums == 0) and "akusztikus / ritkás hangszerelésű" or "vegyes zenekari és billentyűs"
  local it = add(1, "PROJECT PROFILE", string.format("From the track names and the tempo this project looks like %s at %.0f BPM: %s. Measured: %s, %s. (It does not listen to the music: the instruments come only from the track names, so wrong names give a wrong profile. If it is right, a preset below sets the whole console in one go.)",
      kind_en, f.t, table.concat(parts_en, ", "), ben, den),
    string.format("A sávnevek és a tempó alapján ez %s projektnek tűnik, %.0f BPM: %s. Mérve: %s, %s. (Nem hallgatja a zenét: a hangszereket csak a sávnevekből veszi, így rossz nevekből rossz profil lesz. Ha stimmel, egy lenti preset egy mozdulattal beállítja az egész pultot.)",
      kind_hu, f.t, table.concat(parts_hu, ", "), bhu, dhu))
  it.top = 3
  -- the best genres and mix styles (only the profiled ones that exist in this package)
  local function best(prof, list, k)
    local r = {}
    for _, e in ipairs(list or {}) do local p = prof[e[1]]; if p then r[#r + 1] = { e[1], score(f, p) } end end
    table.sort(r, function(a, b) return a[2] > b[2] end)
    local o = {}
    for i = 1, math.min(k, #r) do o[i] = r[i] end
    return o
  end
  local PR = E.PR
  local conf = E.ART and E.ART.confirm_apply
  -- a genre / mix style already chosen: no more suggestions of that kind
  local _, chosen_g = reaper.GetProjExtState(0, "Console", "artist")
  local _, chosen_s = reaper.GetProjExtState(0, "Console", "engineer")
  for i, g in ipairs(chosen_g == "" and best(A.GENRE_PROF, PR and PR.ARTISTS, 3) or {}) do
    local x = add(1, "GENRE", "Closest genre preset by the profile (rule score " .. g[2] .. " / 100): " .. g[1] .. ".", "A profil alapján legközelebbi műfaj-preset (szabálypontszám " .. g[2] .. " / 100): " .. g[1] .. ".",
      nil, conf and function() conf(g[1], false); if E.ST.ADV then E.ST.ADV.scan() end end or nil, g[1], g[1])
    x.nav = true; x.top = 2; x.order = i
  end
  for i, s in ipairs(chosen_s == "" and best(A.STYLE_PROF, PR and PR.ENGINEERS, 2) or {}) do
    local x = add(1, "STYLE", "Closest mix-style preset by the profile (rule score " .. s[2] .. " / 100): " .. s[1] .. ".", "A profil alapján legközelebbi keverési stílus (szabálypontszám " .. s[2] .. " / 100): " .. s[1] .. ".",
      nil, conf and function() conf(s[1], true); if E.ST.ADV then E.ST.ADV.scan() end end or nil, s[1], s[1])
    x.nav = true; x.top = 1; x.order = i
  end
end

return A
