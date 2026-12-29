-- IYLAV - Arranger: song sections (regions) as blocks – new section, duplicate, move, delete across all tracks.
-- Hungarian menus when the user chose HU (lang_lib); sorszámok nem változnak
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _sm = gfx.showmenu; gfx.showmenu = function(s) return _sm(_LG.trmenu(s)) end
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local A = dofile(dir .. "arranger_lib.lua")
local x, y = reaper.GetMousePosition()
gfx.init("IYLAV – arranger", 0, 0, 0, x, y)
if reaper.JS_Window_Find then
  local h = reaper.JS_Window_Find("IYLAV – arranger", true)
  if h then reaper.JS_Window_SetOpacity(h, "ALPHA", 0) end
end
gfx.x, gfx.y = 0, 0
A.menu(gfx.showmenu)
gfx.quit()
