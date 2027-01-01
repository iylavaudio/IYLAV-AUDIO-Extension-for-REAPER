-- IYLAV – Grid: the Console's grid box on REAPER's toolbar (grid size, triplet / dotted, swing, adaptive grid,
-- snap). The menu opens under the mouse; the current setting is ticked and shown at the top.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do -- Hungarian menu when the user chose HU (lang_lib)
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang() == "hu" then
    local sm = gfx.showmenu; gfx.showmenu = function(s) return sm(LG.trmenu(s)) end
    LG.hook_dialogs()
  end
end
local GR = dofile(dir .. "grid_lib.lua")
local m = GR.mult()
local title = "GRID: " .. GR.label() .. (m ~= 0 and ("  (adaptive – " .. GR.mode_name(m) .. ")") or "")
gfx.init("", 0, 0, 0, reaper.GetMousePosition())
gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
GR.menu(title)
gfx.quit()
