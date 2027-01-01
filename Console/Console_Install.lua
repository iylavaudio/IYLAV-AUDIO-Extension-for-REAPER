-- Console_Install.lua  –  EGYSZER kell futtatni.
-- 1. A mappában lévő .jsfx fájlokat bemásolja a REAPER Effects mappájába.
-- 2. Regisztrálja a Console_Engine.lua-t az Action listben.
-- 3. Beírja a Scripts/__startup.lua-ba, hogy a REAPER indulásakor magától elinduljon.
-- 4. Most is elindítja (ha egy régebbi verzió fut, újraindítja).
-- Frissítéskor is ezt kell futtatni.

local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
pcall(function() dofile(dir .. "flow_dialog.lua").install() end)   -- messages in IYLAV's own window (logo), not REAPER's
do -- Hungarian messages when the user chose HU (lang_lib)
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local mb = reaper.MB
    reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end
  end
end
local res = reaper.GetResourcePath()
local sep = package.config:sub(1, 1)
local log = {}
-- One-time steps (migrations). A step counts as done ONLY when it worked: fn returns false (or throws) = not done, it is
-- tried again at the next start. Use ONCE for
-- every new one-time step.
local first_install = reaper.GetExtState("Console", "toolbar_once") ~= "1"
-- may IYLAV change REAPER's own settings? (setup_lib.lua; asked once, at the first installation)
local own_setup = dofile(dir .. "setup_lib.lua").decide(first_install) == "own"
if own_setup then log[#log + 1] = "✓ REAPER's own settings stay as they are (the user's choice)" end
local function ONCE(key, fn)
  if reaper.GetExtState("Console", key) == "1" then return end
  local ok, res = pcall(fn)
  if ok and res ~= false then reaper.SetExtState("Console", key, "1", true)
  elseif not ok then log[#log + 1] = "! " .. key .. ": " .. tostring(res) .. " – tried again at the next start" end
end
local function copy(a, b)
  local fi = io.open(a, "rb"); if not fi then return false end
  local data = fi:read("a"); fi:close()
  local fo = io.open(b, "wb"); if not fo then return false end
  fo:write(data); fo:close(); return true
end

-- 0. What an earlier version left behind goes once (1.101.493): the updater unpacks a new package over the old one, so files that are not
--    part of it any more would stay for ever. Only files of ours, by name.
ONCE("clean_493", function()
  local n = 0
  local function rm(p) if os.remove(p) then n = n + 1 end end
  for _, f in ipairs({ "style_lib.lua", "rename_lib.lua", "artist_info.lua", "grooves_lib.lua", "config_probe.txt", "extras/plugin_notes.lua", "ai/models/HTDemucs6s_training_metadata.json" }) do rm(dir .. f) end
  local rs = "Console_ReSpectrum/"
  for _, f in ipairs({ "ReSpectrum.jsfx", "Dependencies/spectrum.jsfx-inc", "Dependencies/svf_filter.jsfx-inc", "Dependencies/firhalfband.jsfx-inc", "Dependencies", "" }) do
    local p = (rs .. f):gsub("/$", ""); rm(dir .. "effects/" .. p); rm(res .. "/Effects/" .. p)
  end
  rm(dir .. "effects")                                                         -- (folders go only when they are empty)
  local pics = { "hw_tolex" }
  for name, sizes in pairs({ fadercap = { 56, 110, 220 }, hw_fader = { 24, 40, 60, 64, 86, 96, 115 }, hw_flow = { 100, 150, 200, 300 }, hw_logo = { 18, 24, 32, 40, 56, 80 } }) do
    for _, z in ipairs(sizes) do pics[#pics + 1] = name .. "_" .. z end
  end
  for k = 0, 6 do for _, z in ipairs({ 32, 64, 128, 256 }) do pics[#pics + 1] = "knob" .. k .. "_" .. z end end
  for _, p in ipairs(pics) do rm(dir .. "skin/" .. p .. ".png"); rm(res .. "/Effects/flow_skin/" .. p .. ".png") end
  for _, t in ipairs({ "Console_Tape", "Console_Classic" }) do
    rm(dir .. "theme/" .. t .. ".ReaperThemeZip")
    if not (reaper.GetLastColorThemeFile and reaper.GetLastColorThemeFile() or ""):find(t, 1, true) then rm(res .. "/ColorThemes/" .. t .. ".ReaperThemeZip") end
  end
  for _, k in ipairs({ "style", "look", "azoom_mm_ok", "azoom_mm_once", "azoom_mm_once2", "azoom_mm_once3", "tcp_wheel_once", "wheel_fix_176", "toolbar_v2_once", "toolbar_ai_once",
    "toolbar_ai_icons", "toolbar_arranger_once", "toolbar_chords_once", "toolbar_dawproject_once", "toolbar_delivery_once", "toolbar_deltrack_once", "toolbar_env_once", "toolbar_grid_once",
    "toolbar_heights_once", "toolbar_nametracks_once", "toolbar_playlists_once", "toolbar_playlists_icon", "toolbar_smarttempo_once", "toolbar_undo_once", "toolbar_view_once",
    "toolbar_view_swap", "toolbar_waveform_once" }) do reaper.DeleteExtState("Console", k, true) end
  if n > 0 then log[#log + 1] = "✓ " .. n .. " files of earlier versions removed" end
end)

-- 1. JSFX másolása
for _, f in ipairs({ "Channel_Strip.jsfx", "Master_Channel.jsfx", "Group_Bus.jsfx", "Console_Tuner.jsfx", "Console_Meter.jsfx", "Console_Monitor.jsfx", "Console_RefMeter.jsfx", "Console_KeyTempo.jsfx", "Console_ChordPlay.jsfx", "Flow_GuitarToMIDI.jsfx", "Flow_AmpInput.jsfx", "Flow_MasterTrim.jsfx", "Flow_DrumSampler.jsfx", "Flow_Keys.jsfx", "Flow_BassGuitar.jsfx", "Flow_Analyzer.jsfx", "Flow_TestTone.jsfx", "Flow_Probe.jsfx", "flow_look.jsfx-inc", "flow_tap.jsfx-inc", "flow_ui.jsfx-inc", "flow_fir.jsfx-inc", "flow_loud.jsfx-inc", "flow_fft.jsfx-inc" }) do
  local src = io.open(dir .. f, "rb")
  if src then
    local data = src:read("*a"); src:close()
    local dst = io.open(res .. sep .. "Effects" .. sep .. f, "wb")
    if dst then dst:write(data); dst:close(); log[#log + 1] = "✓ " .. f .. " → Effects"
    else log[#log + 1] = "✗ " .. f .. " cannot be written to the Effects folder" end
  else
    log[#log + 1] = "✗ " .. f .. " is missing next to the script"
  end
end

-- 1c. the pictures of the hardware look for the plug-in faces (flow_look.jsfx-inc loads Effects/flow_skin/hw_*.png)
do
  local dst = res .. sep .. "Effects" .. sep .. "flow_skin"
  reaper.RecursiveCreateDirectory(dst, 0)
  local i, n = 0, 0
  while true do
    local fn = reaper.EnumerateFiles(dir .. "skin", i); if not fn then break end
    if fn:match("^hw_[%w_]+%.png$") and copy(dir .. "skin" .. sep .. fn, dst .. sep .. fn) then n = n + 1 end
    i = i + 1
  end
  log[#log + 1] = "✓ " .. n .. " pictures → Effects/flow_skin"
end

-- 1d. the panel lettering "Flow Panel" (Barlow, SIL OFL 1.1) -> ~/Library/Fonts: REAPER can only draw with installed fonts . Copied only when missing or changed; without it IYLAV writes in Arial.
do
  local home, os_ = os.getenv("HOME"), reaper.GetOS()
  if home and (os_:find("OSX") or os_:find("mac")) then
    local function size(p) local f = io.open(p, "rb"); if not f then return -1 end local n = f:seek("end"); f:close(); return n end
    local dst, n = home .. "/Library/Fonts/", 0
    reaper.RecursiveCreateDirectory(home .. "/Library/Fonts", 0)
    for _, fn in ipairs({ "FlowPanel-Regular.ttf", "FlowPanel-Bold.ttf" }) do
      local src = dir .. "fonts" .. sep .. fn
      if size(src) > 0 and size(src) ~= size(dst .. fn) and copy(src, dst .. fn) then n = n + 1 end
    end
    if n > 0 then log[#log + 1] = "✓ Flow Panel lettering → ~/Library/Fonts" end
  end
end

-- 1a. Extras: Hungarian Mac virtual-keyboard layout (next to REAPER.ini) and GM drum note names
--     (MIDINoteNames). Install IYLAV AUDIO Extension.command already copies them; this covers manual installs.
do
  -- virtuális MIDI-billentyűzet: angol (a REAPER sajátja) vagy magyar Mac kiosztás – a választás ExtState-ben marad meg
  local TB = dofile(dir .. "toolbar_lib.lua")
  local chg, eff = TB.apply_vkb()
  if chg then log[#log + 1] = "✓ Virtual keyboard: " .. (eff == "en" and "English layout, REAPER default" or "Hungarian Mac layout") .. " – follows the macOS keyboard (after the next REAPER restart)" end
  -- IYLAV fő eszköztára: csak ha még nincs saját Main toolbar (tiszta REAPER); egyébként a menüből kérhető
  -- egyszeri csere (1.11.2): a már telepített gépeken is egyszer felülírja, mintha első telepítés lenne; utána soha
  if not own_setup and reaper.GetExtState("Console", "toolbar_once") == "1" and not TB.has_main_toolbar() then
    if TB.install_toolbar() then log[#log + 1] = "✓ IYLAV main toolbar installed – your previous one is in reaper-menu.backup.ini (after the next REAPER restart)" end
  end
  ONCE("toolbar_once", function()
    if not TB.install_toolbar() then return false end
    log[#log + 1] = "✓ IYLAV main toolbar installed – your previous one is in reaper-menu.backup.ini (after the next REAPER restart)"
  end)
  TB.install_icons()          -- the package's icons → REAPER's icon folder
  -- alapnézet: első telepítéskor egyszer (utána a saját nézeted marad)
  if reaper.GetExtState("Console", "view_once") ~= "1" then
    for _, d in ipairs(TB.apply_view()) do log[#log + 1] = "✓ View: " .. d end
    reaper.SetExtState("Console", "view_once", "1", true)
  end
  -- egyszer: a fő eszköztár az ablak tetején (a sávok feletti helyet a telepítő üres Toolbar 32-re állítja)
  ONCE("toptb_once", function()   -- done only when the top-toolbar command was found and run
    if not TB.apply_top_toolbar() then return false end
    log[#log + 1] = "✓ View: toolbar at the top of the main window"
  end)
  reaper.RecursiveCreateDirectory(res .. sep .. "MIDINoteNames", 0)
  if copy(dir .. "extras" .. sep .. "GM_Drum_Map.txt", res .. sep .. "MIDINoteNames" .. sep .. "GM_Drum_Map.txt") then
    log[#log + 1] = "✓ GM drum note names → MIDINoteNames/GM_Drum_Map.txt"
  end
end

-- 1a3. AI segédprogram (Audio → MIDI, stem-szeparáció) – a Mac-en fordul le, ahogy a lejátszófej
do
  local sh = dir .. "ai" .. sep .. "build_ai.sh"
  if reaper.file_exists(sh) and reaper.ExecProcess and (reaper.GetOS():find("OSX") or reaper.GetOS():find("mac")) then
    local out = reaper.ExecProcess('/bin/sh "' .. sh .. '"', 180000) or ""
    if out:find("built") then log[#log + 1] = "✓ AI tools built (Audio → MIDI, stem separation)"
    elseif out:find("up%-to%-date") then log[#log + 1] = "✓ AI tools ready"
    elseif out:find("no%-compiler") then log[#log + 1] = "✗ AI tools: Xcode Command Line Tools missing (xcode-select --install)"
    else log[#log + 1] = "✗ AI tools could not be built (~/Reaper/Console/ai_build_error.txt)" end
  end
end

-- 1b. Console Listener (YouTube / Apple Music reference): the package ships a ready-built app.
--     The macOS download flag (quarantine) is removed so it can start; if the app is missing or
--     built for another processor type, it is built here (needs the Xcode Command Line Tools).
do
  local app = dir .. "ConsoleListener.app"
  local bin = app .. "/Contents/MacOS/ConsoleListener"
  local sh = dir .. "listener" .. sep .. "build_listener.sh"
  if reaper.ExecProcess and (reaper.GetOS():find("OSX") or reaper.GetOS():find("mac")) then
    local ok_bin = false
    local sg = reaper.file_exists(sh) and reaper.ExecProcess('/bin/sh "' .. sh .. '" signed', 30000) or ""
    if sg:find("READY", 1, true) or sg:find("BUILD_OK", 1, true) then ok_bin = true
    elseif reaper.file_exists(bin) then
      reaper.ExecProcess('/usr/bin/xattr -dr com.apple.quarantine "' .. app .. '"', 10000)
      local arch = (reaper.ExecProcess("/usr/bin/uname -m", 5000) or ""):match("\n(%w+)") or ""
      local archs = reaper.ExecProcess('/usr/bin/lipo -archs "' .. bin .. '"', 5000) or ""
      ok_bin = arch ~= "" and archs:find(arch, 1, true) ~= nil
    end
    if ok_bin then
      log[#log + 1] = "✓ Console Listener ready (YouTube / Apple Music reference)"
    elseif reaper.file_exists(sh) then
      local out = reaper.ExecProcess('/bin/sh "' .. sh .. '"', 180000) or ""
      if out:find("BUILD_OK", 1, true) then log[#log + 1] = "✓ Console Listener built (YouTube / Apple Music reference)"
      elseif out:find("NO_SWIFTC", 1, true) then
        log[#log + 1] = "• Console Listener not available: install the Xcode Command Line Tools (Terminal: xcode-select --install), then run this installer again. Everything else works without it."
      else
        log[#log + 1] = "✗ Console Listener build failed – details: ~/Reaper/Console/listener_build.txt"
        local home = os.getenv("HOME")
        if home then
          reaper.RecursiveCreateDirectory(home .. "/Reaper/Console", 0)
          local f = io.open(home .. "/Reaper/Console/listener_build.txt", "w")
          if f then f:write(out); f:close() end
        end
      end
    end
  end
end

-- 1c. js_ReaScriptAPI (a csomagban, MIT): csak ha még nincs semmilyen változata a UserPlugins-ban
do
  local up = reaper.GetResourcePath() .. sep .. "UserPlugins"
  local have, i = false, 0
  while true do
    local f = reaper.EnumerateFiles(up, i)
    if not f then break end
    if f:find("js_ReaScriptAPI", 1, true) then have = true end
    i = i + 1
  end
  if have or reaper.JS_Window_Find then
    log[#log + 1] = "✓ js_ReaScriptAPI present"
  else
    local src = dir .. "extensions" .. sep .. "reaper_js_ReaScriptAPI64ARM.dylib"
    local arch = reaper.ExecProcess and ((reaper.ExecProcess("/usr/bin/uname -m", 5000) or ""):match("\n(%w+)") or "") or ""
    if reaper.file_exists(src) and arch == "arm64" then
      reaper.RecursiveCreateDirectory(up, 0)
      if copy(src, up .. sep .. "reaper_js_ReaScriptAPI64ARM.dylib") then
        log[#log + 1] = "✓ js_ReaScriptAPI installed – restart REAPER once to load it"
      end
    else
      log[#log + 1] = "• js_ReaScriptAPI: optional – install it via ReaPack on this Mac"
    end
  end
end

-- 2. Engine regisztrálása
local engine = dir .. "Console_Engine.lua"
if not reaper.file_exists(engine) then
  reaper.MB("Console_Engine.lua was not found next to the script.", "IYLAV AUDIO Extension – installer", 0)
  return
end
local cmd = reaper.AddRemoveReaScript(true, 0, engine, true)
if cmd == 0 then
  reaper.MB("Could not register Console_Engine.lua.", "IYLAV AUDIO Extension – installer", 0)
  return
end
local named = reaper.ReverseNamedCommandLookup(cmd)
log[#log + 1] = "✓ Console_Engine registered (_" .. named .. ")"

-- 2b. Reverb presetek: a 9 preset a ReaVerbate saját listájába
do
  local okR, R = pcall(dofile, dir .. "reverb_lib.lua")
  if okR and R then
    reaper.Undo_BeginBlock()
    local okp, msg = R.install_presets()
    reaper.Undo_EndBlock("Install reverb presets", -1)
    log[#log + 1] = (okp and "✓ " or (okp == nil and "• " or "✗ ")) .. "Reverb presets: " .. msg
  end
end

-- 2c. Console Mixer ablak regisztrálása
local mx = dir .. "Console_Mixer.lua"
if reaper.file_exists(mx) then
  local mcmd = reaper.AddRemoveReaScript(true, 0, mx, true)
  if mcmd ~= 0 then
    log[#log + 1] = "✓ Console_Mixer action registered (in the Actions list: \"Console_Mixer\")"
    local nm = reaper.ReverseNamedCommandLookup(mcmd)
    if nm then reaper.SetExtState("Console", "mixer_cmd", nm, true) end   -- a motor ezzel nyitja meg a Console-t
  end
end

-- 2c1a. sávnézet: a teljes REAPER-funkció (sáv hozzáadása / törlése / duplikálása) újra szabad
-- (1.78.1). A "csak a Console-ban" zár a Console Mixer menüjében továbbra is bekapcsolható.
if reaper.GetExtState("Console", "tcp_free_once") ~= "1" then
  reaper.SetExtState("Console", "tcp_lock", "0", true)
  local TBm = dofile(dir .. "toolbar_lib.lua")
  if TBm.unlock_empty_tcp() then log[#log + 1] = "✓ Track view: the + (add track) button under the tracks is back (after a REAPER restart)" end
  log[#log + 1] = "✓ Track view: adding / deleting / duplicating tracks works there again (no more notices)"
  reaper.SetExtState("Console", "tcp_free_once", "1", true)
end

-- 2c1b. Chord keys (egy ujjas akkordok): akció a MIDI-szerkesztő és a fő szakaszban, gomb a MIDI-eszköztáron (egyszer)
do
  local path = dir .. "IYLAV - Chord keys.lua"
  if reaper.file_exists(path) then
    reaper.AddRemoveReaScript(true, 0, path, true)
    local id = reaper.AddRemoveReaScript(true, 32060, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      if nm then reaper.SetExtState("Console", "chordkeys_cmd", nm, true) end
      log[#log + 1] = "✓ Chord keys action registered (\"IYLAV - Chord keys\")"
      if nm and reaper.GetExtState("Console", "chordkeys_tb_once") ~= "1" then
        local TBm = dofile(dir .. "toolbar_lib.lua")
        if TBm.add_midi_button(nm, "Chord keys", "the_flow_chord_keys.png") then
          log[#log + 1] = "✓ MIDI editor toolbar: Chord keys button added (after the next REAPER restart)"
          reaper.SetExtState("Console", "chordkeys_tb_once", "1", true)
        end
      end
    end
  end
end

-- 2c2. step sequencer: kapcsoló-akció a MIDI-szerkesztő szakaszában (az eszköztár-gombot a motor teszi fel)
do
  local path = dir .. "IYLAV - Step sequencer.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 32060, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      if nm then reaper.SetExtState("Console", "steps_cmd", nm, true) end
      log[#log + 1] = "✓ Step sequencer action registered (MIDI editor: \"IYLAV - Step sequencer\")"
      -- once: the Steps button on the MIDI editor toolbar (default toolbar written with it, or appended)
      if nm and reaper.GetExtState("Console", "steps_tb_once") ~= "1" then
        local TBm = dofile(dir .. "toolbar_lib.lua")
        if TBm.install_midi_steps(nm) then log[#log + 1] = "✓ MIDI editor toolbar: Steps button added (after the next REAPER restart)" end
        reaper.SetExtState("Console", "steps_tb_once", "1", true)
      end
    end
  end
end

-- 2c3. Velocity & CC (CC scale until 1.101.483): arányos MIDI CC / velocity szerkesztés (MIDI-szerkesztő akció + gomb egyszer)
do
  local path = dir .. "IYLAV - Velocity and CC.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 32060, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      log[#log + 1] = "✓ Velocity & CC action registered (MIDI editor: \"IYLAV - Velocity and CC\")"
      if nm and reaper.GetExtState("Console", "ccscale_tb_once") ~= "1" then
        local TBm = dofile(dir .. "toolbar_lib.lua")
        if TBm.append_midi_button(nm, "Velocity & CC", "the_flow_cc_scale.png") then
          log[#log + 1] = "✓ MIDI editor toolbar: Velocity & CC button added (after the next REAPER restart)"
        end
        reaper.SetExtState("Console", "ccscale_tb_once", "1", true)
      end
    end
  end
end

-- 2c3a. IYLAV – Drum Sampler (fő szakasz): akció a dobsávok létrehozásához / a kit letöltéséhez
do
  local path = dir .. "IYLAV - Drum Sampler.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      if nm then reaper.SetExtState("Console", "drumsampler_cmd", nm, true) end
      log[#log + 1] = "✓ Drum Sampler action registered (\"IYLAV - Drum Sampler\")"
    end
  end
end

-- 2c3a3c. IYLAV – Backing Track: the band window
do
  local path = dir .. "IYLAV - Backing Track.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then log[#log + 1] = "✓ Backing Track action registered (\"IYLAV - Backing Track\")" end
  end
end

-- 2c3a3d. IYLAV's window for REAPER's plug-ins (1.101.475); the Console opens it
do
  local path = dir .. "IYLAV - Plug-in window.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then log[#log + 1] = "✓ Plug-in window action registered (\"IYLAV - Plug-in window\")" end
  end
end

-- 2c3a3e. IYLAV's window for a track's routing; the AUX SENDS title opens it
do
  local path = dir .. "IYLAV - Routing.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then log[#log + 1] = "✓ Routing window action registered (\"IYLAV - Routing\")" end
  end
end

-- 2c3a3b. IYLAV – Bass: an action that adds the bass track
do
  local path = dir .. "IYLAV - Bass.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then log[#log + 1] = "✓ Bass action registered (\"IYLAV - Bass\")" end
  end
end

-- 2c3a3. IYLAV – Keys (fő szakasz): akció a zongora / e-zongora sáv létrehozásához
do
  local path = dir .. "IYLAV - Keys.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then log[#log + 1] = "✓ Keys action registered (\"IYLAV - Keys\")" end
  end
end

-- 2c3b. Phase align (fő szakasz) – a Console Mixer sávnév-menüje a parancsnév alapján hívja
do
  local path = dir .. "IYLAV - Phase align.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      if nm then reaper.SetExtState("Console", "phase_cmd", nm, true) end
      log[#log + 1] = "✓ Phase align action registered (\"IYLAV - Phase align\")"
    end
  end
end

-- 2c3c. Vocal Auto-Level (fő szakasz) – a Console Mixer sávnév-menüje hívja
do
  local path = dir .. "IYLAV - Vocal Auto-Level.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      if nm then reaper.SetExtState("Console", "rider_cmd", nm, true) end
      log[#log + 1] = "✓ Vocal Auto-Level action registered (\"IYLAV - Vocal Auto-Level\")"
    end
  end
end

-- 2c3d. Option (Alt) + egérgörgő a sáv fölött = annak a sávnak a magassága. A bekötést (reaper-kb.ini) az Engine
-- végzi REAPER-induláskor, amíg a gesztus egyszer nem működött – így egy később mentett billentyűtérkép sem tünteti el.
do
  local path = dir .. "IYLAV - Track height (mousewheel).lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then
      reaper.SetExtState("Console", "altwheel_cmd", nm, true)
      if reaper.GetExtState("Console", "alt_wheel_ok") ~= "1" then
        log[#log + 1] = "✓ Option + mouse wheel over a track = that track's height (after the next REAPER restart)"
      end
    end
  end
end

-- 2c3e. Option (Alt) + dupla kattintás a sáv paneljén (TCP) = nagyított „szerkesztő” nézet (egér-módosító, egyszer)
do
  local path = dir .. "IYLAV - Track zoom.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm and reaper.SetMouseModifier and reaper.GetExtState("Console", "tzoom_mm_ok") ~= "1" then
      -- REAPER's spelling of a script ID in a mouse modifier is not documented clearly: try the forms in turn and keep
      -- the first one that GetMouseModifier gives back
      local id_num = reaper.NamedCommandLookup("_" .. nm)
      local forms = { "_" .. nm, nm, "_" .. nm .. " c", nm .. " c", tostring(id_num) .. " c", tostring(id_num) }
      local got = {}
      for _, ctx in ipairs({ "MM_CTX_TCP_DBLCLK", "MM_CTX_ITEM_DBLCLK", "MM_CTX_TRACK_DBLCLK" }) do   -- panel, item, lane
        local cur = reaper.GetMouseModifier and reaper.GetMouseModifier(ctx, 4) or ""
        local res = "the user's own – left alone"
        if not tostring(cur):find("_", 1, true) then
        res = "-"
        for _, fm in ipairs(forms) do
          reaper.SetMouseModifier(ctx, 4, fm)                          -- 4 = Alt / Option
          local g = reaper.GetMouseModifier and reaper.GetMouseModifier(ctx, 4) or ""
          if g ~= "" and g ~= "0" and g ~= "-1" then res = fm .. " → " .. g; break end
        end
        end
        got[#got + 1] = ctx .. ": " .. res
      end
      log[#log + 1] = "  mouse modifiers (Opt): " .. table.concat(got, ", ")
      if not table.concat(got):find(": %-") then reaper.SetExtState("Console", "tzoom_mm_ok", "1", true) end
      log[#log + 1] = "✓ Option + double-click on a track (panel, item or lane) = zoom onto that track (again = back)"
    end
  end
end

-- 2c3e1. IYLAV - Track menu: Cmd + double-click on a track's panel (once; only when nothing is set there)
do
  local path = dir .. "IYLAV - Track menu.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then
      log[#log + 1] = "✓ Track menu action registered (\"IYLAV - Track menu\")"
      ONCE("trackmenu_mm", function()
        if not (reaper.SetMouseModifier and reaper.GetMouseModifier) then return false end
        local ctx, cur = "MM_CTX_TCP_DBLCLK", reaper.GetMouseModifier("MM_CTX_TCP_DBLCLK", 2) or ""   -- 2 = Cmd / Ctrl
        if cur:find(nm, 1, true) then return true end
        if cur:find("_RS", 1, true) then log[#log + 1] = "  Cmd + double-click on the track panel is the user's own – left alone"; return true end
        reaper.SetMouseModifier(ctx, 2, "_" .. nm)
        local ok = (reaper.GetMouseModifier(ctx, 2) or ""):find(nm, 1, true) ~= nil
        if ok then log[#log + 1] = "✓ Cmd + double-click on a track's panel = IYLAV's track menu (was: " .. (cur ~= "" and cur or "nothing") .. ")" end
        return ok
      end)
    end
  end
end

-- 2c3e2. IYLAV - Folder open-close: double-click on a folder track's panel (once; only over REAPER's own setting)
do
  local path = dir .. "IYLAV - Folder open-close.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then
      ONCE("folder_dbl", function()
        if not (reaper.SetMouseModifier and reaper.GetMouseModifier) then return false end
        local ctx = "MM_CTX_TCP_DBLCLK"
        local cur = reaper.GetMouseModifier(ctx, 0) or ""
        if cur:find(nm, 1, true) then return true end
        if cur ~= "" and cur ~= "-1" and cur ~= "1 m" then log[#log + 1] = "  Double-click on the track panel is the user's own (" .. cur .. ") – left alone"; return true end
        reaper.SetMouseModifier(ctx, 0, "_" .. nm)
        local ok = (reaper.GetMouseModifier(ctx, 0) or ""):find(nm, 1, true) ~= nil
        if ok then log[#log + 1] = "✓ Double-click on a folder track's panel opens / closes the folder (was: " .. (cur ~= "" and cur or "nothing") .. ")" end
        return ok
      end)
    end
  end
end

-- 2c3f. alapértelmezett fade-ek ki (szerkesztés, import, felvétel) – a loopok illeszkedjenek, egyszer
-- the empty band above the ruler: the region / marker lanes are collapsed, markers and regions show in the ruler itself . Done only when a matching action was found; every ruler-lane action is logged.
ONCE("ruler_lanes_off_once", function()
  local sec = reaper.SectionFromUniqueID(0)
  local i, found = 0, 0
  while true do
    local cid = reaper.kbd_enumerateActions(sec, i)
    if not cid or cid == 0 then break end
    local t = reaper.kbd_getTextFromCmd(cid, sec) or ""
    local l = t:lower()
    if l:find("ruler", 1, true) and l:find("lane", 1, true) then
      local st = reaper.GetToggleCommandState(cid)
      log[#log + 1] = "  ruler action: " .. t .. " (state " .. st .. ")"
      if (l:find("region", 1, true) or l:find("marker", 1, true)) and not l:find("tempo", 1, true) then
        found = found + 1
        if st == 1 then reaper.Main_OnCommand(cid, 0); log[#log + 1] = "✓ Ruler: " .. t .. " – off" end
      end
    end
    i = i + 1
  end
  return found > 0
end)
-- time everywhere: REAPER's ruler and transport in
-- Minutes:Seconds – found by action name; once (he may switch it back from the ruler's right-click menu)
ONCE("ruler_time_once", function()
  local sec = reaper.SectionFromUniqueID(0)
  local i = 0
  while true do
    local cid = reaper.kbd_enumerateActions(sec, i)
    if not cid or cid == 0 then break end
    local t = reaper.kbd_getTextFromCmd(cid, sec) or ""
    if t:find("^View: Time unit for ruler:") and t:find("Minutes:Seconds", 1, true) and not t:find("Measures", 1, true) then
      if reaper.GetToggleCommandState(cid) ~= 1 then reaper.Main_OnCommand(cid, 0) end
      log[#log + 1] = "✓ Ruler / transport time unit: Minutes:Seconds"
      return true
    end
    i = i + 1
  end
  return false
end)
if reaper.GetExtState("Console", "deffade_off_once") ~= "1" then
  local sec = reaper.SectionFromUniqueID(0)
  local want = { ["Item: Disable default fade-in/fade-out when editing media items"] = true,
                 ["Item: Disable default fade-in/fade-out when importing media items"] = true,
                 ["Item: Disable default fade-in/fade-out when recording media items"] = true }
  local done, i = 0, 0
  while true do
    local cid = reaper.kbd_enumerateActions(sec, i)
    if not cid or cid == 0 then break end
    if want[reaper.kbd_getTextFromCmd(cid, sec)] then reaper.Main_OnCommand(cid, 0); done = done + 1 end
    i = i + 1
  end
  if done > 0 then log[#log + 1] = "✓ Default item fades off (editing, importing, recording) – loops join cleanly" end
  reaper.SetExtState("Console", "deffade_off_once", "1", true)
end

-- 2c3i. "IYLAV - Name tracks from audio" action (Actions list)
do
  local path = dir .. "IYLAV - Name tracks from audio.lua"
  if reaper.file_exists(path) and reaper.GetExtState("Console", "namefa_cmd") == "" then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then reaper.SetExtState("Console", "namefa_cmd", nm, true); log[#log + 1] = "✓ Name tracks from audio action registered" end
  end
end

-- 2c3h0. "IYLAV - Downloads": sample sets and extras in one window; offered once after the first installation (Console_Engine opens it)
do
  local path = dir .. "IYLAV - Downloads.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then
      reaper.SetExtState("Console", "downloads_cmd", nm, true); log[#log + 1] = "✓ Downloads action registered (\"IYLAV - Downloads\")"
      if first_install then reaper.SetExtState("Console", "downloads_offer", "1", true) end
    end
  end
end

-- 2c3h. "IYLAV - Report a problem" action (Actions list)
do
  local path = dir .. "IYLAV - Report a problem.lua"
  if reaper.file_exists(path) and reaper.GetExtState("Console", "report_cmd") == "" then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then reaper.SetExtState("Console", "report_cmd", nm, true); log[#log + 1] = "✓ Report a problem action registered" end
  end
end

-- 2c3i. "IYLAV - Copy selection to main playlist" + Ctrl+Option+V (Pro Tools comping shortcut)
do
  local path = dir .. "IYLAV - Copy selection to main playlist.lua"
  if reaper.file_exists(path) and reaper.GetExtState("Console", "promote_cmd") == "" then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    local nm = id and id ~= 0 and reaper.ReverseNamedCommandLookup(id)
    if nm then
      reaper.SetExtState("Console", "promote_cmd", nm, true)
      local okk, added = pcall(function() return not own_setup and dofile(dir .. "toolbar_lib.lua").ensure_promote_key(nm) end)
      log[#log + 1] = "✓ Copy selection to main playlist registered" .. ((okk and added) and " (Ctrl+Option+V – active after a REAPER restart)" or "")
    end
  end
end

-- 2c3g. REAPER splash (logo) off at start and while projects load / close – the user's choice, once
-- set_config_var_string(name, value, persist): persist 1 = global preference written to reaper.ini, 3 = ini only
if reaper.GetExtState("Console", "splash_off_once") ~= "1" and reaper.set_config_var_string then
  reaper.SetExtState("Console", "splash_off_once", "1", true)
  local res = {}
  for _, v in ipairs({ "splash", "splash2", "splashanim" }) do
    local okc, r = pcall(reaper.set_config_var_string, v, "0", 1)
    if not okc or r == 0 then okc, r = pcall(reaper.set_config_var_string, v, "0", 3) end
    local _, now = pcall(reaper.get_config_var_string, v)
    res[#res + 1] = v .. "=" .. tostring(now) .. (okc and "" or " (error)")
  end
  log[#log + 1] = "✓ REAPER splash screen (logo) off – " .. table.concat(res, ", ")
end

-- 2c4. Console view (egy monitor: dokkolt / ablak) – akció + gomb a felső eszköztár végén (egyszer)
do
  local path = dir .. "IYLAV - Console view.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then
      local nm = reaper.ReverseNamedCommandLookup(id)
      if nm then reaper.SetExtState("Console", "view_cmd_name", nm, true) end
      log[#log + 1] = "✓ Console view action registered (\"IYLAV - Console view\")"
    end
  end
end

-- 2c5. Grid box a fő eszköztáron (szerkesztéshez a sávnézetben is) – akció + gomb (egyszer)
do
  local path = dir .. "IYLAV - Grid.lua"
  if reaper.file_exists(path) then
    local id = reaper.AddRemoveReaScript(true, 0, path, true)
    if id and id ~= 0 then log[#log + 1] = "✓ Grid action registered (\"IYLAV - Grid\")" end
  end
end

-- 2c3. AI actions
do
  local n = 0
  for _, f in ipairs({ "IYLAV - Audio to MIDI.lua", "IYLAV - Stem separation.lua", "IYLAV - Chord extraction.lua" }) do
    local path = dir .. f
    if reaper.file_exists(path) and reaper.AddRemoveReaScript(true, 0, path, true) ~= 0 then n = n + 1 end
  end
  if n > 0 then log[#log + 1] = "✓ AI actions registered: \"IYLAV - Audio to MIDI\", \"IYLAV - Stem separation\"" end
end

-- 2c2. TRAINER companion actions (billentyű / pedál)
do
  local n = 0
  for _, f in ipairs({ "Start pause resume", "Back one step", "Advance one step", "Toggle hold", "Stop" }) do
    local path = dir .. "Console_Trainer - " .. f .. ".lua"
    if reaper.file_exists(path) and reaper.AddRemoveReaScript(true, 0, path, f == "Stop") ~= 0 then n = n + 1 end
  end
  if n > 0 then log[#log + 1] = "✓ TRAINER actions registered (" .. n .. "): \"Console_Trainer - …\" in the Actions list" end
end

-- Cmd+Z / Cmd+Shift+Z: undo / redo in the main window (written after the registrations, logged what was there)
if reaper.GetExtState("Console", "undo_keys_once") ~= "1" then
  local okk, before, changed = pcall(function() return dofile(dir .. "toolbar_lib.lua").ensure_undo_keys() end)
  if okk then
    log[#log + 1] = "  undo keys before: " .. ((before and #before > 0) and table.concat(before, " | ") or "REAPER default")
    if changed then log[#log + 1] = "✓ Cmd+Z = undo, Cmd+Shift+Z = redo (after the next REAPER restart)" end
  end
  if okk then reaper.SetExtState("Console", "undo_keys_once", "1", true) end   -- a failed run is tried again (2026-12-19 review)
end
-- Option + mouse wheel: written after all script registrations (each registration saves the key map again)
do
  local nm = reaper.GetExtState("Console", "altwheel_cmd")
  if nm ~= "" and reaper.GetExtState("Console", "alt_wheel_ok") ~= "1" then
    pcall(function() dofile(dir .. "toolbar_lib.lua").ensure_alt_wheel(nm) end)
  end
end


-- diagnostics (every run): how REAPER stored IYLAV's mouse / key assignments → install.log
do
  local d = {}
  if reaper.GetMouseModifier then
    for _, ctx in ipairs({ "MM_CTX_TCP_DBLCLK", "MM_CTX_ITEM_DBLCLK", "MM_CTX_TRACK_DBLCLK", "MM_CTX_TCP_MOUSEWHEEL" }) do
      d[#d + 1] = ctx .. "(Opt)=" .. tostring(reaper.GetMouseModifier(ctx, 4))
    end
  end
  local kf = io.open(res .. sep .. "reaper-kb.ini", "r")
  if kf then
    local t = kf:read("a"); kf:close()
    for l in t:gmatch("[^\n]+") do
      if l:match("^KEY 255 250 ") or l:match("^KEY 9 90 ") or l:match("^KEY 13 90 ") then d[#d + 1] = l end
    end
  end
  log[#log + 1] = "  diag: " .. table.concat(d, " | ")
end

-- 3. __startup.lua
local startup = res .. sep .. "Scripts" .. sep .. "__startup.lua"
local content = ""
local fr = io.open(startup, "r")
if fr then content = fr:read("*a"); fr:close() end
local marker = "-- Console_Engine autostart"
-- a korábban (esetleg más mappából) regisztrált motor azonosítója, hogy le lehessen állítani
local old_named = content:match(marker:gsub("%p", "%%%0") .. '\n[^\n]*NamedCommandLookup%("_([^"]+)"%)')
content = content:gsub("\n?" .. marker:gsub("%p", "%%%0") .. "\n[^\n]*\n?", "\n")
-- az "Install IYLAV AUDIO Extension.command" egyszeri telepítő-sora (ha volt): a telepítés megtörtént, már nem kell
local once = "-- Console_Install (one-time)"
content = content:gsub("\n?" .. once:gsub("%p", "%%%0") .. "\n[^\n]*\n?", "\n")
-- a korábbi átírások után felgyűlt üres sorok összevonása
content = content:gsub("\n%s*\n[%s\n]*\n", "\n\n")
content = content .. "\n" .. marker .. "\n"
        .. 'reaper.Main_OnCommand(reaper.NamedCommandLookup("_' .. named .. '"), 0)\n'
local fw = io.open(startup, "w")
if fw then fw:write(content); fw:close(); log[#log + 1] = "✓ auto-start: Scripts/__startup.lua"
else log[#log + 1] = "✗ __startup.lua cannot be written" end

-- 3b. monitoring FX: REAPER keeps running the old compiled code of a JSFX that is already loaded, so after an
-- update IYLAV's own monitoring plug-ins are loaded again from the new file – same place, same settings, same on / off, same name
do
  local m = reaper.GetMasterTrack(0)
  local own = { "Console_Monitor.jsfx" }
  local LONG = { ["Console_Monitor.jsfx"] = "console monitor" }
  local n = m and reaper.TrackFX_GetRecCount(m) or 0
  local done = 0
  for k = n - 1, 0, -1 do
    local fx = 0x1000000 + k
    local _, ident = reaper.TrackFX_GetNamedConfigParm(m, fx, "fx_ident")
    local file
    for _, f in ipairs(own) do if (ident or ""):find(f, 1, true) then file = f end end
    if not file and reaper.TrackFX_GetNumParams(m, fx) <= 3 then        -- a placeholder that could not be loaded: known by its name only
      local _, nm = reaper.TrackFX_GetFXName(m, fx, "")
      for _, f in ipairs(own) do if ((nm or "") .. " " .. (ident or "")):lower():find(LONG[f], 1, true) then file = f end end
    end
    if file then
      local vals, np = {}, reaper.TrackFX_GetNumParams(m, fx)
      for p = 0, np - 1 do vals[p] = reaper.TrackFX_GetParamNormalized(m, fx, p) end
      local en = reaper.TrackFX_GetEnabled(m, fx)
      local _, rn = reaper.TrackFX_GetNamedConfigParm(m, fx, "renamed_name")
      local nk = reaper.TrackFX_AddByName(m, "JS:" .. file, true, -1000 - k)
      -- a new instance that is only a placeholder (REAPER could not load it) goes again: the old one with its settings stays (1.101.477)
      if nk and nk >= 0 and reaper.TrackFX_GetNumParams(m, 0x1000000 + nk) <= 3 then
        reaper.TrackFX_Delete(m, 0x1000000 + nk)
        log[#log + 1] = "✗ Monitoring FX: " .. file .. " cannot be loaded – the one that is there stays"
        nk = -1
      end
      if nk and nk >= 0 then
        local nfx = 0x1000000 + nk
        if np > 3 then for p = 0, math.min(np, reaper.TrackFX_GetNumParams(m, nfx)) - 1 do reaper.TrackFX_SetParamNormalized(m, nfx, p, vals[p]) end end
        reaper.TrackFX_SetEnabled(m, nfx, en)
        if rn and rn ~= "" and rn ~= "Console Monitor" then reaper.TrackFX_SetNamedConfigParm(m, nfx, "renamed_name", rn)
        elseif file == "Console_Monitor.jsfx" then reaper.TrackFX_SetNamedConfigParm(m, nfx, "renamed_name", "IYLAV – Console Monitor") end
        reaper.TrackFX_Delete(m, 0x1000000 + nk + 1)       -- the old instance moved one place down
        done = done + 1
      end
    end
  end
  if done > 0 then log[#log + 1] = "✓ Monitoring FX: " .. done .. " IYLAV plug-in(s) reloaded with the new version (settings kept)" end
end

-- 4. indítás most; ha egy korábbi verzió fut, leállítja és az újat indítja
local alive = tonumber(reaper.GetExtState("Console", "alive")) or 0
local running = reaper.time_precise() - alive <= 3
local function start() reaper.Main_OnCommand(cmd, 0) end
if running then
  local stop_cmd = cmd
  if old_named and old_named ~= named then         -- másik mappából futó régi motor
    local oc = reaper.NamedCommandLookup("_" .. old_named)
    if oc ~= 0 then stop_cmd = oc end
  end
  reaper.Main_OnCommand(stop_cmd, 0)               -- a futó példány leállítása
  local t0 = reaper.time_precise()
  local function wait()
    local a = tonumber(reaper.GetExtState("Console", "alive")) or 0
    if a == 0 or reaper.time_precise() - t0 > 2 then start() else reaper.defer(wait) end
  end
  reaper.defer(wait)
  log[#log + 1] = "✓ running engine restarted with the new version"
else
  start()
end

-- rövid összefoglaló (a macOS ablaka nem méretezhető: a hosszú lista lelógna a képernyőről)
do
  local ok_n, bad = 0, {}
  for _, l in ipairs(log) do
    if l:sub(1, 3) == "✓" then ok_n = ok_n + 1 else bad[#bad + 1] = l end
  end
  local vf = io.open(dir .. "VERSION"); local ver = vf and vf:read("l") or "?"; if vf then vf:close() end
  -- short and readable: the details (steps, diagnostics) only go to ~/Reaper/Console/install.log
  local fails = 0
  for _, l in ipairs(bad) do if l:find("^%s*✗") then fails = fails + 1 end end
  local msg = "IYLAV " .. ver .. " is installed."
  if own_setup and first_install then msg = msg .. "\n\nThe Console opens by itself. Its action is called Console_Mixer." end
  if fails > 0 then msg = msg .. "\n\n" .. fails .. " step(s) need attention – details: ~/Reaper/Console/install.log" end
  -- a teljes lista a REAPER konzolra helyett a ~/Reaper/Console/install.log fájlba
  local home = os.getenv("HOME")
  if home then
    reaper.RecursiveCreateDirectory(home .. "/Reaper/Console", 0)
    local lf = io.open(home .. "/Reaper/Console/install.log", "w")
    if lf then lf:write(os.date("%Y-%m-%d %H:%M") .. "  version " .. ver .. "\n" .. table.concat(log, "\n") .. "\n"); lf:close() end
  end
  local need = false
  for _, l in ipairs(log) do if l:find("after the next REAPER restart", 1, true) then need = true end end
  if need and reaper.GetOS():find("OSX") or need and reaper.GetOS():find("mac") then
    if reaper.MB(msg .. "\n\nRestart REAPER now?", "IYLAV AUDIO Extension – installer", 4) == 6 then
      reaper.ExecProcess('/usr/bin/nohup /bin/sh "' .. dir .. 'restart_reaper.sh"', -1)
      reaper.defer(function() reaper.Main_OnCommand(40004, 0) end)
    end
  elseif first_install or fails > 0 then
    reaper.MB(msg, "IYLAV AUDIO Extension – installer", 0)
  else      -- an update with nothing to decide: a notice that goes away by itself. A message box stops every script until it is
            -- closed – it hid behind REAPER's window and the Console stood still
    reaper.SetExtState("Console", "notice_req", msg, false)
  end
end
