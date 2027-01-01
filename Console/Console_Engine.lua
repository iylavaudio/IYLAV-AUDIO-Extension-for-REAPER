-- Console_Engine.lua
-- Egyetlen háttérscript a Channel Strip és a Master Channel panelekhez.
--  * Ha egy sávra felteszed a "Channel Strip" JSFX-et, mögé automatikusan felépíti a
--    Strip Filters / Strip Gate / Strip Comp / Strip EQ láncot.
--  * Ha a masterre felteszed a "Master Channel" JSFX-et, felépíti a master láncot
--    (EQ, Bus Comp, Multiband, Limiter, four free places and a TAPE place for your own plug-ins, meters).
--  * Minden projektben (új és korábban mentett is) magától felteszi a Master Channelt a masterre.
--  * Minden sávra (új és megnyitott projektben is) magától felteszi a Channel Stripet (az AUX buszokra nem).
--  * Sávnév szerint (Drums, Bass, Guitar, Lead Vocal, Background Vocal, Synths) színt ad a sávnak
--    és betölti a hangszerhez illő Channel Strip presetet.
--  * Kezeli az AUX sendeket, a buszsávokat és a panel AUX RETURN oszlopát.
--  * Az AUX buszokra (GROUP 1–4, REVERB, DELAY) "Bus Channel" panelt tesz (bus comp + EQ + de-esser).
--  * A panelek tekerőit átviszi a pluginokba, a GR-t visszaküldi a panelre, kezeli a mérőablakokat.
-- A Console_Install.lua beállítja, hogy a REAPER indulásakor magától elinduljon.

-- ======== beállítások ========
local AUTO_MASTER = true     -- minden projektben automatikus Master Channel (false = kikapcsolva)
local AUTO_STRIP  = true     -- minden sávra automatikusan Channel Strip (false = kikapcsolva)
local AUTO_NAMES  = true     -- sávnév szerinti szín (false = kikapcsolva)
local AUTO_PRESETS = false   -- everything starts OFF – no automatic strip / master preset;
                             -- presets and modules are switched on by hand ("an empty sheet to start from")
local AUTO_MAXIMIZE = true   -- a főablak és a lebegő Mixer / Console Mixer kitölti a saját kijelzőjét
local MASTER_PRESET = "Mix Bus – Default (recommended)"   -- ez töltődik be automatikusan a Master Channelre
-- =============================

local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
pcall(function() dofile(dir .. "setup_lib.lua").at_start() end)
pcall(function() dofile(dir .. "flow_dialog.lua").install() end)   -- messages in IYLAV's own window (logo), not REAPER's
local L = dofile(dir .. "channel_strip_lib.lua")
local M = dofile(dir .. "master_channel_lib.lua")
local A = dofile(dir .. "aux_lib.lua")
local G = dofile(dir .. "group_bus_lib.lua")
local PR = dofile(dir .. "preset_lib.lua")
local WL = dofile(dir .. "window_lib.lua")
local IN = dofile(dir .. "insert_lib.lua")
local TH = dofile(dir .. "theme_lib.lua")
local GR = dofile(dir .. "grid_lib.lua")
local CH = dofile(dir .. "chord_lib.lua")
local NT = dofile(dir .. "notice_lib.lua")   -- értesítések a Console stílusában
-- STEP SEQUENCER a MIDI-szerkesztőben: hibája soha nem állíthatja le a motort (és vele a frissítőt)
local SQok, SQ = pcall(dofile, dir .. "step_lib.lua")
if not SQok then reaper.ShowConsoleMsg("[IYLAV] step sequencer could not load: " .. tostring(SQ) .. "\n"); SQ = nil end
if SQ then
  SQ.chord_key = function() return CH.key end
  SQ.audition = CH.audition_pitches
  SQ.audition_off = CH.audition_off
  pcall(SQ.cur_restore)   -- a rács után ottmaradt kurzorszínek (pl. összeomlás után) visszaállnak
end
local TR = dofile(dir .. "trainer_lib.lua")
do -- Hungarian message boxes when the user chose HU
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.hook_dialogs then LG.hook_dialogs() end
end
local UPD = dofile(dir .. "updater_lib.lua")   -- frissítés a GitHubról
UPD.notice = NT.show
-- virtuális MIDI-billentyűzet: indításkor a macOS billentyűzetkiosztásához igazítjuk (automatikus mód; a REAPER a következő indításkor olvassa be)
pcall(function() dofile(dir .. "toolbar_lib.lua").apply_vkb() end)
-- Option + mouse wheel = track height: keep the key-map line until the gesture has worked once
pcall(function()
  local nm = reaper.GetExtState("Console", "altwheel_cmd")
  if nm ~= "" and reaper.GetExtState("Console", "alt_wheel_ok") ~= "1" then dofile(dir .. "toolbar_lib.lua").ensure_alt_wheel(nm) end
end)
IN.L = L
PR.L = L
local CV = dofile(dir .. "convert_lib.lua").init({ L = L, G = G, M = M, A = A, PR = PR, IN = IN, dir = dir })   -- projects of older versions

reaper.gmem_attach(M.GMEM)

local _, _, sec, cmd = reaper.get_action_context()
if reaper.set_action_options then reaper.set_action_options(1) end
reaper.SetToggleCommandState(sec, cmd, 1); reaper.RefreshToolbar2(sec, cmd)
reaper.atexit(function()
  reaper.SetToggleCommandState(sec, cmd, 0); reaper.RefreshToolbar2(sec, cmd)
  reaper.SetExtState("Console", "alive", "0", false)
  if CH and CH.box_release then pcall(CH.box_release) end
  if NT then pcall(NT.hide) end
  if SQ then pcall(SQ.release) end
  if TR and TR.shutdown then pcall(TR.shutdown) end
  if SQ then pcall(SQ.cursor_back) end
end)

local function flag(key) local _, v = reaper.GetProjExtState(0, "Console", key) return v == "1" end
local function setflag(key) reaper.SetProjExtState(0, "Console", key, "1") end

-- Opcionális zár (Console Mixer menü): a TCP csak felvevő és szerkesztő, sáv hozzáadása / törlése / duplikálása ott visszavonódik.
-- A Console saját műveletei ("Console:", "IYLAV" …) és a Console-ból indított REAPER-parancsok (tcp_ok) kivételek.
-- REAPER főablak címsora: "REAPER v7.86 · IYLAV AUDIO Extension 1.38.0" (projektnév és licenc nélkül);
-- a REAPER időnként visszaírja a sajátját, ezért figyeljük
local TITLE = {}
local function title_tick(now)
  if not reaper.JS_Window_SetTitle or now - (TITLE.t or 0) < 0.3 then return end
  TITLE.t = now
  if not TITLE.want then
    local f = io.open(dir .. "VERSION"); local v = f and f:read("l") or ""; if f then f:close() end
    TITLE.want = "REAPER v" .. (reaper.GetAppVersion():match("^[%d%.]+") or "") .. "   ·   IYLAV AUDIO Extension " .. v
  end
  local main = reaper.GetMainHwnd()
  if main and reaper.JS_Window_GetTitle(main) ~= TITLE.want then reaper.JS_Window_SetTitle(main, TITLE.want) end
end

local TG = {}
-- csak a REAPER saját sáv-műveletei (pontos nevek eleje); minden más művelet érintetlen marad
local TG_BLOCK = { "^insert new track", "^insert track", "^add new track", "^add track", "^new track", "^insert virtual instrument",
  "^remove track", "^remove items/tracks", "^duplicate track", "^track: insert", "^track: remove", "^track: duplicate" }
local function track_set()
  local set = {}
  for k = 0, reaper.CountTracks(0) - 1 do set[reaper.GetTrackGUID(reaper.GetTrack(0, k))] = true end
  return set
end
local function tcp_guard()
  if reaper.GetExtState("Console", "tcp_lock") ~= "1" then TG.n = nil return end
  local pj = reaper.EnumProjects(-1)
  local n = reaper.CountTracks(0)
  local top = reaper.Undo_CanUndo2(0) or ""
  if TG.pj ~= pj or not TG.n then TG.pj, TG.n, TG.top, TG.set = pj, n, top, track_set() return end
  if n == TG.n then return end
  local now_set = track_set()
  -- a régi sávok közül egy sincs meg: projekt betöltése / új projekt – csak újraindul a figyelés
  local kept = false
  for g in pairs(TG.set) do if now_set[g] then kept = true break end end
  local t_ok = tonumber(reaper.GetExtState("Console", "tcp_ok")) or 0
  local redo = reaper.Undo_CanRedo2(0)
  local user_undo = redo ~= nil and redo ~= ""                  -- a felhasználó visszavont / újra végrehajtott
  if (kept or next(TG.set) == nil) and not user_undo and reaper.time_precise() - t_ok >= 3 then
    local l = top:lower()
    local named = false
    for _, pat in ipairs(TG_BLOCK) do if l:match(pat) then named = true break end end
    local hit = false
    if named then
      -- a REAPER saját sáv-parancsa (névvel a visszavonási listában): visszavonjuk, akár többször is
      local guard = 0
      repeat
        reaper.Main_OnCommand(40029, 0)
        guard = guard + 1
        n, top = reaper.CountTracks(0), reaper.Undo_CanUndo2(0) or ""
        local again = false
        if n ~= TG.n then
          local l2 = top:lower()
          for _, pat in ipairs(TG_BLOCK) do if l2:match(pat) then again = true break end end
        end
      until not again or guard >= 32
      hit = true
    end
    if n > TG.n then
      -- visszavonási pont nélküli beszúrás (pl. dupla kattintás az üres sávterületen): az új, üres,
      -- névtelen, effekt nélküli sávokat töröljük
      for k = reaper.CountTracks(0) - 1, 0, -1 do
        local tr = reaper.GetTrack(0, k)
        if not TG.set[reaper.GetTrackGUID(tr)] then
          local _, nm = reaper.GetTrackName(tr)
          local _, raw = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
          if raw == "" and reaper.CountTrackMediaItems(tr) == 0 then
            reaper.DeleteTrack(tr); hit = true
          end
        end
      end
      reaper.TrackList_AdjustWindows(false)
      n, top = reaper.CountTracks(0), reaper.Undo_CanUndo2(0) or ""
    end
    if hit then NT.show("Tracks can be added, deleted and duplicated only in the Console.") end
  end
  TG.n, TG.top, TG.set = n, top, track_set()
end

local function undo_wrap(name, fn)
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  fn()
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock(name, -1)
end

