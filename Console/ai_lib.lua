-- ai_lib.lua  –  IYLAV AI tools: Audio → MIDI (Basic Pitch) and 6-stem separation (HTDemucs 6s).
-- Everything runs offline on this Mac with the bundled helper (ai/bin/flow_ai, built with the Xcode Command Line Tools).
local A = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local TMP = os.getenv("TMPDIR") or "/tmp/"
if not TMP:match("/$") then TMP = TMP .. "/" end
A.BIN = dir .. "ai/bin/flow_ai"
A.TITLE = "IYLAV – AI tools"

local function exists(p) local f = io.open(p, "r"); if f then f:close() return true end return false end
local function readf(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end

-- a segédprogram lefordítása, ha még nincs (egyszer, ~10–30 s)
function A.ensure()
  local out = reaper.ExecProcess('/bin/sh "' .. dir .. 'ai/build_ai.sh"', 180000) or ""
  local r = out:match("([%w%-]+)%s*$") or ""
  if exists(A.BIN) and (r == "built" or r == "up-to-date") then return true end
  if r == "no-compiler" then
    reaper.MB("The AI tools are built on your Mac once, with Apple's free Command Line Tools.\n\n"
      .. "Install them: open Terminal and run   xcode-select --install   then try again.", A.TITLE, 0)
  else
    reaper.MB("The AI helper could not be built.\nDetails: ~/Reaper/Console/ai_build_error.txt", A.TITLE, 0)
  end
  return false
end

-- The stem separation model is not part of IYLAV and is not distributed by IYLAV: on first use the user reads the licence note
-- and downloads the author's original file from the author's page (updater.sh models, no key); stem_model_lib.lua turns it
-- into the form the helper reads, on this Mac. then_fn() runs when the model is there and the note was accepted.
A.STEM_MODEL = dir .. "ai/models/HTDemucs6s.mlpackage/Manifest.json"
-- written after the model was built from the author's file; a model from before 1.101.439 (converted and distributed by us)
-- does not count and is replaced
A.STEM_SOURCE = dir .. "ai/models/HTDemucs6s_source.txt"
A.STEM_PAGE = "https://huggingface.co/adefossez/HTDemucs-6s"
A.STEM_LICENCE = "https://github.com/adefossez/demucs#license"
local okl, LGT = pcall(dofile, dir .. "lang_lib.lua")
local function TR(s) return okl and LGT and LGT.t(s) or s end          -- Hungarian (msg_hu.lua)
local function hungarian() local ok, LG = pcall(dofile, dir .. "lang_lib.lua"); return ok and LG and LG.lang and LG.lang() == "hu" end
function A.has_stem_model() return exists(A.STEM_MODEL) and exists(A.STEM_SOURCE) end
function A.stem_ready() return A.has_stem_model() and reaper.GetExtState("Console", "stem_licence") ~= "" end
-- the licence note; returns true when the user takes the model on his own responsibility (remembered)
function A.stem_note()
  if reaper.GetExtState("Console", "stem_licence") ~= "" then return true end
  local hu = hungarian()
  while true do
    local t = hu and ("A sávszétválasztás egy külső AI-modellt használ: HTDemucs 6s (Alexandre Défossez, Meta AI). Ez nem az IYLAV része, és nem az IYLAV terjeszti.\n\n"
        .. "LICENC: a modellhez nem tartozik egyértelmű licenc. A szerzője szerint a 6 sávos változatra valószínűleg a CC BY-NC vonatkozik, vagyis nem kereskedelmi használat, és engedélyt ő sem tud adni.\n\n"
        .. "A saját felelősségedre töltöd le és használod. Hogy neked mire szabad, azt neked kell eldöntened, különösen, ha pénzt keresel a zenével.\n\n"
        .. "A letöltés a szerző oldaláról indul (huggingface.co, 55 MB), egyszer; utána internet nélkül működik.\n\nIgen = elolvastam, saját felelősségre letöltöm\n"
        .. "Nem = megnézem a szerző oldalát\nMégse = most nem")
      or ("Stem separation uses an external AI model: HTDemucs 6s (Alexandre Défossez, Meta AI). It is not part of IYLAV, and IYLAV does not distribute it.\n\n"
        .. "LICENCE: the model has no clear licence. Its author writes that CC BY-NC, i.e. non-commercial use, likely applies to the 6-stem version, and that he cannot grant a licence.\n\n"
        .. "You download and use it on your own responsibility. What you may use it for is yours to decide, above all if you earn money with your music.\n\n"
        .. "The download comes from the author's page (huggingface.co, 55 MB), once; afterwards it works without the internet.\n\nYes = I have read this and download it on my own responsibility\n"
        .. "No = show me the author's page\nCancel = not now")
    local r = reaper.MB(t, A.TITLE, 3)
    if r == 6 then reaper.SetExtState("Console", "stem_licence", os.date("%Y-%m-%d"), true); return true end
    if r ~= 7 then return false end
    reaper.ExecProcess('/usr/bin/open "' .. A.STEM_LICENCE .. '"', 5000)
    reaper.ExecProcess('/usr/bin/open "' .. A.STEM_PAGE .. '"', 5000)
  end
end
-- the downloaded file -> ai/models/HTDemucs6s.mlpackage
local function build_model()
  local md = dir .. "ai/models/"
  local ok, B = pcall(dofile, dir .. "stem_model_lib.lua"); if not ok then return false, tostring(B) end
  local r, err = B.build(md .. "htdemucs_6s.safetensors", md)
  os.remove(md .. "htdemucs_6s.safetensors")
  if not r then return false, err end
  local old = md .. "HTDemucs6s.mlpackage.old"
  reaper.ExecProcess('/bin/rm -rf "' .. old .. '"', 10000)
  os.rename(md .. "HTDemucs6s.mlpackage", old)
  if not os.rename(md .. "HTDemucs6s.mlpackage.new", md .. "HTDemucs6s.mlpackage") then
    os.rename(old, md .. "HTDemucs6s.mlpackage"); return false, "move"
  end
  local f = io.open(A.STEM_SOURCE, "w"); if not f then return false, "write" end
  f:write("author's file, built ", os.date("%Y-%m-%d %H:%M:%S"), "\n"); f:close()
  reaper.ExecProcess('/bin/rm -rf "' .. old .. '"', 10000)
  return A.has_stem_model()
end
A.build_stem_model = build_model
function A.ensure_stem_model(then_fn, on_no)
  if A.stem_ready() then then_fn() return end
  if not A.stem_note() then if on_no then on_no() end return end
  if A.has_stem_model() then then_fn() return end
  local function finish(r)
    local ok, e = r:match("ok=1") ~= nil, r:match("error=([^\n]+)") or "unknown"
    if ok then ok, e = build_model() end
    if ok then then_fn() return end
    e = tostring(e)
    local hu, t = hungarian(), nil
    if e == "download" then
      t = hu and "A modellt nem sikerült letölteni. Ellenőrizd az internetkapcsolatot, és próbáld újra."
        or "The model could not be downloaded. Check the internet connection and try again."
    elseif e == "checksum" then
      t = hu and "A letöltött fájl nem az, amit az IYLAV ismer: megsérült, vagy a szerző kicserélte. Az IYLAV nem használja. Próbáld újra; ha másodszor is ezt írja, jelezd az IYLAV készítőjének."
        or "The downloaded file is not the one IYLAV knows: it was damaged on the way, or the author has replaced it. IYLAV does not use it. Try again; if you see this a second time, report it to the maker of IYLAV."
    else
      t = (hu and "A modell letöltődött, de nem sikerült előkészíteni: " or "The model was downloaded, but could not be prepared: ") .. e
    end
    reaper.MB(t, A.TITLE, 0)
    if on_no then on_no() end
  end
  local out = TMP .. "flow_models_" .. tostring(math.floor(reaper.time_precise() * 1000)) .. ".txt"
  reaper.ExecProcess('/bin/sh "' .. dir .. 'updater.sh" models "' .. out .. '"', -1)
  gfx.init(A.TITLE, 420, 90)
  local t0 = reaper.time_precise()
  local function loop()
    local c = gfx.getchar()
    local f = io.open(out .. ".part", "rb"); local sz = 0
    if f then sz = f:seek("end") or 0; f:close() end
    gfx.set(0.165, 0.160, 0.152); gfx.rect(0, 0, gfx.w, gfx.h)
    gfx.setfont(1, "Arial", 15, string.byte("b")); gfx.set(0.925, 0.894, 0.816); gfx.x, gfx.y = 14, 12
    gfx.drawstr(TR("Downloading the stem separation model"))
    gfx.setfont(1, "Arial", 13); gfx.set(0.85, 0.85, 0.83); gfx.x, gfx.y = 14, 64
    gfx.drawstr(string.format("%.1f MB   ·   %d s", sz / 1048576, math.floor(reaper.time_precise() - t0)))
    local p = math.min(1, sz / 54884136)
    gfx.set(0.25, 0.25, 0.27); gfx.rect(14, 40, gfx.w - 28, 12)
    gfx.set(0.925, 0.894, 0.816); gfx.rect(14, 40, math.floor((gfx.w - 28) * p), 12)
    gfx.update()
    local r = readf(out)
    if r then
      gfx.quit(); os.remove(out); finish(r)
      return
    end
    if c < 0 and reaper.time_precise() - t0 > 0.5 then gfx.quit()   -- ablak bezárva: a letöltés fut tovább
      local function wait()
        local r2 = readf(out)
        if r2 then os.remove(out); finish(r2) return end
        reaper.defer(wait)
      end
      reaper.defer(wait); return
    end
    reaper.defer(loop)
  end
  loop()
end

-- kijelölt audio itemek: { item, take, track, src, offs, len, pos, name }
function A.selected_audio()
  local t = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
    local it = reaper.GetSelectedMediaItem(0, i)
    local tk = reaper.GetActiveTake(it)
    if tk and not reaper.TakeIsMIDI(tk) then
      local src = reaper.GetMediaItemTake_Source(tk)
      local par = reaper.GetMediaSourceParent and reaper.GetMediaSourceParent(src)
      while par do src = par; par = reaper.GetMediaSourceParent(src) end
      local fn = reaper.GetMediaSourceFileName(src, "")
      if fn and fn ~= "" then
        local _, nm = reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", "", false)
        t[#t + 1] = { item = it, take = tk, track = reaper.GetMediaItem_Track(it), src = fn,
          offs = reaper.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS"), rate = reaper.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE"),
          len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH"), pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION"), name = nm }
      end
    end
  end
  return t
