-- reverb_lib.lua  –  klasszikus AUX-zengetés presetek a ReaVerbate-hez (
-- a Console_Install.lua tölti be). Közvetlenül ne futtasd.

local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local L = dofile(dir .. "channel_strip_lib.lua")

--            név                         room  damp width  pre(ms)  LP(Hz)  HP(Hz)
local R = {}
local P = {
  { "Plate – Vocal",                         60,   35,  100,    60,    9000,   250 },
  { "Plate – Short (Snare, 80s)",     45,   30,  100,    10,   10000,   300 },
  { "Plate – Bright (Synth, Guitar)",        65,   25,  100,    30,   11000,   300 },
  { "Hall",                                  85,   50,  100,    30,    7000,   200 },
  { "Hall – Large (Pad, Ballad)",            95,   60,  100,    40,    6000,   250 },
  { "Chamber",                               55,   55,   90,    20,    7500,   200 },
  { "Room – Drums",                            35,   45,   80,     5,    8000,   150 },
  { "Room – Small / Ambience (Glue)",   20,   55,   70,     0,    7000,   200 },
  { "Gated Snare (put ReaGate at the end of the bus!)",  70,   20,  100,     0,    9000,   300 },
}

local function parse(s)
  if not s or s == "" then return nil end
  local l = s:lower()
  if l:find("inf", 1, true) then return l:find("-inf", 1, true) and -math.huge or math.huge end
  local n = tonumber((l:match("%-?%d*%.?%d+") or ""))
  if n and l:match("%d%s*k") then n = n * 1000 end
  return n
end
local function fmt(tr, fx, p, n)
  local ok, s = reaper.TrackFX_FormatParamValueNormalized(tr, fx, p, n, "")
  if ok and s ~= "" then return s end
  return nil
end

local missing = {}
local function setp(tr, fx, pattern, value, kind)
  local p = L.param(tr, fx, pattern)
  if not p then missing[pattern] = true return end
  local top = fmt(tr, fx, p, 1) or ""
  if kind == "pct" then
    local hi = parse(top)
    if hi and hi <= 1.01 then value = value / 100 end          -- 0..1 kijelzés
  elseif kind == "wet" or kind == "dry" then
    if top:find("%%") then value = (kind == "wet") and 100 or 0  -- %-os kijelzés
    else value = (kind == "wet") and 0 or -math.huge end         -- dB-es kijelzés
  end
  L.set_value(tr, fx, p, value)
end

local function find_verb(tr)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, n = reaper.TrackFX_GetFXName(tr, i, "")
    local ok, id = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_ident")
    if (n and n:lower():find("reaverbate", 1, true)) or (ok and id:lower():find("reaverbate", 1, true)) then return i end
  end
  return -1
end

R.P = P
R.FOLDER = "Reverb presets"


-- preset alkalmazása egy sáv ReaVerbate-jére (ha nincs, felteszi); visszaadja az FX indexét
function R.apply(tr, pr)
  local fx = find_verb(tr)
  if fx < 0 then fx = reaper.TrackFX_AddByName(tr, "ReaVerbate (Cockos)", false, -1) end
  if fx < 0 then fx = reaper.TrackFX_AddByName(tr, "ReaVerbate", false, -1) end
  if fx < 0 then return -1 end
  setp(tr, fx, "^wet",     0,     "wet")
  setp(tr, fx, "^dry",     0,     "dry")
  setp(tr, fx, "room",     pr[2], "pct")
  setp(tr, fx, "damp",     pr[3], "pct")
  setp(tr, fx, "width",    pr[4], "pct")
  setp(tr, fx, "delay",    pr[5])
  setp(tr, fx, "lo.*pass", pr[6])
  setp(tr, fx, "hi.*pass", pr[7])
  return fx
end

function R.report()
  local miss = {}
  for k in pairs(missing) do miss[#miss + 1] = k end
  if #miss > 0 then
    reaper.ShowConsoleMsg("[Reverb presets] These ReaVerbate parameters were not found: " .. table.concat(miss, ", ") .. "\n")
  end
end

local function safe_name(n)
  return (n:gsub("–", "-"):gsub("[^%w%s%.%-_\128-\255]", ""):gsub("%s+", " "))
end

-- Minden preset mentése FX Chain fájlként: FXChains/Reverb presets/<név>.RfxChain
-- (az FX böngészőben: FX Chains > Reverb presets). Egy ideiglenes sávon állítja be és onnan menti.
function R.export()
  local dir = reaper.GetResourcePath() .. "/FXChains/" .. R.FOLDER
  reaper.RecursiveCreateDirectory(dir, 0)
  reaper.PreventUIRefresh(1)
  local idx = reaper.CountTracks(0)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, false)
  local tr = reaper.GetTrack(0, idx)
  local n = 0
  for _, pr in ipairs(P) do
    while reaper.TrackFX_GetCount(tr) > 0 do reaper.TrackFX_Delete(tr, 0) end
    if R.apply(tr, pr) >= 0 then
      local ok, chunk = reaper.GetTrackStateChunk(tr, "", false)
      local a = ok and chunk:find("\nBYPASS ")
      local wak = a and chunk:find("\nWAK [^\n]*", a)
      if a and wak then
        local e = chunk:find("\n", wak + 1) or #chunk
        local body = chunk:sub(a + 1, e)
        local f = io.open(dir .. "/" .. safe_name(pr[1]) .. ".RfxChain", "w")
        if f then f:write(body); f:close(); n = n + 1 end
      end
    end
  end
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.DeleteTrack(tr)
  reaper.PreventUIRefresh(-1)
  return n, dir
