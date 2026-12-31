-- The tuner works in a track's input FX (IYLAV – Tuner + ReaTune) and takes both out again when it is switched off. A project saved
-- while it was on keeps them, and input FX lie on the recording path: such left-overs are removed here.
-- Only our own pair goes: our Tuner and a ReaTune directly after it. A ReaTune anywhere else in the chain is the user's.
local L = {}
local r, REC = reaper, 0x1000000
local function is_tuner(tr, i)
  local _, id = r.TrackFX_GetNamedConfigParm(tr, REC + i, "fx_ident")
  if (id or ""):find("Console_Tuner.jsfx", 1, true) then return true end
  local _, nm = r.TrackFX_GetFXName(tr, REC + i, "")
  return nm:find("IYLAV – Tuner", 1, true) ~= nil or nm:find("Flow – Tuner", 1, true) ~= nil
end
-- keep = the tuner that is on now (GUID of its Tuner); returns the number of tracks cleaned
function L.clean(keep)
  local n = 0
  for t = 0, r.CountTracks(0) - 1 do
    local tr = r.GetTrack(0, t)
    local hit = false
    for i = r.TrackFX_GetRecCount(tr) - 1, 0, -1 do
      if is_tuner(tr, i) and r.TrackFX_GetFXGUID(tr, REC + i) ~= keep then
        if not hit then hit = true; if n == 0 then r.Undo_BeginBlock() end end
        local _, nx = r.TrackFX_GetFXName(tr, REC + i + 1, "")
        if i + 1 < r.TrackFX_GetRecCount(tr) and nx:find("ReaTune", 1, true) then r.TrackFX_Delete(tr, REC + i + 1) end
        r.TrackFX_Delete(tr, REC + i)
      end
    end
    if hit then n = n + 1 end
  end
  if n > 0 then r.Undo_EndBlock("Console: tuner left in the input FX removed", -1) end
  return n
end
-- every 3 s, never while the transport runs
local last = -9
function L.tick(now, keep)
  if now - last < 3 or r.GetPlayState() ~= 0 then return 0 end
  last = now
  return L.clean(keep)
end
return L
