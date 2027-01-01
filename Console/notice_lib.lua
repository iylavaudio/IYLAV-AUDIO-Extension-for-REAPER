-- IYLAV – notices in the Console look (instead of REAPER's / macOS's message box).
-- A small dark panel at the top of the track view with a teal accent bar. It does not block:
-- it fades after a few seconds, or a click on it closes it. Drawn as a LICE composite (js_ReaScriptAPI);
-- without js_ReaScriptAPI the native message box is used.
local N = {}
local S = {}
local okl, LG = pcall(dofile, (debug.getinfo(1, "S").source:match("^@(.*[\\/])") or "") .. "lang_lib.lua")

local function argb(r, g, b, a) return ((a or 255) << 24) | (r << 16) | (g << 8) | b end
local BG, BORDER, ACC = argb(30, 32, 38), argb(62, 66, 76), argb(26, 188, 152)
local TXT, SUB = argb(236, 238, 242), argb(160, 166, 178)

local function view()
  local m = reaper.GetMainHwnd()
  return m and reaper.JS_Window_FindChildByID(m, 1000)
end

local function release()
  if S.bm then
    if S.wnd and reaper.ValidatePtr(S.wnd, "HWND*") then reaper.JS_Composite_Unlink(S.wnd, S.bm, true) end
    reaper.JS_LICE_DestroyBitmap(S.bm)
  end
  if S.font then reaper.JS_LICE_DestroyFont(S.font) end
  if S.font2 then reaper.JS_LICE_DestroyFont(S.font2) end
  S.bm, S.font, S.font2, S.wnd = nil, nil, nil, nil
end

-- text: first line bold-ish (white), further lines grey; secs: how long it stays (default 4.5)
function N.show(text, secs)
  if okl and LG and LG.lang() == "hu" then text = LG.trmb(text) end
  -- the Console Mixer (often on the other monitor) shows the same notice in its own window
  reaper.SetExtState("Console", "notice_mx", string.format("%.3f", reaper.time_precise() + math.max(6, secs or 4.5)) .. "\t" .. text, false)
  if not (reaper.JS_Composite and reaper.JS_LICE_CreateBitmap) then
    reaper.MB(text, "", 0)
    return
  end
  release()
  S.text, S.until_t, S.drawn = text, reaper.time_precise() + (secs or 4.5), false
end

function N.hide() release(); S.text = nil end

local function font(px, weight)
  local f = reaper.JS_LICE_CreateFont()
  local gdi = reaper.JS_GDI_CreateFont(px, weight or 400, 0, 0, 0, 0, "Arial")
  reaper.JS_LICE_SetFontFromGDI(f, gdi, "")
  reaper.JS_GDI_DeleteObject(gdi)
  return f
end

local function draw()
  local wnd = view()
  if not wnd then return false end
  local _, vw = reaper.JS_Window_GetClientSize(wnd)
  vw = vw or 800
  local lines = {}
  for ln in (S.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = ln end
  local fs1, fs2 = 15, 13
  local tw, lh1, lh2 = 0, 0, 0
  for i, ln in ipairs(lines) do
    gfx.setfont(1, "Arial", i == 1 and fs1 or fs2, i == 1 and string.byte("b") or 0)
    local w, h = gfx.measurestr(ln)
    tw = math.max(tw, w)
    if i == 1 then lh1 = h else lh2 = math.max(lh2, h) end
  end
  local padx, pady, bar = 18, 12, 4
  local w = math.min(vw - 20, math.floor(tw) + padx * 2 + bar)
  local h = pady * 2 + lh1 + (#lines - 1) * (lh2 + 3)
  local x, y = math.floor((vw - w) / 2), 14
  S.bm = reaper.JS_LICE_CreateBitmap(true, w, h)
  S.font, S.font2 = font(fs1, 700), font(fs2, 400)
  local bm = S.bm
  reaper.JS_LICE_Clear(bm, 0)
  reaper.JS_LICE_FillRect(bm, 0, 0, w, h, BG, 0.97, 0)
  reaper.JS_LICE_FillRect(bm, 0, 0, w, 1, BORDER, 1, 0)
  reaper.JS_LICE_FillRect(bm, 0, h - 1, w, 1, BORDER, 1, 0)
  reaper.JS_LICE_FillRect(bm, w - 1, 0, 1, h, BORDER, 1, 0)
  reaper.JS_LICE_FillRect(bm, 0, 0, bar, h, ACC, 1, 0)
  local ty = pady
  for i, ln in ipairs(lines) do
    local f = i == 1 and S.font or S.font2
    reaper.JS_LICE_SetFontColor(f, i == 1 and TXT or SUB)
    reaper.JS_LICE_DrawText(bm, f, ln, #ln, bar + padx, ty, w, h)
    ty = ty + (i == 1 and lh1 or lh2) + 3
  end
  reaper.JS_Composite(wnd, x, y, w, h, bm, 0, 0, w, h)
  reaper.JS_Window_InvalidateRect(wnd, x, y, x + w, y + h, true)
  S.wnd, S.x, S.y, S.w, S.h = wnd, x, y, w, h
  return true
end

-- called by the engine every cycle
function N.tick()
  if not S.text then return end
  local now = reaper.time_precise()
  if not S.drawn then S.drawn = draw(); if not S.drawn then return end end
  -- a click on the panel closes it
  if reaper.JS_Mouse_GetState(1) & 1 == 1 and S.wnd then
    local mx, my = reaper.GetMousePosition()
    local cx, cy = reaper.JS_Window_ScreenToClient(S.wnd, mx, my)
    if cx >= S.x and cx < S.x + S.w and cy >= S.y and cy < S.y + S.h then S.until_t = now end
  end
  if now >= S.until_t then
    local wnd, x, y, w, h = S.wnd, S.x, S.y, S.w, S.h
    N.hide()
    if wnd and reaper.ValidatePtr(wnd, "HWND*") then reaper.JS_Window_InvalidateRect(wnd, x, y, x + w, y + h, true) end
  end
end

return N
