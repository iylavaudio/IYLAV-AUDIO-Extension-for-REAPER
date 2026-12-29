-- window_lib.lua  –  plugin-ablakok elhelyezése azon a képernyőn, ahol a Console Mixer ablaka van.
-- A Console Mixer folyamatosan közzéteszi az ablaka képernyő-koordinátáit (ExtState), a motor és a
-- könyvtárak ebből számolják ki, hova nyíljon egy plugin-ablak. Az ablakmozgatáshoz a js_ReaScriptAPI
-- bővítmény kell (ReaPack); nélküle az ablakok ott nyílnak meg, ahol a REAPER magától nyitná őket.
local W = {}

W.EXT, W.KEY = "ConsoleMixer", "screen"
W.HAS_JS = reaper.JS_Window_Move ~= nil and reaper.JS_Window_GetRect ~= nil

-- a Console Mixer írja (minden képkockában); x1,y1 = kliens bal felső, x2,y2 = jobb alsó sarok
function W.publish(x1, y1, x2, y2)
  reaper.SetExtState(W.EXT, W.KEY, string.format("%d,%d,%d,%d,%.3f", x1, y1, x2, y2, reaper.time_precise()), false)
end
function W.unpublish() reaper.DeleteExtState(W.EXT, W.KEY, false) end

-- a Console Mixer ablaka (ha nyitva van): x1, y1, x2, y2 (a rendszer saját koordinátáiban)
function W.console_rect()
  local s = reaper.GetExtState(W.EXT, W.KEY)
  local x1, y1, x2, y2, t = s:match("^(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+),([%d%.]+)$")
  if not x1 then return nil end
  if reaper.time_precise() - tonumber(t) > 3 then return nil end       -- az ablak már nincs nyitva
  return tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2)
end

-- annak a monitornak a munkaterülete, ahol a Console Mixer van (ha nincs nyitva: az elsődleges monitor)
-- visszaad: bal, jobb, felső, alsó (vizuálisan), flipped = macOS-en a y felfelé nő
function W.viewport()
  local x1, y1, x2, y2 = W.console_rect()
  local l, t, r, b
  if x1 then
    x1, y1, x2, y2 = math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2)
    l, t, r, b = reaper.my_getViewport(x1, y1, x2, y2, x1, y1, x2, y2, true)
  else
    l, t, r, b = reaper.my_getViewport(0, 0, 0, 0, 0, 0, 0, 0, true)
  end
  return l, t, r, b
end

local function clamp(v, a, b) if a > b then a, b = b, a end return math.max(a, math.min(b, v)) end

-- egy ablak megadott helyre és méretre (x, y = vizuális bal felső sarok a viewport() rendszerében)
function W.place_rect(hwnd, x, y, w, h)
  if not W.HAS_JS or not hwnd then return false end
  local ok, l, t, r, b = reaper.JS_Window_GetRect(hwnd)
  local flipped = ok and t > b
  if flipped then
    -- y itt a vizuális felső él; macOS-en a felső él koordinátája a nagyobb szám
    reaper.JS_Window_SetPosition(hwnd, math.floor(x), math.floor(y + h), math.floor(w), math.floor(h))
  else
    reaper.JS_Window_SetPosition(hwnd, math.floor(x), math.floor(y), math.floor(w), math.floor(h))
  end
  return true
end

-- ---------------------------------------------------------------- REAPER főablak kitöltése
-- A főablakot a saját monitora munkaterületére (menüsor és Dock nélkül) méretezi. Mivel a macOS
-- fordított y-koordinátát használ, a beállítás után visszaolvassa az ablak helyét; ha nem stimmel, a
-- másik koordináta-értelmezéssel próbálja újra, és a bevált módot megjegyzi.
local function rect_ok(hwnd, L, T, R, B)
  local ok, l, t, r, b = reaper.JS_Window_GetRect(hwnd)
  if not ok then return false end
  local x1, x2 = math.min(l, r), math.max(l, r)
  local y1, y2 = math.min(t, b), math.max(t, b)
  return math.abs(x1 - L) <= 12 and math.abs(x2 - R) <= 12 and math.abs(y1 - T) <= 40 and math.abs(y2 - B) <= 40
end

-- egy (felső szintű) ablak kitöltse annak a monitornak a munkaterületét, amelyen éppen van
function W.maximize(hwnd)
  if not W.HAS_JS or not reaper.JS_Window_SetPosition or not hwnd then return false end
  local ok, l, t, r, b = reaper.JS_Window_GetRect(hwnd)
  if not ok then return false end
  l, t, r, b = math.floor(l), math.floor(t), math.floor(r), math.floor(b)
  local vl, vt, vr, vb = reaper.my_getViewport(l, t, r, b, l, t, r, b, true)
  local L, R = math.min(vl, vr), math.max(vl, vr)
  local T, B = math.min(vt, vb), math.max(vt, vb)
  if rect_ok(hwnd, L, T, R, B) then return true end            -- már kitölti a képernyőt
  local w, h = R - L, B - T
  local pref = reaper.GetExtState("Console", "max_mode")
  local modes = pref == "B" and { "B", "T" } or { "T", "B" }
  for _, m in ipairs(modes) do
    reaper.JS_Window_SetPosition(hwnd, L, m == "T" and T or B, w, h)
    if rect_ok(hwnd, L, T, R, B) then
      reaper.SetExtState("Console", "max_mode", m, true)
      return true
    end
  end
  return false
