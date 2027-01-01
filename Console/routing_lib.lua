-- routing_lib.lua – what a track's routing holds, read from and written to REAPER. "IYLAV - Routing.lua" draws it.
--   R = dofile(dir .. "routing_lib.lua");  R.list(tr, cat) → { { cat, i, name, vol, pan, … } … }
-- cat: 0 send, -1 receive, 1 hardware output (REAPER's own numbers). Levels and pans go through REAPER's "UI" functions, so automation is written
-- and shown as with REAPER's own faders.
local R = {}
local function H(en, hu) return R.hu and hu or en end          -- R.hu: Hungarian menus (set by the window)
R.WIN = "IYLAVRouting"
local function rnd(v) return math.floor(v + 0.5) end

function R.track_by_guid(g)
  local mt = reaper.GetMasterTrack(0)
  if reaper.GetTrackGUID(mt) == g then return mt end
  for i = 0, reaper.CountTracks(0) - 1 do local tr = reaper.GetTrack(0, i); if reaper.GetTrackGUID(tr) == g then return tr end end
end
function R.num(tr) return rnd(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) end
function R.name(tr)
  if tr == reaper.GetMasterTrack(0) then return "MASTER" end
  local _, n = reaper.GetTrackName(tr); return n or ""
end

-- ---------------------------------------------------------------- the window: open, take another track over, close
function R.shown()                                 -- the track it shows now, or nil
  local t, g = reaper.GetExtState(R.WIN, "beat"):match("^([%d%.]+)|(.*)$")
  if not t or math.abs(reaper.time_precise() - tonumber(t)) > 1.5 then return nil end
  return g
end
function R.open(tr, dir)
  local g = reaper.GetTrackGUID(tr)
  local st = R.shown()
  if st == g then reaper.SetExtState(R.WIN, "cmd", "close", false) return true end
  reaper.SetExtState(R.WIN, "target", g, false)
  if st then return true end
  local path = dir .. "IYLAV - Routing.lua"
  if not reaper.file_exists(path) then return false end
  local id = reaper.AddRemoveReaScript(true, 0, path, true)
  if not id or id == 0 then return false end
  reaper.Main_OnCommand(id, 0)
  return true
end

-- ---------------------------------------------------------------- values
function R.db(v) return v <= 0.0000001 and -math.huge or 20 * math.log(v, 10) end
function R.lin(d) return d <= -150 and 0 or 10 ^ (d / 20) end
function R.vol_pos(v) local d = R.db(v); return d == -math.huge and 0 or math.max(0, math.min(1, reaper.DB2SLIDER(d) / 1000)) end   -- REAPER's own fader law
function R.pos_vol(t) return t <= 0 and 0 or R.lin(reaper.SLIDER2DB(math.min(1, t) * 1000)) end
function R.vol_text(v) local d = R.db(v); return d < -120 and "OFF" or string.format(math.abs(d) < 0.05 and "%.1f dB" or "%+.1f dB", d == 0 and 0 or math.abs(d) < 0.05 and 0 or d) end
function R.pan_text(p) local n = rnd(math.abs(p) * 100); return n == 0 and "C" or n .. (p < 0 and " L" or " R") end
function R.parse_vol(s)
  s = s:lower():gsub(",", ".")
  if s:find("off") or s:find("ki") or s:find("inf") then return 0 end
  local v = tonumber((s:match("[-+]?%d*%.?%d+") or ""):gsub("^%+", "") or ""); return v and R.lin(math.min(12, v)) or nil
end
function R.parse_pan(s)
  s = s:lower():gsub(",", ".")
  local v = tonumber(((s:match("[-+]?%d*%.?%d+") or ""):gsub("^%+", "")))
  if not v then return s:find("c") and 0 or nil end
  if s:find("[lb]") then v = -math.abs(v) end                       -- L / Bal
  return math.max(-1, math.min(1, v / 100))
end

-- ---------------------------------------------------------------- channels: REAPER's number (first channel | kind << 10; -1 = none)
R.KINDS = { [0] = 2, 1 }                            -- 0 = stereo, 1 = mono, k = 2 k channels
local function width(k) return k == 0 and 2 or k == 1 and 1 or k * 2 end
function R.chan_text(c, dst, src)                   -- dst: how many channels arrive follows the source (src), only mono is its own flag
  if c < 0 then return H("NONE", "NINCS") end
  local a, k = c & 1023, c >> 10
  local n = width(k)
  if dst then n = k == 1 and 1 or (src and src >= 0 and math.max(2, width(src >> 10))) or 2 end
  return n == 1 and tostring(a + 1) or n == 2 and (a + 1) .. "/" .. (a + 2) or (a + 1) .. "-" .. (a + n)
end
-- menu: text for gfx.showmenu and the value of every line
local function menu(cur) 
  local m = { t = {}, v = {} }
  function m.add(t, v) m.t[#m.t + 1] = (v == cur and "!" or "") .. t; m.v[#m.v + 1] = v end
  function m.sub(t) m.t[#m.t + 1] = ">" .. t end
  function m.back() m.t[#m.t] = "<" .. m.t[#m.t] end
  return m
end
R.menu = menu
function R.src_menu(cur, nch, none)
  local m = menu(cur)
  if none then m.add(H("None", "Nincs"), -1) end
  for a = 0, nch - 2, 2 do m.add((a + 1) .. "/" .. (a + 2), a) end
  m.sub("Mono"); for a = 0, nch - 1 do m.add(tostring(a + 1), a | 1024) end; m.back()
  for n = 4, nch, 2 do m.sub(n .. H(" channels", " csatorna")); for a = 0, nch - n, 2 do m.add((a + 1) .. "-" .. (a + n), a | (n // 2) << 10) end; m.back() end
  return m
end
function R.dst_menu(cur, nch, src)
  local m = menu(cur)
  local n = math.max(2, width(math.max(0, src) >> 10))
  local top = math.max(nch, n)
  for a = 0, math.min(126, top) , 2 do m.add((a + 1) .. (n == 2 and "/" or "-") .. (a + n) .. (a + n > nch and H("  (new channels)", "  (új csatornák)") or ""), a) end
  m.sub("Mono"); for a = 0, nch - 1 do m.add(tostring(a + 1), a | 1024) end; m.back()
  return m, n
end

-- MIDI: source and target channel, 5 bits each (31 = off), 1024 = the fader goes out as MIDI, buses from bit 14 and 22
function R.midi_text(f, dst)
  if f & 31 == 31 then return dst and "–" or H("NONE", "NINCS") end
  local ch, b = dst and (f >> 5) & 31 or f & 31, dst and (f >> 22) & 255 or (f >> 14) & 255
  return (b > 0 and "B" .. b .. (ch > 0 and ":" or "") or "") .. (ch > 0 and ch or b == 0 and "ALL" or "")
end
function R.midi_menu(f, dst)
  local cur = f & 31 == 31 and not dst and -1 or dst and ((f >> 5) & 31 | ((f >> 22) & 255) << 5) or (f & 31 | ((f >> 14) & 255) << 5)
  local m = menu(cur)
  if not dst then m.add(H("None", "Nincs"), -1) end
  m.add(H("All channels", "Minden csatorna"), 0)
  for c = 1, 16 do m.add(H("Channel ", "Csatorna ") .. c, c) end
  m.sub(H("MIDI bus", "MIDI-busz"))
  for b = 1, 16 do m.sub(H("Bus ", "Busz ") .. b); m.add(H("All channels", "Minden csatorna"), b << 5); for c = 1, 16 do m.add(H("Channel ", "Csatorna ") .. c, b << 5 | c) end; m.back() end
  m.back()
  return m
end
function R.midi_set(f, dst, v)
  if v == -1 then return f | 31 end
  local ch, b = v & 31, v >> 5
  if dst then return (f & ~(31 << 5) & ~(255 << 22)) | ch << 5 | b << 22 end
  return (f & ~31 & ~(255 << 14)) | ch | b << 14
end

R.MODES = { { 0, "POST-FADER" }, { 3, "PRE-FADER" }, { 1, "PRE-FX" } }
function R.mode_text(m) if m == 2 then m = 3 end for _, x in ipairs(R.MODES) do if x[1] == m then return x[2] end end return "?" end
R.AUTO = { { -1, "TR", "Track automation mode", "A sáv automatizációs módja" }, { 0, "TRIM", "Trim / read" }, { 1, "READ", "Read" }, { 2, "TOUCH", "Touch" }, { 3, "WRITE", "Write" }, { 4, "LATCH", "Latch" }, { 5, "PRV", "Latch preview" } }
function R.auto_text(m) for _, x in ipairs(R.AUTO) do if x[1] == m then return x[2] end end return "?" end

-- ---------------------------------------------------------------- the lists
local KEYS = { mute = "B_MUTE", phase = "B_PHASE", mono = "B_MONO", mode = "I_SENDMODE", auto = "I_AUTOMODE", src = "I_SRCCHAN", dst = "I_DSTCHAN", midi = "I_MIDIFLAGS" }
function R.hw_name(d)
  local a = d & 1023
  local function n(i) local s = reaper.GetOutputChannelName(i); return s and s ~= "" and s or H("Output ", "Kimenet ") .. i + 1 end
  if d & 1024 ~= 0 then return n(a) end
  return n(a) .. " / " .. n(a + 1)
end
-- REAPER's number for the UI functions: receives below 0, then the hardware outputs, then the sends
local function ui(tr, e) return e.cat < 0 and -1 - e.i or e.cat == 1 and e.i or e.i + reaper.GetTrackNumSends(tr, 1) end
function R.list(tr, cat)
  local l = {}
  for i = 0, reaper.GetTrackNumSends(tr, cat) - 1 do
    local e = { cat = cat, i = i }
    for k, p in pairs(KEYS) do e[k] = rnd(reaper.GetTrackSendInfo_Value(tr, cat, i, p)) end
    local ok, v, p
    if cat < 0 then ok, v, p = reaper.GetTrackReceiveUIVolPan(tr, i) else ok, v, p = reaper.GetTrackSendUIVolPan(tr, ui(tr, e)) end
    e.vol, e.pan = ok and v or reaper.GetTrackSendInfo_Value(tr, cat, i, "D_VOL"), ok and p or reaper.GetTrackSendInfo_Value(tr, cat, i, "D_PAN")
    if cat == 1 then e.name = R.hw_name(e.dst)
    else
      e.tr = reaper.GetTrackSendInfo_Value(tr, cat, i, cat == 0 and "P_DESTTRACK" or "P_SRCTRACK")
      e.name = R.num(e.tr) .. "  " .. R.name(e.tr); e.guid = reaper.GetTrackGUID(e.tr)
    end
    l[#l + 1] = e
  end
  return l
end
function R.set(tr, e, k, v) reaper.SetTrackSendInfo_Value(tr, e.cat, e.i, KEYS[k], v); e[k] = v end
-- REAPER: 0 = while turning, 1 = the end of it (its value is not taken), -1 = at once
local function PH(last) return last == "end" and 1 or last and -1 or 0 end
function R.set_vol(tr, e, v, last) reaper.SetTrackSendUIVol(tr, ui(tr, e), v, PH(last)); e.vol = v end
function R.set_pan(tr, e, v, last) reaper.SetTrackSendUIPan(tr, ui(tr, e), v, PH(last)); e.pan = v end
function R.nchan(t) return rnd(reaper.GetMediaTrackInfo_Value(t, "I_NCHAN")) end
-- a target that has too few channels gets them (as REAPER's window does)
function R.set_dst(tr, e, v, n)
  if e.cat ~= 1 then
    local t = e.cat == 0 and e.tr or tr
    local need = v & 1023; need = need + (v & 1024 ~= 0 and 1 or n); need = need + need % 2
    if R.nchan(t) < need then reaper.SetMediaTrackInfo_Value(t, "I_NCHAN", need) end
  end
  R.set(tr, e, "dst", v)
end

-- would a → b feed itself? follows the sends and the folder / master path from b
function R.loops(a, b)
  local seen, st = {}, { b }
  while #st > 0 do
    local t = table.remove(st)
    if t == a then return true end
    if not seen[t] then
      seen[t] = true
      for i = 0, reaper.GetTrackNumSends(t, 0) - 1 do st[#st + 1] = reaper.GetTrackSendInfo_Value(t, 0, i, "P_DESTTRACK") end
      local p = reaper.GetParentTrack(t)
      if p and reaper.GetMediaTrackInfo_Value(t, "B_MAINSEND") > 0.5 then st[#st + 1] = p end
    end
  end
  return false
end
function R.track_menu(tr, recv)                     -- every other track; one that would make a loop is grey
  local m = menu()
  for i = 0, reaper.CountTracks(0) - 1 do
    local t = reaper.GetTrack(0, i)
    local _, ref = reaper.GetSetMediaTrackInfo_String(t, "P_EXT:console_ref", "", false)       -- the Console's reference player
    if t ~= tr and ref == "" then
      local lp = recv and R.loops(t, tr) or not recv and R.loops(tr, t)
      m.add((lp and "#" or "") .. (i + 1) .. "  " .. R.name(t):gsub("[|]", "/"):gsub("^[#!<>]+", ""), t)
    end
  end
  return m
end
function R.hw_menu()
  local m, n = menu(), reaper.GetNumAudioOutputs()
  local function s(d) return (R.hw_name(d):gsub("|", "/")) end
  for a = 0, n - 2, 2 do m.add(s(a), a) end
  if n > 0 then m.sub("Mono"); for a = 0, n - 1 do m.add(s(a | 1024), a | 1024) end; m.back() end
  return m
end
function R.add(tr, cat, v)
  if cat == 0 then return reaper.CreateTrackSend(tr, v) elseif cat == -1 then return reaper.CreateTrackSend(v, tr) end
  local i = reaper.CreateTrackSend(tr, nil)
  if i >= 0 then reaper.SetTrackSendInfo_Value(tr, 1, i, "I_DSTCHAN", v) end
  return i
end
function R.remove(tr, e) return reaper.RemoveTrackSend(tr, e.cat, e.i) end

-- ---------------------------------------------------------------- the track itself
function R.track(tr)
  local function g(k) return reaper.GetMediaTrackInfo_Value(tr, k) end
  local t = { master = tr == reaper.GetMasterTrack(0), parent = reaper.GetParentTrack(tr) }
  t.on, t.offs, t.nch, t.chans = g("B_MAINSEND") > 0.5, rnd(g("C_MAINSEND_OFFS")), rnd(g("C_MAINSEND_NCH")), rnd(g("I_NCHAN"))
  local _, v = reaper.GetTrackUIVolPan(tr); t.vol = v
  local _, p1, p2, mode = reaper.GetTrackUIPan(tr); t.pan, t.pan2, t.panmode = p1, p2, mode
  local fl = rnd(g("I_PLAY_OFFSET_FLAG"))
  t.po, t.po_on, t.po_smp = g("D_PLAY_OFFSET"), fl & 1 == 0, fl & 2 ~= 0
  t.midi = rnd(g("I_MIDIHWOUT"))
  return t
end
function R.main_src_text(n) return n == 0 and "ALL" or n == 1 and "1" or n == 2 and "1/2" or "1-" .. n end
function R.main_src_menu(cur, nch)
  local m = menu(cur); m.add(H("All", "Mind"), 0); m.add("1 (mono)", 1)
  for n = 2, nch, 2 do m.add(R.main_src_text(n), n) end
  return m
end
function R.main_dst_text(t) local n = t.nch == 0 and t.chans or t.nch; return n == 1 and tostring(t.offs + 1) or (t.offs + 1) .. (n == 2 and "/" or "-") .. (t.offs + n) end
function R.main_dst_menu(t, pch)
  local m, n = menu(t.offs), t.nch == 0 and t.chans or t.nch
  for a = 0, math.max(pch - 1, 0), n == 1 and 1 or 2 do m.add(n == 1 and tostring(a + 1) or (a + 1) .. (n == 2 and "/" or "-") .. (a + n), a) end
  return m
end
function R.chans_menu(cur) local m = menu(cur); for n = 2, 128, 2 do m.add(tostring(n), n) end return m end
function R.midi_out_text(v, none) if v < 0 then return none end local ok, n = reaper.GetMIDIOutputName(v >> 5, ""); return n and n ~= "" and n or H("MIDI output ", "MIDI kimenet ") .. (v >> 5) + 1 end
function R.midi_out_menu(v)
  local m = menu(v < 0 and -1 or v >> 5); m.add(H("None", "Nincs"), -1)
  for i = 0, reaper.GetNumMIDIOutputs() - 1 do local ok, n = reaper.GetMIDIOutputName(i, ""); if ok and n ~= "" then m.add((n:gsub("|", "/")), i) end end
  return m
end
return R
