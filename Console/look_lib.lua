-- look_lib.lua – IYLAV: the hardware look for every IYLAV window drawn with gfx (docs/DESIGN_SYSTEM.md).
-- Brushed metal, bakelite knobs, cream lettering, dark wells; light from the top left, no glow. Since 2026-12-26 the only look.
-- Pictures (Console/skin/hw_*.png) and colours: IYLAV AUDIO's own design, shared with the Amp Suite.
--   LK = dofile(dir .. "look_lib.lua").install(gfx, dir)
-- install(): gfx.set / gfx.gradrect turn the old blue-graphite neutrals into warm metal greys and white lettering into cream;
-- colours (tracks, meters, lit keys), pure white / black shades and pictures are not touched.
local LK = {}
LK.FACE = "Flow Panel"          -- the panel lettering (Barlow, SIL OFL), Console/fonts; Arial where it is not installed
LK.CREAM, LK.INK   = { 0.925, 0.894, 0.816 }, { 0.094, 0.082, 0.071 }
LK.TEXT, LK.DIM    = { 0.867, 0.835, 0.765 }, { 0.690, 0.663, 0.604 }
LK.BLUE, LK.GREEN  = { 0.561, 0.690, 0.800 }, { 0.561, 0.769, 0.529 }
LK.ORANGE, LK.RED  = { 0.941, 0.600, 0.400 }, { 0.910, 0.502, 0.424 }
LK.YELLOW          = { 0.863, 0.722, 0.396 }
LK.OK, LK.WARN, LK.ALERT = { 0.408, 0.745, 0.361 }, { 0.863, 0.722, 0.396 }, { 0.886, 0.376, 0.290 }

-- a neutral (grey, blue-grey, white) in the tint of the metal / the lettering; anything with a real colour stays as it is
function LK.warm(r, g, b)
  if r == g and g == b and (r >= 1 or r <= 0) then return r, g, b end
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local l = (r + g + b) / 3
  if mx - mn > (l < 0.35 and 0.13 or 0.10) or r > b + 0.035 then return r, g, b end
  if l < 0.30 then return l * 1.035, l * 1.005, l * 0.96 end
  local k = math.min(1, (l - 0.30) / 0.25)
  return math.min(1, l * (1.035 + 0.02 * k)), l * (1.005 + 0.011 * k), l * (0.96 - 0.03 * k)
end

function LK.install(g, dir)
  LK.gfx, LK.dir = g, dir
  if LK.on then return LK end
  LK.on = true
  local set, grad, warm = g.set, g.gradrect, LK.warm
  local font = g.setfont
  local home = os.getenv("HOME") or ""
  if reaper and reaper.file_exists and not reaper.file_exists(home .. "/Library/Fonts/FlowPanel-Bold.ttf")
     and not reaper.file_exists("/Library/Fonts/FlowPanel-Bold.ttf") then LK.FACE = "Arial" end
  if font then
    -- Flow Panel is about a tenth narrower than Arial: every text gets a tenth bigger, so it keeps its width and reads better
    g.setfont = function(i, face, sz, ...)
      if face == "Arial" then
        face = LK.FACE
        if sz and face ~= "Arial" then sz = math.floor(sz * 1.1 + 0.5) end
      end
      if face then return font(i, face, sz, ...) end
      return font(i)
    end
  end
  LK.raw_set, LK.raw_grad = set, grad
  g.set = function(r, gg, b, ...)
    if gg == nil then return set(r) end
    if r and b then r, gg, b = warm(r, gg, b) end
    return set(r, gg, b, ...)
  end
  if grad then
    g.gradrect = function(x, y, w, h, r, gg, b, ...)
      if r and gg and b then r, gg, b = warm(r, gg, b) end
      return grad(x, y, w, h, r, gg, b, ...)
    end
  end
  return LK
end

