-- selftest_lib.lua  –  IYLAV AUDIO Extension self-test (run by the engine on request)
-- Request: ~/Reaper/Console/selftest_request.txt (any content). When playback is stopped the engine runs the tests on a
-- temporary track (removed again – one undo step) and writes ~/Reaper/Console/selftest_log.txt:
--   1. package: VERSION, every Lua file compiles (syntax only – nothing is executed)
--   2. own JSFX: the copy in REAPER's Effects folder matches the package, the plug-in loads, and its hidden
--      "selftest" slider was set to 1 by @init (a JSFX with a compile error never runs @init)
--   3. third-party mappings: every installed plug-in of the registry that has a parameter map is loaded once and
--      every mapped parameter name is looked up (a changed plug-in version shows up here)
--   4. master chain of the open project: Master Channel, the module container and its modules (information)
local T = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""

local function readf(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function lname(tr, fx, p) local _, n = reaper.TrackFX_GetParamName(tr, fx, p, ""); return (n or ""):lower() end

function T.run(out_path)
  local log, pass, fail, warn = {}, 0, 0, 0
  local function ok(t) pass = pass + 1; log[#log + 1] = "  ok    " .. t end
  local function bad(t) fail = fail + 1; log[#log + 1] = "  FAIL  " .. t end
  local function note(t) warn = warn + 1; log[#log + 1] = "  note  " .. t end
  local function h(t) log[#log + 1] = ""; log[#log + 1] = "== " .. t end
  local ver = (readf(dir .. "VERSION") or "?"):gsub("%s", "")
  log[#log + 1] = "IYLAV AUDIO Extension self-test   " .. os.date("%Y-%m-%d %H:%M:%S") .. "   version " .. ver
    .. "   REAPER " .. (reaper.GetAppVersion() or "?")

  -- 1. package
  h("1. Package – Lua files compile")
  local i = 0
  while true do
    local fn = reaper.EnumerateFiles(dir, i); if not fn then break end
    if fn:match("%.lua$") then
      local src = readf(dir .. fn)
      local f, err = load(src or "", "@" .. fn)
      if f then ok(fn) else bad(fn .. ": " .. tostring(err)) end
    end
    i = i + 1
  end

  -- temporary track for loading plug-ins
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local idx = reaper.CountTracks(0)
  reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
  reaper.InsertTrackAtIndex(idx, false)
  local tr = reaper.GetTrack(0, idx)
  reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "IYLAV self-test (temporary)", true)
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:FlowSelftestT", tostring(reaper.time_precise()), true)

  -- 2. own JSFX
  h("2. Own JSFX – installed copy, loading, @init ran")
  local fxdir = reaper.GetResourcePath() .. "/Effects/"
  i = 0
  local jsfx = {}
  while true do
    local fn = reaper.EnumerateFiles(dir, i); if not fn then break end
    if fn:match("%.jsfx$") then jsfx[#jsfx + 1] = fn end
    i = i + 1
  end
  table.sort(jsfx)
  T.pending = {}
  for _, fn in ipairs(jsfx) do
    local pkg, inst = readf(dir .. fn), readf(fxdir .. fn)
    if not inst then bad(fn .. ": not in REAPER's Effects folder (run the installer / restart REAPER)")
    elseif inst ~= pkg then note(fn .. ": the Effects copy differs from the package (restart REAPER to install the new one)") end
    local fx = reaper.TrackFX_AddByName(tr, "JS:" .. fn, false, -1)
    if fx < 0 then bad(fn .. ": does not load")
    else
      local n, mark = reaper.TrackFX_GetNumParams(tr, fx), nil
      for p = 0, n - 1 do if lname(tr, fx, p) == "selftest" then mark = p break end end
      if n <= 3 then bad(fn .. ": REAPER gives only an empty placeholder – the plug-in does not load")
      elseif not mark then note(fn .. ": loads (" .. n .. " parameters) – no self-test marker")
      else T.pending[#T.pending + 1] = { fn = fn, guid = reaper.TrackFX_GetFXGUID(tr, fx), mark = mark, n = n } end
    end
  end
  -- canary: a deliberately broken JSFX (scientific notation – the error Guitar to MIDI once had). The test must see
  -- that its code does not run; if it cannot, the self-test itself is not trustworthy.
  local cf = io.open(fxdir .. "Flow_SelftestCanary.jsfx", "w")
  if cf then
    cf:write("desc:IYLAV – self-test canary (deliberately broken, removed after the test)\n",
      "slider64:0<0,1,1>-selftest\n\n@init\nslider64 = 1; sliderchange(slider64);\nx = 1e-9;\n\n@sample\nspl0 = spl0;\n")
    cf:close()
    local fx = reaper.TrackFX_AddByName(tr, "JS:Flow_SelftestCanary.jsfx", false, -1)
    if fx >= 0 then
      local mark
      for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do if lname(tr, fx, p) == "selftest" then mark = p break end end
      T.pending[#T.pending + 1] = { fn = "canary (a deliberately broken JSFX)", guid = reaper.TrackFX_GetFXGUID(tr, fx), mark = mark or 0, n = 0, canary = true }
    else note("canary: the broken test JSFX did not load at all (cannot check compile-error detection)") end
    T.canary_path = fxdir .. "Flow_SelftestCanary.jsfx"
  end
  log[#log + 1] = "  (the JSFX results follow at the end – their code runs on the audio thread a moment later)"

  -- 2b. REAPER's own plug-ins behind the strips, buses and master (1.101.473): every control the Console sets is there, takes a value
  -- and shows it back
  h("2b. REAPER's plug-ins behind the Console")
  local okL, L = pcall(dofile, dir .. "channel_strip_lib.lua")
  if not okL then bad("channel_strip_lib.lua: " .. tostring(L)) else
    local function try(key, names, tests)
      local fx = -1
      for _, n in ipairs(names) do fx = reaper.TrackFX_AddByName(tr, n, false, -1); if fx >= 0 then break end end
      if fx < 0 then bad(names[1] .. ": does not load") return end
      if key then if L.setup_rea(tr, fx, key) == false then bad(names[1] .. " (" .. key .. "): could not be set up") end end
      local miss = {}
      for _, d in ipairs(tests) do
        local p = type(d[1]) == "number" and d[1] or L.param(tr, fx, d[1])
        if not p then miss[#miss + 1] = tostring(d[1]) .. " not found"
        elseif d[2] then
          L.set_value(tr, fx, p, d[2])
          local x = L.shown(tr, fx, p)
          if not x or math.abs(x - d[2]) > math.max(0.11, math.abs(d[2]) * 0.02) then miss[#miss + 1] = tostring(d[1]) .. " set " .. d[2] .. ", shows " .. tostring(x) end
        end
      end
      if #miss == 0 then ok(names[1] .. (key and " (" .. key .. ")" or "") .. ": " .. #tests .. " controls set and read back") else
        bad(names[1] .. (key and " (" .. key .. ")" or "") .. ": " .. table.concat(miss, "; "))
        local l = {}
        for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do local _, s = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, ""); l[#l + 1] = lname(tr, fx, p) .. "=" .. (s or "") end
        log[#log + 1] = "        " .. table.concat(l, " | ")
      end
    end
    local O = L.OWN
    try("flt", O.flt.names, { { 0, 90 }, { 9, 15000 } })
    try("eq", O.eq.names, { { 0, 160 }, { 1, -2.5 }, { 3, 400 }, { 4, 3 }, { 5, 1.5 }, { 9, 10000 }, { 10, 1.5 } })
    try("gate", O.gate.names, { { "^thresh", -45 }, { "^attack", 3 }, { "^hold", 60 }, { "^release", 150 }, { "^dry", -25 }, { "^wet", 0 } })
    try("comp", O.comp.names, { { "^thresh", -32.9 }, { "^ratio", 4 }, { "^attack", 10 }, { "^release", 150 }, { "^knee", 2 }, { "^wet", 6 }, { "^dry", -6 }, { "hi.*pass", 100 }, { "auto.*rel" }, { "^pre%-comp", 0 } })
    try("ds", O.ds.names, { { "^3%-band top", 6500 }, { "^4%-thresh", -26 }, { "^4%-ratio", 6 }, { "^1%-ratio", 1 }, { "^4%-attack", 1 }, { "^4%-release", 60 }, { "^4%-make up" }, { "^4%-gain", 0 } })
    try(nil, { "ReaLimit (Cockos)", "ReaLimit" }, { { "^thresh", -4 }, { "ceil", -1 }, { "^release", 100 } })
    try(nil, { "ReaVerbate (Cockos)", "ReaVerbate" }, { { "^wet" }, { "^dry" }, { "room" }, { "damp" }, { "width" }, { "delay" }, { "lo.*pass" }, { "hi.*pass" } })
    try(nil, { "ReaDelay (Cockos)", "ReaDelay" }, { { "^wet" }, { "^dry" }, { "length.*time" }, { "length.*mus" }, { "feedback" }, { "lo.*pass" }, { "hi.*pass" }, { "width" } })
    -- 2c. IYLAV's own window for them (1.101.475): every parameter has a control; what a knob sets, the plug-in shows
    h("2c. IYLAV's plug-in window – every parameter of REAPER's plug-ins")
    local okU, U = pcall(dofile, dir .. "rea_ui_lib.lua")
    if not okU then bad("rea_ui_lib.lua: " .. tostring(U)) else
      U.init(L)
      for _, kind in ipairs(U.KINDS) do
        local fx = -1
        for _, n in ipairs({ U.TITLE[kind] .. " (Cockos)", U.TITLE[kind] }) do if fx < 0 then fx = reaper.TrackFX_AddByName(tr, n, false, -1) end end
        local m = fx >= 0 and U.model(tr, fx)
        if not m then bad(U.TITLE[kind] .. ": no window for it (" .. fx .. ")") else
          local miss, other, n = {}, {}, 0
          for _, it in ipairs(m.list) do
            U.read(tr, fx, it)
            if not it.known then other[#other + 1] = it.name .. "=" .. it.text
            elseif it.scale == "choice" then
              for _, d in ipairs(U.DET) do
                U.set_choice(tr, fx, it, d[1]); U.read(tr, fx, it)
                if math.floor((it.v or -1) + 0.5) ~= d[1] then miss[#miss + 1] = it.name .. " set " .. d[1] .. " (" .. d[2] .. "), shows " .. tostring(it.text) end
              end
              U.set_choice(tr, fx, it, 0); n = n + 1
            elseif it.scale ~= "key" and it.lo then
              local want = U.value(it, 0.6)
              U.set(tr, fx, it, want); U.read(tr, fx, it); n = n + 1
              if not it.v or math.abs(it.v - want) > math.max(it.hi - it.lo > 10 and 0.6 or 0.06, math.abs(want) * 0.03) then
                miss[#miss + 1] = string.format("%s set %.2f, shows %s", it.name, want, tostring(it.text)) end
            end
          end
          if #miss == 0 then ok(U.TITLE[kind] .. ": " .. #m.list .. " of " .. m.n .. " parameters in the window, " .. n .. " knobs set and read back")
          else bad(U.TITLE[kind] .. ": " .. table.concat(miss, "; ")) end
          if kind == "reaeq" then                       -- + BAND and × (ReaEQ's own state)
            local m2 = U.model(tr, fx); local n0 = #m2.bands
            local a = U.eq_add(tr, fx, m2, 1234, 3)
            local m3 = U.model(tr, fx); local b = m3.bands[n0 + 1]
            if b then U.read(tr, fx, b.FREQ); U.read(tr, fx, b.GAIN) end
            local good = a and b and math.abs((b.FREQ.v or 0) - 1234) < 15 and math.abs((b.GAIN.v or 0) - 3) < 0.2
            local r = good and U.eq_remove(tr, fx, m3, n0 + 1)
            if good and r then ok("ReaEQ: a band added and taken out again") else
              local _, ch = reaper.TrackFX_GetNamedConfigParm(tr, fx, "vst_chunk")
              bad("ReaEQ: + BAND does not work (added " .. tostring(a) .. ", removed " .. tostring(r) .. ")"); log[#log + 1] = "        state: " .. tostring(ch):sub(1, 700)
            end
          end
          if #other > 0 then log[#log + 1] = "        under MORE / unnamed: " .. table.concat(other, " | ") end
        end
      end
    end
  end

  -- 3. third-party mappings
  h("3. Registry plug-ins – mapped parameter names")
  local okR, R = pcall(dofile, dir .. "plugin_registry.lua")
  if not okR then bad("plugin_registry.lua: " .. tostring(R)) else
    local installed = {}
    if reaper.EnumInstalledFX then
      local k = 0
      while true do
        local okE, name, ident = reaper.EnumInstalledFX(k)
        if not okE then break end
        if not (name or ""):match("^AU") and not (name or ""):match("^CLAP") then installed[#installed + 1] = { name = name, ident = ident } end
        k = k + 1
      end
    end
    local done = {}
    for _, e in ipairs(R.LIST) do
      if e.map then
        local hit
        for _, it in ipairs(installed) do if R.match(it.name, e.words) then hit = it break end end
        if not hit then log[#log + 1] = "  -     " .. e.label .. ": not installed"
        elseif not done[hit.name] then
          done[hit.name] = true
          local fx = reaper.TrackFX_AddByName(tr, hit.name, false, -1)
          if fx < 0 then bad(e.label .. ": does not load")
          else
            local names = {}
            for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do names[#names + 1] = lname(tr, fx, p) end
            local miss, total = {}, 0
            for place, list in pairs(e.map) do
              if type(list) == "table" then
                for _, k in ipairs(list) do
                  if type(k) == "table" and type(k[2]) == "string" then
                    total = total + 1
                    local found = false
                    for _, n in ipairs(names) do if n:find(k[2]) then found = true break end end
                    if not found then miss[#miss + 1] = place .. ":" .. k[1] end
                  end
                end
              end
            end
            if #miss == 0 then ok(e.label .. " (" .. total .. " mapped controls)")
            else bad(e.label .. ": not found – " .. table.concat(miss, ", ")) end
            reaper.TrackFX_Delete(tr, fx)
          end
        end
      end
    end
  end

  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: self-test (1/2)", -1)

  -- 4. master chain (information)
  h("4. Master chain of the open project")
  local okM, M = pcall(dofile, dir .. "master_channel_lib.lua")
  if okM then
    local mt = reaper.GetMasterTrack(0)
    local c = M.find_ctrl and M.find_ctrl(mt) or -1
    if c < 0 then note("no Master Channel on this project's master") else
      ok("Master Channel present")
      local L = dofile(dir .. "channel_strip_lib.lua")
      local cont = L.find_top(mt, M.CONT)
      if cont < 0 then note("no '" .. M.CONT .. "' container (older chain)") else
        ok("module container present")
        for _, n in ipairs(M.ORDER) do
          if L.child_index(mt, cont, n) >= 0 then ok(n) else note(n .. ": not loaded (optional or added on first use)") end
        end
      end
    end
  else bad("master_channel_lib.lua: " .. tostring(M)) end

  T.S = { log = log, pass = pass, fail = fail, warn = warn, out = out_path, tr = tr, t0 = reaper.time_precise(), phase = 1 }
end

-- called by the engine every cycle until it returns true: reads the JSFX markers once the audio thread has run them.
-- If nothing ran after 1.5 s (REAPER does not run FX on a stopped, unarmed track), the temporary track is armed with
-- input monitoring for a moment (the latency bypass of the master is paused meanwhile) and checked again.
function T.step()
  local S = T.S
  if not S then return true end
  local now = reaper.time_precise()
  if now - S.t0 < 1.5 then return false end
  local tr = S.tr
  if not reaper.ValidatePtr(tr, "MediaTrack*") then S.phase = 9 end
  local function read()
    local ran = 0
    for _, e in ipairs(T.pending) do
      e.ok = false
      for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
        if reaper.TrackFX_GetFXGUID(tr, i) == e.guid then e.ok = (reaper.TrackFX_GetParam(tr, i, e.mark)) > 0.5 break end
      end
      if e.ok then ran = ran + 1 end
    end
    return ran
  end
  if S.phase == 1 then
    local real = 0; for _, e in ipairs(T.pending) do if not e.canary then real = real + 1 end end
    if read() < real then                      -- not all seen yet: let REAPER run the track (armed, monitored)
      S.rb = reaper.GetExtState("Console", "rec_bypass")
      reaper.SetExtState("Console", "rec_bypass", "0", false)
      reaper.SetMediaTrackInfo_Value(tr, "I_RECINPUT", 1024)          -- stereo input 1/2 (signal is not needed)
      reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 1)
      reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 1)
      S.armed = true; S.phase = 2; S.t0 = now
      return false
    end
    S.phase = 3
  elseif S.phase == 2 then
    -- the first run after an update compiles ~30 JSFX: give the slow ones up to 2 more chances (1.5 s each)
    local real = 0; for _, e in ipairs(T.pending) do if not e.canary then real = real + 1 end end
    S.extra = (S.extra or 0) + 1
    if read() < real and S.extra <= 2 then S.t0 = now; return false end
    S.phase = 3
  end
  local log = S.log
  local ran = S.phase == 9 and 0 or read()
  log[#log + 1] = ""
  log[#log + 1] = "== 2b. Own JSFX – did the code run?" .. (S.armed and "  (checked with the temporary track armed)" or "")
  for _, e in ipairs(T.pending) do
    if e.canary then
      if ran == 0 then S.warn = S.warn + 1; log[#log + 1] = "  note  " .. e.fn .. ": not checked (nothing ran)"
      elseif e.ok then S.fail = S.fail + 1; log[#log + 1] = "  FAIL  " .. e.fn .. ": reported as running – the self-test cannot detect compile errors"
      else S.pass = S.pass + 1; log[#log + 1] = "  ok    " .. e.fn .. ": correctly detected as broken" end
    elseif e.ok then S.pass = S.pass + 1; log[#log + 1] = "  ok    " .. e.fn .. " (" .. e.n .. " parameters)"
    elseif ran == 0 then S.warn = S.warn + 1; log[#log + 1] = "  note  " .. e.fn .. ": could not be verified (REAPER did not run the test track)"
    else S.fail = S.fail + 1; log[#log + 1] = "  FAIL  " .. e.fn .. ": loads, but its code did not run – probably a compile error (open it in REAPER to see the line)" end
  end
  if S.armed and reaper.ValidatePtr(tr, "MediaTrack*") then
    reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 0)
    reaper.SetExtState("Console", "rec_bypass", S.rb or "", false)
  end
  if reaper.ValidatePtr(tr, "MediaTrack*") then
    reaper.Undo_BeginBlock()
    reaper.SetExtState("Console", "tcp_ok", tostring(reaper.time_precise()), false)
    reaper.DeleteTrack(tr)
    reaper.Undo_EndBlock("Console: self-test (2/2)", -1)
  end
  if T.canary_path then os.remove(T.canary_path); T.canary_path = nil end
  -- did the running engine meet an error since REAPER / the update started it?
  local ee = reaper.GetExtState("Console", "err_engine")
  log[#log + 1] = ""
  log[#log + 1] = "== The engine of this session"
  if ee == "" then S.pass = S.pass + 1; log[#log + 1] = "  ok    no error"
  else S.fail = S.fail + 1; log[#log + 1] = "  FAIL  " .. ee end
  log[#log + 1] = ""
  log[#log + 1] = string.format("SUMMARY: %d ok, %d failed, %d notes", S.pass, S.fail, S.warn)
  local f = io.open(S.out, "w"); if f then f:write(table.concat(log, "\n"), "\n"); f:close() end
  T.result = { S.pass, S.fail, S.warn }
  T.S = nil
  return true
end

return T
