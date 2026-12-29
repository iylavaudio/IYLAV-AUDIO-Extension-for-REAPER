-- setup_lib.lua – may IYLAV set REAPER up? Asked once, at the first installation (by "Install IYLAV AUDIO Extension.command", or here
-- after a manual installation). "all" = IYLAV's own setup, "own" = REAPER stays as the user has it. Installations from before this
-- question keep what they have. The answer lies in Data/TheFlow/setup_choice.txt and in the ExtState Console / setup.
local S = {}
local SEP = package.config:sub(1, 1)
local RES = reaper.GetResourcePath()
local EXT = "Console"
S.FILE = RES .. SEP .. "Data" .. SEP .. "TheFlow" .. SEP .. "setup_choice.txt"
S.BACKUP = RES .. SEP .. "Before IYLAV"
S.FILES = { "reaper.ini", "reaper-menu.ini", "reaper-kb.ini", "reaper-mouse.ini", "reaper-vkbmap.txt" }

-- switches of IYLAV that change how REAPER looks or behaves, and the value that leaves REAPER alone
S.SWITCH = { theme = "0", replace_mcp = "0", auto_arm = "0", auto_layout = "0", vkb_mode = "en", open_start = "1" }
-- one-time steps of Console_Install.lua that change REAPER's own settings: marked as done, so they never run
S.STEPS = { "toolbar_once", "view_once", "toptb_once", "ruler_lanes_off_once", "ruler_time_once", "deffade_off_once", "splash_off_once",
  "undo_keys_once", "trackmenu_mm", "folder_dbl", "tzoom_mm_ok", "alt_wheel_ok", "chordkeys_tb_once", "steps_tb_once", "ccscale_tb_once" }

local function readf(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writef(p, s) local f = io.open(p, "wb"); if not f then return false end f:write(s); f:close(); return true end

-- REAPER's setting files as they were before IYLAV, once ("Restore my REAPER settings.command" puts them back)
function S.backup()
  if readf(S.BACKUP .. SEP .. "saved.txt") then return false end
  reaper.RecursiveCreateDirectory(S.BACKUP, 0)
  local names = {}
  for _, n in ipairs(S.FILES) do
    local d = readf(RES .. SEP .. n)
    if d and writef(S.BACKUP .. SEP .. n, d) then names[#names + 1] = n end
  end
  return writef(S.BACKUP .. SEP .. "saved.txt", os.date("%Y-%m-%d %H:%M") .. "\n" .. table.concat(names, "\n") .. "\n")
end

S.QUESTION = "May IYLAV set REAPER up?\n\n"
  .. "IYLAV's setup: its main toolbar and track view colours, the Console instead of REAPER's mixer, the selected track armed by itself, "
  .. "time in minutes and seconds, no automatic fades, no start picture, a few mouse and key shortcuts.\n\n"
  .. "Your present settings are saved first and can be put back.\n\n"
  .. "Yes = set REAPER up      No = keep my settings\n\nEvery function of IYLAV works either way."

-- the Engine, before it touches REAPER's window or theme: a "keep my settings" from the installer or the restore program counts at once
function S.at_start()
  if (readf(S.FILE) or ""):match("%a+") == "own" then S.decide(false) end
end

-- returns "all" or "own"; first = nothing of IYLAV was installed here before
function S.decide(first)
  local cur, file = reaper.GetExtState(EXT, "setup"), (readf(S.FILE) or ""):match("%a+")
  local new = (file == "all" or file == "own") and file or cur
  if new ~= "all" and new ~= "own" then
    if first then
      S.backup()
      new = reaper.MB(S.QUESTION, "IYLAV AUDIO Extension – installer", 4) == 6 and "all" or "own"
      reaper.RecursiveCreateDirectory(RES .. SEP .. "Data" .. SEP .. "TheFlow", 0)
      writef(S.FILE, new .. "\n")
    else
      new = "all"
    end
  end
  if new ~= cur then
    if new == "own" then
      for k, v in pairs(S.SWITCH) do reaper.SetExtState(EXT, k, v, true) end
      for _, k in ipairs(S.STEPS) do reaper.SetExtState(EXT, k, "1", true) end
    elseif cur == "own" then
      for k in pairs(S.SWITCH) do reaper.DeleteExtState(EXT, k, true) end
      for _, k in ipairs(S.STEPS) do reaper.DeleteExtState(EXT, k, true) end
    end
    reaper.SetExtState(EXT, "setup", new, true)
  end
  -- after "Restore my REAPER settings.command": REAPER starts as before IYLAV, without the Console's window
  local mark = S.FILE:gsub("setup_choice", "restored")
  if new == "own" and readf(mark) then reaper.SetExtState(EXT, "open_start", "0", true); os.remove(mark) end
  return new
end

return S
