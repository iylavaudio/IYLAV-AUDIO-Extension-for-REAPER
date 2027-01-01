-- IYLAV - Delivery: export the master, instrumental, a cappella and stems for release in one click.
-- Menu at the mouse; files go to <project folder>/Delivery/<project> <date>/.
-- Hungarian menus when the user chose HU (lang_lib); sorszámok nem változnak
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _sm = gfx.showmenu; gfx.showmenu = function(s) return _sm(_LG.trmenu(s)) end
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local D = dofile(dir .. "delivery_lib.lua")
local x, y = reaper.GetMousePosition()
gfx.init("IYLAV – delivery", 0, 0, 0, x, y)
if reaper.JS_Window_Find then
  local h = reaper.JS_Window_Find("IYLAV – delivery", true)
  if h then reaper.JS_Window_SetOpacity(h, "ALPHA", 0) end
end
gfx.x, gfx.y = 0, 0
local ask
D.menu(gfx.showmenu, function(id, go) ask = { id, go } end)
gfx.quit()
if not ask then return end

-- ---------------------------------------------------------------- the vocal check
local W = dofile(dir .. "win_lib.lua")
local H = W.H
local WW, HH, ROW, TOP, N = 640, 560, 30, 112, 12
local list, scroll = D.voc_list(), 0
local WHAT = { instr = "Instrumental", acap = "A cappella", tv = "TV mix", pack = "Release package" }
local C = { 0.74, 0.60, 0.85 }
W.open({ title = "IYLAV – Vocal check", id = "IYLAVVocalCheck", head = "VOCAL CHECK", w = WW, h = HH, accent = C, sub = function() return WHAT[ask[1]] or "" end,
  wheel = function(w) scroll = math.max(0, math.min(math.max(0, #list - N), scroll - (w > 0 and 1 or -1))) return true end,
  key = function(c) if c == 13 then local n = 0; for _, e in ipairs(list) do if D.is_vocal(e.tr) then n = n + 1 end end; if n > 0 or ask[1] == "pack" then W.after = function() W.done(ask[2]) end end return true end end,
  tick = function() for _, e in ipairs(list) do if not reaper.ValidatePtr2(0, e.tr, "MediaTrack*") then list = D.voc_list(); return true end end end,
  draw = function(U)
    local n = 0
    for _, e in ipairs(list) do e.v = D.is_vocal(e.tr); if e.v then n = n + 1 end end
    U.note(H("Are these the vocals? The lit tracks are taken for vocals. Click a track to change it – the project remembers it.",
      "Ezek az énekek? A világító sávokat veszi éneknek. Kattints egy sávra, ha nem stimmel – a projekt megjegyzi."), 20, 58, WW - 40, 16)
    U.well(20, TOP, WW - 40, N * ROW + 8)
    for i = 1, N do
      local e = list[i + scroll]; if not e then break end
      local y = TOP + 4 + (i - 1) * ROW
      if U.over(24, y, WW - 48, ROW - 2) then
        U.col({ 1, 1, 1 }, 0.07); U.box(24, y, WW - 48, ROW - 2)
        local _, _, _, press = U.mouse()
        if press then D.set_vocal(e.tr, not e.v); e.v = not e.v; W.redraw() end
      end
      U.tip(24, y, WW - 48, ROW - 2, { e.name, e.folder and H("Click = the folder with all its tracks: vocal or not.", "Kattintás = a mappa az összes sávjával: ének vagy nem.") or H("Click = vocal or not.", "Kattintás = ének vagy nem.") })
      U.col(e.v and U.LCD or U.GRID); U.box(34 + e.depth * 18, y + 8, 12, 12)
      U.font(16, e.v or e.folder); U.col(e.v and U.LCD or U.LDIM); U.text(e.name, 56 + e.depth * 18, y + 4, 0, WW - 200 - e.depth * 18)
      if e.v then U.font(14, true); U.col(U.HOT); U.text(H("VOCAL", "ÉNEK"), WW - 130, y + 6, 2, 96) end
    end
    if #list > N then
      local h = N * ROW; U.col({ 1, 1, 1 }, 0.2); U.box(WW - 28, TOP + 4 + h * scroll / #list, 4, h * N / #list)
    end
    local y = TOP + N * ROW + 20
    U.font(17, true)
    local pack = ask[1] == "pack"                       -- a song without vocals: everything but the instrumental
    if n == 0 and pack then U.col(U.INK); U.text(H("No vocals: the package is made without an instrumental.", "Nincs ének: a csomag instrumentális nélkül készül el."), 20, y, 0, WW - 40)
    elseif n == 0 then U.col({ 0.55, 0.10, 0.06 }); U.text(H("No vocal track was found! Click the vocals in the list.", "Nem találtam énekesávot! Kattints a listában az énekekre."), 20, y, 0, WW - 40)
    else U.col(U.INK); U.text(string.format(H("%d of %d tracks are vocals.", "%d ének a %d sávból."), n, #list), 20, y, 0, WW - 40) end
    if U.key(WW - 350, HH - 52, 120, 34, H("CANCEL", "MÉGSE"), false, { H("CANCEL", "MÉGSE"), H("Nothing is rendered. Your marks stay.", "Nem készül fájl. A jelöléseid megmaradnak.") }) then W.quit() end
    if U.key(WW - 220, HH - 52, 200, 34, H("RENDER", "FÁJLOK KÉSZÍTÉSE"), n > 0 or pack, { H("RENDER", "FÁJLOK KÉSZÍTÉSE"), H("Makes the files with these vocals.", "Elkészíti a fájlokat ezekkel az énekekkel.") }, n == 0 and not pack) then
      W.after = function() W.done(ask[2]) end
    end
  end })
