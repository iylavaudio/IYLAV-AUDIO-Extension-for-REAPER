-- theme_lib.lua  –  the "Console Modern" colours and image theme for REAPER's main window.
-- The colours are set over the theme with REAPER's own API (SetThemeColor); the Engine applies them at every start.
-- Off: Console right-click > "Console Modern theme for REAPER".
local T = {}

-- { ini key, R, G, B }
-- the hardware look (2026-12-26): cream lettering and accent, orange playhead; the backgrounds are the graphite of the
-- Console's own panel
T.COLORS = {
  -- ablak-keret, dokkoló és fül-háttér (ezek látszottak világos keretként a TCP körül)
  { "docker_bg", 38, 39, 41 }, { "docker_selface", 50, 52, 54 }, { "docker_unselface", 38, 39, 41 },
  { "docker_text", 242, 233, 213 }, { "docker_text_sel", 255, 255, 255 }, { "docker_shadow", 12, 11, 11 },
  { "windowtab_bg", 33, 33, 35 }, 
  { "col_main_bg2", 38, 39, 41 },  { "col_main_text2", 236, 227, 208 },
  { "col_main_text", 236, 227, 208 }, { "col_main_textshadow", 10, 9, 9 }, { "col_main_3dhl", 79, 76, 73 },
  { "col_main_3dsh", 12, 11, 11 }, { "col_main_resize2", 55, 56, 59 }, { "col_main_editbk", 33, 33, 35 },
  { "genlist_bg", 38, 39, 41 }, { "genlist_fg", 242, 233, 213 }, { "genlist_grid", 48, 50, 52 },
  { "genlist_selbg", 104, 95, 80 }, { "genlist_selfg", 255, 255, 255 }, { "genlist_seliabg", 57, 59, 62 },
  { "genlist_seliafg", 242, 233, 213 }, { "genlist_hilite", 236, 228, 208 }, { "genlist_hilite_sel", 255, 246, 225 },
  { "col_toolbar_text", 236, 227, 208 }, { "col_toolbar_text_on", 236, 228, 208 }, { "col_toolbar_frame", 28, 29, 30 },
  { "col_buttonbg", 54, 55, 58 }, { "io_text", 242, 233, 213 }, { "io_3dhl", 79, 76, 73 },
  { "io_3dsh", 12, 11, 11 }, { "col_trans_bg", 38, 39, 41 }, { "col_trans_fg", 255, 246, 225 },
  { "col_transport_editbk", 33, 33, 35 }, { "playrate_edited", 255, 160, 80 }, { "col_tracklistbg", 38, 39, 41 },
  { "col_arrangebg", 38, 39, 41 }, { "col_tr1_bg", 48, 49, 51 }, { "col_tr2_bg", 52, 54, 56 },
  { "selcol_tr1_bg", 74, 72, 65 }, { "selcol_tr2_bg", 78, 75, 69 }, { "col_tr1_divline", 28, 29, 30 },
  { "col_tr2_divline", 28, 29, 30 }, { "col_envlane1_divline", 34, 34, 36 }, { "col_envlane2_divline", 34, 34, 36 },
  { "col_tcp_text", 236, 227, 208 }, { "col_tcp_textsel", 255, 255, 255 }, { "col_seltrack", 89, 86, 78 },
   { "col_mixerbg", 38, 39, 41 }, { "col_tr1_itembgsel", 89, 86, 78 },
  { "col_tr2_itembgsel", 89, 86, 78 }, { "col_tr1_peaks", 255, 247, 226 }, { "col_tr2_peaks", 255, 247, 226 },
   { "col_tr2_ps2", 255, 255, 255 }, { "col_peaksedge", 19, 19, 18 },
  { "col_peaksedge2", 19, 19, 18 }, { "col_peaksedgesel", 19, 19, 18 }, { "col_peaksedgesel2", 19, 19, 18 },
  { "col_peaksfade", 255, 160, 80 }, { "col_peaksfade2", 255, 160, 80 }, { "col_mi_bg", 47, 49, 51 },
  { "col_mi_bg2", 52, 53, 56 }, { "col_mi_label", 242, 233, 213 }, { "col_mi_label_sel", 255, 255, 255 },
  { "col_mi_label_float", 242, 233, 213 }, { "col_mi_label_float_sel", 255, 255, 255 }, { "col_mi_fades", 255, 160, 80 },
  { "fadezone_color", 255, 160, 80 }, { "fadearea_color", 255, 160, 80 }, { "col_tl_bg", 33, 33, 35 },
  { "col_tl_fg", 241, 232, 213 }, { "col_tl_fg2", 192, 185, 169 }, { "col_tl_bgsel", 104, 95, 80 },
  { "col_tl_bgsel2", 92, 89, 82 }, { "col_gridlines", 111, 107, 100 }, { "col_gridlines2", 74, 72, 68 },
  { "col_gridlines3", 59, 60, 63 }, { "arrange_vgrid", 45, 46, 49 }, { "col_cursor", 242, 233, 213 },
  { "col_cursor2", 242, 233, 213 }, { "playcursor_color", 240, 153, 102 }, { "marker", 236, 228, 208 },
  { "region", 104, 95, 80 }, { "marker_lane_bg", 33, 33, 35 }, { "region_lane_bg", 33, 33, 35 },
  { "marker_lane_text", 242, 233, 213 }, { "region_lane_text", 242, 233, 213 }, { "ts_lane_bg", 33, 33, 35 },
  { "ts_lane_text", 242, 233, 213 }, { "col_tsigmark", 236, 228, 208 }, { "col_vubot", 88, 190, 80 },
  { "col_vumid", 240, 153, 102 }, { "col_vutop", 240, 82, 66 }, { "col_vuclip", 255, 50, 45 },
  { "col_vuintcol", 18, 18, 17 }, { "col_vudoint", 236, 228, 208 }, { "vu_gr_bgcol", 18, 18, 17 },
  { "vu_gr_fgcol", 236, 228, 208 }, { "marquee_fill", 236, 228, 208 }, { "marquee_outline", 236, 228, 208 },
  -- 2026-12-19: light waveform with a dark edge – readable on every item colour
  { "col_tr1_ps2", 255, 255, 255 },
}

