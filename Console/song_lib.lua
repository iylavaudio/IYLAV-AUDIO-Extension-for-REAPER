-- song_lib.lua – MIX PRESETS > FROM A SONG.
-- It stands beside the reference studio and changes nothing in it: the Console Listener's second unit is used while the
-- studio does not need it, the presets have their own file (song_presets.lua) and the sound goes into three inserts of
-- its own on the master (Song Tone, Song Glue, Song Width), which REMOVE takes out again.
-- A preset holds measured numbers and its fantasy name only – never audio, never the performer or the song title.
local S = { phase = "idle", FILE = "song_presets.lua", MIN = 10, FX = { tone = "Song Tone", glue = "Song Glue", width = "Song Width" } }

function S.hu() return reaper.GetExtState("Console", "lang") == "hu" end
function S.tr(en, hu) return S.hu() and hu or en end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local BANDS = {}
for b = 0, 30 do BANDS[b + 1] = 1000 * 2 ^ ((b - 17) / 3) end

-- ---------------------------------------------------------------- the calculation (no REAPER calls)
-- spectrum relative to its own 100 Hz – 10 kHz average (as in the reference studio)
function S.rel(spec)
  local sum, n, v = 0, 0, {}
  for b = 1, 31 do
    v[b] = spec[b] or -100
    if BANDS[b] >= 99 and BANDS[b] <= 10100 and v[b] > -95 then sum = sum + v[b]; n = n + 1 end
  end
  local m = n > 0 and sum / n or 0
  for b = 1, 31 do v[b] = v[b] - m end
  return v
end
-- target, mix = { spec (31), TP, I, width }; → 31 gains at 100 %, width %, density difference dB
function S.moves(target, mix)
  local t, m, d, g = S.rel(target.spec), S.rel(mix.spec), {}, {}
  for b = 1, 31 do d[b] = ((target.spec[b] or -100) > -95 and (mix.spec[b] or -100) > -95) and (t[b] - m[b]) or 0 end
  for b = 1, 31 do
    local v = (d[math.max(1, b - 1)] + 2 * d[b] + d[math.min(31, b + 1)]) / 4
    if BANDS[b] < 30 or BANDS[b] > 16000 then v = v * 0.5 end      -- the measurement is unreliable out there
    g[b] = clamp(v, -9, 9)
  end
  local w = 100
  if (mix.width or 0) >= 5 and (target.width or 0) > 0 then w = clamp(100 * target.width / mix.width, 60, 150) end
  if math.abs(w - 100) < 4 then w = 100 end
  local dd = (mix.TP - mix.I) - (target.TP - target.I)              -- how much more dynamic the mix is than the song
  dd = dd > 1.5 and math.min(4, dd) or 0
  return { gains = g, width = w, dense = dd }
end
-- the level change the tone curve makes at strength k (0 … 1), so that the comparison is not won by loudness
function S.level_change(spec, gains, k)
  local a, b2 = 0, 0
  for b = 1, 31 do
    local f = BANDS[b]
    local w = f < 60 and -8 or f < 120 and -3 or f > 2000 and 4 or 0     -- roughly the loudness weighting
    local p = 10 ^ (((spec[b] or -100) + w) / 10)
    a = a + p; b2 = b2 + p * 10 ^ (gains[b] * k / 10)
  end
  return (a > 0 and b2 > 0) and 10 * math.log(b2 / a, 10) or 0
end
-- a fantasy name from the measured character; generic words only
local NOUN = { "Harbour", "Velvet Room", "Lantern", "Meadow", "Skyline", "Copper Street", "Night Train", "Paper Moon", "Riverside",
  "Greenhouse", "Rooftop", "Tall Grass", "Winter Coat", "Open Window", "Long Road", "Blue Door", "Quiet Engine", "Sunday Light" }
