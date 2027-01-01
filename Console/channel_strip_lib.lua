-- channel_strip_lib.lua  –  a "Channel Strip" lánc függvényei és közös segédfüggvények.
-- Ezt a fájlt ne futtasd közvetlenül; a Console_Engine.lua tölti be.

local L = {}

L.CTRL_NAME  = "Clean Strip"         -- shown name (was "Channel Strip"; found by file name)
L.CTRL_FILE  = "Channel_Strip.jsfx"
L.FX = { flt = "Strip Filters", gate = "Strip Gate", comp = "Strip Comp", eq = "Strip EQ" }
L.TAPE = "Strip Tape"
L.NUM = 43
L.ARM = 40
L.INSLOT = 41
L.AMPSEL = 42
L.BASSSEL = 43
L.EDIT = 29
L.DS = "Strip De-esser"

-- Itt finomhangolhatók a fix (panelen nem állítható) értékek
L.GATE_ATTACK = { normal = 1.5, fast = 0.1 }   -- ms
L.COMP_ATTACK = { normal = 10,  fast = 1   }   -- ms
L.COMP_KNEE   = 2                              -- dB
L.FILTER_Q    = 0.707                          -- HPF/LPF Q (Butterworth)
-- The strip's modules are REAPER's own plug-ins. Until 1.101.472 they were IYLAV's own
-- JSFX. names = what is loaded, rea = how REAPER identifies it.
L.OWN = {
  flt  = { names = { "ReaEQ (Cockos)", "ReaEQ" }, rea = "reaeq" },
  gate = { names = { "ReaGate (Cockos)", "ReaGate" }, rea = "reagate" },
  comp = { names = { "ReaComp (Cockos)", "ReaComp" }, rea = "reacomp" },
  eq   = { names = { "ReaEQ (Cockos)", "ReaEQ" }, rea = "reaeq" },
  ds   = { names = { "ReaXcomp (Cockos)", "ReaXcomp" }, rea = "reaxcomp" },   -- only the highs
}
local function ident(tr, fx)
  if not fx or fx < 0 then return "" end
  local ok, id = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
  if ok and id and id ~= "" then return id:lower() end
  local _, nm = reaper.TrackFX_GetFXName(tr, fx, "")
  return (nm or ""):lower()
end
function L.is_rea(tr, fx, key) return ident(tr, fx):find(L.OWN[key].rea, 1, true) ~= nil end
L.ident = ident
L.SHELF_Q     = 0.8                            -- LF/HF polc meredeksége

local S = {
  flt_in=1, hpf=2, lpf=3,
  gate_in=4, g_thr=5, g_range=6, g_hold=7, g_rel=8, g_fast=9,
  c_in=10, c_thr=11, c_ratio=12, c_rel=13, c_fast=14, c_mk=15,
  eq_in=16, lf_g=17, lf_f=18, lmf_g=19, lmf_f=20, lmf_q=21,
  hmf_g=22, hmf_f=23, hmf_q=24, hf_g=25, hf_f=26,
  tape_in=27, tape_edit=28, edit_req=29,
  aux1=30, aux2=31, aux3=32, aux4=33, aux5=34, aux6=35,
  ds_in=37, ds_freq=38, ds_thr=39,
  c_att=46, g_att=47,                    -- gate ATTACK in ms
                              -- compressor ATTACK in ms (a real attack control
}                                        -- instead of FAST ATTACK; 0 = an older strip: follows the FAST switch)
L.EXTRA = { 46, 47 }                         -- strip parameters after L.NUM that the engine also watches
L.S = S

L.SECTION = {}
local function sec(name, keys) for _, k in ipairs(keys) do L.SECTION[S[k]] = name end end
sec("flt",  {"flt_in","hpf","lpf"})
sec("gate", {"gate_in","g_thr","g_range","g_hold","g_rel","g_fast","g_att"})
sec("comp", {"c_in","c_thr","c_ratio","c_rel","c_fast","c_mk","c_att"})
sec("eq",   {"eq_in","lf_g","lf_f","lmf_g","lmf_f","lmf_q","hmf_g","hmf_f","hmf_q","hf_g","hf_f"})

function L.log(s) reaper.ShowConsoleMsg("[Console] " .. s .. "\n") end
local warned = {}
local function warn(key, msg) if not warned[key] then warned[key] = true; L.log(msg) end end

-- ---------------------------------------------------------------- helpers
function L.q2bw(q)                       -- Q -> sávszélesség oktávban
  local x = 1 / (2 * q)
  return 2 / math.log(2) * math.log(x + math.sqrt(x * x + 1))
end

local function parse(s)
  if not s or s == "" then return nil end
  local l = s:lower()
  if l:find("inf", 1, true) then
    return l:find("-inf", 1, true) and -math.huge or math.huge
  end
  local num = l:match("%-?%d*%.?%d+")
  if not num then return nil end
  local v = tonumber(num)
  if not v then return nil end
  if l:match("%d%s*k") then v = v * 1000 end
  return v
end

L.parse = parse

local function fmt_norm(tr, fx, p, n)
  local ok, s = reaper.TrackFX_FormatParamValueNormalized(tr, fx, p, n, "")
  if ok and s and s ~= "" then return s end
  reaper.TrackFX_SetParamNormalized(tr, fx, p, n)
  local _, s2 = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
  return s2
end