end

-- háttérfeladat + kis folyamatjelző ablak; done(ok, output_text) a végén
function A.run(label, args, done)
  local id = tostring(math.floor(reaper.time_precise() * 1000))
  local log = TMP .. "flow_ai_" .. id .. ".log"
  local fin = TMP .. "flow_ai_" .. id .. ".done"
  -- a parancs egy ideiglenes shell-scriptbe kerül (az ExecProcess csak egyszerű idézést ért)
  local sh = TMP .. "flow_ai_" .. id .. ".sh"
  local f = io.open(sh, "w")
  f:write(A.sq(A.BIN) .. " " .. args .. " > " .. A.sq(log) .. " 2>&1\necho $? > " .. A.sq(fin) .. "\nrm -f " .. A.sq(sh) .. "\n")
  f:close()
  reaper.ExecProcess('/bin/sh "' .. sh .. '"', -1)
  gfx.init(A.TITLE, 420, 90)
  local t0 = reaper.time_precise()
  local function loop()
    local c = gfx.getchar()
    local s = readf(log) or ""
    local p = 0
    for v in s:gmatch("P (%d+)") do p = tonumber(v) end
    gfx.set(0.165, 0.160, 0.152); gfx.rect(0, 0, gfx.w, gfx.h)
    gfx.setfont(1, "Arial", 15, string.byte("b")); gfx.set(0.925, 0.894, 0.816); gfx.x, gfx.y = 14, 12; gfx.drawstr(TR(label))
    gfx.setfont(1, "Arial", 13); gfx.set(0.85, 0.85, 0.83); gfx.x, gfx.y = 14, 64
    gfx.drawstr(TR(string.format("%d %%   ·   %d s   (it keeps running if you close this window)", p, math.floor(reaper.time_precise() - t0))))
    gfx.set(0.25, 0.25, 0.27); gfx.rect(14, 40, gfx.w - 28, 12)
    gfx.set(0.925, 0.894, 0.816); gfx.rect(14, 40, math.floor((gfx.w - 28) * p / 100), 12)
    gfx.update()
    local f = readf(fin)
    if f then
      gfx.quit()
      os.remove(fin)
      local out = readf(log) or ""; os.remove(log)
      local err = out:match("E ([^\n]+)")
      done(f:match("^0") ~= nil and not err, out, err)
      return
    end
    if c < 0 then gfx.quit()   -- ablak bezárva: a feladat fut tovább, a végén ugyanígy befejezzük
      local function wait()
        local f2 = readf(fin)
        if f2 then os.remove(fin); local out = readf(log) or ""; os.remove(log); local err = out:match("E ([^\n]+)"); done(f2:match("^0") ~= nil and not err, out, err) return end
        reaper.defer(wait)
      end
      reaper.defer(wait); return
    end
    reaper.defer(loop)
  end
  loop()
