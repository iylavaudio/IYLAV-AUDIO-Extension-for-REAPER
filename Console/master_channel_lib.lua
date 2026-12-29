-- master_channel_lib.lua  –  a "Master Channel" lánc függvényei (a Console_Engine.lua tölti be).
-- Közvetlenül ne futtasd.

local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local L = dofile(dir .. "channel_strip_lib.lua")

local M = {}
M.CTRL_NAME = "Master Channel"
M.CTRL_FILE = "Master_Channel.jsfx"
M.GMEM = "MasterChannel"
M.NUM = 24
M.EDIT = 24
M.FX = {
  eq = "Master EQ", comp = "Master Bus Comp", color = "Master Color", xcomp = "Master Multiband", tape = "Master Tape", lim = "Master Limiter", trim = "Master Trim",
  ceq = "Master Colour EQ", ms = "Master M/S", clip = "Master Clipper",
  thd = "IYLAV Analyzer",
                                 -- IYLAV – Analyzer (not the Console Meter, the loudness meter) (loudness, spectrum, stereo, distortion, dynamics, bits), last
}

-- mérőablakok mérete (px) – az egymás melletti elrendezéshez
M.WIN = { xcomp = {820, 520}, tape = {620, 420}, thd = {980, 560} }
-- LUFS, spectrum and goniometer moved into IYLAV – Analyzer – one key under METERING.
-- The old meters (REAPER's loudness meter, the goniometer, the old "Master Spectrum") are no longer added and are removed from
-- masters; ReSpectrum is back as the Live Spectrum (M.live_spectrum, 2026-12-18).
M.METERS = {}

local S = {
  eq_in=1, hpf=2, lf_g=3, lf_f=4, mid_g=5, mid_f=6, mid_q=7, hf_g=8, hf_f=9,
  c_in=10, c_thr=11, c_ratio=12, c_att=13, c_rel=14, c_mk=15, c_sc=16, c_mix=17,
  xc_in=18, l_in=19, l_thr=20, l_ceil=21, l_rel=22, tape_in=23, edit_req=24,
}
M.S = S

local RATIO = { 2, 4, 10 }
local ATT   = { 0.1, 0.3, 1, 3, 10, 30 }     -- ms
local REL   = { 100, 300, 600, 1200 }        -- ms, az 5. állás = Auto

-- lépcsős tekerők beírása (ratio, attack, release)
local function nearest(list, v)
  local bi, bd = 1, math.huge
  for i, x in ipairs(list) do local d = math.abs(math.log(x) - math.log(math.max(v, 1e-6))) if d < bd then bi, bd = i, d end end
  return bi - 1
end
M.SPECIAL = {
  hint = function(sidx)
    if sidx == S.c_ratio then return "2 / 4 / 10" end
    if sidx == S.c_att then return "0.1 / 0.3 / 1 / 3 / 10 / 30 ms" end
    if sidx == S.c_rel then return "0.1 / 0.3 / 0.6 / 1.2 s or auto" end
  end,
  show = function(sidx, cur)
    local i = math.floor(cur + 0.5) + 1
    if sidx == S.c_ratio then return tostring(RATIO[i]) end
    if sidx == S.c_att then return L.num_str(ATT[i]) end
    if sidx == S.c_rel then return i == 5 and "auto" or L.num_str(REL[i] / 1000) end
  end,
  parse = function(sidx, txt)
    local l = txt:lower():gsub(",", ".")
    local num = tonumber((l:match("[-+]?%d*%.?%d+") or ""))
    if sidx == S.c_rel then
      if l:find("auto") then return 4 end
      if not num then return nil end
      local sec = l:find("ms") and num / 1000 or num
      return nearest({0.1, 0.3, 0.6, 1.2}, sec)
    end
    if sidx == S.c_ratio and num then return nearest(RATIO, num) end
    if sidx == S.c_att and num then return nearest(ATT, num) end
  end,
}

local function idx(v, n) return math.max(1, math.min(n, math.floor(v + 0.5) + 1)) end
local function db(lin) return lin <= 0 and -math.huge or 20 * math.log(lin, 10) end

local function set_toggle(tr, fx, pattern, on)
  local p = L.param(tr, fx, pattern)
  if p then reaper.TrackFX_SetParamNormalized(tr, fx, p, on and 1 or 0) end
  return p ~= nil
end

function M.find_ctrl(tr) return L.find_js(tr, M.CTRL_NAME, M.CTRL_FILE) end

function M.chain_missing(tr)
  for _, k in ipairs({"eq", "comp", "xcomp", "lim"}) do
    if L.find_fx(tr, M.FX[k]) >= 0 then return false end
  end
  return true
end

function M.read_ctrl(tr, fx)
  local v = {}
  for i = 1, M.NUM do v[i] = (reaper.TrackFX_GetParam(tr, fx, i - 1)) end
  return v
end

-- ---------------------------------------------------------------- apply
-- the limiter is offline although nothing (recording, below) took it off on purpose. Whose limiter it is does not matter:
-- offline REAPER may not tell the file, and a limiter whose IN is lit has to work
function M.lim_lost(tr, fx)
  if fx < 0 or not reaper.TrackFX_GetOffline or not reaper.TrackFX_GetOffline(tr, fx) then return false end
  local _, saved = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowRecBypass", "", false)
  return not (saved or ""):find(reaper.TrackFX_GetFXGUID(tr, fx) or "?", 1, true)
end
function M.apply(tr, v, changed)
  local function ch(...)
    if not changed then return true end
    for _, i in ipairs({...}) do if changed[i] then return true end end
    return false
  end

  -- EQ: the built-in IYLAV – Master EQ (8 bands: the panel drives HP, LOW shelf, BELL 2 and HIGH shelf; the
  -- others are set in its window), or an older ReaEQ (band0 HPF, band1 LF polc, band2 MID harang, band3 HF polc)
  local fx = L.find_fx(tr, M.FX.eq)
  if fx >= 0 and not M.ident(tr, fx):find("reaeq", 1, true) then
    if ch(S.eq_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.eq_in] > 0.5) end
    fx = -1                                            -- the user's own EQ: only IN
  end
  if fx >= 0 then
    if ch(S.eq_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.eq_in] > 0.5) end
    if ch(S.hpf) then
      local on = v[S.hpf] > 10.5
      L.band_on(tr, fx, 0, on)
      if on then L.eq_set(tr, fx, 0, 0, v[S.hpf]) end
    end
    if ch(S.lf_f)  then L.eq_set(tr, fx, 1, 0, v[S.lf_f])  end
    if ch(S.lf_g)  then L.eq_set(tr, fx, 1, 1, v[S.lf_g])  end
    if ch(S.mid_f) then L.eq_set(tr, fx, 2, 0, v[S.mid_f]) end
    if ch(S.mid_g) then L.eq_set(tr, fx, 2, 1, v[S.mid_g]) end
    if ch(S.mid_q) then L.eq_set(tr, fx, 2, 2, L.q2bw(v[S.mid_q])) end
    if ch(S.hf_f)  then L.eq_set(tr, fx, 3, 0, v[S.hf_f])  end
    if ch(S.hf_g)  then L.eq_set(tr, fx, 3, 1, v[S.hf_g])  end
  end

  -- Bus comp (klasszikus konzol bus comp lépcsős értékei); the user's own compressor in the slot: only IN
  fx = L.find_fx(tr, M.FX.comp)
  -- ReaComp; anything else = the user's own: only IN
  if fx >= 0 and not M.ident(tr, fx):find("reacomp", 1, true) then
    if ch(S.c_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.c_in] > 0.5) end
    fx = -1
  end
  if fx >= 0 then
    local w = M.FX.comp
    if ch(S.c_in)    then reaper.TrackFX_SetEnabled(tr, fx, v[S.c_in] > 0.5) end
    if ch(S.c_thr)   then L.set_named(tr, fx, "^thresh", v[S.c_thr], w) end
    if ch(S.c_ratio) then L.set_named(tr, fx, "^ratio", RATIO[idx(v[S.c_ratio], 3)], w) end
    if ch(S.c_att)   then L.set_named(tr, fx, "^attack", ATT[idx(v[S.c_att], 6)], w) end
    if ch(S.c_rel) then
      local i = idx(v[S.c_rel], 5)
      local auto = (i == 5)
      local ok = set_toggle(tr, fx, "auto.*rel", auto)
      if auto and not ok then L.warn("autorel", "ReaComp 'Auto release' parameter not found – using 300 ms for AUTO.") end
      L.set_named(tr, fx, "^release", auto and 300 or REL[i], w)
    end
    if ch(S.c_mk, S.c_mix) then
      local mix = v[S.c_mix] / 100
      L.set_named(tr, fx, "^wet", v[S.c_mk] + db(mix), w)
      L.set_named(tr, fx, "^dry", db(1 - mix), w)
    end
    if ch(S.c_sc) then
      L.set_named(tr, fx, "hi.*pass", v[S.c_sc] <= 20.5 and 0 or v[S.c_sc], w)
    end
  end

  -- Multiband
  fx = L.find_fx(tr, M.FX.xcomp)
  if fx >= 0 and ch(S.xc_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.xc_in] > 0.5) end

  -- Tape
  fx = L.find_fx(tr, M.FX.tape)
  if fx >= 0 and ch(S.tape_in) then
    local on = v[S.tape_in] > 0.5          -- off = OFFLINE (unloaded), like the strip's tape
    if on and reaper.TrackFX_GetOffline(tr, fx) then reaper.TrackFX_SetOffline(tr, fx, false) end
    reaper.TrackFX_SetEnabled(tr, fx, on)
    if not on and not reaper.TrackFX_GetOffline(tr, fx) then reaper.TrackFX_SetOffline(tr, fx, true) end
  end

  -- Limiter: off = offline (a bypassed plug-in keeps its latency, PDC ~480 samples; offline it has none).
  -- An offline plug-in has no parameters: its settings are written when it is back online and loaded.
  fx = L.find_fx(tr, M.FX.lim)
  -- IN is lit but the limiter was left offline: it comes back and gets all its values (1.101.422)
  if fx >= 0 and v[S.l_in] > 0.5 and M.lim_lost(tr, fx) then
    reaper.TrackFX_SetOffline(tr, fx, false); reaper.TrackFX_SetEnabled(tr, fx, true)
    M.lim_pending = M.lim_pending or {}; M.lim_pending[reaper.GetTrackGUID(tr)] = true
  end
  if fx >= 0 and not M.is_builtin(tr, "lim", fx) then
    if ch(S.l_in) then reaper.TrackFX_SetEnabled(tr, fx, v[S.l_in] > 0.5) end
    fx = -1                                            -- the user's own limiter: only IN
  end
  if fx >= 0 then
    local w = M.FX.lim
    M.lim_pending = M.lim_pending or {}
    local key = reaper.GetTrackGUID(tr)
    if ch(S.l_in) then
      local on = v[S.l_in] > 0.5
      local off_now = reaper.TrackFX_GetOffline and reaper.TrackFX_GetOffline(tr, fx)
      if reaper.TrackFX_SetOffline and off_now == on then reaper.TrackFX_SetOffline(tr, fx, not on) end
      reaper.TrackFX_SetEnabled(tr, fx, on)
      if on then M.lim_pending[key] = true end
    end
    local offline = reaper.TrackFX_GetOffline and reaper.TrackFX_GetOffline(tr, fx)
    if not offline and reaper.TrackFX_GetNumParams(tr, fx) > 0 then
      local all = M.lim_pending[key]
      M.lim_pending[key] = nil
      if all or ch(S.l_thr)  then L.set_named(tr, fx, "^thresh", v[S.l_thr], w) end
      if all or ch(S.l_ceil) then L.set_named(tr, fx, "ceil", v[S.l_ceil], w) end
      if all or ch(S.l_rel)  then L.set_named(tr, fx, "^release", v[S.l_rel], w) end
    elseif ch(S.l_thr) or ch(S.l_ceil) or ch(S.l_rel) then
      M.lim_pending[key] = true      -- changed while off: written when it is switched on
    end
  end
