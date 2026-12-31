-- updater_lib.lua  –  automatikus frissítés a GitHubról (a nyilvános repóból, kulcs nélkül; updater.sh).
-- Induláskor (kb. 5 mp múlva) a háttérben megnézi a legfrissebb verziót; ha újabb van, és nem fut
-- lejátszás / felvétel, ablakot dob fel: frissítés most / később / ezt a verziót kihagyom.
-- A munkát az updater.sh végzi a háttérben (curl, macOS Kulcskarika); a motor csak a kimenetét figyeli.
local U = {}
local EXT = "Console"
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local TMP = os.getenv("TMPDIR") or "/tmp/"
if not TMP:match("/$") then TMP = TMP .. "/" end
local OUT_CHECK = TMP .. "flow_update_check.txt"
local OUT_KEY = TMP .. "flow_update_key.txt"
local OUT_INST = TMP .. "flow_update_install.txt"
local TITLE = "IYLAV AUDIO – Extension for REAPER – update"
-- tájékoztató üzenet a Console stílusában (a motor adja: U.notice), ha nincs, a REAPER üzenetablaka
local function info(t) if U.notice then U.notice(t) else reaper.MB(t, TITLE, 0) end end

local function is_mac() local os_ = reaper.GetOS and reaper.GetOS() or ""; return os_:find("OSX") or os_:find("mac") end
-- a REAPER ExecProcess-e csak a kettős idézőjelet érti (a Console többi része is így hívja a shellt)
local function q(s) return '"' .. tostring(s) .. '"' end
-- a segédscriptet futtatás előtt a TMP-be másoljuk: frissítéskor az eredeti fájl felülíródik, és a
-- futó shell nem olvashat bele egy félig kicserélt fájlba
local function sh_copy()
  local src = io.open(dir .. "updater.sh", "rb"); if not src then return dir .. "updater.sh" end
  local data = src:read("a"); src:close()
  local p = TMP .. "flow_updater_run.sh"
  local f = io.open(p, "wb"); if not f then return dir .. "updater.sh" end
  f:write(data); f:close()
  return p
