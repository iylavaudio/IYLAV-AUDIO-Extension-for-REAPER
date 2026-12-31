-- IYLAV – Delivery: one-click exports for release (master, instrumental, a cappella, stems)
-- Uses REAPER's own renderer with temporary render settings; the user's render settings, mutes, solos and
-- selection are restored afterwards. Files go to <project folder>/Delivery/<project> <date>/.
local D = {}

local KEYS_NUM = { "RENDER_SETTINGS", "RENDER_BOUNDSFLAG", "RENDER_CHANNELS", "RENDER_SRATE", "RENDER_DITHER",
  "RENDER_NORMALIZE", "RENDER_NORMALIZE_TARGET", "RENDER_BRICKWALL", "RENDER_TAILFLAG", "RENDER_TAILMS",
  "RENDER_ADDTOPROJ", "RENDER_STARTPOS", "RENDER_ENDPOS" }
local KEYS_STR = { "RENDER_FILE", "RENDER_PATTERN", "RENDER_FORMAT", "RENDER_FORMAT2" }

-- mp3_320: LAME, 320 kbps constant bit rate
local FMT = { wav24 = "ZXZhdxgAAA==", wav16 = "ZXZhdxAAAA==", wav32f = "ZXZhdyAAAA==", mp3 = "l3pm", mp3_320 = "bDNwbUABAAABAAAACgAAAP////8EAAAAQAEAAAAAAAA=", flac = "calf" }
local function db2lin(db) return 10 ^ (db / 20) end

local function save_settings()
  local s = { n = {}, s = {} }
  for _, k in ipairs(KEYS_NUM) do s.n[k] = reaper.GetSetProjectInfo(0, k, 0, false) end
  for _, k in ipairs(KEYS_STR) do local _, v = reaper.GetSetProjectInfo_String(0, k, "", false); s.s[k] = v end
  return s
end
local function restore_settings(s)
  for k, v in pairs(s.n) do reaper.GetSetProjectInfo(0, k, v, true) end
  for k, v in pairs(s.s) do reaper.GetSetProjectInfo_String(0, k, v, true) end
end

local function save_state()
  local st = { sel = {}, mute = {}, solo = {} }
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    st.sel[tr] = reaper.IsTrackSelected(tr)
    st.mute[tr] = reaper.GetMediaTrackInfo_Value(tr, "B_MUTE")
    st.solo[tr] = reaper.GetMediaTrackInfo_Value(tr, "I_SOLO")
  end
  return st
end
local function restore_state(st)
  for tr, v in pairs(st.sel) do
    if reaper.ValidatePtr2(0, tr, "MediaTrack*") then
      reaper.SetTrackSelected(tr, v)
      reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", st.mute[tr])
      reaper.SetMediaTrackInfo_Value(tr, "I_SOLO", st.solo[tr])
    end
  end
end

function D.track_cat(tr)
  local _, cat = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
  return ((cat or ""):match("^[^#]*") or ""):lower()
end
-- what the track's type and name say; the user's own mark from the vocal check (saved in the project) comes first
D.VOC = "P_EXT:IYLAVVocal"
function D.is_vocal(tr)
  local _, own = reaper.GetSetMediaTrackInfo_String(tr, D.VOC, "", false)
  if own == "1" then return true elseif own == "0" then return false end
  if D.guess_vocal(tr) then return true end
  local p = reaper.GetParentTrack(tr)
  return p ~= nil and D.is_vocal(p)                      -- everything in a vocal folder is muted / heard with it
end
function D.guess_vocal(tr)
  local c = D.track_cat(tr)
  if c == "lead" or c == "bgv" or c == "vocal" then return true end
  local _, nm = reaper.GetTrackName(tr)
  nm = (nm or ""):lower():gsub("É", "é"):gsub("Ó", "ó")        -- (lower() does not know the accented capitals: "Ének" was not found)
  return (nm:find("vocal") or nm:find("vox") or nm:find("ének") or nm:find("bgv") or nm:find("choir") or nm:find("kórus") or nm:find("%f[%a]voc%f[%A]")) and true or false
