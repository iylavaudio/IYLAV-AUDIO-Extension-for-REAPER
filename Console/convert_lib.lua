-- convert_lib.lua – projects saved with IYLAV's former own plug-ins (Filter, Gate, Compressor, EQ, De-Esser, Multiband, Limiter, Reverb, Echo …, until
-- 1.101.472) → REAPER's own plug-ins in the same places, with the settings the project holds. The former files are gone, so REAPER loads empty
-- placeholders: file name and slider values are read from the track's own data. Runs once when a project opens; one undo step; nothing of another maker
-- is ever touched. What cannot be taken over is named in the notice, and the old project file is copied before anything is changed.
local C = {}
local L, G, M, A, PR, IN, dir

-- the former files; true = has a counterpart, false = nothing took over from it: the place becomes free
C.FILES = {
  ["flow_filter.jsfx"] = true, ["flow_gate.jsfx"] = true, ["flow_compressor.jsfx"] = true, ["flow_eq.jsfx"] = true, ["flow_mastereq.jsfx"] = true,
  ["flow_deesser.jsfx"] = true, ["flow_multiband.jsfx"] = true, ["flow_limiter.jsfx"] = true, ["flow_reverb.jsfx"] = true, ["flow_echo.jsfx"] = true,
  ["flow_matcheq.jsfx"] = true, ["flow_octavedown.jsfx"] = true, ["flow_phaselock.jsfx"] = true,
  ["flow_tape.jsfx"] = false, ["flow_coloureq.jsfx"] = false, ["flow_midside.jsfx"] = false, ["flow_softclip.jsfx"] = false, ["flow_dynamiceq.jsfx"] = false,
  ["flow_transient.jsfx"] = false, ["flow_doubler.jsfx"] = false, ["flow_resonance.jsfx"] = false, ["flow_saturation.jsfx"] = false,
  ["flow_analog.jsfx"] = false, ["flow_passiveeq.jsfx"] = false, ["flow_tapechannel.jsfx"] = false, ["flow_tapemaster.jsfx"] = false,
  ["flow_britishwarm_strip.jsfx"] = false, ["flow_britishwarm_bus.jsfx"] = false, ["flow_britishwarm_master.jsfx"] = false,
  ["flow_britishstudio_strip.jsfx"] = false, ["flow_britishstudio_bus.jsfx"] = false, ["flow_britishstudio_master.jsfx"] = false,
  ["flow_guitarchain.jsfx"] = false, ["flow_pedalboard.jsfx"] = false, ["flow_bass.jsfx"] = false,
}
C.TITLE = { ["flow_tape.jsfx"] = "Tape", ["flow_coloureq.jsfx"] = "Colour EQ", ["flow_midside.jsfx"] = "M/S", ["flow_softclip.jsfx"] = "Soft Clipper",
  ["flow_compressor.jsfx"] = "Compressor", ["flow_eq.jsfx"] = "EQ", ["flow_mastereq.jsfx"] = "EQ", ["flow_filter.jsfx"] = "Filter", ["flow_gate.jsfx"] = "Gate",
  ["flow_deesser.jsfx"] = "De-Esser", ["flow_multiband.jsfx"] = "Multiband", ["flow_limiter.jsfx"] = "Limiter", ["flow_reverb.jsfx"] = "Reverb",
  ["flow_echo.jsfx"] = "Echo", ["flow_matcheq.jsfx"] = "Tone Match", ["flow_dynamiceq.jsfx"] = "Dynamic EQ", ["flow_transient.jsfx"] = "Transient Shaper",
  ["flow_doubler.jsfx"] = "Doubler", ["flow_resonance.jsfx"] = "Resonance Suppressor", ["flow_octavedown.jsfx"] = "Octave Down",
  ["flow_phaselock.jsfx"] = "Phase Lock" }
-- a plug-in without a counterpart that did nothing to the sound (its sliders at these values) is not worth a line in the notice
local NEUTRAL = { ["flow_coloureq.jsfx"] = { [1] = 0, [3] = 0, [5] = 0, [6] = 0, [8] = 0 }, ["flow_midside.jsfx"] = { [1] = 0, [3] = 0, [5] = 100 },
  ["flow_compressor.jsfx"] = { [2] = 1, [6] = 0 } }