function S.name(p, taken, rnd)
  rnd = rnd or math.random
  local r = S.rel(p.spec)
  local function avg(lo, hi) local s, n = 0, 0; for b = 1, 31 do if BANDS[b] >= lo and BANDS[b] <= hi then s = s + r[b]; n = n + 1 end end return s / n end
  local lows, highs = avg(45, 130), avg(5000, 13000)
  local adj
  local plr = (p.TP or 0) - (p.I or 0)
  if lows - highs > 22 then adj = { "Dark", "Deep", "Dusky" }
  elseif lows - highs > 14 then adj = { "Warm", "Amber", "Soft" }
  elseif lows - highs < 6 then adj = { "Bright", "Silver", "Clear" }
  elseif plr < 8 then adj = { "Dense", "Bold", "Heavy" }
  elseif plr > 13 then adj = { "Airy", "Open", "Loose" }
  else adj = { "Even", "Golden", "Steady" } end
  for _ = 1, 60 do
    local n = adj[rnd(#adj)] .. " " .. NOUN[rnd(#NOUN)]
    if not (taken or {})[n:lower()] then return n end
  end
  local i = 2
  while (taken or {})[("song sound " .. i)] do i = i + 1 end
  return "Song Sound " .. i
end
-- the name must not carry the performer or the title
function S.name_ok(name, artist, title)
  local n = name:lower()
  for _, x in ipairs({ artist or "", title or "" }) do
    x = x:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if #x >= 3 and n:find(x, 1, true) then return false end
  end
  return true
end
function S.enc(s) return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end)) end
function S.url(src, artist, title)
  local q = S.enc((artist .. " " .. title):gsub("^%s+", ""):gsub("%s+$", ""))
  if src == "music" then return "music://music.apple.com/search?term=" .. q end
  return "https://www.youtube.com/results?search_query=" .. q
end

-- ---------------------------------------------------------------- the presets
function S.init(E) S.E = E; return S end
function S.load() return S.E.REF.bank_load(S.FILE) end
function S.save_all(t) return S.E.REF.bank_save(S.FILE, t) end
local function say(en, hu, warn) S.msg, S.msg_t, S.warn = S.tr(en, hu), reaper.time_precise(), warn end

-- ---------------------------------------------------------------- listening to the song
-- the Listener source this tool uses right now (nil = none); REF.lis_write asks for it
function S.own_src() return S.phase == "song" and S.own and S.src or nil end
function S.start(src)
  local R = S.E.REF
  if R.private() then
    reaper.MB(S.tr("PRIVATE is on: nothing measured from a song is saved.\n\nSwitch it off in REF BANK ▾ to make a preset from a song.",
      "A PRIVATE be van kapcsolva: egy dalból mért adat sem kerül mentésre.\n\nA REF BANK ▾ menüben kapcsold ki, ha dalból szeretnél presetet."), "MIX PRESETS", 0)
    return
  end
  local shared = (R.lis_on and R.lis_src == src) and "a" or (R.B_lis() and R.B.src == src) and "b" or nil
  if not shared and R.B_lis() then
    reaper.MB(S.tr("Reference B is listening to another source.\n\nClear REF B in the reference studio first, or use the same source here.",
      "A B referencia egy másik forrást hallgat.\n\nElőbb töröld a REF B-t a referencia-stúdióban, vagy itt is azt a forrást válaszd."), "MIX PRESETS", 0)
    return
  end
  if not shared and not reaper.file_exists(R.lis_app() .. "/Contents/MacOS/ConsoleListener") then
    reaper.MB("Console Listener is not built yet – run Console_Install.lua (Xcode Command Line Tools needed).", "MIX PRESETS", 0)
    return
  end
  local ok, v = reaper.GetUserInputs(S.tr("A preset from a song", "Preset egy dalból"), 2,
    S.tr("Performer:,Song title:", "Előadó:,Dal címe:") .. ",extrawidth=220,separator=\n", "\n")
  if not ok then return end
  local a, t = v:match("^(.-)\n(.*)$")
  a, t = a or "", t or ""
  if not (a .. t):match("%S") then return end
  S.cancel(true)
  S.artist, S.title, S.src, S.shared, S.own = a, t, src, shared, not shared
  S.phase, S.t0, S.d, S.relaunch, S.wt = "song", reaper.time_precise(), nil, 0, 0
  S.msg = nil
  if S.own then
    R.np[src] = nil
    R.B.reset = (R.B.reset or 0) + 1
    R.lis_write()
    if not R.lis_alive_any() then R.lis_launch() end
  end
  if reaper.ExecProcess then reaper.ExecProcess('/usr/bin/open "' .. S.url(src, a, t) .. '"', -2) end
end
function S.get(off)
  local R = S.E.REF
  if S.shared == "a" then return R.src1(off) elseif S.shared == "b" then return R.gB(off) end
  return S.d and R.dget(S.d, off) or (off == 4 and 0 or -100)