end
-- the tracks the vocal check shows: everything with a recording or an instrument on it, and the folders; { tr, name, depth, folder }
function D.voc_list()
  local o, d = {}, 0
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local fd = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH")
    local c = D.track_cat(tr)
    if (fd == 1 or reaper.CountTrackMediaItems(tr) > 0) and c ~= "aux" and c ~= "auxfx" and c ~= "fx" and c ~= "master" then
      local _, nm = reaper.GetTrackName(tr)
      o[#o + 1] = { tr = tr, name = nm, depth = d, folder = fd == 1 }
    end
    d = math.max(0, d + fd)
  end
  return o
end
-- marks a track; a folder takes its tracks along, and a track that is no vocal takes the mark off the folders above it
function D.set_vocal(tr, on)
  local function put(t, v) reaper.GetSetMediaTrackInfo_String(t, D.VOC, v or (on and "1" or "0"), true) end
  local function inside(t, f) local p = reaper.GetParentTrack(t); while p do if p == f then return true end; p = reaper.GetParentTrack(p) end return false end
  -- a folder above loses its mark: its other tracks that count as vocal now keep that as their own mark
  if not on then
    local top, p = nil, reaper.GetParentTrack(tr)
    while p do if D.is_vocal(p) then top = p end; p = reaper.GetParentTrack(p) end
    if top then
      local keep = {}
      for i = 0, reaper.CountTracks(0) - 1 do
        local t = reaper.GetTrack(0, i)
        if t ~= tr and inside(t, top) and not inside(t, tr) and not inside(tr, t) and D.is_vocal(t) then keep[#keep + 1] = t end
      end
      for _, t in ipairs(keep) do put(t, "1") end
    end
  end
  put(tr)
  for i = 0, reaper.CountTracks(0) - 1 do
    local t, p = reaper.GetTrack(0, i), nil
    p = reaper.GetParentTrack(t)
    while p do if p == tr then put(t) break end; p = reaper.GetParentTrack(p) end
  end
  if not on then local p = reaper.GetParentTrack(tr); while p do if D.is_vocal(p) then put(p) end; p = reaper.GetParentTrack(p) end end
  reaper.MarkProjectDirty(0)
end
D.NEEDS_VOC = { instr = true, acap = true, tv = true, pack = true }
-- a vocal track inside a vocal folder: the folder already carries the change
local function in_vocal_folder(tr)
  local p = reaper.GetParentTrack(tr)
  while p do if D.is_vocal(p) then return true end; p = reaper.GetParentTrack(p) end
  return false
end
-- tracks that hold audio themselves (not folders, not the Console's AUX / FX returns)
local function is_source(tr)
  if reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") == 1 then return false end
  local c = D.track_cat(tr)
  if c == "aux" or c == "auxfx" or c == "fx" or c == "master" then return false end
  return reaper.CountTrackMediaItems(tr) > 0
end
-- the stems: top-level folders (drum bus, guitars …) and top-level tracks that hold audio
function D.stem_tracks()
  local out = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.GetParentTrack(tr) == nil then
      if reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") == 1 or is_source(tr) then out[#out + 1] = tr end
    end
  end
  return out
end

function D.out_dir()
  local _, pf = reaper.EnumProjects(-1)
  local base = (pf ~= "" and pf:match("^(.*)[\\/]")) or reaper.GetProjectPath("")
  local name = reaper.GetProjectName(0):gsub("%.[Rr][Pp][Pp]$", "")
  if name == "" then name = "Untitled" end
  local sep = package.config:sub(1, 1)
  local d = base .. sep .. "Delivery" .. sep .. name .. " " .. os.date("%Y-%m-%d")
  reaper.RecursiveCreateDirectory(d, 0)
  return d, name
end

-- one render. o = { fmt, settings, pattern, normalize, target, brickwall, srate }
local function render(dir, o)
  reaper.GetSetProjectInfo_String(0, "RENDER_FILE", dir, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", o.pattern, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT", FMT[o.fmt or "wav24"], true)
  reaper.GetSetProjectInfo(0, "RENDER_SETTINGS", o.settings or 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_BOUNDSFLAG", 1, true)        -- entire project
  reaper.GetSetProjectInfo(0, "RENDER_TAILFLAG", 2, true)          -- tail on "entire project"
  reaper.GetSetProjectInfo(0, "RENDER_TAILMS", 2000, true)         -- reverb / delay tails
  reaper.GetSetProjectInfo(0, "RENDER_CHANNELS", 2, true)
  reaper.GetSetProjectInfo(0, "RENDER_SRATE", o.srate or 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_ADDTOPROJ", 0, true)
  reaper.GetSetProjectInfo(0, "RENDER_DITHER", (o.fmt == "wav16") and 1 or 0, true)
  local nf = o.normalize or 0
  reaper.GetSetProjectInfo(0, "RENDER_NORMALIZE", nf, true)
  if o.target then reaper.GetSetProjectInfo(0, "RENDER_NORMALIZE_TARGET", db2lin(o.target), true) end
  if o.brickwall then reaper.GetSetProjectInfo(0, "RENDER_BRICKWALL", db2lin(o.brickwall), true) end
  reaper.Main_OnCommand(42230, 0)   -- File: Render project, using the most recent render settings, auto-close render dialog
end

-- master limiter + trim bypassed for a mix that goes to a mastering engineer
local function master_bypass(on_off_list)
  local M_ok, M = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "master_channel_lib.lua")
  if not M_ok or not M or not M.FX then return {} end
  local mt = reaper.GetMasterTrack(0)
  local changed = {}
  if on_off_list then
    for _, c in ipairs(on_off_list) do reaper.TrackFX_SetEnabled(mt, c, true) end
    return {}
  end
  for _, nm in ipairs({ M.FX.lim, M.FX.trim }) do
    local L_ok, L = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "channel_strip_lib.lua")
    local f = L_ok and L and L.find_fx and L.find_fx(mt, nm)
    if f and f >= 0 and reaper.TrackFX_GetEnabled(mt, f) then
      reaper.TrackFX_SetEnabled(mt, f, false); changed[#changed + 1] = f
    end
  end
  return changed
end

D.JOBS = {
  { id = "stream",   label = "Master – streaming (WAV 24-bit, as mixed, safety ceiling -1 dBTP)" },
  { id = "mp3",      label = "Master – MP3 (for listening / sending)" },
  { id = "cd",       label = "Master – CD (WAV 16-bit / 44.1 kHz, dithered)" },
  { id = "premaster",label = "Mix for a mastering engineer (WAV 24-bit, master limiter + trim off, peaks -6 dBFS)" },
  { id = "instr",    label = "Instrumental (vocal tracks muted)" },
  { id = "acap",     label = "A cappella (only the vocal tracks)" },
  { id = "tv",       label = "TV mix (vocals 6 dB down – for TV / film / live backing)" },
  { id = "stems",    label = "Stems (top-level folders and tracks, WAV 24-bit)" },
  { id = "selstems", label = "Stems of the selected tracks (WAV 24-bit)" },
}

-- returns a short log line
function D.run(id, dir, name)
  local st = save_state()
  local log
  if id == "stream" then
    -- the Console master is calibrated (CALIBRATE); the brickwall only catches overs, it does not change loudness
    render(dir, { pattern = name .. " - Master", normalize = 64 | 128, brickwall = -1.0 })
    log = "Master (WAV 24-bit)"
  elseif id == "mp3" then
    render(dir, { fmt = "mp3", pattern = name .. " - Master", normalize = 64 | 128, brickwall = -1.0 })
    log = "Master (MP3)"
  elseif id == "cd" then
    render(dir, { fmt = "wav16", srate = 44100, pattern = name .. " - Master CD", normalize = 64 | 128, brickwall = -0.3 })
    log = "Master CD (WAV 16-bit / 44.1 kHz)"
  elseif id == "premaster" then
    local ch = master_bypass()
    -- peak normalize only if too loud: -6 dBFS peaks for the mastering engineer
    render(dir, { pattern = name .. " - Premaster", normalize = 1 | 4 | 256, target = -6.0 })
    master_bypass(ch)
    log = "Premaster (limiter off, peaks max -6 dBFS)"
  elseif id == "instr" or id == "acap" then
    local nv = 0
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      reaper.SetMediaTrackInfo_Value(tr, "I_SOLO", 0)   -- a solo left on would change both exports (restored afterwards)
      if D.is_vocal(tr) then
        nv = nv + 1
        if id == "instr" then reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", 1)
        else reaper.SetMediaTrackInfo_Value(tr, "I_SOLO", 2) end   -- solo in place: the vocal reverb sends still work
      end
    end
    if nv == 0 then restore_state(st); return "no vocal tracks found (name them 'Vocal' / 'Vox' or set the track type)" end
    render(dir, { pattern = name .. (id == "instr" and " - Instrumental" or " - A cappella"), normalize = 64 | 128, brickwall = -1.0 })
    log = (id == "instr" and "Instrumental" or "A cappella") .. " (" .. nv .. " vocal tracks)"
  elseif id == "tv" then
    local nv, vols = 0, {}
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      if D.is_vocal(tr) and not in_vocal_folder(tr) then
        nv = nv + 1
        vols[tr] = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
        reaper.SetMediaTrackInfo_Value(tr, "D_VOL", vols[tr] * 0.5012)   -- -6 dB
      end
    end
    if nv == 0 then restore_state(st); return "no vocal tracks found (name them 'Vocal' / 'Vox' or set the track type)" end
    render(dir, { pattern = name .. " - TV mix", normalize = 64 | 128, brickwall = -1.0 })
    for tr, v in pairs(vols) do reaper.SetMediaTrackInfo_Value(tr, "D_VOL", v) end
    log = "TV mix (" .. nv .. " vocal tracks -6 dB)"
  elseif id == "stems" or id == "selstems" then
    local list = {}
    if id == "stems" then list = D.stem_tracks()
    else for i = 0, reaper.CountSelectedTracks(0) - 1 do list[#list + 1] = reaper.GetSelectedTrack(0, i) end end
    if #list == 0 then restore_state(st); return "no stem tracks (select tracks first)" end
    for i = 0, reaper.CountTracks(0) - 1 do reaper.SetTrackSelected(reaper.GetTrack(0, i), false) end
    for _, tr in ipairs(list) do reaper.SetTrackSelected(tr, true) end
    -- stems only (selected tracks), post-fader, numbered so they line up in any DAW
    render(dir, { pattern = name .. " - Stem $tracknumber $track", settings = 2 })
    log = #list .. " stems"
  end
  restore_state(st)
  return log
end

-- ------------------------------------------------------------------ EXPORT key of the Console's transport (1.101.418)
-- One click, no dialog: files go to <project folder>/Export/ with the time in the name, so nothing is ever overwritten.
D.QUICK = {
  { id = "wav48",  label = "WAV – 24-bit / 48 kHz",                 short = "WAV 48/24",  srate = 48000, fmt = "wav24" },
  { id = "wav96",  label = "WAV – 24-bit / 96 kHz",                 short = "WAV 96/24",  srate = 96000, fmt = "wav24" },
  { id = "mp344",  label = "MP3 – 320 kbps / 44.1 kHz",             short = "MP3 44.1",   srate = 44100, fmt = "mp3_320" },
  { id = "mp348",  label = "MP3 – 320 kbps / 48 kHz",               short = "MP3 48",     srate = 48000, fmt = "mp3_320" },
  { id = "mix48",  label = "Stems, mixed – 24-bit / 48 kHz",        short = "Stems mixed 48/24", srate = 48000, stems = "mixed" },
  { id = "mix96",  label = "Stems, mixed – 24-bit / 96 kHz",        short = "Stems mixed 96/24", srate = 96000, stems = "mixed" },
  { id = "dry48",  label = "Stems, dry – 24-bit / 48 kHz",          short = "Stems dry 48/24",   srate = 48000, stems = "dry" },
  { id = "dry96",  label = "Stems, dry – 24-bit / 96 kHz",          short = "Stems dry 96/24",   srate = 96000, stems = "dry" },
}
local function has_receives(tr) return reaper.GetTrackNumSends(tr, -1) > 0 end
local function is_folder(tr) return reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") == 1 end
local function is_aux(tr) local c = D.track_cat(tr); return c == "aux" or c == "auxfx" or c == "fx" end
local function muted(tr)
  while tr do if reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") > 0.5 then return true end; tr = reaper.GetParentTrack(tr) end
  return false
end
-- mixed: the top-level folders and tracks plus the reverb / delay returns – together they give the mix before the master
function D.mixed_tracks()
  local out = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.GetParentTrack(tr) == nil and not muted(tr) and reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND") > 0.5
       and (is_folder(tr) or is_source(tr) or has_receives(tr)) then out[#out + 1] = tr end
  end
  return out
end
-- dry: every single track that makes sound (also the mic tracks a Drum Sampler feeds), but no folders and no returns
function D.dry_tracks()
  local out = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if not is_folder(tr) and not is_aux(tr) and not muted(tr) then
      local feeds_only = reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND") < 0.5 and reaper.GetTrackNumSends(tr, 0) > 0
      if (is_source(tr) and not feeds_only) or (not is_source(tr) and has_receives(tr)) then out[#out + 1] = tr end
    end
  end
  return out
end
-- instruments stay on in a dry stem, everything else on the track is bypassed for the export
local INST
local function is_instrument(tr, fx)
  if not INST then
    INST = {}
    local ok, R = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "plugin_registry.lua")
    local list = ok and type(R) == "table" and (R.LIST or R) or {}
    for _, e in pairs(list) do if type(e) == "table" and e.inst and e.js then INST[e.js:lower()] = true end end
  end
  local _, id = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
  local _, ty = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_type")
  if (ty or ""):match("i$") then return true end                                  -- VSTi, VST3i, AUi, CLAPi
  id = (id or ""):lower():match("([^/\\]+)$") or ""
  return INST[id] or false
end
local function fx_off(list)
  local off = {}
  for _, tr in ipairs(list) do
    for f = 0, reaper.TrackFX_GetCount(tr) - 1 do
      if reaper.TrackFX_GetEnabled(tr, f) and not is_instrument(tr, f) then
        reaper.TrackFX_SetEnabled(tr, f, false); off[#off + 1] = { tr, f }
      end
    end
  end
  return off
end
local function fx_on(off) for _, o in ipairs(off) do reaper.TrackFX_SetEnabled(o[1], o[2], true) end end

function D.export_dir()
  local _, pf = reaper.EnumProjects(-1)
  local base = (pf ~= "" and pf:match("^(.*)[\\/]")) or reaper.GetProjectPath("")
  local name = reaper.GetProjectName(0):gsub("%.[Rr][Pp][Pp]$", "")
  if name == "" then name = "Untitled" end
  return base .. package.config:sub(1, 1) .. "Export", name
end
local function n_files(dir)
  reaper.EnumerateFiles(dir, -1)                                                  -- drop REAPER's cached listing
  local n = 0; while reaper.EnumerateFiles(dir, n) do n = n + 1 end; return n
end
-- returns ok, one line for the notice
function D.quick(id)
  local q; for _, e in ipairs(D.QUICK) do if e.id == id then q = e end end
  if not q then return false, "?" end
  if reaper.CountTracks(0) == 0 or reaper.GetProjectLength(0) <= 0 then return false, "The project is empty." end
  local dir, name = D.export_dir()
  local stamp = os.date("%Y-%m-%d %H.%M.%S")
  local list
  if q.stems then
    list = q.stems == "dry" and D.dry_tracks() or D.mixed_tracks()
    if #list == 0 then return false, "No tracks to export." end
    dir = dir .. package.config:sub(1, 1) .. name .. " " .. stamp .. " " .. q.short:gsub("/", "-")
  end
  reaper.RecursiveCreateDirectory(dir, 0)
  local before, saved, st, off = n_files(dir), save_settings(), save_state(), {}
  reaper.PreventUIRefresh(1)
  local ok, err = pcall(function()
    if list then
      for i = 0, reaper.CountTracks(0) - 1 do
        local tr = reaper.GetTrack(0, i)
        reaper.SetTrackSelected(tr, false); reaper.SetMediaTrackInfo_Value(tr, "I_SOLO", 0)
      end
      for _, tr in ipairs(list) do reaper.SetTrackSelected(tr, true) end
      if q.stems == "dry" then off = fx_off(list) end
      -- 2 = the selected tracks as stems, 8192 = before the fader and pan
      render(dir, { fmt = "wav24", srate = q.srate, settings = 2 + (q.stems == "dry" and 8192 or 0), pattern = name .. " - $tracknumber $track" })
    else
      -- the mix as it is; the ceiling only catches peaks that would clip in the file
      render(dir, { fmt = q.fmt, srate = q.srate, pattern = name .. " " .. stamp .. " " .. q.short:gsub("/", "-"), normalize = 64 | 128, brickwall = -1.0 })
    end
  end)
  fx_on(off); restore_state(st); restore_settings(saved)
  reaper.PreventUIRefresh(-1)
  local made = n_files(dir) - before
  if not ok then return false, tostring(err) end
  if made < 1 then return false, "No file was written – the export was cancelled or REAPER reported an error." end
  return true, q.short .. "  ·  " .. (list and (made .. " files") or "saved") .. "  ·  Export folder"
end
-- FAST calibration: the master mix from a to b into a temporary file (deleted at once), measured by REAPER itself.
-- The render command that closes its own window. Returns LUFS-I, dBTP and the loudest 20 s ({ a, b, I }), or nil and
-- "stopped" / "silence" / text. warm = seconds rendered before a, so compressors and reverbs are up to speed, not measured.
D.PART = 20
function D.measure(a, b, warm)
  if not reaper.CalculateNormalization then return nil, "this REAPER is too old" end
  local dir = os.getenv("TMPDIR") or "/tmp"; dir = dir:gsub("/+$", "")
  D.meas_n = (D.meas_n or 0) + 1
  local nm = string.format("flow_loudness_%d_%d", os.time(), D.meas_n)
  local f = dir .. "/" .. nm .. ".wav"
  local r0 = math.max(0, a - (warm or 0)); local skip = a - r0
  local saved = save_settings()
  -- a project at 88.2 kHz or more is measured at 48 kHz: the loudness is the same, the plug-ins have half to a quarter of the work
  local sr = reaper.GetSetProjectInfo(0, "PROJECT_SRATE_USE", 0, false) > 0 and reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false) or 0
  if sr <= 0 then local ok, v = reaper.GetAudioDeviceInfo("SRATE"); sr = ok and tonumber(v) or 48000 end
  local lim, okl = nil, false          -- full speed, whatever the project's render speed is (projrenderlimit 0)
  if reaper.get_config_var_string and reaper.set_config_var_string then
    okl, lim = reaper.get_config_var_string("projrenderlimit")
    if okl and tonumber(lim) and tonumber(lim) ~= 0 then pcall(reaper.set_config_var_string, "projrenderlimit", "0", 0) else okl = false end
  end
  local ok, err = pcall(function()
    reaper.GetSetProjectInfo_String(0, "RENDER_FILE", dir, true)
    reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", nm, true)
    reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT", FMT.wav32f, true)
    reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT2", "", true)
    for k, v in pairs({ RENDER_SETTINGS = 0, RENDER_BOUNDSFLAG = 0, RENDER_STARTPOS = r0, RENDER_ENDPOS = b, RENDER_TAILFLAG = 0, RENDER_CHANNELS = 2,
        RENDER_SRATE = sr > 50000 and 48000 or 0, RENDER_ADDTOPROJ = 0, RENDER_DITHER = 0, RENDER_NORMALIZE = 0 }) do reaper.GetSetProjectInfo(0, k, v, true) end
    reaper.Main_OnCommand(42230, 0)
  end)
  restore_settings(saved)
  if okl then pcall(reaper.set_config_var_string, "projrenderlimit", lim, 0) end
  local I, TP, why, part
  if not ok then why = tostring(err)
  elseif not reaper.file_exists(f) then why = "stopped"
  else
    local src = reaper.PCM_Source_CreateFromFile(f)
    local len = src and reaper.GetMediaSourceLength(src) or 0
    if len < (b - r0) * 0.98 - 0.1 then why = "stopped"
    else
      local function lufs(x, y)
        local g = reaper.CalculateNormalization(src, 0, -23, x, y)
        return g and g > 0 and -23 - 20 * math.log(g, 10) or nil
      end
      local p = reaper.CalculateNormalization(src, 3, 0, skip, len)
      if p and p > 0 then I = lufs(skip, len); TP = -20 * math.log(p, 10) end
      if not I or I < -70 or I > 5 or I > TP + 3 then why = (I and I < -70) and "silence" or "no loudness value"; I = nil end
      if I and not warm and b - a > 2 * D.PART then
        for k = 0, math.floor((b - a) / D.PART) - 1 do
          local v = lufs(k * D.PART, (k + 1) * D.PART)
          if v and v > -70 and v < 5 and (not part or v > part.I) then part = { a = a + k * D.PART, b = a + (k + 1) * D.PART, I = v } end
        end
      end
    end
    if src then reaper.PCM_Source_Destroy(src) end
  end
  os.remove(f); os.remove(f .. ".reapeaks")
  if not I then return nil, why end
  return I, TP, part
end
-- the folder name comes from the project, maybe from somebody else: in single quotes the shell runs nothing in it
local function sq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
function D.open_folder(dir)
  reaper.RecursiveCreateDirectory(dir, 0)
  if reaper.CF_ShellExecute then reaper.CF_ShellExecute(dir)
  else os.execute("/usr/bin/open " .. sq(dir)) end
end

-- the menu (gfx.showmenu must be passed in)
function D.menu(showmenu, check)
  -- gfx.showmenu counts every item except separators and submenu headers
  local items, map, n = {}, {}, 0
  local function add(label, id) items[#items + 1] = label; if label ~= "" then n = n + 1; map[n] = id end end
  add("#DELIVERY – files go to <project folder>/Delivery/<project> <date>/")
  add("")
  for _, j in ipairs(D.JOBS) do add(j.label, j.id) end
  add("")
  add("Release package: streaming master + MP3 + instrumental + stems", "pack")
  add("Open the Delivery folder", "open")
  local pick = showmenu(table.concat(items, "|"))
  local id = map[pick]
  if not id then return end
  if reaper.CountTracks(0) == 0 then reaper.MB("The project is empty.", "IYLAV – Delivery", 0); return end
  local dir, name = D.out_dir()
  if id == "open" then
    D.open_folder(dir)
    return
  end
  local proj = reaper.EnumProjects(-1)
  local function go()
  if reaper.EnumProjects(-1) ~= proj then return end          -- the folder and the name belong to that project
  local saved = save_settings()
  reaper.PreventUIRefresh(1)
  local log = {}
  local ids = (id == "pack") and { "stream", "mp3", "instr", "stems" } or { id }
  for _, j in ipairs(ids) do log[#log + 1] = "• " .. (D.run(j, dir, name) or "?") end
  restore_settings(saved)
  reaper.PreventUIRefresh(-1)
  reaper.MB("Done:\n" .. table.concat(log, "\n") .. "\n\nFolder:\n" .. dir, "IYLAV – Delivery", 0)
  end
  if check and D.NEEDS_VOC[id] then return check(id, go) end      -- which tracks are the vocals? (the window in IYLAV - Delivery.lua)
  go()
end

return D