end

-- ---------------------------------------------------------------- windows
local WL = dofile(dir .. "window_lib.lua")

-- mérőablakok egymás mellett azon a monitoron, ahol a Console Mixer van (ha nincs nyitva: elsődleges monitor)
local function slots()
  local l, t, r, b = WL.viewport()
  if l > r then l, r = r, l end
  local W, gap = r - l, 8
  local tot = gap * 2
  for _, k in ipairs(M.METERS) do tot = tot + M.WIN[k][1] end
  local s = math.min(1, (W - 40) / tot)
  local ymid = (t + b) / 2
  local x = l + (W - tot * s) / 2
  local out = {}
  for _, k in ipairs(M.METERS) do
    local w, h = M.WIN[k][1] * s, M.WIN[k][2] * s
    out[k] = { x, ymid - h / 2, w, h }
    x = x + w + gap * s
  end
  for _, k in ipairs({"xcomp", "tape"}) do
    local xw, xh = M.WIN[k][1] * s, M.WIN[k][2] * s
    out[k] = { l + (W - xw) / 2, ymid - xh / 2, xw, xh }
  end
  return out
end

function M.is_open(tr, key)
  local fx = L.find_fx(tr, M.FX[key])
  return fx >= 0 and reaper.TrackFX_GetFloatingWindow(tr, fx) ~= nil
