-- IYLAV - Delete track: removes the selected track(s) with REAPER's own action (track_delete_lib.lua) – one click on the toolbar, no menu.
-- Asks first only when the tracks hold items. Edit > Undo brings them back.
-- Hungarian messages when the user chose HU (lang_lib)
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
dofile((debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "track_delete_lib.lua").delete()