-- Paraméter beállítása valós egységben (dB, ms, Hz, oktáv…): a plugin saját
-- kijelzett értéke alapján bináris kereséssel találja meg a normalizált értéket.
-- The position found is remembered per plug-in, parameter and value (many new tracks get the same settings); it counts only when the plug-in
-- shows the same text there as the first time, otherwise the search runs again.
local found = {}
function L.set_value(tr, fx, p, target)
  -- JSFX (IYLAV's own plug-ins and every other JS): the API takes the slider's own value directly – no search.
  local okid, id = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
  local _, fxn = reaper.TrackFX_GetFXName(tr, fx, "")
  if (okid and id and id:lower():find("%.jsfx")) or (fxn or ""):find("^JS:") then
    local _, mn, mx = reaper.TrackFX_GetParam(tr, fx, p)
    if target == -math.huge then target = mn elseif target == math.huge then target = mx end
    if mn and mx and mx > mn then target = math.max(mn, math.min(mx, target)) end
    reaper.TrackFX_SetParam(tr, fx, p, target)
    return true
  end
  if target == math.huge then reaper.TrackFX_SetParamNormalized(tr, fx, p, 1); return true end
  local _, pname = reaper.TrackFX_GetParamName(tr, fx, p, "")
  local key = okid and id and id ~= "" and target ~= -math.huge and (id .. "|" .. p .. "|" .. (pname or "") .. "|" .. string.format("%.17g", target))
  local f = key and found[key]
  if f and fmt_norm(tr, fx, p, 0) == f.lo and fmt_norm(tr, fx, p, 1) == f.hi and fmt_norm(tr, fx, p, f.n) == f.text then
    reaper.TrackFX_SetParamNormalized(tr, fx, p, f.n)
    return true
  end
  local vlo, vhi = parse(fmt_norm(tr, fx, p, 0)), parse(fmt_norm(tr, fx, p, 1))
  if not vlo or not vhi or vlo == vhi then return false end
  local inc = vhi > vlo
  -- a JSFX slider gives 1.9 as 1.9000000000000001: without a tolerance both edges fall on the same side and the next step is taken
  if target == -math.huge then reaper.TrackFX_SetParamNormalized(tr, fx, p, inc and 0 or 1); return true end
  local eps = 0.000001 * math.max(1, math.abs(target))
  -- both edges of the stretch that shows the target; its middle is taken, so the shown value is the target and not its
  -- neighbour (1.101.473: at the edge the value read back differed by one step and crept away)
  local function edge(upper)
    local lo, hi = 0.0, 1.0
    for _ = 1, 24 do
      local mid = (lo + hi) * 0.5
      local v = parse(fmt_norm(tr, fx, p, mid))
      if not v then break end
      local below
      if inc then below = v < target - eps or (upper and v <= target + eps) else below = v > target + eps or (upper and v >= target - eps) end
      if below then lo = mid else hi = mid end
    end
    return (lo + hi) * 0.5
  end
  local n = (edge(false) + edge(true)) * 0.5
  if key then found[key] = { n = n, text = fmt_norm(tr, fx, p, n), lo = fmt_norm(tr, fx, p, 0), hi = fmt_norm(tr, fx, p, 1) } end
  reaper.TrackFX_SetParamNormalized(tr, fx, p, n)
  return true
end

-- ---------------------------------------------------------------- FX keresés (konténerekben is)
-- REAPER 7 FX-konténer: a lánc moduljai egy "Strip Modules" / "Master Modules" konténerben vannak,
-- így a sáv FX-listájában csak a panel és a konténer látszik. REAPER 6 alatt minden a fő láncban marad.
L.HAS_CONTAINERS = (tonumber((reaper.GetAppVersion() or ""):match("^(%d+)")) or 0) >= 7
L.STRIP_CONT = "Strip Modules"
L.STRIP_ORDER = { "Strip Tape", "Strip Filters", "Strip Gate", "Strip Comp", "Strip EQ", "Strip De-esser" }

local function rname(tr, i)
  local ok, rn = reaper.TrackFX_GetNamedConfigParm(tr, i, "renamed_name")
  return ok and rn or ""
end

function L.child_count(tr, cont)
  local ok, v = reaper.TrackFX_GetNamedConfigParm(tr, cont, "container_count")
  return ok and tonumber(v) or nil
end

-- egy konténer (fő láncbeli index) j-edik elemének címe
function L.child_addr(tr, cont, j)
  return 0x2000000 + (j + 1) * (reaper.TrackFX_GetCount(tr) + 1) + (cont + 1)
end

-- small letters, the Hungarian ones too: Lua's lower() leaves accented capitals alone, so "Ének" and "GITÁR" were not recognised
local LOW = { ["Á"] = "á", ["É"] = "é", ["Í"] = "í", ["Ó"] = "ó", ["Ö"] = "ö", ["Ő"] = "ő", ["Ú"] = "ú", ["Ü"] = "ü", ["Ű"] = "ű" }
function L.low(s) return ((s or ""):lower():gsub("[\195\197][\128-\191]", LOW)) end
function L.find_top(tr, name)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    if rname(tr, i) == name then return i end
  end
  return -1
end

-- the master's one loudness meter (Console_Meter.jsfx); until 1.101.482 it was called "Master Analyzer" – found by either name
-- or by its file, and renamed. The Analyzer window carried that name for two versions, so the old name alone is not enough.
L.METER = "IYLAV – Console Meter"
function L.console_meter(tr)
  local i = L.find_top(tr, L.METER)
  if i >= 0 then return i end
  for k = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, id = reaper.TrackFX_GetNamedConfigParm(tr, k, "fx_ident")
    if (id or ""):find("Console_Meter.jsfx", 1, true) then
      reaper.TrackFX_SetNamedConfigParm(tr, k, "renamed_name", L.METER)
      return k
    end
  end
  return -1
end
function L.add_console_meter(tr)
  for _, n in ipairs({ "JS:Console_Meter.jsfx", "JS:Console_Meter", "Console_Meter.jsfx" }) do
    local i = reaper.TrackFX_AddByName(tr, n, false, -1)
    if i >= 0 then reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", L.METER); return i end
  end
  return -1
end

-- név szerint keres a fő láncban és az első szintű konténerekben; visszaadja az indexet/címet vagy -1-et
-- (1.101.390) the Console Mixer asks this dozens of times per strip and frame: the last answer is remembered and checked
-- with two cheap calls (the chain's FX count and the renamed name at that address) before it is used again
local FFC = {}
local find_fx_raw
-- forget the remembered answers: after a plug-in was moved into a container (the top-level count is then the same as before
-- it was added, so "not there" stayed valid for half a second and the caller added it again – three Colour EQs, M/S and
-- clippers on one master, 2026-12-23), and before every "add it if it is missing" (another script may have added it)
function L.forget() FFC = {} end
function L.find_fx(tr, name)
  local key = tostring(tr) .. "\0" .. name
  local c = FFC[key]
  local n = reaper.TrackFX_GetCount(tr)
  if c and c.n == n then
    if c.i < 0 then
      if reaper.time_precise() - c.t < 0.5 then return -1 end
    elseif rname(tr, c.i) == name then return c.i end
  end
  local i = find_fx_raw(tr, name)
  FFC[key] = { i = i, n = n, t = reaper.time_precise() }
  return i
end
find_fx_raw = function(tr, name)
  local i = L.find_top(tr, name)
  if i >= 0 then return i end
  local n = reaper.TrackFX_GetCount(tr)
  for c = 0, n - 1 do
    local cc = L.child_count(tr, c)
    if cc then
      for j = 0, cc - 1 do
        local a = 0x2000000 + (j + 1) * (n + 1) + (c + 1)
        if rname(tr, a) == name then return a end
      end
    end
  end
  return -1
end

-- a konténeren belüli pozíció (0-tól), vagy -1
function L.child_index(tr, cont, name)
  local cc = L.child_count(tr, cont) or 0
  for j = 0, cc - 1 do
    if rname(tr, L.child_addr(tr, cont, j)) == name then return j end
  end
  return -1
end

-- egy fő láncbeli FX áthelyezése a konténerbe (j = pozíció, nil = a végére)
function L.move_into(tr, idx, cont_name, j)
  local cont = L.find_top(tr, cont_name)
  if cont < 0 then return false end
  local cc = L.child_count(tr, cont) or 0
  if j == nil or j > cc then j = cc end
  local r = reaper.TrackFX_CopyToTrack(tr, idx, tr, L.child_addr(tr, cont, j), true)
  L.forget()
  return r
end

-- plugin felrakása: ha van konténer, abba (j pozícióra), különben a fő lánc pos pozíciójára
-- names = próbálandó nevek; visszaadja az új FX indexét/címét vagy -1-et
function L.place(tr, names, rename, pos, cont_name, j)
  local use_c = cont_name and L.find_top(tr, cont_name) >= 0
  for _, n in ipairs(names) do
    local i = reaper.TrackFX_AddByName(tr, n, false, (use_c or not pos) and -1 or (-1000 - pos))
    if i >= 0 then
      reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", rename)
      if use_c then L.move_into(tr, i, cont_name, j) end
      L.forget()
      return L.find_fx(tr, rename)
    end
  end
  return -1
end

-- konténer létrehozása a pos pozícióra (ha a REAPER tudja és még nincs)
function L.make_container(tr, pos, cont_name)
  if not L.HAS_CONTAINERS then return false end
  if L.find_top(tr, cont_name) >= 0 then return true end
  local ci = reaper.TrackFX_AddByName(tr, "Container", false, -1000 - pos)
  if ci < 0 then return false end
  reaper.TrackFX_SetNamedConfigParm(tr, ci, "renamed_name", cont_name)
  return true
end

-- korábbi (konténer nélküli) lánc átrendezése konténerbe, a megadott sorrendben
function L.containerize(tr, ctrl_idx, cont_name, order)
  if not L.HAS_CONTAINERS or L.find_top(tr, cont_name) >= 0 then return false end
  local any = false
  for _, n in ipairs(order) do if L.find_top(tr, n) >= 0 then any = true end end
  if not any then return false end
  if not L.make_container(tr, ctrl_idx + 1, cont_name) then return false end
  for _, n in ipairs(order) do
    local i = L.find_top(tr, n)
    if i >= 0 then L.move_into(tr, i, cont_name, nil) end
  end
  return true
end

-- plugin saját ablakának nyitása/zárása
-- 1.101.475: REAPER's seven plug-ins behind the Console open in IYLAV's own window ("IYLAV - Plug-in window.lua"): it scales, and shows every
-- parameter. One window; another module's header shows that module in it, the same header again closes it. Its REAPER WINDOW key = the original
L.WIN = "IYLAVWin"
function L.window_state()                       -- the track and plug-in the window shows now, or nil
  local t, tg, fg = reaper.GetExtState(L.WIN, "beat"):match("^([%d%.]+)|([^|]*)|([^|]*)$")
  if not t or math.abs(reaper.time_precise() - tonumber(t)) > 1.5 then return nil end
  return tg, fg
end
function L.own_window(tr, fx)
  if not L.RU then local ok, u = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "rea_ui_lib.lua"); L.RU = ok and u.init(L) or {} end
  if not L.RU.kind or not L.RU.kind(tr, fx) then return false end
  local tg, fg = reaper.GetTrackGUID(tr), reaper.TrackFX_GetFXGUID(tr, fx)
  if not tg or not fg then return false end
  local st, sf = L.window_state()
  if st == tg and sf == fg then reaper.SetExtState(L.WIN, "cmd", "close", false) return true end
  reaper.SetExtState(L.WIN, "target", tg .. "|" .. fg, false)
  if st then return true end                                           -- it is open: it takes the new plug-in over
  local path = (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "IYLAV - Plug-in window.lua"
  if not reaper.file_exists(path) then return false end
  local id = reaper.AddRemoveReaScript(true, 0, path, true)
  if not id or id == 0 then return false end
  reaper.Main_OnCommand(id, 0)
  return true
end
function L.toggle_window(tr, fx, want)
  if fx < 0 then return end
  local open = reaper.TrackFX_GetFloatingWindow(tr, fx) ~= nil
  if want == nil and not open and L.own_window(tr, fx) then return end
  if want == nil then want = not open end
  if want and not open then reaper.TrackFX_Show(tr, fx, 3)
  elseif not want and open then reaper.TrackFX_Show(tr, fx, 2) end
end

-- Saját JSFX panel keresése (fájlnév vagy "JS: <név>" alapján, hogy pl. egy
-- "... Channel Strip" nevű VST-t ne tévesszen össze vele)
function L.find_js(tr, name, file)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local ok, id = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_ident")
    if ok and id and id:find(file, 1, true) then return i end
    local _, n = reaper.TrackFX_GetFXName(tr, i, "")
    if n and n:match("^JS:%s*" .. name:gsub("%p", "%%%0") .. "%s*$") then return i end
  end
  return -1
end

function L.find_ctrl(tr) return L.find_js(tr, L.CTRL_NAME, L.CTRL_FILE) end

-- ---------------------------------------------------------------- panel-verzió és frissítés
L.JS_VERSION = 20

-- a panel példány verziója (a "Panel version" rejtett slider; régi példányban nincs -> 0)
function L.panel_version(tr, fx)
  for p = reaper.TrackFX_GetNumParams(tr, fx) - 1, 0, -1 do
    local _, n = reaper.TrackFX_GetParamName(tr, fx, p, "")
    if n and n:find("Panel version", 1, true) then return (reaper.TrackFX_GetParam(tr, fx, p)) end
  end
  return 0
end

-- az Effects mappában lévő JSFX fájl verziója
function L.disk_version(file)
  local f = io.open(reaper.GetResourcePath() .. "/Effects/" .. file, "r")
  if not f then return -1 end
  local t = f:read("*a"); f:close()
  return tonumber(t:match("\nslider%d+:ver=(%d+)")) or 0
end

-- A sáv újratöltése a saját állapotából: minden FX újra példányosul, a JSFX a lemezen lévő
-- (új) kódból fordul le. Beállítások, beágyazott nézet, preset-név megmarad.
function L.reload_track(tr)
  local ok, chunk = reaper.GetTrackStateChunk(tr, "", false)
  if ok and chunk ~= "" then reaper.SetTrackStateChunk(tr, chunk, false) end
end

-- Channel Strip panel felrakása egy sáv FX-láncának végére (a láncot utána a motor építi fel)
function L.add_ctrl(tr)
  for _, n in ipairs({ "JS:Channel_Strip.jsfx", "JS:Channel_Strip", "JS:Channel Strip" }) do
    local i = reaper.TrackFX_AddByName(tr, n, false, -1)
    if i >= 0 then return i end
  end
  return -1
end

-- Igaz, ha a lánc egyik eleme sincs még a sávon (akkor kell felépíteni)
function L.chain_missing(tr)
  for _, n in pairs(L.FX) do if L.find_fx(tr, n) >= 0 then return false end end
  return true
end

local pcache = {}
function L.param(tr, fx, pattern)
  local key = reaper.TrackFX_GetFXGUID(tr, fx) .. pattern
  if pcache[key] then return pcache[key] end
  if pcache[key] == false and reaper.time_precise() - (pcache[key .. "\0t"] or 0) < 2 then return nil end   -- a recent miss (1.101.390)
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, nm = reaper.TrackFX_GetParamName(tr, fx, p, "")
    if nm and nm:lower():find(pattern) then pcache[key] = p; return p end
  end
  pcache[key] = false; pcache[key .. "\0t"] = reaper.time_precise()
  return nil
end

local function set_named(tr, fx, pattern, value, who)
  local p = L.param(tr, fx, pattern)
  if not p then
    if reaper.TrackFX_GetNumParams(tr, fx) <= 3 then return end      -- the empty placeholder of a plug-in that is not here: nothing to set, no window
    warn(who .. pattern, ("parameter '%s' not found in: %s"):format(pattern, who))
    return
  end
  L.set_value(tr, fx, p, value)
end

-- ReaEQ: sávonként 3 paraméter (frekvencia, erősítés, sávszélesség)
local function eq_set(tr, fx, band, ptype, value)
  L.set_value(tr, fx, band * 3 + ptype, value)
end

-- ReaEQ sávtípus beállítása. want: 0=HP 1=low shelf 2=band 3=notch 4=high shelf 5=LP
-- (a TrackFX_GetEQParam kódjai). A belső BANDTYPE kódot végigpróbálja, így verziófüggetlen.
function L.set_band_type(tr, fx, band, want)
  local function cur()
    local ok, bt = reaper.TrackFX_GetEQParam(tr, fx, band * 3)
    return ok and bt
  end
  if cur() == want then return true end
  for code = 0, 12 do
    reaper.TrackFX_SetNamedConfigParm(tr, fx, "BANDTYPE" .. band, tostring(code))
    if cur() == want then return true end
  end
  return false
end

local function band_on(tr, fx, band, on)
  reaper.TrackFX_SetNamedConfigParm(tr, fx, "BANDENABLED" .. band, on and "1" or "0")
end

L.set_named = set_named
L.eq_set = eq_set
L.band_on = band_on
L.warn = warn

-- ---------------------------------------------------------------- apply
-- v: 26 elemű tömb a vezérlő értékeivel; changed: {[sliderIndex]=true} vagy nil (= mind)
function L.apply(tr, v, changed)
  local function ch(i) return (not changed) or changed[i] end

  -- Tape (IYLAV – Multitrack Tape, Airwindows Tape + the machine): csak akkor kerül fel, amikor először bekapcsolod
  -- (az EDIT gomb a modulnév-kattintás útját használja: L.open_module 101; preset-váltás nem nyit ablakot)
  if ch(S.tape_in) then
    local on = v[S.tape_in] > 0.5
    local tfx = L.find_fx(tr, L.TAPE)
    if tfx >= 0 then
      -- off = OFFLINE (unloaded, no CPU – 40 tape tracks must not stay loaded); on = online again, same settings
      if on and reaper.TrackFX_GetOffline(tr, tfx) then reaper.TrackFX_SetOffline(tr, tfx, false) end
      reaper.TrackFX_SetEnabled(tr, tfx, on)
      if not on and not reaper.TrackFX_GetOffline(tr, tfx) then reaper.TrackFX_SetOffline(tr, tfx, true) end
    end
  end

  -- De-esser (ReaComp, detektor felülátereszt): csak akkor kerül fel, amikor először bekapcsolod
  if ch(S.ds_in) or ch(S.ds_freq) or ch(S.ds_thr) then
    local on = v[S.ds_in] > 0.5
    local dfx = L.find_fx(tr, L.DS)
    local fresh = false
    if dfx < 0 and on and ch(S.ds_in) then dfx = L.add_deesser(tr); fresh = true end
    if dfx >= 0 then
      if ch(S.ds_in) then reaper.TrackFX_SetEnabled(tr, dfx, on) end
      if fresh or ch(S.ds_freq) then L.ds_set(tr, dfx, "freq", v[S.ds_freq], L.DS) end
      if fresh or ch(S.ds_thr) then L.ds_set(tr, dfx, "thr", v[S.ds_thr], L.DS) end
    end
  end

  -- Filters
  local fx = L.find_fx(tr, L.FX.flt)
  if fx >= 0 then
    if ch(S.flt_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.flt_in] > 0.5) end
    if ch(S.hpf) then
      local on = v[S.hpf] > 20.5
      band_on(tr, fx, 0, on)
      if on then eq_set(tr, fx, 0, 0, v[S.hpf]) end
    end
    if ch(S.lpf) then
      local on = v[S.lpf] < 21990
      band_on(tr, fx, 3, on)
      if on then eq_set(tr, fx, 3, 0, v[S.lpf]) end
    end
  end

  -- Gate / expander
  fx = L.find_fx(tr, L.FX.gate)
  if fx >= 0 then
    local w = L.FX.gate
    if ch(S.gate_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.gate_in] > 0.5) end
    if ch(S.g_thr)  then set_named(tr, fx, "^thresh",  v[S.g_thr],  w) end
    if ch(S.g_hold) then set_named(tr, fx, "^hold",    v[S.g_hold], w) end
    if ch(S.g_rel)  then set_named(tr, fx, "^release", v[S.g_rel],  w) end
    if ch(S.g_fast) or ch(S.g_att) then
      local a = v[S.g_att] or 0
      if a <= 0 or (ch(S.g_fast) and not ch(S.g_att)) then
        -- the FAST switch (an older preset or project) sets the ATTACK knob to what FAST / normal meant
        a = v[S.g_fast] > 0.5 and L.GATE_ATTACK.fast or L.GATE_ATTACK.normal
        local c = L.find_ctrl(tr)
        if c >= 0 then reaper.TrackFX_SetParam(tr, c, S.g_att - 1, a) end
      end
      set_named(tr, fx, "^attack", a, w)
    end
    if ch(S.g_range) then
      -- Range = zárt kapunál átengedett jel (Dry); a Wet-et úgy kompenzáljuk,
      -- hogy nyitott kapunál a szint 0 dB maradjon.
      local r, dry, wet = v[S.g_range]
      if r >= 39.9 then dry, wet = -math.huge, 0
      elseif r <= 0.1 then dry, wet = 0, -math.huge
      else dry = -r; wet = 20 * math.log(1 - 10 ^ (-r / 20), 10) end
      set_named(tr, fx, "^dry", dry, w)
      set_named(tr, fx, "^wet", wet, w)
    end
  end

  -- Compressor
  fx = L.find_fx(tr, L.FX.comp)
  if fx >= 0 then
    local w = L.FX.comp
    if ch(S.c_in)    then reaper.TrackFX_SetEnabled(tr, fx, v[S.c_in] > 0.5) end
    if ch(S.c_thr)   then set_named(tr, fx, "^thresh",  v[S.c_thr],   w) end
    if ch(S.c_ratio) then set_named(tr, fx, "^ratio",   v[S.c_ratio], w) end
    if ch(S.c_rel)   then set_named(tr, fx, "^release", v[S.c_rel],   w) end
    if ch(S.c_fast) or ch(S.c_att) then
      local a = v[S.c_att] or 0
      if a <= 0 or (ch(S.c_fast) and not ch(S.c_att)) then
        -- the FAST switch (an older preset or project) sets the ATTACK knob to what FAST / normal meant
        a = v[S.c_fast] > 0.5 and L.COMP_ATTACK.fast or L.COMP_ATTACK.normal
        local c = L.find_ctrl(tr)
        if c >= 0 then reaper.TrackFX_SetParam(tr, c, S.c_att - 1, a) end
      end
      set_named(tr, fx, "^attack", a, w)
    end
    if ch(S.c_mk)    then set_named(tr, fx, "^wet", v[S.c_mk], w) end
  end

  -- EQ: ReaEQ (band 0 = LF shelf, 1 = LMF, 2 = HMF, 3 = HF shelf)
  fx = L.find_fx(tr, L.FX.eq)
  if fx >= 0 then
    if ch(S.eq_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.eq_in] > 0.5) end
    if ch(S.lf_f)  then eq_set(tr, fx, 0, 0, v[S.lf_f])  end
    if ch(S.lf_g)  then eq_set(tr, fx, 0, 1, v[S.lf_g])  end
    if ch(S.lmf_f) then eq_set(tr, fx, 1, 0, v[S.lmf_f]) end
    if ch(S.lmf_g) then eq_set(tr, fx, 1, 1, v[S.lmf_g]) end
    if ch(S.lmf_q) then eq_set(tr, fx, 1, 2, L.q2bw(v[S.lmf_q])) end
    if ch(S.hmf_f) then eq_set(tr, fx, 2, 0, v[S.hmf_f]) end
    if ch(S.hmf_g) then eq_set(tr, fx, 2, 1, v[S.hmf_g]) end
    if ch(S.hmf_q) then eq_set(tr, fx, 2, 2, L.q2bw(v[S.hmf_q])) end
    if ch(S.hf_f)  then eq_set(tr, fx, 3, 0, v[S.hf_f])  end
    if ch(S.hf_g)  then eq_set(tr, fx, 3, 1, v[S.hf_g])  end
  end
