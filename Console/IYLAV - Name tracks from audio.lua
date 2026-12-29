-- @description IYLAV - Name tracks from audio: listens to the audio tracks and SUGGESTS names (Kick, Snare, Bass,
-- Lead Vocal, Guitar…) – shown on the Console strips; a click there accepts. Nothing is renamed on its own.
-- Runs offline (YAMNet in IYLAV's AI helper); the Console Engine does the work in the background.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do -- Hungarian messages when the user chose HU (lang_lib)
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local mb = reaper.MB
    reaper.MB = function(m, t, k) return mb(LG.trmb(m), t, k) end
  end
end
local TITLE = "IYLAV – Name tracks from audio"
-- the same choices the Console's right-click menu had – as a small menu at the mouse (toolbar button)
do
  local ok, LG = pcall(dofile, dir .. "lang_lib.lua")
  if ok and LG and LG.lang and LG.lang() == "hu" then
    local sm = gfx.showmenu
    gfx.showmenu = function(str) return sm(LG.trmenu(str)) end
  end
end
local N = dofile(dir .. "name_lib.lua")
local npend = N.pending and N.pending() or 0
local auto_on = reaper.GetExtState("Console", "name_auto") ~= "0"
local mx, my = reaper.GetMousePosition()
gfx.init(TITLE, 1, 1, 0, mx, my)
gfx.x, gfx.y = 0, 0
local ch = gfx.showmenu("#Name tracks from audio (suggestions on the Console strips – click one to accept)||"
  .. "Suggest names for all audio tracks|Suggest names for the selected tracks|"
  .. (npend > 0 and "" or "#") .. "Accept all suggested names (" .. npend .. ")||"
  .. (auto_on and "!" or "") .. "Suggest names automatically after recording / import")
gfx.quit()
if ch == 2 or ch == 3 then
  -- the Console Engine does the work in the background; here only the request
  reaper.SetExtState("Console", "name_run", ch == 2 and "all" or "selected", false)
elseif ch == 4 then
  local n = N.accept_all()
  reaper.MB(n .. " track(s) renamed.", TITLE, 0)
elseif ch == 5 then
  reaper.SetExtState("Console", "name_auto", auto_on and "0" or "1", true)
end
