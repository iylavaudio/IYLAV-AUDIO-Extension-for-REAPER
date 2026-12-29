-- drum_sampler_lib.lua  –  IYLAV – Drum Sampler: tracks, kits and kit download
-- SINGLE: one stereo instrument track with the sampler.
-- MULTI:  a folder (group bus in the Console) with the sampler track – MIDI only, it sends no audio itself –
--         and one track per mic, each fed by a post-FX / pre-fader send from the sampler's outputs.
-- Switching the plug-in's Output between Single and Multi builds / restores this routing by itself (D.sync,
-- called by the Console engine about once a second), as do the Perspective and Mic tracks switches.
-- The kits are downloaded once each, only when the user agrees (INFO > ONLINE: ON CLICK).
local D = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""

D.FX = "JS:Flow_DrumSampler.jsfx"
D.TITLE = "IYLAV – Drum Sampler"
D.KITS = {
  [0] = { dir = "DRSKit",   branch = "drumkit",           name = "DRS Kit (DrumGizmo team, CC BY 4.0)",
          desc = "a natural, unprocessed recording with 13 mics", dl = "450 MB", disk = "750 MB" },
  -- [1] SMDrums: NOT downloaded by IYLAV. The user downloads it
  -- himself from the authors' REAPER forum thread; IMPORT KIT copies his download on his own disk
  [1] = { dir = "SMDrums", import = true, name = "SMDrums (recorded by Scott McLean, edited by Tod Stillwell)",
          url = "https://forum.cockos.com/showthread.php?t=150868", disk = "about 0.8 GB" },
}
-- sample sets of the other sampler plug-ins (same download path; the plug-in asks with gmem[900000] = index + 1)
D.XKITS = {
  [20] = { dir = "Keys", branch = "keys", name = "Keys samples: Grand Piano (Salamander, CC BY 3.0) + Electric Piano (jRhodes3d, CC BY 4.0)", plug = "Keys",
           desc = "both sampled keyboards in one download (the organ and the clav need nothing)", dl = "about 135 MB", disk = "360 MB" },
  [21] = { dir = "Bass", branch = "bass", name = "Bass samples: Black And Blue Basses (Karoryfer Samples, CC0)", plug = "Bass",
           desc = "a five-string bass guitar, every fret in 4 layers with 4 takes each, staccato, ghost notes and release noise", dl = "about 81 MB", disk = "185 MB" },
  [22] = { dir = "BassGrowl", branch = "bass-growl2", tag = "growl-2", name = "Bass samples GROWL: Growlybass (Karoryfer Samples, CC0)", plug = "Bass",
           desc = "a four-string bass guitar with both pickups, open and growling", dl = "about 49 MB", disk = "120 MB" },
}
local function kitdef(k) return D.KITS[k or 0] or D.XKITS[k or 0] end
local MIDI_ALL = 4096 + (63 << 5)          -- all MIDI devices, all channels (same as track_lib)
-- track name, sampler output (0-based), stereo?, pan in drummer view (-1 left … +1 right). Right-handed kit as it
-- stands in the room; Listener view = mirrored (the plug-in swaps the overheads / room itself).
local OUTS = {
  { "Overheads", 0, true, 0 }, { "Room", 2, true, 0 }, { "Kick Front", 4, false, 0 }, { "Kick Back", 5, false, 0 },
  { "Snare Top", 6, false, 0 }, { "Snare Bottom", 7, false, 0 }, { "Tom 1", 8, false, -0.2 }, { "Tom 2", 9, false, 0.3 },
  { "Tom 3", 10, false, 0.5 }, { "Hi-Hat", 11, false, -0.5 }, { "Ride", 12, false, 0.45 },
}
-- one instrument group, one colour: the folder and the mic tracks in the Console's drum blue, the MIDI track darker.
-- "drums#3" = the Console engine's own tag for a drum track with the current colour rule, so it leaves them as they are.
local DRUM_TAG = "drums#3"
local function col(r, g, b) return reaper.ColorToNative(r, g, b) | 0x1000000 end
local OUT_BY = {}
for _, o in ipairs(OUTS) do OUT_BY[o[2]] = o end

-- Channel Strip settings. RAW = everything off. Starting presets: common engineering starting points per mic
-- (to learn from and change), no tape on single tracks.
-- RAW = every section off AND every value back to the Channel Strip's own defaults (a clean, neutral strip)
local RAW = { ["filters in"] = 0, ["hpf hz (20 = off)"] = 20, ["lpf hz (22000 = off)"] = 22000,
  ["gate in"] = 0, ["gate threshold db"] = -50, ["gate range db (40 = full)"] = 20, ["gate hold ms"] = 50,
  ["gate release ms"] = 200, ["gate fast attack"] = 0,
  ["comp in"] = 0, ["comp threshold db"] = -10, ["comp ratio"] = 2, ["comp release ms"] = 300, ["comp fast attack"] = 0,
  ["comp make-up db"] = 0,
  ["eq in"] = 0, ["lf gain db"] = 0, ["lf freq hz"] = 100, ["lmf gain db"] = 0, ["lmf freq hz"] = 400, ["lmf q"] = 1,
  ["hmf gain db"] = 0, ["hmf freq hz"] = 2500, ["hmf q"] = 1, ["hf gain db"] = 0, ["hf freq hz"] = 8000,
  ["tape in"] = 0, ["de-esser in"] = 0, ["de-esser freq hz"] = 6000, ["de-esser threshold db"] = -20 }
