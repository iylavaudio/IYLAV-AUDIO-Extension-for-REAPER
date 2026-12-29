-- @description IYLAV - Report a problem: prepares a short problem report as an e-mail to IYLAV
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do -- Hungarian messages when the user chose HU (lang_lib)
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local mb, gi = reaper.MB, reaper.GetUserInputs
    reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end
    reaper.GetUserInputs = function(t, n, cap, def) return gi(t, n, LG.trmb(cap), def) end
    local sm = gfx.showmenu
    gfx.showmenu = function(str) return sm(LG.trmenu(str)) end
  end
end
dofile(dir .. "report_lib.lua").run()
