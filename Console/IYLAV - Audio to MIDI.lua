-- IYLAV – Audio to MIDI: converts the selected audio items to MIDI (new track below), offline with Basic Pitch.
-- Hungarian menus when the user chose HU (lang_lib); sorszámok nem változnak
do local _d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local _ok, _LG = pcall(dofile, _d .. "lang_lib.lua")
  if _ok and _LG and _LG.lang and _LG.lang() == "hu" then
    local _sm = gfx.showmenu; gfx.showmenu = function(s) return _sm(_LG.trmenu(s)) end
    local _mb = reaper.MB; reaper.MB = function(m, t, k) return _mb(_LG.trmb(m), t, k) end
  end
end
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local A = dofile(dir .. "ai_lib.lua")
local m = { "#Audio → MIDI – what is in the item?" }
for _, v in ipairs(A.MIDI_MODES) do m[#m + 1] = v[1] end
gfx.init("", 0, 0, 0, reaper.GetMousePosition())
gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
local r = gfx.showmenu(table.concat(m, "|"))
gfx.quit()
if r >= 2 then A.audio_to_midi(r - 1) end