end

function A.sq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
local q = A.sq
local function num(v) return string.format("%.6f", v) end

-- új sáv közvetlenül egy sáv alá
local function track_below(tr, name)
  local idx = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER"))
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, true)
  local nt = reaper.GetTrack(0, idx)
  reaper.GetSetMediaTrackInfo_String(nt, "P_NAME", name, true)
  return nt
end

-- ---------------------------------------------------------------- AUDIO → MIDI
A.MIDI_MODES = {
  { "Polyphonic (chords, keys, guitar)", 0.5, 0.3, 127.7, 0, 0 },
  { "Melody / lead / vocal line", 0.6, 0.35, 100, 80, 0 },
  { "Bass line", 0.5, 0.3, 127.7, 30, 400 },
  { "Pads / sustained chords", 0.4, 0.25, 180, 0, 0 },
}
function A.audio_to_midi(mode)
  local items = A.selected_audio()
  if #items == 0 then reaper.MB("Select one or more audio items first.", A.TITLE, 0) return end
  local m = A.MIDI_MODES[mode or 1]
  if not A.ensure() then return end
  local k = 0
  local function nextitem()
    k = k + 1
    local it = items[k]
    if not it then return end
    local out = TMP .. "flow_ai_notes_" .. k .. ".txt"
    os.remove(out)
    local args = "midi " .. q(it.src) .. " " .. q(out) .. " " .. num(it.offs) .. " " .. num(it.len * it.rate) .. " "
      .. m[2] .. " " .. m[3] .. " " .. m[4] .. " " .. m[5] .. " " .. m[6]
    A.run("Audio → MIDI: " .. (it.name ~= "" and it.name or "item " .. k) .. "  (" .. k .. "/" .. #items .. ")", args, function(ok, _, err)
      if not ok then reaper.MB("Audio → MIDI failed: " .. (err or "unknown error"), A.TITLE, 0) return end
      A.insert_notes(it, out, m[1])
      os.remove(out)
      nextitem()
    end)
  end
  nextitem()