end

-- ---------------------------------------------------------------- presetek a ReaVerbate saját listájába
-- A REAPER a VST user preseteket egy .ini fájlban tartja (TrackFX_GetUserPresetFilename adja meg).
-- Bejegyzés: [PresetN] Data=<hex> Len=<bájtok> Name=<név>; [General] NbPresets=N.
-- A script a plugin saját állapotát (vst_chunk) írja be, majd mindegyiket visszatöltéssel ellenőrzi.

local b64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function b64dec(data)
  data = data:gsub('[^' .. b64 .. '=]', '')
  return (data:gsub('.', function(x)
    if x == '=' then return '' end
    local r, f = '', (b64:find(x, 1, true) - 1)
    for i = 6, 1, -1 do r = r .. (f % 2 ^ i - f % 2 ^ (i - 1) > 0 and '1' or '0') end
    return r
  end):gsub('%d%d%d?%d?%d?%d?%d?%d?', function(x)
    if #x ~= 8 then return '' end
    local c = 0
    for i = 1, 8 do c = c + (x:sub(i, i) == '1' and 2 ^ (8 - i) or 0) end
    return string.char(c)
  end))
end
local function tohex(bytes) return (bytes:gsub('.', function(c) return string.format('%02X', c:byte()) end)) end

local function read_file(fn) local f = io.open(fn, 'r') if not f then return nil end local t = f:read('*a') f:close() return t end
local function write_file(fn, t) local f = io.open(fn, 'w') if not f then return false end f:write(t) f:close() return true end