end
function S.secs() return math.max(0, S.get(4) or 0) end
function S.again()
  local R = S.E.REF
  if S.phase ~= "song" or not S.own then return end
  S.t0, S.d = reaper.time_precise(), nil
  R.B.reset = (R.B.reset or 0) + 1; R.lis_write()
end
-- let the Listener go; the reference studio keeps it when it is using it
local function release()
  local R = S.E.REF
  local was = S.own
  S.own, S.d, S.shared = false, nil, nil
  if was then
    if R.lis_on or R.B_lis() then R.lis_write() else R.lis_write(true); R.lis.running = false end
  end
end
function S.cancel(quiet)
  if S.phase == "song" then S.phase = "idle"; release()
  elseif S.phase == "mix" then S.phase = "idle"; if S.was_on then S.enable(true) end end
  S.was_on, S.want = nil, nil
  if not quiet then say("Cancelled – nothing was changed.", "Megszakítva – semmi nem változott.") end
end
function S.keep()
  if S.phase ~= "song" or S.secs() < S.MIN then return end
  local p = { date = os.date("%Y-%m-%d"), I = S.get(3), TP = S.get(5), width = S.get(10), secs = math.floor(S.secs()), spec = {} }
  for b = 1, 31 do p.spec[b] = S.get(59 + b) end
  if not (p.I and p.I > -60) then say("No valid measurement yet – let the song play.", "Még nincs érvényes mérés – szóljon tovább a dal.", true) return end
  local bank, taken = S.load(), {}
  for _, q in ipairs(bank) do taken[q.name:lower()] = true end
  local name = S.name(p, taken)
  while true do
    local ok, v = reaper.GetUserInputs(S.tr("Save the preset", "A preset mentése"), 1, S.tr("Name:", "Név:") .. ",extrawidth=220,separator=\n", name)
    if not ok then return end
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    if v == "" then v = name end
    if not S.name_ok(v, S.artist, S.title) then
      reaper.MB(S.tr("Please choose a name without the performer or the song title.", "Kérlek, olyan nevet adj, amiben nincs benne az előadó vagy a dal címe."), "MIX PRESETS", 0)
    elseif taken[v:lower()] then
      reaper.MB(S.tr("There is already a preset with this name.", "Ilyen nevű preset már van."), "MIX PRESETS", 0)
    else name = v break end
  end
  p.name = name
  table.insert(bank, 1, p)
  if S.save_all(bank) then
    S.phase = "idle"; release(); S.artist, S.title = nil, nil
    say("'" .. name .. "' is saved. Press APPLY to use it on your mix.", "'" .. name .. "' elmentve. Az APPLY gombbal teheted a mixedre.")
  end
end

-- ---------------------------------------------------------------- the three inserts on the master
function S.fx(key)
  local E = S.E
  for _, e in ipairs(E.M.ins_list(reaper.GetMasterTrack(0)) or {}) do if e.name == S.FX[key] then return e.addr, e.enabled, e end end
end
function S.has() return (S.fx("tone") or S.fx("glue") or S.fx("width")) ~= nil end
function S.on()
  for _, k in ipairs({ "tone", "glue", "width" }) do local a, en = S.fx(k); if a and en then return true end end
  return false
end
function S.enable(on)
  local mt = reaper.GetMasterTrack(0)
  for _, k in ipairs({ "tone", "glue", "width" }) do local a = S.fx(k); if a then reaper.TrackFX_SetEnabled(mt, a, on) end end
end
local function take_out()
  local mt = reaper.GetMasterTrack(0)
  for _, k in ipairs({ "tone", "glue", "width" }) do
    local n = 0
    while n < 8 do local a = S.fx(k); if not a then break end reaper.TrackFX_Delete(mt, a); n = n + 1 end
  end
end
function S.remove()
  reaper.Undo_BeginBlock()
  take_out()
  reaper.SetProjExtState(0, "Console", "song_sound", "")
  reaper.Undo_EndBlock("Console: song preset removed", -1)
  S.cur_c = nil
  say("Removed – the master is as it was before.", "Eltávolítva – a master olyan, mint előtte volt.")
