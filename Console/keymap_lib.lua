-- keymap_lib.lua  –  keyboard shortcuts: REAPER's own or Pro Tools style
-- PRO TOOLS writes the shortcuts below into reaper-kb.ini (main section), each line marked "# IYLAV PT"; the REAPER
-- lines it replaces are kept in REAPER/Data/TheFlow/keymap_reaper_saved.txt and put back by REAPER. Every action is
-- checked by its name in this REAPER before it is bound (a mismatch is skipped and logged). REAPER reads the key map
-- at start, so the switch asks for a restart. Modifier flags (reaper-kb.ini): 1 key, 4 Shift, 8 Cmd, 16 Option, 32 Ctrl.
local K = {}
local MARK, MARK_OLD = "# IYLAV PT", "# Flow PT"      -- lines written before 1.101.462 carry the old mark

-- { flags, key code, command, words the action name must contain, description }
K.PT = {
  { 1, 13, 40042, "start of project", "Return = go to start" },
  { 17, 13, 40043, "end of project", "Option+Return = go to end" },
  { 9, 32, 1013, "record", "Cmd+Space = record" },
  { 13, 78, 40001, "new track", "Cmd+Shift+N = new track" },
  { 9, 69, 40757, "split", "Cmd+E = separate (split at the edit cursor)" },
  { 9, 68, 41295, "duplicate", "Cmd+D = duplicate" },
  { 9, 77, 40175, "mute", "Cmd+M = mute clip" },
  { 21, 51, 40362, "glue", "Option+Shift+3 = consolidate (glue)" },
  { 9, 219, 1011, "zoom out", "Cmd+[ = zoom out" },
  { 9, 221, 1012, "zoom in", "Cmd+] = zoom in" },
  { 25, 66, 40015, "render", "Cmd+Option+B = bounce (render)" },
  { 13, 73, 40018, "insert media", "Cmd+Shift+I = import audio" },
  { 13, 76, 1068, "repeat", "Cmd+Shift+L = loop playback" },
  { 9, 187, "mixer", "", "Cmd+= = mix / edit window (Console Mixer)" },
  -- the Pro Tools command-focus keys (single letters)
  { 1, 65, 40511, "trim left", "A = trim start to the cursor" },
  { 1, 83, 40512, "trim right", "S = trim end to the cursor" },
  { 1, 66, 40757, "split", "B = separate" },
  { 1, 68, 40509, "fade", "D = fade in to the cursor" },
  { 1, 71, 40510, "fade", "G = fade out from the cursor" },
  { 1, 82, 1011, "zoom out", "R = zoom out" },
  { 1, 84, 1012, "zoom in", "T = zoom in" },
  { 1, 80, 40286, "previous track", "P = track above" },
  { 1, 186, 40285, "next track", "; = track below" },
  { 1, 67, 40057, "copy", "C = copy" },
  { 1, 88, 40059, "cut", "X = cut" },
  { 1, 86, 40058, "paste", "V = paste" },
  { 1, 90, 40029, "undo", "Z = undo" },
}

function K.mode() return reaper.GetExtState("Console", "keymap") == "pt" and "pt" or "reaper" end

local function kb_path() return reaper.GetResourcePath() .. "/reaper-kb.ini" end
local function saved_path() return reaper.GetResourcePath() .. "/Data/TheFlow/keymap_reaper_saved.txt" end
local function read(p) local f = io.open(p, "r"); if not f then return nil end; local t = f:read("a"); f:close(); return t end
local function write(p, t) local f = io.open(p, "w"); if not f then return false end; f:write(t); f:close(); return true end

local function cmd_of(e)
  if e[3] == "mixer" then
    local nm = reaper.GetExtState("Console", "mixer_cmd")
    return nm ~= "" and ("_" .. nm:gsub("^_", "")) or nil
  end
  local name = reaper.kbd_getTextFromCmd and reaper.kbd_getTextFromCmd(e[3], 0) or ""
  if not name:lower():find(e[4], 1, true) then return nil, name end
  return tostring(e[3])
end

-- pt = true: Pro Tools shortcuts; false: REAPER's own back. Returns ok, report lines
function K.set(pt)
  local txt = read(kb_path()) or ""
  local lines, rep = {}, {}
  for l in (txt .. "\n"):gmatch("(.-)\r?\n") do
    if not l:find(MARK, 1, true) and not l:find(MARK_OLD, 1, true) then lines[#lines + 1] = l end      -- drop our earlier lines
  end
  while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
  -- put back the REAPER lines a Pro Tools switch replaced
  local sv = read(saved_path())
  if sv and sv ~= "" then
    for l in sv:gmatch("[^\n]+") do lines[#lines + 1] = l end
    write(saved_path(), "")
  end
  if pt then
    local saved = {}
    for _, e in ipairs(K.PT) do
      local cmd, got = cmd_of(e)
      if cmd then
        local pre = string.format("KEY %d %d ", e[1], e[2])
        local keep = {}
        for _, l in ipairs(lines) do
          if l:sub(1, #pre) == pre and (l:match("^KEY %d+ %d+ %S+ 0%s") or l:match("^KEY %d+ %d+ %S+ 0$")) then saved[#saved + 1] = l else keep[#keep + 1] = l end
        end
        lines = keep
        lines[#lines + 1] = string.format("KEY %d %d %s 0\t\t %s: %s", e[1], e[2], cmd, MARK, e[5])
        rep[#rep + 1] = "✓ " .. e[5]
      else
        rep[#rep + 1] = "– skipped: " .. e[5] .. (got and got ~= "" and (" (this REAPER: " .. got .. ")") or "")
      end
    end
    reaper.RecursiveCreateDirectory(reaper.GetResourcePath() .. "/Data/TheFlow", 0)
    write(saved_path(), table.concat(saved, "\n") .. (#saved > 0 and "\n" or ""))
  end
  while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
  local ok = write(kb_path(), table.concat(lines, "\n") .. "\n")
  if ok then reaper.SetExtState("Console", "keymap", pt and "pt" or "reaper", true) end
  return ok, rep
end

return K
