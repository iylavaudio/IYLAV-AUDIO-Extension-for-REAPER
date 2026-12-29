-- IYLAV - Approve release: only for the person who approves IYLAV's releases (release_sign.sh does the work).
-- First run: makes the release key on this Mac. Later: shows the newest version waiting on GitHub and signs it after a Yes.
-- IYLAV installs only signed updates, so nobody else can bring code into the update channel, not even with the GitHub account.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local TITLE = "IYLAV – approve release"
if not (reaper.GetOS() or ""):match("OSX") and not (reaper.GetOS() or ""):match("mac") then reaper.MB("This works on macOS only.", TITLE, 0) return end
local TMP = os.getenv("TMPDIR") or "/tmp/"; if TMP:sub(-1) ~= "/" then TMP = TMP .. "/" end
local OUT = TMP .. "flow_release_out.txt"
local REL = (os.getenv("HOME") or "") .. "/Reaper/Console/release/"
local function run(args, limit, cb)
  os.remove(OUT)
  reaper.ExecProcess('/bin/sh "' .. dir .. 'release_sign.sh" ' .. args:gsub("OUT", function() return '"' .. OUT .. '"' end), -1)
  local t0 = reaper.time_precise()
  local function wait()
    local f = io.open(OUT, "r")
    if f then
      local s = f:read("a"); f:close(); os.remove(OUT)
      local e = s:match("error=([^\n]+)")
      if e then reaper.MB("Nothing was signed: " .. e .. ".", TITLE, 0) else cb(s) end
    elseif reaper.time_precise() - t0 > limit then reaper.MB("No answer – nothing was signed.", TITLE, 0)
    else reaper.defer(wait) end
  end
  wait()
end
if not reaper.file_exists(REL .. "release_key.pub") then
  if reaper.MB("Make the release key on this Mac?\n\nThe secret half stays in your macOS Keychain; macOS asks you every time it is used. "
      .. "The public half goes into IYLAV, so every installation can check that an update really comes from you.", TITLE, 4) ~= 6 then return end
  run("newkey OUT", 60, function() reaper.MB("The release key is ready.\n\nWrite in the chat: the key is ready.", TITLE, 0) end)
else
  run("prepare OUT", 330, function(s)
    local v, code, n = s:match("version=([^\n]+)"), s:match("code=([^\n]+)"), s:match("files=([^\n]+)")
    local notes = (s:match("files=[^\n]*\n(.*)$") or ""):gsub("%*%*", ""):gsub("%s+$", "")
    if reaper.MB("Version " .. tostring(v) .. "     (" .. tostring(n) .. " files)\n\nCODE:   " .. tostring(code) .. "\n\n"
        .. "Is this the same code that you got in the chat? If not, press No.\n\n" .. notes .. "\n\nApprove and sign this version?", TITLE, 4) ~= 6 then return end
    run("sign OUT " .. code, 180, function(r) reaper.MB("Version " .. (r:match("ok=([^\n]+)") or "?") .. " is signed.\n\nWrite in the chat: signed.", TITLE, 0) end)
  end)
end
