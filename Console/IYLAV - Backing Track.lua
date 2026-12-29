-- IYLAV - Backing Track: a band to play along with. Pick one of the drum grooves, a key and a chord progression – the bass
-- and the keys are written to that drummer's rhythm and style (backing_lib.lua) and played by IYLAV – Drum Sampler,
-- IYLAV – Bass and IYLAV – Keys on three tracks of the project. Every change is written at once, also while it plays.
-- MAKER: play a few bars yourself (RECORD, or a selected audio / MIDI item) – tempo, bar line, key, chords and rhythm are read
-- from them (maker_lib.lua) and the drum grooves that fit best are looked up.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local _, _, section, cmd = reaper.get_action_context()
local B = dofile(dir .. "backing_lib.lua")
local D = dofile(dir .. "drum_sampler_lib.lua")
local HU = false
do local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang then HU = LG.lang() == "hu"
    if HU and LG.trmb then local mb = reaper.MB; reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end end end
end
local function H(en, hu) return HU and hu or en end
local EXT, TITLE = "FlowBacking", "IYLAV – Backing Track"
local function gs(k, d) local v = reaper.GetExtState(EXT, k); return v ~= "" and v or d end
local function ss(k, v) reaper.SetExtState(EXT, k, tostring(v), true) end

-- ---------------------------------------------------------------- state
local P = { style = gs("style", "Rock"), file = gs("file", ""), key = tonumber(gs("key", "9")) or 9, mode = gs("mode", "min"),
  prog = tonumber(gs("prog", "0")) or 0, own = gs("own", ""), bars = tonumber(gs("bars", "16")) or 16, seed = tonumber(gs("seed", "1")) or 1,
  tempo = gs("tempo", "groove"), on = { drums = gs("on_drums", "1") == "1", bass = gs("on_bass", "1") == "1", keys = gs("on_keys", "1") == "1" },
  scroll = 0, track = nil, err = nil, live = false, view = nil }
local MK = {}                                                                     -- the MAKER: what you played
local function save()
  for _, k in ipairs({ "style", "file", "key", "mode", "prog", "own", "bars", "seed", "tempo" }) do ss(k, P[k]) end
  for k, v in pairs(P.on) do ss("on_" .. k, v and "1" or "0") end