end

function A.insert_notes(it, path, modename)
  local s = readf(path) or ""
  reaper.Undo_BeginBlock()
  local _, tn = reaper.GetSetMediaTrackInfo_String(it.track, "P_NAME", "", false)
  local tr = track_below(it.track, (tn ~= "" and tn or "Audio") .. " – MIDI")
  local mi = reaper.CreateNewMIDIItemInProj(tr, it.pos, it.pos + it.len, false)
  local tk = reaper.GetActiveTake(mi)
  reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", (it.name ~= "" and it.name or "Audio") .. " (MIDI)", true)
  local rate = it.rate > 0 and it.rate or 1
  local n = 0
  local last_end = {}
  for line in s:gmatch("[^\n]+") do
    local a, b, p, v = line:match("^N ([%d%.%-]+) ([%d%.%-]+) (%d+) (%d+)")
    if a then
      local t0, t1 = it.pos + tonumber(a) / rate, it.pos + tonumber(b) / rate
      if t0 < it.pos + it.len then
        local s0 = reaper.MIDI_GetPPQPosFromProjTime(tk, t0)
        local s1 = reaper.MIDI_GetPPQPosFromProjTime(tk, math.min(t1, it.pos + it.len))
        if s1 > s0 then
          reaper.MIDI_InsertNote(tk, false, false, s0, s1, 0, tonumber(p), tonumber(v), true); n = n + 1
          last_end.t = s1
        end
      end
    else
      local bt, bv = line:match("^B ([%d%.%-]+) (%-?%d+)")
      if bt then
        local ppq = reaper.MIDI_GetPPQPosFromProjTime(tk, it.pos + tonumber(bt) / rate)
        local val = math.max(0, math.min(16383, tonumber(bv) + 8192))
        reaper.MIDI_InsertCC(tk, false, false, ppq, 0xE0, 0, val & 127, val >> 7, true)
        last_end.bend = true
      end
    end
  end
  reaper.MIDI_Sort(tk)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock("IYLAV: Audio → MIDI (" .. modename .. ")", -1)
  if n == 0 then reaper.MB("No notes were found in this item.", A.TITLE, 0) end
