-- plugin_registry.lua  –  the plug-ins the Console offers in its choosers: IYLAV's own and REAPER's own only
--  Kategóriák (hol jelennek meg a Console-ban):
--   dyn    – dinamika: a Master COLOR (színező kompresszor) választójában
--   eq     – EQ: az INSERTS "+ PLUGIN" menüjének elején (kedvencek)
--   tape   – szalag: a csatorna és a master TAPE választójában
--   delay  – a DELAY busz választójában
--   reverb – a REVERB busz választójában
-- words: a telepített plugin nevében keresett szavak (kisbetű; a szó után nem állhat betű / szám,
-- így pl. a "reaverb" nem találja meg a "ReaVerbate"-et).
-- inst = true: instrument – also offered in + TRACK > MIDI track (when its file is installed).
local R = {}

R.CATS = { dyn = "Dynamics", eq = "EQ", tape = "Tape machine", delay = "Delay / echo", reverb = "Reverb", flowfx = "IYLAV – own plug-ins" }

R.LIST = {
  -- IYLAV's own effects (always there; "+ PLUGIN" menu)
  { cat = "flowfx", label = "IYLAV – Drum Sampler (natural kits, GM)", words = { "iylav – drum sampler", "flow – drum sampler", "flow_drumsampler" }, js = "Flow_DrumSampler.jsfx", inst = true },
  { cat = "flowfx", label = "IYLAV – Keys (piano, e-piano, organ, clav)",  words = { "iylav – keys", "flow – keys", "flow_keys" }, js = "Flow_Keys.jsfx", inst = true },
  { cat = "flowfx", label = "IYLAV – Bass (bass guitars)", words = { "iylav – bass", "flow – bass", "flow_bassguitar" }, js = "Flow_BassGuitar.jsfx", inst = true },
  { cat = "reverb", label = "ReaVerbate (REAPER)",              words = { "reaverbate" } },
  { cat = "delay",  label = "ReaDelay (REAPER)",                words = { "readelay" } },
  { cat = "dyn",    label = "ReaComp (REAPER)",               words = { "reacomp" } },
}

-- szóhatár-érzékeny keresés: a szó után nem állhat betű vagy szám
function R.match(name, words)
  local l = (name or ""):lower()
  for _, w in ipairs(words) do
    local s = 1
    while true do
      local a, b = l:find(w, s, true)
      if not a then break end
      local nx = l:sub(b + 1, b + 1)
      if not nx:match("[%w]") then return true end
      s = a + 1
    end
  end
  return false
end

function R.of(cat)
  local t = {}
  for _, e in ipairs(R.LIST) do if e.cat == cat then t[#t + 1] = e end end
  return t
end

-- a bejegyzéshez tartozó registry-elem egy plugin neve alapján
function R.which(name, cat)
  for _, e in ipairs(R.LIST) do
    if (not cat or e.cat == cat) and R.match(name, e.words) then return e end
  end
end

return R
