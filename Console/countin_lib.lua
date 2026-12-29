-- countin_lib.lua – the count-in before recording (Console Mixer: CLICK key, right-click). REAPER keeps it per project, so a
-- new project always began without it and the click ran from bar 1 together with the recording.
-- IYLAV remembers the choice and gives it to every project once, when it is opened; a later change in REAPER's own metronome
-- window stays as it is.
-- projmetroen: &1 metronome on, &2 click in playback, &4 click while recording, &16 count-in before recording;
-- projmetrocountin = its bars. REAPER counts in only while the metronome is on.
local C = {}
local EXT, KEY = "Console", "countin_bars"          -- "" = never chosen, "0" = off, "1" / "2" / "4" …
local function getv(k) local pok, ok, v = pcall(reaper.get_config_var_string, k); return (pok and ok) and tonumber(v) or nil end
-- set_config_var_string(name, value, persist): the third value is a must (0 = in this project only, not in reaper.ini). Without
-- it the call fails – from 1.101.214 to 1.101.424 that failure was swallowed here and the count-in was never set
local function setv(k, v) return pcall(reaper.set_config_var_string, k, tostring(v), 0) end
function C.can() return reaper.set_config_var_string ~= nil and getv("projmetroen") ~= nil end
function C.flags() return math.floor(getv("projmetroen") or 0) end
-- bars of the open project, 0 = no count-in (also when the metronome is off: REAPER then does not count)
function C.now()
  local f = C.flags()
  if f & 16 == 0 or f & 1 == 0 then return 0 end
  return math.max(1, math.floor((getv("projmetrocountin") or 2) + 0.5))
end
function C.write(bars)
  local f = C.flags()
  if bars <= 0 then if f & 16 ~= 0 then setv("projmetroen", f & ~16) end return end
  if math.abs((getv("projmetrocountin") or -1) - bars) > 0.01 then setv("projmetrocountin", bars) end
  if f & 17 ~= 17 then setv("projmetroen", f | 17) end
end
function C.choose(bars)
  reaper.SetExtState(EXT, KEY, tostring(bars), true)
  C.write(bars); reaper.MarkProjectDirty(0)
  return C.now() == bars
end
function C.toggle(bit) setv("projmetroen", C.flags() ~ bit); reaper.MarkProjectDirty(0) end
-- Engine, about once a second: a project that has just been opened gets the remembered choice
local seen
function C.tick(id)
  if id == seen or not C.can() then return end
  if (reaper.GetPlayState() & 4) == 4 then return end
  seen = id
  local want = tonumber(reaper.GetExtState(EXT, KEY))
  if not want then
    if C.now() > 0 then reaper.SetExtState(EXT, KEY, tostring(C.now()), true) end    -- set before IYLAV remembered it
  elseif want > 0 and C.flags() & 16 == 0 then C.write(want) end       -- set, but the metronome off: his own choice, left alone
end
return C