function C.init(t) L, G, M, A, PR, IN, dir = t.L, t.G, t.M, t.A, t.PR, t.IN, t.dir; return C end

-- ---------------------------------------------------------------- reading the project's own data
-- every former plug-in in a track's data: { file, vals (index = slider number), id (FX GUID), on, off }
function C.parse(chunk)
  local out, cur, on, off = {}, nil, true, false
  for line in chunk:gmatch("[^\r\n]+") do
    local b, o = line:match("^%s*BYPASS (%d) (%d)")
    if b then on, off = b == "0", o == "1"; cur = nil
    else
      local tag, rest = line:match("^%s*<(%S+)%s*(.*)$")
      if tag == "JS" then
        local f = (rest:match('^"([^"]*)"') or rest:match("^(%S+)") or ""):lower()
        cur = C.FILES[f] ~= nil and { file = f, on = on, off = off } or nil
      elseif tag == "CONTAINER" then cur = nil
      elseif tag then                                                   -- a data block of the same plug-in: skipped
      elseif cur and not cur.vals and line:match("^%s*%-?[%d.]") then
        cur.vals = {}
        for w in line:gsub('"[^"]*"', ""):gmatch("%S+") do cur.vals[#cur.vals + 1] = tonumber(w) or false end      -- (after slider 64 stands the preset's name)
      elseif cur then
        local id = line:match("^%s*FXID%s+(%S+)")
        if id then cur.id = id; cur.vals = cur.vals or {}; out[#out + 1] = cur; cur = nil end
      end
    end
  end
  return out
end
function C.scan(tr)
  local ok, chunk = reaper.GetTrackStateChunk(tr, "", false)
  if not ok or not chunk or not chunk:find("Flow_", 1, true) then return {} end
  return C.parse(chunk)
end
local function find(tr, id)                        -- the plug-in's present address (it changes with every add / delete)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    if reaper.TrackFX_GetFXGUID(tr, i) == id then return i end
    for j = 0, (L.child_count(tr, i) or 0) - 1 do
      local a = L.child_addr(tr, i, j)
      if reaper.TrackFX_GetFXGUID(tr, a) == id then return a, i, j end
    end
  end
  return -1
end
C.find = find
local function slot_of(tr, a) local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, a, "renamed_name"); return ok and n or "" end

-- ---------------------------------------------------------------- one place: the placeholder → a REAPER plug-in
local function drop(tr, id) local a = find(tr, id); if a >= 0 then reaper.TrackFX_Delete(tr, a); L.forget() end end
-- returns the new plug-in's GUID, or nil (then the placeholder is still there, untouched)
local function swap(tr, e, names, name)
  local n = -1
  for _, x in ipairs(names) do n = reaper.TrackFX_AddByName(tr, x, false, -1); if n >= 0 then break end end
  if n < 0 then return nil end
  local new = reaper.TrackFX_GetFXGUID(tr, n)
  local a, cont, j = find(tr, e.id)
  if a < 0 then reaper.TrackFX_Delete(tr, n) return nil end
  if name ~= "" then reaper.TrackFX_SetNamedConfigParm(tr, n, "renamed_name", name) end
  if cont then                                     -- into the container, before the old one
    local cn = slot_of(tr, cont)
    if cn == "" or L.find_top(tr, cn) ~= cont then reaper.TrackFX_Delete(tr, n) return nil end
    L.move_into(tr, n, cn, j)
  else reaper.TrackFX_CopyToTrack(tr, n, tr, a, true) end
  L.forget()
  if find(tr, new) < 0 then return nil end
  drop(tr, e.id)
  local f = find(tr, new)
  reaper.TrackFX_Show(tr, f, 2); reaper.TrackFX_SetEnabled(tr, f, e.on)
  return new
end
C.swap = swap

-- ---------------------------------------------------------------- the settings
local function num(e, i, d) return tonumber(e.vals[i]) or d end
local function has(e, n) return #e.vals >= n end
local function set(tr, f, pat, v) L.set_named(tr, f, pat, v, "convert") end
local function db(x) return x > 0 and 20 * math.log(x, 10) or -150 end
-- EQ band b (1 …) of the former EQ: on, type, frequency, gain, Q, channel, dynamic
local function band(e, b)
  local o = b <= 5 and 12 + (b - 1) * 10 or b >= 6 and 64 + (b - 6) * 10
  return { on = num(e, o + 1, 0) > 0.5, type = num(e, o + 2, 0), f = num(e, o + 3, 0), g = num(e, o + 4, 0), q = num(e, o + 5, 1), ch = num(e, o + 6, 0), dyn = num(e, o + 7, 0) > 0.5 }
end
local BELL, LOWS, HIGHS, HP12 = 0, 1, 2, 8
-- map = { { old band, wanted type, ReaEQ band }, … }. Only a band that still has the panel's shape is written from the file; whatever else was made in
-- the EQ's own window has no place in the four bands of the panel. Returns true when such a thing is lost
local function eq(tr, f, e, map)
  local lost, used = false, {}
  for _, m in ipairs(map) do
    local b = band(e, m[1])
    if b.type == m[2] and b.ch == 0 then
      used[m[1]] = true
      if b.dyn and b.on then lost = true end
      if b.f >= 10 and (b.on or m[2] ~= HP12) then
        L.eq_set(tr, f, m[3], 0, b.f)
        if m[2] ~= HP12 then L.eq_set(tr, f, m[3], 1, b.on and b.g or 0) end
        if m[2] == BELL then L.eq_set(tr, f, m[3], 2, L.q2bw(b.q)) end
      end
    end
  end
  for i = 1, 24 do
    local b = band(e, i)
    if not used[i] and b.on and (b.type > 3 or math.abs(b.g) > 0.05) then lost = true end
  end
  if math.abs(num(e, 1, 0)) > 0.05 or math.abs(num(e, 2, 0)) > 0.05 then lost = true end          -- its own input / output trim
  return lost
end
local function comp(tr, f, e, mix)
  set(tr, f, "^thresh", num(e, 1, -10)); set(tr, f, "^ratio", num(e, 2, 1)); set(tr, f, "^attack", num(e, 3, 10)); set(tr, f, "^release", num(e, 4, 300))
  set(tr, f, "^knee", num(e, 5, 2)); set(tr, f, "^rms", num(e, 8, 5))
  local p = L.param(tr, f, "auto.*rel"); if p then reaper.TrackFX_SetParamNormalized(tr, f, p, num(e, 7, 0) > 0.5 and 1 or 0) end
  local k = num(e, 9, 20); set(tr, f, "hi.*pass", k <= 20.5 and 0 or k)
  local m = num(e, 10, 100) / 100
  set(tr, f, "^wet", num(e, 6, 0) + db(m)); set(tr, f, "^dry", db(1 - m))
  return false
end
C.SET = { eq = eq, comp = comp }
function C.SET.flt(tr, f, e)
  local h, l = num(e, 1, 20), num(e, 3, 22000)
  if h > 20.5 then L.eq_set(tr, f, 0, 0, h) end
  if l < 21990 then L.eq_set(tr, f, 3, 0, l) end
  return e.on and (h > 20.5 and num(e, 2, 1) ~= 1 or l < 21990 and num(e, 4, 1) ~= 1)             -- a slope other than 12 dB / octave
end
function C.SET.gate(tr, f, e)
  set(tr, f, "^thresh", num(e, 1, -50)); set(tr, f, "^attack", num(e, 3, 1.5)); set(tr, f, "^hold", num(e, 4, 50)); set(tr, f, "^release", num(e, 5, 200))
  local r = num(e, 2, 20); set(tr, f, "^dry", r >= 40 and -150 or -r)
  return e.on and (num(e, 7, 20) > 20.5 or num(e, 8, 20000) < 19990)                              -- the key filters
end
function C.SET.ds(tr, f, e)
  L.ds_set(tr, f, "freq", num(e, 1, 6000), "convert"); L.ds_set(tr, f, "thr", num(e, 2, -20), "convert")
  return e.on and num(e, 4, 0) > 0.5                                                              -- the wide mode
end
function C.SET.xcomp(tr, f, e)
  for _ = 1, 2 do for b = 1, 3 do set(tr, f, "^" .. b .. "%-band top", num(e, b, 1000)) end end    -- (tops may not cross: twice)
  set(tr, f, "^4%-band top", math.huge)
  for b = 1, 4 do
    local o, n = 3 + (b - 1) * 5, "^" .. b .. "%-"
    for _, w in ipairs({ "make up", "auto rel", "feedback" }) do local p = L.param(tr, f, n .. w); if p then reaper.TrackFX_SetParamNormalized(tr, f, p, 0) end end
    set(tr, f, n .. "thresh", num(e, o + 1, -24)); set(tr, f, n .. "ratio", num(e, o + 2, 1.5)); set(tr, f, n .. "attack", num(e, o + 3, 20))
    set(tr, f, n .. "release", num(e, o + 4, 200)); set(tr, f, n .. "gain", num(e, o + 5, 0) + num(e, 24, 0))
  end
  return e.on and num(e, 25, 100) < 99.5                                                          -- its mix
end
function C.SET.lim(tr, f, e)
  set(tr, f, "^thresh", num(e, 1, -3)); set(tr, f, "ceil", num(e, 2, -1)); set(tr, f, "^release", num(e, 3, 100))
  local p = L.param(tr, f, "true"); if p then reaper.TrackFX_SetParamNormalized(tr, f, p, num(e, 4, 1) > 0.5 and 1 or 0) end
  return false
end

-- ---------------------------------------------------------------- strip, bus, master
local STRIP = { ["Strip Filters"] = { "flt", "flow_filter.jsfx" }, ["Strip Gate"] = { "gate", "flow_gate.jsfx" }, ["Strip Comp"] = { "comp", "flow_compressor.jsfx" },
  ["Strip EQ"] = { "eq", "flow_eq.jsfx", { { 1, LOWS, 0 }, { 2, BELL, 1 }, { 3, BELL, 2 }, { 4, HIGHS, 3 } } }, ["Strip De-esser"] = { "ds", "flow_deesser.jsfx" } }
local BUS = { ["Group EQ"] = { "eq", "flow_eq.jsfx", { { 1, HP12, 0 }, { 2, LOWS, 1 }, { 3, BELL, 2 }, { 4, HIGHS, 3 } } }, ["Group Comp"] = { "comp", "flow_compressor.jsfx" },
  ["Group De-esser"] = { "ds", "flow_deesser.jsfx" } }
local MASTER = { ["Master EQ"] = { "eq", "flow_eq.jsfx", { { 1, HP12, 0 }, { 2, LOWS, 1 }, { 4, BELL, 2 }, { 7, HIGHS, 3 } } }, ["Master Bus Comp"] = { "comp", "flow_compressor.jsfx" },
  ["Master Multiband"] = { "xcomp", "flow_multiband.jsfx" }, ["Master Limiter"] = { "lim", "flow_limiter.jsfx" } }
local function neutral(e)
  if not e.on then return true end
  local n = NEUTRAL[e.file]; if not n then return false end
  for i, v in pairs(n) do if math.abs(num(e, i, v) - v) > 0.001 then return false end end
  return true
end

-- the strip / bus / master places of one track: first every placeholder is exchanged, then the panel's values, then the exact ones from the project.
-- jobs = { { e, def, slot }, … }
local NEED = { eq = 30, comp = 10, flt = 4, gate = 5, ds = 2, xcomp = 23, lim = 3 }
local function places(tr, kind, jobs, R, nm)
  local ready = {}
  for _, j in ipairs(jobs) do
    local e, key = j[1], j[2][1]
    j.new = swap(tr, e, kind == "master" and M.BUILTIN[key].names or L.OWN[key].names, j[3])
    if j.new then
      ready[#ready + 1] = j; R.done = R.done + 1
      if kind == "master" then M.setup_slot(tr, key)
      elseif kind == "bus" and key ~= "ds" then G.setup(tr, find(tr, j.new), key)
      else L.setup_rea(tr, find(tr, j.new), key) end
    else R.failed = R.failed + 1 end
  end
  if #ready == 0 then return end
  L.forget()
  local lib = kind == "master" and M or kind == "bus" and G or L
  if #ready == #jobs then lib.apply(tr, lib.read_ctrl(tr, lib.find_ctrl(tr)), nil) end      -- (a place that failed cannot take the panel's values)
  for _, j in ipairs(ready) do
    local e, key, f = j[1], j[2][1], find(tr, j.new)
    local off = e.off or reaper.TrackFX_GetOffline(tr, f)       -- (the panel takes a limiter that is off offline: it has no parameters then)
    if off then reaper.TrackFX_SetOffline(tr, f, false) end
    local lost = has(e, NEED[key]) and C.SET[key](tr, f, e, j[2][3])
    if lost and e.on then R.lost[#R.lost + 1] = nm .. ": " .. (C.TITLE[e.file] or "plug-in") end
    reaper.TrackFX_SetEnabled(tr, f, e.on)
    if off then reaper.TrackFX_SetOffline(tr, f, true) end
  end
end

-- REVERB / DELAY bus: Reverb → ReaVerbate, Echo → ReaDelay
local function send_fx(tr, e)
  local rev = e.file == "flow_reverb.jsfx"
  local new = swap(tr, e, rev and { "ReaVerbate (Cockos)", "ReaVerbate" } or { "ReaDelay (Cockos)", "ReaDelay" }, "")
  if not new then return false end
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleBusFX", new, true); reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsolePresetFX", "", true)
  local function cl(x) return math.max(0, math.min(100, x)) end
  local f
  if rev and has(e, 8) then f = { cl((num(e, 2, 2.2) - 0.4) / 4.2 * 100), num(e, 5, 50), cl(num(e, 8, 100)), num(e, 4, 20), num(e, 7, 9000), num(e, 6, 150) }
  elseif not rev and has(e, 10) then
    local beats = ({ [1] = 2, [2] = 1, [3] = 0.75, [4] = 0.5, [5] = 1.5, [6] = 0.25, [7] = 2 / 3 })[math.floor(num(e, 2, 2) + 0.5)]
    f = { beats = beats, ms = not beats and num(e, 3, 375) or nil, fb = db(num(e, 4, 35) / 100), lp = num(e, 7, 5000), hp = num(e, 6, 200), width = num(e, 10, 100) }
  end
  local kind = rev and "reverb" or "delay"
  PR.set_busfx(tr, kind, f or (PR.FACTORY[kind][1] or {}).fx)
  local a = find(tr, new)
  local wet, dry = num(e, rev and 10 or 11, 0), num(e, rev and 11 or 12, -120)
  if math.abs(wet) > 0.05 then set(tr, a, "^wet", wet) end
  if dry > -119 then set(tr, a, "^dry", dry) end
  if e.off then reaper.TrackFX_SetOffline(tr, a, true) end
  return true
end

-- Tone Match: its 31 wanted differences → a ReaEQ with a few broad bands
local function tone(tr, e)
  if not has(e, 31) then return false end
  L.RU = L.RU or dofile(dir .. "rea_ui_lib.lua").init(L)
  local E = dofile(dir .. "eq_set_lib.lua").init(L, L.RU)
  local rn = slot_of(tr, find(tr, e.id)); if rn == "" then rn = "Tone Match" end
  local k, g = math.max(1, num(e, 32, 50)), {}
  for b = 1, 31 do g[b] = num(e, b, 0) end
  local new = swap(tr, e, { E.REA, "ReaEQ" }, rn); if not new then return false end
  E.tone(tr, find(tr, new), g, k, num(e, 33, 0))
  if rn ~= "Song Tone" then E.set_tone_k(tr, k) end
  if e.off then reaper.TrackFX_SetOffline(tr, find(tr, new), true) end
  return true
end

-- Octave Down → the OCT key, Phase Lock → the playback offset; returns a line for the notice or nil. nm = the track's name
local function carry(tr, e, nm)
  if not e.on or tr == reaper.GetMasterTrack(0) then return nil end
  local items = reaper.CountTrackMediaItems(tr)
  if e.file == "flow_octavedown.jsfx" then
    local inp = reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT")
    local live = items == 0 and reaper.TrackFX_GetInstrument(tr) < 0 and reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") < 0.5 and inp >= 0 and inp < 4096
    if IN.oct_set(tr, true) == 0 and not live then IN.oct_set(tr, false); return nm .. ": Octave Down" end
  elseif e.file == "flow_phaselock.jsfx" then
    local ms, inv = num(e, 1, 0), num(e, 2, 0) >= 0.5
    if inv then reaper.SetMediaTrackInfo_Value(tr, "B_PHASE", reaper.GetMediaTrackInfo_Value(tr, "B_PHASE") > 0.5 and 0 or 1) end
    if math.abs(ms) < 0.001 then return nil end
    if items == 0 then return string.format("%s: Phase Lock (%+.2f ms)", nm, -ms) end              -- a bus: the offset moves only a track's own items
    local sr = tonumber(reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false)) or 0; if sr < 8000 then sr = 48000 end
    local fl, ofs = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_PLAY_OFFSET_FLAG") + 0.5), 0
    if fl & 1 == 0 then ofs = reaper.GetMediaTrackInfo_Value(tr, "D_PLAY_OFFSET"); if fl & 2 ~= 0 then ofs = ofs / sr end end
    reaper.SetMediaTrackInfo_Value(tr, "I_PLAY_OFFSET_FLAG", 0); reaper.SetMediaTrackInfo_Value(tr, "D_PLAY_OFFSET", ofs - ms / 1000)
  end
end

-- one track. R = { done, gone = { lines }, lost = { lines }, sound, failed }
function C.track(tr, list, R)
  local mt = reaper.GetMasterTrack(0)
  local nm = tr == mt and "Master" or select(2, reaper.GetTrackName(tr))
  local jobs = {}
  for _, e in ipairs(list) do
    local a = find(tr, e.id)
    if a >= 0 then
      local slot, title = slot_of(tr, a), C.TITLE[e.file] or "plug-in"
      local kind = tr == mt and M.find_ctrl(tr) >= 0 and MASTER[slot] and "master" or tr ~= mt and L.find_ctrl(tr) >= 0 and STRIP[slot] and "strip"
        or tr ~= mt and G.find_ctrl(tr) >= 0 and BUS[slot] and "bus" or nil
      local def = kind and (kind == "master" and MASTER or kind == "strip" and STRIP or BUS)[slot]
      local r
      if def and (def[2] == e.file or def[1] == "eq" and e.file == "flow_mastereq.jsfx") then
        if e.file == "flow_mastereq.jsfx" then e.vals = {} end                                      -- another layout: the panel's values
        jobs[kind] = jobs[kind] or {}; table.insert(jobs[kind], { e, def, slot })
        goto next
      elseif (e.file == "flow_reverb.jsfx" or e.file == "flow_echo.jsfx") and tr ~= mt and A.is_bus(tr) then
        r = send_fx(tr, e); if r then R.sound = true end
      elseif e.file == "flow_matcheq.jsfx" then r = tone(tr, e)
      elseif slot == "Master Color" and e.file == "flow_compressor.jsfx" and has(e, 10) and not neutral(e) then      -- it worked on the sound: ReaComp there
        local new = swap(tr, e, L.OWN.comp.names, slot)
        if new then comp(tr, find(tr, new), e); r = true; if e.off then reaper.TrackFX_SetOffline(tr, find(tr, new), true) end end
      elseif reaper.TrackFX_GetNumParams(tr, a) > 3 and not e.off and not L.child_count(tr, a) then r = nil        -- it is loaded and works: left alone
        R.skip = (R.skip or 0) + 1; goto next
      else
        local line = nil
        if e.file == "flow_octavedown.jsfx" or e.file == "flow_phaselock.jsfx" then line = carry(tr, e, nm)
        elseif not neutral(e) then line = nm .. ": " .. title end
        drop(tr, e.id); r = true
        if line then R.gone[#R.gone + 1] = line end
        if slot == L.TAPE and L.find_ctrl(tr) >= 0 then reaper.TrackFX_SetParam(tr, L.find_ctrl(tr), L.S.tape_in - 1, 0)
        elseif tr == mt and slot == M.FX.tape and M.find_ctrl(tr) >= 0 then reaper.TrackFX_SetParam(tr, M.find_ctrl(tr), M.S.tape_in - 1, 0) end
      end
      if r then R.done = R.done + 1 else R.failed = R.failed + 1 end
    end
    ::next::
  end
  for _, k in ipairs({ "strip", "bus", "master" }) do if jobs[k] then places(tr, k, jobs[k], R, nm) end end
end

-- ---------------------------------------------------------------- the whole project
-- the project file as it was, beside it; never written over. Returns its path, or nil when there is no file yet
function C.backup()
  local _, fn = reaper.EnumProjects(-1, "")
  if not fn or fn == "" then return nil end
  local to = fn:gsub("%.[Rr][Pp][Pp]$", "") .. "-before-conversion.rpp-bak"
  local h = io.open(to, "rb"); if h then h:close() return to end
  local s = io.open(fn, "rb"); if not s then return nil end
  local data = s:read("a"); s:close()
  local d = io.open(to, "wb"); if not d then return nil end
  local ok = d:write(data); d:close()
  if not ok then os.remove(to) return nil end
  return to
end
function C.run(tracks)
  local work = {}
  for _, tr in ipairs(tracks) do local l = C.scan(tr); if #l > 0 then work[#work + 1] = { tr, l } end end
  if #work == 0 then return nil end
  local R = { done = 0, failed = 0, gone = {}, lost = {}, errors = {}, backup = C.backup() }
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  for _, w in ipairs(work) do
    L.forget()
    local ok, err = xpcall(C.track, debug.traceback, w[1], w[2], R)
    if not ok then R.errors[#R.errors + 1] = tostring(err); R.failed = R.failed + 1 end
  end
  L.forget()
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: older project – REAPER's plug-ins in the strips", -1)
  return R
end

-- looked at when a project opens and when tracks come in (paste, track template); each track once per opened project, so that an Undo stays
local seen, seen_p, seen_n = {}, nil, -1
function C.tick(proj)
  local n = reaper.CountTracks(0)
  if proj == seen_p and n == seen_n then return nil end
  if proj ~= seen_p then seen = {} end
  seen_p, seen_n = proj, n
  local list = {}
  for i = -1, n - 1 do
    local tr = i < 0 and reaper.GetMasterTrack(0) or reaper.GetTrack(0, i)
    local g = i < 0 and "master" or reaper.GetTrackGUID(tr)
    if not seen[g] then seen[g] = true; list[#list + 1] = tr end
  end
  return C.run(list)
end

-- the notice. hu = Hungarian
local function short(t, hu)
  local o = {}
  for i = 1, math.min(#t, 4) do o[i] = t[i] end
  return table.concat(o, ", ") .. (#t > 4 and (hu and " és még " .. #t - 4 or " and " .. #t - 4 .. " more") or "")
end
function C.message(R, hu)
  local t = {}
  if R.done == 0 and R.failed == 0 then return nil end
  t[1] = hu and "Régi projekt: a csíkok átálltak a REAPER pluginjaira, a mentett beállításaiddal." or "Older project: the strips now use REAPER's plug-ins, with your saved settings."
  if R.sound then t[#t + 1] = hu and "A zengés és a visszhang másik plugin, hasonló beállítással: hallgasd meg." or "Reverb and echo are different plug-ins with similar settings: please listen." end
  if #R.gone > 0 then t[#t + 1] = (hu and "Nincs utódja, kimaradt: " or "No successor, left out: ") .. short(R.gone, hu) .. "." end
  if #R.lost > 0 then t[#t + 1] = (hu and "Egy része nem vihető át, nézd meg: " or "Partly not carried over, please check: ") .. short(R.lost, hu) .. "." end
  if R.failed > 0 then t[#t + 1] = hu and R.failed .. " helyen nem sikerült az átállás." or R.failed .. " place(s) could not be changed over." end
  t[#t + 1] = hu and "Mentsd el a projektet, hogy így maradjon." or "Save the project to keep it."
  if R.backup then
    local b = R.backup:match("([^/\\]+)$")
    t[#t + 1] = hu and "A régi állapot másolata: " .. b or "Copy of the old state: " .. b
  end
  return table.concat(t, "\n")
end
function C.log(R)
  return string.format("%s older project: %d plug-in(s) changed over, %d failed; left out: %s; partly: %s\n", os.date("%Y-%m-%d %H:%M:%S"), R.done, R.failed,
    #R.gone > 0 and table.concat(R.gone, ", ") or "-", #R.lost > 0 and table.concat(R.lost, ", ") or "-")
end
return C