local function P(t) for k, v in pairs(RAW) do if t[k] == nil then t[k] = v end end return t end
local PRESET = {
  [0] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 100, ["eq in"] = 1, ["lmf gain db"] = -2, ["lmf freq hz"] = 400,
           ["lmf q"] = 1, ["hf gain db"] = 2, ["hf freq hz"] = 12000 },                                    -- Overheads
  [2] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 60, ["comp in"] = 1, ["comp threshold db"] = -24,
           ["comp ratio"] = 6, ["comp release ms"] = 200, ["comp fast attack"] = 1, ["comp make-up db"] = 6,
           ["eq in"] = 1, ["lmf gain db"] = -3, ["lmf freq hz"] = 500, ["lmf q"] = 1 },                     -- Room (squashed)
  [4] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 30, ["comp in"] = 1, ["comp threshold db"] = -16,
           ["comp ratio"] = 4, ["comp release ms"] = 150, ["comp fast attack"] = 0, ["comp make-up db"] = 3,
           ["eq in"] = 1, ["lf gain db"] = 3, ["lf freq hz"] = 60, ["lmf gain db"] = -4, ["lmf freq hz"] = 380,
           ["lmf q"] = 1.4, ["hmf gain db"] = 3, ["hmf freq hz"] = 4000, ["hmf q"] = 1 },                   -- Kick Front
  [5] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 30, ["eq in"] = 1, ["lf gain db"] = 2, ["lf freq hz"] = 50,
           ["lmf gain db"] = -3, ["lmf freq hz"] = 300, ["lmf q"] = 1.2 },                                 -- Kick Back
  [6] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 80, ["comp in"] = 1, ["comp threshold db"] = -18,
           ["comp ratio"] = 4, ["comp release ms"] = 150, ["comp make-up db"] = 3, ["eq in"] = 1,
           ["lmf gain db"] = -2, ["lmf freq hz"] = 600, ["lmf q"] = 1.2, ["hmf gain db"] = 2, ["hmf freq hz"] = 5000,
           ["hmf q"] = 0.8, ["hf gain db"] = 1.5, ["hf freq hz"] = 10000 },                               -- Snare Top
  [7] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 150, ["eq in"] = 1, ["lmf gain db"] = -3, ["lmf freq hz"] = 400,
           ["lmf q"] = 1, ["hmf gain db"] = 2, ["hmf freq hz"] = 6000, ["hmf q"] = 1 },                    -- Snare Bottom
  [11] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 300, ["eq in"] = 1, ["lmf gain db"] = -2, ["lmf freq hz"] = 600,
            ["lmf q"] = 1, ["hf gain db"] = 1.5, ["hf freq hz"] = 10000 },                                -- Hi-Hat
  [12] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = 250, ["eq in"] = 1, ["lmf gain db"] = -2, ["lmf freq hz"] = 500,
            ["lmf q"] = 1 },                                                                                 -- Ride
}
for k, hp in pairs({ [8] = 60, [9] = 50, [10] = 40 }) do                                                    -- Toms
  PRESET[k] = P{ ["filters in"] = 1, ["hpf hz (20 = off)"] = hp, ["gate in"] = 1, ["gate threshold db"] = -35,
                 ["gate range db (40 = full)"] = 15, ["gate hold ms"] = 150, ["gate release ms"] = 300,
                 ["comp in"] = 1, ["comp threshold db"] = -16, ["comp ratio"] = 3, ["comp make-up db"] = 2,
                 ["eq in"] = 1, ["lmf gain db"] = -4, ["lmf freq hz"] = 450 - (k - 8) * 50, ["lmf q"] = 1.2,
                 ["hmf gain db"] = 3, ["hmf freq hz"] = 3500, ["hmf q"] = 1 }
end

-- ------------------------------------------------------------------ kits / download
local function tdir() return reaper.GetResourcePath() .. "/Data/TheFlow/" end
function D.kit_ok(k) local K = kitdef(k); return K and reaper.file_exists(tdir() .. K.dir .. "/kit.ok") end
-- an installed sample set older than the one this version knows (K.tag, first line of kit.ok): it plays on, but may be replaced
function D.kit_old(k)
  local K = kitdef(k); if not (K and K.tag) then return false end
  local f = io.open(tdir() .. K.dir .. "/kit.ok", "r"); if not f then return false end
  local t = (f:read("l") or ""):gsub("%s", ""); f:close()
  return t ~= K.tag
end
function D.downloading(k) local K = kitdef(k); return K and reaper.file_exists(tdir() .. "downloading_" .. K.dir .. ".txt") end

-- SMDrums import: the three unzipped downloads, found in Downloads / Desktop / Documents or in a folder the user picks
local SMD_PROBE = { "SMDrums Multi-Mic (Samples)/Kik 8-RR/Inside/RR1/01_Kik_Cls_RR1.wav",
                    "SMD Cymbals Stereo (Samples)/Hi-Hat (Samples)/01 Hat Tight 1/RR1/01_Hat_Tight_Cnt_RR1.wav" }
local function smd_root_ok(r)
  for _, f in ipairs(SMD_PROBE) do if not reaper.file_exists(r .. "/" .. f) then return false end end
  return true
end
local function open_url(u) if reaper.ExecProcess then reaper.ExecProcess('/usr/bin/open "' .. u .. '"', -2) else os.execute('/usr/bin/open "' .. u .. '" &') end end
local function sq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
function D.import(k)
  local K = kitdef(k)
  local home = os.getenv("HOME") or ""
  local root
  for _, c in ipairs({ home .. "/Downloads", home .. "/Desktop", home .. "/Documents" }) do
    if smd_root_ok(c) then root = c; break end
  end
  if not root then
    local r = reaper.MB("SMDrums is not part of IYLAV – you download it yourself, free, from its authors:\n"
      .. "recorded by Scott McLean, edited and programmed by Tod Stillwell (REAPER forum thread \"SMDrums for RS5K, TX16Wx, and Kontakt\").\n\n"
      .. "From the first post, under \"Kontakt 5 files\", download these three and unzip them into your Downloads folder:\n"
      .. "   • SMDrums Multi-Mic (Samples).zip  (about 1.4 GB – kick, snares, toms, every mic)\n"
      .. "   • SMD Stereo Cymbals (Samples).zip  (about 1.8 GB – hi-hat, rides, crashes)\n"
      .. "   • SMD Snare_HyB Stereo (Samples).zip  (69 MB – optional)\n"
      .. "You do not need Kontakt: the Drum Sampler reads the WAV files.\n\n"
      .. "Yes = open the download page in your browser.\nNo = I have unzipped them somewhere else – let me choose the folder.", D.TITLE, 3)
    if r == 6 then open_url(K.url); return false end
    if r ~= 7 then return false end
    if not reaper.JS_Dialog_BrowseForFolder then
      reaper.MB("Unzip the downloads into your Downloads, Desktop or Documents folder, then press IMPORT KIT again.", D.TITLE, 0)
      return false
    end
    local ok, f = reaper.JS_Dialog_BrowseForFolder("The folder that holds the unzipped SMDrums folders", home .. "/Downloads")
    if ok ~= 1 or not f or f == "" then return false end
    if not smd_root_ok(f) then
      reaper.MB("The SMDrums folders were not found in\n" .. f .. "\n\nChoose the folder that holds \"SMDrums Multi-Mic (Samples)\" and \"SMD Cymbals Stereo (Samples)\".", D.TITLE, 0)
      return false
    end
    root = f
  end
  local list = dofile(dir .. "smdrums_import.lua")
  if reaper.MB("Import SMDrums from\n" .. root .. "?\n\n" .. #list .. " sample files (" .. K.disk .. ") are copied to REAPER/Data/TheFlow/SMDrums – "
      .. "sound unchanged; your download stays where it is (you can delete it afterwards).\n"
      .. "The Drum Sampler loads the kit by itself when the copy is ready (the first load takes a little while).", D.TITLE, 4) ~= 6 then return false end
  local kd = tdir()
  reaper.RecursiveCreateDirectory(kd .. K.dir, 0)
  local tmp = os.getenv("TMPDIR") or "/tmp/"
  if not tmp:match("/$") then tmp = tmp .. "/" end
  local sh = tmp .. "flow_smdrums_import.sh"
  local f = io.open(sh, "wb")
  if not f then reaper.MB("Could not write " .. sh, D.TITLE, 0) return false end
  local KD, M = kd .. K.dir, kd .. "downloading_" .. K.dir .. ".txt"
  f:write("#!/bin/sh\n# IYLAV – SMDrums import (copies the user's own download; nothing is downloaded)\n")
  f:write("M=" .. sq(M) .. "; E=" .. sq(kd .. "download_error_" .. K.dir .. ".txt") .. "; K=" .. sq(KD) .. "; S=" .. sq(root) .. "\n")
  f:write('rm -f "$E" "$K/kit.ok"; date > "$M"\n')
  f:write('fail() { printf "%s\\n" "$1" > "$E"; rm -f "$M"; exit 1; }\n')
  local dirs = {}
  for _, e in ipairs(list) do local d = e[1]:match("^(.-)/") ; if d and not dirs[d] then dirs[d] = true; f:write('mkdir -p "$K"/' .. sq(d) .. ' || fail "mkdir"\n') end end
  for _, e in ipairs(list) do
    f:write('cp "$S"/' .. sq(e[2]) .. ' "$K"/' .. sq(e[1]) .. ' || fail ' .. sq("missing: " .. e[2]) .. '\n')
  end
  f:write('echo "SMDrums import $(date)" > "$K/kit.ok"; rm -f "$M"\n')
  f:close()
  reaper.ExecProcess('/bin/sh "' .. sh .. '"', -1)
  if D.log then D.log("SMDrums import started from " .. root) end
  return false
