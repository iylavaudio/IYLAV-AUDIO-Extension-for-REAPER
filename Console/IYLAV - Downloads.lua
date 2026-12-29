-- IYLAV - Downloads: sample sets, IYLAV AUDIO – Amp Suite, the REAPER User Guide and the stem separation model in one list – tick what you need, or
-- take everything. The work is in downloads_lib.lua. Opened once after the first installation, later from the Console menu.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local W, L = dofile(dir .. "win_lib.lua"), dofile(dir .. "downloads_lib.lua")
local H = W.H
local Q = L.new(dir)
local pick = {}
for _, it in ipairs(Q.items) do pick[it.id] = it.need and Q.wanted(it) and not Q.busy() or false end      -- the instruments' samples are ticked; everything else is the user's choice
local closed = false
local function mb(n) return n >= 999.5e6 and string.format("%.1f GB", n / 1e9) or math.floor(n / 1e6 + 0.5) .. " MB" end
local function chosen()
  local ids, n, open = {}, 0, false
  for _, it in ipairs(Q.items) do if pick[it.id] and Q.wanted(it) then ids[#ids + 1] = it.id; n = n + it.size; open = open or it.size == 0 end end
  return ids, n, open
end
local GREEN = { 0.10, 0.36, 0.16 }
local RED = { 0.55, 0.08, 0.05 }
local X, TOP, ROW = 22, 62, 60
local function state(it)
  if it.off then return H(it.off[1], it.off[2]), nil end
  if it.state == "run" then
    if it.size > 0 and it.part >= it.size then return H("Unpacking…", "Kicsomagolás…"), nil end
    return it.size > 0 and mb(it.part) .. " / " .. mb(it.size) or H("Starting…", "Indítás…"), nil
  end
  if it.state == "wait" then return H("Waiting", "Várakozik"), nil end
  if it.state == "error" then return H("Failed", "Nem sikerült"), RED end
  if it.state == "opened" then return H("Installer opened", "Telepítő megnyitva"), GREEN end
  if it.away then return H("Downloading…", "Letöltés…"), nil end
  if it.here then return H("On this Mac", "Megvan"), GREEN end
  return it.size > 0 and mb(it.size) or H("Newest version", "Legújabb verzió"), nil
end
local function draw(U)
  for i, it in ipairs(Q.items) do
    local y = TOP + (i - 1) * ROW
    local can = Q.wanted(it)
    local tip = { H(it.en, it.hu), H(it.note_en, it.note_hu) }
    if U.key(X, y + 6, 34, 34, "", pick[it.id] and can, tip, not can) then pick[it.id] = not pick[it.id] end
    if pick[it.id] and can then      -- the tick (drawn: not every font has one)
      U.col(U.INK)
      for o = -1.4, 1.4, 0.35 do
        gfx.line(U.px(X + 9), U.py(y + 23 + o), U.px(X + 15), U.py(y + 30 + o), 1); gfx.line(U.px(X + 15), U.py(y + 30 + o), U.px(X + 26), U.py(y + 15 + o), 1)
      end
    end
    U.col(U.INK, it.off and 0.45 or 1); U.font(18, true); U.text(H(it.en, it.hu), X + 48, y + 2, 0, 430)
    local note, nc = H(it.note_en, it.note_hu), U.INK2
    if it.state == "error" then note, nc = L.why(it.err, H(false, true)), RED
    elseif it.state == "opened" then note = H("Finish it in the installer, then restart REAPER.", "Fejezd be a telepítőben, majd indítsd újra a REAPER-t.") end
    U.col(nc, it.off and 0.5 or 1); U.font(14); U.text(note, X + 48, y + 25, 0, 640)
    local s, c = state(it)
    U.col(c or U.INK); U.font(15, true); U.text(s, 540, y + 4, 2, 238)
    if it.state == "run" then
      U.well(X + 48, y + 45, 708, 7)
      local p = it.size > 0 and math.min(1, it.part / it.size) or 0
      if p > 0 then U.col(U.LCD); U.box(X + 48, y + 45, 708 * p, 7) end
    end
  end
  local y = TOP + #Q.items * ROW + 8
  local all = true
  for _, it in ipairs(Q.items) do if Q.wanted(it) and not pick[it.id] then all = false end end
  if U.key(X, y, 150, 38, all and H("NONE", "EGYIKET SEM") or H("ALL", "MINDET"), false, { H("Ticks or unticks everything that is not on this Mac yet", "Mindent kijelöl, ami még nincs meg, vagy leveszi a kijelölést") }) then
    for _, it in ipairs(Q.items) do pick[it.id] = not all and Q.wanted(it) end
  end
  if Q.busy() and #Q.queue > 0 and U.key(X + 160, y, 190, 38, H("STOP AFTER THIS", "EZ UTÁN ÁLLJ"), false, { H("The running download is finished, the waiting ones are not started", "A futó letöltés befejeződik, a várakozók nem indulnak el") }) then Q.stop() end
  local ids, n, open = chosen()
  local t = #ids == 0 and (Q.busy() and H("DOWNLOADING…", "LETÖLTÉS…") or H("NOTHING SELECTED", "NINCS KIJELÖLVE")) or H("DOWNLOAD ", "LETÖLTÉS ") .. (n > 0 and "(" .. mb(n) .. (open and " +)" or ")") or "")
  if U.key(498, y, 280, 38, t, Q.busy(), { H("Downloads what is ticked, one after the other", "Letölti a kijelölteket, egymás után") }, #ids == 0) then
    W.after = function() Q.start(ids); for _, id in ipairs(ids) do pick[id] = false end end
  end
  U.col(U.INK2); U.font(14)
  U.text(H("You can close this window: running downloads go on. Open it again: Console right-click > Downloads…", "Az ablakot bezárhatod, a letöltés folytatódik. Újra megnyitni: jobb klikk a Console-on > Letöltések…"), X, y + 48, 0, 756)
end
-- the queue has its own loop: it goes on in any project tab and after the window is closed, and then reports once
local function run()
  if Q.step(reaper.time_precise()) and not closed then W.redraw() end
  if closed and not Q.busy() then
    local bad, n = {}, 0
    for _, it in ipairs(Q.items) do if it.state == "error" then bad[#bad + 1] = H(it.en, it.hu) elseif it.state == "ok" then n = n + 1 end end
    if #bad > 0 then reaper.SetExtState("Console", "notice_req", H("Not downloaded: ", "Nem sikerült letölteni: ") .. table.concat(bad, ", ") .. H("\nTry again: Console right-click > Downloads…", "\nPróbáld újra: jobb klikk a Console-on > Letöltések…"), false)
    elseif n > 0 then reaper.SetExtState("Console", "notice_req", H("The downloads are ready.", "A letöltések elkészültek."), false) end
    return
  end
  reaper.defer(run)
end
W.open({ title = "IYLAV – Downloads", head = H("Downloads", "Letöltések"), id = "IYLAVDownloads", w = 800, h = TOP + #Q.items * ROW + 84, free = true, front = true,
  sub = function() return H("Sounds and extras that are not in the package", "Hangok és kiegészítők, amelyek nincsenek a csomagban") end,
  draw = draw, close = function() closed = true end })
run()
