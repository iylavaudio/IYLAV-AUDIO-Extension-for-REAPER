-- lang_lib.lua – the language of the help texts (help bubbles, Education).
-- Hungarian is offered only when the computer has a Hungarian keyboard layout (macOS input sources,
-- Windows keyboard layouts, Linux XKB); everyone else gets English and never sees the language switch.
local L = {}

local function exec(cmd)
  if reaper.ExecProcess then
    local r = reaper.ExecProcess(cmd, 3000)
    if r then return (r:gsub("^%-?%d+\n", "")) end
  end
  local p = io.popen(cmd .. " 2>/dev/null")
  if not p then return "" end
  local r = p:read("a") or ""; p:close(); return r
end

-- true when a Hungarian keyboard layout is installed (checked once per REAPER session)
function L.hu_keyboard()
  local c = reaper.GetExtState("Console", "hu_kbd")
  if c == "1" then return true elseif c == "0" then return false end
  local os_ = reaper.GetOS and reaper.GetOS() or ""
  local hu = false
  if os_:find("OSX") or os_:find("mac") then
    for _, key in ipairs({ "AppleCurrentKeyboardLayoutInputSourceID", "AppleEnabledInputSources", "AppleSelectedInputSources" }) do
      local r = exec("/usr/bin/defaults read com.apple.HIToolbox " .. key)
      if r:find("Hungarian", 1, true) then hu = true; break end
    end
  elseif os_:find("Win") then
    -- 0000040e = Hungarian, 0001040e = Hungarian 101-key
    local r = exec('reg query "HKCU\\Keyboard Layout\\Preload"')
    if r:lower():find("040e", 1, true) then hu = true end
  else
    local r = exec("setxkbmap -query") .. exec("localectl status")
    if r:find("layout:%s*[%w,]*hu") or r:find("Layout:%s*[%w,]*hu") then hu = true end
  end
  reaper.SetExtState("Console", "hu_kbd", hu and "1" or "0", false)
  return hu
end

-- "hu" only when chosen AND a Hungarian keyboard is present
function L.lang()
  if reaper.GetExtState("Console", "lang") == "hu" and L.hu_keyboard() then return "hu" end
  return "en"
end