end

-- egy névvel megadott REAPER-ablak (pl. "Mixer", "Console Mixer") lebegő, felső szintű ablaka;
-- ha a főablakba van dokkolva, nil (azt nem méretezzük)
function W.floating(title)
  if not W.HAS_JS or not reaper.JS_Window_Find then return nil end
  local h = reaper.JS_Window_Find(title, true)
  if not h then return nil end
  if reaper.JS_Window_IsVisible and not reaper.JS_Window_IsVisible(h) then return nil end
  local root = h
  if reaper.JS_Window_GetRoot then root = reaper.JS_Window_GetRoot(h) or h end
  local main = reaper.GetMainHwnd()
  if reaper.JS_Window_AddressFromHandle then
    if reaper.JS_Window_AddressFromHandle(root) == reaper.JS_Window_AddressFromHandle(main) then return nil end
  elseif root == main then
    return nil
  end
  return root
end

-- a REAPER főablakának visszaadja a fókuszt (macOS-en így a fő monitor menüsora lesz aktív)
function W.focus_main()
  local h = reaper.GetMainHwnd()
  if reaper.JS_Window_SetForeground then reaper.JS_Window_SetForeground(h) end
  if reaper.JS_Window_SetFocus then reaper.JS_Window_SetFocus(h) end
end

-- ---------------------------------------------------------------- monitorok
-- elsődleges monitor (a menüsoros, a 0,0 pontot tartalmazó) és egy második, ha van
local function vp(x1, y1, x2, y2)
  x1, y1, x2, y2 = math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2)   -- a REAPER egész számot vár
  local l, t, r, b = reaper.my_getViewport(x1, y1, x2, y2, x1, y1, x2, y2, true)
  return { math.min(l, r), math.min(t, b), math.max(l, r), math.max(t, b) }
end
local function same(a, b) return math.abs(a[1] - b[1]) < 4 and math.abs(a[2] - b[2]) < 4 and math.abs(a[3] - b[3]) < 4 end
function W.monitors()
  local p = vp(0, 0, 1, 1)
  local w, h = p[3] - p[1], p[4] - p[2]
  local probes = {
    { p[3] + 200, p[2] + h / 2 }, { p[1] - 200, p[2] + h / 2 },
    { p[1] + w / 2, p[4] + 200 }, { p[1] + w / 2, p[2] - 200 },
    { p[3] + 200, p[2] - 200 }, { p[1] - 200, p[4] + 200 },
  }
  for _, q in ipairs(probes) do
    local v = vp(q[1], q[2], q[1] + 1, q[2] + 1)
    if not same(v, p) then return p, v end
  end
  return p, nil
end

-- az alsó dokkoló sorszáma (ahol a REAPER mixer alapból van), dock-érték a gfx.init / gfx.dock számára
function W.bottom_dock()
  if reaper.DockGetPosition then
    for i = 0, 15 do
      if reaper.DockGetPosition(i) == 0 then return (i << 8) | 1 end
    end
  end
  return 1
end

-- ---------------------------------------------------------------- plug-in windows: ONE shared "last monitor"
-- every plug-in window opens centred on the monitor where the last plug-in window was dragged: ANY plug-in window.
-- Stored as that monitor's work area (ExtState Console/fxwin_mon, persistent). If that monitor is gone (another
-- setup, unplugged), the window is centred on the main monitor instead.
function W.monitor_at(x, y) return vp(x, y, x + 1, y + 1) end
function W.fx_monitor_set(m)
  reaper.SetExtState("Console", "fxwin_mon", string.format("%d,%d,%d,%d", m[1], m[2], m[3], m[4]), true)
end
function W.fx_monitor()
  local s = reaper.GetExtState("Console", "fxwin_mon")
  local a, b, c, d = s:match("^(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+)$")
  if not a then return nil end
  local m = { tonumber(a), tonumber(b), tonumber(c), tonumber(d) }
  local now = W.monitor_at((m[1] + m[3]) / 2, (m[2] + m[4]) / 2)
  if same(now, m) and math.abs(now[4] - m[4]) < 4 then return m end
  return (W.monitors())                                    -- that monitor is not there now: the main monitor
end
-- centre a window on monitor m ({l, t, r, b}, visual top-left / bottom-right); n = small cascade step
function W.place_on(hwnd, m, n)
  if not W.HAS_JS or not hwnd or not m then return false end
  local ok, l, t, r, b = reaper.JS_Window_GetRect(hwnd)
  if not ok then return false end
  local ww, wh = math.abs(r - l), math.abs(b - t)
  local flipped = t > b                                   -- macOS: the "top" value is the larger one
  local off = ((n or 0) % 6) * 26
  local nl = clamp((m[1] + m[3]) / 2 - ww / 2 + off, m[1], m[3] - ww)
  local top = clamp((m[2] + m[4]) / 2 - wh / 2 + off, m[2], m[4] - wh)    -- visual top edge
  local nt = top
  if flipped then
    -- macOS (y grows upwards in JS_Window_*): the window's top coordinate, mirrored inside the monitor
    nt = m[2] + m[4] - top
  end
  reaper.JS_Window_Move(hwnd, math.floor(nl), math.floor(nt))
  return true
end

return W
