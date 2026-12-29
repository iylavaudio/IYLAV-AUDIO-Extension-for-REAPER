-- IYLAV - Waveform edit: REAPER's own sample edits in one menu. Everything is REAPER's; the recorded file is never changed, the edits are in the project.
local dir = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
local HU = false
do local ok, LG = pcall(dofile, dir .. "lang_lib.lua"); if ok and LG and LG.lang and LG.lang() == "hu" then HU = true end end
local function H(en, hu) return HU and hu or en end
local TITLE = "IYLAV – Waveform edit"
local function say(en, hu) reaper.MB(H(en, hu), TITLE, 0) end
-- REAPER's actions, checked by name: the numbers may change in a newer REAPER
local ACT = { draw = { 41668, "toggle sample edits active" }, click1 = { 43791, "1 ms spectral repair" }, click10 = { 43794, "10 ms spectral repair" },
  repair = { 43801, "spectral repair sample values in time selection for first selected item" }, silent = { 43797, "to zero in time selection for first selected item" },
  line = { 43800, "interpolated curve in time selection for first selected item" }, clear = { 43804, "delete all sample edits for first selected item" } }
local function run(k)
  local a = ACT[k]
  if reaper.kbd_getTextFromCmd then
    local nm = reaper.kbd_getTextFromCmd(a[1], reaper.SectionFromUniqueID and reaper.SectionFromUniqueID(0) or nil) or ""
    if nm ~= "" and not nm:lower():find(a[2], 1, true) then
      say("This REAPER does not have this function in its usual place. Look for \"sample edits\" in the Actions list.", "Ebben a REAPER-ben ez a funkció nem a megszokott helyén van. Keresd az Actions listában: „sample edits”.") return false
    end
  end
  reaper.Main_OnCommand(a[1], 0)
  return true
end
local mx, my = reaper.GetMousePosition()
local it = reaper.GetSelectedMediaItem(0, 0)
local tk = it and reaper.GetActiveTake(it)
if not tk or reaper.TakeIsMIDI(tk) then
  say("Select an audio item first: click it in the track view.", "Előbb jelölj ki egy hangfelvételt: kattints rá a sávon.") return
end
local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
local ts, te = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
local sel = te - ts > 0 and te > p and ts < e
local cur = reaper.GetCursorPosition()
local at = cur > p and cur < e and cur or sel and math.max(p, ts) or nil
local _, chunk = reaper.GetItemStateChunk(it, "", false)
local on = chunk:match("SAMPLEEDITS (%d)") == "1"
local EXT = "Console"
local back = reaper.GetExtState(EXT, "wave_view")
local need = H("  (put the edit cursor on the spot)", "  (állj a kurzorral a helyére)")
local needs = H("  (make a time selection)", "  (jelölj ki egy időszakaszt)")

local M = {}
local function add(en, hu, f, off, tick) M[#M + 1] = { (off and "#" or "") .. (tick and "!" or "") .. H(en, hu), f } end
local function sep() M[#M][1] = M[#M][1] .. "|" end
add("Draw into the waveform with the mouse" .. (at and "" or need), "Rajzolás a hullámformába egérrel" .. (at and "" or need), function()
  if on then run("draw") return end
  if reaper.CountSelectedMediaItems(0) > 1 then reaper.SelectAllMediaItems(0, false); reaper.SetMediaItemSelected(it, true) end
  if not run("draw") then return end
  local a, b = reaper.GetSet_ArrangeView2(0, false, 0, 0, 0, 0)
  if reaper.GetHZoomLevel() < 20000 then reaper.SetExtState(EXT, "wave_view", string.format("%.9f|%.9f", a, b), false) end
  if at ~= cur then reaper.SetEditCurPos(at, false, false) end
  -- far enough in to see and drag the single samples (about eight pixels each)
  local src = reaper.GetMediaItemTake_Source(tk); local sr = src and reaper.GetMediaSourceSampleRate(src) or 0
  reaper.adjustZoom((sr > 0 and sr or 48000) * 8, 1, true, 0)
end, not on and not at, on)
add("Zoom back", "Vissza a korábbi nagyításra", function()
  local a, b = back:match("^(.-)|(.*)$")
  if a then reaper.GetSet_ArrangeView2(0, true, 0, 0, tonumber(a), tonumber(b)) end
  reaper.DeleteExtState(EXT, "wave_view", false)
end, back == ""); sep()
add("Repair a click at the cursor (1 ms)…" .. (at == cur and "" or need), "Kattanás javítása a kurzornál (1 ms)…" .. (at == cur and "" or need), function() run("click1") end, at ~= cur)
add("Repair a longer fault at the cursor (10 ms)…" .. (at == cur and "" or need), "Hosszabb hiba javítása a kurzornál (10 ms)…" .. (at == cur and "" or need), function() run("click10") end, at ~= cur); sep()
add("Repair the time selection…" .. (sel and "" or needs), "Az időkijelölés javítása…" .. (sel and "" or needs), function() run("repair") end, not sel)
add("Smooth curve across the time selection" .. (sel and "" or needs), "Sima átmenet az időkijelölésen" .. (sel and "" or needs), function() run("line") end, not sel)
add("Silence in the time selection" .. (sel and "" or needs), "Csend az időkijelölésben" .. (sel and "" or needs), function() run("silent") end, not sel); sep()
add("Take every waveform edit out of this item", "Az összes rajzolás és javítás törlése erről az elemről", function() run("clear") end)
local s = {}; for _, m in ipairs(M) do s[#s + 1] = m[1] end
gfx.init(TITLE, 1, 1, 0, mx, my)
if reaper.JS_Window_Find then
  local h = reaper.JS_Window_Find(TITLE, true)
  if h then reaper.JS_Window_SetOpacity(h, "ALPHA", 0) end
end
gfx.x, gfx.y = 0, 0
local c = gfx.showmenu(table.concat(s, "|"))
gfx.quit()
if c > 0 and M[c] then M[c][2]() end