-- windows, notices, message boxes, input windows, menu rows: whole texts from msg_hu.lua (see there). Hungarian only; anything not
-- listed comes back unchanged. %s in the list = any part; a part is translated, too. The answers are kept (the windows draw every frame).
local UI, MU, UC, UN
local function ui_table()
  local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local ok, t = pcall(dofile, d .. "msg_hu.lua")
  t = (ok and type(t) == "table") and t or {}
  local function build(src)
    local T, list = { exact = {}, cap = t.CAP or {}, by = {}, any = {} }, {}
    for en, hu in pairs(src or {}) do
      if en:find("%%[%-%+ #0]*%d*%.?%d*[sdfg]") then list[#list + 1] = { en, hu, #(en:gsub("%%[%-%+ #0]*%d*%.?%d*[sdfg]", "")) }
      else T.exact[en] = hu end
    end
    table.sort(list, function(a, b) if a[3] ~= b[3] then return a[3] > b[3] end return a[1] < b[1] end)      -- the most exact first
    for _, e in ipairs(list) do
      local pat = e[1]:gsub("%%%%", "\1"):gsub("%%[%-%+ #0]*%d*%.?%d*[sdfg]", "\2"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\2", "(.-)"):gsub("\1", "%%%%")
      local r = { "^" .. pat .. "$", e[2] }
      local head = e[1]:match("^([^%%]+)")
      if head and #head >= 3 then head = head:sub(1, 3); T.by[head] = T.by[head] or {}; table.insert(T.by[head], r)
      else T.any[#T.any + 1] = r end
    end
    return T
  end
  UI, MU, UC, UN = build(t.UI), build(t.MENU), {}, 0
end
local function ui_find(T, s, depth)
  local e = T.exact[s]; if e then return e end
  local function try(l)
    for _, p in ipairs(l or {}) do
      local c = table.pack(s:match(p[1]))
      if c[1] ~= nil then
        for i = 1, c.n do c[i] = T.cap[c[i]] or (depth < 3 and c[i]:find("%a") and ui_find(T, c[i], depth + 1)) or c[i] end
        local i = 0
        return (p[2]:gsub("%%%%", "\1"):gsub("{(%d)}", function(k) return (c[tonumber(k)] or ""):gsub("%%", "\1") end)
          :gsub("%%[%-%+ #0]*%d*%.?%d*[sdfg]", function() i = i + 1; return ((c[i] or ""):gsub("%%", "\1")) end):gsub("\1", "%%"))
      end
    end
  end
  return try(T.by[s:sub(1, 3)]) or try(T.any)
end
function L.ui(s)
  if type(s) ~= "string" then return s end
  if not UI then ui_table() end
  local c = UC[s]; if c then return c end
  if #s < 3 or not s:find("%a%a") then return s end
  if UN > 3000 then UC, UN = {}, 0 end
  c = ui_find(UI, s, 1) or s
  UC[s] = c; UN = UN + 1
  return c
end
-- menu rows, titles, message boxes, input fields: the short names, too
function L.word(s)
  if type(s) ~= "string" then return s end
  local w = L.ui(s)
  return w ~= s and w or ui_find(MU, s, 1) or s
end
-- the same, and only when Hungarian is on (asked for once a second)
local HT, HV = -9, false
function L.hu()
  local t = reaper.time_precise()
  if t - HT > 1 then HT, HV = t, L.lang() == "hu" end
  return HV
end
function L.t(s) if L.hu() then return L.ui(s) end return s end
-- every text this script draws or measures with gfx goes through the list
function L.hook_gfx()
  local ds, ms = gfx.drawstr, gfx.measurestr
  gfx.drawstr = function(s, ...) if L.hu() then s = L.ui(s) end return ds(s, ...) end
  gfx.measurestr = function(s, ...) if L.hu() then s = L.ui(s) end return ms(s, ...) end
end
-- fields of an input window ("Name:,extrawidth=160")
function L.fields(s)
  if type(s) ~= "string" then return s end
  local out = {}
  for f in (s .. ","):gmatch("(.-),") do out[#out + 1] = L.word(f) end
  local r = table.concat(out, ",")
  return r ~= s and r or L.trmb(s)
end
-- message boxes and input windows of this script, their titles, too
function L.hook_dialogs()
  local mb, gi, gf = reaper.MB, reaper.GetUserInputs, reaper.GetUserFileNameForRead
  reaper.MB = function(m, t, k) if L.lang() == "hu" then m, t = L.trmb(m), L.word(t) end return mb(m, t, k) end
  reaper.GetUserInputs = function(t, n, c, ...) if L.lang() == "hu" then t, c = L.word(t), L.fields(c) end return gi(t, n, c, ...) end
  reaper.GetUserFileNameForRead = function(f, t, ...) if L.lang() == "hu" then t = L.word(t) end return gf(f, t, ...) end
end

-- translation of one help-bubble line (exact text, then %-templates, then fragments)
local TT
local function templates()
  if TT then return TT end
  TT = { exact = {}, pats = {} }
  local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local ok, t = pcall(dofile, d .. "tips_hu.lua")
  if not ok or type(t) ~= "table" then t = { LINES = {}, FRAG = {} } end
  TT.frag = t.FRAG or {}
  for en, hu in pairs(t.LINES or {}) do
    if en:find("%%[%-%+ #0]*%d*%.?%d*[sdf]") then
      -- literal chunks escaped, every %-specifier becomes a capture
      local parts, pos = {}, 1
      while true do
        local a, b = en:find("%%[%-%+ #0]*%d*%.?%d*[sdf]", pos)
        if not a then break end
        parts[#parts + 1] = en:sub(pos, a - 1):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        parts[#parts + 1] = "(.-)"
        pos = b + 1
      end
      parts[#parts + 1] = en:sub(pos):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
      TT.pats[#TT.pats + 1] = { "^" .. table.concat(parts) .. "$", hu }
    else
      TT.exact[en] = hu
    end
  end
  return TT
end
function L.tr(line)
  if type(line) ~= "string" or line == "" then return line end
  local t = templates()
  local e = t.exact[line]
  if e then return e end
  for _, p in ipairs(t.pats) do
    local caps = { line:match(p[1]) }
    if #caps > 0 then
      local i = 0
      return (p[2]:gsub("%%[%-%+ #0]*%d*%.?%d*[sdf]", function() i = i + 1; return caps[i] or "" end))
    end
  end
  local w = L.ui(line)
  if w ~= line then return w end
  local out = line
  for _, f in ipairs(t.frag) do
    local a, b = out:find(f[1], 1, true)
    if a then out = out:sub(1, a - 1) .. f[2] .. out:sub(b + 1) end
  end
  return out
end

-- a gfx.showmenu szövegének fordítása (a | elválasztók és a ! # < > jelölők maradnak, így a sorszámok sem változnak)
local MT
function L.trmenu(str)
  if type(str) ~= "string" then return str end
  if not MT then
    local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
    local ok, t = pcall(dofile, d .. "tips_hu.lua")
    MT = (ok and t) or {}
  end
  local out = {}
  for part in (str .. "|"):gmatch("(.-)|") do
    local mk, core = part:match("^([!#<>]*)(.*)$")
    local tr = (MT.MENU or {})[core]
    if not tr then
      for _, pr in ipairs(MT.MENU_PREFIX or {}) do
        if core:sub(1, #pr[1]) == pr[1] then tr = pr[2] .. core:sub(#pr[1] + 1); break end
      end
      if tr then
        for _, fr in ipairs(MT.MENU_FRAG or {}) do
          local pat = fr[1]:gsub("[%(%)%.%%%+%-%*%?%[%]%^]", "%%%0"):gsub("%%%$$", "$")
          tr = tr:gsub(pat, (fr[2]:gsub("%%", "%%%%")))
        end
      end
    end
    out[#out + 1] = mk .. (tr or L.word(core))
  end
  return table.concat(out, "|")
end

-- üzenetablak-szöveg: szó szerinti részletek cseréje (a hosszabbak előbb)
function L.trmb(str)
  if type(str) ~= "string" then return str end
  local w = L.word(str)
  if w ~= str then return w end
  if not MT then L.trmenu("") end
  local list = MT.MB_FRAG or {}
  if not MT._mbsorted then table.sort(list, function(a, b) return #a[1] > #b[1] end); MT._mbsorted = true end
  for _, fr in ipairs(list) do
    local i, j = str:find(fr[1], 1, true)
    while i do
      str = str:sub(1, i - 1) .. fr[2] .. str:sub(j + 1)
      i, j = str:find(fr[1], i + #fr[2], true)
    end
  end
  -- a report with several rows ("Done:\n• …"): row by row
  if str:find("\n", 1, true) then
    str = str:gsub("[^\n]+", function(l) local b, r = l:match("^([•✓–%-]*%s*)(.*)$"); return b .. L.ui(r) end)
  end
  return str
end

return L