end

-- the de-esser: ReaXcomp with its four bands; 1 – 3 pass the sound untouched (1:1), band 4 = everything above FREQ, 6:1
function L.ds_set(tr, fx, what, value, who)
  if not L.is_rea(tr, fx, "ds") then return end
  if what == "thr" then return set_named(tr, fx, "^4%-thresh", value, who) end
  -- the band tops may not cross each other: written twice, so any old order comes out right
  for _ = 1, 2 do for b, k in ipairs({ 0.25, 0.5, 1 }) do set_named(tr, fx, "^" .. b .. "%-band top", value * k, who) end end
end
function L.ds_get(tr, fx, what) return L.shown_named(tr, fx, what == "freq" and "^3%-band top" or "^4%-thresh") end
function L.ds_setup(tr, fx)
  local function off(pat) local p = L.param(tr, fx, pat); if p then reaper.TrackFX_SetParamNormalized(tr, fx, p, 0) end end
  for b = 1, 4 do
    local n = "^" .. b .. "%-"
    off(n .. "make up"); off(n .. "auto rel"); off(n .. "feedback")
    set_named(tr, fx, n .. "gain", 0, L.DS)
    set_named(tr, fx, n .. "ratio", b == 4 and 6 or 1, L.DS)
    set_named(tr, fx, n .. "knee", 0, L.DS)
    set_named(tr, fx, n .. "attack", 1, L.DS)
    set_named(tr, fx, n .. "release", 60, L.DS)
  end
  set_named(tr, fx, "^4%-band top", math.huge, L.DS)       -- up to the top
  L.ds_set(tr, fx, "freq", 6000, L.DS)