-- ---------------------------------------------------------------- régi panel-példányok frissítése
-- Ha egy panel régebbi kóddal fut, mint ami az Effects mappában van, a motor egyszer újratölti
-- a sávot. Ha a lemezen is régi fájl van, szól, hogy futtasd a telepítőt.
local vchecked, vtries, vwarned = {}, {}, {}
local function check_version(tr, fx, file, label)
  local g = reaper.TrackFX_GetFXGUID(tr, fx)
  if vchecked[g] then return end
  if L.panel_version(tr, fx) >= L.JS_VERSION then vchecked[g] = true return end
  if L.disk_version(file) < L.JS_VERSION then
    if not vwarned[file] then
      vwarned[file] = true
      reaper.MB("The Effects folder still has an old version of " .. label .. ".\n\nRun Console_Install.lua again "
        .. "(from the Scripts/Console folder updated with the new files).", "Console", 0)
    end
    vchecked[g] = true
    return
  end
  vtries[g] = (vtries[g] or 0) + 1
  if vtries[g] > 1 then
    if not vwarned["restart"] then
      vwarned["restart"] = true
      L.log(label .. ": the old panel was not refreshed – please restart REAPER.")
    end
    vchecked[g] = true
    return
  end
  undo_wrap(label .. ": update", function() L.reload_track(tr) end)
end

-- ---------------------------------------------------------------- strips
local cache = {}

local verc = {}
local function pver(tr, c, key)
  if (verc[key] or 0) < L.JS_VERSION then verc[key] = L.panel_version(tr, c) end
  return verc[key]
end
local ins_n, ins_publish, last_ins = 0, false, 0
local function do_track(tr)
  local c = L.find_ctrl(tr)
  if c < 0 then return end
  check_version(tr, c, L.CTRL_FILE, "Channel Strip")
  c = L.find_ctrl(tr)
  if c < 0 then return end
  local key = reaper.TrackFX_GetFXGUID(tr, c)

  -- új panel: lánc felépítése (egyszer; ha utána visszavonod, nem építi újra)
  if not flag("strip_" .. key) then
    if L.chain_missing(tr) then
      undo_wrap("Channel Strip: build chain", function() L.build(tr, c) end)
      c = L.find_ctrl(tr)
      setflag("cont_" .. key)
    end
    setflag("strip_" .. key)
  end
  -- korábbi, konténer nélküli lánc átrendezése a "Strip Modules" konténerbe (egyszer)
  if not flag("cont_" .. key) then
    if L.HAS_CONTAINERS and not L.chain_missing(tr) and L.find_top(tr, L.STRIP_CONT) < 0 then
      undo_wrap("Channel Strip: move modules into container", function() L.containerize(tr, c, L.STRIP_CONT, L.STRIP_ORDER) end)
      c = L.find_ctrl(tr)
    end
    setflag("cont_" .. key)
  end

  local v = L.read_ctrl(tr, c)
  local old = cache[key]
  -- kattintás a tekerőre -> számérték beírása
  if v[L.EDIT] >= 0.5 then
    reaper.TrackFX_SetParam(tr, c, L.EDIT - 1, 0)
    if old and v[L.EDIT] ~= old[L.EDIT] then
      local code = math.floor(v[L.EDIT] + 0.5)
      if code >= 161 and code <= 162 then                      -- gitár bemenet: DIRECT / GUITAR CHAIN
        IN.set_amp(tr, IN.AMP_ORDER[code - 160])
      elseif code >= 181 and code <= 195 then                  -- insert sorrend ▲ / ▼
        local list = IN.list(tr)
        local e = list[code >= 191 and code - 190 or code - 180]
        if e then IN.move_ins(tr, e.idx, code >= 191 and 1 or -1) end
      elseif code >= 140 and code <= 155 then                  -- INSERTS sor
        local list = IN.list(tr)
        if code == 140 then
          reaper.TrackFX_Show(tr, list[1] and list[1].idx or c, 1)   -- FX lánc ablak (ott: Add)
        elseif code <= 145 then
          local e = list[code - 140]; if e then L.toggle_window(tr, e.idx) end
        elseif code >= 151 then
          local e = list[code - 150]
          if e then reaper.TrackFX_SetEnabled(tr, e.idx, not reaper.TrackFX_GetEnabled(tr, e.idx)) end
        end
      elseif code >= 121 and code <= 126 then
        A.rename(code - 120)                                   -- send névtábla: busz átnevezése
      elseif code >= 100 then
        L.open_module(tr, code)
      else
        if code >= A.FIRST and code < A.FIRST + A.N then      -- send tekerő: busz + send létrehozása
          A.ensure_send(tr, code - A.FIRST + 1, v[code])
        end
        L.edit_param(tr, c, code, "Channel Strip")
      end
    end
    v[L.EDIT] = 0
  end
  -- the record arm is REAPER's own (the Console's REC key sets it on the track). Until 1.101.485 it was mirrored into the panel's hidden slider 40:
  -- with REAPER arming the selected track that made an undo step of every click on a track, and an undo armed the wrong one
  v[L.ARM] = old and old[L.ARM] or 0
  local pv = pver(tr, c, key)          -- the panel's version: which fields it has (used below)
  if not old then
    -- opened: what was set in the plug-ins' own windows stays (the panel takes it over)
    pcall(L.sync_strip_rea, tr, c, v)
    L.apply(tr, v, nil)
    A.pull(tr, c, v)             -- an existing send keeps its level, the knob follows; a missing one is made
    A.sync(tr, v, nil)
  else
    local changed, any = {}, false
    for i = 1, L.NUM do
      if math.abs(v[i] - old[i]) > 1e-6 then changed[i] = true; any = true end
    end
    for _, i in ipairs(L.EXTRA) do
      if v[i] and math.abs(v[i] - (old[i] or v[i])) > 1e-6 then changed[i] = true; any = true end
    end
    if any then L.apply(tr, v, changed); A.sync(tr, v, changed) end
    -- edits in the own Filter / Gate / Comp / De-Esser windows → the panel (1.101.341). 1.101.343: at most every 0.5 s per
    -- track – every poll on every track made the whole REAPER UI sluggish
    OWNBACK_T = OWNBACK_T or {}
    local tnow = reaper.time_precise()
    if not OWNBACK_T[key] then OWNBACK_T[key] = tnow - math.random() * 0.5 end   -- spread the tracks over the 0.5 s
    -- the track whose plug-in window was touched last follows at once, so its strip knobs turn with the window (1.101.469)
    local okt, tn = reaper.GetLastTouchedFX()
    local own = okt and tn and (tn & 0xFFFF) == math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER") + 0.5)
    if not any and tnow - OWNBACK_T[key] > (own and 0.05 or 0.5) then
      OWNBACK_T[key] = tnow
      pcall(L.sync_strip_rea, tr, c, v)          -- edits in the plug-ins' own windows → the panel
      A.pull(tr, c, v, true)                     -- send levels set in REAPER's or the Routing window, too; deleted sends
    end
  end
  cache[key] = v
  -- INSERTS közzététele a panelnek
  ins_n = ins_n + 1
  -- gitár bemenet / basszus pitch választó megjelenítése a panelen
  if pv >= 17 then
    local _, cat = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
    local function idx(list, m) for i, x in ipairs(list) do if x == m then return i end end return 1 end
    local a = (cat == "guitar" or cat == "bass") and idx(IN.AMP_ORDER, IN.amp_mode(tr)) or 0
    local b = 0                                    -- bass octave pitch removed (bass = guitar track since 2026-12-17)
    if math.floor(v[L.AMPSEL] + 0.5) ~= a then reaper.TrackFX_SetParam(tr, c, L.AMPSEL - 1, a) end
    if math.floor(v[L.BASSSEL] + 0.5) ~= b then reaper.TrackFX_SetParam(tr, c, L.BASSSEL - 1, b) end
  end
  if ins_n <= 64 and pv >= 16 then
    if math.floor(v[L.INSLOT] + 0.5) ~= ins_n then reaper.TrackFX_SetParam(tr, c, L.INSLOT - 1, ins_n) end
    if ins_publish then IN.publish(ins_n, IN.list(tr)) end
    -- fader és kimeneti csúcs a panel INPUT / auto-gain jelzéséhez
    local gb = 20000 + ins_n * 200
    local vol = reaper.GetMediaTrackInfo_Value(tr, "D_VOL")
    reaper.gmem_write(gb + 195, vol > 0.0000001 and 20 * math.log(vol, 10) or -150)
    local pk = math.max(reaper.Track_GetPeakInfo(tr, 0), reaper.Track_GetPeakInfo(tr, 1))
    reaper.gmem_write(gb + 196, pk > 0.0000001 and 20 * math.log(pk, 10) or -150)
  end
end

-- ---------------------------------------------------------------- master
local function proj_id()
  local proj, fn = reaper.EnumProjects(-1, "")
  return tostring(proj) .. (fn or "")
end