end

-- ---------------------------------------------------------------- STEMS (6 sáv)
A.STEMS = { { "drums", "Drums" }, { "bass", "Bass" }, { "other", "Other" }, { "vocals", "Vocals" }, { "guitar", "Guitar" }, { "piano", "Piano" } }
function A.stems()
  local items = A.selected_audio()
  if #items == 0 then reaper.MB("Select one or more audio items first.", A.TITLE, 0) return end
  if not A.stem_ready() then return A.ensure_stem_model(A.stems) end
  if not A.ensure() then return end
  local _, projdir = reaper.EnumProjects(-1)
  local base = reaper.GetProjectPath("") .. "/Stems"
  reaper.RecursiveCreateDirectory(base, 0)
  local k = 0
  local function nextitem()
    k = k + 1
    local it = items[k]
    if not it then return end
    local name = (it.name ~= "" and it.name or "Item"):gsub("[^%w%-_ ]", "_")
    local out = base .. "/" .. name .. "_" .. os.date("%H%M%S")
    reaper.RecursiveCreateDirectory(out, 0)
    local args = "stems " .. q(it.src) .. " " .. q(out) .. " " .. num(it.offs) .. " " .. num(it.len * it.rate)
    A.run("Stems (6): " .. name .. "  (" .. k .. "/" .. #items .. ")", args, function(ok, _, err)
      if not ok then reaper.MB("Stem separation failed: " .. (err or "unknown error"), A.TITLE, 0) return end
      A.insert_stems(it, out)
      nextitem()
    end)
  end
  nextitem()
end

function A.insert_stems(it, out)
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local _, tn = reaper.GetSetMediaTrackInfo_String(it.track, "P_NAME", "", false)
  local folder = track_below(it.track, (tn ~= "" and tn or "Audio") .. " – Stems")
  reaper.SetMediaTrackInfo_Value(folder, "I_FOLDERDEPTH", 1)
  local last
  local idx = math.floor(reaper.GetMediaTrackInfo_Value(folder, "IP_TRACKNUMBER"))
  for i, s in ipairs(A.STEMS) do
    local f = out .. "/" .. s[1] .. ".wav"
    if exists(f) then
      reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, true)
      local tr = reaper.GetTrack(0, idx); idx = idx + 1
      reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", s[2], true)
      reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:IYLAVAutoArm", "-", true)      -- playback only: selecting it does not arm it
      local mi = reaper.AddMediaItemToTrack(tr)
      local tk = reaper.AddTakeToMediaItem(mi)
      reaper.SetMediaItemTake_Source(tk, reaper.PCM_Source_CreateFromFile(f))
      reaper.SetMediaItemInfo_Value(mi, "D_POSITION", it.pos)
      reaper.SetMediaItemInfo_Value(mi, "D_LENGTH", it.len)
      reaper.SetMediaItemTakeInfo_Value(tk, "D_PLAYRATE", it.rate)
      reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", s[2], true)
      last = tr
    end
  end
  if last then reaper.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", -1) end
  -- az eredeti item némítva, hogy a stemek szóljanak
  reaper.SetMediaItemInfo_Value(it.item, "B_MUTE", 1)
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.TrackList_AdjustWindows(false)
  reaper.Undo_EndBlock("IYLAV: stem separation (6 stems)", -1)
