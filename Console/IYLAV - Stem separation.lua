-- IYLAV – Stem separation: splits the selected audio items into 6 stems (drums, bass, other, vocals, guitar, piano), offline.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
do local ok, LG = pcall(dofile, dir .. "lang_lib.lua"); if ok and LG and LG.hook_dialogs then LG.hook_dialogs() end end
local A = dofile(dir .. "ai_lib.lua")
A.stems()
