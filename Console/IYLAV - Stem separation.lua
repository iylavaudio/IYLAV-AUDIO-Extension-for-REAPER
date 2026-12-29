-- IYLAV – Stem separation: splits the selected audio items into 6 stems (drums, bass, other, vocals, guitar, piano), offline.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local A = dofile(dir .. "ai_lib.lua")
A.stems()
