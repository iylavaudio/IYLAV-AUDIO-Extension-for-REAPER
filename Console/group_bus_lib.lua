-- group_bus_lib.lua  –  az AUX buszok "Bus Channel" panelje: bus comp + EQ + de-esser
-- (GROUP 1–4, REVERB, DELAY; az effekt-buszokon a modulok a zengető / késleltető előtt vannak).
-- A Console_Engine.lua és a Console_Mixer.lua tölti be; közvetlenül ne futtasd.

local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local L = dofile(dir .. "channel_strip_lib.lua")

local G = {}
G.CTRL_NAME = "Bus Channel"
G.CTRL_FILE = "Group_Bus.jsfx"
G.COMP = "Group Comp"
G.EQ = "Group EQ"
G.DS = "Group De-esser"
G.NUM = 23
G.EDIT = 9
G.BUSK = 10
local S = { c_in = 1, c_thr = 2, c_ratio = 3, c_att = 4, c_rel = 5, c_mk = 6, c_sc = 7, c_mix = 8,
            eq_in = 12, hpf = 13, lf_g = 14, lf_f = 15, mid_g = 16, mid_f = 17, mid_q = 18, hf_g = 19, hf_f = 20,
            ds_in = 21, ds_freq = 22, ds_thr = 23 }
G.S = S

local RATIO = { 2, 4, 10 }
local ATT   = { 0.1, 0.3, 1, 3, 10, 30 }
local REL   = { 100, 300, 600, 1200 }
local function idx(v, n) return math.max(1, math.min(n, math.floor(v + 0.5) + 1)) end
local function db(lin) return lin <= 0 and -math.huge or 20 * math.log(lin, 10) end

function G.find_ctrl(tr) return L.find_js(tr, G.CTRL_NAME, G.CTRL_FILE) end

function G.read_ctrl(tr, fx)
  local v = {}
  for i = 1, G.NUM do v[i] = (reaper.TrackFX_GetParam(tr, fx, i - 1)) end
  return v
end

-- panel felrakása a busz FX-láncának elejére
-- at_end: a lánc végére (folder busz: a Channel Strip után); egyébként a lánc elejére
function G.add_ctrl(tr, k, at_end)
  for _, n in ipairs({ "JS:Group_Bus.jsfx", "JS:Group_Bus", "JS:Group Bus" }) do
    local i = reaper.TrackFX_AddByName(tr, n, false, at_end and -1 or -1000)
    if i >= 0 then
      reaper.TrackFX_SetParam(tr, i, G.BUSK - 1, k)
      if k >= 5 and k < 10 then reaper.TrackFX_SetParam(tr, i, S.c_in - 1, 0) end   -- REVERB / DELAY: comp alapból ki
      if k >= 10 then                                                              -- FOLDER: EQ a stripen van
        reaper.TrackFX_SetParam(tr, i, S.eq_in - 1, 0)
      end
      return i
    end
  end
  L.log("'Group_Bus.jsfx' (Bus Channel) was not found in the Effects folder – run Console_Install.")
  return -1
end

-- ReaEQ a panel után (a Group Comp elé): HPF / LF polc / MID harang / HF polc
local function setup_eq(tr, e)
  local ok = L.set_band_type(tr, e, 0, 0) and L.set_band_type(tr, e, 1, 1) and L.set_band_type(tr, e, 2, 2) and L.set_band_type(tr, e, 3, 4)
  for b = 0, 3 do L.band_on(tr, e, b, true) end
  L.band_on(tr, e, 4, false)
  L.eq_set(tr, e, 0, 2, L.q2bw(0.707))
  L.eq_set(tr, e, 1, 2, L.q2bw(0.8))
  L.eq_set(tr, e, 3, 2, L.q2bw(0.8))
  return ok
end
function G.add_eq(tr, c)
  local e = L.place(tr, L.OWN.eq.names, G.EQ, c + 1, nil, nil)
  if e < 0 then return -1 end
  setup_eq(tr, e)
  return e
