-- plugins_lib.lua  –  the installed REAPER and IYLAV plug-ins (for the + PLUGIN menu: format / type / developer).
-- Every installed VST3 / VST / JS plug-in is listed by developer;
-- the 2026-12-17 "REAPER and IYLAV only" filter is gone.
-- The list comes from REAPER's plug-in list (EnumInstalledFX).
local PL = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
PL.INFO = dofile(dir .. "plugin_info.lua")

-- "VST3: ReaEQ (Cockos)" -> "ReaEQ", "Cockos", "VST3"
local function parse(name)
  local fmt, rest = name:match("^(%w+i?):%s*(.*)$")
  rest = rest or name
  -- the developer is the last bracket group at the end, which may contain brackets itself:
  -- "UADx 1176 Rev A Compressor (Universal Audio (UADx))"
  local base, vendor
  local s0 = rest:gsub("%s+$", "")
  local last_s, last_e
  local pos = 1
  while true do
    local a, e = s0:find("%b()", pos)
    if not a then break end
    last_s, last_e = a, e; pos = e + 1
  end
  if last_s and last_e == #s0 then
    base = s0:sub(1, last_s - 1):gsub("%s+$", "")
    vendor = s0:sub(last_s + 1, last_e - 1)
    if vendor:match("^%d+ch$") or vendor:match("^%d+%->%d+ch$") then      -- a channel count, not a developer: look again
      local b2, v2 = base:match("^(.-)%s*(%b())$")
      if b2 then base, vendor = b2, v2:sub(2, -2) else vendor = nil end
    end
  end
  if not base or base == "" then base = rest end
  base = base:gsub("%s*%(%d+ch%)$", "")
  return base, vendor or "", (fmt or ""):upper()
end

-- REAPER saját JS mappái (Cockos és a REAPER-rel szállított szerzők)
PL.STOCK_JS = { analysis = 1, delay = 1, dynamics = 1, filters = 1, guitar = 1, misc = 1, midi = 1, pitch = 1, synthesis = 1,
  utility = 1, meters = 1, surround = 1, sample = 1, loser = 1, liteon = 1, sstillwell = 1, ix = 1, teej = 1, schwa = 1,
  remaincalm_org = 1, cockos = 1, chunk = 1, ["sbox2"] = 1, waveshapers = 1, spectral = 1, ["3rd party"] = 1 }
-- IYLAV's own plug-ins by type; the types are plugin_info.lua's I.TYPES
PL.FLOW_TYPE = {

  ["Flow_AmpInput.jsfx"] = "Amp / Guitar",
  ["Flow_Keys.jsfx"] = "Instrument", ["Flow_BassGuitar.jsfx"] = "Instrument", ["Flow_DrumSampler.jsfx"] = "Instrument", ["Flow_GuitarToMIDI.jsfx"] = "MIDI",
  ["Flow_Analyzer.jsfx"] = "Analyzer / Utility",
}
PL.JS_TYPE = { analysis = "Analyzer / Utility", meters = "Analyzer / Utility", utility = "Analyzer / Utility", delay = "Delay",
  dynamics = "Dynamics", filters = "EQ", guitar = "Amp / Guitar", pitch = "Pitch / Vocal", synthesis = "Instrument", midi = "MIDI",
  waveshapers = "Saturation / Tape", surround = "Analyzer / Utility" }

-- kihagyjuk: AU és CLAP (a VST3 / VST / JS a javasolt), Apple, konténer / videó
local function skip(name, vendor, fmt)
  if fmt == "" then return true end
  if fmt == "AU" or fmt == "AUI" or fmt == "CLAP" or fmt == "CLAPI" then return true end
  if vendor:lower() == "apple" then return true end
  if name:find("^Container") or name:find("^Video processor") then return true end
  return false
end
-- the Console's own parts: placed by the Console, never offered in + PLUGIN (1.101.350)
PL.INTERNAL = { ["Channel_Strip.jsfx"] = true, ["Group_Bus.jsfx"] = true, ["Master_Channel.jsfx"] = true,
  ["Console_Meter.jsfx"] = true, ["Console_Monitor.jsfx"] = true, ["Console_RefMeter.jsfx"] = true, ["Console_KeyTempo.jsfx"] = true,
  ["Console_ChordPlay.jsfx"] = true, ["Console_Tuner.jsfx"] = true, ["Flow_Probe.jsfx"] = true, ["Flow_TestTone.jsfx"] = true,
  ["Flow_MasterTrim.jsfx"] = true }
