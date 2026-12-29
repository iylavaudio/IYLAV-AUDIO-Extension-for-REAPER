-- @description IYLAV - Copy selection to main playlist (Pro Tools: Ctrl+Option+V): the selected items on another
-- playlist (or their part inside the time selection) replace that part of the playlist that plays.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do -- Hungarian messages when the user chose HU (lang_lib)
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local mb = reaper.MB; reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end
  end
end
dofile(dir .. "playlist_lib.lua").promote()
