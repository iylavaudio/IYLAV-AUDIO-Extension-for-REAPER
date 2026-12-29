-- toolbar_lib.lua  –  IYLAV fő eszköztára (Main toolbar) és a virtuális MIDI-billentyűzet kiosztása.
-- Az eszköztár a reaper-menu.ini [Main toolbar] szakasza; a REAPER indításkor olvassa be, ezért a változás
-- a következő indítástól látszik. A felhasználó többi menüje / eszköztára érintetlen marad.
local T = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local SEP = package.config:sub(1, 1)
local RES = reaper.GetResourcePath()

local function readf(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writef(p, s) local f = io.open(p, "wb"); if not f then return false end f:write(s); f:close(); return true end

function T.menu_ini() return RES .. SEP .. "reaper-menu.ini" end
function T.has_main_toolbar()
  local s = readf(T.menu_ini())
  return s ~= nil and s:find("%[Main toolbar%]") ~= nil
end

-- a Console Mixer action azonosítója (pl. _RS6b87…) – gépenként más lehet, ezért itt kérdezzük le
local function mixer_cmd()
  local p = dir .. "Console_Mixer.lua"
  local cmd = reaper.AddRemoveReaScript(true, 0, p, true)
  local nm = cmd ~= 0 and reaper.ReverseNamedCommandLookup(cmd)
  return nm and ("_" .. nm) or nil
end

-- az eszköztár beírása; a régi reaper-menu.ini mentése reaper-menu.backup.ini néven
function T.install_toolbar()
  local tpl = readf(dir .. "extras" .. SEP .. "main_toolbar.ini")
  if not tpl then return false, "template missing" end
  local mx = mixer_cmd()
  if mx then tpl = tpl:gsub("{MIXER}", mx) else tpl = tpl:gsub("item_18={MIXER}[^\n]*\n", "item_18=-1\n") end
  -- the default order of the toolbar; IYLAV's scripts get this machine's action IDs
  for key, file in pairs({ A2M = "IYLAV - Audio to MIDI.lua", STEMS = "IYLAV - Stem separation.lua", VIEW = "IYLAV - Console view.lua",
      TEMPO = "IYLAV - Tempo Tool.lua", CHORDS = "IYLAV - Chord extraction.lua", NAMES = "IYLAV - Name tracks from audio.lua",
      ARRANGER = "IYLAV - Arranger.lua",
      GRID = "IYLAV - Grid.lua", HEIGHTS = "IYLAV - Reset track heights.lua", PLAYLISTS = "IYLAV - Playlists.lua",
      DELIVERY = "IYLAV - Delivery.lua", DELTRACK = "IYLAV - Delete track.lua", WAVEFORM = "IYLAV - Waveform edit.lua" }) do
    local cmd = reaper.file_exists(dir .. file) and reaper.AddRemoveReaScript(true, 0, dir .. file, true) or 0
    local nm = cmd ~= 0 and reaper.ReverseNamedCommandLookup(cmd)
    if nm then tpl = tpl:gsub("{" .. key .. "}", "_" .. nm)
    else
      local n = tpl:match("item_(%d+)={" .. key .. "}")
      if n then tpl = tpl:gsub("item_" .. n .. "={" .. key .. "}[^\n]*\n", "item_" .. n .. "=-1\n"):gsub("icon_" .. n .. "=[^\n]*\n", "") end
    end
  end
  local cur = readf(T.menu_ini()) or ""
  if cur ~= "" then writef(RES .. SEP .. "reaper-menu.backup.ini", cur) end
  -- a [Main toolbar] szakasz cseréje, a többi szakasz marad
  local out, skip = {}, false
  for line in (cur .. "\n"):gmatch("(.-)\r?\n") do
    local sec = line:match("^%[(.-)%]")
    if sec then skip = (sec == "Main toolbar") end
    if not skip then out[#out + 1] = line end
  end
  while #out > 0 and out[#out] == "" do out[#out] = nil end
  local s = table.concat(out, "\n")
  if s ~= "" then s = s .. "\n\n" end
  s = s .. tpl:gsub("%s+$", "") .. "\n"
  if not writef(T.menu_ini(), s) then return false end
  -- read back: done only if the file now really holds this toolbar (the 2026-12-19 review)
  local back = readf(T.menu_ini()) or ""
  local first = tpl:match("item_0=([^\n]*)")
  return back:find("[Main toolbar]", 1, true) ~= nil and first ~= nil and back:find("item_0=" .. first, 1, true) ~= nil
end

-- a csomag eszköztár-ikonjai a REAPER Data/toolbar_icons mappájába (1×, 150 %, 200 %)
function T.install_icons()
  local n = 0
  for _, sub in ipairs({ "", "150", "200" }) do
    local src = dir .. "extras" .. SEP .. "toolbar_icons" .. (sub ~= "" and (SEP .. sub) or "")
    local dst = RES .. SEP .. "Data" .. SEP .. "toolbar_icons" .. (sub ~= "" and (SEP .. sub) or "")
    reaper.RecursiveCreateDirectory(dst, 0)
    local i = 0
    while true do
      local fn = reaper.EnumerateFiles(src, i); if not fn then break end
      if fn:match("%.png$") then
        local d = readf(src .. SEP .. fn)
        if d and readf(dst .. SEP .. fn) ~= d then writef(dst .. SEP .. fn, d); n = n + 1 end
      end
      i = i + 1
    end
  end
  return n
end

-- ---------------------------------------------------------------- virtuális MIDI-billentyűzet
-- mód: "auto" (alap: a macOS aktuális billentyűzetkiosztását követi), "en" vagy "hu"
-- macOS "Hungarian" → magyar QWERTZ térkép, "Hungarian-QWERTY" → ugyanaz Y/Z cserével, bármi más → a REAPER angol alapja
local MARK = "; REAPER Virtual MIDI Keyboard - Hungarian MacBook"
function T.vkb_mode()
  local v = reaper.GetExtState("Console", "vkb_mode")
  return (v == "en" or v == "hu") and v or "auto"
end
function T.mac_layout()
  local os_ = reaper.GetOS and reaper.GetOS() or ""
  if not reaper.ExecProcess or not (os_:find("OSX") or os_:find("mac")) then return nil end
  local r = reaper.ExecProcess('/usr/bin/defaults read com.apple.HIToolbox AppleCurrentKeyboardLayoutInputSourceID', 3000) or ""
  local id = r:match("keylayout%.([%w%-]+)")
  if not id then
    r = reaper.ExecProcess('/usr/bin/defaults read com.apple.HIToolbox AppleSelectedInputSources', 3000) or ""
    id = r:match('"KeyboardLayout Name"%s*=%s*"?([%w%-]+)"?')
  end
  return id
end
function T.effective(mode)
  mode = mode or T.vkb_mode()
  if mode == "en" then return "en" end
  if mode == "hu" then local id = T.mac_layout(); return id == "Hungarian-QWERTY" and "huq" or "hu" end
  local id = T.mac_layout()
  if id == "Hungarian" then return "hu" elseif id == "Hungarian-QWERTY" then return "huq" end
  return "en"
end
function T.map_text(kind)
  local t = readf(dir .. "extras" .. SEP .. "reaper-vkbmap.txt")
  if not t or kind ~= "huq" then return t end
  t = t:gsub("\nY (%S+)", "\n\1Z %1"):gsub("\nZ (%S+)", "\nY %1"):gsub("\n\1Z", "\nZ")   -- Y <-> Z
  return t
end
-- a kiválasztott / felismert kiosztás érvényesítése; visszaadja: változott-e, és a tényleges kiosztást
function T.apply_vkb()
  local eff = T.effective()
  local dst = RES .. SEP .. "reaper-vkbmap.txt"
  local cur = readf(dst)
  local ours = cur and cur:find(MARK, 1, true) ~= nil
  if eff == "en" then
    if ours then os.remove(dst); return true, eff end
    return false, eff
  end
  local want = T.map_text(eff)
  if not want or cur == want then return false, eff end
  if cur and not ours then writef(RES .. SEP .. "reaper-vkbmap.backup.txt", cur) end
  return writef(dst, want), eff
end
function T.set_vkb(mode)
  reaper.SetExtState("Console", "vkb_mode", mode, true)
  return T.apply_vkb()
end

-- ---------------------------------------------------------------- alapnézet (a fejlesztő gépén beállított nézet)
-- a transport sáv látható (a sávnézetben a timeline-on lépegetéshez kell), a REAPER saját mixere zárva
-- (a Console Mixer helyettesíti); az eszköztár az ablak tetején (a telepítő állítja be)
T.VIEW = {
  { 40259, 1, "transport bar shown (for moving along the timeline in the track view)" },
  { 40078, 0, "REAPER mixer closed (the Console Mixer replaces it)" },
}
function T.apply_view()
  local done = {}
  for _, v in ipairs(T.VIEW) do
    local st = reaper.GetToggleCommandState(v[1])
    if st >= 0 and st ~= v[2] then reaper.Main_OnCommand(v[1], 0) end
    done[#done + 1] = v[3]
  end
  return done
end

-- eszköztár az ablak tetején ("Toolbar: Show/hide toolbar at top of main window"): a parancs számát a neve alapján keresi
T.TOP_TB_NAME = "Toolbar: Show/hide toolbar at top of main window"
function T.top_toolbar_cmd()
  if not reaper.kbd_getTextFromCmd then return nil end
  local sec = reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(0) or nil
  for id = 40000, 45000 do
    local ok, name = pcall(reaper.kbd_getTextFromCmd, id, sec)
    if ok and name == T.TOP_TB_NAME then return id end
  end
end
function T.apply_top_toolbar()
  local id = T.top_toolbar_cmd()
  if not id then return false end
  if reaper.GetToggleCommandState(id) == 0 then reaper.Main_OnCommand(id, 0) end
  return true
end


-- ---------------------------------------------------------------- MIDI editor toolbar: the Steps button
-- REAPER's default MIDI piano roll toolbar is not in reaper-menu.ini until it is customised: then the
-- default buttons (extras/midi_toolbar.ini, REAPER 7) are written with the Steps button at the end;
-- a customised toolbar only gets the button appended. Backup: reaper-menu.backup.ini.
T.MIDI_TB = "MIDI piano roll toolbar"
function T.midi_has(cmdname)
  local txt = readf(RES .. SEP .. "reaper-menu.ini") or ""
  local sec = txt:match("%[" .. T.MIDI_TB:gsub("%p", "%%%0") .. "%]\n(.-)\n%[") or txt:match("%[" .. T.MIDI_TB:gsub("%p", "%%%0") .. "%]\n(.*)$")
  if not sec then return nil end
  return sec:find("=_" .. cmdname, 1, true) ~= nil or sec:find("=" .. cmdname, 1, true) ~= nil
end
-- az üres sávterület (TCP alja) eszköztára és jobb klikkes menüje: a REAPER "+ add track" gombja nélkül
-- (sávot a Console ad hozzá). Az eszköztárban egy elválasztó marad (üresen a REAPER az alapot mutatná),
-- a menüben csak a sávkijelölés. Mentés: reaper-menu.backup.ini. A REAPER újraindítása után látszik.
local function set_section(txt, name, body)
  local hdr = "[" .. name .. "]"
  local i0 = txt:find(hdr, 1, true)
  if i0 then
    local i1 = txt:find("\n%[", i0 + 1) or (#txt + 1)
    return txt:sub(1, i0 - 1) .. hdr .. "\n" .. body .. (i1 <= #txt and ("\n" .. txt:sub(i1 + 1)) or "")
  end
  return txt:gsub("%s+$", "") .. "\n\n" .. hdr .. "\n" .. body
end
function T.lock_empty_tcp()
  local fn = RES .. SEP .. "reaper-menu.ini"
  local txt = readf(fn) or ""
  local new = set_section(txt, "Empty TCP area toolbar", "item_0=-1\n")
  new = set_section(new, "Empty TCP context", "item_0=40296 Select all tracks\nitem_1=40297 Unselect all tracks\n")
  if new == txt then return false end
  if txt ~= "" then writef(RES .. SEP .. "reaper-menu.backup.ini", txt) end
  return writef(fn, new)
end
function T.unlock_empty_tcp()
  local fn = RES .. SEP .. "reaper-menu.ini"
  local txt = readf(fn) or ""
  local new = txt
  for _, name in ipairs({ "Empty TCP area toolbar", "Empty TCP context" }) do
    local hdr = "[" .. name .. "]"
    local i0 = new:find(hdr, 1, true)
    if i0 then
      local i1 = new:find("\n%[", i0 + 1) or (#new + 1)
      new = new:sub(1, i0 - 1) .. (i1 <= #new and new:sub(i1 + 1) or "")
    end
  end
  if new == txt then return false end
  return writef(fn, new)
end

-- egy gomb a MIDI-szerkesztő eszköztár végére (ha az eszköztár már létezik és nincs rajta)
function T.add_midi_button(cmdname, label, icon)
  local fn = RES .. SEP .. "reaper-menu.ini"
  local txt = readf(fn) or ""
  local hdr = "[" .. T.MIDI_TB .. "]"
  local id = "_" .. cmdname
  local i0 = txt:find(hdr, 1, true)
  if not i0 then return false end
  local i1 = txt:find("\n%[", i0 + 1) or (#txt + 1)
  local sec = txt:sub(i0, i1 - 1)
  if sec:find(id, 1, true) then return true end
  local n = -1
  for k in sec:gmatch("\nitem_(%d+)=") do n = math.max(n, tonumber(k)) end
  sec = sec:gsub("%s+$", "") .. "\nitem_" .. (n + 1) .. "=" .. id .. " " .. label .. "\nicon_" .. (n + 1) .. "=" .. icon .. "\n"
  writef(RES .. SEP .. "reaper-menu.backup.ini", txt)
  writef(fn, txt:sub(1, i0 - 1) .. sec .. (i1 <= #txt and ("\n" .. txt:sub(i1 + 1)) or ""))
  return true
end
-- append one button to the MIDI editor toolbar (only if that toolbar section already exists)
-- Option (Alt) + mouse wheel in the main window → IYLAV track-height script (reaper-kb.ini, KEY 255 250).
-- REAPER reads the key map at start, so it works after the next restart. Returns true when the line was written.
function T.ensure_alt_wheel(cmdname)
  local kb = RES .. SEP .. "reaper-kb.ini"
  local txt = readf(kb)
  if txt == "" or (not txt and reaper.file_exists(kb)) then return false end   -- never write a new key map over one that cannot be read
  txt = txt or ""
  local line = "KEY 255 250 _" .. cmdname .. " 0"
  if txt:find(line, 1, true) then return false end
  writef(RES .. SEP .. "reaper-kb.backup-theflow.ini", txt)
  local n
  txt, n = txt:gsub("\nKEY 255 250 [^\n]- 0\n", "\n" .. line .. "\n")
  if n == 0 then
    if txt:sub(1, 12) == "KEY 255 250 " then txt = txt:gsub("^KEY 255 250 [^\n]- 0\n", line .. "\n")
    else txt = txt:gsub("\n*$", "\n") .. line .. "\n" end
  end
  writef(kb, txt)
  return true
end

-- Cmd+Z = undo, Cmd+Shift+Z = redo in the main section (KEY 9 90 / KEY 13 90). Returns what was there before.
function T.ensure_undo_keys()
  local kb = RES .. SEP .. "reaper-kb.ini"
  local txt = readf(kb)
  if txt == "" or (not txt and reaper.file_exists(kb)) then return {}, false end   -- never write a new key map over one that cannot be read
  txt = txt or ""
  local before = {}
  for l in txt:gmatch("[^\n]+") do
    if l:match("^KEY 9 90 ") or l:match("^KEY 13 90 ") or l:match("^KEY 9 89 ") then before[#before + 1] = l end
  end
  local want = { ["9 90"] = "KEY 9 90 40029 0", ["13 90"] = "KEY 13 90 40030 0" }
  local changed = false
  for k, line in pairs(want) do
    if txt:find("\n" .. line .. "\n", 1, true) or txt:sub(1, #line + 1) == line .. "\n" then
      -- already right
    else
      local n
      txt, n = txt:gsub("\nKEY " .. k .. " [^\n]- 0\n", "\n" .. line .. "\n")
      if n == 0 then txt = txt:gsub("\n*$", "\n") .. line .. "\n" end
      changed = true
    end
  end
  if changed then writef(RES .. SEP .. "reaper-kb.backup-theflow.ini", readf(kb) or ""); writef(kb, txt) end
  return before, changed
end

-- Ctrl+Option+V = "IYLAV - Copy selection to main playlist" (Pro Tools shortcut); only if the key is free
function T.ensure_promote_key(cmdname)
  local kb = RES .. SEP .. "reaper-kb.ini"
  local txt = readf(kb)
  if txt == "" or (not txt and reaper.file_exists(kb)) then return false end   -- never write a new key map over one that cannot be read
  txt = txt or ""
  local line = "KEY 49 86 _" .. cmdname .. " 0"
  if txt:find(line, 1, true) then return false end
  if txt:find("\nKEY 49 86 ") or txt:sub(1, 10) == "KEY 49 86 " then return false end   -- the user uses it for something else
  writef(RES .. SEP .. "reaper-kb.backup-theflow.ini", txt)
  writef(kb, txt:gsub("\n*$", "\n") .. line .. "\n")
  return true
end

function T.append_midi_button(cmdname, label, icon)
  local fn = RES .. SEP .. "reaper-menu.ini"
  local txt = readf(fn) or ""
  local hdr = "[" .. T.MIDI_TB .. "]"
  local id = "_" .. cmdname
  local i0 = txt:find(hdr, 1, true)
  if not i0 then return false end
  local i1 = txt:find("\n%[", i0 + 1) or (#txt + 1)
  local sec = txt:sub(i0, i1 - 1)
  if sec:find(id, 1, true) then return false end
  local n = -1
  for k in sec:gmatch("\nitem_(%d+)=") do n = math.max(n, tonumber(k)) end
  local add = "\nitem_" .. (n + 1) .. "=" .. id .. " " .. label .. (icon and ("\nicon_" .. (n + 1) .. "=" .. icon) or "")
  sec = sec:gsub("%s+$", "") .. add .. "\n"
  writef(RES .. SEP .. "reaper-menu.backup.ini", txt)
  writef(fn, txt:sub(1, i0 - 1) .. sec .. (i1 <= #txt and ("\n" .. txt:sub(i1 + 1)) or ""))
  return true
end

function T.install_midi_steps(cmdname)
  local fn = RES .. SEP .. "reaper-menu.ini"
  local txt = readf(fn) or ""
  local hdr = "[" .. T.MIDI_TB .. "]"
  local id = "_" .. cmdname
  local i0 = txt:find(hdr, 1, true)
  if i0 then
    local i1 = txt:find("\n%[", i0 + 1) or (#txt + 1)
    local sec = txt:sub(i0, i1 - 1)
    if sec:find(id, 1, true) then return false end
    local n = -1
    for k in sec:gmatch("\nitem_(%d+)=") do n = math.max(n, tonumber(k)) end
    local add = "\nitem_" .. (n + 1) .. "=-1\nitem_" .. (n + 2) .. "=" .. id .. " Step sequencer\nicon_" .. (n + 2) .. "=the_flow_steps.png"
    sec = sec:gsub("%s+$", "") .. add .. "\n"
    writef(RES .. SEP .. "reaper-menu.backup.ini", txt)
    writef(fn, txt:sub(1, i0 - 1) .. sec .. (i1 <= #txt and ("\n" .. txt:sub(i1 + 1)) or ""))
    return true
  end
  local tpl = readf(dir .. "extras" .. SEP .. "midi_toolbar.ini")
  if not tpl then return false end
  tpl = tpl:gsub("{STEPS}", id)
  local ck = reaper.GetExtState("Console", "chordkeys_cmd")
  if ck ~= "" then tpl = tpl:gsub("{CHORDKEYS}", "_" .. ck) else tpl = tpl:gsub("[^\n]*{CHORDKEYS}[^\n]*\n?", ""):gsub("icon_19=[^\n]*\n?", "") end
  if txt ~= "" then writef(RES .. SEP .. "reaper-menu.backup.ini", txt) end
  writef(fn, tpl:gsub("%s+$", "") .. "\n\n" .. txt)
  return true
end


return T