local function ensure_master()
  local mt = reaper.GetMasterTrack(0)
  local c = M.find_ctrl(mt)
  if c >= 0 then
    check_version(mt, c, M.CTRL_FILE, "Master Channel")
    c = M.find_ctrl(mt)
    if c < 0 then return end
    local guid = reaper.TrackFX_GetFXGUID(mt, c)
    local key = "master_" .. guid
    if not flag(key) then
      if M.chain_missing(mt) then
        undo_wrap("Master Channel: build chain", function() M.build(mt, c) end)
      end
      setflag(key)
    end
    -- korábbi, konténer nélküli master lánc átrendezése a "Master Modules" konténerbe (egyszer)
    local ckey = "mcont_" .. guid
    if not flag(ckey) then
      if L.HAS_CONTAINERS and not M.chain_missing(mt) and L.find_top(mt, M.CONT) < 0 then
        undo_wrap("Master Channel: move modules into container", function() M.containerize(mt) end)
      end
      setflag(ckey)
    end
    -- repairs; no "done" flag (projects made from one template share the master's GUID): looked at every 5 s
    MODS_TRIED_E = MODS_TRIED_E or {}
    local tnow = reaper.time_precise()
    if (MODS_TRIED_E[guid] or 0) < tnow - 5 and not M.chain_missing(mt) then
      MODS_TRIED_E[guid] = tnow
      M.name_analyzer(mt)
      -- first clear the duplicates the old bug left (old Master EQ + extra copies), then upgrade if still needed
      if #M.eq_dedupe_list(mt) > 1 then
        undo_wrap("Master Channel: remove duplicate Master EQ", function() M.eq_dedupe(mt) end)
      end
      -- exact copies in the other slots (1.101.422), once per opened project
      DEDUPED = DEDUPED or {}
      if DEDUPED[guid] ~= proj_id() then
        DEDUPED[guid] = proj_id()
        local n = 0
        undo_wrap("Master Channel: remove duplicate modules", function() n = M.dedupe(mt) end)
        if n > 0 then NT.show("Master: " .. n .. " duplicate module(s) removed\nAn earlier fault had added the same plug-in several times. Undo brings them back.", 9) end
      end
    end
  -- the "already done" mark lives in the project itself; removed by hand = not put back
  elseif AUTO_MASTER and not flag("master_auto") then
    -- a striphez hasonlóan: minden új és megnyitott projektben; ha a munkamenetben kiveszed, nem teszi vissza
    setflag("master_auto")                  -- one attempt per project (a failing build must not repeat every tick)
    undo_wrap("Insert Master Channel", function() M.build(mt, nil) end)
    M.new_master = M.new_master or {}
    M.new_master[proj_id()] = true          -- a frissen betett Master Channelen a limiter kikapcsolva indul
    local nc = M.find_ctrl(mt)
    if nc >= 0 then setflag("master_" .. reaper.TrackFX_GetFXGUID(mt, nc)) end
  end
  if c >= 0 and not flag("master_auto") then setflag("master_auto") end   -- an older project with its Master Channel

  -- Console Meter (LUFS / True Peak / korreláció / goniométer) a master lánc legvégére, projektenként egyszer
  local mc = M.find_ctrl(mt)
  if mc >= 0 and not flag("meter_auto") then
    setflag("meter_auto")
    if L.console_meter(mt) < 0 then undo_wrap("Master Channel: add Console Meter", function() L.add_console_meter(mt) end) end
  end

  -- master szín + alap master preset (egyszer projektenként, a kézi beállítást nem írja felül)
  local c2 = M.find_ctrl(mt)
  if AUTO_NAMES and c2 >= 0 then
    local _, prev = reaper.GetSetMediaTrackInfo_String(mt, "P_EXT:ConsoleCat", "", false)
    if prev ~= "master" then
      undo_wrap("Console: Master Channel – color and preset", function()
        reaper.SetTrackColor(mt, reaper.ColorToNative(200, 192, 176) | 0x1000000)
        local cur = PR.find("master", PR.current(mt))
        local fresh
        if cur then fresh = not PR.differs(mt, c2, "master", cur)
        else fresh = not PR.differs(mt, c2, "master", PR.FACTORY.master[1]) end
        local p = PR.find("master", MASTER_PRESET)
        if AUTO_PRESETS and p and fresh and not cur then PR.apply(mt, c2, "master", p) end
      end)
      reaper.GetSetMediaTrackInfo_String(mt, "P_EXT:ConsoleCat", "master", true)
    end
  end
  -- a limiter lookahead-je (~480 minta PDC) zavarja az élő felvételt: a frissen betett Master Channelen
  -- ki van kapcsolva (a LIMITER gombbal bármikor bekapcsolható, és úgy is marad)
  if c2 >= 0 and M.new_master and M.new_master[proj_id()] then
    M.new_master[proj_id()] = nil
    undo_wrap("Console: Master Channel – limiter off (live recording)", function()
      reaper.TrackFX_SetParam(mt, c2, M.S.l_in - 1, 0)
    end)
  end
end

-- ---------------------------------------------------------------- GROUP buszok (Group Bus panel)
local gcache = {}
-- egy busz-panel (Bus Channel) kezelése: k = 1..6 AUX busz, 10+ folder busz
local function process_bus(bt, k, at_end)
  local c = G.find_ctrl(bt)
  local tg = reaper.GetTrackGUID(bt)
  if c < 0 and not flag("grp_" .. tg) then
    undo_wrap(k >= 10 and "Folder: add bus compressor" or "Add Bus Channel panel", function() G.add_ctrl(bt, k, at_end) end)
    setflag("grp_" .. tg)
    c = G.find_ctrl(bt)
  end
  if c >= 0 then
    check_version(bt, c, G.CTRL_FILE, "Bus Channel")
    c = G.find_ctrl(bt)
  end
  if c < 0 then return end
  local key = reaper.TrackFX_GetFXGUID(bt, c)
  if math.floor((reaper.TrackFX_GetParam(bt, c, G.BUSK - 1)) + 0.5) ~= k then
    reaper.TrackFX_SetParam(bt, c, G.BUSK - 1, k)
  end
  if L.find_fx(bt, G.COMP) < 0 and not flag("grpb_" .. key) then
    undo_wrap("Bus Channel: build EQ + compressor", function() G.build(bt, c) end)
    setflag("grpb_" .. key)
    c = G.find_ctrl(bt)
  end
  if L.find_fx(bt, G.COMP) >= 0 and L.find_fx(bt, G.EQ) < 0 and not flag("grpeq_" .. key) then
    undo_wrap("Bus Channel: add EQ", function() G.add_eq(bt, c) end)
    setflag("grpeq_" .. key)
    gcache[key] = nil
  end
  local v = G.read_ctrl(bt, c)
  local old = gcache[key]
  if v[G.EDIT] >= 0.5 then
    reaper.TrackFX_SetParam(bt, c, G.EDIT - 1, 0)
    if old then
      local code = math.floor(v[G.EDIT] + 0.5)
      if code == 111 then G.open_eq(bt)
      elseif code == 107 then G.open_deesser(bt)
      elseif code >= 100 then G.open_comp(bt)
      else L.edit_param(bt, c, code, "Bus Channel", G.SPECIAL) end
    end
    v[G.EDIT] = 0
  end
  if not old then
    -- opened: what was set in the plug-ins' own windows stays, the panel takes it over; the panel writes the rest (1.101.471)
    local owned, ch = G.sync_back(bt, c, v), { open = true }
    for i = 1, G.NUM do if not owned[i] then ch[i] = true end end
    G.apply(bt, v, ch)
  else
    local changed, any = {}, false
    for i = 1, G.NUM do
      if i ~= G.EDIT and i ~= G.BUSK and i ~= 11 and math.abs(v[i] - old[i]) > 1e-6 then changed[i] = true; any = true end
    end
    if any then G.apply(bt, v, changed) elseif L.back_due(bt, key) then G.sync_back(bt, c, v) end
  end
  gcache[key] = v
  reaper.gmem_write(500 + k, G.gr(bt))
end

-- the tracks whose strip / bus / master plug-in windows are open follow them in every cycle instead of 2 times a second
-- (1.101.472; REAPER's plug-ins do not tell when a control is turned, so an open window is the sign). The list is renewed every 0.4 s.
local LIVE = { t = 0, list = {} }
local function live_follow(now)
  if now - LIVE.t > 0.4 then
    LIVE.t, LIVE.list = now, {}
    local last = -1            -- only tracks with an open plug-in window (reading REAPER's plug-ins costs more than a JSFX)
    local wtr = L.window_state()          -- the track in IYLAV's own plug-in window (1.101.475)
    local function open(tr, names)
      if wtr and wtr == reaper.GetTrackGUID(tr) then return true end
      for _, nm in ipairs(names) do
        local f = L.find_fx(tr, nm)
        if f >= 0 and reaper.TrackFX_GetFloatingWindow(tr, f) then return true end
      end
      return false
    end
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      local c, g = L.find_ctrl(tr), G.find_ctrl(tr)
      if c >= 0 and (i + 1 == last or open(tr, { L.FX.comp, L.FX.eq, L.FX.gate, L.FX.flt, L.DS })) then LIVE.list[#LIVE.list + 1] = { tr, 1 } end
      if g >= 0 and (i + 1 == last or open(tr, { G.COMP, G.EQ, G.DS })) then LIVE.list[#LIVE.list + 1] = { tr, 2 } end
    end
    local mt = reaper.GetMasterTrack(0)
    if last == 0 or open(mt, { M.FX.eq, M.FX.comp, M.FX.lim }) then LIVE.list[#LIVE.list + 1] = { mt, 3 } end
  end
  for _, e in ipairs(LIVE.list) do
    local tr = e[1]
    if reaper.ValidatePtr2(0, tr, "MediaTrack*") then
      if e[2] == 3 then M.live(tr) else
        local c = e[2] == 1 and L.find_ctrl(tr) or G.find_ctrl(tr)
        local v = c >= 0 and (e[2] == 1 and cache or gcache)[reaper.TrackFX_GetFXGUID(tr, c)]
        if v and e[2] == 1 then L.sync_strip_rea(tr, c, v)
        elseif v then G.sync_back(tr, c, v) end
      end
    end
  end
end

local function do_groups()
  for k = 1, 6 do
    local bt = A.bus(k, false)
    if bt then process_bus(bt, k, false) end
  end
  -- folder sávok: Channel Strip + busz-kompresszor (a strip után), group-ként a benne lévő sávokra
  local n = 0
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5 and L.find_ctrl(tr) >= 0 and not A.is_bus(tr) then
      n = n + 1
      if n <= 54 then process_bus(tr, 9 + n, true) end
    end
  end
end

-- ---------------------------------------------------------------- új sávok
local known, proj_key = {}, nil
-- IYLAV's own instruments react at once: a track with the
-- Drum Sampler or Keys gets "no anticipative FX" (I_PERFFLAGS bit 2), so a pad click / played note is not rendered
-- ahead of time (REAPER renders idle tracks up to ~200 ms early). Checked every 2 s, only sets the bit when missing.
local inst_rt_t = 0
local function instruments_realtime()
  local now = reaper.time_precise()
  if now - inst_rt_t < 2 then return end
  inst_rt_t = now
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.TrackFX_AddByName(tr, "JS:Flow_DrumSampler.jsfx", false, 0) >= 0 or reaper.TrackFX_AddByName(tr, "JS:Flow_Keys.jsfx", false, 0) >= 0
      or reaper.TrackFX_AddByName(tr, "JS:Flow_BassGuitar.jsfx", false, 0) >= 0 then
      local f = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_PERFFLAGS"))
      if f & 2 == 0 then reaper.SetMediaTrackInfo_Value(tr, "I_PERFFLAGS", f | 2) end
    end
  end
end


-- AUTOMATIC RECORD-ARM: REAPER's own track option B_AUTO_RECARM – the selected track is armed, the others are not.
-- P_EXT:IYLAVAutoArm on a track: 1 = set by us (switched off by hand afterwards: it stays off), 0 = taken off by the Console menu's switch
-- (ExtState auto_arm = 0), - = never (tracks IYLAV makes for playback). Not on buses, folders, tracks without an input or with another record
-- mode, the sampler's outputs, measuring / reference / backing / self-test tracks. Looked at when a track is new, when the project changed
-- (an undo can take the option off) and when the switch is turned.
local ARMK, arm_st, arm_n, arm_t = "P_EXT:IYLAVAutoArm", nil, -1, 0
local ARM_NO = { "P_EXT:FlowMeasure", "P_EXT:FlowDrumMic", "P_EXT:console_ref", "P_EXT:FlowBacking", "P_EXT:FlowChords", "P_EXT:FlowTestTone", "P_EXT:FlowSelftestT" }
local function auto_arm(tr, fresh, on)
  local function ext(k, v) local _, x = reaper.GetSetMediaTrackInfo_String(tr, k, v or "", v ~= nil); return x end
  local val = reaper.GetMediaTrackInfo_Value
  local mark = ext(ARMK)
  if not on then
    if mark == "1" and val(tr, "B_AUTO_RECARM") > 0.5 then
      reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", 0); reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 0); ext(ARMK, "0")
    end
    return
  end
  if mark ~= "" and mark ~= "0" then return end
  if A.is_bus(tr) or val(tr, "I_FOLDERDEPTH") == 1 or val(tr, "I_RECINPUT") < 0 or val(tr, "I_RECMODE") ~= 0 or ext("P_NAME"):find(" Out %d+/%d+$") then return end
  for _, k in ipairs(ARM_NO) do if ext(k) ~= "" then return end end
  ext(ARMK, "1")
  if val(tr, "B_AUTO_RECARM") > 0.5 then return end
  -- in this order: with the option on, a change of the arm would only switch the option off
  if fresh and reaper.IsTrackSelected(tr) and (reaper.GetPlayState() & 4) == 0 then reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1) end
  reaper.SetMediaTrackInfo_Value(tr, "B_AUTO_RECARM", 1)
end
local function auto_arm_all()
  if (reaper.GetPlayState() & 4) ~= 0 then return end
  local on, n, now = reaper.GetExtState("Console", "auto_arm") ~= "0", reaper.GetProjectStateChangeCount(0), reaper.time_precise()
  if on == arm_st and (n == arm_n or now - arm_t < 0.5) then return end
  arm_st, arm_t = on, now
  for i = 0, reaper.CountTracks(0) - 1 do auto_arm(reaper.GetTrack(0, i), false, on) end
  arm_n = reaper.GetProjectStateChangeCount(0)
end
-- MON on an unarmed track arms it "monitor only" (Console_Mixer, P_EXT:flow_monarm = the record mode before). The mode ends when the track is
-- disarmed, or when it is selected afterwards and REAPER arms it for real; here, because the strip need not be visible
local was_sel = {}
local function monitor_only()
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local sel = reaper.IsTrackSelected(tr)
    if reaper.GetMediaTrackInfo_Value(tr, "I_RECMODE") == 2 then
      local _, mo = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:flow_monarm", "", false)
      if mo ~= "" and (reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") < 0.5 or (sel and was_sel[tr] == false and reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") > 0.5)) then
        reaper.SetMediaTrackInfo_Value(tr, "I_RECMODE", tonumber(mo) or 0)
        reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:flow_monarm", "", true)
      end
    end
    was_sel[tr] = sel
  end
end

local function auto_strips()
  local proj, fn = reaper.EnumProjects(-1, "")
  local key = tostring(proj) .. (fn or "")
  local n = reaper.CountTracks(0)
  local arm_on, loaded = reaper.GetExtState("Console", "auto_arm") ~= "0", key ~= proj_key
  if loaded then was_sel = {} end
  monitor_only()
  if key ~= proj_key then                 -- projektváltás/betöltés: minden sáv újra átnézve
    proj_key = key; known = {}
    -- headphone monitoring starts OFF in every project, new or saved: the monitoring
    -- plug-in after Console Monitor (the one the MONITOR FX key switches, e.g. the headphone EQ) is bypassed
    local mt = reaper.GetMasterTrack(0)
    for k = reaper.TrackFX_GetRecCount(mt) - 1, 0, -1 do
      local _, nm = reaper.TrackFX_GetFXName(mt, 0x1000000 + k, "")
      if not nm:find("Console Monitor", 1, true) and not nm:find("Console_Monitor", 1, true) then
        reaper.TrackFX_SetEnabled(mt, 0x1000000 + k, false)
      end
      break
    end
    -- the MIX ADVISOR's song timeline (Console_Meter, gmem 950000 + second) starts empty in every project
    for s = 0, 3599 do reaper.gmem_write(950000 + s, -200) end
  end
  for i = 0, n - 1 do
    local tr = reaper.GetTrack(0, i)
    local g = reaper.GetTrackGUID(tr)
    if not known[g] then
      known[g] = true
      auto_arm(tr, not loaded, arm_on)
      local _, meas = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowMeasure", "", false)
      if AUTO_STRIP and meas == "" and not A.is_bus(tr) and L.find_ctrl(tr) < 0 then
        undo_wrap("Add Channel Strip", function() L.add_ctrl(tr) end)
      end
    end
  end
  auto_arm_all()
end

-- ---------------------------------------------------------------- sávnév szerinti szín + preset
-- A szabály a sáv nevére figyel (kis-/nagybetű mindegy). Csak akkor tölt be presetet, ha a strip
-- még alapállapotban van, vagy a betöltött preset óta nem állítottál rajta – a kézi munkát nem írja felül.
-- Sávszínek a név alapján (szabály): Drums = kék, Bass = barna, Guitar = piros, Vocal = lila,
-- Synth = okker, Keys = szürke (1.101.445: tompa, festett árnyalatok). Több azonos sávnál a szín árnyalatai váltakoznak.
-- Order = priority when a name has more than one word: "Synth Bass" is a synth, "Bass Guitar" a bass,
-- "Electronic Drums" drums, "Lead Guitar" / "Rhythm gitár" guitar, "Synth Pad" / "Synth Lead" synth.
local CATS = {
  { id = "bgv",    preset = "Vocal – Backing",     rgb = { 142, 122, 160 }, old = { 185, 140, 230 },
    test = function(l) return l:find("background") or l:find("backing") or l:find("bgv") or l:find("back vox") or l:find("vokál") end },
  { id = "lead",   preset = "Vocal – Lead",        rgb = { 114, 80, 130 }, old = { 150, 80, 210 },
    test = function(l) return l:find("vocal") or l:find("vox") or l:find("ének") end },
  { id = "drums",  preset = "Drums – Stereo Bus",  rgb = { 62, 106, 148 }, old = { 45, 125, 225 },
    test = function(l) return l:find("drum") or l:find("dob") or l:find("kick") or l:find("snare") or l:find("hi%-?hat")
      or l:find("overhead") or l:find("%f[%a]toms?%f[%A]") or l:find("percussion") end },
  { id = "synth",  preset = "Synth – Pad",         rgb = { 192, 128, 62 }, old = { 245, 140, 30 },
    test = function(l) return l:find("synth") or l:find("szinti") end },
  { id = "bass",   preset = "Bass",                rgb = { 124, 90, 62 }, old = { 140, 90, 50 },
    test = function(l) return l:find("bass") or l:find("basszus") end },
  { id = "guitar", preset = "Guitar – Riff",       rgb = { 158, 66, 56 }, old = { 215, 50, 45 },
    test = function(l) return l:find("guitar") or l:find("gtr") or l:find("guit") or l:find("gitár") or l:find("gitar") end },
  { id = "keys",   preset = "Keys – Piano",         rgb = { 134, 131, 124 }, old = { 140, 145, 155 },
    test = function(l) return l:find("key") or l:find("piano") or l:find("rhodes") or l:find("organ") or l:find("wurli")
      or l:find("zongora") or l:find("orgona") or l:find("billenty") or l:find("^ep%f[%A]") end },
}
CATS.VER = "3"     -- ha a színszabály változik, a meglévő sávok egyszer átszíneződnek (a preset nem változik)
local SHADE = { 1.0, 0.78, 1.18, 0.64, 1.32, 0.88, 1.08 }

local function categorize(name)
  local l = L.low(name)
  if l == "" then return nil end
  for _, c in ipairs(CATS) do if c.test(l) then return c end end
end

local function shade(rgb, n)
  local f = SHADE[(n - 1) % #SHADE + 1]
  local function ch(v) return math.max(0, math.min(255, math.floor(f >= 1 and v + (255 - v) * (f - 1) or v * f))) end
  return ch(rgb[1]), ch(rgb[2]), ch(rgb[3])
end

local BUS_OLD = {}
for _, p in ipairs({ { 70, 110, 170, 1 }, { 60, 140, 90, 5 }, { 190, 120, 50, 6 } }) do
  local c = A.COLOR[p[4]]
  BUS_OLD[reaper.ColorToNative(p[1], p[2], p[3]) & 0xFFFFFF] = reaper.ColorToNative(c[1], c[2], c[3]) | 0x1000000
end

local function auto_names()
  local count = {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if A.is_bus(tr) then                       -- a bus still in one of the old automatic colours gets the new one
      local n = BUS_OLD[math.floor(reaper.GetTrackColor(tr)) & 0xFFFFFF]
      if n then reaper.SetTrackColor(tr, n) end
    end
    if not A.is_bus(tr) and G.find_ctrl(tr) < 0 then
      local _, name = reaper.GetTrackName(tr)
      local cat = categorize(name)
      local _, prev = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", false)
      if cat then
        count[cat.id] = (count[cat.id] or 0) + 1
        local c = L.find_ctrl(tr)
        local tag = cat.id .. "#" .. CATS.VER
        if prev:match("^[^#]+") == cat.id and prev ~= tag and c >= 0 then
          -- ugyanaz a kategória, csak a színszabály frissült: csak átszínezés
          local cr, cg, cb = reaper.ColorFromNative(math.floor(reaper.GetTrackColor(tr)) & 0xFFFFFF)
          local ours = cr == 30 and cg == 85 and cb == 160      -- the Drum Sampler's own MIDI track
          for i = 1, #SHADE do
            local r, g, b = shade(cat.old, i)
            if math.abs(r - cr) <= 1 and math.abs(g - cg) <= 1 and math.abs(b - cb) <= 1 then ours = true end
          end
          if ours then
            local r, g, b = shade(cat.rgb, count[cat.id])
            reaper.SetTrackColor(tr, reaper.ColorToNative(r, g, b) | 0x1000000)
          end
          reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", tag, true)
        elseif prev:match("^[^#]+") ~= cat.id and c >= 0 then
          local n = count[cat.id]
          undo_wrap("Console: " .. name .. " – color and preset", function()
            local r, g, b = shade(cat.rgb, n)
            -- "Ének", "GITÁR" are recognised since 1.101.484: in older projects such a track keeps the colour it already has
            if not (prev == "" and L.low(name) ~= name:lower() and reaper.GetTrackColor(tr) ~= 0) then reaper.SetTrackColor(tr, reaper.ColorToNative(r, g, b) | 0x1000000) end
            local p = PR.find("strip", cat.preset)
            local cur = PR.find("strip", PR.current(tr))
            local fresh
            if cur then fresh = not PR.differs(tr, c, "strip", cur)
            else fresh = not PR.differs(tr, c, "strip", PR.FACTORY.strip[1]) end
            if AUTO_PRESETS and p and fresh then PR.apply(tr, c, "strip", p) end
          end)
          reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", tag, true)
        end
      elseif prev ~= "" then
        reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleCat", "", true)
      end
    end
  end
end

-- ---------------------------------------------------------------- plug-in windows: one shared "last monitor"
-- every newly opened plug-in window (from anywhere) opens centred on the monitor where
-- he last dragged ANY plug-in window; if that monitor is gone, on the main monitor. Nothing remembered yet: the
-- Console Mixer's monitor (when it is open), otherwise REAPER's own place. Master meters keep their own layout.
local seen_win, cascade = {}, 0
local function win_key(h)
  return reaper.JS_Window_AddressFromHandle and tostring(reaper.JS_Window_AddressFromHandle(h)) or tostring(h)
end
local function win_center(h)
  local ok, l, t, r, b = reaper.JS_Window_GetRect(h)
  if not ok then return nil end
  return (l + r) / 2, (t + b) / 2
end
local function watch_windows()
  if not WL.HAS_JS then return end
  local now_open = {}
  local function check(tr, idx, is_master)
    local h = reaper.TrackFX_GetFloatingWindow(tr, idx)
    if not h then return end
    local k = win_key(h)
    now_open[k] = true
    local w = seen_win[k]
    if w then
      -- an open window the user dragged: its monitor becomes the shared "last monitor"
      local cx, cy = win_center(h)
      local tnow = reaper.time_precise()
      if w.m and tnow - w.t0 < 0.8 then
        -- just opened: REAPER may still put it back at its old place – keep it centred, this is not a drag
        if cx and (math.abs(cx - w.cx) > 24 or math.abs(cy - w.cy) > 24) then
          WL.place_on(h, w.m, 0); cx, cy = win_center(h); w.cx, w.cy = cx or w.cx, cy or w.cy
        end
        return
      end
      if cx and (math.abs(cx - w.cx) > 24 or math.abs(cy - w.cy) > 24) then
        w.cx, w.cy, w.moved = cx, cy, reaper.time_precise()
      elseif cx and w.moved and reaper.time_precise() - w.moved > 0.4 then
        w.moved = nil                                    -- the drag has ended: remember where it landed
        WL.fx_monitor_set(WL.monitor_at(cx, cy))
      end
      return
    end
    local placed, m0 = false, nil
    if not (is_master and M.place(tr, idx)) then
      local m = WL.fx_monitor()
      if not m then
        local x1, y1, x2, y2 = WL.console_rect()
        if x1 then m = WL.monitor_at((x1 + x2) / 2, (y1 + y2) / 2) end
      end
      if m then placed = WL.place_on(h, m, cascade); cascade = cascade + 1 end
      m0 = m
    end
    local cx, cy = win_center(h)
    seen_win[k] = { cx = cx or 0, cy = cy or 0, t0 = reaper.time_precise(), m = placed and m0 or nil }
  end
  local function scan(tr, is_master)
    local n = reaper.TrackFX_GetCount(tr)
    for i = 0, n - 1 do
      check(tr, i, is_master)
      local ok, cnt = reaper.TrackFX_GetNamedConfigParm(tr, i, "container_count")
      cnt = ok and tonumber(cnt) or 0
      for j = 0, cnt - 1 do check(tr, 0x2000000 + (j + 1) * (n + 1) + (i + 1), is_master) end
    end
  end
  local mt = reaper.GetMasterTrack(0)
  scan(mt, true)
  for j = 0, reaper.TrackFX_GetRecCount(mt) - 1 do check(mt, 0x1000000 + j, false) end      -- monitoring FX
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    scan(tr, false)
    for j = 0, reaper.TrackFX_GetRecCount(tr) - 1 do check(tr, 0x1000000 + j, false) end   -- bemeneti FX (pl. ReaTune)
  end
  for k in pairs(seen_win) do if not now_open[k] then seen_win[k] = nil end end
  if next(now_open) == nil then cascade = 0 end
end

-- ---------------------------------------------------------------- ablakok kitöltése (minden kijelzőn)
-- A REAPER főablaka, valamint a lebegő Mixer és Console Mixer ablak kitölti annak a kijelzőnek a
-- munkaterületét, amelyen van. Indításkor, projektváltáskor és amikor egy ilyen ablak megjelenik,
-- néhányszor megpróbálja (az ablakok késve jelennek meg); utána szabadon átméretezheted őket.
local MAX_WINDOWS = { "Mixer", "IYLAV Console Mixer" }
local max_proj, max_state = nil, {}
local function want(key, now) max_state[key] = { tries = 3, next = now + 0.6 } end
local function auto_maximize(now)
  local id = proj_id()
  if id ~= max_proj then
    max_proj = id
    want("main", now)
    for _, t in ipairs(MAX_WINDOWS) do want(t, now) end
  end
  -- újonnan megjelenő lebegő ablakok
  for _, t in ipairs(MAX_WINDOWS) do
    local h = WL.floating(t)
    local key = "seen_" .. t
    if h and not max_state[key] then max_state[key] = true; want(t, now)
    elseif not h then max_state[key] = nil end
  end
  for key, st in pairs(max_state) do
    if type(st) == "table" and st.tries > 0 and now >= st.next then
      st.tries = st.tries - 1
      st.next = now + 1.0
      local h = key == "main" and reaper.GetMainHwnd() or WL.floating(key)
      if h and WL.maximize(h) then st.tries = 0 end
    end
  end
end

-- ---------------------------------------------------------------- a REAPER mixer (MCP) helyett a Console
-- Indításkor megnyitja a Console Mixert; ha a REAPER saját mixerét nyitod meg, bezárja, és a Console-t
-- nyitja meg helyette (jobb klikk a Console-ban > "Replace the REAPER mixer" kapcsoló).
local MIXER_TOGGLE = 40078          -- View: Toggle mixer visible
local start_t = reaper.time_precise()
local DL_done = false
-- the track view stays out of sight from the start: REAPER's main window is hidden as soon as the Engine runs
-- (REAPER itself may draw it for a moment before any script starts); the Console's EDIT key shows it. Safety: if the
-- Console has not come up within 12 s, or the Console is closed, the main window comes back.
local tcp_hide_t = nil
if reaper.GetExtState("Console", "auto_layout") ~= "0" and reaper.JS_Window_Show then
  reaper.SetExtState("Console", "tcp_hidden", "1", false)
  reaper.JS_Window_Show(reaper.GetMainHwnd(), "HIDE")
  tcp_hide_t = start_t
end
local function tcp_watch(now)
  if not tcp_hide_t then return end
  local alive = tonumber(reaper.GetExtState("ConsoleMixer", "alive_t")) or 0
  local up = now - alive < 3
  if up then tcp_hide_t = now return end                       -- the Console runs: nothing to do
  if now - tcp_hide_t > 12 and reaper.GetExtState("Console", "tcp_hidden") == "1" then
    reaper.SetExtState("Console", "tcp_hidden", "0", false)
    reaper.JS_Window_Show(reaper.GetMainHwnd(), "SHOW")       -- no Console on screen: never leave REAPER without a window
    tcp_hide_t = nil
  end
end
local app_active, app_t = true, 0
local console_opened = false
local function console_cmd()
  local nm = reaper.GetExtState("Console", "mixer_cmd")
  if nm == "" then return 0 end
  return reaper.NamedCommandLookup((nm:sub(1, 1) == "_" and "" or "_") .. nm)
end
local function replace_mcp(now)
  if now - start_t < 2.5 then return end                 -- a REAPER felület felépülése után
  -- "Replace the REAPER mixer" off: REAPER's mixer stays, but the Console still opens at start
  local keep_mcp = reaper.GetExtState("Console", "replace_mcp") == "0"
  local cmd = console_cmd()
  if cmd == 0 then return end
  local mixer_vis = reaper.GetToggleCommandState(MIXER_TOGGLE) == 1
  local console_on = reaper.GetToggleCommandState(cmd) == 1
  if mixer_vis and not keep_mcp then
    reaper.Main_OnCommand(MIXER_TOGGLE, 0)               -- REAPER mixer be
    if not console_on then reaper.Main_OnCommand(cmd, 0) end
    console_opened = true
  elseif not console_opened then
    console_opened = true
    -- at start the Console opens by itself – two screens: on the second; one screen: filling the screen, the TCP
    -- comes with the Console's EDIT key
    if not console_on and (reaper.GetExtState("Console", "auto_layout") ~= "0" or reaper.GetExtState("Console", "open_start") == "1") then reaper.Main_OnCommand(cmd, 0) end
  end
end

-- 2 monitornál a főablak (TCP) az elsődleges monitorra kerül
local main_placed, focus_done = false, false
local last_theme, theme_file, theme_warned = 0, nil, false
local function main_to_primary()
  if main_placed or not WL.HAS_JS then return end
  if reaper.GetExtState("Console", "auto_layout") == "0" then main_placed = true return end
  local prim, sec = WL.monitors()
  main_placed = true
  if not sec then return end
  local h = reaper.GetMainHwnd()
  local ok, l, t, r, b = reaper.JS_Window_GetRect(h)
  if not ok then return end
  local cx, cy = (l + r) / 2, (t + b) / 2
  if cx >= prim[1] and cx <= prim[3] and cy >= prim[2] and cy <= prim[4] then return end
  -- áttétel az elsődleges monitorra, utána a kitöltést az auto_maximize végzi
  reaper.JS_Window_Move(h, prim[1] + 40, (t > b) and (prim[4] - 40) or (prim[2] + 40))
end

-- a Console dialog (track name …) opens where it was asked for: centred on the mouse position at the click, on that
-- monitor
local function place_dialog(now)
  if not WL.HAS_JS or not reaper.JS_Window_Find then return end
  local s = reaper.GetExtState("Console", "dlg_place")
  if s == "" then return end
  local title, x, y, t0 = s:match("^(.-)\t(%-?%d+)\t(%-?%d+)\t([%d%.]+)$")
  if not title or now - tonumber(t0) > 20 then reaper.DeleteExtState("Console", "dlg_place", false) return end
  local h = reaper.JS_Window_Find(title, true)
  if not h then return end
  local ok, l, t, r, b = reaper.JS_Window_GetRect(h)
  reaper.DeleteExtState("Console", "dlg_place", false)
  if not ok then return end
  x, y = tonumber(x), tonumber(y)
  local w, hh = r - l, math.abs(b - t)
  local vl, vt, vr, vb = reaper.my_getViewport(0, 0, 0, 0, x, y, x + 1, y + 1, 0, 0, 0, 0, true)
  local nl = math.max(math.min(vl, vr), math.min(x - w / 2, math.max(vl, vr) - w))
  local top
  if t > b then      -- macOS: y grows upwards
    top = math.min(math.max(vt, vb), math.max(y + hh / 2, math.min(vt, vb) + hh))
  else
    top = math.max(math.min(vt, vb), math.min(y - hh / 2, math.max(vt, vb) - hh))
  end
  reaper.JS_Window_Move(h, math.floor(nl), math.floor(top))
end

-- ---------------------------------------------------------------- loop
local last_scan, last_alive, last_names, last_win, hb = 0, 0, 0, 0, 0

local function bass_after_record()                 -- the OCT key follows new recordings (insert_lib); per project tab
  local pj = reaper.EnumProjects(-1)
  if IN.OCT_PROJ and not reaper.ValidatePtr(IN.OCT_PROJ, "ReaProject*") then IN.OCT_PROJ = nil end      -- its tab was closed
  if (reaper.GetPlayState() & 4) == 4 then
    if IN.OCT_PROJ ~= pj then pcall(IN.oct_rec_start) end
  elseif IN.OCT_PROJ and IN.OCT_PROJ == pj then pcall(IN.oct_rec_stop) end
end

-- ---------------------------------------------------------------- plug-in parameter lists (for mapping 3rd-party plug-ins)
-- ~/Reaper/Console/pdump_request.txt: one plug-in name per line. When playback is stopped, the plug-ins are loaded one by
-- one on a temporary track, their parameter lists are written to ~/Reaper/Console/plugin_params_<name>.txt, and the
-- track is removed again (one undo step). The request file is then renamed to pdump_request_done.txt.
local PDUMP = { t = 0 }
function PDUMP_tick()
  local now = reaper.time_precise()
  if now - PDUMP.t < 2 then return end
  PDUMP.t = now
  if reaper.GetPlayState() ~= 0 then return end
  local home = os.getenv("HOME"); if not home then return end
  local dirp = home .. "/Reaper/Console/"
  local rf = io.open(dirp .. "pdump_request.txt", "r"); if not rf then return end
  local names = {}
  for l0 in rf:lines() do local ln = l0:gsub("^%s+", ""):gsub("%s+$", ""); if ln ~= "" then names[#names + 1] = ln end end
  rf:close()
  os.rename(dirp .. "pdump_request.txt", dirp .. "pdump_request_done.txt")
  if #names == 0 then return end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local idx = reaper.CountTracks(0)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, false)
  local tr = reaper.GetTrack(0, idx)
  local log = {}
  for _, nm in ipairs(names) do
    local fx = reaper.TrackFX_AddByName(tr, nm, false, -1)
    if fx >= 0 then
      local f = io.open(dirp .. "plugin_params_" .. nm:gsub("[^%w%-_]", "_") .. ".txt", "w")
      if f then
        local _, full = reaper.TrackFX_GetFXName(tr, fx, "")
        f:write(full or nm, "\n")
        for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
          local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
          local _, fv = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
          local ok, step, _, _, tog = reaper.TrackFX_GetParameterStepSizes(tr, fx, p)
          local v, mn, mx = reaper.TrackFX_GetParam(tr, fx, p)
          f:write(string.format("%d\t%s\t%s\tstep=%s\ttoggle=%s\tval=%.4f\trange=%.4f..%.4f\n", p, pn or "", fv or "", ok and tostring(step) or "-", tostring(tog), v or 0, mn or 0, mx or 0))
        end
        f:close()
      end
      log[#log + 1] = "ok  " .. nm
      reaper.TrackFX_Delete(tr, fx)
    else
      log[#log + 1] = "not found  " .. nm
    end
  end
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.DeleteTrack(tr)
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: read plug-in parameters", -1)
  local lf = io.open(dirp .. "pdump_log.txt", "w"); if lf then lf:write(table.concat(log, "\n"), "\n"); lf:close() end
  NT.show("Plug-in parameters read (" .. #names .. ") – for mapping them to the Console.", 5)
end

-- ---------------------------------------------------------------- self-test (selftest_lib.lua)
-- ~/Reaper/Console/selftest_request.txt starts it (when playback is stopped); the result: selftest_log.txt
local STT = { t = 0 }
function SELFTEST_tick()
  if STT.T then                                  -- running: finish when the JSFX results are in
    local okS, done = pcall(STT.T.step)
    if not okS then
      NT.show("Self-test stopped with an error: " .. tostring(done), 8)
      local ef = io.open((os.getenv("HOME") or "") .. "/Reaper/Console/selftest_log.txt", "a")
      if ef then ef:write("\nSELF-TEST ERROR (step): ", tostring(done), "\n"); ef:close() end
      reaper.PreventUIRefresh(-1); STT.T = nil; return
    end
    if done then
      local r = STT.T.result or { 0, 0, 0 }
      NT.show(string.format("Self-test: %d ok, %d failed, %d notes – ~/Reaper/Console/selftest_log.txt", r[1], r[2], r[3]), 8)
      STT.T = nil
    end
    return
  end
  local now = reaper.time_precise()
  if now - STT.t < 2 then return end
  STT.t = now
  if reaper.GetPlayState() ~= 0 then return end
  -- a self-test track left behind (REAPER closed / project saved or reloaded during the test) is removed
  for i = reaper.CountTracks(0) - 1, 0, -1 do
    local trk = reaper.GetTrack(0, i)
    local _, nm = reaper.GetSetMediaTrackInfo_String(trk, "P_NAME", "", false)
    local _, ts = reaper.GetSetMediaTrackInfo_String(trk, "P_EXT:FlowSelftestT", "", false)
    local t = tonumber(ts)
    -- only a stale one: a test that is running right now (maybe in another engine instance) keeps its track
    if nm == "IYLAV self-test (temporary)" and (not t or t > now or now - t > 120) then
      reaper.Undo_BeginBlock()
      reaper.SetExtState("Console", "tcp_ok", tostring(now), false)
      reaper.DeleteTrack(trk)
      reaper.Undo_EndBlock("Console: leftover self-test track removed", -1)
    end
  end
  local home = os.getenv("HOME"); if not home then return end
  local dirp = home .. "/Reaper/Console/"
  -- toolbar export: a copy of
  -- REAPER's reaper-menu.ini goes to ~/Reaper/Console/reaper-menu_export.ini – read only, nothing is changed
  local xf = io.open(dirp .. "toolbar_export_request.txt", "r")
  if xf then
    xf:close(); os.remove(dirp .. "toolbar_export_request.txt")
    local mf = io.open(reaper.GetResourcePath() .. "/reaper-menu.ini", "rb")
    if mf then
      local d = mf:read("*a"); mf:close()
      local of = io.open(dirp .. "reaper-menu_export.ini", "wb"); if of then of:write(d); of:close() end
    end
  end
  local rf = io.open(dirp .. "selftest_request.txt", "r"); if not rf then return end
  rf:close()
  os.rename(dirp .. "selftest_request.txt", dirp .. "selftest_request_done.txt")
  os.remove(dirp .. "selftest_log.txt")
  local okT, T = pcall(dofile, dir .. "selftest_lib.lua")
  if not okT then NT.show("Self-test could not start: " .. tostring(T), 8) return end
  local ok2, err = pcall(T.run, dirp .. "selftest_log.txt")
  if not ok2 then
    NT.show("Self-test stopped with an error: " .. tostring(err), 8)
    local ef = io.open(dirp .. "selftest_log.txt", "a")
    if ef then ef:write("SELF-TEST ERROR (run): ", tostring(err), "\n"); ef:close() end
    reaper.PreventUIRefresh(-1)
    return
  end
  STT.T = T
end

-- ---------------------------------------------------------------- Distortion Analyzer: test tone per channel
-- The Mixer puts
-- IYLAV – Test Tone ("Test Tone") first in one channel; here, twice a second: it is kept first (the strip and the
-- inserts follow it) and the analyzer learns which track sends (gmem[900203] = track number, 0 = none).
local tt_t = 0
local function test_tone_follow()
  local now = reaper.time_precise()
  if now - tt_t < 0.5 then return end
  tt_t = now
  local src, seen = 0, {}
  for i = reaper.CountTracks(0) - 1, 0, -1 do
    local t = reaper.GetTrack(0, i)
    local g = L.find_top(t, "Test Tone")
    if g > 0 then reaper.TrackFX_CopyToTrack(t, g, t, 0, true); g = 0 end      -- the generator first …
    local p = L.find_top(t, "Probe")
    local last = reaper.TrackFX_GetCount(t) - 1
    if p >= 0 and p < last then reaper.TrackFX_CopyToTrack(t, p, t, last, true); p = last end   -- … the probe last
    if p >= 0 then
      local slot = math.floor(reaper.TrackFX_GetParam(t, p, 0) + 0.5)
      if slot >= 0 and slot <= 3 and not seen[slot] then
        seen[slot] = true
        if g >= 0 then reaper.TrackFX_SetParam(t, g, 0, slot) end
        reaper.gmem_write(900260 + slot, i + 1)
        local _, nm = reaper.GetSetMediaTrackInfo_String(t, "P_NAME", "", false)
        if nm == "" then nm = "Track " .. (i + 1) end
        for k = 0, 17 do reaper.gmem_write(900300 + slot * 32 + k, k < #nm and nm:byte(k + 1) or 0) end
        if g >= 0 and src == 0 then src = i + 1 end
      end
    end
  end
  for k = 0, 3 do if not seen[k] then reaper.gmem_write(900260 + k, 0); reaper.gmem_write(900300 + k * 32, 0) end end
  reaper.gmem_write(900203, src)
end

local ds_t, ds_sync, DSL = 0, 0, nil   -- Drum Sampler: DOWNLOAD KIT button (gmem[900000]), perspective sync
local loop
-- every subsystem of the loop runs on its own: an error in one is written to engine_error.txt (once per message)
-- and the rest of the cycle still runs
local guard_seen = {}
-- an error is told once per session, too, and the self-test fails on it (ExtState err_engine): from 1.101.486 to 1.101.488 every
-- cycle stopped at the first channel, and only the file knew
reaper.DeleteExtState("Console", "err_engine", false)
local function tell(err)
  if reaper.GetExtState("Console", "err_engine") ~= "" then return end
  reaper.SetExtState("Console", "err_engine", (tostring(err):match("^[^\n]*") or "?"), false)
  NT.show("IYLAV: an error inside the extension – some controls may not work.\nDetails: ~/Reaper/Console/engine_error.txt", 12)
end
local function guard(name, f, ...)
  if not f then return end
  local ok, err = xpcall(f, debug.traceback, ...)
  if ok then return end
  local key = name .. ":" .. (tostring(err):match("^[^\n]*") or "?")
  if guard_seen[key] then return end
  guard_seen[key] = true
  pcall(tell, err)
  local fh = io.open((os.getenv("HOME") or "") .. "/Reaper/Console/engine_error.txt", "a")
  if fh then fh:write(os.date("%Y-%m-%d %H:%M:%S"), "  [", name, "] ", tostring(err), "\n\n"); fh:close() end
end
-- diagnosis (1.101.340): ~/Reaper/Console/fx_dump_request.txt → fx_dump.txt: every plug-in of the selected track and the
-- master (containers included) with on / off, offline, input / output pins and every parameter's shown value
local fxd_t = 0
local function fx_dump()
  local now = reaper.time_precise(); if now - fxd_t < 1 then return end
  fxd_t = now
  local home = os.getenv("HOME") or ""
  local rq = home .. "/Reaper/Console/fx_dump_request.txt"
  local f0 = io.open(rq, "r"); if not f0 then return end
  f0:close(); os.remove(rq)
  local out = io.open(home .. "/Reaper/Console/fx_dump.txt", "w"); if not out then return end
  local function one(tr, fx, depth)
    local _, nm = reaper.TrackFX_GetFXName(tr, fx, "")
    local _, rn = reaper.TrackFX_GetNamedConfigParm(tr, fx, "renamed_name")
    local ins, outs = 0, 0
    local okp, ip, op = pcall(reaper.TrackFX_GetIOSize, tr, fx)
    if okp then ins, outs = ip or 0, op or 0 end
    local _, idn = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
    local _, fnm = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_name")
    out:write(string.format("%s   ident '%s'  name '%s'\n", string.rep("  ", depth), idn or "", fnm or ""))
    out:write(string.format("%s[%s] %s  on=%s offline=%s pins in=%d out=%d\n", string.rep("  ", depth), rn or "", nm or "",
      tostring(reaper.TrackFX_GetEnabled(tr, fx)), tostring(reaper.TrackFX_GetOffline(tr, fx)), ins, outs))
    -- latency (1.101.371): what this plug-in reports to REAPER's delay compensation
    for _, k in ipairs({ "pdc", "chain_pdc_actual", "chain_pdc_reporting" }) do
      local okl, v = reaper.TrackFX_GetNamedConfigParm(tr, fx, k)
      if okl and v and v ~= "" and v ~= "0" then out:write(string.format("%s   latency %s = %s\n", string.rep("  ", depth), k, v)) end
    end
    local okg, grs = reaper.TrackFX_GetNamedConfigParm(tr, fx, "GainReduction_dB")   -- ReaComp / ReaLimit report it here
    if okg and grs and grs ~= "" then out:write(string.format("%s   gain reduction (host) %s dB\n", string.rep("  ", depth), grs)) end
    for pin = 0, math.max(ins, outs) - 1 do
      local li, hi = reaper.TrackFX_GetPinMappings(tr, fx, 0, pin)
      local lo, ho = reaper.TrackFX_GetPinMappings(tr, fx, 1, pin)
      out:write(string.format("%s   pin %d: in mask %d  out mask %d\n", string.rep("  ", depth), pin, li or 0, lo or 0))
    end
    for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
      local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
      local _, fv = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
      out:write(string.format("%s   %3d %-30s %-12s %s\n", string.rep("  ", depth), p, pn or "", fv or "", tostring((reaper.TrackFX_GetParam(tr, fx, p)))))
    end
    local cc = L.child_count(tr, fx)
    if cc then
      local okc, ch = reaper.TrackFX_GetNamedConfigParm(tr, fx, "container_nch")
      out:write(string.format("%s   container channels: %s\n", string.rep("  ", depth), okc and ch or "?"))
      for j = 0, cc - 1 do one(tr, 0x2000000 + (j + 1) * (reaper.TrackFX_GetCount(tr) + 1) + (fx + 1), depth + 1) end
    end
  end
  local function dump(tr, label)
    local _, tn = reaper.GetTrackName(tr)
    out:write(string.format("== %s: %s  (track channels %d)\n", label, tn or "", reaper.GetMediaTrackInfo_Value(tr, "I_NCHAN")))
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do one(tr, i, 0) end
  end
  out:write("== scripts: engine " .. reaper.GetExtState("Console", "perf_engine") .. "  |  mixer " .. reaper.GetExtState("Console", "perf_mixer") .. "\n")
  -- audio device and latency settings (1.101.371)
  do
    local il, ol = 0, 0
    if reaper.GetInputOutputLatency then il, ol = reaper.GetInputOutputLatency() end
    local okb, bs = false, ""
    if reaper.GetAudioDeviceInfo then okb, bs = reaper.GetAudioDeviceInfo("BSIZE") end
    local oks, sr = false, ""
    if reaper.GetAudioDeviceInfo then oks, sr = reaper.GetAudioDeviceInfo("SRATE") end
    out:write(string.format("== audio: srate %s  block %s  input latency %s  output latency %s (samples)\n", tostring(sr), tostring(bs), tostring(il), tostring(ol)))
    for _, v in ipairs({ "workrender", "renderaheadlen", "pdcmodes", "pdclimit", "workbuffxuims", "fxdenorm" }) do
      local x = reaper.SNM_GetIntConfigVar and reaper.SNM_GetIntConfigVar(v, -999)
      if not x and reaper.get_config_var_string then local ok, sv = reaper.get_config_var_string(v); x = ok and sv or "?" end
      out:write(string.format("   config %s = %s\n", v, tostring(x)))
    end
  end
  local sel = reaper.GetSelectedTrack(0, 0)
  if sel then dump(sel, "selected track") end
  dump(reaper.GetMasterTrack(0), "master")
  out:close()
end
-- a project saved with IYLAV's former plug-ins: changed over before the strips are looked at (convert_lib.lua)
local function convert_old()
  local R = CV.tick(proj_id()); if not R then return end
  local hu = false
  pcall(function() hu = dofile(dir .. "lang_lib.lua").lang() == "hu" end)
  local msg = CV.message(R, hu); if msg then NT.show(msg, 25) end
  local f = io.open((os.getenv("HOME") or "") .. "/Reaper/Console/install.log", "a")
  if f then f:write(CV.log(R)); f:close() end
  if R.errors[1] then error(R.errors[1], 0) end
end
-- several new tracks at once (window "IYLAV - New tracks", TK.request_rows in track_lib.lua): tracks, strips and colours in one undo step
local function add_rows()
  local s = reaper.GetExtState("Console", "add_rows")
  if s == "" then return end
  reaper.DeleteExtState("Console", "add_rows", false)
  TK_E = TK_E or dofile(dir .. "track_lib.lua")
  local n, failed = 0, {}
  reaper.Undo_BeginBlock(); reaper.PreventUIRefresh(1)
  local ok, err = xpcall(function()
    local list, bad = TK_E.add_rows(TK_E.unpack_rows(s))
    n, failed = #list, bad
    auto_strips()
    for _, tr in ipairs(list) do do_track(tr) end
    if AUTO_NAMES then auto_names() end
  end, debug.traceback)
  reaper.PreventUIRefresh(-1); reaper.Undo_EndBlock("Console: add " .. n .. " tracks", -1)
  if not ok then error(err, 0) end
  TK_E.tell_failed(failed)
end
local function loop_body()
  local now = reaper.time_precise()
  pcall(tcp_guard)          -- sávnézet-zár: az automatikus csatornasáv-beillesztés előtt
  guard("bass_after_record", bass_after_record)
  local params = false
  if now - last_scan > 0.05 then
    last_scan = now; params = true
    guard("convert", convert_old)
    guard("add_rows", add_rows)
    auto_strips()
    pcall(instruments_realtime)
    ensure_master()
    pcall(test_tone_follow)
    do_groups()
    ins_n = 0
    ins_publish = now - last_ins > 0.25
    if ins_publish then last_ins = now end
    guard("track", do_track, reaper.GetMasterTrack(0))
    for i = 0, reaper.CountTracks(0) - 1 do guard("track", do_track, reaper.GetTrack(0, i)) end       -- one track's error does not stop the others
  end
  guard("live", live_follow, now)
  if L.moved_t and now - L.moved_t < 0.3 then reaper.gmem_write(900030, L.moved_t) end   -- the Console draws at full speed meanwhile
  -- SC keys whose compressor never listened to the other track (until 1.101.475, sidechain_lib.lua): put right once per opened project
  if SC_DONE ~= proj_id() and now - start_t > 2 then
    SC_DONE = proj_id()
    guard("oct", function() if (IN.oct_upgrade() or 0) > 0 then reaper.MarkProjectDirty(0) end end)
    guard("sidechain", function()
      SCL_E = SCL_E or dofile(dir .. "sidechain_lib.lua"); SCL_E.L = L
      local n = 0
      for i = 0, reaper.CountTracks(0) - 1 do
        local tr = reaper.GetTrack(0, i)
        for _, w in ipairs({ "strip", "bus" }) do if SCL_E.repair(tr, w) then n = n + 1 end end
      end
      if n > 0 then NT.show("Sidechain: " .. n .. " compressor(s) with a lit SC key now really listen to the chosen track.\nUntil now they listened to themselves. Please check how it sounds.", 12) end
    end)
  end
  if now - start_t > 1.0 then main_to_primary() end
  guard("place_dialog", place_dialog, now)
  -- IYLAV – Drum Sampler: its DOWNLOAD KIT button asks for the kit download through gmem[900000]
  if now - ds_t > 0.5 then
    ds_t = now
    -- IYLAV's own plug-ins show help bubbles while the Console's HELP key is on, in the Console's language
    reaper.gmem_write(900010, reaper.GetExtState("Console", "help") ~= "0" and 1 or 0)
    if not FLOW_LG then local ok, m = pcall(dofile, dir .. "lang_lib.lua"); FLOW_LG = ok and m or false end
    reaper.gmem_write(900011, (FLOW_LG and FLOW_LG.lang and FLOW_LG.lang() == "hu") and 1 or 0)
    local dk = reaper.gmem_read(900000)            -- kit index + 1
    if dk >= 1 then
      reaper.gmem_write(900000, 0)
      pcall(function() dofile(dir .. "drum_sampler_lib.lua").download(true, math.floor(dk) - 1) end)
    end
    -- IYLAV – Drum Sampler GROOVES key: opens the Media Explorer in Console/grooves
    -- the key is lit (gmem[900021]) while the Media Explorer it opened is open; a second click closes it
    if ME_CMD == nil then   -- "View: Show media explorer" – checked by name in this REAPER
      local t = reaper.kbd_getTextFromCmd and reaper.kbd_getTextFromCmd(50124, 0) or ""
      ME_CMD = t:lower():find("media explorer", 1, true) and 50124 or false
    end
    local me_open = ME_CMD and reaper.GetToggleCommandState(ME_CMD) == 1 or false
    if not me_open then GRV_OPEN = false end
    -- 1 = the drum grooves (Drum Sampler), 2 = the bass grooves (IYLAV – Bass, 1.101.418)
    local gk = math.floor(reaper.gmem_read(900020))
    if gk >= 1 then
      reaper.gmem_write(900020, 0)
      if GRV_OPEN == gk and me_open and ME_CMD then reaper.Main_OnCommand(ME_CMD, 0); GRV_OPEN = false; me_open = false
      elseif reaper.OpenMediaExplorer then reaper.OpenMediaExplorer(dir .. (gk == 2 and "bass_grooves" or "grooves") .. "/README.txt", false); GRV_OPEN = gk; me_open = true end
    end
    reaper.gmem_write(900021, (GRV_OPEN and me_open) and GRV_OPEN or 0)
    -- Drum Sampler perspective switch (drummer / listener view): mirrors the mic tracks' pans
    if not DSL then local ok, m = pcall(dofile, dir .. "drum_sampler_lib.lua"); DSL = ok and m or false end
    if DSL then DSL.pv_bass = GRV_OPEN == 2 end
    if DSL and DSL.preview then pcall(DSL.preview) end   -- Media Explorer preview through the sampler (every 0.5 s)
    if now - (ds_sync or 0) > 1 then
      ds_sync = now
      if DSL then pcall(DSL.sync) end
    end
  end
  -- loop recording to playlists (playlist_lib): prepare armed tracks, name the new takes after recording
  if now - (PL_T or 0) > 0.3 then
    PL_T = now
    if PL_LIB == nil then local ok, m = pcall(dofile, dir .. "playlist_lib.lua"); PL_LIB = ok and m or false end
    if PL_LIB and PL_LIB.tick then pcall(PL_LIB.tick) end
  end
  -- Ha a REAPER nem az aktív alkalmazás (Dockba téve, vagy másik program van elöl), a Console nem nyúl
  -- ablakokhoz, témához, rácshoz és a MIDI-szerkesztő dobozához – így semmi nem hozza vissza a REAPER-t.
  if reaper.JS_Window_GetForeground and now - (app_t or 0) > 0.1 then
    app_t = now
    app_active = reaper.JS_Window_GetForeground() ~= nil
    local main = reaper.GetMainHwnd()
    -- (a main window hidden by the Console's EDIT key is not "REAPER in the background")
    if app_active and reaper.JS_Window_IsVisible and main and not reaper.JS_Window_IsVisible(main)
       and reaper.GetExtState("Console", "tcp_hidden") ~= "1" then app_active = false end
  end
  -- "Console Modern" színséma: induláskor és témaváltás után újra alkalmazva
  if app_active and now - start_t > 1.5 and now - last_theme > 2 then
    last_theme = now
    local tf = reaper.GetLastColorThemeFile and reaper.GetLastColorThemeFile() or ""
    if TH.enabled() and not theme_file then
      TH.ensure_image_theme(dir)          -- our images (once per theme version)
      if TH.pending_params then
        local pp = TH.pending_params; TH.pending_params = nil
        local t0 = reaper.time_precise()
        local function again()
          if reaper.time_precise() - t0 < 1.0 then reaper.defer(again) return end
          if TH.is_our_theme() then TH.write_params(pp) end
        end
        reaper.defer(again)
      end
      tf = reaper.GetLastColorThemeFile and reaper.GetLastColorThemeFile() or ""
    end
    if TH.enabled() and tf ~= theme_file then
      theme_file = tf
      local bad = TH.apply()
      if #bad > 0 and not theme_warned then
        theme_warned = true
        -- nothing the user can do about it, and the theme works without them: into a file, no window
        local f = io.open((os.getenv("HOME") or "") .. "/Reaper/Console/theme_log.txt", "w")
        if f then f:write(os.date("%Y-%m-%d %H:%M"), "  REAPER ", tostring(reaper.GetAppVersion()), "  colours it does not know (skipped): ", table.concat(bad, ", "), "\n"); f:close() end
      end
    elseif not TH.enabled() then
      theme_file = nil
    end
  end
  -- az induló elrendezés (ablakmozgatások) után egyszer visszaadja a fókuszt a főablaknak
  if not focus_done and app_active and now - start_t > 6.5 then
    focus_done = true
    -- csak két monitornál: egy monitornál a Console ablaka az aktív felület, a főablak nem veszi el tőle
    local _, sec2 = WL.monitors()
    if WL.HAS_JS and sec2 then WL.focus_main() end
  end
  guard("replace_mcp", replace_mcp, now)
  guard("tcp_watch", tcp_watch, now)
  if AUTO_MAXIMIZE and app_active then guard("auto_maximize", auto_maximize, now) end
  if app_active and now - last_win > 0.1 then
    last_win = now
    watch_windows()
  end
  if AUTO_NAMES and now - last_names > 0.3 then
    last_names = now
    auto_names()
  end
  M.tick(params)
  guard("aux", A.tick)
  -- the count-in before recording, remembered for every project (countin_lib.lua)
  if now - (CI_T or 0) > 1 then
    CI_T = now
    if CI_LIB == nil then local ok, m = pcall(dofile, dir .. "countin_lib.lua"); CI_LIB = ok and m or false end
    if CI_LIB then guard("countin", CI_LIB.tick, proj_id()) end
  end
  pcall(fx_dump)
  if app_active and now - (GR.t or 0) > 0.05 then GR.t = now; guard("grid", GR.tick) end   -- adaptív rács (a zoomhoz igazodik)
  guard("trainer", TR.tick)                                                         -- TRAINER (a háttérben is fut)
  guard("updater", UPD.tick)
  guard("presets", UPD.presets_tick)
  guard("news", UPD.news_tick)
  guard("reaper_update", UPD.reaper_tick)
  M.rec_notice = M.rec_notice or function(t) NT.show(t, 7) end
  pcall(M.rec_bypass_tick)                                          -- latency-free monitoring while recording
  pcall(PDUMP_tick)                                                 -- parameter lists of plug-ins on request (file)
  SELFTEST_tick()                                                   -- self-test on request (file); errors go to engine_error.txt
  do -- name tracks from audio (name_lib): suggestions in the background, never a rename on its own
    NL = NL or dofile(dir .. "name_lib.lua")
    local rq = reaper.GetExtState("Console", "name_run")
    if rq ~= "" then reaper.DeleteExtState("Console", "name_run", false); pcall(NL.run_all, rq == "selected") end
    pcall(NL.tick, reaper.GetExtState("Console", "name_auto") ~= "0")
  end
  if SQ then guard("cursor", SQ.cursor_tick) end                                      -- REAPER's own play cursor is never left hidden
  if not app_active then CH.box_idle()
  elseif now - (CH.bt or 0) > 0.03 then CH.bt = now; CH.box_tick() end -- akkorddoboz a MIDI-szerkesztőben
  guard("audition", CH.audition_tick)
  pcall(title_tick, reaper.time_precise())
  -- once after the first installation: the window with the sample sets and extras (10 s after the start, when nothing plays)
  if not DL_done and now - start_t > 10 then
    if reaper.GetExtState("Console", "downloads_offer") ~= "1" then DL_done = true
    elseif reaper.GetPlayState() == 0 then
      DL_done = true; reaper.DeleteExtState("Console", "downloads_offer", true)
      local c = reaper.NamedCommandLookup("_" .. reaper.GetExtState("Console", "downloads_cmd"))
      if c ~= 0 then reaper.Main_OnCommand(c, 0) end
    end
  end
  do local nr = reaper.GetExtState("Console", "notice_req")
    if nr ~= "" then reaper.DeleteExtState("Console", "notice_req", false); NT.show(nr, 9) end end
  pcall(NT.tick)
  if CH.chordkeys_tick then pcall(CH.chordkeys_tick) end                  -- Chord keys gomb / akció
  do local pj = proj_id()                                            -- megszakadt előhallgatás utáni visszaállítás
    if pj ~= CH.rec_pj then CH.rec_pj = pj; if CH.audition_recover then pcall(CH.audition_recover) end end end
  if not CH.srec_done and CH.step_rec_off_once then pcall(CH.step_rec_off_once) end   -- step recording alapból ki
  if SQ then
    local ok, err
    if not app_active then ok, err = pcall(SQ.idle) else ok, err = pcall(SQ.tick) end
    if not ok then
      reaper.ShowConsoleMsg("[IYLAV] step sequencer stopped after an error: " .. tostring(err) .. "\n")
      pcall(SQ.release); SQ = nil
    end
  end
  hb = hb + 1
  reaper.gmem_write(30, hb)
  if now - last_alive > 1 then
    last_alive = now
    A.publish()
    reaper.SetExtState("Console", "alive", tostring(now), false)
  end
end
-- the engine never stops on an error: it is written to ~/Reaper/Console/engine_error.txt (once per message) and
-- the loop carries on with the next cycle
local err_seen = {}
-- self-measurement (1.101.378): time spent per cycle, published once a second (ExtState Console / perf_engine:
-- "average ms, max ms, cycles per second") – the virtual keyboard's notes wait while a script runs on the UI thread
local PF = { t = 0, sum = 0, max = 0, n = 0 }
loop = function()
  local t0 = reaper.time_precise()
  local ok, err = xpcall(loop_body, debug.traceback)
  local dt = reaper.time_precise() - t0
  PF.sum, PF.n = PF.sum + dt, PF.n + 1; if dt > PF.max then PF.max = dt end
  if t0 - PF.t >= 1 then
    reaper.SetExtState("Console", "perf_engine", string.format("%.2f ms avg, %.2f ms max, %d cycles/s", PF.sum / PF.n * 1000, PF.max * 1000, PF.n), false)
    PF.t, PF.sum, PF.max, PF.n = t0, 0, 0, 0
  end
  if not ok then
    local key = tostring(err):match("^[^\n]*") or "?"
    if not err_seen[key] then
      err_seen[key] = true
      pcall(tell, err)
      local f = io.open((os.getenv("HOME") or "") .. "/Reaper/Console/engine_error.txt", "a")
      if f then f:write(os.date("%Y-%m-%d %H:%M:%S"), "  ", tostring(err), "\n\n"); f:close() end
    end
  end
  reaper.defer(loop)
end
loop()
