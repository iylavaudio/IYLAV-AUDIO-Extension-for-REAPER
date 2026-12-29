-- report_lib.lua  –  "Report a problem": puts a short problem report together and opens it as an e-mail to IYLAV in the user's own
-- mail program. IYLAV itself sends nothing: the user sees the e-mail and presses Send. The files for it (report.txt with the last
-- lines of IYLAV's logs, screenshot.jpg if there is one) are saved in a folder on the Desktop, which Finder shows for dragging in.
-- Home-folder paths and anything that looks like an e-mail address are removed from the logs.
local R = {}
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local TMP = os.getenv("TMPDIR") or "/tmp/"
if not TMP:match("/$") then TMP = TMP .. "/" end
R.TITLE = "IYLAV – Report a problem"
R.ADDRESS = "support@iylavaudio.com"

local function readf(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function tail(p, n)
  local s = readf(p); if not s then return "(none)" end
  local lines = {}
  for l in s:gmatch("[^\n]*") do lines[#lines + 1] = l end
  local out = {}
  for i = math.max(1, #lines - n), #lines do out[#out + 1] = lines[i] end
  return table.concat(out, "\n")
end
-- személyes adatok ki: home mappa, felhasználónév, e-mail-szerű szövegek, kulcsok
local function clean(s)
  s = tostring(s or "")
  local home = os.getenv("HOME") or ""
  if home ~= "" then s = s:gsub(home:gsub("%p", "%%%0"), "~") end
  s = s:gsub("/Users/[^/%s]+", "/Users/~")
  s = s:gsub("[%w%._%%%+%-]+@[%w%.%-]+%.%a%a+", "<e-mail removed>")
  s = s:gsub("github_pat_[%w_]+", "<key removed>"):gsub("ghp_[%w]+", "<key removed>")
  return s
end
-- for a mailto link: everything but plain letters and digits as %XX (UTF-8 bytes); so nothing in the text can reach the shell
local function enc(s) return (s:gsub("\r", ""):gsub("\n", "\r\n"):gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end)) end
R.enc = enc
-- at most n bytes, never cut inside a letter
local function cut(s, n) if #s <= n then return s end s = s:sub(1, n); while #s > 0 and s:byte(-1) >= 128 and s:byte(-1) < 192 do s = s:sub(1, -2) end
  if #s > 0 and s:byte(-1) >= 192 then s = s:sub(1, -2) end return s .. "…" end

-- every log IYLAV writes (~/Reaper/Console): the last lines of each, cleaned
local function all_logs(logs)
  local names, seen = {}, {}
  for _, n in ipairs({ "install.log", "updater.log", "selftest_log.txt", "restart.log", "mixer_error.txt", "engine_error.txt" }) do names[#names + 1] = n; seen[n] = true end
  local i = 0
  while true do
    local f = reaper.EnumerateFiles(logs, i); if not f then break end
    if not seen[f] and (f:match("%.log$") or f:match("_log%.txt$") or f:match("_log_prev%.txt$")) then names[#names + 1] = f; seen[f] = true end
    i = i + 1
  end
  local out, total = {}, 0
  for _, n in ipairs(names) do
    local p = logs .. n
    if reaper.file_exists(p) then
      local lines = (n == "install.log" or n == "selftest_log.txt") and 60 or 30
      local t = clean(tail(p, lines))
      if #t > 6000 then t = "…" .. t:sub(-6000) end
      if total + #t > 200000 then out[#out + 1] = "\n(" .. n .. ": left out, the report is full)\n"; break end
      total = total + #t
      out[#out + 1] = "===== " .. n .. " (last lines) =====\n" .. t .. "\n"
    end
  end
  return table.concat(out, "\n")
end

-- screenshot: a menu – take one now (drag an area, or Space + click a window) / choose an image file / none.
-- It is made smaller (JPEG, max 1600 px) and saved beside the report.
local function get_screenshot()
  -- a small menu: take a screenshot now / choose an image file (file browser) / none
  local own = (gfx.w or 0) <= 0
  if own then gfx.init(R.TITLE, 1, 1, 0, 200, 200) end
  gfx.x, gfx.y = own and 0 or gfx.mouse_x, own and 0 or gfx.mouse_y
  local c = gfx.showmenu("#Add a screenshot to the report?||Take a screenshot now|Choose an image file…||No screenshot")
  if own then gfx.quit() end
  local r = c == 2 and 6 or (c == 3 and 7 or 2)
  if r == 2 then return nil end
  if r == 6 then
    reaper.MB("Drag over the area you want to show (or press Space and click a window). Esc cancels.\n\n"
      .. "Only send what you are happy to share – the picture goes with the report.", R.TITLE, 0)
  end
  local src = TMP .. "flow_report_shot_" .. math.random(100000, 999999) .. ".png"
  if r == 6 then
    reaper.ExecProcess('/usr/sbin/screencapture -i -x "' .. src .. '"', 180000)
    if not reaper.file_exists(src) then return nil end
  else
    local ok, fn = reaper.GetUserFileNameForRead("", "Choose the screenshot", "png")
    if not ok or fn == "" then return nil end
    src = fn
  end
  local jpg = TMP .. "flow_report_shot_" .. math.random(100000, 999999) .. ".jpg"
  reaper.ExecProcess('/usr/bin/sips -s format jpeg -s formatOptions 60 -Z 1600 "' .. src .. '" --out "' .. jpg .. '"', 30000)
  if r == 6 then os.remove(src) end
  return reaper.file_exists(jpg) and jpg or nil
end

function R.run()
  local ok, vals = reaper.GetUserInputs(R.TITLE, 3,
    "What went wrong (short):,What did you do just before it:,Does it happen again? (yes / no / sometimes),extrawidth=420",
    ",,")
  if not ok then return end
  local what, before, again = vals:match("^(.-),(.-),(.*)$")
  what = (what or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if what == "" then reaper.MB("Please write a few words about what went wrong.", R.TITLE, 0) return end
  local shot = get_screenshot()
  local ver = (readf(dir .. "VERSION") or "?"):gsub("%s", "")
  local osv = (reaper.ExecProcess("/usr/bin/sw_vers -productVersion", 5000) or ""):match("\n?([%d%.]+)%s*$") or "?"
  local home = os.getenv("HOME") or ""
  local logs = home .. "/Reaper/Console/"
  local st = readf(logs .. "selftest_log.txt") or ""
  local stsum = st:match("SUMMARY:[^\n]*") or "(no self-test yet)"
  local head = "What went wrong: " .. clean(what) .. "\n\nJust before: " .. clean(before or "") .. "\n\nHappens again: " .. clean(again or "")
    .. "\n\nIYLAV " .. ver .. ", REAPER " .. reaper.GetAppVersion() .. ", macOS " .. osv
    .. ", language " .. (reaper.GetExtState("Console", "lang") == "hu" and "hu" or "en") .. "\nSelf-test: " .. stsum .. "\n"
  if reaper.MB("IYLAV prepares an e-mail to " .. R.ADDRESS .. " in your mail program. Nothing is sent until you press Send there.\n\n"
      .. "It contains: your text, the versions of IYLAV, REAPER and macOS and the self-test result. The last lines of IYLAV's log files "
      .. "(home folder paths and e-mail addresses removed)" .. (shot and " and your screenshot" or "") .. " are saved in a folder on your Desktop: please drag "
      .. "these files into the e-mail.\n\nYour e-mail address is visible to IYLAV as the sender. It is used only to answer you.\n\nGo on?", R.TITLE, 4) ~= 6 then
    if shot then os.remove(shot) end
    return
  end
  local folder = home .. "/Desktop/IYLAV report " .. os.date("%Y-%m-%d %H-%M-%S")
  reaper.RecursiveCreateDirectory(folder, 0)
  local f = io.open(folder .. "/report.txt", "w")
  if not f then
    if shot then os.remove(shot) end
    reaper.MB("The report could not be saved on the Desktop.", R.TITLE, 0) return
  end
  f:write(head, "\n", all_logs(logs)); f:close()
  if shot then
    local a = io.open(shot, "rb"); local s = a and a:read("a"); if a then a:close() end
    local o = s and io.open(folder .. "/screenshot.jpg", "wb"); if o then o:write(s); o:close() end
    os.remove(shot)
  end
  local hu = reaper.GetExtState("Console", "lang") == "hu"
  local body = cut(head, 3000) .. "\n" .. (hu and "(Kérlek, húzd ide az asztalon lévő „IYLAV report” mappa fájljait.)" or "(Please drag the files of the folder \"IYLAV report\" on the Desktop in here.)") .. "\n"
  local url = "mailto:" .. R.ADDRESS .. "?subject=" .. enc("[IYLAV " .. ver .. "] " .. cut(clean(what), 80)) .. "&body=" .. enc(body)
  reaper.ExecProcess('/usr/bin/open -R "' .. folder .. '/report.txt"', 5000)
  local r = reaper.ExecProcess('/usr/bin/open "' .. url .. '"', 10000)
  if not r or r:match("^(%-?%d+)") ~= "0" then
    reaper.MB("No mail program answered. Please write to " .. R.ADDRESS .. " and attach the files of the folder \"IYLAV report\" on your Desktop.", R.TITLE, 0)
  end
end

return R