-- ---------------------------------------------------------------- pictures (only where the caller has image slots)
-- alloc() gives a free image slot, src = a slot for loading. Every picture is drawn once per size into a slot of its own.
-- Sheets (metal, graphite, LED ladders) are as big as the window: when it is resized, the ones not used for a second are emptied
-- and their slots used again, so memory does not grow.
local cache, spare, sheets = {}, {}, {}
function LK.images(alloc, src) LK.alloc, LK.src = alloc, src; LK.forget() end
function LK.forget() cache, spare, sheets = {}, {}, {} end
local function now() return reaper and reaper.time_precise() or os.clock() end
local function trim()
  if #sheets < 12 then return end
  local t = now()
  for i = #sheets, 1, -1 do
    local e = sheets[i]
    if t - e.t > 1 then
      LK.gfx.setimgdim(e.id, 0, 0); spare[#spare + 1] = e.id
      cache[e.key] = nil; table.remove(sheets, i)
    end
  end
end
local function load(name, sizes, need)
  local pick = sizes and sizes[#sizes]
  for _, z in ipairs(sizes or {}) do if z >= need then pick = z break end end
  local id = LK.gfx.loadimg(LK.src, LK.dir .. "skin/" .. name .. (pick and "_" .. pick or "") .. ".png")
  if not id or id < 0 then return nil end
  return LK.gfx.getimgdim(LK.src)
end
-- fn(e) draws into the new image; w, h = its size
local function make(key, w, h, fn, sheet)
  local e = cache[key]
  if e ~= nil then if e and sheet then e.t = now() end return e end
  if not LK.alloc then return false end
  local g = LK.gfx
  w, h = math.max(1, math.ceil(w)), math.max(1, math.ceil(h))
  if sheet then trim() end
  local id = table.remove(spare) or LK.alloc()        -- (alloc may start over with empty caches: LK.forget)
  e = { id = id, w = w, h = h, key = key, t = now() }
  if sheet then sheets[#sheets + 1] = e end
  g.setimgdim(e.id, -1, -1); g.setimgdim(e.id, w, h)
  local od, oa, om = g.dest, g.a, g.mode
  g.dest = e.id; g.a = 1; g.mode = 0
  local ok = fn(e, g)
  g.dest, g.a, g.mode = od, oa, om
  if ok == false then e = false end
  cache[key] = e
  return e
end
local SIZES = { hw_jog = { 32, 40, 48, 56, 64, 80, 96, 128 }, hw_jogdot = { 8, 12, 16, 24, 32 }, hw_knob = { 32, 48, 64, 96, 128, 192, 256 }, hw_fader = { 36, 54, 72, 108, 144 }, hw_nub = { 32, 64, 128 }, hw_key = { 36, 44, 48, 56, 66, 88, 110 }, hw_kico = { 36, 44, 48, 56, 66, 88, 110 } }
-- one of the parts, w pixels wide (h follows)
function LK.part(name, w)
  w = math.max(4, math.floor(w + 0.5))
  local e = cache[name .. w]
  if e ~= nil then return e end
  local iw, ih = load(name, SIZES[name], w)
  if not iw or iw < 1 then cache[name .. w] = false; return false end
  return make(name .. w, w, w * ih / iw, function(o, g) g.blit(LK.src, 1, 0, 0, 0, iw, ih, 0, 0, o.w, o.h) end)
end
-- a transport key w x h (with its recess), from hw_key: col 0 off (dark), 1 green, 2 amber, 3 red; push = pushed in. The picture is
-- drawn by tools/transport_keys.py; its middle is stretched to the width
function LK.key(w, h, col, push)
  w, h = math.max(12, math.floor(w + 0.5)), math.max(12, math.floor(h + 0.5))
  local c = col + (push and 4 or 0)
  return make("key" .. w .. "x" .. h .. "c" .. c, w, h, function(o, g)
    local iw, ih = load("hw_key", SIZES.hw_key, h)
    if not iw or iw < 1 then return false end
    local e, x0 = ih * 14 / 44, c * ih
    local d = math.min(math.floor(h * 14 / 44 + 0.5), math.floor(w / 2))
    g.blit(LK.src, 1, 0, x0, 0, e, ih, 0, 0, d, h)
    if w > 2 * d then g.blit(LK.src, 1, 0, x0 + e, 0, ih - 2 * e, ih, d, 0, w - 2 * d, h) end
    g.blit(LK.src, 1, 0, x0 + ih - e, 0, e, ih, w - d, 0, d, h)
  end, true)
end
-- the signs on the transport keys (hw_kico, the same generator): icon name, small = over a word, col as above; h = height of the key's
-- picture, x = its middle, y = its top. The whole sheet is one image per size. false = no such sign (the caller draws it)
LK.KICO = {}
for i, n in ipairs({ "start", "rew", "ff", "end", "stop", "play", "pause", "rec", "loop", "metronome", "undo", "redo", "floppy", "export", "fader",
  "magnet", "fork", "folder", "note", "disc", "ab", "headphones", "star", "bulb", "gauge", "band", "pianoroll", "globe", "book", "agent", "help", "info",
  "s:mprev", "s:plus", "s:mnext", "s:grid", "s:arrange", "s:gauge", "s:globe" }) do LK.KICO[n] = i - 1; LK.KICO.n = i end
function LK.kico(name, small, h, col, x, y)
  local i = LK.KICO[(small and "s:" or "") .. name]
  if not i then return false end
  h = math.max(12, math.floor(h + 0.5))
  local e = make("kico" .. h, LK.KICO.n * h, 4 * h, function(o, g)
    local iw, ih = load("hw_kico", SIZES.hw_kico, h)
    if not iw or iw < 1 then return false end
    g.blit(LK.src, 1, 0, 0, 0, iw, ih, 0, 0, o.w, o.h)
  end, true)
  if not e then return false end
  local g = LK.gfx
  g.a, g.mode = 1, 0
  g.blit(e.id, 1, 0, i * h, col * h, h, h, math.floor(x - h / 2 + 0.5), math.floor(y + 0.5), h, h)
  return true
end
function LK.blit(e, x, y)
  local g = LK.gfx
  g.a, g.mode = 1, 0
  g.blit(e.id, 1, 0, 0, 0, e.w, e.h, math.floor(x - e.w / 2 + 0.5), math.floor(y - e.h / 2 + 0.5), e.w, e.h)
end
local function tile(g, iw, ih, w, h)
  for y = 0, h - 1, ih do for x = 0, w - 1, iw do
    local tw, th = math.min(iw, w - x), math.min(ih, h - y)
    g.blit(LK.src, 1, 0, 0, 0, tw, th, x, y, tw, th)
  end end
end
local STOPS = { { 0, 0.5607, 0.5453, 0.5267 }, { 0.12, 0.5731, 0.5607, 0.5391 }, { 0.45, 0.5235, 0.5143, 0.4926 }, { 0.60, 0.4895, 0.4802, 0.4585 },
                { 0.81, 0.4802, 0.4771, 0.4616 }, { 1, 0.5483, 0.5483, 0.5391 } }
-- a finished plate of brushed metal, w x h: sheen, brushing, lighter top, darker bottom, edges e pixels wide. One picture per
-- size (1.101.445: the shading was computed again in every frame, about 3 ms)
function LK.plate(w, h, e)
  w, h = math.floor(w), math.floor(h)
  return make("plate" .. w .. "x" .. h .. "e" .. e, w, h, function(_, g)
    for i = 1, #STOPS - 1 do
      local a, b = STOPS[i], STOPS[i + 1]
      local x0, x1 = math.floor(a[1] * w), math.ceil(b[1] * w)
      local n = math.max(1, x1 - x0)
      LK.raw_set(a[2], a[3], a[4], 1)
      LK.raw_grad(x0, 0, n, h, a[2], a[3], a[4], 1, (b[2] - a[2]) / n, (b[3] - a[3]) / n, (b[4] - a[4]) / n, 0, 0, 0, 0, 0)
    end
    local iw, ih = load("hw_metal")
    if iw and iw > 0 then g.a = 1; tile(g, iw, ih, w, h) end
    local hh = math.floor(h / 2)
    LK.raw_grad(0, 0, w, hh, 1, 1, 1, 0.09, 0, 0, 0, 0, 0, 0, 0, -0.09 / hh)
    LK.raw_grad(0, hh, w, h - hh, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.15 / (h - hh))
    LK.raw_set(1, 1, 1, 0.32); g.rect(0, 0, w, e, 1); LK.raw_set(1, 1, 1, 0.20); g.rect(0, e, e, h - e, 1)
    LK.raw_set(0, 0, 0, 0.42); g.rect(0, h - e, w, e, 1); g.rect(w - e, 0, e, h - e, 1)
  end, true)
end
-- the smooth graphite panel behind the metal
function LK.back(w, h)
  w, h = math.floor(w), math.floor(h)
  return make("back" .. w .. "x" .. h, w, h, function(e, g)
    LK.raw_grad(0, 0, w, h, 0.176, 0.180, 0.188, 1, 0, 0, 0, 0, -0.039 / h, -0.039 / h, -0.039 / h, 0)
  end, true)
end
-- LED ladder, lit or not: n segments from -60 to +6 dB, green / orange / red
function LK.leds(w, h, lit)
  w, h = math.max(2, math.floor(w)), math.max(8, math.floor(h))
  return make("led" .. w .. "x" .. h .. (lit and "1" or "0"), w, h, function(e, g)
    LK.raw_set(0.063, 0.059, 0.055, 1); g.rect(0, 0, w, h, 1)
    local n = math.max(12, math.min(44, math.floor(h / 7)))
    for i = 0, n - 1 do
      local y1, y0 = math.floor(h - i * h / n), math.floor(h - (i + 1) * h / n)
      local db = -60 + 66 * (i + 0.5) / n
      local c
      if db < -18 then c = lit and { .345, .745, .314 } or { .114, .188, .122 }
      elseif db < -6 then c = lit and { .925, .769, .345 } or { .255, .212, .137 }
      else c = lit and { .941, .322, .259 } or { .267, .118, .106 } end
      LK.raw_set(c[1], c[2], c[3], 1); g.rect(0, y0 + 1, w, math.max(1, y1 - y0 - 1), 1)
      if lit then LK.raw_set(1, 1, 1, 0.16); g.rect(0, y0 + 1, w, 1, 1) end
    end
  end, true)
end
return LK
