-- gfx_cache_lib.lua – the Console's drawing cache: text widths are remembered per font instead of being measured again in
-- every frame, a font that is already set is not set again (1.101.406), and every font gets a gfx slot of its own (1.101.408).
--
-- Why the slots matter: REAPER keeps the drawn letters of a font as long as its slot (1 … 16) holds the same face, size and
-- style. The Console used slot 2 for a dozen sizes in turn, so REAPER threw the letters away and drew every one of them anew
-- – about 770 times in a frame with six channels. Here the slot number a caller gives is only a name; the font behind it
-- lives in its own real slot, and nothing is thrown away while at most 16 fonts are in use.
-- Clicks and menus run in a coroutine, and there REAPER can report wrong text widths (1.101.410: the "+ ADD TRACK" menu was
-- drawn in a box a third as wide as its text, because such a width was remembered). So nothing measured in a coroutine is
-- remembered, a width counts only when two different frames measured the same, and all widths are measured anew now and then.
-- Install once, before any other wrapper of gfx.*; call GC.frame() once per frame.
local GC = { MAX = 8000, SLOTS = 16, FRESH = 600 }

function GC.install(gfx)
  if GC.on then return GC end
  GC.on = true
  local setfont, measure = gfx.setfont, gfx.measurestr
  local named = {}                 -- the caller's slot → font key
  local real, owner, used = {}, {}, {}   -- font key → real slot; real slot → font key; real slot → how often it was asked for
  local cur, W, H                  -- the font in use (nil = not known), its widths / heights
  local fonts, n = {}, 0           -- font key → { widths, heights }; entries in all
  local frames = 0
  local seen = {}                  -- font key → { text → { width, frame } }: measured once, not trusted yet
  local function main() local _, m = coroutine.running(); return m end
  local function use(key)
    cur = key
    if not key then W, H = nil, nil return end
    local t = fonts[key]
    if not t then t = { {}, {} }; fonts[key] = t end
    W, H = t[1], t[2]
  end
  -- the real slot of a font: its own, a free one, or the one asked for least
  local function slot_of(key)
    local r = real[key]
    if not r then
      for i = 1, GC.SLOTS do if not owner[i] then r = i break end end
      if not r then
        r = 1
        for i = 2, GC.SLOTS do if used[i] < used[r] then r = i end end
        real[owner[r]] = nil
      end
      real[key], owner[r], used[r] = r, key, 0
    end
    used[r] = used[r] + 1
    return r
  end
  local args = {}                  -- font key → face, size, flags
  gfx.setfont = function(i, face, size, flags)
    local key
    if face == nil then            -- select a font set earlier under this number
      key = named[i]
      if not key then use(nil) return setfont(i) end
    else
      size = math.floor(size or 10)
      key = face .. "|" .. size .. "|" .. (flags or 0)
      named[i] = key
      if not args[key] then args[key] = { face, size, flags or 0 } end
    end
    local a = args[key]
    if not main() then use(nil); return setfont(slot_of(key), a[1], a[2], a[3]) end
    if key == cur then return 1 end
    use(key)
    return setfont(slot_of(key), a[1], a[2], a[3])
  end
  gfx.measurestr = function(str)
    if not W or type(str) ~= "string" or not main() then return measure(str) end
    local w = W[str]
    if w then return w, H[str] end
    local h
    w, h = measure(str)
    local sk = seen[cur]
    if not sk then sk = {}; seen[cur] = sk end
    local e = sk[str]
    if not e or e[1] ~= w then sk[str] = { w, frames }; return w, h end      -- the first time, or another value than before
    if e[2] == frames then return w, h end                                   -- the same frame proves nothing
    sk[str] = nil
    if n >= GC.MAX then fonts = {}; n = 0; use(cur) end      -- changing values (times, levels) must not pile up
    W[str], H[str] = w, h
    n = n + 1
    return w, h
  end
  -- the first font call of a frame always goes through (a window re-opened or moved to another screen); the counts of
  -- how often a font is asked for fade, so a font of a closed panel gives its slot up
  function GC.frame()
    use(nil)
    frames = frames + 1
    if frames % GC.FRESH == 0 then fonts, n, seen = {}, 0, {} end             -- a wrong width cannot stay
    if frames % 64 == 0 then for i in pairs(used) do used[i] = used[i] * 0.5 end end
  end
  function GC.reset() fonts, n, seen, named, real, owner, used, args = {}, 0, {}, {}, {}, {}, {}, {}; use(nil) end
  function GC.count() return n end
  return GC
end

return GC