end
local SH = '/bin/sh "' .. dir .. 'updater.sh" '
local function bg(args) reaper.ExecProcess('/bin/sh "' .. sh_copy() .. '" ' .. args, -1) end
local function readf(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end

-- REAPER újraindítása: háttérben vár, amíg a REAPER kilép, aztán újra megnyitja; a kilépés a szokásos
-- módon kérdez rá a mentetlen projektekre (ha ott Cancel-t nyomsz, nem indul újra semmi)
function U.restart()
  if not is_mac() then return end
  reaper.ExecProcess('/usr/bin/nohup /bin/sh "' .. dir .. 'restart_reaper.sh"', -1)
  reaper.Main_OnCommand(40004, 0)                                -- File: Quit REAPER
end

function U.version()
  local s = readf(dir .. "VERSION")
  return s and s:gsub("%s", "") or "0"
end
local function newer(a, b)   -- a > b ?
  -- the development versions 1.101.x come before the first public one, 1.0 (updater.sh ranks them the same way)
  a, b = tostring(a):gsub("^1%.101%.", "0.101."), tostring(b):gsub("^1%.101%.", "0.101.")
  local A, B = {}, {}
  for n in tostring(a):gmatch("%d+") do A[#A + 1] = tonumber(n) end
  for n in tostring(b):gmatch("%d+") do B[#B + 1] = tonumber(n) end
  for i = 1, math.max(#A, #B) do
    local x, y = A[i] or 0, B[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

function U.auto_on() return reaper.GetExtState(EXT, "upd_auto") ~= "0" end

local S = { phase = "wait", t0 = reaper.time_precise(), manual = false, quiet_t = reaper.time_precise() }
U.S = S

-- olvasási kulcs megadása (csak a Kulcskarikába kerül)
function U.ask_key()
  local ok, key = reaper.GetUserInputs("IYLAV AUDIO Extension – update key", 1,
    "GitHub read key (github_pat_…):,extrawidth=320", "")
  if not ok or key:gsub("%s", "") == "" then return false end
  local kf = TMP .. "flow_key_" .. math.random(100000, 999999) .. ".txt"
  local f = io.open(kf, "w"); if not f then return false end
  f:write(key); f:close()
  reaper.ExecProcess(SH .. "setkey " .. q(kf), 15000)
  os.remove(kf)
  -- sikerült-e eltenni a Kulcskarikába
  os.remove(OUT_KEY)
  reaper.ExecProcess(SH .. "haskey " .. q(OUT_KEY), 10000)
  local ok = (readf(OUT_KEY) or ""):match("key=1") ~= nil
  os.remove(OUT_KEY)
  if not ok then
    info("The key could not be saved in the macOS Keychain.")
    return false
  end
  reaper.SetExtState(EXT, "upd_key_set", "1", true)
  return true
end

-- may the update go on now? Never while recording. A version found by itself also waits for the end of playback; one that the
-- user asked for by hand does not.
-- Paused counts as stopped.
local function may()
  local p = reaper.GetPlayState()
  if p & 4 ~= 0 then return false, "recording" end
  if p & 1 ~= 0 and not S.manual then return false, "playback" end
  return true
end
function U.check_now(manual)
  if not is_mac() then return end
  if S.phase == "installing" or S.phase == "installed" then          -- a check now would lose the running installation
    if manual then info(S.phase == "installing" and "The update is being installed." or "The update is installed. The restart question comes when recording or playback stops.") end
    return
  end
  os.remove(OUT_CHECK)
  S.manual = manual and true or false
  S.phase, S.t0 = "checking", reaper.time_precise()
  bg("check " .. q(OUT_CHECK))
end

-- install new versions without asking (default on; Console right-click > Updates > Install automatically)
function U.auto_install() return reaper.GetExtState(EXT, "upd_autoinst") ~= "0" end

local function popup(remote, notes)
  local msg = "A new version is available: " .. remote .. "   (installed: " .. U.version() .. ")\n\n"
    .. (notes ~= "" and (notes .. "\n\n") or "")
    .. "Yes = update now      No = later      Cancel = skip this version"
  local r = reaper.MB(msg, TITLE, 3)
  if r == 6 then
    os.remove(OUT_INST)
    S.phase, S.t0, S.want = "installing", reaper.time_precise(), remote
    reaper.SetExtState(EXT, "upd_state", "installing " .. remote, false)
    bg("install " .. q(OUT_INST) .. " " .. q(remote))
  elseif r == 2 then
    reaper.SetExtState(EXT, "upd_skip", remote, true)
    S.phase = "done"
  else
    S.phase = "done"
  end
end

-- only for the person who approves the releases: a version on GitHub that is not signed yet
local REL = (os.getenv("HOME") or "") .. "/Reaper/Console/release/"
local function signed_already(v) return ((readf(REL .. "manifest.txt") or ""):match("version=([^\n]+)")) == v end
function U.approve()
  local id = reaper.AddRemoveReaScript(true, 0, dir .. "IYLAV - Approve release.lua", true)
  if id and id ~= 0 then reaper.Main_OnCommand(id, 0) end
end
-- returns true when it has said something; asks once for a version, always after a check by hand
local function waiting(main, stable, manual)
  local w = (main and newer(main, stable or "0") and newer(main, U.version())) and main or ""
  local done = w ~= "" and signed_already(w)
  reaper.SetExtState(EXT, "upd_waiting", done and "" or w, false)
  if w == "" then return false end
  if done then
    if manual then info("Version " .. w .. " is signed by you. It appears here as soon as it is published.") end
    return manual
  end
  if not manual and (reaper.GetExtState(EXT, "upd_wait_asked") == w or reaper.GetPlayState() ~= 0) then return false end
  reaper.SetExtState(EXT, "upd_wait_asked", w, true)
  if reaper.MB("Version " .. w .. " is ready and waits for your approval. It can only be installed after you have signed it.\n\n"
      .. "Open the approval window now?", "IYLAV – approve release", 4) == 6 then U.approve() end
  return true
end

-- a motor hívja minden körben
function U.tick()
  local now = reaper.time_precise()
  -- parancs a Console Mixer menüjéből
  local cmd = reaper.GetExtState(EXT, "upd_cmd")
  if cmd ~= "" then
    reaper.SetExtState(EXT, "upd_cmd", "", false)
    if cmd == "install" then
      local remote = reaper.GetExtState(EXT, "upd_latest")
      if remote ~= "" and S.phase ~= "installing" and S.phase ~= "installed" then
        os.remove(OUT_INST); S.manual = true
        S.phase, S.t0, S.want = "installing", reaper.time_precise(), remote
        reaper.SetExtState(EXT, "upd_state", "installing " .. remote, false)
        bg("install " .. q(OUT_INST) .. " " .. q(remote))
      end
    elseif cmd == "restart" then U.restart()
    elseif cmd == "check" then U.check_now(true)
    elseif cmd == "key" then if U.ask_key() then U.check_now(true) end end
  end
  if S.phase == "wait" then
    if now - S.t0 > 5 then
      if U.auto_on() and is_mac() then
        U.check_now(false)
      else
        S.phase = "done"
      end
    end
  elseif S.phase == "checking" then
    local s = readf(OUT_CHECK)
    if s then
      os.remove(OUT_CHECK)
      local remote = s:match("version=([%w%.%-]+)")
      local err = s:match("error=([^\n]+)")
      local main = s:match("\nmain=([%d%.]+)")
      if not err then S.offline = false end
      if err == "offline" then
        -- no internet: no download is tried; one message (at most once a day), then a quiet look every 5 minutes
        S.phase, S.offline, S.off_t = "offline", true, now
        if S.manual then
          info("No internet connection – the update check will run when you are online again.")
        elseif reaper.GetExtState(EXT, "upd_offline_day") ~= os.date("%Y-%m-%d") then
          reaper.SetExtState(EXT, "upd_offline_day", os.date("%Y-%m-%d"), true)
          info("No internet connection – no update check now.\nWhen you are online again it checks by itself – new functions may arrive then.")
        end
      elseif err then
        S.phase = "done"
        if S.manual then
          info(err == "nokey" and "No published version was found. Please try again later."
            or ("Could not check for updates (" .. err .. ")."))
        end
      elseif remote and remote == S.unsigned and not S.manual then
        S.phase = "done"                                              -- refused once: silent until another version comes
      elseif remote and newer(remote, U.version()) then
        -- a short notice first (it disappears by itself), then the usual update window; the Console menu shows it too
        S.remote, S.notes = remote, (s:gsub("^version=[^\n]*\n?", ""):gsub("^main=[^\n]*\n?", "")):gsub("%s+$", "")
        reaper.SetExtState(EXT, "upd_latest", remote, false)
        if S.manual or reaper.GetExtState(EXT, "upd_skip") ~= remote then
          local go, why = may()
          info("New version available: " .. remote .. "  (installed: " .. U.version() .. ")"
            .. (U.auto_install() and (go and " – installing it now." or " – it will be installed when " .. why .. " stops.") or ""))
          S.phase, S.nt = "notice", now
        else
          S.phase = "done"
        end
      else
        S.phase = "done"
        reaper.SetExtState(EXT, "upd_latest", "", false)
        if not waiting(main, remote, S.manual) and S.manual then info("You have the latest version (" .. U.version() .. ").") end
      end
    elseif now - S.t0 > 60 then
      S.phase = S.offline and "offline" or "done"
      if S.manual then info("Could not check for updates (no answer).") end
    end
  elseif S.phase == "offline" then
    -- every 5 minutes a quiet check: when the connection is back, the normal update check runs
    if now - (S.off_t or now) > 300 then S.off_t = now; U.check_now(false) end
  elseif S.phase == "done" and U.auto_on() and is_mac()
      and now - (S.quiet_t or now) > 600 and reaper.GetPlayState() == 0 then
    S.quiet_t = now; U.check_now(false)      -- a quiet look every 10 minutes, so the menu is up to date
  elseif S.phase == "notice" then
    if now - (S.nt or now) > 5 then S.phase = "ready" end
  elseif S.phase == "ready" then
    if may() then
      if U.auto_install() then
        -- automatic install: no Yes / No window – the notice said it, then the restart question
        os.remove(OUT_INST)
        S.phase, S.t0, S.want = "installing", reaper.time_precise(), S.remote
        reaper.SetExtState(EXT, "upd_state", "installing " .. S.remote, false)
        bg("install " .. q(OUT_INST) .. " " .. q(S.remote))
      else
        S.phase = "asked"; popup(S.remote, S.notes)
      end
    end
  elseif S.phase == "installing" then
    local s = readf(OUT_INST)
    if s then
      os.remove(OUT_INST)
      S.phase = "done"
      local ok = s:match("ok=([%w%.%-]+)")
      if ok then
        reaper.SetExtState(EXT, "upd_latest", "", false)
        reaper.SetExtState(EXT, "upd_state", "restart " .. ok, false)
        S.phase, S.done_v = "installed", ok
      elseif (s:match("error=([^\n]+)") or ""):match("^version mismatch") and (S.retries or 0) < 3 then
        -- a newer version came out after the check: check again at once and install that (no message)
        S.retries = (S.retries or 0) + 1
        reaper.SetExtState(EXT, "upd_state", "", false)
        U.check_now(S.manual)
      else
        S.retries = 0
        reaper.SetExtState(EXT, "upd_state", "", false)
        local e = s:match("error=([^\n]+)") or "unknown"
        if e:match("^signature") or e:match("^older version") then
          S.unsigned = S.want
          info("Update " .. tostring(S.want) .. " was NOT installed: it is not signed by IYLAV's developer (" .. e .. ").\nNothing was changed. Please tell the person who gave you IYLAV.")
        elseif e == "release key missing" then
          S.unsigned = S.want
          info("Update " .. tostring(S.want) .. " was NOT installed: IYLAV's key file is missing here, so the signature cannot be checked.\nPlease install IYLAV again from its page. Your projects and settings stay.")
        else info("The update failed (" .. e .. ").") end
      end
    elseif now - S.t0 > 400 then
      S.phase = "done"
      info("The update did not finish in time. Nothing was changed.")
    end
  end
  if S.phase == "installed" and may() then                              -- no question in the middle of a recording
    S.phase = "done"
    if reaper.MB("Updated to " .. S.done_v .. ".\n\nRestart REAPER now to finish the update?", TITLE, 4) == 6 then U.restart() end
  end
end

-- függő preset-kérések: amíg van ilyen, 2 percenként lekéri a csomag új presetjeit (újraindítás nélkül érvényes)
local OUT_PRE = TMP .. "flow_presets.txt"
local MY = (os.getenv("HOME") or "") .. "/Reaper/Console/my_presets.lua"
S.pre_t = -100
function U.presets_tick()
  if not is_mac() then return end
  local now = reaper.time_precise()
  if S.pre_wait then
    local r = readf(OUT_PRE)
    if r or now - S.pre_t > 60 then
      os.remove(OUT_PRE); S.pre_wait = false
      if r and r:find("error=offline", 1, true) then
        S.offline = true
        if S.phase == "done" then S.phase, S.off_t = "offline", now end
      end
    end
    return
  end
  if S.offline then return end        -- no internet: the presets are fetched again when the check finds it back
  if now - S.pre_t < 120 then return end
  S.pre_t = now
  local my = readf(MY)
  local want = my and my:find("pending", 1, true) and my:find("kind", 1, true)
  if not want then return end
  if reaper.GetExtState(EXT, "upd_key_set") ~= "1" then return end
  os.remove(OUT_PRE); S.pre_wait = true
  bg("presets " .. q(OUT_PRE))
end

-- hírek a következő indításkor: ~/Reaper/Console/flow_news.txt (az ütemezett feladat írja, ha frissített valamit)
local NEWS = (os.getenv("HOME") or "") .. "/Reaper/Console/flow_news.txt"
S.news_t0 = reaper.time_precise()
function U.news_tick()
  if S.news_done or reaper.time_precise() - S.news_t0 < 8 then return end
  if reaper.GetPlayState() ~= 0 then return end
  S.news_done = true
  local t = readf(NEWS)
  if not t or not t:find("%S") then return end
  os.rename(NEWS, NEWS:gsub("%.txt$", "_shown.txt"))
  reaper.MB(t:gsub("%s+$", "") .. "\n\n(MIX PRESETS shows the new items – no restart needed.)", "IYLAV – what's new", 0)
end

-- REAPER version gate: a new REAPER is announced, but recommended only after IYLAV has been checked with it
-- (extras/reaper_compat.txt). Once a day, 30 s after start, never during playback / recording.
local OUT_RV = TMP .. "flow_reaper_check.txt"
S.rv_t0 = reaper.time_precise()
local function has(list, v) for x in (list or ""):gmatch("%S+") do if x == v then return true end end return false end
function U.reaper_tick()
  if not is_mac() or S.rv_done then return end
  local now = reaper.time_precise()
  if S.rv_wait then
    local r = readf(OUT_RV)
    if r or now - S.rv_t > 60 then
      os.remove(OUT_RV); S.rv_wait = false; S.rv_done = true
      if not r or r:find("error=", 1, true) then return end
      reaper.SetExtState(EXT, "rv_day", os.date("%Y-%m-%d"), true)
      local latest = r:match("latest=([%d%.]+)")
      local ok, bad = r:match("ok=([^\n]*)") or "", r:match("broken=([^\n]*)") or ""
      local run = (reaper.GetAppVersion() or ""):match("^(%d+%.%d+)") or ""
      S.rv_info = { latest = latest, ok = ok, run = run }
      -- for the Console's Updates menu: a checked newer REAPER that can be installed from there
      reaper.SetExtState(EXT, "rv_ok_new", (latest and newer(latest, run) and has(ok, latest)) and latest or "", true)
      if latest and newer(latest, run) then
        if has(ok, latest) then
          if reaper.GetExtState(EXT, "rv_ok_shown") ~= latest then
            reaper.SetExtState(EXT, "rv_ok_shown", latest, true)
            info("REAPER " .. latest .. " has passed IYLAV AUDIO Extension's compatibility check.\nYou can install it now (you have " .. run .. "):\nConsole menu > Updates > Install REAPER " .. latest .. " now.")
          end
        elseif reaper.GetExtState(EXT, "rv_new_shown") ~= latest then
          reaper.SetExtState(EXT, "rv_new_shown", latest, true)
          info("A new REAPER version is out: " .. latest .. " (you have " .. run .. ").\n"
            .. (has(bad, latest) and "Do NOT install it: it breaks part of IYLAV AUDIO Extension. A fix is on the way."
                or "Please don't install it yet: IYLAV AUDIO Extension's dependencies have to be checked with it first.\nYou will get a notice here as soon as it has passed the test."))
        end
      elseif run ~= "" and ok ~= "" and not has(ok, run) and reaper.GetExtState(EXT, "rv_run_shown") ~= run then
        local maxok = "0"
        for x in ok:gmatch("%S+") do if newer(x, maxok) then maxok = x end end
        if newer(run, maxok) then
          reaper.SetExtState(EXT, "rv_run_shown", run, true)
          info("You are running REAPER " .. run .. ", which has not been checked with IYLAV AUDIO Extension yet.\nIf something misbehaves, REAPER " .. maxok .. " is the last checked version.")
        end
      end
    end
    return
  end
  if now - S.rv_t0 < 30 or reaper.GetPlayState() ~= 0 then return end
  if reaper.GetExtState(EXT, "rv_day") == os.date("%Y-%m-%d") then S.rv_done = true; return end
  os.remove(OUT_RV); S.rv_wait, S.rv_t = true, now
  bg("reaper " .. q(OUT_RV))
end

return U