end
-- the library: the 4/4 beats of Console/grooves
local LIB, STYLES = {}, {}
do
  local i = 0
  while true do
    local s = reaper.EnumerateSubdirectories(dir .. "grooves", i); if not s then break end
    local L, j = {}, 0
    while true do
      local f = reaper.EnumerateFiles(dir .. "grooves/" .. s, j); if not f then break end
      local bpm, kind, sub, who = f:match("^(%d+) BPM beat 4%-4(%s?)(.-)%s*%-%s*(.-)%.mid$")
      if bpm then L[#L + 1] = { file = f, bpm = tonumber(bpm), sub = sub or "", who = (who or ""):gsub("drummer", "d"):gsub("_?session", " "):gsub("eval", "e") } end
      j = j + 1
    end
    table.sort(L, function(a, b) return a.bpm < b.bpm or (a.bpm == b.bpm and a.file < b.file) end)
    if #L > 0 then LIB[s] = L; STYLES[#STYLES + 1] = s end
    i = i + 1
  end
  table.sort(STYLES)
  if not LIB[P.style] then P.style = LIB.Rock and "Rock" or STYLES[1] end
end
local function progs() local t = {}; for i, p in ipairs(B.PROGS) do if p[3] == P.mode then t[#t + 1] = i end end; return t end
local function cur_prog()
  if P.prog == -1 and P.own ~= "" then return P.own, P.own end
  local p = B.PROGS[P.prog]
  if not p or p[3] ~= P.mode then p = B.PROGS[B.style(P.style, P.file).prog[P.mode == "min" and 2 or 1]] end
  return p[2], p[1]
end
if P.tempo == "mine" then P.tempo = "project" end                                  -- that recording is not open any more
local AN, AN_KEY
local function analyse()
  if not LIB[P.style] then return nil, "No grooves found." end
  local ok; for _, g in ipairs(LIB[P.style]) do if g.file == P.file then ok = g end end
  if not ok then P.file = LIB[P.style][math.max(1, #LIB[P.style] // 2)].file end
  local k = P.style .. "/" .. P.file
  if AN_KEY ~= k then
    local d, e = B.read(dir .. "grooves/" .. k); if not d then return nil, e end
    AN, e = B.analyse(d, 8, P.file); if not AN then return nil, e end
    AN_KEY = k
  end
  return AN
end
local function compose()
  local A, e = analyse(); if not A then P.err = e; return end
  local T; T, P.err = B.build(A, { style = B.style(P.style, P.file), prog = cur_prog(), key = P.key, bars = P.bars, seed = P.seed })
  P.track = T
end

-- ---------------------------------------------------------------- the three tracks
local PARTS = { { "drums", "Backing Drums", 9 }, { "bass", "Backing Bass", 0 }, { "keys", "Backing Keys", 0 } }
local function text(tr, k, v) if v then reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. k, v, true) else local _, s = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. k, "", false); return s end end
local function find(part) for i = 0, reaper.CountTracks(0) - 1 do local tr = reaper.GetTrack(0, i); if text(tr, "FlowBacking") == part then return tr end end end
local function set_fx(tr, name, param, v) local f = reaper.TrackFX_AddByName(tr, name, false, 0); if f >= 0 then reaper.TrackFX_SetParam(tr, f, param, v) end end
local function make(part, name)
  local n = reaper.CountTracks(0); reaper.InsertTrackAtIndex(n, true)
  local tr = reaper.GetTrack(0, n)
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name, true); text(tr, "FlowBacking", part)
  local fx = reaper.TrackFX_AddByName(tr, part == "drums" and D.FX or part == "bass" and D.BASS_FX or D.KEYS_FX, false, -1000)
  if part == "drums" and fx >= 0 then
    text(tr, "FlowDrumPersp", "0"); text(tr, "FlowDrumPre", "0"); text(tr, "FlowDrumMode", "0"); text(tr, "FlowDrumWant", "0")
    reaper.TrackFX_SetParam(tr, fx, 0, 0)                                          -- the stereo mix of the kit
    if not D.kit_ok(0) and D.kit_ok(1) then reaper.TrackFX_SetParam(tr, fx, 12, 1) end
  end
  reaper.SetMediaTrackInfo_Value(tr, "D_VOL", 10 ^ ((part == "drums" and -4 or part == "bass" and -6 or -11) / 20))
  return tr, fx
end
local function samples()                                                          -- asks once for what is missing
  local st = B.style(P.style, P.file)
  if P.on.drums and not D.kit_ok(0) and not D.kit_ok(1) and not D.downloading(0) then D.download(true, 0) end
  if P.on.bass and not D.kit_ok(21 + st.bass_inst) and not D.downloading(21 + st.bass_inst) then D.download(true, 21 + st.bass_inst) end
  if P.on.keys and st.inst <= 1 and not D.kit_ok(20) and not D.downloading(20) then D.download(true, 20) end
end
local function start_qn()
  local _, s = reaper.GetProjExtState(0, EXT, "start"); s = tonumber(s)
  if s then return s end
  local _, m = reaper.TimeMap2_timeToBeats(0, reaper.GetCursorPosition())
  local q = reaper.TimeMap2_timeToQN(0, reaper.TimeMap2_beatsToTime(0, 0, math.floor(m or 0)))
  reaper.SetProjExtState(0, EXT, "start", string.format("%.6f", q)); return q
end
local function has_other_items()
  for i = 0, reaper.CountMediaItems(0) - 1 do if text(reaper.GetMediaItem_Track(reaper.GetMediaItem(0, i)), "FlowBacking") == "" then return true end end
  return false
end
local function write()
  if not P.track then compose() end
  local T = P.track; if not T then return false end
  local st = B.style(P.style, P.file)
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  if P.tempo == "groove" and reaper.CountTempoTimeSigMarkers(0) == 0 and math.abs(reaper.TimeMap2_GetDividedBpmAtTime(0, 0) - T.bpm) > 0.01 then
    reaper.SetCurrentBPM(0, math.floor(T.bpm * 100 + 0.5) / 100, false)
  end
  local q0 = start_qn()
  for _, p in ipairs(PARTS) do
    local part, tr = p[1], find(p[1])
    if not tr and P.on[part] then tr = make(part, p[2]) end
    if tr then
      for i = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do
        local it = reaper.GetTrackMediaItem(tr, i); local _, own = reaper.GetSetMediaItemInfo_String(it, "P_EXT:FlowBacking", "", false)
        if own == "1" then reaper.DeleteTrackMediaItem(tr, it) end
      end
      reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", P.on[part] and 0 or 1)
      if P.on[part] then
        if part == "bass" then set_fx(tr, D.BASS_FX, 11, st.bass_inst); set_fx(tr, D.BASS_FX, 2, 0) elseif part == "keys" then set_fx(tr, D.KEYS_FX, 0, st.inst) end
        local it = reaper.CreateNewMIDIItemInProj(tr, q0, q0 + T.bars * 4, true)
        local tk = it and reaper.GetActiveTake(it)
        if tk then
          reaper.GetSetMediaItemInfo_String(it, "P_EXT:FlowBacking", "1", true)
          reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", P.style .. " " .. B.NAMES[P.key] .. (P.mode == "min" and "m" or "") .. " – " .. part, true)
          local function ppq(q) return math.floor(reaper.MIDI_GetPPQPosFromProjQN(tk, q0 + q) + 0.5) end
          for _, n in ipairs(T[part]) do reaper.MIDI_InsertNote(tk, false, false, ppq(n[1]), math.max(ppq(n[1]) + 1, ppq(n[2])), p[3], n[3], math.floor(n[4]), true) end
          if part == "bass" then for _, c in ipairs(B.bass_cc(T)) do reaper.MIDI_InsertCC(tk, false, false, ppq(c[1]), 0xB0, 0, 20, c[2]) end end
          reaper.MIDI_Sort(tk)
        end
      end
    end
  end
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock(TITLE, -1); reaper.TrackList_AdjustWindows(false); reaper.UpdateArrange()
  P.live = true
  return true
end
local function changed() save(); compose(); if P.live then write() end end
local OLD
local function stop()
  reaper.OnStopButton()
  if OLD then reaper.GetSetRepeat(OLD.rep); reaper.GetSet_LoopTimeRange(true, true, OLD.a, OLD.b, false); OLD = nil end
end
local function play()
  if P.tempo == "groove" and not P.live and has_other_items() then P.tempo = "project"; save() end   -- never bend an existing song
  samples()
  if not write() then return end
  local q0 = start_qn(); local a, b = reaper.TimeMap2_QNToTime(0, q0), reaper.TimeMap2_QNToTime(0, q0 + P.bars * 4)
  if not OLD then local x, y = reaper.GetSet_LoopTimeRange(false, true, 0, 0, false); OLD = { rep = reaper.GetSetRepeat(-1), a = x, b = y } end
  reaper.GetSet_LoopTimeRange(true, true, a, b, false); reaper.GetSetRepeat(1)
  reaper.SetEditCurPos(a, true, true); reaper.OnPlayButton()
end
local function keep()                                                             -- the tracks belong to the song from now on
  for _, p in ipairs(PARTS) do local tr = find(p[1]); if tr then
    text(tr, "FlowBacking", "")
    for i = 0, reaper.CountTrackMediaItems(tr) - 1 do reaper.GetSetMediaItemInfo_String(reaper.GetTrackMediaItem(tr, i), "P_EXT:FlowBacking", "", true) end
    local _, nm = reaper.GetTrackName(tr); reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", (nm:gsub("^Backing ", "")), true)
  end end
  reaper.SetProjExtState(0, EXT, "start", ""); P.live = false
end

-- ---------------------------------------------------------------- MAKER
local ML, AI, CL
local function mk_say(en, hu) MK.msg = H(en, hu) end
-- the best grooves of the whole library, a few files per frame
local function mk_match()
  local all = {}
  for _, s in ipairs(STYLES) do for _, g in ipairs(LIB[s]) do all[#all + 1] = { style = s, g = g } end end
  MK.job = coroutine.create(function()
    local L = {}
    for i, x in ipairs(all) do
      local d = B.read(dir .. "grooves/" .. x.style .. "/" .. x.g.file)
      local A = d and B.analyse(d, 8, x.g.file)
      if A then L[#L + 1] = { file = x.g.file, bpm = x.g.bpm, sub = x.g.sub, who = x.style, style = x.style, v = ML.match(A, MK.g) } end
      if i % 6 == 0 then MK.prog = i / #all; coroutine.yield() end
    end
    table.sort(L, function(a, b) return a.v > b.v end)
    local out, per = {}, {}                                                        -- at most four of one style, so there is a choice
    for _, x in ipairs(L) do per[x.style] = (per[x.style] or 0) + 1; if per[x.style] <= 4 then out[#out + 1] = x; if #out >= 24 then break end end end
    MK.fits = out
  end)
end
local function mk_done()
  local g = MK.g
  P.view, P.scroll = "mine", 0
  if MK.fits and MK.fits[1] then P.style, P.file = MK.fits[1].style, MK.fits[1].file end
  P.key, P.mode, P.prog, P.own = g.key, g.mode, -1, g.prog
  P.bars = (g.loop % 3 == 0) and 12 or 16
  changed(); samples()
  local names = {}
  local pr = B.parse_prog(g.prog, g.key) or {}
  for _, b in ipairs(pr) do names[#names + 1] = B.chord_name(b[1]) .. (b[2] and "/" .. B.chord_name(b[2]) or "") end
  local t = string.format("%s   ·   %.1f BPM   ·   %s", B.NAMES[g.key] .. (g.mode == "min" and "m" or ""), g.bpm, table.concat(names, "  "))
  MK.msg = H("I heard: ", "Ezt hallottam: ") .. t .. (MK.note or "") .. H("   ·   Click a chord in the row above to correct it.", "   ·   Kattints a fenti sorban egy akkordra, ha javítanád.")
end
-- puts the bar line you played on a bar line of the project; the project takes your tempo only when nothing else is in it
local function mk_place()
  local g, it = MK.g, MK.item
  if not it or not reaper.ValidatePtr2(0, it, "MediaItem*") then return end
  local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
  local others = false
  for i = 0, reaper.CountMediaItems(0) - 1 do local x = reaper.GetMediaItem(0, i); if x ~= it and text(reaper.GetMediaItem_Track(x), "FlowBacking") == "" then others = true end end
  MK.note = ""
  local own = g.click or false
  if not own then
    if others or reaper.CountTempoTimeSigMarkers(0) > 0 then
      P.tempo = "project"
      MK.note = string.format(H("   ·   The band plays at the project's tempo (%.1f BPM) – there is other music in the project.", "   ·   A zenekar a projekt tempóján játszik (%.1f BPM) – van már más zene a projektben."), reaper.TimeMap2_GetDividedBpmAtTime(0, 0))
    else
      reaper.Undo_BeginBlock()
      local old = reaper.GetMediaItemInfo_Value(it, "C_BEATATTACHMODE")
      reaper.SetMediaItemInfo_Value(it, "C_BEATATTACHMODE", 0)                     -- the recording keeps its length and speed
      reaper.SetCurrentBPM(0, math.floor(g.bpm * 100 + 0.5) / 100, false)
      local bar = reaper.TimeMap2_beatsToTime(0, 0, 1)                             -- length of one bar
      local off = g.one / MK.rate
      reaper.SetMediaItemInfo_Value(it, "D_POSITION", math.max(0, math.ceil((pos + off) / bar - 0.02) * bar - off))
      reaper.SetMediaItemInfo_Value(it, "C_BEATATTACHMODE", old)
      reaper.Undo_EndBlock(TITLE .. ": tempo from your playing", -1)
      reaper.UpdateTimeline(); P.tempo = "mine"
      pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
    end
  else P.tempo = "project" end
  local t = pos + g.one / MK.rate
  local qn = reaper.TimeMap2_timeToQN(0, t)
  local b, m = reaper.TimeMap2_timeToBeats(0, t + 0.15)
  local q0 = reaper.TimeMap2_timeToQN(0, reaper.TimeMap2_beatsToTime(0, 0, math.floor(m or 0)))
  if qn - q0 > 2.2 then q0 = reaper.TimeMap2_timeToQN(0, reaper.TimeMap2_beatsToTime(0, 0, math.floor(m or 0) + 1)) end
  reaper.SetProjExtState(0, EXT, "start", string.format("%.6f", q0))
end
local function mk_listen(o)
  local g, e = ML.listen(MK.notes, { CL = CL, bpm = o and o.bpm, one = o and o.one })
  if not g then mk_say("I could not make out a rhythm – play at least two bars with clear strokes.", "Nem tudtam kivenni a ritmust – játssz legalább két ütemet, határozott pengetéssel."); MK.busy = nil; return end
  -- played to the project's click? then its tempo and its bar lines are the right ones
  if not o and MK.item then
    local pos = reaper.GetMediaItemInfo_Value(MK.item, "D_POSITION")
    local bpm = reaper.TimeMap2_GetDividedBpmAtTime(0, pos) * (1 / MK.rate)
    local ratio = g.bpm / bpm
    if reaper.CountTempoTimeSigMarkers(0) == 0 and (math.abs(ratio - 1) < 0.02 or math.abs(ratio - 2) < 0.04 or math.abs(ratio - 0.5) < 0.01) then
      local t = pos + g.one / MK.rate
      local _, m = reaper.TimeMap2_timeToBeats(0, t)
      local bar = 240 / reaper.TimeMap2_GetDividedBpmAtTime(0, pos)
      local near
      for k = -1, 2 do local bt = reaper.TimeMap2_beatsToTime(0, 0, math.max(0, math.floor(m or 0) + k)); if not near or math.abs(bt - t) < math.abs(near - t) then near = bt end end
      if near and math.abs(near - t) < bar * 0.06 then
        local g2 = ML.listen(MK.notes, { CL = CL, bpm = bpm, one = (near - pos) * MK.rate })
        if g2 then g = g2; g.click = true end
      end
    end
  end
  g.one0 = g.one; MK.g = g
  if not (o and o.keep) then mk_place() end
  MK.busy = "match"; mk_say("Looking for the drummer that fits…", "Keresem a hozzád illő dobost…"); mk_match()
end
local function mk_from(it)
  if MK.busy then return end
  if not ML then
    ML = dofile(dir .. "maker_lib.lua"); CL = dofile(dir .. "chord_extract_lib.lua"); AI = dofile(dir .. "ai_lib.lua")
  end
  local tk = it and reaper.GetActiveTake(it)
  if not tk then reaper.MB(H("Select the audio or MIDI item with the bars you played (or press RECORD).", "Jelöld ki azt az audio- vagy MIDI-elemet, amelyikben a bejátszásod van (vagy nyomd meg a FELVÉTEL gombot)."), TITLE, 0) return end
  local pos, len = reaper.GetMediaItemInfo_Value(it, "D_POSITION"), reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
  if len < 2 then reaper.MB(H("That is too short – two to eight bars are best.", "Ez túl rövid – kettő–nyolc ütem a legjobb."), TITLE, 0) return end
  MK.item, MK.notes, MK.g, MK.fits, MK.rate = it, {}, nil, nil, 1
  len = math.min(len, 40)
  if reaper.TakeIsMIDI(tk) then
    local _, n = reaper.MIDI_CountEvts(tk)
    for i = 0, n - 1 do
      local ok, _, mute, a, b, ch, p, v = reaper.MIDI_GetNote(tk, i)
      if ok and not mute and ch ~= 9 then
        local t0, t1 = reaper.MIDI_GetProjTimeFromPPQPos(tk, a) - pos, reaper.MIDI_GetProjTimeFromPPQPos(tk, b) - pos
        if t0 > -0.01 and t0 < len then MK.notes[#MK.notes + 1] = { t0 = t0, t1 = math.min(t1, len), p = p, v = v } end
      end
    end
    MK.busy = "listen"; mk_say("Listening…", "Hallgatom…"); MK.go = true
    return
  end
  if not AI.ensure() then return end
  local src = reaper.GetMediaItemTake_Source(tk)
  local par = reaper.GetMediaSourceParent and reaper.GetMediaSourceParent(src)
  while par do src = par; par = reaper.GetMediaSourceParent(src) end
  local fn = reaper.GetMediaSourceFileName(src, "")
  local rate = reaper.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE"); MK.rate = rate > 0 and rate or 1
  local tmp = os.getenv("TMPDIR") or "/tmp/"; if not tmp:match("/$") then tmp = tmp .. "/" end
  local id = tmp .. "flow_maker_" .. math.floor(reaper.time_precise() * 1000)
  MK.out, MK.log, MK.fin, MK.t0 = id .. ".txt", id .. ".log", id .. ".done", reaper.time_precise()
  local m = AI.MIDI_MODES[1]
  local f = io.open(id .. ".sh", "w"); if not f then return end
  f:write(AI.sq(AI.BIN), " midi ", AI.sq(fn), " ", AI.sq(MK.out), string.format(" %.6f %.6f %g %g %g %g %g", reaper.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS"), len * MK.rate, m[2], m[3], m[4], m[5], m[6]),
    " > ", AI.sq(MK.log), " 2>&1\necho $? > ", AI.sq(MK.fin), "\nrm -f ", AI.sq(id .. ".sh"), "\n"); f:close()
  reaper.ExecProcess('/bin/sh "' .. id .. '.sh"', -1)
  MK.busy = "audio"; mk_say("Listening to what you played…", "Hallgatom, amit játszottál…")
end
local function readf(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function items_now() local t = {}; for i = 0, reaper.CountMediaItems(0) - 1 do t[reaper.BR_GetMediaItemGUID and reaper.BR_GetMediaItemGUID(reaper.GetMediaItem(0, i)) or select(2, reaper.GetSetMediaItemInfo_String(reaper.GetMediaItem(0, i), "GUID", "", false))] = true end return t end
local function mk_record()
  if MK.rec then reaper.OnStopButton(); return end
  if MK.busy then return end
  local armed = false
  for i = 0, reaper.CountTracks(0) - 1 do if reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_RECARM") > 0 then armed = true end end
  if not armed then reaper.MB(H("Arm the track you play on first (its REC key in the Console), then press RECORD here.\n\nPlay two to eight bars and begin on the one. With the click it is the most exact, without it the tempo is taken from your playing.",
    "Először élesítsd azt a sávot, amelyikre játszol (REC gomb a Console-ban), aztán nyomd meg itt a FELVÉTEL gombot.\n\nJátssz kettő–nyolc ütemet, az egyen kezdve. Klikkel a legpontosabb, klikk nélkül a tempót a játékodból veszi."), TITLE, 0) return end
  if reaper.GetPlayState() ~= 0 then stop() end
  MK.rec = items_now(); mk_say("Recording – play two to eight bars, then press STOP.", "Felvétel – játssz kettő–nyolc ütemet, aztán nyomd meg a STOP gombot.")
  MK.rt = reaper.time_precise(); reaper.Main_OnCommand(1013, 0)
end
local function mk_tick()
  if MK.rec and reaper.time_precise() - MK.rt > 0.6 and reaper.GetPlayState() & 4 == 0 then
    local before, new = MK.rec, nil; MK.rec = nil; MK.msg = nil
    for i = 0, reaper.CountMediaItems(0) - 1 do
      local it = reaper.GetMediaItem(0, i); local _, id = reaper.GetSetMediaItemInfo_String(it, "GUID", "", false)
      if reaper.BR_GetMediaItemGUID then id = reaper.BR_GetMediaItemGUID(it) end
      if not before[id] then new = it end
    end
    if new then mk_from(new) end
  end
  if MK.busy == "audio" then
    if readf(MK.fin) then
      os.remove(MK.fin); local out, log = readf(MK.out), readf(MK.log) or ""; os.remove(MK.out); os.remove(MK.log)
      for l in (out or ""):gmatch("[^\n]+") do
        local a, b, p, v = l:match("^N ([%d%.%-]+) ([%d%.%-]+) (%d+) (%d+)")
        if a then MK.notes[#MK.notes + 1] = { t0 = tonumber(a), t1 = tonumber(b), p = tonumber(p), v = tonumber(v) } end
      end
      if #MK.notes < 6 then MK.busy = nil; MK.msg = H("I heard too few notes in it. ", "Túl kevés hangot hallottam benne. ") .. (log:match("E ([^\n]+)") or "")
      else MK.busy = "listen"; MK.go = true end
    elseif reaper.time_precise() - MK.t0 > 180 then MK.busy = nil; mk_say("Listening took too long – try again.", "Túl sokáig tartott – próbáld újra.") end
  elseif MK.busy == "listen" and MK.go then MK.go = nil; mk_listen()
  elseif MK.busy == "match" then
    for _ = 1, 3 do
      local ok, e = coroutine.resume(MK.job)
      if not ok then MK.busy = nil; MK.msg = "Error: " .. tostring(e); return end
      if coroutine.status(MK.job) == "dead" then MK.busy = nil; mk_done(); return end
    end
  end
end
-- a chord of the progression by hand: idx = bar of the pattern
local function fix_chord(bar, half)
  local txt = cur_prog(); local w = {}; for x in txt:gmatch("%S+") do w[#w + 1] = x end
  local i = bar % #w + 1
  local R = P.mode == "min" and { "i", "iv", "v", "V", "bIII", "bVI", "bVII", "iib5", "i7", "iv7", "V7", "bVImaj7" } or { "I", "ii", "iii", "IV", "V", "vi", "bVII", "Imaj7", "ii7", "IV7", "V7", "vi7" }
  local L = {}
  for _, x in ipairs(R) do L[#L + 1] = B.chord_name(B.parse_prog(x, P.key)[1][1]) end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local c = gfx.showmenu("#" .. H("Bar ", "Ütem: ") .. i .. "|" .. table.concat(L, "|") .. "||" .. H("Another chord…", "Más akkord…"))
  local new
  if c >= 2 and c <= #R + 1 then new = R[c - 1]
  elseif c == #R + 2 then
    local ok, v = reaper.GetUserInputs(TITLE, 1, H("Chord (e.g. F#m7, Bb, E7, or i, bVII7):", "Akkord (pl. F#m7, Bb, E7, vagy i, bVII7):") .. ",extrawidth=80", w[i])
    if ok and v ~= "" then new = B.to_roman(v, P.key) or v; if not B.parse_prog(new, 0) then reaper.MB(H("I do not understand this: ", "Ezt nem értem: ") .. v, TITLE, 0); new = nil end end
  end
  if not new then return end
  local a, b = w[i]:match("^([^/]+)/(.+)$")
  if a then w[i] = half and a .. "/" .. new or new .. "/" .. b; local x, y = w[i]:match("^([^/]+)/(.+)$"); if x == y then w[i] = x end else w[i] = new end
  P.own, P.prog = table.concat(w, " "), -1; changed()
end

-- ---------------------------------------------------------------- window
local W0, H0 = 960, 600
local S, mx, my, click, wheel, last_cap, tip = 1, 0, 0, false, 0, 0, nil
local ACC = { 0.925, 0.894, 0.816 }
dofile((debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "look_lib.lua").install(gfx)   -- the hardware look's colours
local function col(r, g, b, a) gfx.set(r, g, b, a or 1) end
local function box(x, y, w, h, r)
  r = math.min(r, 4)   -- small corners (the hardware look)
  x, y, w, h, r = x * S, y * S, w * S, h * S, math.floor((r or 5) * S)
  if gfx.a < 1 then gfx.rect(x, y, w, h, 1); return end                             -- rounded corners would show their overlap
  gfx.rect(x + r, y, w - 2 * r, h, 1); gfx.rect(x, y + r, w, h - 2 * r, 1)
  for _, c in ipairs({ { x + r, y + r }, { x + w - r - 1, y + r }, { x + r, y + h - r - 1 }, { x + w - r - 1, y + h - r - 1 } }) do gfx.circle(c[1], c[2], r, 1, 1) end
end
local FS, FN = {}, 0                                                              -- one font slot per size: nothing is created twice
local function font(px, b)
  local z = math.max(8, math.floor(px * S + 0.5)); local k = z .. (b and "b" or "")
  if FS[k] then gfx.setfont(FS[k]) else
    if FN >= 16 then FS, FN = {}, 0 end
    FN = FN + 1; FS[k] = FN; gfx.setfont(FN, "Arial", z, b and 98 or 0)
  end
end
local function str(t, x, y, w, al)
  local tw = gfx.measurestr(t)
  while w and tw > w * S and #t > 2 do t = t:sub(1, (utf8.offset(t, -1) or #t) - 1); tw = gfx.measurestr(t) end
  gfx.x = al == "c" and (x + w / 2) * S - tw / 2 or al == "r" and (x + w) * S - tw or x * S; gfx.y = y * S; gfx.drawstr(t)
end
local function over(x, y, w, h) return mx >= x and mx < x + w and my >= y and my < y + h end
local function key(x, y, w, h, label, lit, help, big)
  local o = over(x, y, w, h)
  if lit then col(ACC[1], ACC[2], ACC[3]) else col(o and 0.27 or 0.21, o and 0.28 or 0.22, o and 0.32 or 0.25) end
  box(x, y, w, h, 6); if lit then col(0.05, 0.07, 0.09) else col(0.80, 0.81, 0.84) end
  font(big and 17 or 13, true); str(label, x + 4, y + h / 2 - (big and 9 or 7.5), w - 8, "c")
  if o and help then tip = help end
  return o and click
end
local function card(x, y, w, h, t) col(0.125, 0.14, 0.165); box(x, y, w, h, 8); font(11, true); col(0.55, 0.58, 0.63); str(t, x + 12, y + 7) end
local function row(x, y, w, h, t, r, lit)
  local o = over(x, y, w, h)
  if lit then col(ACC[1], ACC[2], ACC[3], 0.22); box(x, y, w, h, 4) elseif o then col(1, 1, 1, 0.06); box(x, y, w, h, 4) end
  font(13, lit); if lit then col(0.85, 0.95, 1) else col(0.78, 0.80, 0.83) end
  str(t, x + 8, y + h / 2 - 7.5, w - (r and 62 or 14)); if r then col(0.55, 0.58, 0.63); font(12); str(r, x + w - 58, y + h / 2 - 7, 50, "r") end
  return o and click
end
local FIX
local function draw()
  tip = nil
  col(0.085, 0.09, 0.105); gfx.rect(0, 0, gfx.w, gfx.h, 1)
  font(17); col(0.867, 0.835, 0.765); str("IYLAV", 18, 13); col(1, 1, 1, 0.25); gfx.rect(64 * S, 14 * S, math.max(1, S), 18 * S, 1)
  font(18, true); col(0.93, 0.94, 0.96); str("Backing Track", 76, 12)
  font(12); col(0.55, 0.58, 0.63); str(H("pick a drummer – or play a few bars and the band finds you", "válassz dobost – vagy játssz pár ütemet, és a zenekar hozzád igazodik"), 212, 16, 330)
  -- MAKER
  if key(560, 8, 128, 28, MK.rec and "■  STOP" or H("●  RECORD ME", "●  FELVÉTEL"), MK.rec ~= nil, H("Play two to eight bars on the armed track, begin on the one: the band takes your tempo, key, chords and rhythm.", "Játssz kettő–nyolc ütemet az élesített sávra, az egyen kezdve: a zenekar átveszi a tempódat, a hangnemet, az akkordokat és a ritmust.")) then mk_record() end
  if key(694, 8, 128, 28, H("FROM THE ITEM", "AZ ELEMBŐL"), false, H("The same from the selected audio or MIDI item.", "Ugyanez a kijelölt audio- vagy MIDI-elemből.")) then mk_from(reaper.GetSelectedMediaItem(0, 0)) end
  if MK.g and not MK.busy and not MK.rec then
    local g = MK.g
    if key(828, 8, 36, 28, "½", false, H("You played half as fast: half the tempo.", "Fele ilyen gyorsan játszottál: feleakkora tempó.")) then mk_listen({ bpm = g.bpm / 2, one = g.one }) end
    if key(867, 8, 36, 28, "×2", false, H("You played twice as fast: double tempo.", "Kétszer ilyen gyorsan játszottál: dupla tempó.")) then mk_listen({ bpm = g.bpm * 2, one = g.one }) end
    if key(906, 8, 40, 28, "1 ›", false, H("The one is a beat later.", "Az egy egy negyeddel később van.")) then
      local one = g.one + 60 / g.bpm; if one - g.one0 > 3.5 * 60 / g.bpm then one = g.one0 end
      local z = g.one0; mk_listen({ bpm = g.bpm, one = one }); if MK.g then MK.g.one0 = z end
    end
  end
  -- style
  card(14, 44, 150, 442, H("STYLE", "STÍLUS"))
  local sh = MK.fits and 21.5 or 23
  if MK.fits and row(20, 66, 138, 21, H("FITS YOU", "HOZZÁD ILLIK"), nil, P.view == "mine") then P.view = "mine"; P.scroll = 0 end
  for i, s in ipairs(STYLES) do
    if row(20, 66 + (i - (MK.fits and 0 or 1)) * sh, 138, 21, s, nil, s == P.style and P.view ~= "mine") and (s ~= P.style or P.view == "mine") then
      if s == P.style then P.view = nil; P.scroll = 0 else
      P.view = nil P.style = s; P.file = ""; if not MK.g then P.prog = 0 end; P.scroll = 0; changed() end end
  end
  -- groove
  local L = P.view == "mine" and MK.fits or LIB[P.style] or {}
  card(172, 44, 290, 442, H("DRUM GROOVE  (", "DOBGROOVE  (") .. #L .. ")")
  local vis = 18; P.scroll = math.max(0, math.min(#L - vis, P.scroll))
  if over(172, 44, 290, 442) and wheel ~= 0 then P.scroll = math.max(0, math.min(math.max(0, #L - vis), P.scroll - (wheel > 0 and 3 or -3))) end
  for i = 1, vis do local g = L[i + P.scroll]; if g then
    if row(178, 66 + (i - 1) * 23, 268, 22, (g.sub ~= "" and g.sub .. "  ·  " or "") .. g.who, g.bpm .. " BPM", g.file == P.file and (g.style or P.style) == P.style) and (g.file ~= P.file or (g.style or P.style) ~= P.style) then P.style = g.style or P.style; P.file = g.file; changed() end
  end end
  if #L > vis then
    col(1, 1, 1, 0.07); box(450, 66, 6, 414, 3); local h = math.max(24, 414 * vis / #L); col(1, 1, 1, 0.28); box(450, 66 + (414 - h) * P.scroll / (#L - vis), 6, h, 3)
    if (gfx.mouse_cap & 1) == 1 and over(446, 60, 16, 426) then P.scroll = math.max(0, math.min(#L - vis, math.floor((my - 66 - h / 2) / (414 - h) * (#L - vis) + 0.5))) end
  end
  -- key
  card(470, 44, 476, 86, H("KEY", "HANGNEM"))
  for i = 0, 11 do if key(480 + i * 38.2, 66, 35, 24, B.NAMES[i], i == P.key, nil) then P.key = i; changed() end end
  if key(480, 97, 90, 24, H("MAJOR", "DÚR"), P.mode == "maj") and P.mode ~= "maj" then P.mode = "maj"; P.prog = 0; changed() end
  if key(576, 97, 90, 24, H("MINOR", "MOLL"), P.mode == "min") and P.mode ~= "min" then P.mode = "min"; P.prog = 0; changed() end
  -- progression
  card(470, 138, 476, 194, H("CHORDS", "AKKORDMENET"))
  local ptxt, pname = cur_prog()
  for i, id in ipairs(progs()) do
    local x, y = 478 + ((i - 1) % 2) * 232, 160 + ((i - 1) // 2) * 23
    if row(x, y, 228, 22, B.PROGS[id][1], nil, P.prog ~= -1 and B.PROGS[id][2] == ptxt) then P.prog = id; changed() end
  end
  if key(480, 300, 130, 24, H("YOUR OWN…", "SAJÁT…"), P.prog == -1, H("Type your own chords: one word = one bar, / splits a bar. Capital = major, small = minor. For example: I vi/V IV V7", "Írd be a saját akkordjaidat: egy szó = egy ütem, a / felezi az ütemet. Nagybetű = dúr, kisbetű = moll. Például: I vi/V IV V7")) then
    local ok, v = reaper.GetUserInputs(TITLE, 1, H("Chords (e.g. I vi/V IV V7):", "Akkordok (pl. I vi/V IV V7):") .. ",extrawidth=220", P.own ~= "" and P.own or ptxt)
    if ok and v ~= "" then
      local good, e = B.parse_prog(v, 0)
      if good then P.own, P.prog = v, -1; changed() else reaper.MB(H("I do not understand this: ", "Ezt nem értem: ") .. tostring(e) .. "\n\n" .. "I  bVII  IV/V  ii7  Vsus4  i  iv7", TITLE, 0) end
    end
  end
  if P.prog == -1 then font(13); col(0.78, 0.80, 0.83); str(P.own, 620, 305, 316) end
  -- length, tempo, parts
  card(470, 340, 232, 66, H("LENGTH (BARS)", "HOSSZ (ÜTEM)"))
  for i, n in ipairs({ 8, 12, 16, 32, 64 }) do if key(480 + (i - 1) * 43.5, 366, 39, 26, tostring(n), P.bars == n) then P.bars = n; changed() end end
  card(710, 340, 236, 66, "TEMPO")
  if P.tempo == "mine" then
    if key(720, 366, 216, 26, H("YOURS", "A TIÉD") .. (MK.g and string.format("  ·  %.1f BPM", MK.g.bpm) or ""), true, H("The project took the tempo you played.", "A projekt a te tempódat vette át.")) then end
  else
  if key(720, 366, 105, 26, H("GROOVE", "GROOVE"), P.tempo == "groove", H("The project takes the tempo of the drum groove (only while it has no tempo changes).", "A projekt a dobgroove tempóját veszi át (csak ha nincs benne tempóváltás).")) and P.tempo ~= "groove" then P.tempo = "groove"; changed() end
  if key(831, 366, 105, 26, H("PROJECT", "PROJEKT"), P.tempo == "project", H("The band plays at the project's tempo.", "A zenekar a projekt tempóján játszik.")) then P.tempo = "project"; changed() end
  end
  card(470, 414, 476, 72, H("BAND", "ZENEKAR"))
  local inst = ({ [0] = "PIANO", "E-PIANO", "ORGAN", "CLAV" })[B.style(P.style, P.file).inst]
  for i, p in ipairs({ { "drums", H("DRUMS", "DOB") }, { "bass", H("BASS", "BASSZUS") }, { "keys", inst } }) do
    if key(480 + (i - 1) * 106, 440, 100, 30, p[2], P.on[p[1]], H("On / off. Turn off what you play yourself.", "Be / ki. Kapcsold ki, amit te játszol.")) then P.on[p[1]] = not P.on[p[1]]; changed() end
  end
  if key(806, 440, 130, 30, H("NEW IDEA", "ÚJ ÖTLET"), false, H("The same drummer, key and chords – another bass and keys part.", "Ugyanaz a dobos, hangnem és akkordmenet – másik basszus- és billentyűszólam.")) then P.seed = P.seed % 9999 + 1; changed() end
  -- the bars with their chords, the current one is lit
  local T, st = P.track, reaper.GetPlayState() & 1 == 1
  if T then
    local q = -1
    if st and P.live then q = reaper.TimeMap2_timeToQN(0, reaper.GetPlayPosition()) - start_qn() end
    local n = math.min(16, T.bars); local page = q >= 0 and math.floor(q / 4) // n * n or 0; local w = 932 / n
    for _, c in ipairs(T.chords) do
      local b = math.floor(c[1] / 4) - page
      if b >= 0 and b < n then
        local half = c[1] % 4 > 0; local lit = q >= 0 and math.floor(q / 4) == math.floor(c[1] / 4)
        if not half then if lit then col(ACC[1], ACC[2], ACC[3], 0.30) else col(0.125, 0.14, 0.165) end; box(14 + b * w, 496, w - 4, 32, 5) end
        local cx, cw = 14 + b * w + (half and w / 2 or 0), w / 2
        if over(cx, 496, cw, 32) then tip = H("Click to choose another chord for this bar.", "Kattints, ha más akkordot szeretnél ebbe az ütembe."); if click then FIX = { math.floor(c[1] / 4), half } end end
        font(13, true); col(0.9, 0.92, 0.95); str(c[2], 14 + b * w + (half and w / 2 or 5), 504, w / 2 + 4)
      end
    end
  end
  if key(14, 540, 150, 44, st and H("STOP", "STOP") or H("PLAY", "LEJÁTSZÁS"), st, nil, true) then if st then stop() else play() end end
  if P.live and key(172, 540, 170, 44, H("KEEP IN SONG", "MARADJON A DALBAN"), false, H("The three tracks become ordinary tracks of your song; the next PLAY makes new ones at the edit cursor.", "A három sáv a dalod rendes sávja lesz; a következő LEJÁTSZÁS újakat készít a kurzornál.")) then keep() end
  font(12); col(0.60, 0.63, 0.68)
  local msg = P.err and (H("Problem: ", "Hiba: ") .. P.err) or MK.busy and (MK.msg .. (MK.busy == "match" and MK.prog and string.format("  %.0f %%", MK.prog * 100) or "")) or tip or MK.msg or (AN and string.format("%s   ·   %d BPM   ·   %s", P.style, math.floor(AN.bpm + 0.5), AN.S == 12 and H("shuffle / triplets", "shuffle / triola") or H("straight sixteenths", "egyenes tizenhatod")) or "")
  local x, y, line = 356, 546, ""
  for w in msg:gmatch("%S+") do if gfx.measurestr(line .. " " .. w) > 586 * S then str(line, x, y); y = y + 17; line = w else line = line == "" and w or line .. " " .. w end end; str(line, x, y)
end
local function loop()
  local c = gfx.getchar()
  if c < 0 or c == 27 then return end
  S = math.min(gfx.w / W0, gfx.h / H0); if S <= 0 then S = 1 end
  mx, my = gfx.mouse_x / S, gfx.mouse_y / S
  click = (gfx.mouse_cap & 1) == 1 and (last_cap & 1) == 0; last_cap = gfx.mouse_cap; wheel = gfx.mouse_wheel; gfx.mouse_wheel = 0
  if c == 32 then if reaper.GetPlayState() & 1 == 1 then stop() else play() end end
  if OLD and reaper.GetPlayState() & 1 == 0 then stop() end                          -- stopped somewhere else: the loop goes back, too
  local mok, me = xpcall(mk_tick, debug.traceback); if not mok then MK.busy = nil; MK.rec = nil; MK.msg = "MAKER: " .. tostring(me):match("^[^\n]*") end
  local ok, e = xpcall(draw, debug.traceback); if not ok then reaper.ShowConsoleMsg("IYLAV – Backing Track: " .. tostring(e) .. "\n"); return end
  if FIX then local f = FIX; FIX = nil; fix_chord(f[1], f[2]) end
  gfx.update(); reaper.defer(loop)
end
gfx.ext_retina = 1
local ww, wh = tonumber(gs("w", "")) or W0, tonumber(gs("h", "")) or H0
local _, _, sw, sh = 0, 0, 1440, 900
if reaper.my_getViewport then local l, t, r, b = reaper.my_getViewport(0, 0, 0, 0, 0, 0, 0, 0, true); sw, sh = r - l, b - t end
gfx.init(TITLE, ww, wh, 0, math.floor((sw - ww) / 2), math.floor((sh - wh) / 2))
if reaper.set_action_options then reaper.set_action_options(1 | 4) end
compose()
reaper.atexit(function()
  if reaper.set_action_options then reaper.set_action_options(8) end
  local r = gfx.ext_retina > 1 and gfx.ext_retina or 1; ss("w", math.floor(gfx.w / r)); ss("h", math.floor(gfx.h / r)); save()
  if OLD then stop() end
end)
loop()
