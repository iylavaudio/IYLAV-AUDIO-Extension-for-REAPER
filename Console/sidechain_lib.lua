-- sidechain_lib.lua  –  egykattintásos sidechain a Console-ban.
-- A kompresszor SC gombja: menüből kiválasztod, melyik sáv vezérelje (pl. a lábdob a basszust).
-- A háttérben: send a forrás sávról a cél sáv 3/4 csatornájára (pre-fader), a cél sáv 4 csatornás,
-- a "Strip Modules" konténer is 4 csatornát kap, a ReaComp detektora pedig az Aux bemenetre áll.
local SC = {}
SC.L = nil   -- channel_strip_lib (a betöltő állítja be)

local COMP = { strip = "Strip Comp", bus = "Group Comp" }
local CONT = { strip = "Strip Modules" }

local function key(which) return "P_EXT:ConsoleSC_" .. which end

function SC.comp(tr, which) return SC.L.find_fx(tr, COMP[which]) end

-- a forrás sáv (vagy nil)
function SC.source(tr, which)
  local _, g = reaper.GetSetMediaTrackInfo_String(tr, key(which), "", false)
  if g == "" then return nil end
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    if reaper.GetTrackGUID(t) == g then return t end
  end
  return nil
end

-- the detector input of ReaComp is its parameter "SignIn", 0 … 1084: 0 = main inputs, 2 = auxiliary inputs (channels 3/4). Until 1.101.475 it was
-- looked for as "detector", which no ReaComp has: the SC key lit up, the send was made, but the compressor went on listening to itself.
SC.MAIN, SC.AUX, SC.TOP = 0, 2, 1084
local function detector_param(tr, fx)
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, n = reaper.TrackFX_GetParamName(tr, fx, p, "")
    if n and n:lower():find("^signin") then return p end
  end
end
local function set_detector(tr, fx, aux)
  local p = detector_param(tr, fx)
  if not p then return false end
  reaper.TrackFX_SetParamNormalized(tr, fx, p, (aux and SC.AUX or SC.MAIN) / SC.TOP)
  return true
end
-- a project whose SC key is lit but whose compressor still listens to itself (the fault above): put right. true = changed
function SC.repair(tr, which)
  if not SC.source(tr, which) then return false end
  local fx = SC.comp(tr, which); if fx < 0 then return false end
  local p = detector_param(tr, fx); if not p then return false end
  local _, s = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
  if tonumber(s) ~= SC.MAIN then return false end
  return set_detector(tr, fx, true)
end

local function find_send(src, dst)
  for i = 0, reaper.GetTrackNumSends(src, 0) - 1 do
    local d = reaper.GetTrackSendInfo_Value(src, 0, i, "P_DESTTRACK")
    if d == dst and math.floor(reaper.GetTrackSendInfo_Value(src, 0, i, "I_DSTCHAN") + 0.5) == 2 then return i end
  end
  return -1
end

function SC.clear(tr, which)
  local src = SC.source(tr, which)
  reaper.Undo_BeginBlock()
  if src then
    local si = find_send(src, tr)
    -- csak akkor vesszük le a sendet, ha más modul nem használja ugyanezt a forrást
    local other = (which == "strip") and "bus" or "strip"
    if si >= 0 and SC.source(tr, other) ~= src then reaper.RemoveTrackSend(src, 0, si) end
  end
  local fx = SC.comp(tr, which)
  if fx >= 0 then set_detector(tr, fx, false) end
  reaper.GetSetMediaTrackInfo_String(tr, key(which), "", true)
  reaper.Undo_EndBlock("Console: sidechain off", -1)
end

function SC.set(tr, which, src)
  local fx = SC.comp(tr, which)
  if fx < 0 then
    reaper.MB("This channel has no compressor module yet.", "Sidechain", 0)
    return
  end
  reaper.Undo_BeginBlock()
  if SC.source(tr, which) then SC.clear(tr, which) end
  -- cél sáv: legalább 4 csatorna; a strip konténere is 4 csatornás
  if reaper.GetMediaTrackInfo_Value(tr, "I_NCHAN") < 4 then reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", 4) end
  if CONT[which] then
    local c = SC.L.find_top(tr, CONT[which])
    if c >= 0 then
      reaper.TrackFX_SetNamedConfigParm(tr, c, "container_nch", "4")
      reaper.TrackFX_SetNamedConfigParm(tr, c, "container_nch_in", "4")
    end
  end
  -- send: forrás 1/2 -> cél 3/4, pre-fader (post-FX), 0 dB
  if find_send(src, tr) < 0 then
    local si = reaper.CreateTrackSend(src, tr)
    if si >= 0 then
      reaper.SetTrackSendInfo_Value(src, 0, si, "I_SRCCHAN", 0)
      reaper.SetTrackSendInfo_Value(src, 0, si, "I_DSTCHAN", 2)
      reaper.SetTrackSendInfo_Value(src, 0, si, "I_SENDMODE", 3)
      reaper.SetTrackSendInfo_Value(src, 0, si, "D_VOL", 1)
    end
  end
  fx = SC.comp(tr, which)
  set_detector(tr, fx, true)
  reaper.GetSetMediaTrackInfo_String(tr, key(which), reaper.GetTrackGUID(src), true)
  local _, sn = reaper.GetTrackName(src)
  reaper.Undo_EndBlock("Console: sidechain from " .. sn, -1)
end

-- menü (gfx ablakból): Off + a projekt sávjai
function SC.menu(tr, which)
  local cur = SC.source(tr, which)
  local fields, map = { (cur and "" or "!") .. "Off (no sidechain)" }, { false }
  local first = true
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    if t ~= tr then
      local _, n = reaper.GetTrackName(t)
      n = (n or ""):gsub("[|!#<>&]", "")
      fields[#fields + 1] = (first and "|" or "") .. (t == cur and "!" or "") .. (i + 1) .. ": " .. n
      map[#map + 1] = t
      first = false
    end
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(fields, "|"))
  if r <= 0 then return end
  local choice = map[r]
  if choice == false then SC.clear(tr, which)
  elseif choice then SC.set(tr, which, choice) end
end

-- súgó-szöveg
function SC.tip(tr, which)
  local src = SC.source(tr, which)
  if src then
    local _, n = reaper.GetTrackName(src)
    return { "SIDECHAIN: " .. n:upper(),
             "The compressor listens to '" .. n .. "' (pre-fader send to channels 3/4).",
             "Lower THRESH until the ducking is right; fast RELEASE for pumping,",
             "slower for smooth ducking. Make sure the compressor IN is on.",
             "Click to choose another source or switch it off." }
  end
  return { "SIDECHAIN", "Click to let another track control this compressor",
           "(e.g. kick ducks the bass, vocal ducks the guitars or a synth pad)." }
end

return SC