end

-- The Analyzer of a project saved before 1.101.475 still has its old name: give it the present one, or a second would be added.
function M.name_analyzer(tr)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, rn = reaper.TrackFX_GetNamedConfigParm(tr, i, "renamed_name")
    if rn == "Flow Analyzer" or rn == "The Flow Analyzer" then
      reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", M.FX.thd); L.forget(); return true
    end
  end
  return false
end

-- IYLAV – Distortion Analyzer: added on first use, at the very end of the master chain (after the limiter and the
-- meters), so it sees everything – ANALOG and TAPE included. Measures only; never changes the audio.
function M.ensure_analyzer(tr)
  M.name_analyzer(tr)
  local f = L.find_fx(tr, M.FX.thd)
  if f >= 0 then return f end
  local i = reaper.TrackFX_AddByName(tr, "JS:Flow_Analyzer.jsfx", false, -1)
  if i < 0 then
    reaper.ShowConsoleMsg("[Console] IYLAV – Distortion Analyzer cannot be loaded yet. Just installed? Restart REAPER once.\n")
    return -1
  end
  reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", M.FX.thd)
  return L.find_fx(tr, M.FX.thd)
end

function M.show(tr, key, want)
  if key == "thd" and (want == nil or want) then
    reaper.Undo_BeginBlock(); M.ensure_analyzer(tr); reaper.Undo_EndBlock("Master Channel: Distortion Analyzer", -1)
  end
  local fx = L.find_fx(tr, M.FX[key])
  if fx < 0 then return end
  local open = reaper.TrackFX_GetFloatingWindow(tr, fx) ~= nil
  -- ReaEQ / ReaComp / ReaXcomp / ReaLimit open in IYLAV's own window, as on the strips; REAPER's window is open already: the header closes that one
  if want == nil and not open and L.own_window(tr, fx) then return end
  if want == nil then want = not open end
  if want and not open then
    reaper.TrackFX_Show(tr, fx, 3)
    M.place(tr, fx, key)
  elseif not want and open then
    reaper.TrackFX_Show(tr, fx, 2)
  end
end

-- egy master modul / mérő ablakának elhelyezése (js_ReaScriptAPI esetén)
-- key nélkül: a renamed név alapján keresi meg, melyik mérőről van szó
function M.place(tr, fx, key)
  if not WL.HAS_JS then return false end
  local hwnd = reaper.TrackFX_GetFloatingWindow(tr, fx)
  if not hwnd then return false end
  if not key then
    local _, rn = reaper.TrackFX_GetNamedConfigParm(tr, fx, "renamed_name")
    for k, nm in pairs(M.FX) do if nm == rn then key = k end end
  end
  local p = key and slots()[key]
  if not p then return false end
  return WL.place_rect(hwnd, p[1], p[2], p[3], p[4])
end

function M.toggle_all(tr)
  if #M.METERS == 0 then M.show(tr, "thd") return end
  local any = false
  for _, k in ipairs(M.METERS) do if M.is_open(tr, k) then any = true end end
  for _, k in ipairs(M.METERS) do M.show(tr, k, not any) end
end

-- ---------------------------------------------------------------- tape
-- IYLAV – Two-Track Tape (Airwindows ToTape9 + the machine) a limiter elé. Ha a masteren már van szalag (a régi
-- IYLAV – Tape / ToTape9 vagy a Two-Track Tape), azt veszi át.
M.CONT = "Master Modules"
M.ORDER = { "Master EQ", "Master Bus Comp", "Master Color", "Master Colour EQ", "Master M/S",
            "Master Multiband", "Master Tape", "Master Trim", "Master Clipper", "Master Limiter" }

-- ---------------------------------------------------------------- module slots
-- Chain: EQ → BUS COMP → COLOUR (colour compressor, Colour EQ, Saturation) → M/S → MULTIBAND → TAPE → (Trim) →
-- SOFT CLIPPER → LIMITER. Every module can be switched off, and any slot can hold the user's own plug-in instead of
-- the built-in one (the slot keeps its name, e.g. "Master EQ", so the chain order and the panel find it).
M.SLOT_ORDER = { "eq", "comp", "color", "ceq", "ms", "xcomp", "tape", "trim", "clip", "lim" }   -- (no saturation slot since 2026-12-19)
M.BUILTIN = {
  -- REAPER's own plug-ins since 1.101.473
  eq    = { names = { "ReaEQ (Cockos)", "ReaEQ" }, id = "reaeq", label = "ReaEQ" },
  comp  = { names = { "ReaComp (Cockos)", "ReaComp" }, id = "reacomp", label = "ReaComp" },
  xcomp = { names = { "ReaXcomp (Cockos)", "ReaXcomp" }, id = "reaxcomp", label = "ReaXcomp" },
  lim   = { names = { "ReaLimit (Cockos)", "ReaLimit" }, id = "realimit", label = "ReaLimit" },
  -- COLOUR, M/S and CLIP have no built-in plug-in: empty places for the user's own (23:55: "Üres slotok user pluginnek")
}
function M.ident(tr, f)
  if f < 0 then return "" end
  -- the file and the original name: an OFFLINE plug-in (the limiter on a new master) may give no fx_ident, and
  -- GetFXName returns the slot's renamed name – then the panel took ReaLimit for a plug-in of the user's own
  local _, id = reaper.TrackFX_GetNamedConfigParm(tr, f, "fx_ident")
  local _, nm = reaper.TrackFX_GetNamedConfigParm(tr, f, "fx_name")
  return ((id or "") .. " " .. (nm or "")):lower()