-- the developer from the plug-in file itself when REAPER's name has none: VST3 bundles carry Contents/Resources/moduleinfo.json
-- ("Vendor"), macOS bundles Contents/Info.plist (the copyright line); remembered per file
PL.VCACHE = {}
local function slurp(p) local f = io.open(p, "r"); if not f then return nil end; local t = f:read("a"); f:close(); return t end
function PL.vendor_from_file(ident)
  ident = ident or ""
  local file = ident:match("([^/\\<]+%.vst3)") or ident:match("([^/\\<]+%.vst)") or ident:match("([^/\\<]+%.dylib)")
  if not file then return nil end
  if PL.VCACHE[file] ~= nil then return PL.VCACHE[file] or nil end
  local home = os.getenv("HOME") or ""
  local dirs = file:match("%.vst3$") and { "/Library/Audio/Plug-Ins/VST3/", home .. "/Library/Audio/Plug-Ins/VST3/" }
               or { "/Library/Audio/Plug-Ins/VST/", home .. "/Library/Audio/Plug-Ins/VST/" }
  local v
  for _, d in ipairs(dirs) do
    local b = d .. file
    local mi = slurp(b .. "/Contents/Resources/moduleinfo.json")
    v = mi and mi:match('"Vendor"%s*:%s*"([^"]+)"')
    if not v then
      local pl = slurp(b .. "/Contents/Info.plist")
      local c = pl and pl:match("<key>NSHumanReadableCopyright</key>%s*<string>([^<]+)</string>")
      if c then v = c:gsub("[Cc]opyright", ""):gsub("©", ""):gsub("%(c%)", ""):gsub("%d%d%d%d%s*%-?%s*%d*", ""):gsub("All rights reserved%.?", "")
                   :gsub("^[%s,%.]+", ""):gsub("[%s,%.]+$", "") end
      if v == "" then v = nil end
    end
    if v then break end
  end
  PL.VCACHE[file] = v or false
  return v
end
-- REAPER reads the plug-in folders only when it starts; what happens to them meanwhile is seen here.
-- PL.there: is the file of a VST / VST3 of REAPER's list still on the disk? (JS and names without a full path: yes)
function PL.there(name, ident)
  if not (name or ""):match("^VST") then return true end
  local p = (ident or ""):gsub("<.*$", "")
  if p:sub(1, 1) ~= "/" then return true end
  local f = io.open(p, "r") or io.open(p .. "/Contents/Info.plist", "r")
  if f then f:close(); return true end
  return false
