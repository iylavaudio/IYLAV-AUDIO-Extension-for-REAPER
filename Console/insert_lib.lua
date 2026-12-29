-- insert_lib.lua  –  a Console láncán kívüli, a sávra tett pluginok (insertek) kezelése, plugin-választó
-- menü a telepített pluginokból, valamint a reverb / delay busz effektjének cseréje.
local I = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
I.L = nil   -- channel_strip_lib (a betöltő állítja be)
I.REG = dofile(dir .. "plugin_registry.lua")   -- the chooser plug-ins (IYLAV / REAPER, by category)

-- a Console saját elemei (ezek nem insertek)
local OWN = {
  ["Strip Modules"] = true, ["Master Modules"] = true,
  ["Strip Filters"] = true, ["Strip Gate"] = true, ["Strip Comp"] = true, ["Strip EQ"] = true,
  ["Strip Tape"] = true, ["Strip De-esser"] = true, ["Strip 3rd Party"] = true,
  ["Group EQ"] = true, ["Group De-esser"] = true, ["Group Comp"] = true, ["Master Analyzer"] = true, ["IYLAV – Console Meter"] = true, ["IYLAV Analyzer"] = true, ["Flow Analyzer"] = true, ["The Flow Analyzer"] = true,
  -- the ANALOG key's units belong to the console, not to the INSERTS (the key switches them; 2026-12-18 fix: the bus
  -- showed "Bus Analog" as a lit insert after ANALOG was switched off – its insert key only bypassed it)
  ["Strip Analog"] = true, ["Bus Analog"] = true, ["Master Analog"] = true,
  ["Test Tone"] = true,                 -- the Distortion Analyzer's generator (track name > Measure)
  ["Probe"] = true,                     -- the Distortion Analyzer's measuring point A–D (track name > Measure)
}

local function rname(tr, i)
  local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, i, "renamed_name")
  return ok and n or ""
end

-- olvasható plugin-név ("VST3: MyEQ (Vendor)" -> "MyEQ")
function I.short(name)
  return ((name or ""):gsub("^%w+:%s*", ""):gsub("%s*%(.-%)%s*$", ""))
end

function I.fx_name(tr, i)
  local rn = rname(tr, i)
  if rn ~= "" then return rn end
  local _, n = reaper.TrackFX_GetFXName(tr, i, "")
  return I.short(n)
end

local function is_panel(tr, i)
  local ok, id = reaper.TrackFX_GetNamedConfigParm(tr, i, "fx_ident")
  id = ok and id or ""
  return id:find("Channel_Strip.jsfx", 1, true) or id:find("Group_Bus.jsfx", 1, true) or id:find("Master_Channel.jsfx", 1, true)
    or id:find("Flow_Analog.jsfx", 1, true)                             -- the ANALOG key's unit (also if renamed)
end

-- a bus effekt (reverb / delay) GUID-ja, ha a Console Mixerből cserélték
function I.bus_fx_guid(tr)
  local _, g = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleBusFX", "", false)
  return g ~= "" and g or nil
end

-- a sáv insertjei: { {idx=, name=, enabled=}, ... } (fő lánc, a Console saját elemei nélkül)
-- skip_fx: további kihagyandó index (pl. a busz zengetője)
-- a Strip Modules konténer (vagy a panel utáni első saját elem) indexe: ez előtt PRE, utána POST insert
function I.chain_pos(tr)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    if rname(tr, i) == "Strip Modules" then return i end
  end
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    if OWN[rname(tr, i)] then return i end
  end
  return -1
end

function I.list(tr, skip_fx)
  local t = {}
  local cp = I.chain_pos(tr)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    if i ~= skip_fx and not OWN[rname(tr, i)] and not is_panel(tr, i) then
      t[#t + 1] = { idx = i, name = I.fx_name(tr, i), enabled = reaper.TrackFX_GetEnabled(tr, i),
                    pre = cp >= 0 and i < cp }
    end
  end
  return t
end

-- insert mozgatása egy hellyel (a Console panelt átugorva; a Strip Modules konténeren át PRE <-> POST)
function I.move_ins(tr, idx, dir)
  local n = reaper.TrackFX_GetCount(tr)
  local to = idx + dir
  while to >= 0 and to < n and is_panel(tr, to) do to = to + dir end
  if to < 0 or to >= n then return end
  reaper.Undo_BeginBlock()
  reaper.TrackFX_CopyToTrack(tr, idx, tr, to, true)
  reaper.Undo_EndBlock("Console: insert order", -1)
end

