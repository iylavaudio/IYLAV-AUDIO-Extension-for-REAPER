-- trainer_lib.lua  –  Console TRAINER: egy szakasz gyakorlása loopban, fokozatosan gyorsuló tempóval.
-- A kijelölt szakaszt (time selection) loopolja, a kezdő százalékról indul, és megadott számú kör után
-- a lépésközzel emeli a master playrate-et, amíg el nem éri a célt. A tempótérképhez nem nyúl.
-- A módszer (lépéstábla, loop-felismerés a lejátszási pozícióból, count-in, állapot mentése /
-- visszaállítása) a Reapertips (Alejandro Hernandez) "Speed Trainer" scriptjéből származik (MIT licenc,
-- lásd THIRD_PARTY_NOTICES.txt); a Console-hoz átdolgozva: a motor a Console_Engine-ben fut, a felület a
-- Console Mixer TRAINER panelje, a parancsok ExtState-en jönnek (panel, billentyű, MIDI-pedál).
local TR = {}
local EXT = "Console"
local ACT_PRESERVE_PITCH = 40671   -- Transport: Toggle preserve pitch in audio items when changing master playrate
local ACT_INSERT_SPACE = 40200     -- Time selection: Insert empty space at time selection

TR.RATE_MIN, TR.RATE_MAX = 10, 400
TR.LOOPS_MIN, TR.LOOPS_MAX = 1, 99
TR.INC_MIN, TR.INC_MAX = 1, 50
TR.COUNTIN_MIN, TR.COUNTIN_MAX = 1, 8

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function round(v) return math.floor(v + 0.5) end
local function now() return reaper.time_precise() end

-- ---------------------------------------------------------------- beállítások
local function gx(k, d) local v = reaper.GetExtState(EXT, "tr_" .. k); if v == "" then return d end return v end
local function sx(k, v) reaper.SetExtState(EXT, "tr_" .. k, tostring(v), true) end

function TR.sanitize(c)
  local o = {}
  o.start = clamp(round(tonumber(c.start) or 70), TR.RATE_MIN, TR.RATE_MAX)
  o.target = clamp(round(tonumber(c.target) or 100), TR.RATE_MIN, TR.RATE_MAX)
  if o.target < o.start then o.target = o.start end
  o.inc = clamp(round(tonumber(c.inc) or 5), TR.INC_MIN, TR.INC_MAX)
  o.loops = clamp(round(tonumber(c.loops) or 3), TR.LOOPS_MIN, TR.LOOPS_MAX)
  return o
end

function TR.load_cfg()
  local c = {
    start = tonumber(gx("start", "70")) or 70, target = tonumber(gx("target", "100")) or 100,
    inc = tonumber(gx("inc", "5")) or 5, loops = tonumber(gx("loops", "3")) or 3,
    preserve_pitch = gx("pitch", "1") == "1", restore = gx("restore", "1") == "1",
    at_target = gx("at_target", "stop") == "keep" and "keep" or "stop",
    count_in = gx("count_in", "0") == "1",
    count_in_bars = clamp(round(tonumber(gx("count_in_bars", "2")) or 2), TR.COUNTIN_MIN, TR.COUNTIN_MAX),
  }
  local s = TR.sanitize(c)
  c.start, c.target, c.inc, c.loops = s.start, s.target, s.inc, s.loops
  return c
end
function TR.save_cfg(c)
  sx("start", c.start); sx("target", c.target); sx("inc", c.inc); sx("loops", c.loops)
  sx("pitch", c.preserve_pitch and "1" or "0"); sx("restore", c.restore and "1" or "0")
  sx("at_target", c.at_target); sx("count_in", c.count_in and "1" or "0"); sx("count_in_bars", c.count_in_bars)
end