end

-- a freshly loaded REAPER plug-in gets the fixed settings of its place (band types, knee, look-ahead off …)
function L.setup_rea(tr, fx, key)
  if fx < 0 or not L.is_rea(tr, fx, key) then return false end
  local ok = true
  if key == "flt" then            -- band 1 = high-pass, band 4 = low-pass, the two middle bands off
    ok = L.set_band_type(tr, fx, 0, 0) and L.set_band_type(tr, fx, 3, 5)
    band_on(tr, fx, 1, false); band_on(tr, fx, 2, false); band_on(tr, fx, 4, false)      -- (ReaEQ's own fifth band: a high-pass)
    for _, b in ipairs({ 0, 3 }) do eq_set(tr, fx, b, 1, 0); eq_set(tr, fx, b, 2, L.q2bw(L.FILTER_Q)) end
  elseif key == "eq" then         -- low shelf, bell, bell, high shelf
    ok = L.set_band_type(tr, fx, 0, 1) and L.set_band_type(tr, fx, 1, 2) and L.set_band_type(tr, fx, 2, 2) and L.set_band_type(tr, fx, 3, 4)
    for b = 0, 3 do band_on(tr, fx, b, true) end
    band_on(tr, fx, 4, false)
    eq_set(tr, fx, 0, 2, L.q2bw(L.SHELF_Q)); eq_set(tr, fx, 3, 2, L.q2bw(L.SHELF_Q))
  elseif key == "gate" then set_named(tr, fx, "^pre%-open", 0, "ReaGate")
  elseif key == "comp" then
    set_named(tr, fx, "^pre%-comp", 0, "ReaComp"); set_named(tr, fx, "^knee", L.COMP_KNEE, "ReaComp")
  elseif key == "ds" then L.ds_setup(tr, fx) end
  if not ok then L.log("ReaEQ: the band types could not be verified – check them in its window.") end
  return ok
end

L.SLOTS = { { "flt", "flt" }, { "gate", "gate" }, { "comp", "comp" }, { "eq", "eq" } }
-- a REAPER plug-in's value in real units, as it shows it (dB, ms, Hz, :1); nil = unreadable
function L.shown(tr, fx, p)
  if not p then return nil end
  local ok, s = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
  return ok and parse(s) or nil
end
function L.shown_named(tr, fx, pat) return L.shown(tr, fx, L.param(tr, fx, pat)) end
function L.bw2q(bw) local x = 2 ^ bw; return math.sqrt(x) / math.max(x - 1, 0.0001) end
function L.eq_band_on(tr, fx, b)
  local ok, s = reaper.TrackFX_GetNamedConfigParm(tr, fx, "BANDENABLED" .. b)
  return not ok or s ~= "0"
end
-- the values of the strip's REAPER plug-ins as the panel shows them: { panel index, value, tolerance }. The plug-ins show rounded
-- values, so a difference inside the rounding is no change
local function freq_tol(f) return math.max(0.6, f * 0.012) end
function L.rea_back(tr, S_, bands, fx, map)        -- a ReaEQ: bands = { { freq index, gain index, Q index }, … } from band 0
  for b, m in ipairs(bands) do
    local f, g = L.shown(tr, fx, (b - 1) * 3), L.shown(tr, fx, (b - 1) * 3 + 1)
    local on = L.eq_band_on(tr, fx, b - 1)
    if m.off then map[#map + 1] = { m[1], (not on) and m.off or f, freq_tol(f or 100) }   -- HPF / LPF: a band switched off = OFF
    else
      map[#map + 1] = { m[1], f, freq_tol(f or 100) }
      if m[2] then map[#map + 1] = { m[2], on and (g == -math.huge and -60 or g) or 0, 0.06 } end
      if m[3] then local bw = L.shown(tr, fx, (b - 1) * 3 + 2); local q = bw and L.bw2q(math.max(bw, 0.01)); map[#map + 1] = { m[3], q, math.max(0.02, (q or 1) * 0.03) } end
    end
  end
end
local function ms_tol(x) return math.max(0.06, (x or 0) * 0.01) end
function L.strip_back(tr)
  local map = {}
  local function on(key, slot) local f = L.find_fx(tr, slot); return f >= 0 and not reaper.TrackFX_GetOffline(tr, f) and L.is_rea(tr, f, key) and f or nil end
  local f = on("flt", L.FX.flt)
  if f then L.rea_back(tr, S, { { S.hpf, off = 20 } }, f, map)
    local x = L.shown(tr, f, 9); map[#map + 1] = { S.lpf, L.eq_band_on(tr, f, 3) and x or 22000, freq_tol(x or 1000) } end
  f = on("eq", L.FX.eq)
  if f then L.rea_back(tr, S, { { S.lf_f, S.lf_g }, { S.lmf_f, S.lmf_g, S.lmf_q }, { S.hmf_f, S.hmf_g, S.hmf_q }, { S.hf_f, S.hf_g } }, f, map) end
  f = on("comp", L.FX.comp)
  if f then
    local a, rl = L.shown_named(tr, f, "^attack"), L.shown_named(tr, f, "^release")
    map[#map + 1] = { S.c_thr, L.shown_named(tr, f, "^thresh"), 0.06 }; map[#map + 1] = { S.c_ratio, L.shown_named(tr, f, "^ratio"), 0.06 }
    map[#map + 1] = { S.c_att, a, ms_tol(a) }; map[#map + 1] = { S.c_rel, rl, math.max(0.6, ms_tol(rl)) }; map[#map + 1] = { S.c_mk, L.shown_named(tr, f, "^wet"), 0.06 }
  end
  f = on("gate", L.FX.gate)
  if f then
    local a, h, rl, d = L.shown_named(tr, f, "^attack"), L.shown_named(tr, f, "^hold"), L.shown_named(tr, f, "^release"), L.shown_named(tr, f, "^dry")
    map[#map + 1] = { S.g_thr, L.shown_named(tr, f, "^thresh"), 0.06 }; map[#map + 1] = { S.g_att, a, math.max(0.6, ms_tol(a)) }      -- (ReaGate shows whole ms)
    map[#map + 1] = { S.g_hold, h, math.max(0.6, ms_tol(h)) }; map[#map + 1] = { S.g_rel, rl, math.max(0.6, ms_tol(rl)) }
    if d then map[#map + 1] = { S.g_range, d <= -40 and 40 or -d, 0.06 } end
  end
  f = on("ds", L.DS)
  if f then local x = L.ds_get(tr, f, "freq"); map[#map + 1] = { S.ds_freq, x, freq_tol(x or 6000) }; map[#map + 1] = { S.ds_thr, L.ds_get(tr, f, "thr"), 0.06 } end
  return map
end
function L.sync_strip_rea(tr, c, v)
  local moved = L.sync_map(tr, c, v, L.strip_back(tr))
  for _, m in ipairs({ { "flt", L.FX.flt, S.flt_in }, { "gate", L.FX.gate, S.gate_in }, { "comp", L.FX.comp, S.c_in }, { "eq", L.FX.eq, S.eq_in }, { "ds", L.DS, S.ds_in } }) do
    local f = L.find_fx(tr, m[2])
    if f >= 0 and L.is_rea(tr, f, m[1]) then
      local en = reaper.TrackFX_GetEnabled(tr, f) and not reaper.TrackFX_GetOffline(tr, f)
      if en ~= (v[m[3]] > 0.5) then reaper.TrackFX_SetParam(tr, c, m[3] - 1, en and 1 or 0); v[m[3]] = (reaper.TrackFX_GetParam(tr, c, m[3] - 1)) end
    end
  end
  return moved
end
-- the bus / master panel follows its plug-ins' own windows (1.101.471). map = { panel index, plug-in value as the panel shows it
-- (nil = not known now) }. A stepped or narrower panel control shows the nearest value and the plug-in keeps its own exactly.
-- Returns the panel indexes the plug-ins own: opening a project must not write the panel's (nearest) values over them.
function L.sync_map(tr, c, v, map)
  local owned = {}
  for _, m in ipairs(map) do
    local i, x = m[1], m[2]
    if x and v[i] then
      owned[i] = true
      local _, mn, mx = reaper.TrackFX_GetParam(tr, c, i - 1)
      if mn and mx and mx > mn then x = math.max(mn, math.min(mx, x)) end
      if math.abs(x - v[i]) > (m[3] or 0.001 * math.max(1, math.abs(x))) then
        reaper.TrackFX_SetParam(tr, c, i - 1, x)
        v[i] = (reaper.TrackFX_GetParam(tr, c, i - 1))
        L.moved_t = reaper.time_precise()          -- a control of a plug-in window is being turned: the Console draws at full speed
      end
    end
  end
  return owned
end
-- the values of ReaComp as a bus / master panel shows them
function L.comp_back(tr, fx, S, T, map)
  if fx < 0 or not L.is_rea(tr, fx, "comp") or reaper.TrackFX_GetOffline(tr, fx) then return end
  local function near(list, x)
    if not x then return nil end
    local bi, bd = 1, math.huge
    for i, y in ipairs(list) do local d = math.abs(math.log(y) - math.log(math.max(x, 1e-6))); if d < bd then bi, bd = i, d end end
    return bi - 1
  end
  local function g(pat) return L.shown_named(tr, fx, pat) end
  local ap = L.param(tr, fx, "auto.*rel")
  local auto = ap and reaper.TrackFX_GetParamNormalized(tr, fx, ap) > 0.5
  map[#map + 1] = { S.c_thr, g("^thresh"), 0.06 }
  map[#map + 1] = { S.c_ratio, near(T.ratio, g("^ratio")) }
  map[#map + 1] = { S.c_att, near(T.att, g("^attack")) }
  map[#map + 1] = { S.c_rel, auto and 4 or near(T.rel, g("^release")) }
  -- ReaComp has WET and DRY instead of make-up and MIX: mix = the dry share, make-up = what WET has above its share
  local wet, dry = g("^wet"), g("^dry")
  if wet and dry then
    local mix = 100 * (1 - (dry == -math.huge and 0 or 10 ^ (dry / 20)))
    if mix >= 0 and mix <= 100 then
      map[#map + 1] = { S.c_mix, mix, 1.2 }
      if mix > 0.5 and wet > -100 then map[#map + 1] = { S.c_mk, wet - 20 * math.log(mix / 100, 10), 0.13 } end
    end
  end
  local hp = g("hi.*pass")
  map[#map + 1] = { S.c_sc, hp and math.max(20, hp), 1.2 }
end
-- how often a panel looks at its plug-ins: at once on the track touched last, else every 0.5 s
local BACK_T = {}
function L.back_due(tr, key)
  local now = reaper.time_precise()
  local ok, tn = reaper.GetLastTouchedFX()
  local n = math.max(0, math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER") + 0.5))     -- the master: -1 → 0
  if now - (BACK_T[key] or 0) < ((ok and tn and (tn & 0xFFFF) == n) and 0.05 or 0.5) then return false end
  BACK_T[key] = now
  return true
end

-- ---------------------------------------------------------------- tape machine
-- The strip's / master's TAPE slot: the user's own tape / character plug-in (an older project's ToTape9 keeps working).
-- IYLAV has no own tape: the TAPE slot holds only the user's own tape / character plug-in (the Console's plug-in menu).
-- L.pick_tape(tr) is set by the Mixer.
-- a ToTape9-family machine (our JSFX port or the Airwindows VST): same 9 parameters in the same order
function L.is_totape(name)
  return (name or ""):lower():find("totape9", 1, true) ~= nil
end

-- the user's tape plug-in (I.pick_browser) into the strip's TAPE place: first in the strip container, else after the control
function L.tape_mover(tr, idx)
  if L.find_top(tr, L.STRIP_CONT) >= 0 then return L.move_into(tr, idx, L.STRIP_CONT, 0) end
  local c = L.find_ctrl(tr)
  if c >= 0 and idx ~= c + 1 then reaper.TrackFX_CopyToTrack(tr, idx, tr, c + 1, true) end
end

-- De-esser: ReaXcomp after the Strip EQ (the end of the container): only the band above FREQ is turned down, 6:1, 1 ms / 60 ms
function L.add_deesser(tr)
  local c = L.find_ctrl(tr)
  if c < 0 then return -1 end
  reaper.Undo_BeginBlock()
  local eq = L.find_top(tr, L.FX.eq)
  local i = L.place(tr, L.OWN.ds.names, L.DS, eq >= 0 and eq + 1 or nil, L.STRIP_CONT, nil)
  if i >= 0 then reaper.TrackFX_Show(tr, i, 2); L.setup_rea(tr, i, "ds") end
  reaper.Undo_EndBlock("Channel Strip: add De-esser", -1)
  return i
end

-- modulnévre kattintás a panelen (kód: 101 tape, 102 filters, 103 comp, 104 gate, 105 eq, 107 de-esser)
function L.open_module(tr, code)
  if code == 101 then
    local fx = L.find_fx(tr, L.TAPE)
    if fx < 0 then
      if L.pick_tape then L.pick_tape(tr) end   -- empty: the plug-in menu, your own tape / character plug-in
      return
    end
    L.toggle_window(tr, fx)
    return
  end
  if code == 107 then                       -- DE-ESSER: ha még nincs fent, felteszi
    local fx = L.find_fx(tr, L.DS)
    if fx < 0 then
      fx = L.add_deesser(tr)
      local c = L.find_ctrl(tr)
      if fx >= 0 and c >= 0 then
        local function gp(i) return (reaper.TrackFX_GetParam(tr, c, i - 1)) end
        reaper.TrackFX_SetEnabled(tr, fx, gp(S.ds_in) > 0.5)
        L.ds_set(tr, fx, "freq", gp(S.ds_freq), L.DS)
        L.ds_set(tr, fx, "thr", gp(S.ds_thr), L.DS)
      end
    end
    L.toggle_window(tr, fx)
    return
  end
  if code == 106 then                       -- AUX SENDS: the track's routing in IYLAV's own window; the same title again closes it
    local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
    if not L.RT then local ok, r = pcall(dofile, d .. "routing_lib.lua"); L.RT = ok and r or {} end
    reaper.SetOnlyTrackSelected(tr)
    if L.RT.open and L.RT.open(tr, d) then return end
    reaper.Main_OnCommand(40293, 0)         -- Track: View routing and I/O for current/last touched track (the window is missing)
    return
  end
  local key = ({ [102] = "flt", [103] = "comp", [104] = "gate", [105] = "eq" })[code]
  if key then L.toggle_window(tr, L.find_fx(tr, L.FX[key])) end
end

-- ---------------------------------------------------------------- számérték beírása
local function parse_input(str)
  local l = str:lower():gsub(",", ".")
  if l:find("off") or l:find("ki") then return nil, "off" end
  if l:find("auto") then return nil, "auto" end
  if l:find("full") or l:find("inf") then return nil, "full" end
  local num = l:match("[-+]?%d*%.?%d+")
  if not num then return nil end
  local v = tonumber((num:gsub("^%+", "")))
  if not v then return nil end
  if l:match("%d%s*k") then v = v * 1000 end
  if l:match("%d%s*s%s*$") and not l:match("ms") then v = v * 1000 end   -- "1.2s" -> 1200 ms
  return v
end
L.parse_input = parse_input

local function num_str(v)
  if math.abs(v - math.floor(v + 0.5)) < 1e-6 then return string.format("%.0f", v) end
  return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", ""))
end
L.num_str = num_str

-- A panel egy paraméterének (sidx = JSFX slider száma) beírása párbeszédablakban.
-- special (opcionális): { show = fn(sidx, cur) -> szöveg|nil, parse = fn(sidx, txt) -> érték|nil, hint = fn(sidx) -> szöveg|nil }
function L.edit_param(tr, fx, sidx, title, special)
  local p = sidx - 1
  local cur, mn, mx = reaper.TrackFX_GetParam(tr, fx, p)
  local _, name = reaper.TrackFX_GetParamName(tr, fx, p, "")
  name = (name or ""):gsub("^%-", "")
  local shown = special and special.show and special.show(sidx, cur) or num_str(cur)
  local hint = special and special.hint and special.hint(sidx) or (num_str(mn) .. " … " .. num_str(mx))
  local _, tname = reaper.GetTrackName(tr)
  local ok, txt = reaper.GetUserInputs(title .. " – " .. (tname or ""), 1,
    (name .. " (" .. hint .. "):"):gsub(",", " ") .. ",extrawidth=60", shown)
  if not ok then return end
  local v = special and special.parse and special.parse(sidx, txt)
  if v == nil then
    local x, word = parse_input(txt)
    if word == "off" then v = name:find("LPF") and mx or mn
    elseif word == "full" then v = mx
    else v = x end
  end
  if v == nil then return end
  reaper.TrackFX_SetParam(tr, fx, p, math.max(mn, math.min(mx, v)))
end

function L.read_ctrl(tr, fx)
  local v = {}
  for i = 1, L.NUM do v[i] = (reaper.TrackFX_GetParam(tr, fx, i - 1)) end
  for _, i in ipairs(L.EXTRA) do v[i] = (reaper.TrackFX_GetParam(tr, fx, i - 1)) end
  return v
end

-- ---------------------------------------------------------------- build
-- A panel (c) után felépíti: Strip Filters -> Strip Gate -> Strip Comp -> Strip EQ
function L.build(tr, c)
  local cont = L.make_container(tr, c + 1, L.STRIP_CONT) and L.STRIP_CONT or nil
  local off = cont and 1 or 0
  local ok = true
  for k, d in ipairs(L.SLOTS) do ok = L.place(tr, L.OWN[d[1]].names, L.FX[d[2]], c + k + off, cont, nil) >= 0 and ok end
  if not ok then L.log("ReaEQ / ReaGate / ReaComp could not be loaded.") return false end
  c = L.find_ctrl(tr)
  for _, d in ipairs(L.SLOTS) do
    local f = L.find_fx(tr, L.FX[d[2]])
    reaper.TrackFX_Show(tr, f, 2)
    L.setup_rea(tr, f, d[1])
  end

  L.apply(tr, L.read_ctrl(tr, c), nil)
  return true
end

return L
