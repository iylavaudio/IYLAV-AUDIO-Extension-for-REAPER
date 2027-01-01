-- track_lib.lua  –  input selection on the strip and "+ TRACK" in the Console.
--  * TK.input_label / TK.input_menu: the strip's input selector (mono / stereo / MIDI / none)
--  * TK.add_menu: adds a mono or stereo audio track, or a MIDI track with a software instrument
local TK = {}

-- ------------------------------------------------------------------ menu helpers
local function clean(s)
  -- gfx.showmenu: | separates, the first character can be a flag (! # > <), & is lost on macOS
  s = tostring(s or ""):gsub("|", "/"):gsub("&", "and")
  s = s:gsub("^[!#><]+", "")
  return s
end

-- menü fából: { label=, fn= } levél, { label=, sub={...} } almenü, { sep=true }, { label=, off=true },
-- { label=, check=true }. Minden almenü utolsó eleme levél (a "<" csak egy szintet zár).
local function serialize(nodes, out, acts, insub)
  local n = #nodes
  if insub and (n == 0 or nodes[n].sub or nodes[n].sep) then
    nodes[#nodes + 1] = { label = "—", off = true }; n = #nodes
  end
  for i, nd in ipairs(nodes) do
    local last = insub and i == n
    if nd.sep then out[#out + 1] = ""
    elseif nd.sub then
      out[#out + 1] = ">" .. clean(nd.label)
      serialize(nd.sub, out, acts, true)
    else
      -- nincs szürkítés (#): a tájékoztató sorok is sima elemek, csak nem csinálnak semmit,
      -- így a showmenu sorszámozása biztosan egyezik
      out[#out + 1] = (last and "<" or "") .. (nd.check and "!" or "") .. clean(nd.label)
      acts[#acts + 1] = nd.fn or function() end
    end
  end
end

local function show(nodes)
  local out, acts = {}, {}
  serialize(nodes, out, acts, false)
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local ch = gfx.showmenu(table.concat(out, "|"))
  if ch > 0 and acts[ch] then acts[ch]() end
end

-- ------------------------------------------------------------------ inputs
TK.MIDI_ALL = 4096 + (63 << 5)        -- all MIDI devices, all channels

local function audio_inputs()
  local n = reaper.GetNumAudioInputs()
  local t = {}
  for i = 0, n - 1 do
    local nm = reaper.GetInputChannelName(i) or ("Input " .. (i + 1))
    t[#t + 1] = nm
  end
  return t
end

local function midi_inputs()
  local t = {}
  for d = 0, (reaper.GetNumMIDIInputs and reaper.GetNumMIDIInputs() or 0) - 1 do
    local ok, nm = reaper.GetMIDIInputName(d, "")
    if ok then t[#t + 1] = { dev = d, name = nm } end
  end
  return t
end

-- decode I_RECINPUT
function TK.decode(v)
  v = math.floor(v or -1)
  if v < 0 then return { kind = "none" } end
  if v & 4096 ~= 0 then
    local ch = v & 31
    local dev = (v >> 5) & 63
    return { kind = "midi", dev = dev, ch = ch }
  end
  local idx = v & 1023
  if v & 2048 ~= 0 then return { kind = "multi", idx = idx } end
  if v & 1024 ~= 0 then return { kind = "stereo", idx = idx } end
  return { kind = "mono", idx = idx }
end

-- short label for the strip button + full description for the tip
function TK.input_label(tr)
  local d = TK.decode(reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT"))
  if d.kind == "none" then return "NO INPUT", "No input" end
  if d.kind == "mono" then
    return "IN " .. (d.idx + 1), "Mono input " .. (d.idx + 1) .. ": " .. (reaper.GetInputChannelName(d.idx) or "")
  end
  if d.kind == "stereo" then
    return "IN " .. (d.idx + 1) .. "/" .. (d.idx + 2),
           "Stereo input " .. (d.idx + 1) .. "/" .. (d.idx + 2) .. ": " .. (reaper.GetInputChannelName(d.idx) or "")
  end
  if d.kind == "multi" then return "IN " .. (d.idx + 1) .. "+", "Multichannel input from " .. (d.idx + 1) end
  local devname = "all devices"
  if d.dev ~= 63 then
    local ok, nm = reaper.GetMIDIInputName(d.dev, ""); devname = ok and nm or ("device " .. d.dev)
  end
  local chs = d.ch == 0 and "all channels" or ("channel " .. d.ch)
  if d.dev == 63 and d.ch == 0 then return "MIDI ALL", "MIDI input: all devices, all channels" end
  return "MIDI " .. (d.ch == 0 and "ALL" or ("CH" .. d.ch)), "MIDI input: " .. devname .. ", " .. chs
end

-- A new audio track starts without monitoring: a microphone near the speakers would howl. Guitar and bass tracks are heard at once
-- (they are played through an amp plug-in); the name decides, or the menu entry.
local function plays_live(name)
  local l = " " .. name:lower() .. " "
  if l:find("drum") or l:find("dob") or l:find("mic") or l:find("mik") or l:find("acoustic") or l:find("akuszt") then return false end
  return l:find("guitar") ~= nil or l:find("gitar") ~= nil or l:find("gitár", 1, true) ~= nil or l:find("gitÁr", 1, true) ~= nil or l:find("%f[%a]gtr%f[%A]") ~= nil or l:find("%f[%a]bass%f[%A]") ~= nil or l:find("basszus") ~= nil
end
TK.plays_live = plays_live

local function set_input(tr, v, midi)
  reaper.Undo_BeginBlock()
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", v)
  if v >= 0 then
    if reaper.GetMediaTrackInfo_Value(tr, "I_RECMON") < 1 and (midi or plays_live(select(2, reaper.GetTrackName(tr)))) then reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1) end
    if midi then reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0) end      -- record: input
  end
  reaper.Undo_EndBlock("Console: set track input", -1)
end

-- the strip's input selector menu
function TK.input_tree(tr)
  local cur = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT"))
  local ins = audio_inputs()
  local function leaf(label, v, midi) return { label = label, check = (v == cur), fn = function() set_input(tr, v, midi) end } end
  local m = { { label = "TRACK INPUT", off = true }, { sep = true }, leaf("No input", -1), { sep = true } }
  if #ins == 0 then
    m[#m + 1] = { label = "No audio inputs (Preferences > Audio > Device)", off = true }
  else
    local mono, st = {}, {}
    for i = 1, #ins do mono[#mono + 1] = leaf(("IN %d  –  %s"):format(i, ins[i]), i - 1) end
    for i = 1, #ins - 1 do st[#st + 1] = leaf(("IN %d/%d  –  %s / %s"):format(i, i + 1, ins[i], ins[i + 1]), 1024 + i - 1) end
    m[#m + 1] = { label = "Mono audio input", sub = mono }
    if #st > 0 then m[#m + 1] = { label = "Stereo audio input", sub = st } end
  end
  local mid = {}
  for _, d in ipairs(midi_inputs()) do
    local chs = { leaf("All channels", 4096 + (d.dev << 5), true) }
    for c = 1, 16 do chs[#chs + 1] = leaf("Channel " .. c, 4096 + (d.dev << 5) + c, true) end
    mid[#mid + 1] = { label = d.name, sub = chs }
  end
  if #mid == 0 then mid[#mid + 1] = { label = "No MIDI inputs enabled (Preferences > MIDI Inputs)", off = true } end
  mid[#mid + 1] = leaf("All MIDI devices – all channels", TK.MIDI_ALL, true)
  m[#m + 1] = { label = "MIDI input", sub = mid }
  local mon = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_RECMON"))
  m[#m + 1] = { sep = true }
  m[#m + 1] = { label = "Input monitoring", check = mon == 1,
                fn = function() reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", mon == 1 and 0 or 1) end }
  m[#m + 1] = { label = "Input monitoring – tape auto-style", check = mon == 2,
                fn = function() reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", mon == 2 and 0 or 2) end }
  return m
end
function TK.input_menu(tr) show(TK.input_tree(tr)) end

-- ------------------------------------------------------------------ instruments
-- every installed instrument
local INST_TYPES = { "VST3i", "VSTi", "CLAPi", "AUi", "LV2i" }
local inst_cache

function TK.instruments()
  -- rebuilt every time the menu opens (a few ms), so newly installed / removed plug-ins show up at once
  inst_cache = nil
  local list = {}
  TK.PL = TK.PL or dofile((debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "plugins_lib.lua")
  if reaper.EnumInstalledFX then
    local i = 0
    while true do
      local ok, name, ident = reaper.EnumInstalledFX(i)
      if not ok then break end
      local typ, rest = name:match("^(%w+):%s*(.+)$")
      if typ and TK.PL.there(name, ident) then
        for _, t in ipairs(INST_TYPES) do
          if typ == t then
            local plug, vendor = rest:match("^(.-)%s*%(([^()]*)%)%s*$")
            list[#list + 1] = { full = name, ident = ident, typ = typ,
                                name = plug or rest, vendor = (vendor and vendor ~= "") and vendor or "Other" }
            break
          end
        end
      end
      i = i + 1
    end
  end
  -- ha ugyanaz a hangszer több formátumban is megvan, a menüben VST3 > VST sorrendben egyszer
  local rank = { VST3i = 1, VSTi = 2, CLAPi = 3, AUi = 4, LV2i = 5 }
  local best = {}
  for _, p in ipairs(list) do
    local k = (p.vendor .. "|" .. p.name):lower()
    if not best[k] or rank[p.typ] < rank[best[k].typ] then best[k] = p end
  end
  local out = {}
  for _, p in pairs(best) do out[#out + 1] = p end
  table.sort(out, function(a, b)
    if a.vendor:lower() ~= b.vendor:lower() then return a.vendor:lower() < b.vendor:lower() end
    return a.name:lower() < b.name:lower()
  end)
  inst_cache = out
  return out
end

local function recent_get()
  local s = reaper.GetExtState("Console", "recent_inst")
  local t = {}
  for f in s:gmatch("[^\n]+") do t[#t + 1] = f end
  return t
end

local function recent_push(full)
  local t = { full }
  for _, f in ipairs(recent_get()) do if f ~= full and #t < 8 then t[#t + 1] = f end end
  reaper.SetExtState("Console", "recent_inst", table.concat(t, "\n"), true)
end

-- ------------------------------------------------------------------ adding tracks
local function count_named(prefix)
  local n = 0
  for i = 0, reaper.CountTracks(0) - 1 do
    local _, nm = reaper.GetTrackName(reaper.GetTrack(0, i))
    if nm:sub(1, #prefix) == prefix then n = n + 1 end
  end
  return n
end

local function ask_name(default, kind)
  local mx, my = reaper.GetMousePosition()      -- the naming dialog opens where the track was added (the Engine moves it)
  reaper.SetExtState("Console", "dlg_place", "Console – new " .. kind .. " track" .. "\t" .. math.floor(mx) .. "\t" .. math.floor(my) .. "\t" .. reaper.time_precise(), false)
  local ok, s = reaper.GetUserInputs("Console – new " .. kind .. " track", 1,
    "Track name (Vocal / Guitar / Bass / Drums / Synth / Keys … sets colour and preset),extrawidth=160", default)
  if not ok then return nil end
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  return s ~= "" and s or default
end

-- új sáv a kijelölt sáv után (a REAPER saját "Insert new track" parancsával, ami a foldereket is kezeli)
local function new_track(name)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)   -- a Console-ból: nem a TCP-zár
  reaper.Main_OnCommand(40001, 0)
  local tr = reaper.GetSelectedTrack(0, 0)
  if not tr then
    reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(reaper.CountTracks(0), true)
    tr = reaper.GetTrack(0, reaper.CountTracks(0) - 1)
  end
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name, true)
  return tr
end

-- the input of a new audio track: the one in use, i.e. that of the selected track, else of the last audio track, else input 1.
-- Tracks fed by another track (drum outputs, buses) do not count.
function TK.next_input(stereo)
  local n = reaper.GetNumAudioInputs()
  local function of(tr)
    if not tr or reaper.GetTrackNumSends(tr, -1) > 0 or reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") == 1 then return end
    local ri = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT"))
    if ri < 0 or ri & 4096 ~= 0 then return end
    local c = ri & 1023
    if stereo and ri & 1024 == 0 then c = c - c % 2 end                -- a mono input: the pair it belongs to
    if c + (stereo and 2 or 1) <= n then return c end                  -- an input this sound card has
  end
  local c = of(reaper.GetSelectedTrack(0, 0))
  for i = reaper.CountTracks(0) - 1, 0, -1 do if c then break end; c = of(reaper.GetTrack(0, i)) end
  return c or 0
end
function TK.add_audio(stereo, input_idx, live)
  local kind = live and "Guitar" or stereo and "Stereo" or "Mono"
  local name = ask_name(kind .. " " .. (count_named(kind) + 1), live and "guitar / bass" or stereo and "stereo audio" or "mono audio")
  if not name then return end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = new_track(name)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", (stereo and 1024 or 0) + (input_idx or 0))
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", (live or plays_live(name)) and 1 or 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: add " .. (stereo and "stereo" or "mono") .. " audio track", -1)
  reaper.TrackList_AdjustWindows(false)
  return tr
end

-- a bass from the guitar: an audio track on the input in
-- use, armed and monitored, OCT on. The guitar is recorded as it is; when the recording stops it sounds an octave lower.
function TK.add_guitar_bass(input_idx)
  local n = count_named("Bass from guitar")
  local name = ask_name("Bass from guitar" .. (n > 0 and (" " .. (n + 1)) or ""), "guitar → bass")
  if not name then return end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = new_track(name)
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleOct", "1", true)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", input_idx or 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: add guitar → bass track", -1)
  reaper.TrackList_AdjustWindows(false)
  return tr
end

-- alapnév: a kategória-szó elöl, hogy a Console a hozzá illő színt és presetet adja
local function inst_default_name(p)
  local l = (p.name .. " " .. p.vendor):lower()
  if l:find("drum") or l:find("kit") or l:find("percuss") or l:find("superior") or l:find("ssd")
     or l:find("bfd") or l:find("ezdrummer") or l:find("groove") or l:find("beat") then
    return "Drums – " .. p.name
  end
  if l:find("bass") or l:find("trilian") then return "Bass – " .. p.name end
  return "Synth – " .. p.name
end

-- MULTICSATORNÁS HANGSZER: folder (busz) + a hangszer sávja (Out 1/2) + egy-egy sáv minden további
-- sztereó kimenetnek (Out 3/4, 5/6, …), mindegyik a hangszer sávjáról kapja a jelét (post-FX, pre-fader).
-- A folder a Console-ban group buszként működik (busz-kompresszor, EQ).
function TK.make_multichannel(tr, fx, pairs, name)
  pairs = math.max(2, math.min(32, math.floor(pairs)))
  local nch = pairs * 2
  local p = math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) - 1
  local d0 = reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH")
  -- csatornák és a plugin kimeneti pinjei: pin k -> csatorna k
  reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", nch)
  for k = 0, nch - 1 do
    local lo, hi = 0, 0
    if k < 32 then lo = 1 << k else hi = 1 << (k - 32) end
    reaper.TrackFX_SetPinMappings(tr, fx, 1, k, lo, hi)
  end
  -- a hangszer sávja csak az 1/2-t küldi a folderbe
  reaper.SetMediaTrackInfo_Value(tr, "C_MAINSEND_NCH", 2)
  reaper.SetMediaTrackInfo_Value(tr, "C_MAINSEND_OFFS", 0)
  -- folder a hangszer elé
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(p, true)
  local folder = reaper.GetTrack(0, p)
  reaper.GetSetMediaTrackInfo_String(folder, "P_NAME", name, true)
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name .. " Out 1/2", true)
  local last = tr
  for k = 2, pairs do
    local idx = p + k   -- folder (p), hangszer (p+1), kimenetek (p+2 …)
    reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, true)
    local ot = reaper.GetTrack(0, idx)
    reaper.GetSetMediaTrackInfo_String(ot, "P_NAME", string.format("%s Out %d/%d", name, k * 2 - 1, k * 2), true)
    reaper.SetMediaTrackInfo_Value(ot, "I_RECARM", 0)
    local si = reaper.CreateTrackSend(tr, ot)
    if si >= 0 then
      reaper.SetTrackSendInfo_Value(tr, 0, si, "I_SRCCHAN", (k - 1) * 2)   -- sztereó pár
      reaper.SetTrackSendInfo_Value(tr, 0, si, "I_DSTCHAN", 0)
      reaper.SetTrackSendInfo_Value(tr, 0, si, "I_SENDMODE", 3)            -- post-FX, pre-fader
      reaper.SetTrackSendInfo_Value(tr, 0, si, "D_VOL", 1)
    end
    last = ot
  end
  reaper.SetMediaTrackInfo_Value(folder, "I_FOLDERDEPTH", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
  reaper.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", d0 - 1)
  return folder
end

-- üres, egy ütemes MIDI item az új MIDI / hangszersávra, a szerkesztőkurzor ütemének elején
-- (dupla kattintással rögtön szerkeszthető: piano roll vagy step sequencer)
function TK.empty_bar(tr, name)
  local cur = reaper.GetCursorPosition()
  local _, meas = reaper.TimeMap2_timeToBeats(0, cur)
  meas = math.floor(meas or 0)
  local t0 = reaper.TimeMap2_beatsToTime(0, 0, meas)
  local t1 = reaper.TimeMap2_beatsToTime(0, 0, meas + 1)
  if not t1 or t1 <= t0 then return nil end
  local it = reaper.CreateNewMIDIItemInProj(tr, t0, t1, false)
  local tk = it and reaper.GetActiveTake(it)
  if tk and name then reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", name, true) end
  return it
end

-- opts.guitar_input: a mono audio input – the guitar plays the instrument through IYLAV Guitar to MIDI
function TK.add_instrument(p, opts)
  opts = opts or {}
  local gtr = opts.guitar_input ~= nil
  local name = ask_name(inst_default_name(p), gtr and "guitar → instrument" or "instrument")
  if not name then return end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = new_track(name)
  -- a hangszer a lánc elejére kerül; a Channel Stripet az Engine utána teszi
  local fx = reaper.TrackFX_AddByName(tr, p.full, false, -1000)
  if fx < 0 and p.ident and p.ident ~= "" then fx = reaper.TrackFX_AddByName(tr, p.ident, false, -1000) end
  if gtr then
    -- the guitar converter in front of the instrument; recording keeps the MIDI it plays (record: MIDI output)
    local g = reaper.TrackFX_AddByName(tr, "JS:Flow_GuitarToMIDI.jsfx", false, -1000)
    if g < 0 then g = reaper.TrackFX_AddByName(tr, "IYLAV – Guitar to MIDI", false, -1000) end
    if g >= 0 and fx >= 0 then fx = fx + 1 end
    if g >= 0 and opts.part then
      -- split: this track plays only its part (Part = slider 11, split point = slider 12)
      reaper.TrackFX_SetParam(tr, g, 10, opts.part)
      reaper.TrackFX_SetParam(tr, g, 11, opts.split or 52)
    end
    reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", opts.guitar_input)
    reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
    reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 4)
  else
    reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", TK.MIDI_ALL)
    reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
    reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  end
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)   -- kijelölve azonnal játszható a billentyűzetről
  -- több kimenetes hangszer: megkérdezzük, kell-e multicsatornás változat
  local multi = false
  if fx >= 0 and reaper.TrackFX_GetIOSize then
    local _, _, outs = reaper.TrackFX_GetIOSize(tr, fx)
    outs = tonumber(outs) or 2
    if outs > 2 then
      local pairs = math.floor(outs / 2)
      reaper.PreventUIRefresh(-1)
      local r = reaper.MB(p.name .. " has " .. outs .. " outputs (" .. pairs .. " stereo pairs).\n\n"
        .. "Open it as a MULTICHANNEL instrument?\n\n"
        .. "Yes: a folder (group bus) with one track per stereo output – e.g. kick, snare, toms,\n"
        .. "overheads on their own channel strips. The instrument track keeps Out 1/2 and the MIDI input.\n"
        .. "No: a normal stereo instrument track.", "Console – multichannel instrument", 3)
      reaper.PreventUIRefresh(1)
      if r == 2 then   -- Cancel: a sáv marad, sima sztereó
      elseif r == 6 then
        local def = math.min(pairs, 8)
        local ok, txt = reaper.GetUserInputs("Console – multichannel instrument", 1,
          "Stereo outputs to create (2–" .. math.min(pairs, 32) .. "):,extrawidth=40", tostring(def))
        local n = ok and tonumber(txt) or nil
        if n and n >= 2 then
          TK.make_multichannel(tr, fx, math.min(n, pairs), name)
          multi = true
        end
      end
    end
  end
  if not gtr then TK.empty_bar(tr, name) end
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: add " .. (multi and "multichannel " or "") .. "instrument track (" .. p.name .. ")", -1)
  reaper.TrackList_AdjustWindows(false)
  if fx >= 0 then
    recent_push(p.full)
    reaper.TrackFX_Show(tr, fx, 3)             -- a hangszer ablaka nyíljon meg
  else
    reaper.MB("Could not load " .. p.full .. ".\nThe track was created without an instrument.", "Console", 0)
  end
  return tr
end

local function add_empty_midi()
  local name = ask_name("MIDI " .. (count_named("MIDI") + 1), "MIDI")
  if not name then return end
  reaper.Undo_BeginBlock()
  local tr = new_track(name)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", TK.MIDI_ALL)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  TK.empty_bar(tr, name)
  reaper.Undo_EndBlock("Console: add MIDI track", -1)
end

-- ------------------------------------------------------------------ external MIDI device
-- a MIDI track that plays a hardware synth: output = the chosen MIDI output (I_MIDIHWOUT: low 5 bits = channel,
-- 0 = all; next 5 bits = device index), input = all MIDI inputs, armed with monitoring; optionally an audio
-- return track for the device's sound
local function add_ext_midi(dev, devname, ch)
  local name = ask_name(devname, "MIDI device")
  if not name then return end
  local ret
  if reaper.MB("Add an audio return track for " .. devname .. "?\n\n"
      .. "Yes: you choose the audio input the device's output is plugged into; you hear it on the Console.\n"
      .. "No: MIDI track only.", "Console – external MIDI device", 4) == 6 then
    local ins = audio_inputs()
    local nodes = { { label = "Audio return – input of " .. devname, off = true }, { sep = true } }
    for i = 1, #ins do nodes[#nodes + 1] = { label = ("Mono  –  input %d  –  %s"):format(i, ins[i]), fn = function() ret = { false, i - 1 } end } end
    for i = 1, #ins - 1 do nodes[#nodes + 1] = { label = ("Stereo  –  input %d/%d  –  %s / %s"):format(i, i + 1, ins[i], ins[i + 1]), fn = function() ret = { true, i - 1 } end } end
    if #ins == 0 then nodes[#nodes + 1] = { label = "No audio inputs", off = true } end
    show(nodes)
  end
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local tr = new_track(name)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", TK.MIDI_ALL)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_MIDIHWOUT", (dev << 5) | ch)
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)          -- no audio of its own: nothing to the master
  TK.empty_bar(tr, name)
  if ret then
    local rt = new_track(name .. " (audio)")
    local inp = ret[2] | (ret[1] and 1024 or 0)
    reaper.SetMediaTrackInfo_Value(rt, "I_RECINPUT", inp)
    reaper.SetMediaTrackInfo_Value(rt, "I_RECMON", 1)
    reaper.SetMediaTrackInfo_Value(rt, "I_RECARM", 1)      -- (in this order: a change of the arm switches the option off)
    reaper.SetMediaTrackInfo_Value(rt, "B_AUTO_RECARM", reaper.GetExtState("Console", "auto_arm") ~= "0" and 1 or 0)
  end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: add external MIDI device track (" .. devname .. ")", -1)
  reaper.TrackList_AdjustWindows(false)
end

function TK.ext_midi_tree()
  local out = {}
  for i = 0, (reaper.GetMaxMidiOutputs and reaper.GetMaxMidiOutputs() or 0) - 1 do
    local ok, nm = reaper.GetMIDIOutputName(i, "")
    if ok and nm ~= "" then
      local sub = { { label = "All channels", fn = function() add_ext_midi(i, nm, 0) end }, { sep = true } }
      for c = 1, 16 do sub[#sub + 1] = { label = "Channel " .. c, fn = function() add_ext_midi(i, nm, c) end } end
      out[#out + 1] = { label = nm, sub = sub }
    end
  end
  if #out == 0 then out[1] = { label = "No MIDI outputs enabled (Preferences > Audio > MIDI Devices)", off = true } end
  return out
end

-- ------------------------------------------------------------------ several tracks at once (window: "IYLAV - New tracks.lua")
-- A row: { n = how many, kind = "mono" | "stereo" | "guitar" | "midi" | "inst", name = text or nil, inp = first input (0 = input 1),
-- step = true: every track the next input (else all on the same one), inst = { full, ident, name, param, value, ext, track = track name } }
TK.show = show
TK.MAX_ROW = 64
local ROW_NAME = { mono = "Mono", stereo = "Stereo", guitar = "Guitar", midi = "MIDI" }

-- the names the row's tracks get; taken = names in use (the project's and those of the rows before), filled further here
function TK.row_names(row, taken)
  local own = row.name and row.name ~= ""
  local base = own and row.name or row.kind == "inst" and (row.inst and (row.inst.track or inst_default_name(row.inst)) or "Synth") or ROW_NAME[row.kind]
  local out = {}
  if row.n == 1 and (own or row.kind == "inst" and not taken[base]) then out[1] = base; taken[base] = true return out end
  local k = 1
  local b, num = base:match("^(.-)%s+(%d%d?)$")              -- "Tom 1" x 3 = Tom 1, Tom 2, Tom 3
  if b and b ~= "" and own then base, k = b, tonumber(num) end
  while #out < row.n do
    local nm = base .. " " .. k
    if not taken[nm] then taken[nm] = true; out[#out + 1] = nm end
    k = k + 1
  end
  return out
end
function TK.names_in_use()
  local t = {}
  for i = 0, reaper.CountTracks(0) - 1 do t[select(2, reaper.GetTrackName(reaper.GetTrack(0, i)))] = true end
  return t
end

-- the inputs of the row's audio tracks: first channel (from 0), or false where the sound card has no more inputs
function TK.row_inputs(row)
  local w, have, out = row.kind == "stereo" and 2 or 1, reaper.GetNumAudioInputs(), {}
  for i = 1, row.n do
    local c = (row.inp or 0) + (row.step and (i - 1) * w or 0)
    out[i] = (not row.step or c + w <= have) and c or false
  end
  return out
end

-- adds the tracks of every row after the selected track, in this order, as one undo step. No track is armed by this (several armed at once
-- would sound or record together): with AUTO REC on the first new one is selected and armed, the others when they are selected.
-- Returns the tracks and the names of the instruments that could not be loaded.
function TK.add_rows(rows)
  local list, failed, taken = {}, {}, TK.names_in_use()
  local auto = reaper.GetExtState("Console", "auto_arm") ~= "0"
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local good, err = xpcall(function()
    for _, row in ipairs(rows) do
      local names, ins = TK.row_names(row, taken), TK.row_inputs(row)
      local midi = row.kind == "midi" or row.kind == "inst"
      for i = 1, row.n do
        local tr = new_track(names[i])
        list[#list + 1] = tr
        if row.kind == "inst" and row.inst then
          local p = row.inst
          local fx = reaper.TrackFX_AddByName(tr, p.full, false, -1000)
          if fx < 0 and p.ident and p.ident ~= "" then fx = reaper.TrackFX_AddByName(tr, p.ident, false, -1000) end
          if fx < 0 then failed[#failed + 1] = names[i]
          elseif p.param then reaper.TrackFX_SetParam(tr, fx, p.param, p.value) end
          for k, v in pairs(p.ext or {}) do reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. k, v, true) end
        end
        local inp = midi and TK.MIDI_ALL or ins[i] and ins[i] + (row.kind == "stereo" and 1024 or 0) or -1
        reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", inp)
        reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", (midi or row.kind == "guitar" or plays_live(names[i])) and 1 or 0)
        reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", 0)
        reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 0)      -- (in this order: a change of the arm switches the option off)
        reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", auto and inp >= 0 and 1 or 0)
        if midi then TK.empty_bar(tr, names[i]) end
      end
    end
    if list[1] then
      reaper.SetOnlyTrackSelected(list[1])
      if auto and reaper.GetPlayState() & 4 == 0 and reaper.GetMediaTrackInfo_Value(list[1], "I_RECINPUT") >= 0 then      -- (not into a running recording)
        reaper.SetMediaTrackInfo_Value(list[1], "I_RECARM", 1); reaper.SetMediaTrackInfo_Value(list[1], "B_AUTO_RECARM", 1)
      end
    end
  end, debug.traceback)
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: add " .. #list .. " tracks", -1)
  reaper.TrackList_AdjustWindows(false)
  if not good then error(err, 0) end
  return list, failed
end

function TK.tell_failed(failed)
  if #failed == 0 then return end
  local ok, LG = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "lang_lib.lua")
  reaper.MB((ok and LG.lang() == "hu" and "Ezeken a sávokon nem töltődött be a hangszer (a sáv hangszer nélkül megvan):\n\n"
    or "The instrument could not be loaded on these tracks (the tracks are there without it):\n\n") .. table.concat(failed, "\n"), "IYLAV – New tracks", 0)
end
-- The Console Engine makes the tracks (ExtState Console / add_rows), because it also puts the strips and colours on them: only so is all of it
-- one undo step. When it does not take the list within 1.5 s (not running), the tracks are made here. done = called afterwards
function TK.pack_rows(rows)
  local out = {}
  for _, r in ipairs(rows) do
    local p, ext = r.kind == "inst" and r.inst or {}, {}
    for k, v in pairs(p.ext or {}) do ext[#ext + 1] = k .. "=" .. v end
    local f = { r.n, r.kind, r.name or "", r.inp or 0, r.step and 1 or 0, p.full or "", p.ident or "", p.name or "", p.vendor or "", p.track or "", p.param or "", p.value or "", table.concat(ext, ",") }
    for i = 1, #f do f[i] = tostring(f[i]):gsub("[\t\n]", " ") end
    out[#out + 1] = table.concat(f, "\t")
  end
  return table.concat(out, "\n")
end
function TK.unpack_rows(s)
  local rows = {}
  for l in s:gmatch("[^\n]+") do
    local f = {}
    for v in (l .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
    local r = { n = math.max(1, math.min(TK.MAX_ROW, math.floor(tonumber(f[1]) or 1))), kind = f[2], name = f[3] ~= "" and f[3] or nil, inp = math.floor(tonumber(f[4]) or 0), step = f[5] == "1" }
    if f[6] ~= "" then
      r.inst = { full = f[6], ident = f[7], name = f[8], vendor = f[9], track = f[10] ~= "" and f[10] or nil, param = math.tointeger(tonumber(f[11])), value = tonumber(f[12]), ext = {} }
      for k, v in f[13]:gmatch("([^=,]+)=([^,]*)") do r.inst.ext[k] = v end
    end
    rows[#rows + 1] = r
  end
  return rows
end
function TK.request_rows(rows, done)
  reaper.SetExtState("Console", "add_rows", TK.pack_rows(rows), false)
  local t0 = reaper.time_precise()
  local function wait()
    if reaper.GetExtState("Console", "add_rows") == "" then if done then done() end return end
    if reaper.time_precise() - t0 < 1.5 then reaper.defer(wait) return end
    reaper.DeleteExtState("Console", "add_rows", false)
    local _, failed = TK.add_rows(rows)
    TK.tell_failed(failed)
    if done then done() end
  end
  wait()
end

function TK.open_rows()
  local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local id = reaper.AddRemoveReaScript(true, 0, d .. "IYLAV - New tracks.lua", true)
  if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
end

-- "+ TRACK" menu: first the kind, then the input or the instrument
function TK.add_tree()
  local ins = audio_inputs()
  local mono, st = {}, {}
  for i = 1, #ins do
    mono[#mono + 1] = { label = ("Input %d  –  %s"):format(i, ins[i]), fn = function() TK.add_audio(false, i - 1) end }
  end
  for i = 1, #ins - 1 do
    st[#st + 1] = { label = ("Input %d/%d  –  %s / %s"):format(i, i + 1, ins[i], ins[i + 1]),
                    fn = function() TK.add_audio(true, i - 1) end }
  end
  if #mono == 0 then mono[1] = { label = "No audio inputs", off = true } end
  if #st == 0 then st[1] = { label = "Needs at least two audio inputs", off = true } end

  local midi = {}
  -- IYLAV – Drum Sampler first
  do
    local tdir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
    local ok, D = pcall(dofile, tdir .. "drum_sampler_lib.lua")
    if ok and D and D.add then
      local ds = {
        { label = "Single – one stereo track", fn = function() D.add(false) end },
        { label = "Multi – one track per mic (kick, snare, toms, hi-hat, ride, overheads, room)", fn = function() D.add(true) end },
        { sep = true },
      }
      for k = 0, #D.KITS do
        local K = D.KITS[k]
        if D.kit_ok(k) then ds[#ds + 1] = { label = K.name .. " – installed", off = true }
        elseif D.downloading(k) then ds[#ds + 1] = { label = K.name .. (K.import and " – importing…" or " – downloading…"), off = true }
        elseif K.import then ds[#ds + 1] = { label = "Import the kit: " .. K.name .. " (your own download)", fn = function() D.download(true, k) end }
        else ds[#ds + 1] = { label = "Download the kit: " .. K.name .. " (" .. K.dl .. ")", fn = function() D.download(true, k) end } end
      end
      midi[#midi + 1] = { label = "IYLAV – Drum Sampler (natural kits, GM)", sub = ds }
      midi[#midi + 1] = { sep = true }
    end
  end
  -- IYLAV's own instruments (plugin_registry.lua, inst = true), only when the JSFX file is installed
  do
    local tdir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
    local okR, R = pcall(dofile, tdir .. "plugin_registry.lua")
    local okD, D = pcall(dofile, tdir .. "drum_sampler_lib.lua")
    local n0 = #midi
    for _, e in ipairs(okR and R and R.LIST or {}) do
      if e.inst and e.js and e.js ~= "Flow_DrumSampler.jsfx"          -- the Drum Sampler has its own entry above
        and reaper.file_exists(reaper.GetResourcePath() .. "/Effects/" .. e.js) then
        if e.js == "Flow_Keys.jsfx" and okD and D.add_keys then
          midi[#midi + 1] = { label = "IYLAV – Keys", sub = {
            { label = "Grand piano", fn = function() D.add_keys(0) end },
            { label = "Electric piano", fn = function() D.add_keys(1) end },
            { label = "Organ", fn = function() D.add_keys(2) end },
            { label = "Clav", fn = function() D.add_keys(3) end } } }
        elseif e.js == "Flow_BassGuitar.jsfx" and okD and D.add_bass then
          midi[#midi + 1] = { label = "IYLAV – Bass", sub = {
            { label = "Dark – five strings, round and deep", fn = function() D.add_bass(0) end },
            { label = "Growl – four strings, open and growling", fn = function() D.add_bass(1) end } } }
        else
          local p = { full = "JS:" .. e.js, name = e.label, vendor = "IYLAV" }
          midi[#midi + 1] = { label = e.label, fn = function() TK.add_instrument(p) end }
        end
      end
    end
    if #midi > n0 then midi[#midi + 1] = { sep = true } end
  end
  local list = TK.instruments()
  local by_full = {}
  for _, p in ipairs(list) do by_full[p.full] = p end
  local rec = {}
  for _, f in ipairs(recent_get()) do
    local p = by_full[f]
    if p then rec[#rec + 1] = { label = p.name .. "  (" .. p.vendor .. ")", fn = function() TK.add_instrument(p) end } end
  end
  if #rec > 0 then midi[#midi + 1] = { label = "Recent", sub = rec }; midi[#midi + 1] = { sep = true } end
  if #list == 0 then
    midi[#midi + 1] = { label = "No REAPER instruments found (rescan in Preferences > Plug-ins)", off = true }
  elseif #list <= 25 then
    for _, p in ipairs(list) do
      midi[#midi + 1] = { label = p.name .. "  (" .. p.vendor .. ")", fn = function() TK.add_instrument(p) end }
    end
  else
    local groups, order = {}, {}
    for _, p in ipairs(list) do
      if not groups[p.vendor] then groups[p.vendor] = {}; order[#order + 1] = p.vendor end
      table.insert(groups[p.vendor], { label = p.name, fn = function() TK.add_instrument(p) end })
    end
    for _, v in ipairs(order) do midi[#midi + 1] = { label = v .. "  (" .. #groups[v] .. ")", sub = groups[v] } end
  end
  midi[#midi + 1] = { sep = true }
  midi[#midi + 1] = { label = "Empty MIDI track (no instrument)", fn = add_empty_midi }
  midi[#midi + 1] = { label = "External MIDI device (hardware synth / sound module)", sub = TK.ext_midi_tree() }

  -- no submenus for audio: the input in use (TK.next_input); change it on the strip
  local gtr_list = {}
  for _, p in ipairs(list) do gtr_list[#gtr_list + 1] = { label = p.name .. "  (" .. p.vendor .. ")", fn = function() TK.add_instrument(p, { guitar_input = TK.next_input(false) }) end } end
  if #list == 0 then gtr_list[1] = { label = "No instruments found", off = true } end
  return {
    { label = "ADD TRACK – what kind?", off = true }, { sep = true },
    { label = "Guitar / bass track   (you hear yourself at once)", fn = function() TK.add_audio(false, TK.next_input(false), true) end },
    { label = "Mono audio track   (vocal, one mic – press MON to hear it)", fn = function() TK.add_audio(false, TK.next_input(false)) end },
    { label = "Stereo audio track   (a mixer or outboard gear, L / R)", fn = function() TK.add_audio(true, TK.next_input(true)) end },
    { label = "Guitar → bass   (sounds one octave lower after recording)", fn = function() TK.add_guitar_bass(TK.next_input(false)) end },
    { sep = true },
    { label = "MIDI track   (software instrument)", sub = midi, instruments = true },
    { label = "Guitar → software instrument   (play a synth from the guitar)", sub = gtr_list, instruments = true },
    { sep = true },
    { label = "Several tracks at once…", fn = TK.open_rows },
  }
end
function TK.add_menu() show(TK.add_tree()) end

return TK