end
function M.is_builtin(tr, key, f)
  local b = M.BUILTIN[key]
  f = f or L.find_fx(tr, M.FX[key])
  if b == nil or f < 0 then return false end
  local id = M.ident(tr, f)
  if id:find(b.id, 1, true) or id:find(b.label:lower(), 1, true) then return true end
  -- offline REAPER may give no file and only the slot's own name: remember what it was while online, else take it for ours
  -- (it is looked at again as soon as it is online)
  local g = reaper.TrackFX_GetFXGUID(tr, f) or "?"
  M.IDC = M.IDC or {}
  if not (reaper.TrackFX_GetOffline and reaper.TrackFX_GetOffline(tr, f)) then M.IDC[g] = id; return false end
  local was = M.IDC[g]
  if was then return was:find(b.id, 1, true) ~= nil end
  return id:gsub("^%s*js:", ""):gsub(M.FX[key]:lower():gsub("%p", "%%%0"), ""):gsub("[%s:]", "") == ""
end
-- the slot's name as shown on the panel: the built-in label, else the plug-in's own name
function M.slot_label(tr, key)
  local f = L.find_fx(tr, M.FX[key])
  if f < 0 then return nil end
  if M.is_builtin(tr, key, f) then return (M.BUILTIN[key].label:gsub("^IYLAV – ", ""):gsub("^Flow – ", "")) end
  local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, f, "fx_name")
  if not ok or n == "" then _, n = reaper.TrackFX_GetFXName(tr, f, "") end
  return ((n or ""):gsub("^%w+:%s*", ""):gsub("%s*%b()%s*$", ""))