end
local function setup_comp(tr, i)
  L.set_named(tr, i, "^pre%-comp", 0, G.COMP)
  L.set_named(tr, i, "^knee", 0, G.COMP)
end

function G.setup(tr, i, key) if key == "eq" then return setup_eq(tr, i) end return setup_comp(tr, i) end      -- (convert_lib.lua)

-- ReaEQ + ReaComp a panel után
function G.build(tr, c)
  G.add_eq(tr, c)
  local i = L.place(tr, L.OWN.comp.names, G.COMP, c + 2, nil, nil)
  if i < 0 then return false end
  setup_comp(tr, i)
  G.apply(tr, G.read_ctrl(tr, c), nil)
  return true
end

-- the plug-ins' own windows → the panel (1.101.471); the IN keys stay the panel's
function G.sync_back(tr, c, v)
  local map = {}
  local e = L.find_fx(tr, G.EQ)
  if e >= 0 and L.is_rea(tr, e, "eq") then
    L.rea_back(tr, S, { { S.hpf, off = 10 }, { S.lf_f, S.lf_g }, { S.mid_f, S.mid_g, S.mid_q }, { S.hf_f, S.hf_g } }, e, map)
  end
  L.comp_back(tr, L.find_fx(tr, G.COMP), S, { ratio = RATIO, att = ATT, rel = REL }, map)
  local d = L.find_fx(tr, G.DS)
  if d >= 0 and L.is_rea(tr, d, "ds") then
    local x = L.ds_get(tr, d, "freq")
    map[#map + 1] = { S.ds_freq, x, math.max(0.6, (x or 0) * 0.012) }; map[#map + 1] = { S.ds_thr, L.ds_get(tr, d, "thr"), 0.06 }
  end
  return L.sync_map(tr, c, v, map)
end

function G.apply(tr, v, changed)
  local function ch(...)
    if not changed then return true end
    for _, i in ipairs({...}) do if changed[i] then return true end end
    return false
  end
  local e = L.find_fx(tr, G.EQ)
  if e >= 0 then
    if ch(S.eq_in) then reaper.TrackFX_SetEnabled(tr, e, v[S.eq_in] > 0.5) end
    if ch(S.hpf) then
      local on = v[S.hpf] > 10.5
      L.band_on(tr, e, 0, on)
      if on then L.eq_set(tr, e, 0, 0, v[S.hpf]) end
    end
    if ch(S.lf_f)  then L.eq_set(tr, e, 1, 0, v[S.lf_f])  end
    if ch(S.lf_g)  then L.eq_set(tr, e, 1, 1, v[S.lf_g])  end
    if ch(S.mid_f) then L.eq_set(tr, e, 2, 0, v[S.mid_f]) end
    if ch(S.mid_g) then L.eq_set(tr, e, 2, 1, v[S.mid_g]) end
    if ch(S.mid_q) then L.eq_set(tr, e, 2, 2, L.q2bw(v[S.mid_q])) end
    if ch(S.hf_f)  then L.eq_set(tr, e, 3, 0, v[S.hf_f])  end
    if ch(S.hf_g)  then L.eq_set(tr, e, 3, 1, v[S.hf_g])  end
  end

  -- de-esser (csak bekapcsoláskor kerül fel, az EQ után, a kompresszor elé)
  if ch(S.ds_in, S.ds_freq, S.ds_thr) then
    local on = v[S.ds_in] > 0.5
    local d = L.find_fx(tr, G.DS)
    local fresh = false
    if d < 0 and on and ch(S.ds_in) then d = G.add_deesser(tr); fresh = true end
    if d >= 0 then
      if ch(S.ds_in) then reaper.TrackFX_SetEnabled(tr, d, on) end
      if fresh or ch(S.ds_freq) then L.ds_set(tr, d, "freq", v[S.ds_freq], G.DS) end
      if fresh or ch(S.ds_thr) then L.ds_set(tr, d, "thr", v[S.ds_thr], G.DS) end
    end
  end

  local fx = L.find_fx(tr, G.COMP)
  if fx < 0 then return end
  local w = G.COMP
  if ch(S.c_in)    then reaper.TrackFX_SetEnabled(tr, fx, v[S.c_in] > 0.5) end
  if ch(S.c_thr)   then L.set_named(tr, fx, "^thresh", v[S.c_thr], w) end
  if ch(S.c_ratio) then L.set_named(tr, fx, "^ratio", RATIO[idx(v[S.c_ratio], 3)], w) end
  if ch(S.c_att)   then L.set_named(tr, fx, "^attack", ATT[idx(v[S.c_att], 6)], w) end
  if ch(S.c_rel) then
    local i = idx(v[S.c_rel], 5)
    local auto = (i == 5)
    local p = L.param(tr, fx, "auto.*rel")
    if p then reaper.TrackFX_SetParamNormalized(tr, fx, p, auto and 1 or 0) end
    L.set_named(tr, fx, "^release", auto and 300 or REL[i], w)
  end
  if ch(S.c_mk, S.c_mix) then
    local mix = v[S.c_mix] / 100
    L.set_named(tr, fx, "^wet", v[S.c_mk] + db(mix), w)
    L.set_named(tr, fx, "^dry", db(1 - mix), w)
  end
  if ch(S.c_sc) then L.set_named(tr, fx, "hi.*pass", v[S.c_sc] <= 20.5 and 0 or v[S.c_sc], w) end
end

function G.add_deesser(tr)
  local eq = L.find_top(tr, G.EQ)
  local c = G.find_ctrl(tr)
  local pos = eq >= 0 and eq + 1 or (c >= 0 and c + 1 or 0)
  local i = L.place(tr, L.OWN.ds.names, G.DS, pos, nil, nil)
  if i >= 0 then reaper.TrackFX_Show(tr, i, 2); L.setup_rea(tr, i, "ds") end
  return i
end

function G.open_deesser(tr)
  local d = L.find_fx(tr, G.DS)
  if d < 0 then
    local c = G.find_ctrl(tr)
    d = G.add_deesser(tr)
    if d >= 0 and c >= 0 then
      local function gp(i) return (reaper.TrackFX_GetParam(tr, c, i - 1)) end
      reaper.TrackFX_SetEnabled(tr, d, gp(S.ds_in) > 0.5)
      L.set_named(tr, d, G.own(tr, d) and "^frequency" or "hi.*pass", gp(S.ds_freq), G.DS)
      L.set_named(tr, d, "^thresh", gp(S.ds_thr), G.DS)
    end
  end
  L.toggle_window(tr, d)
end

function G.gr(tr)
  local fx = L.find_fx(tr, G.COMP)
  if fx < 0 or not reaper.TrackFX_GetEnabled(tr, fx) then return 0 end
  local gp = L.param(tr, fx, "^gain reduction")   -- a plug-in that reports it in a read-only parameter
  if gp then return math.abs((reaper.TrackFX_GetParam(tr, fx, gp))) end
  local ok, s = reaper.TrackFX_GetNamedConfigParm(tr, fx, "GainReduction_dB")
  return ok and math.abs(tonumber(s) or 0) or 0
end

function G.open_comp(tr) L.toggle_window(tr, L.find_fx(tr, G.COMP)) end
function G.open_eq(tr) L.toggle_window(tr, L.find_fx(tr, G.EQ)) end

-- lépcsős tekerők beírása
local function nearest(list, v)
  local bi, bd = 1, math.huge
  for i, x in ipairs(list) do local d = math.abs(math.log(x) - math.log(math.max(v, 1e-6))) if d < bd then bi, bd = i, d end end
  return bi - 1
end
G.SPECIAL = {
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
      return nearest({ 0.1, 0.3, 0.6, 1.2 }, l:find("ms") and num / 1000 or num)
    end
    if sidx == S.c_ratio and num then return nearest(RATIO, num) end
    if sidx == S.c_att and num then return nearest(ATT, num) end
  end,
}

return G
