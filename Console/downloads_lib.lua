-- downloads_lib.lua – everything IYLAV can fetch from the internet, in one list (window: "IYLAV - Downloads.lua"). Each item is fetched by the
-- same script as from its own window (sampler, stem separation, manual), one after the other; nothing starts without a click.
-- Q = L.new(dir): Q.items { id, en, hu, size (bytes), note, state }, Q.start(ids), Q.step(now) -> changed, Q.stop(), Q.busy(), Q.total(ids)
local L = {}
L.suite = false      -- Amp Suite in the list: off until its installer is on iylavaudio.com (then true, and its lines in INFO and the guides back)
function L.new(dir)
  local r = reaper
  local D, A = dofile(dir .. "drum_sampler_lib.lua"), dofile(dir .. "ai_lib.lua")
  local MAN = dofile(dir .. "manual_lib.lua")(dir, function(s) return s end, false)
  local DATA = r.GetResourcePath() .. "/Data/TheFlow/"
  local Q = { queue = {} }
  local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
  local function size(p) local f = io.open(p, "rb"); if not f then return 0 end local n = f:seek("end") or 0; f:close(); return n end
  -- a script runs from a copy: an update may replace the file in IYLAV's folder while a long download is going on
  local function run_copy(name, args)
    local tmp = os.getenv("TMPDIR") or "/tmp/"; if not tmp:match("/$") then tmp = tmp .. "/" end
    local s, to = read(dir .. name), tmp .. "iylav_dl_" .. name
    local f = s and io.open(to, "wb"); if f then f:write(s); f:close() else to = dir .. name end
    r.ExecProcess('/bin/sh "' .. to .. '" ' .. args, -1)
  end
  local arm = (r.GetAppVersion() or ""):find("arm64", 1, true) ~= nil
  local mac = (r.GetOS() or ""):find("OSX") ~= nil or (r.GetOS() or ""):find("mac") ~= nil

  -- a sample set of the Drum Sampler, Keys or Bass (drumkit_download.sh)
  local function kit(id, k, bytes, en, hu, note_en, note_hu)
    local K = D.KITS[k] or D.XKITS[k]
    return { id = id, size = bytes, en = en, hu = hu, note_en = note_en, note_hu = note_hu, need = true,
      have = function() return D.kit_ok(k) and not D.kit_old(k) end,
      busy = function()
        if not D.downloading(k) then return false end
        local m = DATA .. "downloading_" .. K.dir .. ".txt"                 -- left over from a Mac that was switched off meanwhile?
        local t = (read(m) or ""):match("\nfolder=([^\n]+)")
        local f = t and io.open(t, "r"); if f then f:close() elseif t then os.remove(m); return false end
        return true
      end,
      start = function() os.remove(DATA .. "download_error_" .. K.dir .. ".txt"); D.download(false, k) end,
      got = function()
        local t = (read(DATA .. "downloading_" .. K.dir .. ".txt") or ""):match("\nfolder=([^\n]+)")
        return t and size(t .. "/kit.tar.xz") + size(t .. "/part") or 0
      end,
      poll = function(t)                                     -- nil = goes on
        if D.kit_ok(k) and not D.kit_old(k) and not D.downloading(k) then return "ok" end
        local e = read(DATA .. "download_error_" .. K.dir .. ".txt"); if e then return "error", (e:gsub("%s+$", "")) end
        if t > 6 and not D.downloading(k) then return "error", "no answer" end
      end }
  end
  local SUITE = DATA .. "AmpSuite/"
  local function suite_there()
    for _, root in ipairs({ "/Library/Audio/Plug-Ins/VST3", (os.getenv("HOME") or "") .. "/Library/Audio/Plug-Ins/VST3" }) do
      r.EnumerateSubdirectories(root, -1)
      local i = 0
      while true do
        local s = r.EnumerateSubdirectories(root, i); if not s then break end
        if s:lower():find("amp suite", 1, true) then return true end
        i = i + 1
      end
    end
    return false
  end
  local stem_out = DATA .. "stem_download.txt"
  Q.items = {
    kit("drums", 0, 444157980, "Drum Sampler – DRS Kit", "Drum Sampler – DRS Kit", "Acoustic drum kit, 13 microphones. Needed for the Drum Sampler and Backing Track.",
      "Akusztikus dobfelszerelés, 13 mikrofonnal. A Drum Samplerhez és a Backing Trackhez kell."),
    kit("keys", 20, 134580360, "Keys – grand piano and electric piano", "Keys – zongora és elektromos zongora", "The organ and the clav work without a download.",
      "Az orgona és a clav letöltés nélkül is szól."),
    kit("bass", 21, 80675148, "Bass – DARK", "Bass – DARK", "Five-string bass guitar.", "Öthúros basszusgitár."),
    kit("growl", 22, 48633112, "Bass – GROWL", "Bass – GROWL", "Four-string bass guitar, open and growling.", "Négyhúros basszusgitár, nyitott, morgó hanggal."),
    { id = "suite", size = 0, en = "IYLAV AUDIO – Amp Suite", hu = "IYLAV AUDIO – Amp Suite", again = true,
      note_en = "Guitar amp: VST3, Audio Unit and app. A separate free program with its own licence; its installer opens.",
      note_hu = "Gitárerősítő (VST3, Audio Unit, alkalmazás). Külön ingyenes program, saját licenccel és telepítővel.",
      off = not arm and { "Needs a Mac with Apple Silicon and REAPER for Apple Silicon.", "Apple Silicon Mac és Apple Silicon-os REAPER kell hozzá." } or nil,
      have = suite_there, busy = function() return false end,
      start = function()
        r.RecursiveCreateDirectory(SUITE, 0); os.remove(SUITE .. "status.txt"); os.remove(SUITE .. "size.txt")
        run_copy("suite_download.sh", '"' .. SUITE:sub(1, -2) .. '"')
      end,
      got = function(it) it.size = tonumber(read(SUITE .. "size.txt") or "") or it.size; return size(SUITE .. "suite.zip.part") end,
      poll = function(t)
        local s = read(SUITE .. "status.txt")
        if s then if s:match("^ok") then return "opened" end return "error", s:match("^error (%w+)") or "?" end
        if t > 3700 then return "error", "no answer" end
      end },
    { id = "manual", size = 29000000, en = "REAPER User Guide", hu = "REAPER kézikönyv", note_en = "For the search in the IYLAV Agent. From reaper.fm, © Geoffrey Francis; English.",
      note_hu = "Az IYLAV Agent keresőjéhez. A reaper.fm-ről, © Geoffrey Francis; angol nyelvű.",
      have = MAN.ready, busy = function() return false end, start = MAN.fetch, resume = function() MAN.busy = r.time_precise() end, got = function() return size(MAN.out .. "/new/guide.pdf") end,
      poll = function() MAN.tick(); if not MAN.busy then if MAN.msg == "ok" or MAN.msg == "same" then return "ok" end return "error", (tostring(MAN.msg):gsub("^error ", "")) end end },
    { id = "stem", size = 54884136, en = "Stem separation model (HTDemucs 6s)", hu = "Sávszétválasztó modell (HTDemucs 6s)", note_en = "Not part of IYLAV, no clear licence: you are asked first. From the author's page.",
      note_hu = "Nem az IYLAV része, a licence nem egyértelmű: előbb megkérdezünk. A szerző oldaláról.",
      have = A.stem_ready, busy = function() return false end, ask = A.stem_note,
      start = function()
        r.RecursiveCreateDirectory(DATA, 0); os.remove(stem_out)
        if not A.has_stem_model() then run_copy("updater.sh", 'models "' .. stem_out .. '"') end      -- (there already: only the licence note was missing)
      end,
      got = function() return size(stem_out .. ".part") end,
      poll = function(t)
        if A.has_stem_model() then return "ok" end                       -- it was there, only the licence note was missing
        local s = read(stem_out)
        if s then
          os.remove(stem_out)
          if not s:match("ok=1") then return "error", s:match("error=([^\n]+)") or "?" end
          local ok, e = A.build_stem_model(); if ok then return "ok" end
          return "error", tostring(e)
        end
        if t > 1900 then return "error", "no answer" end
      end },
  }
  if not L.suite then for i = #Q.items, 1, -1 do if Q.items[i].id == "suite" then table.remove(Q.items, i) end end end
  if not mac then for _, it in ipairs(Q.items) do it.off = it.off or { "Works on macOS only.", "Csak macOS-en működik." } end end
  local by = {}; for _, it in ipairs(Q.items) do by[it.id] = it end
  Q.by = by
  local seen = -9
  function Q.look(now, force)                               -- what is on this Mac (the disk is asked every 2 s at most)
    if not force and now - seen < 2 then return false end
    seen = now; local ch = false
    for _, it in ipairs(Q.items) do
      local h, b = it.have() and true or false, it.busy() and true or false
      if h ~= it.here or b ~= it.away then it.here, it.away = h, b; ch = true end
    end
    return ch
  end
  function Q.wanted(it) return not it.off and (not it.here or it.again) and not it.away and it.state ~= "wait" and it.state ~= "run" end
  function Q.busy() return Q.now ~= nil or #Q.queue > 0 end
  -- what runs and what waits is kept until REAPER quits: the window can be closed and opened again meanwhile
  local function keep()
    local t = {}; for i, it in ipairs(Q.queue) do t[i] = it.id end
    r.SetExtState("Console", "downloads_queue", Q.busy() and (Q.now and Q.now.id or "-") .. ";" .. table.concat(t, ",") or "", false)
  end
  function Q.start(ids)
    for _, id in ipairs(ids) do
      local it = by[id]
      if it and Q.wanted(it) then
        if not it.ask or it.ask() then it.state, it.err = "wait", nil; Q.queue[#Q.queue + 1] = it end      -- (a question comes at once, so the rest runs alone)
      end
    end
    keep()
  end
  function Q.stop() for _, it in ipairs(Q.queue) do it.state = nil end Q.queue = {}; keep() end      -- the one that runs goes on to its end
  local last = 0
  function Q.step(now)
    local ch = Q.look(now)
    local it = Q.now
    if not it then
      it = table.remove(Q.queue, 1); if not it then return ch end
      Q.now, it.state, it.t0, it.part = it, "run", now, 0; it.start(); last = now; keep()
      return true
    end
    if now - last < 0.4 then return ch end
    last = now
    it.part = math.max(it.part, it.got(it))
    local s, e = it.poll(now - it.t0)
    if s then it.state, it.err, Q.now = s, e, nil; Q.look(now, true); keep() end
    return true
  end
  do                                                        -- go on with what an earlier window started
    local a, b = r.GetExtState("Console", "downloads_queue"):match("^([%w-]+);(.*)$")
    local it = a and by[a]
    if it then Q.now, it.state, it.t0, it.part = it, "run", r.time_precise(), 0; if it.resume then it.resume() end end
    for id in (b or ""):gmatch("%w+") do if by[id] then by[id].state = "wait"; Q.queue[#Q.queue + 1] = by[id] end end
  end
  Q.look(r.time_precise(), true)
  return Q
end
-- the reason of a failure in words
function L.why(e, hu)
  e = tostring(e or "")
  if e:find("internet") or e:find("^download") or e == "no answer" then return hu and "Nem sikerült letölteni. Ellenőrizd az internetkapcsolatot, és próbáld újra." or "The download did not work. Check the internet connection and try again." end
  if e:find("damaged") or e:find("checksum") or e:find("unpack") or e:find("incomplete") then return hu and "A fájl megsérült letöltés közben. Próbáld újra." or "The file was damaged on the way. Try again." end
  if e == "signature" then return hu and "A telepítő aláírása nem az IYLAV-é, ezért nem nyitottuk meg. Kérlek, jelezd." or "The installer is not signed by IYLAV, so it was not opened. Please report it." end
  if e == "unavailable" then return hu and "A telepítő most nem érhető el az iylavaudio.com oldalon. Próbáld meg később." or "The installer is not available on iylavaudio.com at the moment. Try again later." end
  if e == "intel" then return hu and "Apple Silicon Mac kell hozzá." or "It needs a Mac with Apple Silicon." end
  return (hu and "Nem sikerült: " or "It did not work: ") .. e
end
return L