end
-- COLOUR modules in the user's own order: colour
-- compressor, Colour EQ, M/S – stored on the master track; the Soft Clipper stays right before the limiter
M.COLOUR_DEFAULT = { "color", "ceq", "ms" }
function M.colour_order(tr)
  local _, s = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowColourOrder", "", false)
  local t, seen = {}, {}
  for k in (s or ""):gmatch("[%w]+") do
    for _, d in ipairs(M.COLOUR_DEFAULT) do if d == k and not seen[k] then t[#t + 1] = k; seen[k] = true end end
  end
  if #t ~= #M.COLOUR_DEFAULT then return { table.unpack(M.COLOUR_DEFAULT) } end
  return t
end
function M.slot_order(tr)
  local co, o = M.colour_order(tr), {}
  for _, k in ipairs(M.SLOT_ORDER) do
    if k == "color" then for _, c in ipairs(co) do o[#o + 1] = c end
    elseif k ~= "ceq" and k ~= "ms" then o[#o + 1] = k end
  end
  return o
end
-- put the COLOUR modules that exist into the stored order (in the container, or in the plain chain)
function M.apply_colour_order(tr)
  local cont = L.find_top(tr, M.CONT)
  local function pos(key)
    if cont >= 0 then return L.child_index(tr, cont, M.FX[key]) end
    return L.find_top(tr, M.FX[key])
  end
  local keys, t0 = {}, nil
  for _, k in ipairs(M.colour_order(tr)) do
    local j = pos(k)
    if j >= 0 then keys[#keys + 1] = k; t0 = (t0 == nil or j < t0) and j or t0 end
  end
  if not t0 then return end
  for i, k in ipairs(keys) do
    local t, j = t0 + i - 1, pos(k)
    if j >= 0 and j ~= t then
      if cont >= 0 then reaper.TrackFX_CopyToTrack(tr, L.child_addr(tr, cont, j), tr, L.child_addr(tr, cont, t), true)
      else reaper.TrackFX_CopyToTrack(tr, j, tr, t, true) end
      cont = L.find_top(tr, M.CONT)
    end
  end
end
function M.set_colour_order(tr, order)
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowColourOrder", table.concat(order, ","), true)
  M.apply_colour_order(tr)
end

-- container position for a slot: in front of the first later slot that exists (nil = at the end)
function M.slot_pos(tr, key)
  local cont = L.find_top(tr, M.CONT)
  if cont < 0 then return nil end
  local after = false
  for _, k in ipairs(M.slot_order(tr)) do
    if after then
      local j = L.child_index(tr, cont, M.FX[k])
      if j >= 0 then return j end
    end
    if k == key then after = true end
  end
  return nil
end
-- for insert_lib I.pick_browser: moves the user's plug-in (top-level index) into the slot of key
function M.slot_mover(key)
  return function(tr, idx)
    if L.find_top(tr, M.CONT) >= 0 then return L.move_into(tr, idx, M.CONT, M.slot_pos(tr, key)) end
    local lim = L.find_top(tr, M.FX.lim)
    if key ~= "lim" and lim >= 0 and idx > lim then reaper.TrackFX_CopyToTrack(tr, idx, tr, lim, true) end
  end
end
-- puts the plug-in just added at the end of the top-level chain (index i) into the slot
local function into_slot(tr, i, key, enabled)
  reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", M.FX[key])
  reaper.TrackFX_Show(tr, i, 2)
  if L.find_top(tr, M.CONT) >= 0 then
    L.move_into(tr, i, M.CONT, M.slot_pos(tr, key))
  else
    local lim = L.find_top(tr, M.FX.lim)
    if key ~= "lim" and lim >= 0 and lim < i then reaper.TrackFX_CopyToTrack(tr, i, tr, lim, true) end
  end
  L.forget()
  local f = L.find_fx(tr, M.FX[key])
  if f >= 0 and enabled ~= nil then reaper.TrackFX_SetEnabled(tr, f, enabled) end
  return f
end
-- e = an installed-list entry (insert_lib) or nil = the built-in; the slot's on / off state is kept
-- the fixed settings of a freshly loaded built-in plug-in
function M.setup_slot(tr, key)
  local f = L.find_fx(tr, M.FX[key])
  if f < 0 or not M.is_builtin(tr, key, f) then return end
  if key == "eq" then
    local ok = L.set_band_type(tr, f, 0, 0) and L.set_band_type(tr, f, 1, 1) and L.set_band_type(tr, f, 2, 2) and L.set_band_type(tr, f, 3, 4)
    if not ok then L.log("Set the 'Master EQ' bands manually: High Pass / Low Shelf / Band / High Shelf.") end
    for b = 0, 3 do L.band_on(tr, f, b, true) end
    L.band_on(tr, f, 4, false)
    L.eq_set(tr, f, 0, 2, L.q2bw(0.707)); L.eq_set(tr, f, 1, 2, L.q2bw(0.8)); L.eq_set(tr, f, 3, 2, L.q2bw(0.8))
  elseif key == "comp" then
    L.set_named(tr, f, "^pre%-comp", 0, M.FX.comp); L.set_named(tr, f, "^knee", 0, M.FX.comp)
  end
end
-- e = a plug-in of the user's own, nil = the built-in one
function M.set_slot(tr, key, e, add_fn)
  L.forget()
  local old = L.find_fx(tr, M.FX[key])
  local was_on = old >= 0 and reaper.TrackFX_GetEnabled(tr, old) or (old < 0 and false)
  local i = -1
  if e then
    i = add_fn(tr, e, nil)
  elseif M.BUILTIN[key] then
    for _, n in ipairs(M.BUILTIN[key].names) do
      i = reaper.TrackFX_AddByName(tr, n, false, -1)
      if i >= 0 then break end
    end
  end
  if i < 0 then return false end
  if old >= 0 then
    -- a container child's address depends on the top-level FX count, so the address taken before the add points at
    -- the wrong place now:
    -- look the old one up again; the new one is not renamed yet, so the slot name still finds the old one
    old = L.find_fx(tr, M.FX[key])
    if old >= 0 and old ~= i then reaper.TrackFX_Delete(tr, old) end
    i = reaper.TrackFX_GetCount(tr) - 1
  end
  into_slot(tr, i, key, was_on)
  if key == "eq" or key == "comp" or key == "lim" then
    local c = M.find_ctrl(tr)
    if not e then M.setup_slot(tr, key) end
    if c >= 0 then M.apply(tr, M.read_ctrl(tr, c), nil) end   -- the panel's values into the built-in
  end
  return true
end
-- the built-in modules of 2026-12-18 that an older master lacks, switched off; the old ReaEQ becomes the Master EQ
-- CONSOLE ON / OFF of the project (Console_Mixer ST.PWR). With the Console OFF the COLOUR part stays empty: nothing of
-- IYLAV is loaded there, the user picks his own
-- every FX that carries the slot name "Master EQ" (top level and inside containers), as current addresses
local function eq_named(tr)
  local out, n = {}, reaper.TrackFX_GetCount(tr)
  local function nm(a) local _, v = reaper.TrackFX_GetFXName(tr, a, ""); return v end
  for c = 0, n - 1 do
    if nm(c) == M.FX.eq then out[#out + 1] = c end
    local cc = L.child_count(tr, c)
    if cc then for j = 0, cc - 1 do
      local a = 0x2000000 + (j + 1) * (n + 1) + (c + 1)
      if nm(a) == M.FX.eq then out[#out + 1] = a end
    end end
  end
  return out
end
-- the same slot filled more than once (see L.forget): the extra copies go, but only exact copies – the same plug-in with the
-- same values as the first, which the panel shows; anything set differently stays. Returns how many went.
function M.dedupe(tr)
  local cont, gone = L.find_top(tr, M.CONT), 0
  if cont < 0 then return 0 end
  local function sig(a)
    if reaper.TrackFX_GetOffline(tr, a) then return nil end
    local t = { (M.ident(tr, a):match("[^%s]+")) or "?" }
    for p = 0, reaper.TrackFX_GetNumParams(tr, a) - 1 do
      local _, n = reaper.TrackFX_GetParamName(tr, a, p, "")
      if not (n or ""):find("read only", 1, true) and n ~= "selftest" then t[#t + 1] = string.format("%.4f", (reaper.TrackFX_GetParam(tr, a, p))) end
    end
    return table.concat(t, "|")
  end
  for _, k in ipairs({ "color", "ceq", "ms", "clip" }) do
    local name, first = M.FX[k], nil
    local j = 0
    while j < (L.child_count(tr, cont) or 0) do
      local a = L.child_addr(tr, cont, j)
      local _, rn = reaper.TrackFX_GetNamedConfigParm(tr, a, "renamed_name")
      if rn == name then
        local s = sig(a)
        if not first then first = s or "?"
        elseif s and s == first then reaper.TrackFX_Delete(tr, a); L.forget(); gone = gone + 1; j = j - 1 end
      end
      j = j + 1
    end
  end
  return gone
end
function M.eq_dedupe_list(tr) return eq_named(tr) end
-- the slot "Master EQ" filled more than once: ReaEQ (else the first) stays. true = something was removed
function M.eq_dedupe(tr)
  local any = false
  for _ = 1, 40 do
    local l = eq_named(tr)
    if #l <= 1 then break end
    local keep
    for _, a in ipairs(l) do if L.is_rea(tr, a, "eq") then keep = a; break end end
    keep = keep or l[1]
    if not keep then break end
    local del
    for _, a in ipairs(l) do if a ~= keep then del = a; break end end
    if not del then break end
    reaper.TrackFX_Delete(tr, del); any = true
  end
  return any
end

M.L = L


-- the user's tape plug-in (insert_lib I.pick_browser) into the Master Tape place: in the master modules before the limiter
function M.tape_mover(tr, idx)
  local cont = L.find_top(tr, M.CONT)
  if cont >= 0 then
    return L.move_into(tr, idx, M.CONT, M.slot_pos(tr, "tape"))
  end
  local lim = L.find_top(tr, M.FX.lim)
  if lim >= 0 and idx > lim then reaper.TrackFX_CopyToTrack(tr, idx, tr, lim, true) end
end

-- ---------------------------------------------------------------- COLOR: színező kompresszor (ReaComp / REAPER / IYLAV)
-- A bus comp (glue) után, a multiband / tape / limiter előtt – ott, ahol a masteren "ízt" adunk.
-- A jelhez a plugin saját Wet paraméterével keverhető (párhuzamos színezés).
-- a registry dinamika-kategóriája (ReaComp) és a master EQ-k (registry: master = true)
M.COLOR_PLUGINS = {}
do
  local R = dofile(dir .. "plugin_registry.lua")
  M.REG = R
  for _, e in ipairs(R.of("dyn")) do M.COLOR_PLUGINS[#M.COLOR_PLUGINS + 1] = e end
  for _, e in ipairs(R.of("eq")) do
    if e.master then M.COLOR_PLUGINS[#M.COLOR_PLUGINS + 1] = e end
  end
end

function M.color_fx(tr) return L.find_fx(tr, M.FX.color) end

-- a színező plugin eredeti neve (nem az átnevezett)
function M.color_name(tr)
  local f = M.color_fx(tr)
  if f < 0 then return nil end
  local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, f, "fx_name")
  if not ok or n == "" then _, n = reaper.TrackFX_GetFXName(tr, f, "") end
  return (n or ""):gsub("^%w+:%s*", ""):gsub("%s*%b()%s*$", "")
end

-- ---------------------------------------------------------------- MASTER TRIM (calibration gain)
-- a linear gain right in front of the limiter: the meters (inside the chain) see it, unlike the master fader
function M.trim_fx(tr) return L.find_fx(tr, M.FX.trim) end
function M.ensure_trim(tr)
  L.forget()
  local f = M.trim_fx(tr)
  if f >= 0 then return f end
  local c = L.find_top(tr, M.CONT)
  local i = reaper.TrackFX_AddByName(tr, "JS:Flow_MasterTrim.jsfx", false, -1)
  if i < 0 then return -1 end
  reaper.TrackFX_SetNamedConfigParm(tr, i, "renamed_name", M.FX.trim)
  reaper.TrackFX_Show(tr, i, 2)
  if c >= 0 then
    L.move_into(tr, i, M.CONT, M.slot_pos(tr, "trim"))      -- in front of the clipper / limiter
  else
    local x = L.find_top(tr, M.FX.lim)
    if x >= 0 and x < i then reaper.TrackFX_CopyToTrack(tr, i, tr, x, true) end
  end
  return M.trim_fx(tr)
end
function M.get_trim(tr)
  local f = M.trim_fx(tr)
  return f >= 0 and (reaper.TrackFX_GetParam(tr, f, 0)) or 0
end
function M.set_trim(tr, db)
  local f = M.ensure_trim(tr)
  if f >= 0 then reaper.TrackFX_SetParam(tr, f, 0, math.max(-30, math.min(12, db))) end
  return f >= 0
end

-- ---------------------------------------------------------------- RECORDING: latency-free monitoring
-- While a record-armed track is monitored (or REAPER records), master plug-ins with a noticeable latency
-- (e.g. IYLAV – Resonance Suppressor, ~43 ms) are taken offline, so what you hear while playing is not
-- delayed; when monitoring / recording ends they come back. The list is kept in the project (P_EXT on the
-- master), so a crash or a reload cannot leave them offline for good.
-- The limit is a time, not a number of samples: at 192 kHz the built-in limiter's 1.5 ms are 296 samples, so a fixed 256
-- switched it off whenever a track was armed and monitored (1.101.422)
M.REC_PDC = 256                                  -- samples at 48 kHz (~5 ms) – anything above this is bypassed
local function all_fx(tr, fn)
  local n = reaper.TrackFX_GetCount(tr)
  for i = 0, n - 1 do
    fn(i)
    local cc = L.child_count(tr, i)
    if cc then for j = 0, cc - 1 do fn(L.child_addr(tr, i, j)) end end
  end
end
local function rec_active()
  if (reaper.GetPlayState() & 4) == 4 then return true end
  -- a track armed only because it is selected (B_AUTO_RECARM) does not count: while mixing one is always selected, and the master's
  -- plug-ins must not go off for that (1.101.486)
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") > 0.5 and reaper.GetMediaTrackInfo_Value(tr, "I_RECMON") > 0.5
       and (reaper.GetMediaTrackInfo_Value(tr, "B_AUTO_RECARM") < 0.5 or not reaper.IsTrackSelected(tr)) then return true end
  end
  return false
end
M.RB = { t = 0 }
function M.rec_bypass_tick()
  local now = reaper.time_precise()
  if now - M.RB.t < 0.25 then return end
  M.RB.t = now
  if reaper.GetExtState("Console", "rec_bypass") == "0" then return end
  local mt = reaper.GetMasterTrack(0)
  local _, saved = reaper.GetSetMediaTrackInfo_String(mt, "P_EXT:FlowRecBypass", "", false)
  -- CALIBRATE measures the finished sound: everything is on while it runs
  local cal = reaper.time_precise() - (tonumber(reaper.GetExtState("Console", "cal_run")) or -10) < 1.5
  local on = not cal and rec_active()
  if on and saved ~= "" then          -- the built-in limiter taken off by an earlier version: back on
    local f = L.find_fx(mt, M.FX.lim)
    local g = f >= 0 and M.is_builtin(mt, "lim", f) and reaper.TrackFX_GetFXGUID(mt, f)
    if g and saved:find(g, 1, true) then
      local a, b = saved:find(g, 1, true); saved = saved:sub(1, a - 1) .. saved:sub(b + 2)
      reaper.TrackFX_SetOffline(mt, f, false)
      reaper.GetSetMediaTrackInfo_String(mt, "P_EXT:FlowRecBypass", saved, true)
    end
  end
  if on then
    local sr = reaper.GetSetProjectInfo(0, "PROJECT_SRATE", 0, false)
    if not sr or sr <= 0 then local _, v = reaper.GetAudioDeviceInfo("SRATE", ""); sr = tonumber(v) or 48000 end
    local names, add = {}, {}
    all_fx(mt, function(a)
      if reaper.TrackFX_GetEnabled(mt, a) and not reaper.TrackFX_GetOffline(mt, a) then
        local ok, pdc = reaper.TrackFX_GetNamedConfigParm(mt, a, "pdc")
        if ok and (tonumber(pdc) or 0) > M.REC_PDC * math.max(1, sr / 48000) then
          add[#add + 1] = reaper.TrackFX_GetFXGUID(mt, a)
          local _, nm = reaper.TrackFX_GetFXName(mt, a, "")
          names[#names + 1] = string.format("%s (%d ms)", (nm or ""):gsub("^%w+:%s*", ""):gsub("%s*%(.-%)%s*$", ""), math.floor(tonumber(pdc) / sr * 1000 + 0.5))
        end
      end
    end)
    if #add > 0 then
      for _, g in ipairs(add) do
        all_fx(mt, function(a) if reaper.TrackFX_GetFXGUID(mt, a) == g then reaper.TrackFX_SetOffline(mt, a, true) end end)
      end
      reaper.GetSetMediaTrackInfo_String(mt, "P_EXT:FlowRecBypass", saved .. table.concat(add, " ") .. " ", true)
      if M.rec_notice then
        M.rec_notice("Recording: master plug-ins with latency are off while you play\n" .. table.concat(names, ", ") .. " – back on when recording / monitoring ends.")
      end
    end
  elseif saved ~= "" then
    for g in saved:gmatch("%S+") do
      all_fx(mt, function(a) if reaper.TrackFX_GetFXGUID(mt, a) == g then reaper.TrackFX_SetOffline(mt, a, false) end end)
    end
    reaper.GetSetMediaTrackInfo_String(mt, "P_EXT:FlowRecBypass", "", true)
  end
end

-- ---------------------------------------------------------------- MASTER INSERTS
-- extra plugins on the master (Dynamic EQ, Resonance, Transient or anything else): inside the Master Modules
-- container after COLOR and before MULTIBAND / TAPE / LIMITER, so the limiter always stays last
local MOD = {}
for _, n in ipairs(M.ORDER) do MOD[n] = true end
MOD["Master Analog"] = true          -- the ANALOG key's unit: not a master insert
local function cont_of(tr) return L.find_top(tr, M.CONT) end
local function rn(tr, a) local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, a, "renamed_name"); return ok and n or "" end
local function nice(tr, a)
  local r = rn(tr, a)
  if r ~= "" then return r end
  local _, n = reaper.TrackFX_GetFXName(tr, a, "")
  return ((n or ""):gsub("^%w+:%s*", ""):gsub("%s*%(.-%)%s*$", ""))
end
-- { addr, j (position in the container), name, enabled }
function M.ins_list(tr)
  local t, c = {}, cont_of(tr)
  if c < 0 then return t end
  for j = 0, (L.child_count(tr, c) or 0) - 1 do
    local a = L.child_addr(tr, c, j)
    if not MOD[rn(tr, a)] then t[#t + 1] = { addr = a, j = j, name = nice(tr, a), enabled = reaper.TrackFX_GetEnabled(tr, a) } end
  end
  return t
end
-- the insert position: right in front of MULTIBAND (or TAPE / LIMITER / meters), else the end
local function ins_pos(tr, c)
  for _, n in ipairs({ M.FX.ms, M.FX.xcomp, M.FX.tape, M.FX.trim, M.FX.clip, M.FX.lim }) do
    local j = L.child_index(tr, c, n)
    if j >= 0 then return j end
  end
  return L.child_count(tr, c) or 0
end
-- e = installed-list entry { name, ident, short }; at = container position (nil = the insert slot)
function M.ins_add(tr, e, at)
  local c = cont_of(tr)
  if c < 0 then reaper.MB("The Master Channel modules were not found. Run the installer again.", "Console", 0) return false end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local i = reaper.TrackFX_AddByName(tr, e.name, false, -1)
  if i < 0 and e.ident and e.ident ~= "" then i = reaper.TrackFX_AddByName(tr, e.ident, false, -1) end
  if i >= 0 then
    reaper.TrackFX_Show(tr, i, 2)
    c = cont_of(tr)
    L.move_into(tr, i, M.CONT, at or ins_pos(tr, c))
  end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: master insert – " .. (e.short or e.name), -1)
  if i < 0 then reaper.MB("Could not load:\n" .. e.name, "Console", 0) end
  return i >= 0
end
-- for I.pick_browser: a plug-in added at the end of the chain becomes the last insert
function M.ins_take(tr, idx)
  local c = cont_of(tr)
  if c >= 0 then L.move_into(tr, idx, M.CONT, ins_pos(tr, c)) end
end
function M.ins_remove(tr, ins)
  reaper.Undo_BeginBlock()
  reaper.TrackFX_Delete(tr, ins.addr)
  reaper.Undo_EndBlock("Console: master insert removed", -1)
end
-- one step up / down among the inserts (moving towards the front is unambiguous, so "down" moves the next one up)
function M.ins_move(tr, list, k, dir)
  local a, b = list[k], list[k + dir]
  if not a or not b then return end
  local c = cont_of(tr)
  reaper.Undo_BeginBlock()
  if dir < 0 then reaper.TrackFX_CopyToTrack(tr, a.addr, tr, L.child_addr(tr, c, b.j), true)
  else reaper.TrackFX_CopyToTrack(tr, b.addr, tr, L.child_addr(tr, c, a.j), true) end
  reaper.Undo_EndBlock("Console: master insert order", -1)
end
function M.ins_replace(tr, ins, e)
  local j = ins.j
  reaper.Undo_BeginBlock()
  reaper.TrackFX_Delete(tr, ins.addr)
  M.ins_add(tr, e, j)
  reaper.Undo_EndBlock("Console: master insert replaced – " .. (e.short or e.name), -1)
end

-- modulnévre kattintás a panelen (110 mérők, 111 EQ, 112 bus comp, 113 multiband, 114 tape, 115 limiter)
function M.open_module(tr, code)
  if code == 110 then M.toggle_all(tr) return end
  if code == 114 and L.find_fx(tr, M.FX.tape) < 0 then
    if M.pick_tape then M.pick_tape(tr) end   -- empty: the plug-in menu, your own tape / character plug-in
    return
  end
  local key = ({ [111] = "eq", [112] = "comp", [113] = "xcomp", [114] = "tape", [115] = "lim" })[code]
  if key then M.show(tr, key) end
end

-- korábbi, konténer nélküli master lánc átrendezése
function M.containerize(tr)
  local c = M.find_ctrl(tr)
  if c < 0 then return false end
  return L.containerize(tr, c, M.CONT, M.ORDER)
end

-- ---------------------------------------------------------------- build
-- c = a meglévő panel indexe, vagy nil (akkor a panelt is felteszi a lánc elejére)
function M.build(tr, c)
  if not c then
    for _, n in ipairs({ "JS:Master_Channel.jsfx", "JS:Master_Channel", "JS:Master Channel" }) do
      c = reaper.TrackFX_AddByName(tr, n, false, -1000)
      if c >= 0 then break end
    end
    if c < 0 then L.log("'Master_Channel.jsfx' was not found in the Effects folder.") return false end
  end

  -- REAPER 7: minden modul a "Master Modules" konténerbe kerül a panel után.
  -- REAPER 6: EQ, comp, multiband a panel után; limiter és mérők a lánc végére.
  local cont = L.make_container(tr, c + 1, M.CONT) and M.CONT or nil
  local function add(names, rename, pos) return L.place(tr, names, rename, pos, cont, nil) end
  local e   = add(M.BUILTIN.eq.names, M.FX.eq, c + 1)
  local cp  = add(M.BUILTIN.comp.names,                  M.FX.comp,  c + 2)
  local x   = add(M.BUILTIN.xcomp.names, M.FX.xcomp, c + 3)
  local lim = add(M.BUILTIN.lim.names,   M.FX.lim,   nil)

  local missing = {}
  local function chk(i, n) if i < 0 then missing[#missing + 1] = n end end
  chk(e, "ReaEQ"); chk(cp, "ReaComp"); chk(x, "ReaXcomp"); chk(lim, "ReaLimit")
  if cont then M.containerize(tr) end

  M.setup_slot(tr, "eq"); M.setup_slot(tr, "comp")

  if #missing > 0 then
    L.log("Master Channel: not found, add and rename manually: " .. table.concat(missing, ", "))
  end
  M.apply_colour_order(tr)
  M.apply(tr, M.read_ctrl(tr, M.find_ctrl(tr)), nil)
  return true
end

-- ---------------------------------------------------------------- sync tick
local cache, trig = nil, {}
local cache_key                     -- the project and panel the cache belongs to: another project tab starts afresh (1.101.471)

local function gr(tr, key)
  local fx = L.find_fx(tr, M.FX[key])
  if fx < 0 or not reaper.TrackFX_GetEnabled(tr, fx) then return 0 end
  local gp = L.param(tr, fx, "^gain reduction")    -- IYLAV – Compressor / Multiband / Limiter: a read-only parameter
  if gp then return math.abs((reaper.TrackFX_GetParam(tr, fx, gp))) end
  local ok, s = reaper.TrackFX_GetNamedConfigParm(tr, fx, "GainReduction_dB")
  return ok and math.abs(tonumber(s) or 0) or 0
end

-- the plug-ins' own windows → the panel (1.101.471); the IN keys stay the panel's
function M.sync_back(tr, c, v)
  local map = {}
  local e = L.find_fx(tr, M.FX.eq)
  if e >= 0 and L.is_rea(tr, e, "eq") and not reaper.TrackFX_GetOffline(tr, e) then
    L.rea_back(tr, S, { { S.hpf, off = 10 }, { S.lf_f, S.lf_g }, { S.mid_f, S.mid_g, S.mid_q }, { S.hf_f, S.hf_g } }, e, map)
  end
  L.comp_back(tr, L.find_fx(tr, M.FX.comp), S, { ratio = RATIO, att = ATT, rel = REL }, map)
  local f = L.find_fx(tr, M.FX.lim)
  local pend = M.lim_pending and M.lim_pending[reaper.GetTrackGUID(tr)]
  if f >= 0 and not pend and v[S.l_in] > 0.5 and M.is_builtin(tr, "lim", f) and not reaper.TrackFX_GetOffline(tr, f) then
    for _, m in ipairs({ { S.l_thr, "^thresh" }, { S.l_ceil, "ceil" }, { S.l_rel, "^release" } }) do
      local p = L.param(tr, f, m[2])
      if p then local x = L.shown(tr, f, p); map[#map + 1] = { m[1], x, m[2] == "^release" and math.max(1.2, (x or 0) * 0.012) or 0.06 } end
    end
  end
  return L.sync_map(tr, c, v, map)
end

-- a control is being turned in a plug-in window: the panel follows in every cycle (1.101.472)
function M.live(tr)
  local c = M.find_ctrl(tr)
  if c >= 0 and cache and not next(M.lim_pending or {}) then M.sync_back(tr, c, cache) end
end

-- params = true: paraméterek szinkronja is (ritkábban hívva); GR és gombok mindig
function M.tick(params)
  local tr = reaper.GetMasterTrack(0)
  local c = M.find_ctrl(tr)
  if c < 0 then cache = nil return end

  if params then
    local v = M.read_ctrl(tr, c)
    if v[M.EDIT] >= 0.5 then
      reaper.TrackFX_SetParam(tr, c, M.EDIT - 1, 0)
      if cache and v[M.EDIT] ~= cache[M.EDIT] then
        local code = math.floor(v[M.EDIT] + 0.5)
        if code >= 100 then M.open_module(tr, code)
        else L.edit_param(tr, c, code, "Master Channel", M.SPECIAL) end
      end
      v[M.EDIT] = 0
    end
    local ck = tostring((reaper.EnumProjects(-1))) .. (reaper.TrackFX_GetFXGUID(tr, c) or "")
    if ck ~= cache_key then cache, cache_key = nil, ck end
    if not cache then
      -- opened: what was set in the plug-ins' own windows stays, the panel takes it over; the panel writes the rest
      local owned, ch = M.sync_back(tr, c, v), { open = true }
      for i = 1, M.NUM do if not owned[i] then ch[i] = true end end
      M.apply(tr, v, ch)
    else
      local changed, any = {}, false
      for i = 1, M.NUM do
        if math.abs(v[i] - cache[i]) > 1e-6 then changed[i] = true; any = true end
      end
      if any then M.apply(tr, v, changed)
      elseif M.lim_pending and next(M.lim_pending) then M.apply(tr, v, {})       -- limiter settings waiting to be written
      elseif v[S.l_in] > 0.5 and reaper.time_precise() - (M.lost_t or 0) > 1 then
        M.lost_t = reaper.time_precise()
        if M.lim_lost(tr, L.find_fx(tr, M.FX.lim)) then M.apply(tr, v, {}) end
      end
    end
    if cache and not next(M.lim_pending or {}) and L.back_due(tr, "master") then
      local same = true
      for i = 1, M.NUM do if math.abs(v[i] - cache[i]) > 1e-6 then same = false end end
      if same then M.sync_back(tr, c, v) end        -- what the panel changed itself in this poll wins
    end
    cache = v
  end

  -- gombok (JSFX -> gmem 10..14 számlálók)
  for k = 10, 15 do
    local val = reaper.gmem_read(k)
    if trig[k] ~= nil and val ~= trig[k] then
      if k >= 10 and k <= 13 then M.show(tr, "thd")       -- the panel's old meter keys: all open IYLAV – Analyzer
      elseif k == 14 then M.show(tr, "xcomp")
      elseif k == 15 then M.show(tr, "tape") end
    end
    trig[k] = val
  end

  -- GR mérés és ablakállapot vissza a panelre
  reaper.gmem_write(0, gr(tr, "comp"))
  reaper.gmem_write(1, gr(tr, "xcomp"))
  reaper.gmem_write(2, gr(tr, "lim"))
  reaper.gmem_write(23, M.is_open(tr, "xcomp") and 1 or 0)
  reaper.gmem_write(24, M.is_open(tr, "tape")  and 1 or 0)
end

return M
