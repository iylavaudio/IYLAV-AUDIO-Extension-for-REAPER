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
-- Hungarian: the keys read Mégse / Nem / Igen, and so do the "Yes = …" lines of the message (texts that say what each key does)
local HU = { Cancel = "Mégse", No = "Nem", Yes = "Igen", Abort = "Megszakítás", Retry = "Újra", Ignore = "Kihagyás", OK = "OK" }
local okl, LG = pcall(dofile, dir .. "lang_lib.lua")
local function hu_on() local ok, v = pcall(function() return okl and LG and LG.lang() == "hu" end); return ok and v or false end
function FD.hu_text(m)
  for _, k in ipairs({ "Yes", "No", "Cancel" }) do m = (" " .. m):gsub("(%s)" .. k .. "(%s*[=:]%s)", "%1" .. HU[k] .. "%2"):sub(2) end
  return m
end
local function is_mac() local o = reaper.GetOS and reaper.GetOS() or ""; return o:find("OSX") or o:find("mac") end
local function wr(path, s) local f = io.open(path, "wb"); if not f then return false end f:write(s); f:close(); return true end

function FD.mb(msg, title, typ)
  typ = math.floor(tonumber(typ) or 0)
  local b = BTN[typ]
  local icon = dir .. "img/flow_logo.icns"
  if not (b and is_mac() and reaper.ExecProcess and reaper.file_exists(icon)) then return MB0(msg, title, typ) end
  -- the text travels in files (UTF-8, read by AppleScript) – no quoting of the message in a command line
  local fm, ft, fs = TMP .. "flow_dialog_msg.txt", TMP .. "flow_dialog_title.txt", TMP .. "flow_dialog.applescript"
  local hu, fb = hu_on(), TMP .. "flow_dialog_keys.txt"
  if not (wr(fm, hu and FD.hu_text(tostring(msg or "")) or tostring(msg or "")) and wr(ft, tostring(title or "IYLAV"))) then return MB0(msg, title, typ) end
  local names = {}
  for i, e in ipairs(b) do names[i] = '"' .. e[1] .. '"' end
  local def = b[#b][1]
  local cancel = (b[1][1] == "Cancel") and ' cancel button "Cancel"' or ""
  local pre, post = "", "  return button returned of r"
  if hu then                                           -- the labels, too, travel in a file; the answer comes back as the key's number
    local lab, back = {}, {}
    for i, e in ipairs(b) do
      lab[i] = HU[e[1]]; names[i] = "item " .. i .. " of k"
      back[i] = '  if button returned of r is item ' .. i .. ' of k then return "' .. e[1] .. '"'
    end
    if not wr(fb, table.concat(lab, "\n")) then return MB0(msg, title, typ) end
    pre = 'set k to paragraphs of (do shell script "/bin/cat " & quoted form of "' .. fb .. '")'
    post = table.concat(back, "\n")
    def = #b
    cancel = (b[1][1] == "Cancel") and " cancel button 1" or ""
  end
  local src = table.concat({
    pre,
    'set m to do shell script "/bin/cat " & quoted form of "' .. fm .. '" without altering line endings',
    'set t to do shell script "/bin/cat " & quoted form of "' .. ft .. '"',
    'activate',
    'try',
    '  set r to display dialog m with title t buttons {' .. table.concat(names, ", ") .. '} default button ' .. (hu and def or '"' .. def .. '"') .. cancel ..
      ' with icon (POSIX file "' .. icon .. '")',
    post,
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