-- 70, 100, 5 -> {70, 75, ... 100}; az utolsó lépés mindig pontosan a cél
function TR.build_steps(a, b, inc)
  local steps = { a }
  if b <= a then return steps end
  local v = a
  while true do
    v = v + inc
    if v >= b then steps[#steps + 1] = b break end
    steps[#steps + 1] = v
  end
  return steps
end

function TR.session_seconds(steps, loops_per, loop_secs)
  if not loop_secs or loop_secs <= 0 then return nil end
  local t = 0
  for _, p in ipairs(steps) do t = t + loop_secs / (p / 100) end
  return t * loops_per
end

-- ---------------------------------------------------------------- lépés-motor
local Eng = {}
Eng.__index = Eng
function TR.new_engine(steps, loops_per)
  return setmetatable({ steps = steps, loops_per = loops_per, idx = 1, loops_done = 0, hold = false, finished = false }, Eng)
end
function Eng:rate() return self.steps[self.idx] end
function Eng:on_last_loop()
  if self.hold or self.finished then return false end
  if self.idx >= #self.steps and self.loops_done == self.loops_per - 1 then return false end
  return self.loops_done == self.loops_per - 1
end
function Eng:loop_done()
  if self.finished then return "finished" end
  self.loops_done = self.loops_done + 1
  if self.loops_done < self.loops_per then return "same" end
  if self.hold then self.loops_done = 0 return "same" end
  if self.idx >= #self.steps then self.finished = true return "finished" end
  self.idx = self.idx + 1
  self.loops_done = 0
  return "stepped"
end
function Eng:back()
  self.finished = false
  if self.idx > 1 then self.idx = self.idx - 1 end
  self.loops_done = 0
end
function Eng:advance()
  if self.idx < #self.steps then self.idx = self.idx + 1 end
  self.loops_done = 0
end

-- valódi loop-körbefordulás vs. kézi ugrás: két lekérdezés között a pozíció kb. dt × playrate-tel halad
function TR.detect_loop(prev, cur, ls, le, dt, rate)
  local len = le - ls
  if len <= 0 or dt <= 0 or dt > 0.5 or cur >= prev then return false end
  local exp = dt * rate
  if exp <= 0 then return false end
  local trav = (le - prev) + (cur - ls)
  if math.abs(trav - exp) > math.max(0.15, exp * 2.0) then return false end
  local tail = math.max(math.min(len * 0.5, 2.0), exp * 3)
  return prev >= le - tail
end

-- ---------------------------------------------------------------- REAPER állapot
local function pitch_supported() return reaper.GetToggleCommandState(ACT_PRESERVE_PITCH) ~= -1 end
local function pitch_on() return reaper.GetToggleCommandState(ACT_PRESERVE_PITCH) == 1 end
local function set_pitch(want)
  if pitch_supported() and pitch_on() ~= want then reaper.Main_OnCommand(ACT_PRESERVE_PITCH, 0) end
end
local function apply_rate(pct) reaper.CSurf_OnPlayRateChange(pct / 100) end

function TR.time_selection()
  local ls, le = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if le - ls < 0.05 then return nil end
  return ls, le
end

function TR.loop_info(ls, le)
  local info = { secs = le - ls, constant = true }
  local b0, m0, ml0 = reaper.TimeMap2_timeToBeats(0, ls)
  local b1, m1, ml1 = reaper.TimeMap2_timeToBeats(0, le)
  if ml0 and ml0 > 0 and ml1 and ml1 > 0 then info.bars = (m1 + b1 / ml1) - (m0 + b0 / ml0) end
  local bp0 = reaper.TimeMap2_GetDividedBpmAtTime(0, ls)
  local bp1 = reaper.TimeMap2_GetDividedBpmAtTime(0, le - 0.001)
  info.bpm = bp0
  if math.abs(bp0 - bp1) > 0.0001 then info.constant = false end
  for i = 0, reaper.CountTempoTimeSigMarkers(0) - 1 do
    local _, pos = reaper.GetTempoTimeSigMarker(0, i)
    if pos and pos > ls + 0.0001 and pos < le - 0.0001 then info.constant = false break end
  end
  return info
end

-- ahonnan a lejátszás indul, hogy a szakasz `bars` ütem múlva kezdődjön; 2. érték: nem fért el
function TR.count_in_pos(ls, bars)
  bars = tonumber(bars) or 0
  if bars < 1 then return nil end
  if ls <= 0 then return nil, true end
  local beats, measures = reaper.TimeMap2_timeToBeats(0, ls)
  local t = reaper.TimeMap2_beatsToTime(0, beats, measures - bars)
  local clipped = false
  if t < 0 then t = 0; clipped = true end
  if t >= ls - 0.05 then return nil, true end
  return t, clipped
end

-- hely a count-innak a projekt elején (egy visszavonható lépés)
function TR.insert_space(bars)
  local ls, le = TR.time_selection()
  if not ls then return false, "Select a time selection first" end
  local span = reaper.TimeMap2_beatsToTime(0, 0, bars)
  if not span or span <= 0 then return false, "Cannot measure the bars" end
  local before = reaper.GetProjectLength(0)
  reaper.Undo_BeginBlock()
  reaper.GetSet_LoopTimeRange(true, false, 0, span, false)
  reaper.Main_OnCommand(ACT_INSERT_SPACE, 0)
  local grew = reaper.GetProjectLength(0) - before
  if grew < span - 0.01 then
    reaper.GetSet_LoopTimeRange(true, false, ls, le, false)
    reaper.Undo_EndBlock("Trainer: insert space", -1)
    return false, "REAPER did not insert the space"
  end
  reaper.GetSet_LoopTimeRange(true, false, ls + span, le + span, false)
  reaper.GetSet_LoopTimeRange(true, true, ls + span, le + span, false)
  reaper.Undo_EndBlock("Trainer: space for the count-in", -1)
  return true
end

-- ---------------------------------------------------------------- munkamenet
local S = { mode = "setup", eng = nil, ls = 0, le = 0, prev_pos = 0, prev_t = 0, resync = true, counting = false,
  pre = 0, loop_frac = 0, pause_why = nil, flash_at = -10, started_at = 0, elapsed = 0, loops_total = 0, warn = "",
  cmd_seen = nil }
TR.S = S
TR.orig = nil

local function capture()
  local ls, le = reaper.GetSet_LoopTimeRange(false, true, 0, 0, false)
  local p = nil
  if pitch_supported() then p = pitch_on() end
  TR.orig = { rate = reaper.Master_GetPlayRate(0), rep = reaper.GetSetRepeatEx(0, -1), pitch = p,
    ls = ls, le = le, cur = reaper.GetCursorPosition() }
end
local function restore()
  local o = TR.orig
  if not o then return end
  TR.orig = nil
  reaper.CSurf_OnPlayRateChange(o.rate)
  reaper.GetSetRepeatEx(0, o.rep)
  if o.pitch ~= nil then set_pitch(o.pitch) end
  reaper.GetSet_LoopTimeRange(true, true, o.ls, o.le, false)
  reaper.SetEditCurPos2(0, o.cur, false, false)
end

function TR.start()
  local ls, le = TR.time_selection()
  if not ls then S.mode = "setup"; S.warn = "Select the section first (time selection)." return false end
  local c = TR.load_cfg()
  capture()
  S.ls, S.le = ls, le
  reaper.GetSet_LoopTimeRange(true, true, ls, le, false)
  reaper.GetSetRepeatEx(0, 1)
  if c.preserve_pitch then set_pitch(true) end
  S.eng = TR.new_engine(TR.build_steps(c.start, c.target, c.inc), c.loops)
  apply_rate(S.eng:rate())
  local pre = c.count_in and TR.count_in_pos(ls, c.count_in_bars) or nil
  S.counting = pre ~= nil
  S.pre = pre or ls
  reaper.SetEditCurPos2(0, S.pre, false, true)
  if reaper.GetPlayState() & 1 == 0 then reaper.OnPlayButton() end
  S.mode = "running"
  S.prev_pos, S.prev_t, S.resync = S.pre, now(), true
  S.loop_frac, S.started_at, S.elapsed, S.loops_total, S.warn, S.flash_at = 0, now(), 0, 0, "", now()
  return true
end

function TR.pause(why)
  if S.mode ~= "running" then return end
  S.mode, S.pause_why = "paused", why or "user"
  S.elapsed = S.elapsed + (now() - S.started_at)
  if why ~= "transport" and reaper.GetPlayState() & 1 == 1 then reaper.OnPauseButton() end
end

function TR.resume()
  if S.mode ~= "paused" then return end
  local ls, le = TR.time_selection()
  if not ls then S.warn = "Select the section first (time selection)." return end
  local c = TR.load_cfg()
  S.ls, S.le = ls, le
  reaper.GetSet_LoopTimeRange(true, true, ls, le, false)
  reaper.GetSetRepeatEx(0, 1)
  apply_rate(S.eng:rate())
  local pre = c.count_in and TR.count_in_pos(ls, c.count_in_bars) or nil
  S.counting, S.pre = pre ~= nil, pre or ls
  if S.counting then
    if reaper.GetPlayState() & 2 ~= 0 then reaper.OnPlayButton() end
    reaper.SetEditCurPos2(0, S.pre, false, true)
    if reaper.GetPlayState() & 1 == 0 then reaper.OnPlayButton() end
  elseif reaper.GetPlayState() & 1 == 0 then
    reaper.SetEditCurPos2(0, ls, false, true)
    reaper.OnPlayButton()
  elseif reaper.GetPlayState() & 2 ~= 0 then
    reaper.OnPlayButton()
  end
  S.loop_frac, S.mode, S.pause_why, S.warn, S.started_at = 0, "running", nil, "", now()
  S.prev_pos, S.prev_t, S.resync = reaper.GetPlayPosition2Ex(0), now(), true
end

function TR.stop(force_restore)
  local had = TR.orig ~= nil
  if S.mode == "running" then S.elapsed = S.elapsed + (now() - S.started_at) end
  if had and reaper.GetPlayState() & 1 == 1 then reaper.OnStopButton() end
  local c = TR.load_cfg()
  if had and (force_restore or c.restore) then restore() else TR.orig = nil end
  S.mode, S.pause_why, S.counting, S.warn, S.eng = "setup", nil, false, "", nil
end

local function finish()
  S.elapsed = S.elapsed + (now() - S.started_at)
  S.mode, S.counting = "done", false
  if TR.load_cfg().at_target == "stop" and reaper.GetPlayState() & 1 == 1 then reaper.OnStopButton() end
end

local function poll()
  if S.mode ~= "running" then return end
  local t = now()
  local ps = reaper.GetPlayState()
  if ps & 1 == 0 then TR.pause("transport") return end
  if ps & 2 ~= 0 then S.resync = true; S.prev_t = t return end
  local ls, le = reaper.GetSet_LoopTimeRange(false, true, 0, 0, false)
  local ts, te = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  if math.abs(ls - S.ls) > 1e-6 or math.abs(le - S.le) > 1e-6 or math.abs(ts - S.ls) > 1e-6 or math.abs(te - S.le) > 1e-6 then
    TR.pause("timesel") return
  end
  local cur = reaper.GetPlayPosition2Ex(0)
  local dt = t - S.prev_t
  if S.counting then
    if cur >= S.ls then S.counting, S.loop_frac, S.resync = false, 0, true
    else S.loop_frac = clamp((cur - S.pre) / (S.ls - S.pre), 0, 1) end
    S.prev_pos, S.prev_t = cur, t
    return
  end
  S.loop_frac = clamp((cur - S.ls) / (S.le - S.ls), 0, 1)
  if S.resync then S.resync = false
  elseif TR.detect_loop(S.prev_pos, cur, S.ls, S.le, dt, S.eng:rate() / 100) then
    S.loops_total = S.loops_total + 1
    local what = S.eng:loop_done()
    if what == "stepped" then apply_rate(S.eng:rate()); S.flash_at = now()
    elseif what == "finished" then finish() end
  end
  S.prev_pos, S.prev_t = cur, t
end

-- ---------------------------------------------------------------- parancsok
-- A panel, a billentyű- / pedál-actionök "sorszám|név" formában írják az ExtState "tr_cmd" kulcsba.
function TR.send(name)
  local raw = reaper.GetExtState(EXT, "tr_cmd")
  local n = tonumber(raw:match("^(%d+)|")) or 0
  reaper.SetExtState(EXT, "tr_cmd", (n + 1) .. "|" .. name, false)
end

function TR.command(name)
  if name == "startstop" then
    if S.mode == "running" then TR.pause("user")
    elseif S.mode == "paused" then TR.resume()
    else
      if S.mode == "done" then TR.stop() end
      TR.start()
    end
    return
  elseif name == "start" then
    if S.mode == "done" or S.mode == "running" or S.mode == "paused" then TR.stop() end
    TR.start() return
  elseif name == "stop" then TR.stop() return
  elseif name == "insert_space" then
    local ok, msg = TR.insert_space(TR.load_cfg().count_in_bars)
    S.warn = ok and "" or msg
    return
  end
  if not S.eng or (S.mode ~= "running" and S.mode ~= "paused") then return end
  if name == "hold" then S.eng.hold = not S.eng.hold
  elseif name == "back" then S.eng:back(); apply_rate(S.eng:rate()); S.flash_at = now()
  elseif name == "advance" then S.eng:advance(); apply_rate(S.eng:rate()); S.flash_at = now() end
end

local function poll_commands()
  local raw = reaper.GetExtState(EXT, "tr_cmd")
  local serial, name = raw:match("^(%d+)|([%a_]+)$")
  serial = tonumber(serial)
  if S.cmd_seen == nil then S.cmd_seen = serial or 0 return end   -- induláskor a régi parancsot nem játssza újra
  if not serial or serial <= S.cmd_seen then return end
  S.cmd_seen = serial
  TR.command(name)
end

-- állapot a Console Mixer panelnek
local function publish()
  local e = S.eng
  local f = {
    S.mode, e and e:rate() or 0, e and e.idx or 0, e and #e.steps or 0, e and e.loops_done or 0, e and e.loops_per or 0,
    string.format("%.4f", S.loop_frac), e and e.hold and 1 or 0, S.counting and 1 or 0,
    string.format("%.1f", S.elapsed + (S.mode == "running" and (now() - S.started_at) or 0)), S.loops_total,
    e and e:on_last_loop() and 1 or 0, e and (e.steps[e.idx + 1] or 0) or 0, string.format("%.2f", S.flash_at),
    S.pause_why or "", e and table.concat(e.steps, ",") or "", (S.warn or ""):gsub("|", "/"),
  }
  local str = table.concat(f, "|")
  if str ~= TR.last_pub then TR.last_pub = str; reaper.SetExtState(EXT, "tr_state", str, false) end
end

-- a Console_Engine hívja minden körben
function TR.tick()
  poll_commands()
  poll()
  publish()
end

-- kilépéskor (motor leáll): a futó edzés visszaállítja a REAPER állapotát
function TR.shutdown()
  if TR.orig then TR.stop(true) end
  reaper.SetExtState(EXT, "tr_state", "", false)
end

-- a panel oldala: a közzétett állapot beolvasása
function TR.read_state()
  local raw = reaper.GetExtState(EXT, "tr_state")
  if raw == "" then
    return { mode = "setup", rate = 0, idx = 0, nsteps = 0, loops_done = 0, loops_per = 0, frac = 0, hold = false,
      counting = false, elapsed = 0, loops_total = 0, last_loop = false, next_rate = 0, flash_at = -10, pause_why = "",
      steps = {}, warn = "" }
  end
  local p = {}
  for v in (raw .. "|"):gmatch("(.-)|") do p[#p + 1] = v end
  local st = { mode = p[1], rate = tonumber(p[2]) or 0, idx = tonumber(p[3]) or 0, nsteps = tonumber(p[4]) or 0,
    loops_done = tonumber(p[5]) or 0, loops_per = tonumber(p[6]) or 0, frac = tonumber(p[7]) or 0,
    hold = p[8] == "1", counting = p[9] == "1", elapsed = tonumber(p[10]) or 0, loops_total = tonumber(p[11]) or 0,
    last_loop = p[12] == "1", next_rate = tonumber(p[13]) or 0, flash_at = tonumber(p[14]) or -10,
    pause_why = p[15] or "", steps = {}, warn = p[17] or "" }
  for v in (p[16] or ""):gmatch("[^,]+") do st.steps[#st.steps + 1] = tonumber(v) end
  return st
end

function TR.fmt_clock(s) local m = math.floor(s / 60) return string.format("%d:%02d", m, math.floor(s - m * 60)) end
function TR.fmt_duration(secs)
  if not secs then return "" end
  if secs < 90 then return string.format("about %d s", round(secs / 5) * 5) end
  local mins = secs / 60
  if mins < 10 then return string.format("about %d min", round(mins)) end
  return string.format("about %d min", round(mins / 5) * 5)
end

return TR
