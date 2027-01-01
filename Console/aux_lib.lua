-- aux_lib.lua  –  a Channel Strip 6 AUX sendje: fogadó buszsávok és sendek kezelése.
-- A Console_Engine.lua tölti be; közvetlenül ne futtasd.
--   Send 1–4: GROUP 1–4 buszok, Send 5: REVERB BUS (ReaVerbate), Send 6: DELAY BUS (ReaDelay).
-- A buszok nevét a panel névtáblái mutatják; a névtáblára kattintva átnevezhető (= a buszsáv neve).

local A = {}
A.N = 6
A.FIRST = 30                 -- az 1. send a JSFX 30. slidere
A.OFF = -59.9                -- -60 dB = kikapcsolva
A.DEF = { "GROUP 1", "GROUP 2", "GROUP 3", "GROUP 4", "REVERB BUS", "DELAY BUS" }
A.COLOR = { {84, 106, 128}, {84, 106, 128}, {84, 106, 128}, {84, 106, 128}, {98, 124, 88}, {172, 120, 68} }   -- the painted colours of the hardware look
A.GMEM_BASE = 200            -- címkék: gmem[200 + k*32 ...], UTF-8 bájtok, 0-val lezárva

local function db2lin(d) if d <= A.OFF then return 0 end return 10 ^ (d / 20) end

local function track_by_guid(g)
  if not g or g == "" then return nil end
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if reaper.GetTrackGUID(tr) == g then return tr end
  end
  return nil
end

local function track_name(tr) local _, n = reaper.GetTrackName(tr) return n or "" end

-- a k. busz sávja (create = true: ha nincs, létrehozza)
local bus_cache = {}
local bus_none = {}          -- "there is no such bus": kept until the project changes, at most 0.5 s (the mixer asks six times per channel and frame)
function A.bus(k, create)
  local _, g = reaper.GetProjExtState(0, "Console", "bus" .. k)
  local c = bus_cache[k]
  if c and g ~= "" and reaper.ValidatePtr2(0, c, "MediaTrack*") and reaper.GetTrackGUID(c) == g then return c end
  local pj, cnt, now = reaper.EnumProjects(-1), reaper.GetProjectStateChangeCount(0), reaper.time_precise()
  local no = bus_none[k]
  if not create and no and no.pj == pj and no.cnt == cnt and no.g == g and now - no.t < 0.5 then return nil end
  local tr = track_by_guid(g)
  if tr then bus_cache[k] = tr return tr end
  for i = 0, reaper.CountTracks(0) - 1 do            -- már létező, azonos nevű sáv átvétele
    local t = reaper.GetTrack(0, i)
    if track_name(t) == A.DEF[k] then
      reaper.SetProjExtState(0, "Console", "bus" .. k, reaper.GetTrackGUID(t))
      return t
    end
  end
  if not create then bus_none[k] = { pj = pj, cnt = cnt, g = g, t = now } return nil end

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local idx = reaper.CountTracks(0)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false); reaper.InsertTrackAtIndex(idx, true)
  tr = reaper.GetTrack(0, idx)
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", A.DEF[k], true)
  local c = A.COLOR[k]
  reaper.SetTrackColor(tr, reaper.ColorToNative(c[1], c[2], c[3]) | 0x1000000)
  -- effekt buszok: 100% wet zengető / késleltető
  local fxname = (k == 5 and { "ReaVerbate (Cockos)", "ReaVerbate" })
    or (k == 6 and { "ReaDelay (Cockos)", "ReaDelay" }) or nil
  if fxname then
    for _, n in ipairs(fxname) do
      local fx = reaper.TrackFX_AddByName(tr, n, false, -1)
      if fx >= 0 then
        for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
          local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
          if pn and pn:lower():find("^dry") then reaper.TrackFX_SetParamNormalized(tr, fx, p, 0) end
        end
        break
      end
    end
  end
  reaper.SetProjExtState(0, "Console", "bus" .. k, reaper.GetTrackGUID(tr))
  bus_cache[k] = tr
  reaper.PreventUIRefresh(-1)
  reaper.TrackList_AdjustWindows(false)
  reaper.Undo_EndBlock("Channel Strip: " .. A.DEF[k] .. ": create", -1)
  return tr
end

local function find_send(src, dst)
  local dg = reaper.GetTrackGUID(dst)
  for i = 0, reaper.GetTrackNumSends(src, 0) - 1 do
    local d = reaper.GetTrackSendInfo_Value(src, 0, i, "P_DESTTRACK")
    if d and reaper.ValidatePtr(d, "MediaTrack*") and reaper.GetTrackGUID(d) == dg then return i end
  end
  return -1
end

-- send létrehozása (busszal együtt, ha kell) és a szint beállítása
function A.ensure_send(src, k, db)
  local dst = A.bus(k, true)
  if not dst or dst == src then return end
  local i = find_send(src, dst)
  if i < 0 then
    i = reaper.CreateTrackSend(src, dst)
    if i < 0 then return end
    reaper.SetTrackSendInfo_Value(src, 0, i, "I_SENDMODE", 0)   -- post-fader
  end
  reaper.SetTrackSendInfo_Value(src, 0, i, "D_VOL", db2lin(db))
end

