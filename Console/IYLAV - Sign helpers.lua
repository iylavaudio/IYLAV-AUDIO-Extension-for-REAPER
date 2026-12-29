-- IYLAV - Sign helpers: only for the person who approves IYLAV's releases (helpers_sign.sh does the work).
-- Builds the Console Listener and the AI helper, signs them with the Apple Developer ID in this Mac's
-- Keychain and has Apple check them, so nobody needs Apple's developer tools to use IYLAV. Missing steps are explained first.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local HU = false
do local ok, LG = pcall(dofile, dir .. "lang_lib.lua"); HU = ok and LG and LG.lang and LG.lang() == "hu" or false end
local function H(en, hu) return HU and hu or en end
local TITLE = "IYLAV – Apple Developer ID"
local OS = reaper.GetOS() or ""
if not OS:match("OSX") and not OS:match("mac") then reaper.MB("This works on macOS only.", TITLE, 0) return end
local TMP = os.getenv("TMPDIR") or "/tmp/"; if TMP:sub(-1) ~= "/" then TMP = TMP .. "/" end
local OUT = TMP .. "flow_helpers_out.txt"
local SH = '/bin/sh "' .. dir .. 'helpers_sign.sh" '
local function say(en, hu) reaper.MB(H(en, hu), TITLE, 0) end
local function ask(en, hu) return reaper.MB(H(en, hu), TITLE, 4) == 6 end
local function open(what) reaper.ExecProcess("/usr/bin/open " .. what, -1) end
local function run(args, limit, cb)
  os.remove(OUT)
  reaper.ExecProcess(SH .. args:gsub("OUT", function() return '"' .. OUT .. '"' end), -1)
  local t0 = reaper.time_precise()
  local function wait()
    local f = io.open(OUT, "r")
    if f then local s = f:read("a"); f:close(); os.remove(OUT); cb(s)
    elseif reaper.time_precise() - t0 > limit then say("No answer. Details: ~/Reaper/Console/helpers_sign.log", "Nem jött válasz. Részletek: ~/Reaper/Console/helpers_sign.log")
    else reaper.defer(wait) end
  end
  wait()
end
run("status OUT", 90, function(s)
  local tools, id, hash = s:match("tools=([^\n]*)"), s:match("identity=([^\n]*)") or "", s:match("hash=([^\n]*)") or ""
  if tools ~= "1" then
    say("Apple's developer tools are not complete (" .. tostring(tools) .. ").\n\nTerminal:   xcode-select --install",
      "Hiányos az Apple fejlesztői eszközkészlete (" .. tostring(tools) .. ").\n\nTerminál:   xcode-select --install") return
  end
  if hash == "" then
    if ask("There is no \"Developer ID Application\" certificate on this Mac yet.\n\n"
        .. "1. Keychain Access > menu Keychain Access > Certificate Assistant > Request a Certificate From a Certificate Authority…  –  your e-mail, \"Saved to disk\"\n"
        .. "2. On Apple's page choose Developer ID Application (G2 if it asks) and upload the saved file\n"
        .. "3. Download the certificate and double-click it, then choose this menu item again\n\nOpen Keychain Access and Apple's page now?",
        "Ezen a Macen még nincs „Developer ID Application” tanúsítvány.\n\n"
        .. "1. Kulcskarika-hozzáférés (Keychain Access) > a program menüje > Tanúsítványasszisztens > Tanúsítvány kérése hitelesítésszolgáltatótól…  –  az e-mail-címed, „Lemezre mentve”\n"
        .. "2. Az Apple oldalán válaszd a Developer ID Application lehetőséget (ha kérdezi: G2), és töltsd fel az elmentett fájlt\n"
        .. "3. Töltsd le a tanúsítványt, kattints rá duplán, majd válaszd újra ezt a menüpontot\n\nMegnyissam a Kulcskarika-hozzáférést és az Apple oldalát?") then
      open("-b com.apple.keychainaccess"); open("https://developer.apple.com/account/resources/certificates/add")
    end
    return
  end
  if s:match("profile=(%d)") ~= "1" then
    if ask("The certificate is here:\n" .. id .. "\n\nThe login for Apple's check is missing (or there is no internet). You need an app-specific password from account.apple.com. "
        .. "It is typed into Apple's own tool in Terminal and stays in your Keychain.\n\nOpen Terminal now? When it is done, choose this menu item again.",
        "A tanúsítvány megvan:\n" .. id .. "\n\nHiányzik a belépés az Apple ellenőrzéséhez (vagy nincs internet). Alkalmazásjelszó kell hozzá az account.apple.com oldalról. "
        .. "Ezt az Apple saját eszközébe írod be a Terminálban, és a kulcskarikádban marad.\n\nMegnyissam a Terminált? Ha kész, válaszd újra ezt a menüpontot.") then
      reaper.ExecProcess(SH .. "login", -1)
    end
    return
  end
  if not ask("Sign the helper programs with this certificate?\n\n" .. id .. "\n\nThis name will be readable by everyone in the shipped programs. "
      .. "macOS may ask for permission to use the key (Mac password, Allow). Then the programs are uploaded to Apple for the check; this takes a few minutes, you can go on working.",
      "Aláírod a segédprogramokat ezzel a tanúsítvánnyal?\n\n" .. id .. "\n\nEzt a nevet a kiadott programokból bárki kiolvashatja. "
      .. "A macOS engedélyt kérhet a kulcs használatára (Mac-jelszó, Engedélyezés). Ezután a programok felkerülnek az Apple-höz ellenőrzésre; ez pár perc, közben dolgozhatsz tovább.") then return end
  run("build OUT " .. hash, 3000, function(r)
    local e = r:match("error=([^\n]+)")
    if e then say("Not finished: " .. e .. ".\n\nTell it in the chat; the details are in ~/Reaper/Console/helpers_sign.log.",
      "Nem készült el: " .. e .. ".\n\nÍrd meg a chatben; a részletek itt vannak: ~/Reaper/Console/helpers_sign.log.")
    else say("The helper programs are signed and checked by Apple.\n\nWrite in the chat: the helpers are signed.",
      "A segédprogramok alá vannak írva, és az Apple ellenőrizte őket.\n\nÍrd meg a chatben: a segédprogramok alá vannak írva.") end
  end)
end)