end

function D.download(ask, k)
  k = k or 0
  local K = kitdef(k); if not K then return false end
  if D.kit_ok(k) and not D.kit_old(k) then return true end
  if K.import then
    if D.downloading(k) then reaper.MB("SMDrums is being copied. The sampler loads it by itself when it is ready.", D.TITLE, 0) return false end
    return D.import(k)
  end
  if D.downloading(k) then
    reaper.MB(K.name .. " is being downloaded. The sampler loads it by itself when it is ready.", D.TITLE, 0)
    return false
  end
  if ask then
    local r = reaper.MB("IYLAV – " .. (K.plug or "Drum Sampler") .. ": download " .. (K.plug and "the samples " or "the kit ") .. K.name .. "?\n"
      .. K.desc .. " – " .. K.dl .. " to download, " .. K.disk .. " on disk.\n\n"
      .. "It goes to REAPER/Data/TheFlow/" .. K.dir .. " and is needed only once.\n"
      .. "The sampler loads " .. (K.plug and "them" or "the kit") .. " by itself when the download is ready.", D.TITLE, 4)
    if r ~= 6 then return false end
  end
  local tmp = os.getenv("TMPDIR") or "/tmp/"
  if not tmp:match("/$") then tmp = tmp .. "/" end
  -- the script is copied first: an update may replace the original while it runs
  local src = io.open(dir .. "drumkit_download.sh", "rb")
  local sh = dir .. "drumkit_download.sh"
  if src then
    local data = src:read("a"); src:close()
    local f = io.open(tmp .. "flow_drumkit_run_" .. k .. ".sh", "wb")
    if f then f:write(data); f:close(); sh = tmp .. "flow_drumkit_run_" .. k .. ".sh" end
  end
  reaper.ExecProcess('/bin/sh "' .. sh .. '" "' .. tmp .. 'flow_drumkit_download_' .. k .. '.txt" '
    .. K.branch .. ' ' .. K.dir, -1)
  return false
end

-- ------------------------------------------------------------------ helpers
-- short diagnostic log: ~/Reaper/Console/drum_sampler_log.txt (kept below ~100 KB)
local LOGF = (os.getenv("HOME") or "") .. "/Reaper/Console/drum_sampler_log.txt"
local function dlog(msg)
  local f = io.open(LOGF, "a"); if not f then return end
  if f:seek("end") > 100000 then f:close(); os.remove(LOGF .. ".old"); os.rename(LOGF, LOGF .. ".old"); f = io.open(LOGF, "a"); if not f then return end end
  f:write(os.date("%Y-%m-%d %H:%M:%S  "), msg, "\n"); f:close()
end
D.log = dlog
local function insert_at(idx)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
  reaper.InsertTrackAtIndex(idx, true)
  return reaper.GetTrack(0, idx)
end

local function new_track(name)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
  reaper.Main_OnCommand(40001, 0)
  local tr = reaper.GetSelectedTrack(0, 0)
  if not tr then tr = insert_at(reaper.CountTracks(0)) end
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name, true)
  return tr
end

local function empty_bar(tr, name)
  local cur = reaper.GetCursorPosition()
  local _, meas = reaper.TimeMap2_timeToBeats(0, cur)
  meas = math.floor(meas or 0)
  local t0 = reaper.TimeMap2_beatsToTime(0, 0, meas)
  local t1 = reaper.TimeMap2_beatsToTime(0, 0, meas + 1)
  if not t1 or t1 <= t0 then return end
  local it = reaper.CreateNewMIDIItemInProj(tr, t0, t1, false)
  local tk = it and reaper.GetActiveTake(it)
  if tk then reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", name, true) end
end

local function ext(tr, key, val)
  if val ~= nil then reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. key, val, true); return val end
  local _, v = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. key, "", false)
  return v or ""
end

local function param(tr, fx, name)
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, n = reaper.TrackFX_GetParamName(tr, fx, p, "")
    if n == name then return p end
  end
end

