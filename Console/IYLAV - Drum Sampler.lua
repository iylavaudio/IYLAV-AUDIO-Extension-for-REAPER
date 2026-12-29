-- @description IYLAV - Drum Sampler: add a natural multi-mic drum kit (single stereo track or one track per mic)
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do -- Hungarian menu / messages when the user chose HU
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local sm, mb = gfx.showmenu, reaper.MB
    gfx.showmenu = function(s) return sm(LG.trmenu(s)) end
    reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end
  end
end
dofile(dir .. "drum_sampler_lib.lua").menu()