-- szintváltozás: OFF fölött létrehoz, OFF-ra lehúzva a meglévő sendet némítja (-inf)
function A.update_send(src, k, db)
  if db > A.OFF then A.ensure_send(src, k, db) return end
  local dst = A.bus(k, false)
  if not dst then return end
  local i = find_send(src, dst)
  if i >= 0 then reaper.SetTrackSendInfo_Value(src, 0, i, "D_VOL", 0) end
end

-- a level set in REAPER's own windows (routing window, mixer) goes into the panel's knob: what the send really has is shown, and it is
-- no longer written over when the project is opened again. Only sends that exist; the knob ends at -60 (off) and +6 dB, the send itself is not touched.
-- gone (while the project is open): a send that was deleted turns its knob off; else it would be made again at the next opening.
function A.pull(tr, c, v, gone)
  local n = reaper.GetTrackNumSends(tr, 0)
  if n < 1 and not gone then return end
  for k = 1, A.N do
    local dst = A.bus(k, false)
    local i = dst and dst ~= tr and find_send(tr, dst) or -1
    if i >= 0 then
      local vol, s = reaper.GetTrackSendInfo_Value(tr, 0, i, "D_VOL"), A.FIRST + k - 1
      local db = vol <= 0.001 and -60 or math.min(6, math.floor(200 * math.log(vol, 10) + 0.5) / 10)
      if math.abs(db - v[s]) > 0.06 then reaper.TrackFX_SetParam(tr, c, s - 1, db); v[s] = db end
    elseif gone and dst and v[A.FIRST + k - 1] > A.OFF then
      local s = A.FIRST + k - 1
      reaper.TrackFX_SetParam(tr, c, s - 1, -60); v[s] = -60
    end
  end
end

-- a panel értékei alapján (changed = nil: mind)
function A.sync(tr, v, changed)
  for k = 1, A.N do
    local s = A.FIRST + k - 1
    if changed then
      if changed[s] then A.update_send(tr, k, v[s]) end
    elseif v[s] > A.OFF then                    -- opened: only a missing send is made, an existing one is left as it is
      local dst = A.bus(k, false)
      if not dst or find_send(tr, dst) < 0 then A.ensure_send(tr, k, v[s]) end
    end
  end
end

-- névtábla-kattintás: a busz átnevezése (ha még nincs, létrehozza)
function A.rename(k)
  local tr = A.bus(k, true)
  if not tr then return end
  local ok, txt = reaper.GetUserInputs("AUX " .. k .. " – bus name", 1, "Name:,extrawidth=120", track_name(tr))
  if not ok or txt == "" then return end
  reaper.Undo_BeginBlock()
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", txt, true)
  reaper.Undo_EndBlock("Channel Strip: rename bus", -1)
end

-- címkék kiírása a panelekhez (gmem)
function A.publish()
  for k = 1, A.N do
    local tr = A.bus(k, false)
    local name = tr and track_name(tr) or A.DEF[k]
    if name == "" then name = A.DEF[k] end
    local base = A.GMEM_BASE + k * 32
    local n = math.min(#name, 30)
    for i = 1, n do reaper.gmem_write(base + i - 1, name:byte(i)) end
    reaper.gmem_write(base + n, 0)
  end
end

-- igaz, ha a sáv valamelyik AUX busz
function A.is_bus(tr)
  -- a Console referencia-lejátszó sávja sem kap Channel Stripet / színt / presetet
  local _, rf = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:console_ref", "", false)
  if rf ~= "" then return true end
  local g = reaper.GetTrackGUID(tr)
  for k = 1, A.N do
    local _, bg = reaper.GetProjExtState(0, "Console", "bus" .. k)
    if bg == g then return true end
  end
  return false
end

-- AUX RETURN oszlop: kérések feldolgozása (panel -> sáv) és állapot kiírása (sáv -> panel)
--   gmem 420+k kért dB, 430+k kérésszámláló, 440+k mute-váltás számláló
--   gmem 400+k dB, 410+k mute, 450+k létezik
local last_req, last_mute, last_pub = {}, {}, 0
local function lin2db(l) if l <= 0.001 then return -60 end return math.max(-60, 20 * math.log(l, 10)) end

function A.tick()
  for k = 1, A.N do
    local c = reaper.gmem_read(430 + k)
    if last_req[k] ~= nil and c ~= last_req[k] then
      local tr = A.bus(k, true)
      if tr then reaper.SetMediaTrackInfo_Value(tr, "D_VOL", db2lin(reaper.gmem_read(420 + k))) end
    end
    last_req[k] = c
    local m = reaper.gmem_read(440 + k)
    if last_mute[k] ~= nil and m ~= last_mute[k] then
      local tr = A.bus(k, true)
      if tr then
        reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", reaper.GetMediaTrackInfo_Value(tr, "B_MUTE") > 0.5 and 0 or 1)
      end
    end
    last_mute[k] = m
  end
  local now = reaper.time_precise()
  if now - last_pub < 0.08 then return end
  last_pub = now
  for k = 1, A.N do
    local tr = A.bus(k, false)
    reaper.gmem_write(450 + k, tr and 1 or 0)
    if tr then
      reaper.gmem_write(400 + k, lin2db(reaper.GetMediaTrackInfo_Value(tr, "D_VOL")))
      reaper.gmem_write(410 + k, reaper.GetMediaTrackInfo_Value(tr, "B_MUTE"))
    end
  end
end

return A
