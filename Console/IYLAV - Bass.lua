-- @description IYLAV - Bass: add a bass guitar track
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do -- Hungarian menu / messages when the user chose HU (lang_lib)
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local sm, mb = gfx.showmenu, reaper.MB
    gfx.showmenu = function(s) return sm(LG.trmenu(s)) end
    reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end
  end
end
gfx.init("IYLAV – Bass", 0, 0, 0, 0, 0)
gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
local r = gfx.showmenu("Dark – five strings, round and deep|Growl – four strings, open and growling")
gfx.quit()
if r > 0 then dofile(dir .. "drum_sampler_lib.lua").add_bass(r - 1) end