-- ---------------------------------------------------------------- telepített pluginok
-- (read again at every opened menu – fresh – and otherwise after 5 s at the latest: a plug-in removed or added meanwhile must show)
local installed, installed_t
function I.installed(fresh)
  local now = reaper.time_precise()
  if installed and not fresh and now - installed_t < 5 then return installed end
  installed, installed_t = {}, now
  I.PL = I.PL or dofile(dir .. "plugins_lib.lua")
  if not reaper.EnumInstalledFX then return installed end
  local i = 0
  while true do
    local ok, name, ident = reaper.EnumInstalledFX(i)
    if not ok then break end
    local typ = name:match("^(%w+):") or "FX"
    -- AU, CLAP and Apple's system plug-ins are left out everywhere: VST3 / VST / JS are used
    local tu = typ:upper()
    local au = tu == "AU" or tu == "AUI" or tu == "CLAP" or tu == "CLAPI" or name:find("%(Apple%)%s*$") ~= nil
    if not au and I.PL.there(name, ident) then installed[#installed + 1] = { name = name, ident = ident, typ = typ, short = I.short(name) } end
    i = i + 1
  end
  table.sort(installed, function(a, b) return a.short:lower() < b.short:lower() end)
  return installed
end

local function clean(s) return (s:gsub("|", "/"):gsub("^[!#<>&]+", "")) end

-- plugin-választó menü (gfx ablakból); words = javasolt kulcsszavak (pl. {"verb","hall"}); visszaad: bejegyzés vagy nil
-- extra = további menüpontok a lista elején: { {label, value}, ... }
-- formátum-prioritás (mint a REAPER FX-böngészőjében): 1. és 2. választás, és hogy a többi formátum is látsszon-e
I.FMTS = { "VST3", "VST", "JS" }
function I.prio()
  local p1 = reaper.GetExtState("Console", "fx_prio1"); if p1 == "" or p1 == "CLAP" then p1 = "VST3" end
  local p2 = reaper.GetExtState("Console", "fx_prio2"); if p2 == "" or p2 == "CLAP" then p2 = "VST" end
  return p1, p2, reaper.GetExtState("Console", "fx_alldup") == "1"
end
function I.prio_rank()
  local p1, p2 = I.prio()
  local r, n = {}, 0
  for _, f in ipairs({ p1, p2, "VST3", "VST", "JS" }) do if not r[f] then n = n + 1; r[f] = n end end
  return r
end

function I.choose(words, extra, pos)
  -- every installed VST3 / VST / JS plug-in, by developer (1.101.350; plugins_lib decides what is listed)
  I.PL = I.PL or dofile(dir .. "plugins_lib.lua")
  I.PL.list(true)
  local list = {}
  do
    local BF0 = I.PL.by_full or {}
    for _, e in ipairs(I.installed(true)) do
      local it = BF0[e.name]
      if it then
        if it.vendor == "IYLAV" and it.name then e.short = it.name end   -- IYLAV's own: the name from the file
        list[#list + 1] = e
      end
    end
  end
  local P1, P2, ALLDUP = I.prio()
  local fields, acts = {}, {}
  local function item(label, val, last)
    fields[#fields + 1] = (last and "<" or "") .. clean(label)
    acts[#acts + 1] = val
  end
  local function sub(title, items, lab)
    if #items == 0 then return end
    fields[#fields + 1] = ">" .. clean(title)
    for k, e in ipairs(items) do item(lab(e), e, k == #items) end
  end
  -- extra entries: { label, value } or { title, sub = { … } } – a sub may hold sub-menus itself (IYLAV – effects by type)
  local function extra_node(x, last)
    if x.sub then
      if #x.sub > 0 then
        fields[#fields + 1] = ">" .. clean(x[1])
        for k, y in ipairs(x.sub) do extra_node(y, k == #x.sub) end
        if x.sub[#x.sub].sub then fields[#fields + 1] = "<#·"; acts[#acts + 1] = false end
      end
    else item(x[1], x[2], last) end
  end
  for _, x in ipairs(extra or {}) do extra_node(x, false) end
  if extra and #extra > 0 then fields[#fields + 1] = "" end
  if words then
    local sug = {}
    for _, e in ipairs(list) do
      local l = e.name:lower()
      for _, w in ipairs(words) do if l:find(w, 1, true) then sug[#sug + 1] = e break end end
    end
    sub("Suggested", sug, function(e) return e.short .. "  [" .. e.typ .. "]" end)
  end
  -- rendszerezve: formátum / típus / fejlesztő szerint (REAPER és IYLAV pluginek; AU és Apple nélkül)
  I.PL = I.PL or dofile(dir .. "plugins_lib.lua")
  I.PL.list(false)
  local BF = I.PL.by_full or {}
  local rows = {}
  for _, e in ipairs(list) do
    local it = BF[e.name]
    if it then
      rows[#rows + 1] = { e = e, fmt = (e.typ or ""):upper():gsub("I$", ""), type = it.info and it.info.type or "Other",
        dev = it.vendor ~= "" and it.vendor or "(unknown)" }
    end
  end
  -- duplikátumok: pluginenként csak a legmagasabb prioritású formátum (ha a "minden formátum" nincs bekapcsolva)
  local RK = I.prio_rank()
  if not ALLDUP then
    local best = {}
    for _, r in ipairs(rows) do
      local k = BF[r.e.name]
      if not best[k] or (RK[r.fmt] or 99) < (RK[best[k].fmt] or 99) then best[k] = r end
    end
    local keep = {}
    for _, r in ipairs(rows) do if best[BF[r.e.name]] == r then keep[#keep + 1] = r end end
    rows = keep
  end
  -- fa kiírása: { title=, kids={...} } vagy { label=, val= }; a submenü végét a "<" zárja
  -- (ha az utolsó elem is almenü, egy szürke összesítő sor zár, hogy a számozás biztosan pontos maradjon)
  local function emit_node(node)
    fields[#fields + 1] = ">" .. clean(node.title)
    for k, c in ipairs(node.kids) do
      local last = k == #node.kids
      if c.kids then
        emit_node(c)
        if last then fields[#fields + 1] = "<#" .. clean((node.footer and node.footer ~= "") and node.footer or "·"); acts[#acts + 1] = false end
      else item(c.label, c.val, last) end
    end
  end
  local function leaves(rs, tag)
    local FR = RK
    table.sort(rs, function(x, y)
      local a1, b1 = x.e.short:lower(), y.e.short:lower()
      if a1 ~= b1 then return a1 < b1 end
      return (FR[x.fmt] or 9) < (FR[y.fmt] or 9)
    end)
    local t = {}
    for _, r in ipairs(rs) do t[#t + 1] = { label = r.e.short .. (tag and ("  [" .. r.fmt .. "]") or ""), val = r.e } end
    -- sok elemnél betűcsoportok
    if #t <= 40 then return t end
    local out, chunk = {}, {}
    local function flush()
      if #chunk == 0 then return end
      local a1, b1 = chunk[1].label:sub(1, 1):upper(), chunk[#chunk].label:sub(1, 1):upper()
      out[#out + 1] = { title = a1 .. (a1 ~= b1 and ("–" .. b1) or ""), kids = chunk }
      chunk = {}
    end
    for k, x in ipairs(t) do
      chunk[#chunk + 1] = x
      local nx = t[k + 1]
      if #chunk >= 30 and (not nx or nx.label:sub(1, 1):upper() ~= x.label:sub(1, 1):upper()) then flush() end
    end
    flush()
    return out
  end
  local function group(keyf, order, tag)
    local g, ks = {}, {}
    for _, r in ipairs(rows) do
      local k = keyf(r)
      if not g[k] then g[k] = {}; ks[#ks + 1] = k end
      table.insert(g[k], r)
    end
    local rank = {}
    for i, k in ipairs(order or {}) do rank[k] = i end
    table.sort(ks, function(x, y)
      local rx, ry = rank[x] or 999, rank[y] or 999
      if rx ~= ry then return rx < ry end
      return x:lower() < y:lower()
    end)
    local kids = {}
    for _, k in ipairs(ks) do kids[#kids + 1] = { title = k .. "  (" .. #g[k] .. ")", kids = leaves(g[k], tag), footer = "" } end
    return kids
  end
  -- formátum-prioritás beállítása (két szint) – a választás után a menü újra megnyílik
  do
    fields[#fields + 1] = ">Format priority:  " .. P1 .. "  ›  " .. P2 .. (ALLDUP and "  (all formats shown)" or "")
    for lvl, cur in ipairs({ P1, P2 }) do
      fields[#fields + 1] = ">" .. (lvl == 1 and "1st choice" or "2nd choice")
      for k, f in ipairs(I.FMTS) do
        fields[#fields + 1] = (k == #I.FMTS and "<" or "") .. (cur == f and "!" or "") .. f
        acts[#acts + 1] = { prio = lvl, fmt = f }
      end
    end
    fields[#fields + 1] = ""
    fields[#fields + 1] = "<" .. (ALLDUP and "" or "!") .. "Show only the preferred format of each plug-in"
    acts[#acts + 1] = { alldup = true }
    fields[#fields + 1] = ""
  end
  if #rows > 0 then
    local ord = {}
    for f, k in pairs(RK) do ord[k] = f end
    emit_node({ title = "By format", kids = group(function(r) return r.fmt end, ord, false), footer = #rows .. " plug-ins" })
    emit_node({ title = "By type", kids = group(function(r) return r.type end, I.PL.INFO.TYPES, true), footer = #rows .. " plug-ins" })
    local devs = group(function(r) return r.dev end, nil, true)
    if #devs > 30 then
      -- sok fejlesztő: kezdőbetű szerinti csoportok
      local lg, lo = {}, {}
      for _, d in ipairs(devs) do
        local l = d.title:sub(1, 1):upper(); if not l:match("%a") then l = "#" end
        if not lg[l] then lg[l] = {}; lo[#lo + 1] = l end
        table.insert(lg[l], d)
      end
      local kids = {}
      for _, l in ipairs(lo) do kids[#kids + 1] = { title = l, kids = lg[l], footer = "" } end
      devs = kids
    end
    emit_node({ title = "By developer", kids = devs, footer = #rows .. " plug-ins" })
  end
  -- installed since REAPER was started: REAPER cannot load them yet, so they are only named (one choice, does nothing but tell)
  local newer = I.PL.unlisted()
  if #newer > 0 then
    fields[#fields + 1] = ""
    fields[#fields + 1] = ">New on this Mac, not in REAPER's list yet  (" .. #newer .. ")"
    for k = 1, math.min(#newer, 30) do fields[#fields + 1] = clean(newer[k]); acts[#acts + 1] = { newer = newer[k] } end
    fields[#fields + 1] = "<How do they get here?"; acts[#acts + 1] = { newer = "" }
  end
  if #acts == 0 then reaper.MB("No REAPER / IYLAV plugins found (REAPER 6.37 or newer is required).", "Console", 0) return nil end
  pos = pos or { gfx.mouse_x, gfx.mouse_y }
  gfx.x, gfx.y = pos[1], pos[2]
  local r = gfx.showmenu(table.concat(fields, "|"))
  local a = r > 0 and acts[r] or nil
  if type(a) == "table" and a.newer then
    reaper.MB((a.newer ~= "" and a.newer .. "\n\n" or "") .. "REAPER looks for new plug-ins when it starts.\n\nRestart REAPER, or press Re-scan in Preferences > Plug-ins > VST.\n\nStill not in the list after that? Then REAPER could not load the plug-in (e.g. it is made for Intel Macs only).", "New plug-in", 0)
    return nil
  end
  if type(a) == "table" and (a.prio or a.alldup) then
    if a.alldup then reaper.SetExtState("Console", "fx_alldup", ALLDUP and "0" or "1", true)
    else
      local o1, o2 = P1, P2
      if a.prio == 1 then o1 = a.fmt; if o2 == o1 then o2 = P1 end
      else o2 = a.fmt; if o1 == o2 then o1 = P2 end end
      reaper.SetExtState("Console", "fx_prio1", o1, true); reaper.SetExtState("Console", "fx_prio2", o2, true)
    end
    return I.choose(words, extra, pos)
  end
  return a or nil
end

-- plugin hozzáadása adott pozícióra (pos = nil: a lánc végére); visszaadja az új indexet
function I.add(tr, e, pos)
  local inst = pos and (-1000 - pos) or -1
  local i = reaper.TrackFX_AddByName(tr, e.name, false, inst)
  if i < 0 and e.ident and e.ident ~= "" then i = reaper.TrackFX_AddByName(tr, e.ident, false, inst) end
  if i < 0 then reaper.MB("Could not load:\n" .. e.name, "Console", 0) end
  return i
end

-- csere: az új plugin a régi helyére kerül, a régi törlődik; visszaadja az új indexet
function I.replace(tr, idx, e)
  reaper.Undo_BeginBlock()
  local ni = I.add(tr, e, idx)
  if ni >= 0 then reaper.TrackFX_Delete(tr, idx + 1) end
  reaper.Undo_EndBlock("Console: replace plugin – " .. e.short, -1)
  return ni >= 0 and idx or -1
end

function I.remove(tr, idx)
  reaper.Undo_BeginBlock()
  reaper.TrackFX_Delete(tr, idx)
  reaper.Undo_EndBlock("Console: remove plugin", -1)
end

function I.move(tr, idx, dir) I.move_ins(tr, idx, dir) end

-- új insert a lánc végére
-- a registry telepített pluginjei kategóriánként (almenük a plugin-választó elején)
function I.reg_submenus(cats)
  local out = {}
  for _, cat in ipairs(cats) do
    if cat == "flowfx" then
      -- IYLAV's own plug-ins: instruments in one list, effects by type
      I.PL = I.PL or dofile(dir .. "plugins_lib.lua")
      I.PL.list(false)
      local BF = I.PL.by_full or {}
      local ins, bytype, seen = {}, {}, {}
      for _, e in ipairs(I.installed()) do
        local it = BF[e.name]
        if it and it.vendor == "IYLAV" and not seen[it] then
          seen[it] = true
          local t = it.info and it.info.type or "Other"
          local row = { it.name or e.short, e }
          if t == "Instrument" then ins[#ins + 1] = row
          else bytype[t] = bytype[t] or {}; table.insert(bytype[t], row) end
        end
      end
      local function srt(l) table.sort(l, function(a, b) return a[1]:lower() < b[1]:lower() end); return l end
      if #ins > 0 then out[#out + 1] = { "IYLAV – instruments", sub = srt(ins) } end
      local fx = {}
      for _, t in ipairs(I.PL.INFO.TYPES) do
        if bytype[t] then fx[#fx + 1] = { t .. "  (" .. #bytype[t] .. ")", sub = srt(bytype[t]) } end
      end
      out[#out + 1] = { "IYLAV – effects", sub = fx }
    elseif I.REG.CATS[cat] then         -- a category without a menu name (e.g. "strip" = panel maps) is not a menu
      local sub = {}
      for _, d in ipairs(I.REG.of(cat)) do
        local e = I.find_installed(d.words, d.js)
        if e then sub[#sub + 1] = { d.label, e } end
      end
      out[#out + 1] = { "Console favourites: " .. I.REG.CATS[cat], sub = sub }
    end
  end
  return out
end

function I.add_menu(tr)
  local extra = { { "REAPER FX browser…", "browser" } }
  local cl = I.clip_label()
  if cl then table.insert(extra, 1, { "Paste plug-in: " .. cl, "paste" }) end
  for _, x in ipairs(I.reg_submenus({ "flowfx", "eq", "dyn", "delay", "reverb" })) do extra[#extra + 1] = x end
  local e = I.choose(nil, extra)
  if e == "paste" then I.paste_fx(tr, nil); return end
  if e == "browser" then
    reaper.SetOnlyTrackSelected(tr)
    reaper.TrackFX_Show(tr, math.max(0, reaper.TrackFX_GetCount(tr) - 1), 1)
    reaper.Main_OnCommand(40271, 0)   -- View: Show FX browser window
    return
  end
  if e then
    reaper.Undo_BeginBlock()
    -- a guitar / bass amp or pedal goes in front of the Channel Strip (input → amp → strip → fader); the rest at the end
    local pos
    if I.is_amp_entry(e) and I.L and I.L.find_ctrl then
      local c = I.L.find_ctrl(tr)
      if c >= 0 then pos = c end
    end
    I.add(tr, e, pos)
    reaper.Undo_EndBlock("Console: add plugin – " .. e.short, -1)
  end
end

-- is this plug-in an amp / guitar plug-in (amp model, pedal, Guitar Chain, Pedalboard)?
function I.is_amp_entry(e)
  local n = (e.name or ""):gsub("^%w+i?:%s*", "")
  if n:find("Amp Input", 1, true) or n:find("Guitar to MIDI", 1, true) then return false end
  local vend = n:match("%(([^()]+)%)%s*$") or ""
  local base = n:gsub("%s*%([^()]*%)%s*$", "")
  local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  I.PINFO = I.PINFO or select(2, pcall(dofile, d .. "plugin_info.lua"))
  local t = type(I.PINFO) == "table" and I.PINFO.info({ name = base, vendor = vend })
  return t and t.type == "Amp / Guitar" or false
end

-- ---------------------------------------------------------------- REAPER's own FX-chain oversampling (REAPER 7)
-- Stored in the track's FX chain as "FX_OVERSAMPLE <shift>" (1 = 2x, 2 = 4x, 3 = 8x). The Console never sets it; it shows
-- it (INSERTS header "· 8x") and offers to turn it off, because it multiplies the CPU of every plug-in on the track
-- (the Plugin fejlesztő's request, 2026-12-18). Read from the track chunk – cached, one track refreshed per 0.25 s.
I.OS = {}
I.os_t = 0
local function chain_head(chunk)
  local a = chunk:find("<FXCHAIN\n", 1, true)
  if not a then return nil end
  local b = chunk:find("\n%s*<", a + 9) or #chunk
  return a, b
end
function I.chain_os(tr)
  local c = I.OS[tr]
  local now = reaper.time_precise()
  if (not c or now - c.t > 5) and now - I.os_t > 0.25 then
    I.os_t = now
    local ok, chunk = reaper.GetTrackStateChunk(tr, "", false)
    local v = 0
    if ok then
      local a, b = chain_head(chunk)
      if a then v = tonumber(chunk:sub(a, b):match("\n%s*FX_OVERSAMPLE%s+(%d+)")) or 0 end
    end
    c = { t = now, v = v }; I.OS[tr] = c
  end
  return c and c.v or 0
end
function I.set_chain_os(tr, shift)
  local ok, chunk = reaper.GetTrackStateChunk(tr, "", false)
  if not ok then return end
  local a, b = chain_head(chunk)
  if not a then return end
  local head = chunk:sub(a, b)
  local nh = head:gsub("\n[ \t]*FX_OVERSAMPLE[ \t]+%d+[^\n]*", "")
  if shift > 0 then nh = nh:gsub("\n([ \t]*)BYPASS ", "\n%1FX_OVERSAMPLE " .. shift .. "\n%1BYPASS ", 1) end
  reaper.Undo_BeginBlock()
  reaper.SetTrackStateChunk(tr, chunk:sub(1, a - 1) .. nh .. chunk:sub(b + 1), false)
  reaper.Undo_EndBlock("Console: FX chain oversampling " .. (shift > 0 and (2 ^ shift .. "x") or "off"), -1)
  I.OS[tr] = nil
end

-- insert-sor jobb klikkes menüje
-- ---------------------------------------------------------------- copy / paste / drag plug-ins between channels
--  The clipboard keeps the source track and the plug-in's GUID; pasting copies it with all its settings
-- (TrackFX_CopyToTrack), so it still works after the source was moved, and is cleared when the source is gone.
I.CLIP = nil
function I.clip_src()
  local c = I.CLIP
  if not c or not reaper.ValidatePtr(c.tr, "MediaTrack*") then I.CLIP = nil; return nil end
  for i = 0, reaper.TrackFX_GetCount(c.tr) - 1 do
    if reaper.TrackFX_GetFXGUID(c.tr, i) == c.guid then return c.tr, i end
  end
  I.CLIP = nil
end
function I.copy_fx(tr, idx)
  I.CLIP = { tr = tr, guid = reaper.TrackFX_GetFXGUID(tr, idx), name = I.fx_name(tr, idx) }
end
-- copy (or move) a plug-in to another (or the same) track; pos = chain index to land on (nil = end of the chain)
function I.drop_fx(src, sidx, dst, pos, move)
  local n = reaper.TrackFX_GetCount(dst)
  if not pos or pos > n then pos = n end
  if src == dst and (pos == sidx or (move and pos == sidx + 1)) then return end
  -- on the same track a move's target index is the plug-in's final place: one less when it moves down
  if src == dst and move and pos > sidx then pos = pos - 1 end
  reaper.Undo_BeginBlock()
  local nm = I.fx_name(src, sidx)
  reaper.TrackFX_CopyToTrack(src, sidx, dst, pos, move and true or false)
  if pos >= 0 and pos < reaper.TrackFX_GetCount(dst) then reaper.TrackFX_Show(dst, pos, 2) end   -- no floating window
  I.knob_cache = {}
  reaper.Undo_EndBlock("Console: " .. (move and "move" or "copy") .. " plug-in – " .. (nm or ""), -1)
end
function I.paste_fx(tr, pos)
  local src, sidx = I.clip_src()
  if src then I.drop_fx(src, sidx, tr, pos, false) end
end
function I.clip_label()
  local src = I.clip_src()
  if not src then return nil end
  return (I.CLIP.name or "plug-in"):gsub("^%u+%d?i?:%s*", ""):gsub("[|!#<>&]", "")
end

function I.row_menu(tr, ins)
  local on = reaper.TrackFX_GetEnabled(tr, ins.idx)
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local os = I.chain_os(tr)
  local cl = I.clip_label()
  local r = gfx.showmenu("Open / close window|" .. (on and "Bypass" or "Enable") ..
    "||Replace with another plugin…|Move up|Move down||Remove" ..
    "||Copy plug-in|" .. (cl and ("Paste plug-in here: " .. cl) or "#Paste plug-in here") ..
    (os > 0 and ("||#REAPER FX-chain oversampling on this track: " .. math.floor(2 ^ os) .. "x (more CPU for every plug-in)|Turn FX-chain oversampling off") or ""))
  if r == 7 then I.copy_fx(tr, ins.idx); return
  elseif r == 8 then I.paste_fx(tr, ins.idx); return
  elseif r == 10 then r = 8 end
  if r == 1 then
    I.L.toggle_window(tr, ins.idx)
  elseif r == 2 then
    reaper.TrackFX_SetEnabled(tr, ins.idx, not on)
  elseif r == 3 then
    local e = I.choose(nil)
    if e then I.replace(tr, ins.idx, e) end
  elseif r == 4 then I.move(tr, ins.idx, -1)
  elseif r == 5 then I.move(tr, ins.idx, 1)
  elseif r == 6 then I.remove(tr, ins.idx)
  elseif r == 8 then I.set_chain_os(tr, 0)
  end
end

-- ---------------------------------------------------------------- reverb / delay busz effektjének cseréje
I.WORDS = {
  reverb = { "verb", "hall", "plate", "room", "space", "chamber", "ambien", "spring", "shimmer" },
  delay  = { "delay", "echo", "tape", "dly", "pingpong", "ping-pong" },
}

-- 100% wet beállítás, ha a pluginnak van mix / wet paramétere (best effort)
local function full_wet(tr, fx)
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, n = reaper.TrackFX_GetParamName(tr, fx, p, "")
    local l = (n or ""):lower()
    if l == "mix" or l == "dry/wet" or l == "wet/dry" or l == "dry/wet mix" or l == "mix %" then
      reaper.TrackFX_SetParamNormalized(tr, fx, p, 1)
    elseif l == "dry" or l == "dry level" then
      reaper.TrackFX_SetParamNormalized(tr, fx, p, 0)
    end
  end
end

-- ---------------------------------------------------------------- választható reverb / delay pluginek
-- a listák a plugin_registry.lua-ból jönnek (ReaVerbate / ReaDelay)
I.BUS_PLUGINS = { reverb = I.REG.of("reverb"), delay = I.REG.of("delay") }

-- a busz effektjének beállítása egy telepített pluginre (csere a régi helyén, vagy új)
function I.set_bus_fx(tr, fx, e)
  local idx = fx
  if not idx or idx < 0 then
    reaper.Undo_BeginBlock()
    idx = I.add(tr, e, nil)
    reaper.Undo_EndBlock("Console: bus effect – " .. e.short, -1)
  else
    idx = I.replace(tr, idx, e)
  end
  if idx < 0 then return end
  full_wet(tr, idx)
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsoleBusFX", reaper.TrackFX_GetFXGUID(tr, idx), true)
  reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:ConsolePresetFX", "", true)
  I.knob_cache = {}
end

-- menü: a felsorolt pluginek (a nem telepítettek szürkén), + bármilyen más plugin
function I.bus_fx_menu(tr, fx, kind)
  local cur = ""
  if fx and fx >= 0 then
    local _, n = reaper.TrackFX_GetFXName(tr, fx, "")
    cur = (n or ""):lower()
  end
  -- Minden sor egy választható elem, szürkítés (#) és elválasztó nélkül: így a showmenu
  -- sorszáma minden REAPER-verzióban pontosan megegyezik a listával (nincs elcsúszás).
  local items, acts = {}, {}
  for _, pdef in ipairs(I.BUS_PLUGINS[kind]) do
    local e = I.find_installed(pdef.words, pdef.js)
    local on = false
    on = I.REG.match(cur, pdef.words)
    items[#items + 1] = (on and "!" or "") .. pdef.label .. (e and "" or "   (not installed)")
    acts[#acts + 1] = function()
      if not e then
        reaper.MB(pdef.label .. " was not found among the installed plugins.\n(names searched: " ..
          table.concat(pdef.words, ", ") .. ")", "Console", 0)
      elseif not on then I.set_bus_fx(tr, fx, e) end
    end
  end
  items[#items + 1] = "Other plugin…  (REAPER / IYLAV)"
  acts[#acts + 1] = function()
    local e = I.choose(I.WORDS[kind])
    if e then I.set_bus_fx(tr, fx, e) end
  end
  if fx and fx >= 0 then
    items[#items + 1] = "Open / close the plugin window"
    acts[#acts + 1] = function() I.L.toggle_window(tr, fx) end
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r > 0 and acts[r] then acts[r]() end
end

-- ---------------------------------------------------------------- a busz plugin SAJÁT presetjei
-- (nem ReaVerbate / ReaDelay esetén a preset sáv ezeket mutatja)
function I.is_rea_busfx(tr, fx)
  local _, n = reaper.TrackFX_GetFXName(tr, fx, "")
  local l = (n or ""):lower()
  return l:find("reaverbate", 1, true) or l:find("readelay", 1, true)
    or (l:find("iylav – reverb", 1, true) or l:find("flow – reverb", 1, true)) or (l:find("iylav – echo", 1, true) or l:find("flow – echo", 1, true))
end

I.preset_cache = {}
-- a plugin presetjeinek nevei (egyszer kiolvasva, GUID szerint tárolva). A kiolvasáshoz a presetek
-- végig vannak léptetve, utána a plugin pontosan visszaáll (preset + minden paraméter).
function I.plugin_presets(tr, fx, refresh)
  local g = reaper.TrackFX_GetFXGUID(tr, fx) or ""
  if not refresh and I.preset_cache[g] then return I.preset_cache[g] end
  local cur, n = reaper.TrackFX_GetPresetIndex(tr, fx)
  local names = {}
  if n and n > 0 then
    n = math.min(n, 800)
    local np = reaper.TrackFX_GetNumParams(tr, fx)
    local snap = {}
    for p = 0, np - 1 do snap[p] = reaper.TrackFX_GetParamNormalized(tr, fx, p) end
    local _, curname = reaper.TrackFX_GetPreset(tr, fx, "")
    reaper.PreventUIRefresh(1)
    for i = 0, n - 1 do
      reaper.TrackFX_SetPresetByIndex(tr, fx, i)
      local _, nm = reaper.TrackFX_GetPreset(tr, fx, "")
      names[#names + 1] = (nm and nm ~= "") and nm or ("Preset " .. (i + 1))
    end
    if cur and cur >= 0 then reaper.TrackFX_SetPresetByIndex(tr, fx, cur) end
    for p = 0, np - 1 do reaper.TrackFX_SetParamNormalized(tr, fx, p, snap[p]) end
    reaper.PreventUIRefresh(-1)
  end
  I.preset_cache[g] = names
  return names
end

function I.plugin_preset_name(tr, fx)
  local match, nm = reaper.TrackFX_GetPreset(tr, fx, "")
  if not nm or nm == "" then return nil, false end
  return nm, not match
end

function I.plugin_preset_menu(tr, fx)
  local names = I.plugin_presets(tr, fx)
  local cur = I.plugin_preset_name(tr, fx)
  local items, acts = {}, {}
  local function clean(t) return (t:gsub("|", "/"):gsub("^[!#<>]+", ""):gsub("&", "and")) end
  if #names == 0 then
    items[#items + 1] = "This plugin has no presets that REAPER can list"
    acts[#acts + 1] = false
  elseif #names <= 40 then
    for i, nm in ipairs(names) do
      items[#items + 1] = (nm == cur and "!" or "") .. clean(nm)
      acts[#acts + 1] = i - 1
    end
  else
    -- 40-esével almenükbe
    for start = 1, #names, 40 do
      local stop = math.min(#names, start + 39)
      local a = clean(names[start]):sub(1, 14)
      local b = clean(names[stop]):sub(1, 14)
      items[#items + 1] = ">" .. a .. "  …  " .. b
      for i = start, stop do
        items[#items + 1] = (i == stop and "<" or "") .. (names[i] == cur and "!" or "") .. clean(names[i])
        acts[#acts + 1] = i - 1
      end
    end
  end
  items[#items + 1] = "Refresh the preset list"
  acts[#acts + 1] = "refresh"
  items[#items + 1] = "Open / close the plugin window (save presets there)"
  acts[#acts + 1] = "window"
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  local a = r > 0 and acts[r]
  if a == "refresh" then I.plugin_presets(tr, fx, true); I.plugin_preset_menu(tr, fx)
  elseif a == "window" then I.L.toggle_window(tr, fx)
  elseif type(a) == "number" then
    reaper.Undo_BeginBlock()
    reaper.TrackFX_SetPresetByIndex(tr, fx, a)
    reaper.Undo_EndBlock("Console: plugin preset", -1)
  end
end

-- ---------------------------------------------------------------- tekerők automatikus kiosztása
-- Bármilyen reverb / delay pluginnél a paraméternevek alapján választ (mix, size, decay, pre-delay, ...);
-- ami nem illik egyik szerephez sem, azzal tölti fel a maradék helyet.
local ROLES = {
  reverb = {
    { "MIX",     { "mix", "wet", "blend", "amount", "dry/wet" } },
    { "DECAY",   { "decay", "rt60", "reverb time", "time", "length" } },
    { "SIZE",    { "size", "room", "space" } },
    { "PRE-DLY", { "pre%-?%s?delay", "predelay", "pre dly", "pre%-dly", "^pre" } },
    { "DAMP",    { "damp", "hf damp", "absorb", "tone", "colou?r" } },
    { "LO CUT",  { "low%s?cut", "lo%s?cut", "hpf", "hp%s?filt", "^hp", "high%s?pass", "bass cut" } },
    { "HI CUT",  { "high%s?cut", "hi%s?cut", "lpf", "lp%s?filt", "^lp", "low%s?pass", "treble cut" } },
    { "WIDTH",   { "width", "stereo", "spread" } },
    { "DIFF",    { "diffus", "density" } },
    { "MOD",     { "mod", "chorus", "depth", "rate" } },
  },
  delay = {
    { "MIX",     { "mix", "wet", "blend", "amount", "dry/wet" } },
    { "TIME",    { "time", "delay", "length", "^ms", "division", "note" } },
    { "FEEDBK",  { "feedback", "fdbk", "regen", "repeat" } },
    { "LO CUT",  { "low%s?cut", "lo%s?cut", "hpf", "hp%s?filt", "^hp", "high%s?pass", "bass" } },
    { "HI CUT",  { "high%s?cut", "hi%s?cut", "lpf", "lp%s?filt", "^lp", "low%s?pass", "treble", "tone" } },
    { "WIDTH",   { "width", "stereo", "spread", "ping" } },
    { "MOD",     { "mod", "wow", "flutter", "depth", "rate" } },
    { "DRIVE",   { "drive", "sat", "age", "warm", "tape" } },
  },
  tape = {
    { "INPUT",   { "^input", "drive", "record", "rec level", "^in$", "^in " } },
    { "OUTPUT",  { "^output", "^out", "repro", "playback", "make%-?up", "level" } },
    { "BIAS",    { "bias" } },
    { "SPEED",   { "speed", "ips", "^tape speed" } },
    { "FLUTTER", { "flutter", "wow", "mod" } },
    { "BUMP",    { "bump", "head", "low" } },
    { "HISS",    { "hiss", "noise" } },
    { "MIX",     { "mix", "wet", "blend" } },
  },
  strip = {
    { "INPUT",   { "^input", "^gain", "preamp", "^drive", "^trim", "mic" } },
    { "HPF",     { "hpf", "high%s?pass", "low%s?cut", "lo%s?cut", "^hp" } },
    { "LOW",     { "^low gain", "^lf gain", "^lf", "^low", "bass" } },
    { "LO MID",  { "lmf gain", "low mid gain", "^lmf", "low mid", "lo mid" } },
    { "HI MID",  { "hmf gain", "high mid gain", "^hmf", "high mid", "hi mid", "presence", "^mid" } },
    { "HIGH",    { "^high gain", "^hf gain", "^hf", "^high", "treble", "air" } },
    { "THRESH",  { "thresh", "comp", "peak red", "^reduction" } },
    { "RATIO",   { "ratio" } },
    { "ATTACK",  { "attack" } },
    { "RELEASE", { "release", "recovery" } },
    { "DE-ESS",  { "de%-?ess", "sibil", "ess" } },
    { "GATE",    { "gate", "expand" } },
    { "LPF",     { "lpf", "low%s?pass", "high%s?cut", "hi%s?cut" } },
    { "OUTPUT",  { "^output", "^out", "make%-?up", "^level", "^volume" } },
    { "MIX",     { "mix", "wet", "blend" } },
  },
}
local SKIP = { "bypass", "^wet$", "^delta$", "midi", "preset", "program", "oversampl", "^on$", "^power", "learn",
               "reserved", "unused", "^param", "^%-+$", "^$", "^%s*$", "dummy", "^ui", "gui", "zoom", "scale" }

-- a paraméternevek közös előtagja (szóhatáron, kisbetűs), ha a nevek legalább 60 %-a így kezdődik
function I.common_prefix(names, n)
  local cnt, tot = {}, 0
  for p = 0, n - 1 do
    local e = names[p]
    if e and not e.skip then
      tot = tot + 1
      -- az első 1–3 szó (szám is lehet, pl. "s1 channel 1 ")
      local w = ""
      for word, sp in e.l:gmatch("(%S+)(%s+)") do
        w = w .. word .. sp
        cnt[w] = (cnt[w] or 0) + 1
        if #w > 24 then break end
      end
    end
  end
  local best = ""
  for k, c in pairs(cnt) do
    if tot >= 4 and c >= tot * 0.6 and #k > #best then best = k end
  end
  return best
end

-- rövid, tekerő alá illő felirat egy paraméternévből (max. 8 karakter)
local ABBR = { frequency = "FREQ", freq = "FREQ", threshold = "THRESH", release = "REL", attack = "ATK", output = "OUT",
  input = "IN", channel = "CH", gain = "GAIN", ratio = "RATIO", level = "LVL", amount = "AMT", bypass = "BYP",
  low = "LO", high = "HI", middle = "MID", mid = "MID", shelf = "SH", filter = "FLT", compressor = "COMP", comp = "COMP",
  expander = "EXP", gate = "GATE", drive = "DRIVE", mode = "MODE", sidechain = "SC", select = "SEL", ["de-esser"] = "DS",
  makeup = "MKUP", ["make-up"] = "MKUP", saturation = "SAT", stereo = "ST", width = "WIDTH", time = "TIME", mix = "MIX" }
function I.short_label(raw)
  local words = {}
  for w in (raw or ""):gsub("[^%w%-%s%.]", " "):gmatch("%S+") do words[#words + 1] = ABBR[w:lower()] or w:upper() end
  local t = table.concat(words, " ")
  if #t > 8 then t = table.concat(words, ""):sub(1, 8) end
  if #words >= 2 and #(words[1] .. words[2]) > 8 then t = (words[1]:sub(1, 4) .. " " .. words[#words]:sub(1, 3)) end
  return t
end

-- tekerő alatti érték tömören (szóköz a mértékegység előtt nélkül, kHz → k)
function I.compact_value(t)
  t = (t or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if t:find("%d.-%s–%s") then t = t:gsub("%s–%s.*$", "") end      -- "30 ips – clean & open": the number only
  t = t:gsub("(%d)%s*[kK][hH][zZ]", "%1k"):gsub("(%d)%s*[hH][zZ]", "%1"):gsub("(%d)%s+(%a)", "%1%2"):gsub("(%d)%s+%%", "%1%%")
  t = t:gsub("(%d+%.%d)%d+", "%1")
  while (utf8.len(t) or #t) > 7 do t = t:sub(1, (utf8.offset(t, -1) or #t) - 1) end
  return t
end

-- kézi kiosztás (jobb klikk a tekerőn): pluginnevenként, ExtState-ben
local function map_key(tr, fx)
  -- az eredeti plugin-név (az átnevezett "Strip 3rd Party" / "Master Tape" helyett)
  local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_name")
  if not ok or n == "" then _, n = reaper.TrackFX_GetFXName(tr, fx, "") end
  return ((n or ""):gsub("^%w+:%s*", ""):gsub("%s*%b()%s*$", ""))
end
function I.knob_override(tr, fx)
  local s = reaper.GetExtState("ConsoleKnobMap", map_key(tr, fx))
  local m = {}
  for slot, p in s:gmatch("(%d+)=(%-?%d+)") do m[tonumber(slot)] = tonumber(p) end
  return m
end
function I.set_knob_override(tr, fx, slot, p)
  local m = I.knob_override(tr, fx)
  m[slot] = p
  local t = {}
  for k, v in pairs(m) do t[#t + 1] = k .. "=" .. v end
  reaper.SetExtState("ConsoleKnobMap", map_key(tr, fx), table.concat(t, ","), true)
  I.knob_cache = {}
end
function I.clear_knob_override(tr, fx)
  reaper.DeleteExtState("ConsoleKnobMap", map_key(tr, fx), true)
  I.knob_cache = {}
end

-- a busz-plugin paramétereinek listája szöveges fájlba (hibakereséshez / finomhangoláshoz)
function I.dump_params(tr, fx)
  local home = os.getenv("HOME")
  if not home then return end
  local dirp = home .. "/Reaper/Console"
  reaper.RecursiveCreateDirectory(dirp, 0)
  local _, n = reaper.TrackFX_GetFXName(tr, fx, "")
  local f = io.open(dirp .. "/plugin_params_" .. map_key(tr, fx):gsub("[^%w%-_]", "_") .. ".txt", "w")
  if not f then return end
  f:write(n or "", "\n")
  for p = 0, reaper.TrackFX_GetNumParams(tr, fx) - 1 do
    local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
    local _, fv = reaper.TrackFX_GetFormattedParamValue(tr, fx, p, "")
    local ok, step, small, large, tog = reaper.TrackFX_GetParameterStepSizes(tr, fx, p)
    f:write(string.format("%d\t%s\t%s\tstep=%s\ttoggle=%s\n", p, pn or "", fv or "", ok and tostring(step) or "-", tostring(tog)))
  end
  f:close()
end

I.knob_cache = {}
function I.auto_knobs(tr, fx, kind, maxn)
  maxn = maxn or 8
  local key = (reaper.TrackFX_GetFXGUID(tr, fx) or "") .. kind
  local c = I.knob_cache[key]
  if c then return c end
  local n = reaper.TrackFX_GetNumParams(tr, fx)
  local names = {}
  for p = 0, n - 1 do
    local _, nm = reaper.TrackFX_GetParamName(tr, fx, p, "")
    local l = (nm or ""):lower()
    local skip = (p >= n - 3)          -- a REAPER saját Bypass / Wet / Delta paraméterei
    for _, w in ipairs(SKIP) do if l:find(w) then skip = true break end end
    -- kapcsolók (be/ki) nem valók tekerőre
    local ok, _, _, _, tog = reaper.TrackFX_GetParameterStepSizes(tr, fx, p)
    if ok and tog then skip = true end
    names[p] = { l = l, raw = nm or "", skip = skip }
  end
  -- "rack" pluginek: a gép saját paraméterei "S1 …" kezdetűek; a keret globális Input / Output /
  -- Mix / Harmonics paraméterei nincsenek a gép előlapján – ezeket a tekerők ne kapják meg
  do
    local ns = 0
    for p = 0, n - 1 do if names[p].l:find("^s%d+ ") then ns = ns + 1 end end
    if ns >= 5 then
      for p = 0, n - 1 do
        local e = names[p]
        if not e.l:find("^s%d+ ") or e.l:find("^s%d+ bypass") or e.l:find("^s%d+ external key") then e.skip = true end
      end
    end
  end
  -- közös előtag (pl. "S1 Channel …") levágása: a szerepkör-keresés és a feliratok a lényeget lássák
  local pre = I.common_prefix(names, n)
  if pre ~= "" then
    for p = 0, n - 1 do
      local e = names[p]
      if e.l:sub(1, #pre) == pre then e.l = e.l:sub(#pre + 1); e.raw = e.raw:sub(#pre + 1) end
    end
  end
  local used, out = {}, {}
  for _, role in ipairs(ROLES[kind] or {}) do
    if #out >= maxn then break end
    local found
    for _, pat in ipairs(role[2]) do
      for p = 0, n - 1 do
        local e = names[p]
        if not used[p] and not e.skip and e.l:find(pat) then found = p break end
      end
      if found then break end
    end
    if found then used[found] = true; out[#out + 1] = { found, role[1] } end
  end
  for p = 0, n - 1 do
    if #out >= maxn then break end
    local e = names[p]
    if not used[p] and not e.skip then
      used[p] = true
      out[#out + 1] = { p, I.short_label(e.raw) }
    end
  end
  -- kézi felülírás (jobb klikk > Assign parameter)
  local ov = I.knob_override(tr, fx)
  for slot, p in pairs(ov) do
    if slot >= 1 and slot <= maxn and p >= 0 and p < n then
      local _, nm = reaper.TrackFX_GetParamName(tr, fx, p, "")
      local raw = nm or ""
      if pre ~= "" and raw:lower():sub(1, #pre) == pre then raw = raw:sub(#pre + 1) end
      out[slot] = { p, I.short_label(raw) }
    end
  end
  if not I.dumped[key] then I.dumped[key] = true; I.dump_params(tr, fx) end
  I.knob_cache[key] = out
  return out
end
I.dumped = {}

-- ---------------------------------------------------------------- plugin-paraméterek alapértéke (dupla katt)
-- Az alapértékeket egy ideiglenes, láthatatlan példányból olvassa ki (egyszer pluginenként), és megjegyzi.
I.def_cache = {}
function I.fx_default(tr, fx, p)
  local key = map_key(tr, fx)
  local d = I.def_cache[key]
  if not d then
    local s = reaper.GetExtState("ConsoleFXDef", key)
    if s ~= "" then
      d = {}
      for v in s:gmatch("[^,]+") do d[#d + 1] = tonumber(v) end
    else
      local _, full = reaper.TrackFX_GetFXName(tr, fx, "")
      local ok, ident = reaper.TrackFX_GetNamedConfigParm(tr, fx, "fx_ident")
      reaper.PreventUIRefresh(1)
      local i = reaper.TrackFX_AddByName(tr, (ok and ident ~= "") and ident or full, false, -1)
      if i < 0 then i = reaper.TrackFX_AddByName(tr, full, false, -1) end
      if i >= 0 then
        reaper.TrackFX_Show(tr, i, 2)
        d = {}
        for q = 0, reaper.TrackFX_GetNumParams(tr, i) - 1 do d[#d + 1] = reaper.TrackFX_GetParamNormalized(tr, i, q) end
        reaper.TrackFX_Delete(tr, i)
        local t = {}
        for k, v in ipairs(d) do t[k] = string.format("%.6f", v) end
        reaper.SetExtState("ConsoleFXDef", key, table.concat(t, ","), true)
      end
      reaper.PreventUIRefresh(-1)
    end
    I.def_cache[key] = d or {}
    d = I.def_cache[key]
  end
  return d[p + 1]
end

-- jobb klikk egy busz-tekerőn: bármelyik paraméter hozzárendelése az adott helyhez
function I.knob_assign_menu(tr, fx, slot)
  local n = reaper.TrackFX_GetNumParams(tr, fx)
  local items, acts = { "Automatic (reset all knobs of this plugin)" }, { -2 }
  local function clean(t) return (t:gsub("|", "/"):gsub("^[!#<>]+", ""):gsub("&", "and")) end
  local real = math.max(0, n - 3)
  if real <= 40 then
    for p = 0, real - 1 do
      local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
      items[#items + 1] = clean(string.format("%d  %s", p + 1, pn or ""))
      acts[#acts + 1] = p
    end
  else
    for st = 0, real - 1, 40 do
      local en = math.min(real - 1, st + 39)
      items[#items + 1] = ">Parameters " .. (st + 1) .. "–" .. (en + 1)
      for p = st, en do
        local _, pn = reaper.TrackFX_GetParamName(tr, fx, p, "")
        items[#items + 1] = (p == en and "<" or "") .. clean(string.format("%d  %s", p + 1, pn or ""))
        acts[#acts + 1] = p
      end
    end
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  local a = r > 0 and acts[r]
  if a == -2 then I.clear_knob_override(tr, fx)
  elseif a then I.set_knob_override(tr, fx, slot, a) end
end

-- a busz effektje: a megjelölt (cserélt) plugin, vagy a ReaVerbate / ReaDelay, vagy az első idegen plugin
function I.bus_fx(tr)
  local g = I.bus_fx_guid(tr)
  if g then
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
      if reaper.TrackFX_GetFXGUID(tr, i) == g then return i end
    end
  end
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, n = reaper.TrackFX_GetFXName(tr, i, "")
    local l = (n or ""):lower()
    if l:find("reaverbate", 1, true) or l:find("readelay", 1, true)
      or (l:find("iylav – reverb", 1, true) or l:find("flow – reverb", 1, true)) or (l:find("iylav – echo", 1, true) or l:find("flow – echo", 1, true)) then return i end
  end
  local l = I.list(tr)
  return l[1] and l[1].idx or -1
end

-- ---------------------------------------------------------------- panel (JSFX) közzététel gmem-en
-- slot s: gmem[20000 + s*200] = darab; nevek: +1 + i*32 (max 31 bájt); bekapcsolva: +180 + i
I.GBASE, I.GSTRIDE, I.GMAX = 20000, 200, 5
function I.publish(slot, list)
  local base = I.GBASE + slot * I.GSTRIDE
  reaper.gmem_write(base, #list)
  for i = 1, I.GMAX do
    local e = list[i]
    local nb = base + 1 + (i - 1) * 32
    if e then
      local nm = (e.pre and "PRE · " or "") .. e.name
      e = { name = nm, enabled = e.enabled }
      local n = math.min(#e.name, 31)
      while n > 0 and n < #e.name and e.name:byte(n + 1) >= 128 and e.name:byte(n + 1) < 192 do n = n - 1 end
      for b = 1, n do reaper.gmem_write(nb + b - 1, e.name:byte(b)) end
      reaper.gmem_write(nb + n, 0)
      reaper.gmem_write(base + 180 + i - 1, e.enabled and 1 or 0)
    else
      reaper.gmem_write(nb, 0)
    end
  end
end

-- ---------------------------------------------------------------- gitár bemenet (IYLAV – Guitar Chain / direkt)
-- OL-3S (The Usual Suspects) removed 1.101.34, NAM / Gateway removed 1.101.38 (user's decisions: our own Guitar Chain
-- replaces them) – a NAM or OL-3S already on a track stays as an ordinary plug-in
I.AMPS = {
  chain = { label = "GUITAR CHAIN", words = { "iylav – guitar chain", "flow – guitar chain", "flow_guitarchain", "guitar chain" }, js = "Flow_GuitarChain.jsfx" },
}
I.AMP_ORDER = { "direct", "chain" }

function I.find_installed(words, js)
  local best
  for _, e in ipairs(I.installed()) do
    if I.REG.match(e.name, words) or (js and (e.ident or ""):lower():find(js:lower(), 1, true)) then
      if e.typ == "VST3" then return e end      -- VST3 előnyben
      best = best or e
    end
  end
  -- IYLAV's own JSFX: REAPER's plug-in list may not have them yet (installed during this session) –
  -- the file in the Effects folder is enough, it loads by its file name
  if not best and js and reaper.file_exists(reaper.GetResourcePath() .. "/Effects/" .. js) then
    best = { name = "JS:" .. js, ident = js, typ = "JS", short = js:gsub("%.jsfx$", ""):gsub("_", " ") }
  end
  return best
end

local function ext(tr, k, v)
  if v ~= nil then reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. k, v, true) return v end
  local _, x = reaper.GetSetMediaTrackInfo_String(tr, "P_EXT:" .. k, "", false)
  return x
end
I.ext = ext

-- PRE pozíció: a Strip Modules konténer elé (a panel után)
local function pre_pos(tr)
  local cp = I.chain_pos(tr)
  if cp >= 0 then return cp end
  return reaper.TrackFX_GetCount(tr)
end

-- a sávon lévő erősítő-plugin keresése név alapján (a felhasználó által kézzel betöltött is számít)
function I.amp_fx(tr, mode)
  local a = I.AMPS[mode]
  if not a then return -1 end
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, nm = reaper.TrackFX_GetFXName(tr, i, "")
    local l = (nm or ""):lower()
    for _, w in ipairs(a.words) do if l:find(w, 1, true) then return i end end
  end
  return -1
end

-- az aktuális állás a valóságból: amelyik erősítő be van töltve ÉS nincs bypassolva
function I.amp_mode(tr)
  local pref = ext(tr, "ConsoleAmp")
  local on = {}
  for _, m in ipairs({ "chain" }) do
    local i = I.amp_fx(tr, m)
    on[m] = i >= 0 and reaper.TrackFX_GetEnabled(tr, i)
  end
  if on[pref] then return pref end
  if on.chain then return "chain" end
  return "direct"
end

-- vagy-vagy: mindkét erősítő a sávon maradhat, de csak a választott aktív (a másik bypass).
-- DIRECT = mindkettő bypass. Ha a választott még nincs a sávon, betölti; a másikat is betölti,
-- ha telepítve van, hogy a váltás azonnali legyen. Ugyanarra a gombra újra kattintva az ablaka nyílik.
function I.set_amp(tr, mode)
  if mode ~= "direct" and not I.AMPS[mode] then return end   -- unknown / removed choice (e.g. old OL-3S code)
  if mode ~= "direct" and I.amp_mode(tr) == mode then
    local i = I.amp_fx(tr, mode)
    if i >= 0 then
      local open = reaper.TrackFX_GetFloatingWindow(tr, i) ~= nil
      reaper.TrackFX_Show(tr, i, open and 2 or 3)
    end
    return
  end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  -- régi (v1) mechanizmus maradványa: GUID-dal követett példány – már nem kell külön kezelni
  ext(tr, "ConsoleAmpFX", "")
  local missing = {}
  for _, m in ipairs({ "chain" }) do
    if I.amp_fx(tr, m) < 0 and m == mode then
      local e = I.find_installed(I.AMPS[m].words, I.AMPS[m].js)
      if e then
        -- in front of the Channel Strip: input → Amp Input → guitar plug-in → strip → fader
        local c = I.L and I.L.find_ctrl and I.L.find_ctrl(tr) or -1
        local i = I.add(tr, e, c >= 0 and c or pre_pos(tr))
        if i >= 0 then
          reaper.TrackFX_Show(tr, i, 2)            -- ne nyíljon meg magától (auto-float beállítás esetén sem)
        end
      elseif m == mode then
        missing[#missing + 1] = I.AMPS[m].label
      end
    end
  end
  for _, m in ipairs({ "chain" }) do
    local i = I.amp_fx(tr, m)
    if i >= 0 then reaper.TrackFX_SetEnabled(tr, i, m == mode) end
  end
  ext(tr, "ConsoleAmp", mode)
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: guitar input – " .. (mode == "direct" and "DIRECT" or I.AMPS[mode].label), -1)
  if #missing > 0 then
    reaper.MB("Not found among the installed plugins: " .. table.concat(missing, ", ") ..
      "\n(names searched: " .. table.concat(I.AMPS[mode].words, ", ") .. ")", "Guitar input", 0)
  end
end

-- ---------------------------------------------------------------- bass from a guitar: OCT
-- the OCT key: a bass part played on a guitar sounds an octave lower. REAPER's own item
-- pitch does it (D_PITCH -12, élastique Efficient), the recording itself is not changed. Per track P_EXT:ConsoleOct = "1";
-- per take P_EXT:ConsoleOct = the pitch mode it had, so the second press gives it back ("own" = glued while it was
-- low: the octave is in the file, left alone for good; "hold" = was there when a recording started); a pitch of the user's own is kept underneath.
I.OCT = -12
function I.oct_name(n)                       -- "Bass" anywhere in the name, but a bass drum is a drum
  local l = (n or ""):lower()
  return l:find("bass", 1, true) ~= nil and not l:find("bass[%s_%-]*drum")
end
function I.oct_on(tr) return ext(tr, "ConsoleOct") == "1" end
local function oct_mode()
  if I.OCT_MODE ~= nil then return I.OCT_MODE end
  I.OCT_MODE = false
  if not reaper.EnumPitchShiftModes then return false end
  local solo, eff
  for m = 0, 63 do
    local ok, name = reaper.EnumPitchShiftModes(m)
    local l = ok and name and name:lower() or ""
    if l:find("lastique", 1, true) then                       -- the last one = the newest élastique
      if l:find("soloist", 1, true) then solo = m elseif l:find("efficient", 1, true) then eff = m end
    end
  end
  local sub = 0
  if solo and reaper.EnumPitchShiftSubModes then
    for s = 0, 15 do
      local nm = reaper.EnumPitchShiftSubModes(solo, s)
      if not nm then break end
      if nm:lower():find("mono", 1, true) then sub = s break end
    end
  end
  -- (Soloist until 1.101.489)
  I.OCT_MODE = eff and eff << 16 or solo and (solo << 16 | sub) or false
  I.OCT_OLD = eff and solo and (solo << 16 | sub) or nil
  return I.OCT_MODE
end
local function oct_takes(tr, fn)
  for i = 0, reaper.CountTrackMediaItems(tr) - 1 do
    local it = reaper.GetTrackMediaItem(tr, i)
    for t = 0, reaper.CountTakes(it) - 1 do
      local tk = reaper.GetTake(it, t)
      if tk and not reaper.TakeIsMIDI(tk) then
        local _, mark = reaper.GetSetMediaItemTakeInfo_String(tk, "P_EXT:ConsoleOct", "", false)
        fn(tk, mark or "")
      end
    end
  end
end
local function oct_down(tk, mark)
  if mark ~= "" and mark ~= "hold" then return false end
  local old = math.floor(reaper.GetMediaItemTakeInfo_Value(tk, "I_PITCHMODE"))
  reaper.SetMediaItemTakeInfo_Value(tk, "D_PITCH", reaper.GetMediaItemTakeInfo_Value(tk, "D_PITCH") + I.OCT)
  if oct_mode() then reaper.SetMediaItemTakeInfo_Value(tk, "I_PITCHMODE", oct_mode()) end
  reaper.GetSetMediaItemTakeInfo_String(tk, "P_EXT:ConsoleOct", tostring(old), true)
  return true
end
local function oct_mark(tk, m) reaper.GetSetMediaItemTakeInfo_String(tk, "P_EXT:ConsoleOct", m, true) end
local function oct_up(tk, mark)
  if mark == "own" then return false end
  if mark == "" or mark == "hold" then
    -- a new take without a mark on a lit track: glued / frozen / rendered from low ones = already low; anything else (imported) = as played
    local src = reaper.GetMediaItemTake_Source(tk)
    local f = src and reaper.GetMediaSourceFileName(src, ""):lower():match("([^/\\]*)$") or ""
    oct_mark(tk, (f:find("glued", 1, true) or f:find("render", 1, true) or f:find("freeze", 1, true) or f:find("frozen", 1, true)) and "own" or "")
    return false
  end
  reaper.SetMediaItemTakeInfo_Value(tk, "D_PITCH", reaper.GetMediaItemTakeInfo_Value(tk, "D_PITCH") - I.OCT)
  local om, now = oct_mode(), math.floor(reaper.GetMediaItemTakeInfo_Value(tk, "I_PITCHMODE"))
  if om and (now == om or now == I.OCT_OLD) then
    reaper.SetMediaItemTakeInfo_Value(tk, "I_PITCHMODE", tonumber(mark) or -1)
  end
  reaper.GetSetMediaItemTakeInfo_String(tk, "P_EXT:ConsoleOct", "", true)
  return true
end
function I.oct_set(tr, on)
  local n = 0
  reaper.PreventUIRefresh(1)
  oct_takes(tr, function(tk, mark) if (on and oct_down or oct_up)(tk, mark) then n = n + 1 end end)
  ext(tr, "ConsoleOct", on and "1" or "")
  if on then I.oct_upgrade(); reaper.SetProjExtState(0, "Console", "oct_efficient", "1") end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  return n
end
-- recordings lowered with Soloist (until 1.101.489) go over to Efficient, once in a project: what the user sets himself afterwards stays
function I.oct_upgrade()
  if not oct_mode() or not I.OCT_OLD then return 0 end
  local _, done = reaper.GetProjExtState(0, "Console", "oct_efficient")
  if done == "1" then return 0 end
  local n, any = 0, false
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if I.oct_on(tr) then
      any = true
      oct_takes(tr, function(tk, mark)
        if mark ~= "" and mark ~= "hold" and mark ~= "own" and math.floor(reaper.GetMediaItemTakeInfo_Value(tk, "I_PITCHMODE")) == I.OCT_OLD then
          reaper.SetMediaItemTakeInfo_Value(tk, "I_PITCHMODE", oct_mode()); n = n + 1
        end
      end)
    end
  end
  if any then reaper.SetProjExtState(0, "Console", "oct_efficient", "1") end
  if n > 0 then reaper.UpdateArrange() end
  return n
end
-- new recordings on a track with OCT on: takes that were there when the recording started are marked "hold" (a piece that REAPER splits off
-- them keeps the mark), what has no mark when it stops is new. I.OCT_PROJ = the project that records: another tab in front does not count
function I.oct_rec_start()
  I.OCT_PROJ = reaper.EnumProjects(-1)
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if I.oct_on(tr) then oct_takes(tr, function(tk, mark) if mark == "" then oct_mark(tk, "hold") end end) end
  end
end
function I.oct_rec_stop()
  I.OCT_PROJ = nil
  local new, held = {}, {}
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if I.oct_on(tr) then oct_takes(tr, function(tk, mark) if mark == "" then new[#new + 1] = tk elseif mark == "hold" then held[#held + 1] = tk end end) end
  end
  if #new > 0 then
    reaper.Undo_BeginBlock()
    for _, tk in ipairs(new) do oct_down(tk, "") end
  end
  for _, tk in ipairs(held) do oct_mark(tk, "") end
  if #new > 0 then reaper.UpdateArrange(); reaper.Undo_EndBlock("Console: OCT – new recording an octave lower", -1) end
  return #new
end
-- does the strip show the key? an audio track with "Bass" in its name, or any track where it is on
function I.oct_show(tr)
  if I.oct_on(tr) then return true end
  local _, n = reaper.GetTrackName(tr)
  if not I.oct_name(n) then return false end
  local c = reaper.CountTrackMediaItems(tr)
  for i = 0, math.min(c, 20) - 1 do
    local tk = reaper.GetActiveTake(reaper.GetTrackMediaItem(tr, i))
    if tk and not reaper.TakeIsMIDI(tk) then return true end
  end
  if c > 0 or reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") > 0.5 then return false end
  local inp = reaper.GetMediaTrackInfo_Value(tr, "I_RECINPUT")            -- 4096 and up = MIDI, below 0 = none
  return inp >= 0 and inp < 4096 and reaper.TrackFX_GetInstrument(tr) < 0
end

-- ---------------------------------------------------------------- TAPE gép választása (csatorna és master)
-- A választott gép a "Strip Tape" / "Master Tape" helyére kerül, ugyanazzal a névvel, így a TAPE IN gomb
-- és a modul-kattintás változatlanul működik. Alapértelmezés nincs: a hely a user saját pluginjáé.
function I.tape_name(tr, rename)
  local f = I.L.find_fx(tr, rename)
  if f < 0 then return nil end
  local ok, n = reaper.TrackFX_GetNamedConfigParm(tr, f, "fx_name")
  if not ok or n == "" then _, n = reaper.TrackFX_GetFXName(tr, f, "") end
  return n or ""
end

-- menü; place(e) mint fent
-- ---------------------------------------------------------------- the user's own plug-in into a place (TAPE, the master's free places)
-- The Console's own plug-in menu opens. rename = the place's name (nil: a plain insert), mover(tr, idx) puts the plug-in where it belongs.
-- The menu's "REAPER FX browser…" (AU and CLAP plug-ins are only there): the first plug-in added to the track within 5 minutes is taken.
local function fx_by_guid(tr, gid)
  for q = 0, reaper.TrackFX_GetCount(tr) - 1 do if reaper.TrackFX_GetFXGUID(tr, q) == gid then return q end end
end
local function into_place(tr, gid, rename, mover)
  local old = rename and I.L.find_fx(tr, rename) or -1
  if old >= 0 then reaper.TrackFX_Delete(tr, old); I.L.forget() end
  local n = fx_by_guid(tr, gid)
  if n then
    if rename then reaper.TrackFX_SetNamedConfigParm(tr, n, "renamed_name", rename) end
    if mover then mover(tr, n) end
    I.L.forget()
    local f = rename and I.L.find_fx(tr, rename) or -1
    if f >= 0 then reaper.TrackFX_SetEnabled(tr, f, true) end
  end
  I.knob_cache = {}
end
function I.pick_reaper(tr, rename, mover)
  local g = {}
  for k = 0, reaper.TrackFX_GetCount(tr) - 1 do g[reaper.TrackFX_GetFXGUID(tr, k) or ""] = true end
  I.PICK = { tr = tr, rename = rename, mover = mover, g = g, t = reaper.time_precise() }
  reaper.SetOnlyTrackSelected(tr)
  reaper.TrackFX_Show(tr, math.max(0, reaper.TrackFX_GetCount(tr) - 1), 1)
  reaper.Main_OnCommand(40271, 0)   -- View: Show FX browser window
end
-- words = what "Suggested" lists; returns "browser" when the user went on to REAPER's browser
function I.pick_browser(tr, rename, mover, words)
  local extra = { { "REAPER FX browser…", "browser" } }
  for _, x in ipairs(I.reg_submenus({ "eq", "dyn" })) do extra[#extra + 1] = x end
  local e = I.choose(words, extra)
  if e == "browser" then I.pick_reaper(tr, rename, mover); return e end
  if type(e) ~= "table" then return end
  I.PICK = nil
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  local i = I.add(tr, e)
  if i >= 0 then
    reaper.TrackFX_Show(tr, i, 2)            -- no window by itself, as with + PLUGIN on the master: a click on the name opens it
    into_place(tr, reaper.TrackFX_GetFXGUID(tr, i), rename, mover)
  end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Console: " .. (rename and (rename .. " = ") or "add plugin – ") .. (e.short or e.name), -1)
end
-- call often (cheap when nothing is pending)
function I.pick_poll()
  local p = I.PICK
  if not p then return end
  if reaper.time_precise() - p.t > 300 or not reaper.ValidatePtr(p.tr, "MediaTrack*") then I.PICK = nil; return end
  for k = reaper.TrackFX_GetCount(p.tr) - 1, 0, -1 do
    local gid = reaper.TrackFX_GetFXGUID(p.tr, k) or ""
    if not p.g[gid] then
      I.PICK = nil
      reaper.Undo_BeginBlock()
      reaper.PreventUIRefresh(1)
      into_place(p.tr, gid, p.rename, p.mover)
      reaper.PreventUIRefresh(-1)
      reaper.Undo_EndBlock("Console: " .. (p.rename or "insert") .. " = your plug-in", -1)
      return
    end
  end
end

I.TAPE_WORDS = { "tape", "satur" }
function I.tape_menu(tr, rename, mover)
  local items, acts = {}, {}
  items[#items + 1] = "Choose your own tape / character plug-in…"
  acts[#acts + 1] = function() I.pick_browser(tr, rename, mover, I.TAPE_WORDS) end
  local f = I.L.find_fx(tr, rename)
  if f >= 0 then
    items[#items + 1] = "Open / close the plug-in window"
    acts[#acts + 1] = function() I.L.toggle_window(tr, f) end
    items[#items + 1] = "Remove it from the slot"
    acts[#acts + 1] = function()
      reaper.Undo_BeginBlock(); reaper.TrackFX_Delete(tr, f); reaper.Undo_EndBlock("Console: " .. rename .. " removed", -1)
    end
  end
  gfx.x, gfx.y = gfx.mouse_x, gfx.mouse_y
  local r = gfx.showmenu(table.concat(items, "|"))
  if r > 0 and acts[r] then acts[r]() end
end

return I