-- ini -> { {name=..., lines={...}} ... } (csak a [PresetN] szekciók)
local function parse_presets(txt)
  local list, cur = {}, nil
  for line in (txt or ''):gmatch('[^\r\n]+') do
    local sec = line:match('^%[(.-)%]$')
    if sec then
      cur = nil
      if sec:match('^Preset%d+$') then cur = { lines = {} }; list[#list + 1] = cur end
    elseif cur then
      cur.lines[#cur.lines + 1] = line
      local n = line:match('^Name=(.*)$')
      if n then cur.name = n end
    end
  end
  return list
end

local function build_ini(list)
  local out = { '[General]', 'NbPresets=' .. #list, '' }
  for i, p in ipairs(list) do
    out[#out + 1] = '[Preset' .. (i - 1) .. ']'
    for _, l in ipairs(p.lines) do out[#out + 1] = l end
    out[#out + 1] = ''
  end
  return table.concat(out, '\n')
end

R.PRESET_PREFIX = ''   -- a presetnevek elé írt előtag (üres = csak a név)

-- napló: ~/Reaper/Console/reverb_preset_log.txt (hibakereséshez)
local LOG = {}
local function log(x) LOG[#LOG + 1] = tostring(x) end
local function flush_log()
  local home = os.getenv("HOME") or ""
  local dir = home .. "/Reaper/Console"
  reaper.RecursiveCreateDirectory(dir, 0)
  local f = io.open(dir .. "/reverb_preset_log.txt", "w")
  if f then f:write(table.concat(LOG, "\n")) f:close() end
end

-- telepítés; visszaad: ok, üzenet
function R.install_presets()
  LOG = {}
  log("REAPER " .. reaper.GetAppVersion() .. "  " .. os.date())
  reaper.PreventUIRefresh(1)
  local idx = reaper.CountTracks(0)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, false)
  local tr = reaper.GetTrack(0, idx)
  local fx = reaper.TrackFX_AddByName(tr, 'ReaVerbate (Cockos)', false, -1)
  if fx < 0 then fx = reaper.TrackFX_AddByName(tr, 'ReaVerbate', false, -1) end
  local function done(ok, msg) log("RESULT: " .. tostring(ok) .. " " .. msg) flush_log() reaper.DeleteTrack(tr) reaper.PreventUIRefresh(-1) return ok, msg end
  if fx < 0 then return done(false, 'ReaVerbate could not be loaded.') end
  local _, fxn = reaper.TrackFX_GetFXName(tr, fx, '')
  local _, ident = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'fx_ident')
  log("fx: " .. tostring(fxn) .. "  ident: " .. tostring(ident))

  -- REAPER returns only the file name (some versions / wrappers: a flag first, then the name)
  local r1, r2 = reaper.TrackFX_GetUserPresetFilename(tr, fx, '')
  local fn = (type(r2) == 'string' and r2 ~= '') and r2 or (type(r1) == 'string' and r1 or nil)
  local okfn = fn ~= nil
  log("preset file: " .. tostring(okfn) .. " " .. tostring(fn))
  if not fn or fn == '' then return done(false, 'REAPER did not return the ReaVerbate preset file.') end
  local okc, test = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk')
  log("vst_chunk ok: " .. tostring(okc) .. " len(b64): " .. #(test or ""))
  -- some REAPER versions do not give the VST state to scripts: then it is read from the track's own state chunk
  -- (REAPER's VST2 block: first line = REAPER's header, middle lines = the plug-in state, last line = program name)
  local use_tc = not okc or test == ''
  local function state_b64()
    if not use_tc then local _, c = reaper.TrackFX_GetNamedConfigParm(tr, fx, 'vst_chunk'); return c end
    local ok, c = reaper.GetTrackStateChunk(tr, "", false)
    if not ok then return nil end
    local blk = c:match("<VST [^\n]*\n(.-)\n%s*>")
    if not blk then return nil end
    local lines = {}
    for l in blk:gmatch("[^\n]+") do local t = l:gsub("^%s+", ""):gsub("%s+$", ""); if t ~= "" then lines[#lines + 1] = t end end
    if #lines < 3 then return nil end
    return table.concat(lines, "", 2, #lines - 1)
  end
  if use_tc then
    local t = state_b64()
    log("state from the track chunk: " .. (t and (#t .. " b64 chars") or "not found"))
    if not t or t == '' then return done(nil, 'skipped – REAPER does not give the ReaVerbate state to scripts (details: ~/Reaper/Console/reverb_preset_log.txt).') end
  end
  local okt, tchunk = reaper.GetTrackStateChunk(tr, "", false)
  log("--- track chunk (ReaVerbate rész) ---")
  if okt then log((tchunk:match("<VST.-\n>") or tchunk:sub(1, 1500))) end

  local entries = {}
  local function params()
    local t = {}
    for i = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do t[i] = reaper.TrackFX_GetParamNormalized(tr, fx, i) end
    return t
  end
  for _, pr in ipairs(P) do
    R.apply(tr, pr)
    local bytes = b64dec(state_b64() or "")
    entries[#entries + 1] = { name = R.PRESET_PREFIX .. pr[1], bytes = bytes, params = params() }
  end
  log("chunk bytes: " .. #entries[1].bytes .. "  hex(first preset): " .. tohex(entries[1].bytes):sub(1, 200))

  local backup = read_file(fn)
  log("--- preset file BEFORE (" .. (backup and #backup or 0) .. " bytes) ---")
  log(backup and backup:sub(1, 3000) or "(no such file)")
  local list = parse_presets(backup)
  local names = {}
  for _, e in ipairs(entries) do names[e.name] = true end
  local kept = {}
  for _, p in ipairs(list) do if not names[p.name] then kept[#kept + 1] = p end end
  for _, e in ipairs(entries) do
    kept[#kept + 1] = { name = e.name, lines = { 'Data=' .. tohex(e.bytes), 'Len=' .. #e.bytes, 'Name=' .. e.name } }
  end
  reaper.RecursiveCreateDirectory(fn:match('^(.*)[/\\]'), 0)
  if not write_file(fn, build_ini(kept)) then return done(false, 'The preset file cannot be written: ' .. fn) end
  local after = read_file(fn) or ""
  log("--- preset file AFTER (" .. #after .. " bytes) ---")
  log(after:sub(1, 1500))

  -- próba-betöltés (futás közben a REAPER a régi listát is tarthatja a memóriában, ezért nem állítunk vissza)
  local okp = reaper.TrackFX_SetPreset(tr, fx, entries[1].name)
  local _, pname = reaper.TrackFX_GetPreset(tr, fx, '')
  log("SetPreset('" .. entries[1].name .. "') -> " .. tostring(okp) .. "  GetPreset: " .. tostring(pname))
  if okp then
    -- the loaded preset must give the same parameters as when it was made; otherwise the file is put back
    local now, diff = params(), 0
    for i, v in pairs(entries[1].params) do diff = math.max(diff, math.abs((now[i] or v) - v)) end
    log("verify: max parameter difference " .. string.format("%.4f", diff))
    if diff > 0.01 then
      if backup then write_file(fn, backup) else os.remove(fn) end
      return done(nil, 'skipped – the preset could not be verified, the ReaVerbate preset file was left as it was (details: ~/Reaper/Console/reverb_preset_log.txt).')
    end
  end
  local _, cnt = reaper.TrackFX_GetPresetIndex(tr, fx)
  log("preset count seen by REAPER now: " .. tostring(cnt))
  if okp then
    return done(true, #entries .. ' presets in the ReaVerbate preset list.\n' .. fn)
  end
  return done(true, #entries .. ' presets written to the ReaVerbate preset file:\n' .. fn
    .. '\n\nREAPER may show the old list while running: restart it and check the ReaVerbate preset list.')
end

return R
