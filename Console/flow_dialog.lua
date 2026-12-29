-- flow_dialog.lua – IYLAV's own message window. On macOS reaper.MB shows REAPER's own alert with REAPER's icon; this shows the same
-- message in a macOS dialog with IYLAV's logo (img/flow_logo.icns) instead. Same arguments and return values as
-- reaper.MB (1 OK, 2 Cancel, 3 Abort, 4 Retry, 5 Ignore, 6 Yes, 7 No). Anywhere else, or if the dialog cannot be
-- shown, REAPER's own message box is used. Own code; nothing goes online.
local FD = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local MB0 = reaper.MB
local TMP = os.getenv("TMPDIR") or "/tmp/"
if not TMP:match("/$") then TMP = TMP .. "/" end
local BTN = {
  [0] = { { "OK", 1 } },
  [1] = { { "Cancel", 2 }, { "OK", 1 } },
  [2] = { { "Abort", 3 }, { "Retry", 4 }, { "Ignore", 5 } },
  [3] = { { "Cancel", 2 }, { "No", 7 }, { "Yes", 6 } },
  [4] = { { "No", 7 }, { "Yes", 6 } },
  [5] = { { "Cancel", 2 }, { "Retry", 4 } },
}
local function is_mac() local o = reaper.GetOS and reaper.GetOS() or ""; return o:find("OSX") or o:find("mac") end
local function wr(path, s) local f = io.open(path, "wb"); if not f then return false end f:write(s); f:close(); return true end

function FD.mb(msg, title, typ)
  typ = math.floor(tonumber(typ) or 0)
  local b = BTN[typ]
  local icon = dir .. "img/flow_logo.icns"
  if not (b and is_mac() and reaper.ExecProcess and reaper.file_exists(icon)) then return MB0(msg, title, typ) end
  -- the text travels in files (UTF-8, read by AppleScript) – no quoting of the message in a command line
  local fm, ft, fs = TMP .. "flow_dialog_msg.txt", TMP .. "flow_dialog_title.txt", TMP .. "flow_dialog.applescript"
  if not (wr(fm, tostring(msg or "")) and wr(ft, tostring(title or "IYLAV"))) then return MB0(msg, title, typ) end
  local names = {}
  for i, e in ipairs(b) do names[i] = '"' .. e[1] .. '"' end
  local def = b[#b][1]
  local cancel = (b[1][1] == "Cancel") and ' cancel button "Cancel"' or ""
  local src = table.concat({
    'set m to do shell script "/bin/cat " & quoted form of "' .. fm .. '" without altering line endings',
    'set t to do shell script "/bin/cat " & quoted form of "' .. ft .. '"',
    'activate',
    'try',
    '  set r to display dialog m with title t buttons {' .. table.concat(names, ", ") .. '} default button "' .. def .. '"' .. cancel ..
      ' with icon (POSIX file "' .. icon .. '")',
    '  return button returned of r',
    'on error number -128',
    '  return "Cancel"',
    'end try' }, "\n")
  if not wr(fs, src) then return MB0(msg, title, typ) end
  local out = reaper.ExecProcess('/usr/bin/osascript "' .. fs .. '"', 0) or ""
  local ans = out:match("\n%s*([%a]+)%s*$")
  if ans then for _, e in ipairs(b) do if e[1] == ans then return e[2] end end end
  return MB0(msg, title, typ)
end

-- every reaper.MB of the calling script goes through IYLAV's window
function FD.install() if reaper.MB ~= FD.mb then reaper.MB = FD.mb end end

return FD
