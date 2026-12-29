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
    out[#out + 1] = mk .. (tr or core)
  end
  return table.concat(out, "|")
end

-- üzenetablak-szöveg: szó szerinti részletek cseréje (a hosszabbak előbb)
function L.trmb(str)
  if type(str) ~= "string" then return str end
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
  return str
end

return L