end
local function add(key, file)
  local M, mt = S.E.M, reaper.GetMasterTrack(0)
  local before = {}
  for _, e in ipairs(M.ins_list(mt) or {}) do before[reaper.TrackFX_GetFXGUID(mt, e.addr) or ""] = true end
  M.ins_add(mt, { name = file:find("%.jsfx") and "JS:" .. file or file, short = S.FX[key] })
  for _, e in ipairs(M.ins_list(mt) or {}) do
    if not before[reaper.TrackFX_GetFXGUID(mt, e.addr) or ""] then
      reaper.TrackFX_SetNamedConfigParm(mt, e.addr, "renamed_name", S.FX[key])
      return S.fx(key)
    end
  end
end
-- what is applied in this project: name, strength %, width at 100 %, density dB, peak level at the inserts, level change at 25 / 50 / 75 / 100 %
function S.cur()
  local _, v = reaper.GetProjExtState(0, "Console", "song_sound")
  if S.cur_c and S.cur_c.raw == v then return S.cur_c end
  local t = {}
  for x in (v .. "\t"):gmatch("(.-)\t") do t[#t + 1] = x end
  S.cur_c = { raw = v, name = t[1] ~= "" and t[1] or nil, k = tonumber(t[2]) or 50, width = tonumber(t[3]) or 100, dense = tonumber(t[4]) or 0,
    peak = tonumber(t[5]) or 0, lv = { [25] = tonumber(t[6]) or 0, [50] = tonumber(t[7]) or 0, [75] = tonumber(t[8]) or 0, [100] = tonumber(t[9]) or 0 } }
  return S.cur_c
end
local function store(c)
  reaper.SetProjExtState(0, "Console", "song_sound", table.concat({ (c.name:gsub("\t", " ")), c.k, string.format("%.1f", c.width),
    string.format("%.2f", c.dense), string.format("%.2f", c.peak), string.format("%.2f", c.lv[25]), string.format("%.2f", c.lv[50]),
    string.format("%.2f", c.lv[75]), string.format("%.2f", c.lv[100]) }, "\t"))
  S.cur_c = nil
end
local function set_strength(c, old)                    -- old = the strength the tone curve stands at now (nil = it was just written at c.k)
  local mt, k = reaper.GetMasterTrack(0), c.k / 100
  local a = S.fx("tone")
  if a and S.E.EQS then
    if old and not S.E.EQS.scale(mt, a, c.k / math.max(1, old)) then return false end
    S.E.EQS.out(mt, a, clamp(-c.lv[c.k], -6, 6))
  end
  a = S.fx("width")
  if a then reaper.TrackFX_SetParam(mt, a, 4, 100 + (c.width - 100) * k) end
  a = S.fx("glue")
  if a then S.E.M.L.set_named(mt, a, "^thresh", clamp(c.peak - 2 * c.dense * k, -60, 0), "ReaComp") end      -- 2:1 → the peaks come down by dense × k
end
function S.strength(k)
  local c = S.cur()
  if not c.name then return end
  reaper.Undo_BeginBlock()
  local old = c.k
  c.k = k
  if set_strength(c, old) == false then
    S.cur_c = nil
    say("The bands of Song Tone could not be changed: press REMOVE, then APPLY again.", "A Song Tone sávjait nem sikerült átállítani: nyomd meg a LEVÉTEL, majd újra az ALKALMAZ gombot.", true)
  else store(c) end
  reaper.Undo_EndBlock("Console: song preset strength " .. k .. " %", -1)
end
-- APPLY: the mix is measured without the song inserts; when there is no measurement yet, the user plays 10 s first
function S.apply(p)
  local R = S.E.REF
  if S.phase == "song" then S.cancel(true) end
  if not R.ensure_mix_meter() then return end
  S.want, S.phase, S.t0, S.msg = p, "mix", reaper.time_precise(), nil
  S.was_on = S.was_on or S.on()
  if S.on() then S.enable(false); R.reset(0); S.fresh = true elseif S.has() then R.reset(0); S.fresh = true else S.fresh = false end
  S.tick()
end
function S.mix_secs()
  if S.fresh and reaper.time_precise() - S.t0 < 0.7 then return 0 end
  return math.max(0, S.E.REF.raw(0, 4) or 0)
end
local function finish(p)
  local E = S.E
  local R, M, mt = E.REF, E.M, reaper.GetMasterTrack(0)
  local mix = { spec = {}, I = R.raw(0, 3), TP = R.raw(0, 5), width = R.raw(0, 10) }
  for b = 1, 31 do mix.spec[b] = R.raw(0, 59 + b) end
  if not (mix.I and mix.I > -60) then return end
  local mv = S.moves(p, mix)
  -- the meter sits behind the limiter, the inserts in front of it: take its gain and the trim off the peak level
  local gain = M.get_trim(mt) or 0
  local fx = M.find_ctrl(mt)
  if fx >= 0 and reaper.TrackFX_GetParam(mt, fx, M.S.l_in - 1) > 0.5 then gain = gain - reaper.TrackFX_GetParam(mt, fx, M.S.l_thr - 1) end
  local c = { name = p.name, k = S.cur().name and S.cur().k or 50, width = mv.width, dense = mv.dense, peak = clamp(mix.TP - gain, -40, 0), lv = {} }
  for _, k in ipairs({ 25, 50, 75, 100 }) do c.lv[k] = S.level_change(mix.spec, mv.gains, k / 100) end
  reaper.Undo_BeginBlock()
  take_out()
  local a = add("tone", E.EQS and E.EQS.REA or "ReaEQ (Cockos)")
  if a then E.EQS.tone(mt, a, mv.gains, c.k, 0) end
  if mv.dense > 0 then
    a = add("glue", "ReaComp (Cockos)")
    if a then
      local L = M.L
      for _, d in ipairs({ { "^ratio", 2 }, { "^attack", 20 }, { "^release", 200 }, { "^knee", 6 }, { "^pre%-comp", 0 }, { "^wet", 0 }, { "hi.*pass", 90 } }) do L.set_named(mt, a, d[1], d[2], "ReaComp") end
    end
  end
  local ok = S.fx("tone") ~= nil
  if ok then set_strength(c); store(c) end
  reaper.Undo_EndBlock("Console: song preset – " .. p.name, -1)
  S.phase, S.want, S.was_on = "idle", nil, nil
  if not ok then say("The master modules were not found – run the installer again.", "A master moduljai nem találhatók – futtasd újra a telepítőt.", true) return end
  say(string.format("%s: tone%s. Loudness is not changed (song %.1f, your mix %.1f LUFS).", p.name, mv.dense > 0 and " + density" or "",
      p.I, mix.I),
    string.format("%s: hangszín%s. A hangerő nem változik (dal: %.1f, a mixed: %.1f LUFS).", p.name, mv.dense > 0 and " + sűrűség" or "",
      p.I, mix.I))
end
function S.tick()
  if S.phase == "idle" then return end
  local R, now = S.E.REF, reaper.time_precise()
  if S.phase == "mix" then
    if S.mix_secs() >= S.MIN then finish(S.want) end
    return
  end
  if not S.own then      -- the studio's own measurement is read; it may have been switched off meanwhile
    if (S.shared == "a" and not R.lis_on) or (S.shared == "b" and not R.B_lis()) then S.cancel(true) end
    return
  end
  if R.B_lis() then      -- the reference studio needs the unit: it goes first
    S.own = false; S.phase = "idle"; S.d = nil
    say("Stopped: the reference studio took over the Listener.", "Leállt: a referencia-stúdió átvette a Listenert.", true)
    return
  end
  if now - (S.rt or 0) >= 0.2 then
    S.rt = now
    local d = R.lis_read(R.LDIR .. "/listener_meas_b.txt")
    if d and d.alive and os.time() - d.alive < 3 and now - S.t0 > 1 then S.d = d; S.alive = now; S.relaunch = 0 end
    if not R.lis_on then R.np_tick() end
  end
  if now - (S.wt or 0) > 1 then S.wt = now; R.lis_write() end
  if now - math.max(S.t0, S.alive or 0, S.rel_t or 0) > 5 then
    S.rel_t = now; S.relaunch = (S.relaunch or 0) + 1
    if S.relaunch <= 3 then R.lis_launch()
    elseif not S.warn then
      say("Console Listener does not answer: allow it in System Settings > Privacy & Security > Screen & System Audio Recording.",
        "A Console Listener nem válaszol: engedélyezd itt: Rendszerbeállítások > Adatvédelem és biztonság > Képernyő- és rendszerhang-felvétel.", true)
    end
  end
end
function S.quit() if S.phase == "song" then S.phase = "idle"; release() end end
-- what plays in the Listener right now (to see whether it is the right song)
function S.hears()
  local n = S.src and S.E.REF.np[S.src]
  return n and S.E.REF.np_name(S.src) or nil
end
return S