-- the mic tracks fed by a sampler track: { { track, output } }
local function mic_tracks(tr)
  local t = {}
  for i = 0, reaper.GetTrackNumSends(tr, 0) - 1 do
    local dst = reaper.GetTrackSendInfo_Value(tr, 0, i, "P_DESTTRACK")
    if dst then
      local o = tonumber(ext(dst, "FlowDrumMic"))
      if not o then   -- kits made before 1.84 (our own track names): the output from the send's source channel
        local _, dn = reaper.GetTrackName(dst)
        local src = math.floor(reaper.GetTrackSendInfo_Value(tr, 0, i, "I_SRCCHAN"))
        local guess = src >= 2 and OUT_BY[(src & 1023) - 2]
        if guess and dn:sub(-#guess[1] - 3) == " – " .. guess[1] then o = guess[2] end
      end
      if o and OUT_BY[o] then
        t[#t + 1] = { dst, o }
        if ext(dst, "FlowDrumMic") == "" then ext(dst, "FlowDrumMic", tostring(o)) end
      end
    end
  end
  return t
end

-- Channel Strip of a track: set the given parameters (by name, lower case); false while the strip is not there yet
local function strip_fx(tr)
  for f = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, fn = reaper.TrackFX_GetFXName(tr, f, "")
    if fn:find("Clean Strip", 1, true) or fn:find("Channel Strip", 1, true) then return f end
  end
end
local function set_strip(tr, vals)
  local f = strip_fx(tr); if not f then return false end
  local n_set = 0
  for p = 0, reaper.TrackFX_GetNumParams(tr, f) - 1 do
    local _, n = reaper.TrackFX_GetParamName(tr, f, p, "")
    local v = vals[(n or ""):lower()]
    if v then reaper.TrackFX_SetParam(tr, f, p, v); n_set = n_set + 1 end
  end
  return true, n_set
end
-- how many of the wanted values the strip does NOT have (something else changed them back)
local function strip_diff(tr, vals)
  local f = strip_fx(tr); if not f then return -1 end
  local bad = 0
  for p = 0, reaper.TrackFX_GetNumParams(tr, f) - 1 do
    local _, n = reaper.TrackFX_GetParamName(tr, f, p, "")
    local v = vals[(n or ""):lower()]
    if v and math.abs(reaper.TrackFX_GetParam(tr, f, p) - v) > 0.01 then bad = bad + 1 end
  end
  return bad
end

-- ------------------------------------------------------------------ routing
local function dump(tr, fx, why)
  local _, nm = reaper.GetTrackName(tr)
  local pins_t = {}
  for k = 0, 12 do local lo = reaper.TrackFX_GetPinMappings(tr, fx, 1, k); pins_t[#pins_t + 1] = string.format("%d", lo) end
  local snd = {}
  for i = 0, reaper.GetTrackNumSends(tr, 0) - 1 do
    local dst = reaper.GetTrackSendInfo_Value(tr, 0, i, "P_DESTTRACK")
    local dn = dst and select(2, reaper.GetTrackName(dst)) or "?"
    snd[#snd + 1] = dn .. "<" .. math.floor(reaper.GetTrackSendInfo_Value(tr, 0, i, "I_SRCCHAN"))
  end
  dlog(string.format("[%s] '%s': nchan %d, mainsend %d, pins %s, sends %d: %s", why, nm,
    reaper.GetMediaTrackInfo_Value(tr, "I_NCHAN"), reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND"),
    table.concat(pins_t, ","), #snd, table.concat(snd, " | ")))
end
local function pins(tr, fx, shift)
  for k = 0, 12 do reaper.TrackFX_SetPinMappings(tr, fx, 1, k, 1 << (k + shift), 0) end
end

-- MULTI around an existing sampler track: 16 channels, output k -> channel k + 2 (channels 1/2 stay silent, so the
-- Channel Strip the Console puts on every track works on silence there), no main send, a folder and the mic tracks.
-- REAPER's own "build routing for the extra outputs" (asked when a plug-in with many outputs is added) makes
-- empty tracks fed by stereo-pair sends. They are replaced by the Drum Sampler's own mic tracks.
local function remove_foreign(tr)
  local gone = 0
  for i = reaper.GetTrackNumSends(tr, 0) - 1, 0, -1 do
    local dst = reaper.GetTrackSendInfo_Value(tr, 0, i, "P_DESTTRACK")
    if dst and ext(dst, "FlowDrumMic") == "" then
      local _, dn = reaper.GetTrackName(dst)
      local ours = false
      for _, o in ipairs(OUTS) do if dn:sub(-#o[1] - 3) == " – " .. o[1] then ours = true end end
      if not ours and reaper.CountTrackMediaItems(dst) == 0 and reaper.GetTrackNumSends(dst, -1) <= 1 then
        reaper.RemoveTrackSend(tr, 0, i)
        reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
        reaper.DeleteTrack(dst)
        gone = gone + 1
      end
    end
  end
  if gone > 0 then
    -- the sampler may have been made the parent of those tracks: it has no children of its own any more
    local idx = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER"))
    local nxt = reaper.GetTrack(0, idx)
    if reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0 and not (nxt and reaper.GetParentTrack(nxt) == tr) then
      reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
    end
    dlog("replaced " .. gone .. " tracks of REAPER's own multi-output routing with the Drum Sampler's mic tracks")
  end
end

function D.make_multi(tr, fx)
  remove_foreign(tr)
  reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", 16)
  pins(tr, fx, 2)
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)
  ext(tr, "ConsoleCat", DRUM_TAG); ext(tr, "FlowDrumRaw", "1")
  reaper.SetTrackColor(tr, col(44, 78, 110))
  if #mic_tracks(tr) > 0 then return end           -- back from Single: the mic tracks are still there
  local _, nm = reaper.GetTrackName(tr)
  local name = nm:gsub("%s*–%s*Sampler %(MIDI%)$", "")
  -- an unnamed track, or one named after the plug-in ("IYLAV – Drum Sampler"), becomes "Drums"
  if name == "" or name:match("^Track %d+$") or name:find("Drum Sampler", 1, true) then name = "Drums" end
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name .. " – Sampler (MIDI)", true)
  local persp = ext(tr, "FlowDrumPersp") == "1" and -1 or 1
  local pre = ext(tr, "FlowDrumPre") == "1"
  local p = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) - 1
  local d0 = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH")
  local folder = insert_at(p)
  reaper.GetSetMediaTrackInfo_String(folder, "P_NAME", name, true)
  reaper.SetTrackColor(folder, col(62, 106, 148))
  ext(folder, "FlowDrumFolder", "1")
  -- the drum bus (folder) gets its Bus Channel preset with the mic tracks – set by D.sync once the Bus Channel is on the folder
  ext(folder, "FlowDrumBus", pre and "pre" or "raw")
  local last = tr
  for i, o in ipairs(OUTS) do
    local ot = insert_at(p + 1 + i)
    reaper.GetSetMediaTrackInfo_String(ot, "P_NAME", name .. " – " .. o[1], true)
    reaper.SetMediaTrackInfo_Value(ot, "I_RECARM", 0)
    reaper.SetMediaTrackInfo_Value(ot, "D_PAN", o[4] * persp)
    ext(ot, "FlowDrumMic", tostring(o[2]))
    -- no "Drums" starting preset from the Console; D.sync sets their Channel Strip
    -- (raw or the starting preset) as soon as it appears
    ext(ot, "ConsoleCat", DRUM_TAG); ext(ot, "FlowDrumRaw", pre and "pre" or "1")
    reaper.SetTrackColor(ot, col(62, 106, 148))
    local si = reaper.CreateTrackSend(tr, ot)
    if si < 0 then dlog("send to " .. o[1] .. " could not be created") end
    if si >= 0 then
      local ch = o[2] + 2
      reaper.SetTrackSendInfo_Value(tr, 0, si, "I_SRCCHAN", o[3] and ch or (ch | 1024))   -- 1024: mono source
      reaper.SetTrackSendInfo_Value(tr, 0, si, "I_DSTCHAN", 0)
      reaper.SetTrackSendInfo_Value(tr, 0, si, "I_SENDMODE", 3)                         -- post-FX, pre-fader
      reaper.SetTrackSendInfo_Value(tr, 0, si, "D_VOL", 1)
    end
    last = ot
  end
  reaper.SetMediaTrackInfo_Value(folder, "I_FOLDERDEPTH", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
  reaper.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", d0 - 1)
  -- the sampler (MIDI) track must be the first one inside the folder
  local fi = math.floor(reaper.GetMediaTrackInfo_Value(folder, "IP_TRACKNUMBER")) - 1
  if reaper.GetTrack(0, fi + 1) ~= tr then
    local sel = {}
    for i = 0, reaper.CountSelectedTracks(0) - 1 do sel[#sel + 1] = reaper.GetSelectedTrack(0, i) end
    reaper.SetOnlyTrackSelected(tr)
    reaper.ReorderSelectedTracks(fi + 1, 0)
    reaper.SetTrackSelected(tr, false)
    for _, t in ipairs(sel) do if reaper.ValidatePtr(t, "MediaTrack*") then reaper.SetTrackSelected(t, true) end end
    dlog("sampler track moved to the top of its folder")
  end
  local order = {}
  for i = fi, fi + #OUTS + 1 do local t = reaper.GetTrack(0, i); if t then order[#order + 1] = select(2, reaper.GetTrackName(t)) end end
  dlog("folder order: " .. table.concat(order, " | "))
end

-- SINGLE: the stereo mix on channels 1/2 through the track's own main send (the mic tracks stay, silent)
function D.make_single(tr, fx)
  pins(tr, fx, 0)
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 1)
end

function D.add(multi)
  local ok, name = reaper.GetUserInputs(D.TITLE .. (multi and " – multi" or ""), 1,
    "Name (Drums gives the drum colour),extrawidth=120", "Drums")
  if not ok then return end
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then name = "Drums" end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = new_track(name)
  local fx = reaper.TrackFX_AddByName(tr, D.FX, false, -1000)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", MIDI_ALL)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  ext(tr, "FlowDrumPersp", "0"); ext(tr, "FlowDrumPre", "0")
  if fx >= 0 then
    reaper.TrackFX_SetParam(tr, fx, 0, multi and 1 or 0)                          -- slider1: Single / Multi
    ext(tr, "FlowDrumMode", multi and "1" or "0")
    -- a freshly loaded JSFX can drop a value set at once: D.sync sets it again until the plug-in shows it
    ext(tr, "FlowDrumWant", multi and "1" or "0")
    if multi then D.make_multi(tr, fx) end
  end
  empty_bar(tr, name)
  if fx >= 0 then dlog("added (" .. (multi and "multi" or "single") .. "), plug-in Output now " .. reaper.TrackFX_GetParam(tr, fx, 0)); dump(tr, fx, "added") end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("IYLAV – Drum Sampler" .. (multi and " (multi)" or ""), -1)
  reaper.TrackList_AdjustWindows(false)
  if fx < 0 then
    reaper.MB("Could not load IYLAV – Drum Sampler (Effects/Flow_DrumSampler.jsfx).\n"
      .. "Restart REAPER once so the Console can install it.", D.TITLE, 0)
  else
    local kp = param(tr, fx, "Kit")
    D.download(true, kp and math.floor(reaper.TrackFX_GetParam(tr, fx, kp) + 0.5) or 0)
    reaper.TrackFX_Show(tr, fx, 3)
  end
  return tr
end

-- (IYLAV – Percussion Sampler was retired on 2026-12-18, deleted 2026-12-19)

-- ------------------------------------------------------------------ IYLAV – Bass (sampled bass guitar)
D.BASS_FX = "JS:Flow_BassGuitar.jsfx"
function D.add_bass(inst)
  inst = inst or 0                                                               -- 0 = DARK, 1 = GROWL
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = new_track("Bass")
  local fx = reaper.TrackFX_AddByName(tr, D.BASS_FX, false, -1000)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", MIDI_ALL)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  if fx >= 0 then reaper.TrackFX_SetParam(tr, fx, 11, inst) end                  -- slider12: instrument
  empty_bar(tr, "Bass")
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("IYLAV – Bass", -1)
  reaper.TrackList_AdjustWindows(false)
  if fx < 0 then
    reaper.MB("Could not load IYLAV – Bass (Effects/Flow_BassGuitar.jsfx).\n"
      .. "Restart REAPER once so the Console can install it.", D.TITLE, 0)
  else
    D.download(true, 21 + inst)
    reaper.TrackFX_Show(tr, fx, 3)
  end
  return tr
end

-- ------------------------------------------------------------------ IYLAV – Keys (grand piano / electric piano)
D.KEYS_FX = "JS:Flow_Keys.jsfx"
function D.add_keys(inst)
  inst = inst or 0
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local NAMES = { [0] = "Piano", "E-Piano", "Organ", "Clav" }
  local tr = new_track(NAMES[inst] or "Keys")
  local fx = reaper.TrackFX_AddByName(tr, D.KEYS_FX, false, -1000)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", MIDI_ALL)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  if fx >= 0 then reaper.TrackFX_SetParam(tr, fx, 0, inst) end                   -- slider1: instrument
  empty_bar(tr, NAMES[inst] or "Keys")
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("IYLAV – Keys", -1)
  reaper.TrackList_AdjustWindows(false)
  if fx < 0 then
    reaper.MB("Could not load IYLAV – Keys (Effects/Flow_Keys.jsfx).\n"
      .. "Restart REAPER once so the Console can install it.", D.TITLE, 0)
  else
    if inst <= 1 then D.download(true, 20) end                                      -- organ / clav: no samples
    reaper.TrackFX_Show(tr, fx, 3)
  end
  return tr
end

-- ------------------------------------------------------------------ the plug-in's switches (called ~ once a second)

-- ------------------------------------------------------------------ Media Explorer preview through the sampler
-- The Media Explorer plays MIDI files through the selected track. While it has the keyboard focus, the sampler
-- track is selected (the one whose drum folder holds the selected track, else the first one); when the focus goes
-- back, the previous selection returns. Tempo: the Media Explorer's own tempo-match button (project / original).
local pv = { saved = nil, me_cmd = nil }
-- bass grooves: opened with GROOVES in IYLAV – Bass, or a bass track is selected -> the preview plays through the bass
local function find_bass()
  local sel = reaper.GetSelectedTrack(0, 0)
  if sel and reaper.TrackFX_AddByName(sel, D.BASS_FX, false, 0) >= 0 then return sel end
  if not D.pv_bass then return nil end
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.TrackFX_AddByName(tr, D.BASS_FX, false, 0) >= 0 then return tr end
  end
end
local function find_sampler()
  local sel = reaper.GetSelectedTrack(0, 0)
  local first
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.TrackFX_AddByName(tr, D.FX, false, 0) >= 0 then
      first = first or tr
      if sel == tr then return tr end
      if sel then for _, m in ipairs(mic_tracks(tr)) do if m[1] == sel then return tr end end end
      if sel and reaper.GetParentTrack(tr) and reaper.GetParentTrack(tr) == sel then return tr end
    end
  end
  return first
end
function D.preview()
  if not (reaper.JS_Window_Find and reaper.JS_Window_GetFocus and reaper.JS_Window_IsChild) then
    if not pv.nojs then pv.nojs = true; dlog("preview: js_ReaScriptAPI functions missing") end
    return
  end
  local me = reaper.JS_Window_Find("Media Explorer", true)
  local focus = reaper.JS_Window_GetFocus()
  local active = me and focus and (focus == me or reaper.JS_Window_IsChild(me, focus)) or false
  if active ~= pv.was then pv.was = active; dlog("preview: Media Explorer " .. (me and "found" or "not found") .. ", focus " .. (active and "in it" or "elsewhere")) end
  if active then
    if not pv.saved then
      local st = find_bass() or find_sampler(); if not st then return end
      local saved = {}
      for i = 0, reaper.CountSelectedTracks(0) - 1 do saved[#saved + 1] = reaper.GetSelectedTrack(0, i) end
      pv.saved = saved; pv.track = st; pv.cmd = nil
      if not (#saved == 1 and saved[1] == st) then reaper.SetOnlyTrackSelected(st) end
      dlog("preview: sampler track '" .. select(2, reaper.GetTrackName(st)) .. "' selected for the preview")
    end
  elseif pv.saved then
    -- give the selection back, unless it was changed meanwhile (e.g. a file was dragged to another track)
    local only = reaper.CountSelectedTracks(0) == 1 and reaper.GetSelectedTrack(0, 0) == pv.track
    if only and not (#pv.saved == 1 and pv.saved[1] == pv.track) then
      for i = reaper.CountSelectedTracks(0) - 1, 0, -1 do reaper.SetTrackSelected(reaper.GetSelectedTrack(0, i), false) end
      for _, t in ipairs(pv.saved) do if reaper.ValidatePtr(t, "MediaTrack*") then reaper.SetTrackSelected(t, true) end end
    end
    pv.saved = nil
  end
end

-- ------------------------------------------------------------------ a groove dragged onto the sampler: whose tempo?
-- A new MIDI item on a sampler track with a known tempo (the MIDI file's tempo, or the number a file name like
-- "116 Classic 06b" starts with) that differs from the project: ask whether the project takes the groove's tempo.
local known, known_proj, kept = {}, nil, {}   -- kept: grooves answered with No (copies are not asked again)
local function midi_file_bpm(fn)
  local f = fn ~= "" and io.open(fn, "rb"); if not f then return nil end
  local d = f:read(65536) or ""; f:close()
  local i = d:find("\255\81\3", 1, true)
  if not i then return nil end
  local a, b, c = d:byte(i + 3, i + 5)
  if not c then return nil end
  local us = a * 65536 + b * 256 + c
  return us > 0 and 60000000 / us or nil
end
local function item_bpm(take)
  local src = reaper.GetMediaItemTake_Source(take)
  local fn = src and reaper.GetMediaSourceFileName(src, "") or ""
  local bpm = midi_file_bpm(fn)
  if not bpm then
    local nm = reaper.GetTakeName(take) or ""
    local n = tonumber(nm:match("^(%d%d%d?)[%s_%-]"))
    if n and n >= 40 and n <= 250 then bpm = n end
  end
  return bpm
end
local function check_new_items(tr)
  for j = 0, reaper.CountTrackMediaItems(tr) - 1 do
    local it = reaper.GetTrackMediaItem(tr, j)
    local g = reaper.BR_GetMediaItemGUID and reaper.BR_GetMediaItemGUID(it) or select(2, reaper.GetSetMediaItemInfo_String(it, "GUID", "", false))
    if not known[g] then
      known[g] = true
      local take = reaper.GetActiveTake(it)
      if known_proj and take and reaper.TakeIsMIDI(take) then
        local bpm = item_bpm(take)
        local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
        local cur = reaper.TimeMap2_GetDividedBpmAtTime(0, pos)
        local tn = reaper.GetTakeName(take) or ""
        if bpm and math.abs(bpm - cur) > 0.05 and not kept[tn] then
          local r = reaper.MB(string.format("The groove '%s' was made at %.4g BPM, the project runs at %.4g BPM.\n\n"
            .. "Yes: the project goes on at the groove's tempo (%.4g BPM).\nNo: the groove plays at the project tempo (%.4g BPM).",
            reaper.GetTakeName(take) or "", bpm, cur, bpm, cur), D.TITLE .. " – tempo", 4)
          if r == 6 then
            reaper.Undo_BeginBlock()
            local src = reaper.GetMediaItemTake_Source(take)
            local len, isqn = reaper.GetMediaSourceLength(src)
            local qn0 = reaper.TimeMap2_timeToQN(0, pos)
            local n = reaper.CountTempoTimeSigMarkers(0)
            if n == 0 then reaper.SetCurrentBPM(0, bpm, true)
            else
              local k = math.max(0, reaper.FindTempoTimeSigMarker(0, pos))
              local _, tpos, _, _, _, num, den, lin = reaper.GetTempoTimeSigMarker(0, k)
              reaper.SetTempoTimeSigMarker(0, k, tpos, -1, -1, bpm, num, den, lin)
            end
            reaper.UpdateTimeline()
            -- the item keeps its musical length (bars), not its old length in seconds
            local npos = reaper.TimeMap2_QNToTime(0, qn0)
            reaper.SetMediaItemInfo_Value(it, "D_POSITION", npos)
            if isqn then reaper.SetMediaItemInfo_Value(it, "D_LENGTH", reaper.TimeMap2_QNToTime(0, qn0 + len) - npos) end
            reaper.UpdateArrange()
            reaper.Undo_EndBlock(string.format("IYLAV – Drum Sampler: project tempo %.4g BPM (groove)", bpm), -1)
          else kept[tn] = true end
          dlog(string.format("groove '%s' %.4g BPM on a %.4g BPM project: %s", reaper.GetTakeName(take) or "", bpm, cur, r == 6 and "project follows" or "groove follows"))
        end
      end
    end
  end
end

local seen = {}
-- mic tracks whose sampler is gone (e.g. the self-test's temporary track) – empty ones are removed, and then
-- their empty drum folder too
local function cleanup_orphans()
  for i = reaper.CountTracks(0) - 1, 0, -1 do
    local t = reaper.GetTrack(0, i)
    local _, nm = reaper.GetTrackName(t)
    local orphan_mic = ext(t, "FlowDrumMic") ~= "" and reaper.GetTrackNumSends(t, -1) == 0
    local selftest_mic = nm:find("IYLAV self-test (temporary) – ", 1, true) == 1
    if (orphan_mic or selftest_mic) and reaper.CountTrackMediaItems(t) == 0 then
      reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
      reaper.DeleteTrack(t); dlog("removed the orphan mic track '" .. nm .. "'")
    end
  end
  for i = reaper.CountTracks(0) - 1, 0, -1 do
    local t = reaper.GetTrack(0, i)
    local _, nm = reaper.GetTrackName(t)
    if (ext(t, "FlowDrumFolder") == "1" or nm == "IYLAV self-test (temporary)") and reaper.CountTrackMediaItems(t) == 0 then
      local nx = reaper.GetTrack(0, i + 1)
      if not (nx and reaper.GetParentTrack(nx) == t) and reaper.TrackFX_AddByName(t, D.FX, false, 0) < 0 then
        reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
        reaper.DeleteTrack(t); dlog("removed the empty drum folder '" .. nm .. "'")
      end
    end
  end
end

local last_clean = 0
local foreign_tried = {}
function D.sync()
  local proj = reaper.EnumProjects(-1)
  if reaper.time_precise() - last_clean > 5 then last_clean = reaper.time_precise(); cleanup_orphans() end
  local first_scan = known_proj ~= proj
  if first_scan then known = {}; known_proj = nil end
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    -- a mic track whose Channel Strip is still waiting for its raw / starting settings
    -- (set, then checked once more a second later: the strip may still be initialising when it first appears)
    local raw = ext(tr, "FlowDrumRaw")
    if raw ~= "" then
      local o = tonumber(ext(tr, "FlowDrumMic"))
      local pre = raw:sub(1, 3) == "pre"
      local vals = (pre and o and PRESET[o]) or RAW
      local _, nm = reaper.GetTrackName(tr)
      if raw == "pre" or raw == "1" then
        local ok, n = set_strip(tr, vals)
        if ok then
          ext(tr, "FlowDrumRaw", pre and "pre2" or "raw2")
          -- the Console's preset display on the strip shows where the setting came from ("DS" = Drum Sampler)
          local lbl = o and OUT_BY[o] and OUT_BY[o][1] or "Sampler"
          ext(tr, "ConsolePreset", "DS: " .. ((pre and o and PRESET[o]) and lbl or "Raw"))
          dlog(nm .. ": strip " .. (pre and "starting preset" or "raw") .. " set (" .. n .. " values)")
        end
      else
        local bad = strip_diff(tr, vals)
        if bad > 0 then set_strip(tr, vals); dlog(nm .. ": " .. bad .. " strip values had been changed back – set again") end
        ext(tr, "FlowDrumRaw", "")
      end
    end
    -- the drum bus: its Bus Channel preset (starting preset = Drum Folder – Glue, raw = Default: bus comp off)
    local fb = ext(tr, "FlowDrumBus")
    if fb ~= "" then
      local gc = -1
      for j = 0, reaper.TrackFX_GetCount(tr) - 1 do
        local _, id = reaper.TrackFX_GetNamedConfigParm(tr, j, "fx_ident")
        if (id or ""):lower():find("group_bus.jsfx", 1, true) then gc = j; break end
      end
      if gc >= 0 then
        D.PR = D.PR or dofile(dir .. "preset_lib.lua")
        local p = D.PR.find("folder", fb == "pre" and "Drum Folder – Glue" or "Default")
        if p then D.PR.apply(tr, gc, "folder", p); dlog("drum bus: Bus Channel preset " .. p[1]) end
        ext(tr, "FlowDrumBus", "")
      end
    end
    local fx = reaper.TrackFX_AddByName(tr, D.FX, false, 0)
    local _, tname = reaper.GetTrackName(tr)
    if fx >= 0 and tname:find("self-test", 1, true) then fx = -1 end   -- the self-test's temporary track: leave it alone
    if fx < 0 and not tname:find("self-test", 1, true) and reaper.TrackFX_AddByName(tr, D.BASS_FX, false, 0) >= 0 then
      check_new_items(tr)                                    -- a bass groove: whose tempo? (as on the sampler)
    end
    if fx >= 0 then
      local function cur(name)
        local p = param(tr, fx, name)
        return p and (reaper.TrackFX_GetParam(tr, fx, p) > 0.5 and "1" or "0")
      end
      check_new_items(tr)
      -- Output: Single <-> Multi
      local mode = cur("Output")
      -- a sampler that already feeds mic tracks (multi routing, no main send) but whose Output says Single and whose
      -- state is unknown (older project, copied track…): the plug-in follows the routing and switches to Multi
      if mode == "0" and ext(tr, "FlowDrumMode") == "" and reaper.GetMediaTrackInfo_Value(tr, "B_MAINSEND") < 0.5
         and #mic_tracks(tr) > 0 then
        ext(tr, "FlowDrumWant", "1"); ext(tr, "FlowDrumMode", "1")
        dlog("mic tracks found: Output follows the routing -> multi")
      end
      local want = ext(tr, "FlowDrumWant")
      if want ~= "" and mode then
        if mode ~= want then
          local p = param(tr, fx, "Output")
          reaper.TrackFX_SetParamNormalized(tr, fx, p, want == "1" and 1 or 0)
          dlog("Output set again to " .. (want == "1" and "multi" or "single") .. " (the plug-in had not taken it)")
          mode = want
        else
          ext(tr, "FlowDrumWant", "")
        end
      end
      local g = reaper.GetTrackGUID(tr)
      if not seen[g] then
        seen[g] = true
        local _, nm = reaper.GetTrackName(tr)
        dlog("sampler on '" .. nm .. "': output " .. tostring(mode) .. " (was " .. ext(tr, "FlowDrumMode") .. "), mic tracks " .. #mic_tracks(tr))
        dump(tr, fx, "found")
      end
      if mode and mode ~= ext(tr, "FlowDrumMode") then
        reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
        if mode == "1" then D.make_multi(tr, fx) else D.make_single(tr, fx) end
        ext(tr, "FlowDrumMode", mode)
        local pre = cur("Mic tracks (multi)") == "1"
        ext(tr, "FlowDrumPre", pre and "1" or "0")
        if mode == "1" then for _, m in ipairs(mic_tracks(tr)) do ext(m[1], "FlowDrumRaw", pre and "pre" or "1") end end
        local par = mode == "1" and reaper.GetParentTrack(tr)
        if par and ext(par, "FlowDrumFolder") == "1" then ext(par, "FlowDrumBus", pre and "pre" or "raw") end
        dlog("Output -> " .. (mode == "1" and "multi" or "single") .. ", mic tracks: " .. #mic_tracks(tr) .. ", " .. (pre and "starting presets" or "raw"))
        dump(tr, fx, "after switch")
        reaper.PreventUIRefresh(-1); reaper.TrackList_AdjustWindows(false)
        reaper.Undo_EndBlock("IYLAV – Drum Sampler: " .. (mode == "1" and "multi" or "single"), -1)
      end
      -- REAPER may build its own routing for the extra outputs a moment later (when it asks after the plug-in was
      -- added): those empty tracks are removed again, the Drum Sampler's own mic tracks carry the sound
      local nsend = reaper.GetTrackNumSends(tr, 0)
      local gk = reaper.GetTrackGUID(tr)
      if mode == "1" and nsend > #mic_tracks(tr) and foreign_tried[gk] ~= nsend then
        foreign_tried[gk] = nsend
        reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
        remove_foreign(tr)
        reaper.PreventUIRefresh(-1); reaper.TrackList_AdjustWindows(false)
        reaper.Undo_EndBlock("IYLAV – Drum Sampler: REAPER's extra output tracks removed", -1)
      end
      local mics = mic_tracks(tr)
      -- mics the selected kit does not have are hidden – in the track view, the REAPER mixer and the Console – and shown
      -- again with the DRS Kit (all 13 mics); the DRS Kit is the only kit, so all show
      -- SMDrums (kit 1): no second kick mic, no hi-hat or ride close mic (the cymbals are on the overheads)
      local kp = param(tr, fx, "Kit")
      local big = kp and reaper.TrackFX_GetParam(tr, fx, kp) > 0.5
      for _, m in ipairs(mics) do
        if m[2] == 5 or m[2] == 11 or m[2] == 12 then
          local hide = big and "1" or ""
          if ext(m[1], "ConsoleHide") ~= hide then
            ext(m[1], "ConsoleHide", hide)
            reaper.SetMediaTrackInfo_Value(m[1], "B_SHOWINTCP", big and 0 or 1)
            reaper.SetMediaTrackInfo_Value(m[1], "B_SHOWINMIXER", big and 0 or 1)
            reaper.TrackList_AdjustWindows(false)
            dlog(OUT_BY[m[2]][1] .. (big and " hidden (not in this kit)" or " shown again"))
          end
        end
      end
      -- in Multi the sampler (MIDI) track stays the first track inside its drum folder
      local par = reaper.GetParentTrack(tr)
      if mode == "1" and par and #mics > 0 then
        local pi_ = math.floor(reaper.GetMediaTrackInfo_Value(par, "IP_TRACKNUMBER")) - 1
        local dd = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH")
        if reaper.GetTrack(0, pi_ + 1) ~= tr and dd <= 0 then
          local sel = {}
          for k = 0, reaper.CountSelectedTracks(0) - 1 do sel[#sel + 1] = reaper.GetSelectedTrack(0, k) end
          reaper.Undo_BeginBlock()
          reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
          if dd < 0 then   -- it closed the folder: the track before it closes it now
            local ti = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) - 1
            local prev = reaper.GetTrack(0, ti - 1)
            if prev and prev ~= par then reaper.SetMediaTrackInfo_Value(prev, "I_FOLDERDEPTH", reaper.GetMediaTrackInfo_Value(prev, "I_FOLDERDEPTH") + dd) end
          end
          reaper.SetOnlyTrackSelected(tr)
          reaper.ReorderSelectedTracks(pi_ + 1, 0)
          reaper.SetTrackSelected(tr, false)
          for _, t in ipairs(sel) do if reaper.ValidatePtr(t, "MediaTrack*") then reaper.SetTrackSelected(t, true) end end
          reaper.Undo_EndBlock("IYLAV – Drum Sampler: sampler track to the top of the folder", -1)
          dlog("sampler track moved to the top of its folder")
        end
      end
      -- Perspective: mirror the mono mic tracks' pans (own pan moves kept, only flipped)
      local ps = cur("Perspective (panning)")
      local last = ext(tr, "FlowDrumPersp")
      if ps and last == "" then
        -- kits made before the pans existed: pan them once if every mic track is still in the centre
        local centre = true
        for _, m in ipairs(mics) do if math.abs(reaper.GetMediaTrackInfo_Value(m[1], "D_PAN")) > 0.001 then centre = false end end
        if centre then
          for _, m in ipairs(mics) do reaper.SetMediaTrackInfo_Value(m[1], "D_PAN", OUT_BY[m[2]][4] * (ps == "1" and -1 or 1)) end
        end
        ext(tr, "FlowDrumPersp", ps)
      elseif ps and ps ~= last then
        reaper.Undo_BeginBlock()
        for _, m in ipairs(mics) do
          if not OUT_BY[m[2]][3] then reaper.SetMediaTrackInfo_Value(m[1], "D_PAN", -reaper.GetMediaTrackInfo_Value(m[1], "D_PAN")) end
        end
        ext(tr, "FlowDrumPersp", ps)
        reaper.Undo_EndBlock("IYLAV – Drum Sampler: " .. (ps == "1" and "listener" or "drummer") .. " view", -1)
      end
      -- Mic tracks: Raw <-> Starting presets
      local pr = cur("Mic tracks (multi)")
      local lastpr = ext(tr, "FlowDrumPre"); if lastpr == "" then lastpr = "0" end
      if pr and pr ~= lastpr then
        reaper.Undo_BeginBlock()
        for _, m in ipairs(mics) do ext(m[1], "FlowDrumRaw", pr == "1" and "pre" or "1") end   -- set by the pass above
        local par = reaper.GetParentTrack(tr)
        if par and ext(par, "FlowDrumFolder") == "1" then ext(par, "FlowDrumBus", pr == "1" and "pre" or "raw") end
        ext(tr, "FlowDrumPre", pr)
        dlog("Mic tracks -> " .. (pr == "1" and "starting presets" or "raw") .. " (" .. #mics .. " mic tracks)")
        reaper.Undo_EndBlock("IYLAV – Drum Sampler: mic tracks " .. (pr == "1" and "starting presets" or "raw"), -1)
      end
    end
  end
known_proj = proj   -- items found from now on are new
end

-- ------------------------------------------------------------------ the action's menu
function D.menu()
  local function kit_item(k)
    local K = D.KITS[k]
    if D.kit_ok(k) then return "#" .. K.name .. " – installed" end
    if D.downloading(k) then return "#" .. K.name .. " – downloading…" end
    return "Download " .. K.name .. " (" .. K.dl .. ")"
  end
  gfx.init("", 0, 0); gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu("#IYLAV – DRUM SAMPLER   (natural kits, GM map)||Single – one stereo track|"
    .. "Multi – one track per mic (kick, snare, toms, hi-hat, ride, overheads, room)||" .. kit_item(0) .. "|" .. kit_item(1))
  gfx.quit()
  if r == 2 then D.add(false) elseif r == 3 then D.add(true)
  elseif r == 4 then D.download(true, 0) elseif r == 5 then D.download(true, 1) end
end

return D
