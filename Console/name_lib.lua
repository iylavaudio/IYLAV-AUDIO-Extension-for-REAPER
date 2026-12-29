-- name_lib.lua  –  "Name tracks from audio": what is playing on a track (YAMNet in the offline AI helper,
-- `flow_ai classify`), turned into a SUGGESTED track name. IYLAV never renames on its own: the suggestion is shown
-- on the Console strip ("Kick?  ✓ ✕") and in the action, and a click accepts it. Once accepted, the Console's normal
-- name rules give the track its colour and channel preset (Console_Engine.lua, auto_names).
--   Automatic: after recording or importing audio onto a track that has no name yet (ExtState Console/name_auto = "0" turns it off).
--   Manual: action "IYLAV - Name tracks from audio" or Console right-click > Name tracks from audio.
local N = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local TMP = os.getenv("TMPDIR") or "/tmp/"
if not TMP:match("/$") then TMP = TMP .. "/" end
N.BIN = dir .. "ai/bin/flow_ai"
N.EXT, N.DONE = "P_EXT:FlowNameSuggest", "P_EXT:FlowNameDone"

local function readf(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function exists(p) local f = io.open(p, "r"); if f then f:close() return true end return false end
local function sq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end

-- ------------------------------------------------------------------ AudioSet classes (YAMNet) → IYLAV names
-- group score = sum of the mean scores of its classes (generic "Music", "Musical instrument", "Silence" are ignored)
N.GROUPS = {
  { "drums",     "Drums",           { 156, 157, 158, 159, 160, 161, 162, 163, 164, 166, 167 } },
  { "perc",      "Percussion",      { 165, 168, 169, 170, 171, 172, 173, 197, 200, 201 } },
  { "bass",      "Bass",            { 137, 189 } },
  -- one name for every guitar
  { "eguitar",   "Guitar",          { 136, 140 } },
  { "aguitar",   "Guitar",          { 138, 139, 142, 144, 146 } },
  { "guitar",    "Guitar",          { 134, 135 } },
  { "piano",     "Piano",           { 148, 155 } },
  { "epiano",    "Electric Piano",  { 149 } },
  { "organ",     "Organ",           { 150, 151, 152 } },
  { "keys",      "Keys",            { 147 } },
  { "synth",     "Synth",           { 153, 154 } },
  { "vocal",     "Lead Vocal",      { 0, 1, 2, 3, 4, 24, 26, 27, 28, 29, 30, 31, 249, 250 } },
  { "choir",     "Backing Vocals",  { 25 } },
  { "brass",     "Brass",           { 180, 181, 182, 183 } },
  { "sax",       "Saxophone",       { 192 } },
  { "winds",     "Woodwinds",       { 190, 191, 193 } },
  { "strings",   "Strings",         { 184, 185, 186, 187, 188 } },
  { "harp",      "Harp",            { 194 } },
  { "accordion", "Accordion",       { 204 } },
  { "harmonica", "Harmonica",       { 203 } },
  { "mallets",   "Mallets",         { 174, 175, 176, 177 } },
}
N.SURE, N.MAYBE = 0.12, 0.03       -- group score for a firm suggestion / a "?" suggestion

-- parse the helper's output: F <rms> <centroid> <low> <high> <patches>, C <class> <mean> <max>
function N.parse(out)
  local r = { cls = {} }
  for line in (out or ""):gmatch("[^\n]+") do
    local a, b, c, d, e = line:match("^F%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
    if a then r.rms, r.cen, r.low, r.high, r.n = tonumber(a), tonumber(b), tonumber(c), tonumber(d), tonumber(e) end
    local k, m = line:match("^C%s+(%d+)%s+(%S+)")
    if k then r.cls[tonumber(k)] = tonumber(m) end
    local e2 = line:match("^E%s+(.+)"); if e2 then r.err = e2 end
  end
  return r
end

-- the name: best group, then for drums the close-mic guess from the spectrum (kick / snare / hi-hat / toms / overheads)
function N.decide(r)
  if not r or r.err or not r.n or r.n == 0 then return nil end
  local best, bs, second = nil, 0, 0
  for _, g in ipairs(N.GROUPS) do
    local s = 0
    for _, k in ipairs(g[3]) do s = s + (r.cls[k] or 0) end
    if s > bs then second = bs; best, bs = g, s elseif s > second then second = s end
  end
  -- a very bright, noisy close mic that the model does not call a drum: most likely a hi-hat
  if (not best or best[1] ~= "drums") and (r.high or 0) > 0.7 and (r.cen or 0) > 5500 and (r.low or 0) < 0.02 then
    return "Hi-Hat", false, bs
  end
  if not best or bs < N.MAYBE then return nil end
  local sure = bs >= N.SURE and bs >= 1.5 * second
  local name, id = best[2], best[1]
  local c = r.cls
  if id == "drums" then
    -- a close mic hears mostly one drum: its spectrum tells which; a whole kit (low end AND cymbals) stays "Drums"
    local low, high, cen = r.low or 0, r.high or 0, r.cen or 0
    local cym = (c[166] or 0) + (c[167] or 0)
    if low > 0.7 and high < 0.006 and cen < 250 then name = "Kick"
    elseif low > 0.5 and high >= 0.006 then name = "Drums"
    elseif (c[167] or 0) > 0.15 or (high > 0.45 and cen > 4500) then name = "Hi-Hat"
    elseif (c[160] or 0) + (c[161] or 0) > 0.15 or (low < 0.35 and high > 0.006 and high <= 0.45 and cen > 1200) then name = "Snare"
    elseif low >= 0.35 and low <= 0.75 and high < 0.006 then name = "Toms"; sure = false
    elseif cym > 0.2 or (high > 0.05 and low < 0.5) then name = "Overheads"
    else name = "Drums" end
  elseif id == "bass" and (c[153] or 0) > (c[137] or 0) then name = "Synth Bass"
  elseif (id == "guitar" or id == "eguitar" or id == "aguitar") and ((c[137] or 0) > 0.12 or (r.low or 0) > 0.45) then
    name = "Bass"                                     -- plucked and mostly low end: a bass, not a guitar
  elseif id == "synth" and (r.low or 0) > 0.5 then name = "Synth Bass"
  elseif id == "vocal" and (c[31] or 0) > 0.2 then name = "Rap Vocal" end
  return name, sure, bs
end

-- ------------------------------------------------------------------ which tracks
function N.unnamed(tr)
  local _, nm = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
  nm = (nm or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if nm == "" then return true end
  local l = nm:lower()
  if l:match("^track%s*%d*$") or l:match("^audio%s*%d*$") or l:match("^mono%s*%d+$") or l:match("^stereo%s*%d+$")
    or l:match("^sáv%s*%d*$") or l:match("^input%s*%d*$") then return true end
  -- named after its own file (REAPER names some imported tracks after the file)
  for j = 0, math.min(3, reaper.CountTrackMediaItems(tr)) - 1 do
    local tk = reaper.GetActiveTake(reaper.GetTrackMediaItem(tr, j))
    if tk then
      local _, tn = reaper.GetSetMediaItemTakeInfo_String(tk, "P_NAME", "", false)
      tn = (tn or ""):gsub("%.%w+$", "")
      if tn ~= "" and tn:lower() == l:gsub("%.%w+$", "") then return true end
    end
  end
  return false
end
-- the longest audio item of a track (the best sample of what plays on it)
function N.audio_item(tr)
  local best, bl
  for j = 0, reaper.CountTrackMediaItems(tr) - 1 do
    local it = reaper.GetTrackMediaItem(tr, j)
    local tk = reaper.GetActiveTake(it)
    if tk and not reaper.TakeIsMIDI(tk) then
      local l = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
      if not bl or l > bl then best, bl = it, l end
    end
  end
  return best
end
local function src_of(it)
  local tk = reaper.GetActiveTake(it)
  local src = reaper.GetMediaItemTake_Source(tk)
  local par = reaper.GetMediaSourceParent and reaper.GetMediaSourceParent(src)
  while par do src = par; par = reaper.GetMediaSourceParent(src) end
  local fn = reaper.GetMediaSourceFileName(src, "")
  local offs = reaper.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS")
  local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH") * reaper.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE")
  return fn, math.max(0, offs), math.min(len, 45)
end

-- ------------------------------------------------------------------ background jobs (one at a time, non-blocking)
N.queue, N.job = {}, nil
local function guid(tr) return reaper.GetTrackGUID(tr) end
local function track_by_guid(g)
  for i = 0, reaper.CountTracks(0) - 1 do local t = reaper.GetTrack(0, i); if reaper.GetTrackGUID(t) == g then return t end end
end
function N.enqueue(tr, force)
  local g = guid(tr)
  if N.job and N.job.g == g then return end
  for _, q in ipairs(N.queue) do if q.g == g then return end end
  N.queue[#N.queue + 1] = { g = g, force = force }
end
-- the helper is built on this Mac (Xcode Command Line Tools); in the background, so REAPER never waits
local build = { state = nil }
local function ensure_bg()
  if build.state == "ok" then return true end
  if build.state == "fail" then return false end
  if build.state == "running" then
    local r = readf(build.out)
    if r and r:match("%w") then
      os.remove(build.out)
      local w = r:match("([%w%-]+)%s*$") or ""
      build.state = (exists(N.BIN) and (w == "built" or w == "up-to-date")) and "ok" or "fail"
      return build.state == "ok"
    end
    return false
  end
  build.out = TMP .. "flow_name_build_" .. tostring(math.floor(reaper.time_precise() * 1000)) .. ".txt"
  local sh = TMP .. "flow_name_build.sh"
  local f = io.open(sh, "w"); if not f then build.state = "fail" return false end
  f:write("/bin/sh " .. sq(dir .. "ai/build_ai.sh") .. " > " .. sq(build.out .. ".part") .. " 2>&1; mv -f " .. sq(build.out .. ".part") .. " " .. sq(build.out) .. "\n")
  f:close()
  build.state = "running"
  reaper.ExecProcess('/bin/sh "' .. sh .. '"', -1)
  return false
end

local function start_job(q, tr)
  local it = N.audio_item(tr)
  if not it then return false end
  local fn, offs, len = src_of(it)
  if not fn or fn == "" or len < 1 then return false end
  local id = tostring(math.floor(reaper.time_precise() * 1000))
  local out, fin, sh = TMP .. "flow_name_" .. id .. ".log", TMP .. "flow_name_" .. id .. ".done", TMP .. "flow_name_" .. id .. ".sh"
  local f = io.open(sh, "w"); if not f then return false end
  f:write(sq(N.BIN) .. " classify " .. sq(fn) .. string.format(" %.6f %.6f", offs, len) .. " > " .. sq(out) .. " 2>&1\necho $? > " .. sq(fin) .. "\nrm -f " .. sq(sh) .. "\n")
  f:close()
  reaper.ExecProcess('/bin/sh "' .. sh .. '"', -1)
  N.job = { g = q.g, out = out, fin = fin, t0 = reaper.time_precise(), force = q.force }
  return true
end

-- the result goes onto the track as a suggestion: "<name>\t<sure 1/0>"
local function finish_job()
  local J = N.job; N.job = nil
  local out = readf(J.out) or ""
  os.remove(J.out); os.remove(J.fin)
  local tr = track_by_guid(J.g); if not tr then return end
  local name, sure = N.decide(N.parse(out))
  if name then
    local _, cur = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
    if (cur or ""):lower() ~= name:lower() then
      reaper.GetSetMediaTrackInfo_String(tr, N.EXT, name .. "\t" .. (sure and "1" or "0"), true)
    end
  end
  reaper.GetSetMediaTrackInfo_String(tr, N.DONE, "1", true)
  N.changed = (N.changed or 0) + 1
end

-- called often by the Console Engine; cheap when there is nothing to do
local scan_t = 0
function N.tick(auto)
  local now = reaper.time_precise()
  if N.job then
    if readf(N.job.fin) then finish_job()
    elseif now - N.job.t0 > 300 then os.remove(N.job.out); N.job = nil end
    return
  end
  if reaper.GetPlayState() & 4 == 4 then return end               -- never while recording
  if auto and now - scan_t > 2 then
    scan_t = now
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      local _, done = reaper.GetSetMediaTrackInfo_String(tr, N.DONE, "", false)
      if done ~= "1" and N.audio_item(tr) and N.unnamed(tr) then N.enqueue(tr) end
    end
  end
  if #N.queue == 0 then return end
  if not ensure_bg() then return end
  local q = table.remove(N.queue, 1)
  local tr = track_by_guid(q.g)
  if tr and not start_job(q, tr) then reaper.GetSetMediaTrackInfo_String(tr, N.DONE, "1", true) end
end

-- manual run: every audio track (selected_only = only the selected ones), also named ones
function N.run_all(selected_only)
  local n = 0
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if (not selected_only or reaper.IsTrackSelected(tr)) and N.audio_item(tr) then
      reaper.GetSetMediaTrackInfo_String(tr, N.DONE, "", true)
      N.enqueue(tr, true); n = n + 1
    end
  end
  return n
end

-- the suggestion of a track: name, sure (bool) – or nil
-- suggestions stored before 1.101.311 may still say Acoustic / Electric Guitar
function N.plain(name) return (name:gsub("^Acoustic Guitar", "Guitar"):gsub("^Electric Guitar", "Guitar")) end
function N.suggestion(tr)
  local _, s = reaper.GetSetMediaTrackInfo_String(tr, N.EXT, "", false)
  if not s or s == "" then return nil end
  local name, sure = s:match("^(.-)\t(%d)$")
  name = N.plain(name or s)
  return name, sure == "1"
end
function N.accept(tr)
  local name = N.suggestion(tr); if not name then return end
  reaper.Undo_BeginBlock()
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name, true)
  reaper.GetSetMediaTrackInfo_String(tr, N.EXT, "", true)
  reaper.Undo_EndBlock("IYLAV: name track from audio (" .. name .. ")", -1)
end
function N.dismiss(tr) reaper.GetSetMediaTrackInfo_String(tr, N.EXT, "", true) end
function N.accept_all()
  local n = 0
  reaper.Undo_BeginBlock()
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local name = N.suggestion(tr)
    if name then reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", name, true); reaper.GetSetMediaTrackInfo_String(tr, N.EXT, "", true); n = n + 1 end
  end
  reaper.Undo_EndBlock("IYLAV: name tracks from audio", -1)
  return n
end
function N.pending()
  local n = 0
  for i = 0, reaper.CountTracks(0) - 1 do if N.suggestion(reaper.GetTrack(0, i)) then n = n + 1 end end
  return n
end

return N
