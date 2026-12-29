-- IYLAV - Playlists: Pro Tools style playlists of the selected track (REAPER fixed item lanes)
-- Menu at the mouse: switch playlist, new (empty) / duplicate, rename, delete, show all for comping.
-- Hungarian menus when the user chose HU (lang_lib); sorszámok nem változnak
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _sm = gfx.showmenu; gfx.showmenu = function(s) return _sm(_LG.trmenu(s)) end
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local P = dofile(dir .. "playlist_lib.lua")
local tr = reaper.GetSelectedTrack(0, 0)
if not tr then
  reaper.MB("Select a track first (click its name), then open its playlists.", "IYLAV – playlists", 0)
  return
end
local x, y = reaper.GetMousePosition()
gfx.init("IYLAV – playlists", 0, 0, 0, x, y)
if reaper.JS_Window_Find then
  local h = reaper.JS_Window_Find("IYLAV – playlists", true)
  if h then reaper.JS_Window_SetOpacity(h, "ALPHA", 0) end
end
gfx.x, gfx.y = 0, 0
P.menu(tr, gfx.showmenu)
gfx.quit()