end
-- PL.unlisted: plug-ins in the plug-in folders that REAPER's list does not have yet (installed since its start) -> sorted names
function PL.unlisted(roots)
  if not reaper.EnumInstalledFX then return {} end
  local known, i = {}, 0
  while true do
    local ok, _, ident = reaper.EnumInstalledFX(i); if not ok then break end
    local b = (ident or ""):gsub("<.*$", ""):match("([^/\\]+)$"); if b then known[b:lower()] = true end
    i = i + 1
  end
  local out, seen = {}, {}
  local function walk(d, deep)
    reaper.EnumerateSubdirectories(d, -1)                                       -- (read the folder again, not REAPER's memory of it)
    local k = 0
    while true do
      local s = reaper.EnumerateSubdirectories(d, k); if not s then break end; k = k + 1
      local base = s:match("^(.*)%.vst3?$")
      if base then
        if not known[s:lower()] and not seen[base:lower()] then seen[base:lower()] = true; out[#out + 1] = base end
      elseif deep > 0 then walk(d .. "/" .. s, deep - 1) end
    end
  end
  if not roots then
    local h = os.getenv("HOME") or ""; roots = {}
    for _, r in ipairs({ "/Library/Audio/Plug-Ins/", h .. "/Library/Audio/Plug-Ins/" }) do roots[#roots + 1] = r .. "VST3"; roots[#roots + 1] = r .. "VST" end
  end
  for _, r in ipairs(roots) do walk(r, 2) end
  table.sort(out, function(a, b) return a:lower() < b:lower() end)
  return out
end
PL.cache = { t = 0, n = -1 }
-- { name, vendor, formats = {..}, entry = registry-elem|nil, installed = true }
function PL.list(force)
  local now = reaper.time_precise()
  if not force and PL.cache.items and now - PL.cache.t < 5 then return PL.cache.items end
  PL.cache.t = now
  local by = {}
  local items = {}
  PL.by_full = {}
  if reaper.EnumInstalledFX then
    local i = 0
    while true do
      local ok, name, ident = reaper.EnumInstalledFX(i)
      if not ok then break end
      local base, vendor, fmt = parse(name)
      local stock, jsfolder = false, nil
      local own, owntype = false, nil
      if fmt == "JS" then
        ident = ident or ""
        jsfolder = ident:match("^([^/\\]+)[/\\]")
        local fname = ident:match("([^/\\]+)$") or ""
        if not jsfolder and fname ~= "" then local fh = io.open(dir .. fname, "r"); if fh then fh:close(); own = true end end
        if own then
          vendor = "IYLAV"; owntype = PL.FLOW_TYPE[fname]
          -- the name from the file itself (1.101.350): REAPER keeps the old "The Flow – …" names in its plug-in cache
          -- until the FX browser is rescanned; internal Console parts are not offered as plug-ins
          if PL.INTERNAL[fname] then base = nil
          else
            local fh = io.open(dir .. fname, "r")
            local d = fh and fh:read("l"); if fh then fh:close() end
            d = d and d:match("^desc:%s*(.-)%s*$")
            if d and d ~= "" then base = (d:gsub("%s*%b()%s*$", "")) end
          end
        elseif jsfolder and (jsfolder == "Console_ReSpectrum") then vendor = "IYLAV (ReSpectrum by Justin Johnson)"
        elseif not jsfolder or PL.STOCK_JS[jsfolder:lower()] then vendor = "REAPER (Cockos)"; stock = true
        else vendor = jsfolder end
      elseif vendor:lower():find("cockos", 1, true) or name:lower():find("(cockos)", 1, true) then
        vendor = "REAPER (Cockos)"; stock = true
      end
      -- 1.101.350: every installed
      -- VST3 / VST / JS plug-in is listed, by developer (the 2026-12-20 wish: all installed plug-ins in IYLAV's menus);
      -- the user's own Flow Amp (vendor "The Flow") goes into the Flow group
      if vendor == "The Flow" or vendor == "Flow" or vendor:upper():find("^IYLAV") then vendor = "IYLAV" end
      -- JS: only Flow's own plug-ins – REAPER's stock JS and other JS packs stay in REAPER's own FX browser
      if fmt == "JS" and not own then base = nil end
      if vendor == "" and (fmt == "VST3" or fmt == "VST3I" or fmt == "VST" or fmt == "VSTI") then vendor = PL.vendor_from_file(ident) or "" end
      if vendor == "" then vendor = "Other" end
      if base and not skip(base, vendor, fmt) and PL.there(name, ident) then
        local k = (base .. "|" .. vendor):lower()
        local it = by[k]
        if not it then
          it = { name = base, vendor = vendor, formats = {}, installed = true, full = name, stock = stock,
                 jstype = owntype or (jsfolder and PL.JS_TYPE[jsfolder:lower()]) or nil, own = own or nil }
          by[k] = it
          items[#items + 1] = it
        end
        local seen = false
        for _, f in ipairs(it.formats) do if f == fmt then seen = true end end
        if not seen then it.formats[#it.formats + 1] = fmt end
        PL.by_full[name] = it
      end
      i = i + 1
    end
  end
  table.sort(items, function(a, b)
    if a.installed ~= b.installed then return a.installed end
    return a.name:lower() < b.name:lower()
  end)
  for _, it in ipairs(items) do it.info = PL.INFO.info(it) end
  PL.cache.items = items
  return items
end

function PL.open_url(url)
  if not url then return end
  if reaper.CF_ShellExecute then reaper.CF_ShellExecute(url)
  else reaper.ExecProcess('/usr/bin/open "' .. url .. '"', -1) end
end

return PL