T.EXT = "Console"

function T.enabled() return reaper.GetExtState(T.EXT, "theme") ~= "0" end

local function refresh()
  if reaper.ThemeLayout_RefreshAll then reaper.ThemeLayout_RefreshAll() end
  reaper.UpdateArrange()
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateTimeline()
end

-- alkalmazás; visszaadja az ismeretlen kulcsokat (ezeket az adott REAPER-verzió nem ismeri)
function T.apply()
  if not reaper.SetThemeColor then return { "SetThemeColor API missing (REAPER 6.x or newer needed)" } end
  local bad = {}
  for _, c in ipairs(T.COLORS) do
    local r = reaper.SetThemeColor(c[1], reaper.ColorToNative(c[2], c[3], c[4]), 0)
    if r == -1 then bad[#bad + 1] = c[1] end
  end
  T.apply_fxwin()
  refresh()
  return bad
end

-- FX chain / FX windows and other dialogs: themed (Console colours) instead of the plain macOS dark grey.
-- REAPER's "col_nodarkmodemiscwnd" = "do not use window theming on dark mode" for misc windows; 1 = the
-- windows take the theme's window / list colours. ExtState Console/fxwin_theme = "0" switches it back.
function T.apply_fxwin()
  if not reaper.SetThemeColor then return end
  -- 1.101.17: off by default – on macOS it changed nothing visible (the windows stay the system grey); "1" tries it
  local on = reaper.GetExtState("Console", "fxwin_theme") == "1"
  reaper.SetThemeColor("col_nodarkmodemiscwnd", on and 1 or 0, 0)
end

-- visszaállítás a téma saját színeire
function T.restore()
  if not reaper.SetThemeColor then return end
  for _, c in ipairs(T.COLORS) do reaper.SetThemeColor(c[1], -1, 0) end
  reaper.SetThemeColor("col_nodarkmodemiscwnd", -1, 0)
  refresh()
end

-- ---------------------------------------------------------------------------------------
-- Console Modern image theme: the Default 7 theme with our images (SetThemeColor cannot recolor images).
T.THEME_NAME = "Console_Modern.ReaperThemeZip"
T.THEME_VER  = "18"   -- 18: graphite backgrounds (tools/graphite_theme.py); 17: the hardware look (2026-12-26): warm greys, cream accent (tools/warm_theme.py)
function T.theme_name() return T.THEME_NAME end
local SEP = package.config:sub(1, 1)

local function fsize(path)
  local f = io.open(path, "rb"); if not f then return nil end
  local n = f:seek("end"); f:close(); return n
end

local function copy(src, dst)
  local a = io.open(src, "rb"); if not a then return false end
  local data = a:read("a"); a:close()
  local b = io.open(dst, "wb"); if not b then return false end
  b:write(data); b:close(); return true
end

function T.theme_dest()
  return reaper.GetResourcePath() .. SEP .. "ColorThemes" .. SEP .. T.theme_name()
end

-- copy the bundled theme next to REAPER's themes (if missing or changed)
function T.install_theme(script_dir)
  local src = script_dir .. "theme" .. SEP .. T.theme_name()
  local ssz = fsize(src); if not ssz then return nil end
  local dst = T.theme_dest()
  -- tartalom szerint hasonlít (egy azonos méretű, de javított téma is felmásolódjon)
  local same = false
  if fsize(dst) == ssz then
    local a, b = io.open(src, "rb"), io.open(dst, "rb")
    if a and b then same = a:read("a") == b:read("a") end
    if a then a:close() end
    if b then b:close() end
  end
  if not same then
    reaper.RecursiveCreateDirectory(reaper.GetResourcePath() .. SEP .. "ColorThemes", 0)
    if not copy(src, dst) then return nil end
    -- ha éppen ez a téma aktív, töltse be újra a frissített fájlt
    if reaper.OpenColorThemeFile and T.current_theme() == dst then reaper.OpenColorThemeFile(dst) end
    return dst, true
  end
  return dst, false
end

function T.current_theme()
  return reaper.GetLastColorThemeFile and reaper.GetLastColorThemeFile() or ""
end

function T.is_our_theme(tf)
  tf = tf or T.current_theme()
  return tf:find("Console_Modern", 1, true) ~= nil
end

-- a téma (Default 7 Theme Adjuster) paramétereinek kiolvasása / visszaírása név szerint,
-- hogy az amber-ikonos változat pontosan úgy nézzen ki, mint a felhasználó eredeti témája
function T.read_params()
  local out = {}
  if not reaper.ThemeLayout_GetParameter then return out end
  for i = 0, 1999 do
    local name, _, val = reaper.ThemeLayout_GetParameter(i)
    if not name then break end
    if val then out[name] = val end
  end
  return out
end

function T.write_params(vals)
  if not (vals and reaper.ThemeLayout_GetParameter and reaper.ThemeLayout_SetParameter) then return 0 end
  local n = 0
  for i = 0, 1999 do
    local name, _, val = reaper.ThemeLayout_GetParameter(i)
    if not name then break end
    local want = vals[name]
    if want and want ~= val then reaper.ThemeLayout_SetParameter(i, want, true); n = n + 1 end
  end
  if reaper.ThemeLayout_RefreshAll then reaper.ThemeLayout_RefreshAll() end
  return n
end

T.pending_params = nil   -- az Engine egy kicsit később még egyszer visszaírja (biztonsági kör)

-- switch to the Console Modern image theme once per theme version. The user's own theme settings are carried over; a theme picked later is respected.
function T.ensure_image_theme(script_dir, force)
  if not T.enabled() then return end
  local dst = T.install_theme(script_dir); if not dst then return end
  local ver = T.THEME_VER .. "m"
  if not force and reaper.GetExtState(T.EXT, "tape_ver") == ver then return end
  if not reaper.OpenColorThemeFile then return end
  local cur = T.current_theme()
  if T.is_our_theme(cur) then
    -- régebbi verzió már átváltott: vissza az eredetire, hogy annak beállításait átvehessük
    local prev = reaper.GetExtState(T.EXT, "prev_theme")
    if prev ~= "" and reaper.file_exists(prev) then reaper.OpenColorThemeFile(prev); cur = prev end
    -- (ha nincs eredeti, a jelenlegi Console-téma beállításait visszük át)
  elseif cur ~= "" then
    reaper.SetExtState(T.EXT, "prev_theme", cur, true)
  end
  local params = T.read_params()
  -- a Console stílusa: sötét TCP-háttér, erősebb sávszín a névmezőn (a Theme Adjusterben átállítható)
  params.tcpBgColR, params.tcpBgColG, params.tcpBgColB = 50, 51, 53
  params.customColorDepthParam, params.colorTrackLabels = 22, 0   -- 2026-12-19: calmer panels, names in light text (coloured names were unreadable)
  -- transport, master / envelope / mixer panelek háttere is a Console sötétjére
  params.transBgColR, params.transBgColG, params.transBgColB = 38, 39, 41
  params.transStatusColR, params.transStatusColG, params.transStatusColB = 38, 39, 41
  params.masterTcpBgColR, params.masterTcpBgColG, params.masterTcpBgColB = 50, 51, 53
  params.envcpBgColR, params.envcpBgColG, params.envcpBgColB = 50, 51, 53
  params.mcpBgColR, params.mcpBgColG, params.mcpBgColB = 50, 51, 53
  params.masterMcpBgColR, params.masterMcpBgColG, params.masterMcpBgColB = 50, 51, 53
  reaper.SetExtState(T.EXT, "tape_ver", ver, true)
  reaper.OpenColorThemeFile(dst)
  T.write_params(params)
  T.pending_params = params
end

function T.restore_prev_theme()
  local prev = reaper.GetExtState(T.EXT, "prev_theme")
  if prev ~= "" and T.is_our_theme() and reaper.file_exists(prev) and reaper.OpenColorThemeFile then
    reaper.OpenColorThemeFile(prev)
  end
end

function T.set_enabled(on, script_dir)
  reaper.SetExtState(T.EXT, "theme", on and "1" or "0", true)
  if on then
    if script_dir then T.ensure_image_theme(script_dir, true) end
    T.apply()
  else
    T.restore(); T.restore_prev_theme()
  end
end

return T
