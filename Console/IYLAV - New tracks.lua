-- IYLAV – New tracks: several tracks in one go. Every row is one kind of track: how many, what kind, what name, which input.
-- Opened from + TRACK > Several tracks at once… . The tracks themselves are made by TK.add_rows (track_lib.lua) in the Console Engine, as one undo step.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local W = dofile(dir .. "win_lib.lua")
local TK = dofile(dir .. "track_lib.lua")
local H = W.H
local TITLE = "IYLAV – New tracks"
local MAXROWS = 6
local X = { n = 24, kind = 152, name = 668, inp = 880, del = 1072 }
local ROWS

local function row() return { n = 1, kind = "mono", inp = TK.next_input(false) } end
ROWS = { row() }; ROWS[1].n = 2

local function total() local t = 0; for _, r in ipairs(ROWS) do t = t + r.n end return t end
-- an instrument row needs an instrument
local function missing() for _, r in ipairs(ROWS) do if r.kind == "inst" and not r.inst then return true end end return false end

local function names_text(r, taken)
  local t = TK.row_names(r, taken)
  if #t == 1 then return t[1] end
  return t[1] .. (#t == 2 and ", " or " … ") .. (t[#t]:match("(%d+)$") or t[#t])
end
local function input_text(r)
  if r.kind == "midi" then return H("MIDI, all", "MIDI, mind"), true end
  if r.kind == "inst" then return r.inst and r.inst.name or H("choose…", "válassz…") end
  local st, t = r.kind == "stereo", TK.row_inputs(r)
  local last, none = nil, 0
  for _, c in ipairs(t) do if c then last = c else none = none + 1 end end
  local a = t[1]
  if not a then return H("no input", "nincs bemenet") end
  if not r.step or r.n == 1 then return "IN " .. (a + 1) .. (st and "/" .. (a + 2) or "") .. (r.n > 1 and H("  (all)", "  (mind)") or "") end
  local s = "IN " .. (a + 1) .. " – " .. (last + (st and 2 or 1))
  return none > 0 and s .. H(", " .. none .. " none", ", " .. none .. " nincs") or s
end

-- one line to type in; the Engine puts the dialog where the mouse is (its title must not be that of this window)
local function ask(title, label, v)
  local x, y = reaper.GetMousePosition()
  reaper.SetExtState("Console", "dlg_place", title .. "\t" .. math.floor(x) .. "\t" .. math.floor(y) .. "\t" .. reaper.time_precise(), false)
  local ok, s = reaper.GetUserInputs(title, 1, label .. ",extrawidth=160", v)
  return ok and s:gsub("^%s+", ""):gsub("%s+$", "") or nil
end
local function ask_count(r)
  local v = tonumber(ask(H("IYLAV – how many tracks", "IYLAV – hány sáv"), "1 – " .. TK.MAX_ROW, tostring(r.n)) or "")
  if v then r.n = math.max(1, math.min(TK.MAX_ROW, math.floor(v))) end
end
local function ask_name(r)
  local s = ask(H("IYLAV – track name", "IYLAV – sávnév"), H("Name", "Név"), r.name or "")
  if s then r.name = s ~= "" and s or nil end
end
local function input_menu(r)
  local have, st = reaper.GetNumAudioInputs(), r.kind == "stereo"
  local w = st and 2 or 1
  local same, step = {}, {}
  for c = 0, have - w do
    local nm = st and ("IN %d/%d  –  %s / %s"):format(c + 1, c + 2, reaper.GetInputChannelName(c) or "", reaper.GetInputChannelName(c + 1) or "")
      or ("IN %d  –  %s"):format(c + 1, reaper.GetInputChannelName(c) or "")
    same[#same + 1] = { label = nm, check = not r.step and r.inp == c, fn = function() r.inp, r.step = c, false end }
    step[#step + 1] = { label = nm, check = r.step and r.inp == c, fn = function() r.inp, r.step = c, true end }
  end
  if #same == 0 then TK.show({ { label = H("No audio inputs (Preferences > Audio > Device)", "Nincs hangbemenet (Preferences > Audio > Device)"), off = true } }) return end
  if r.n == 1 then TK.show(same) return end
  TK.show({ { label = H("All on the same input", "Mind ugyanazon a bemeneten"), sub = same },
    { label = H("One after the other, starting with", "Sorban egymás után, ettől kezdve"), sub = step } })
end

local D
local function inst_menu(r)
  local function pick(p) return function() r.inst = p end end
  local m = {}
  local okD, lib = pcall(dofile, dir .. "drum_sampler_lib.lua")
  D = okD and lib or nil
  local function own(js) return D and reaper.file_exists(reaper.GetResourcePath() .. "/Effects/" .. js) end
  if own("Flow_DrumSampler.jsfx") then
    m[#m + 1] = { label = "IYLAV – Drum Sampler", fn = pick({ full = D.FX, name = "Drum Sampler", track = "Drums", vendor = "IYLAV", param = 0, value = 0, dl = 0,
      ext = { FlowDrumPersp = "0", FlowDrumPre = "0", FlowDrumMode = "0", FlowDrumWant = "0" } }) }
  end
  if own("Flow_Keys.jsfx") then
    local s = {}
    for i, n in ipairs({ "Grand piano", "Electric piano", "Organ", "Clav" }) do
      s[i] = { label = H(n, ({ "Zongora", "Elektromos zongora", "Orgona", "Clav" })[i]), fn = pick({ full = D.KEYS_FX, name = n, track = ({ "Piano", "E-Piano", "Organ", "Clav" })[i], vendor = "IYLAV", param = 0, value = i - 1, dl = i <= 2 and 20 or nil }) }
    end
    m[#m + 1] = { label = "IYLAV – Keys", sub = s }
  end
  if own("Flow_BassGuitar.jsfx") then
    local s = {}
    for i, n in ipairs({ "Dark", "Growl" }) do s[i] = { label = n, fn = pick({ full = D.BASS_FX, name = "Bass " .. n, track = "Bass", vendor = "IYLAV", param = 11, value = i - 1, dl = 20 + i }) } end
    m[#m + 1] = { label = "IYLAV – Bass", sub = s }
  end
  if #m > 0 then m[#m + 1] = { sep = true } end
  local by, order = {}, {}
  for _, p in ipairs(TK.instruments()) do
    if not by[p.vendor] then by[p.vendor] = {}; order[#order + 1] = p.vendor end
    table.insert(by[p.vendor], { label = p.name, fn = pick(p) })
  end
  for _, v in ipairs(order) do m[#m + 1] = { label = v .. "  (" .. #by[v] .. ")", sub = by[v] } end
  if #order == 0 then m[#m + 1] = { label = H("No other instruments found", "Nincs más hangszer"), off = true } end
  TK.show(m)
end

local function create()
  if missing() then return end
  W.done(function()
    TK.request_rows(ROWS, function()
      local seen = {}
      for _, r in ipairs(ROWS) do                     -- samples that are not on this computer yet: the same question as at a single track
        local k = r.kind == "inst" and r.inst.dl
        if k and D and not seen[k] then seen[k] = true; D.download(true, k) end
      end
    end)
  end)
end

-- a red display field that is pressed like a key
local function field(U, x, y, w, h, t, al, tip, dead)
  U.well(x, y, w, h)
  local hot = U.over(x, y, w, h)
  if hot and not dead then U.LK.raw_set(1, 1, 1, 0.05); U.box(x, y, w, h) end
  U.tip(x, y, w, h, tip)
  U.col(dead and U.LDIM or U.LCD); U.font(17, true); U.text(t, x + 9, y + 7.5, al or 0, w - 18)
  local _, _, _, press = U.mouse()
  return hot and press and not dead
end

local function draw(U)
  U.title(H("HOW MANY", "DARAB"), X.n, 62, 112); U.title(H("KIND", "FAJTA"), X.kind, 62, 500)
  U.title(H("NAME", "NÉV"), X.name, 62, 200); U.title(H("INPUT / INSTRUMENT", "BEMENET / HANGSZER"), X.inp, 62, 224)
  local taken, del = TK.names_in_use(), nil
  for i, r in ipairs(ROWS) do
    local y = 96 + (i - 1) * 44
    local tn = { H("HOW MANY", "DARAB"), H("Click the number to type it, or turn the mouse wheel over it (1 – 64).", "Kattints a számra és írd be, vagy görgess fölötte (1 – 64).") }
    if U.key(X.n, y, 32, 34, "–", false, tn, r.n <= 1) then r.n = r.n - 1 end
    if field(U, X.n + 34, y, 44, 34, tostring(r.n), 1, tn) then W.after = function() ask_count(r) end end
    if U.key(X.n + 80, y, 32, 34, "+", false, tn, r.n >= TK.MAX_ROW) then r.n = r.n + 1 end
    local k, kx = nil, X.kind
    local tk = { H("KIND", "FAJTA"), H("MONO: vocal, one microphone. STEREO: a mixer or outboard gear, L / R.", "MONO: ének, egy mikrofon. SZTEREÓ: keverő vagy külső eszköz, bal / jobb."),
        H("GUITAR: guitar or bass – monitoring is on, you hear yourself. The other audio tracks start without it.", "GITÁR: gitár vagy basszus – a monitorozás be van kapcsolva, hallod magad. A többi hangsáv enélkül indul."),
        H("MIDI: an empty MIDI track. INSTRUMENT: a MIDI track with a software instrument.", "MIDI: üres MIDI-sáv. HANGSZER: MIDI-sáv szoftverhangszerrel.") }
    for _, e in ipairs({ { "mono", "MONO", 92 }, { "stereo", H("STEREO", "SZTEREÓ"), 92 }, { "guitar", H("GUITAR", "GITÁR"), 92 }, { "midi", "MIDI", 92 }, { "inst", H("INSTRUMENT", "HANGSZER"), 116 } }) do
      if U.key(kx, y, e[3], 34, e[2], e[1] == r.kind, tk) then k = e[1] end
      kx = kx + e[3] + 4
    end
    if k and k ~= r.kind then
      r.kind = k
      if k == "mono" or k == "stereo" or k == "guitar" then r.inp, r.step = TK.next_input(k == "stereo"), false end
      if k == "inst" and not r.inst then W.after = function() inst_menu(r) end end
    end
    if field(U, X.name, y, 200, 34, names_text(r, taken), 0, { H("NAME", "NÉV"), H("Click and type it. Several tracks are numbered: Vocal 1, Vocal 2 …", "Kattints és írd be. Több sáv sorszámot kap: Vocal 1, Vocal 2 …"),
      H("Vocal, Guitar, Bass, Drums, Synth or Keys in the name sets the colour.", "A névben a Vocal, Guitar, Bass, Drums, Synth vagy Keys adja a színt.") }) then W.after = function() ask_name(r) end end
    local it, dead = input_text(r)
    local tip = r.kind == "inst" and { H("INSTRUMENT", "HANGSZER"), H("Every track of the row gets its own copy, as a normal stereo track. The instrument windows stay closed.", "A sor minden sávja saját példányt kap, sima sztereó sávként. A hangszerek ablaka csukva marad.") }
      or r.kind == "midi" and { H("INPUT", "BEMENET"), H("Every MIDI device, all channels. Change it on the strip.", "Minden MIDI-eszköz, minden csatorna. A csatornasávon állíthatod át.") }
      or { H("INPUT", "BEMENET"), H("All tracks on the same input, or one after the other (IN 1, IN 2, IN 3 …), for example for the microphones of a drum kit.", "Minden sáv ugyanazon a bemeneten, vagy sorban egymás után (IN 1, IN 2, IN 3 …), például egy dob mikrofonjaihoz."),
        H("\"none\": the sound card has no more inputs, these tracks start without one.", "„nincs”: a hangkártyának nincs több bemenete, ezek a sávok bemenet nélkül indulnak.") }
    if field(U, X.inp, y, 184, 34, it, 0, tip, dead) then W.after = function() if r.kind == "inst" then inst_menu(r) else input_menu(r) end end end
    if U.key(X.del, y, 32, 34, "×", false, { H("REMOVE ROW", "SOR TÖRLÉSE"), H("Takes this row out of the list.", "Kiveszi ezt a sort a listából.") }, #ROWS == 1) then del = i end
  end
  if del then table.remove(ROWS, del) end
  if #ROWS < MAXROWS and not del then
    if U.key(X.n, 96 + #ROWS * 44, 112, 34, H("+ ROW", "+ SOR"), false, { H("ANOTHER ROW", "ÚJ SOR"), H("For another kind of track, up to six rows.", "Másfajta sávhoz, legfeljebb hat sor.") }) then ROWS[#ROWS + 1] = row() end
  end
  local n, bad = total(), missing()
  local sel = reaper.GetSelectedTrack(0, 0)
  local nm = sel and select(2, reaper.GetTrackName(sel))
  U.note(bad and H("Choose an instrument first.", "Előbb válassz hangszert.")
    or nm and H("They go after the selected track: ", "A kijelölt sáv után kerülnek: ") .. nm or H("They go to the end of the project.", "A projekt végére kerülnek."), X.n, 379, 600, 17)
  if U.key(748, 370, 130, 40, H("CANCEL", "MÉGSE"), false, { H("CANCEL", "MÉGSE"), H("Closes the window, nothing is added (Esc).", "Bezárja az ablakot, nem ad hozzá semmit (Esc).") }) then W.after = function() W.done() end end
  if U.key(886, 370, 218, 40, n == 1 and H("ADD 1 TRACK", "1 SÁV HOZZÁADÁSA") or H("ADD ", "") .. n .. H(" TRACKS", " SÁV HOZZÁADÁSA"), not bad,
    { H("ADD TRACKS", "HOZZÁADÁS"), H("Adds them all, as one undo step (Enter).", "Mindet hozzáadja, egyetlen visszavonható lépésként (Enter).") }, bad) then W.after = create end
end

W.open({ title = TITLE, head = H("New tracks", "Új sávok"), id = "IYLAVNewTracks", w = 1128, h = 428, draw = draw,
  wheel = function(w)
    local mx, my = W.U.mouse()
    for i, r in ipairs(ROWS) do
      local y = 96 + (i - 1) * 44
      if mx >= X.n and mx < X.n + 112 and my >= y and my < y + 34 then r.n = math.max(1, math.min(TK.MAX_ROW, r.n + (w > 0 and 1 or -1))) return true end
    end
  end,
  key = function(c) if c == 13 then W.after = create return true end end })