end

-- ---------------------------------------------------------------- CHORD EXTRACTION (akkordfelismerés)
-- gyors: Basic Pitch a teljes mixen; pontos: előbb stem szeparáció, a basszus a bass stemből, a harmónia
-- a gitár / zongora / other stemekből. A felismerést a chord_extract_lib.lua végzi (sablonok + Viterbi).
A.CHORD_MODES = { "Fast – from the full mix", "Accurate – separate bass and instruments first (slower)" }
local function read_notes(path, bass, into)
  local s = readf(path) or ""
  for line in s:gmatch("[^\n]+") do
    local a, b, p, v = line:match("^N ([%d%.%-]+) ([%d%.%-]+) (%d+) (%d+)")
    if a then into[#into + 1] = { t0 = tonumber(a), t1 = tonumber(b), p = tonumber(p), v = tonumber(v), bass = bass } end
  end
end
-- fél-beates egységek a projekt tempótérképéből (beat / ütemkezdet jelölve), forrás-időben (az item elejétől)
function A.chord_units(it)
  local rate = it.rate > 0 and it.rate or 1
  local u = {}
  local q0 = math.floor(reaper.TimeMap_timeToQN(it.pos) * 2) / 2
  local qend = reaper.TimeMap_timeToQN(it.pos + it.len)
  local q = q0
  while q < qend do
    local a, b = reaper.TimeMap_QNToTime(q), reaper.TimeMap_QNToTime(q + 0.5)
    local inbar = reaper.TimeMap2_timeToBeats(0, a)
    local beat = math.abs(q - math.floor(q + 0.5)) < 1e-6
    u[#u + 1] = { t0 = (math.max(a, it.pos) - it.pos) * rate, t1 = (math.min(b, it.pos + it.len) - it.pos) * rate,
      beat = beat, down = beat and inbar < 0.01 }
    q = q + 0.5
  end
  local v = {}
  for _, x in ipairs(u) do if x.t1 > x.t0 then v[#v + 1] = x end end
  return v
end
function A.chords(mode)
  local items = A.selected_audio()
  if #items == 0 then reaper.MB("Select one audio item first (a whole song or a section).", A.TITLE, 0) return end
  local it = items[1]
  if mode == 2 and not A.stem_ready() then
    return A.ensure_stem_model(function() A.chords(2) end, function() A.chords(1) end)
  end
  if not A.ensure() then return end
  local CL = dofile(dir .. "chord_extract_lib.lua")
  local notes = {}
  local poly, bassm = A.MIDI_MODES[1], A.MIDI_MODES[3]
  local function margs(src, out, offs, len, m)
    return "midi " .. q(src) .. " " .. q(out) .. " " .. num(offs) .. " " .. num(len) .. " " .. m[2] .. " " .. m[3] .. " " .. m[4] .. " " .. m[5] .. " " .. m[6]
  end
  local function finish()
    local units = A.chord_units(it)
    local segs, key = CL.analyze(notes, units, {})
    A.insert_chords(it, segs, key, CL, mode)
  end
  local nm = it.name ~= "" and it.name or "item"
  if mode ~= 2 then
    local out = TMP .. "flow_ai_chords.txt"; os.remove(out)
    A.run("Chords: listening to " .. nm, margs(it.src, out, it.offs, it.len * it.rate, poly), function(ok, _, err)
      if not ok then reaper.MB("Chord extraction failed: " .. (err or "unknown error"), A.TITLE, 0) return end
      read_notes(out, nil, notes); os.remove(out)
      finish()
    end)
    return
  end
  local sd = TMP .. "flow_ai_chordstems_" .. os.date("%H%M%S")
  reaper.RecursiveCreateDirectory(sd, 0)
  A.run("Chords (1/2): separating bass and instruments – " .. nm, "stems " .. q(it.src) .. " " .. q(sd) .. " " .. num(it.offs) .. " " .. num(it.len * it.rate), function(ok, _, err)
    if not ok then reaper.MB("Stem separation failed: " .. (err or "unknown error"), A.TITLE, 0) return end
    local jobs = { { "bass", true, bassm }, { "other", false, poly }, { "guitar", false, poly }, { "piano", false, poly } }
    local k = 0
    local function nextjob()
      k = k + 1
      local j = jobs[k]
      if not j then
        for _, s in ipairs(A.STEMS) do os.remove(sd .. "/" .. s[1] .. ".wav") end
        os.remove(sd)
        finish() return
      end
      local wav = sd .. "/" .. j[1] .. ".wav"
      if not exists(wav) then nextjob() return end
      local out = sd .. "/" .. j[1] .. ".txt"
      A.run("Chords (2/2): listening to the " .. j[1] .. " (" .. k .. "/" .. #jobs .. ")", margs(wav, out, 0, it.len * it.rate, j[3]), function(ok2, _, err2)
        if not ok2 then reaper.MB("Chord extraction failed: " .. (err2 or "unknown error"), A.TITLE, 0) return end
        read_notes(out, j[2], notes); os.remove(out)
        nextjob()
      end)
    end
    nextjob()
  end)
end

-- eredmény: "… – Chords" sáv, akkordonként egy MIDI item (a neve az akkord, benne egy lejátszható fogás)
function A.insert_chords(it, segs, key, CL, mode)
  local n = 0
  for _, s in ipairs(segs) do if not s.nochord then n = n + 1 end end
  if n == 0 then reaper.MB("No chords were found in this item.", A.TITLE, 0) return end
  local rate = it.rate > 0 and it.rate or 1
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local _, tn = reaper.GetSetMediaTrackInfo_String(it.track, "P_NAME", "", false)
  local tr = track_below(it.track, (tn ~= "" and tn or "Audio") .. " – Chords")
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowChords", key.name, true)
  for _, s in ipairs(segs) do
    if not s.nochord then
      local a = it.pos + s.t0 / rate
      local b = math.min(it.pos + it.len, it.pos + s.t1 / rate)
      if b > a then
        local mi = reaper.CreateNewMIDIItemInProj(tr, a, b, false)
        local tk = reaper.GetActiveTake(mi)
        reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", s.name, true)
        local p0, p1 = reaper.MIDI_GetPPQPosFromProjTime(tk, a), reaper.MIDI_GetPPQPosFromProjTime(tk, b)
        for _, p in ipairs(CL.voicing(s)) do reaper.MIDI_InsertNote(tk, false, false, p0, p1, 0, p, 90, true) end
        reaper.MIDI_Sort(tk)
      end
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.TrackList_AdjustWindows(false)
  reaper.Undo_EndBlock("IYLAV: chord extraction", -1)
  reaper.MB("Key: " .. key.name .. "\n" .. n .. " chords on the new track \"" .. (tn ~= "" and tn or "Audio") .. " – Chords\".\n\n"
    .. "Each item is one chord: its name is the chord, inside is a playable voicing (add an instrument to the track to hear it).\n"
    .. "The chord grid follows the project tempo – set the tempo to the song (KEY BPM) for the best result."
    .. (mode ~= 2 and "\n\nFor difficult mixes try the Accurate mode (bass and instruments separated first)." or ""), A.TITLE, 0)
end

return A
