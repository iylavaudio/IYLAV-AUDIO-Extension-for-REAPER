-- assistant_ui.lua  –  IYLAV Agent in the Console Mixer: SEARCH (what is where, do it) and GUIDES (step-by-step
-- workflows with automatic checks). Drawn by the Mixer: U.draw(E, tbh) for the overlay, U.draw_guide(E) for the small
-- guide card, U.key(E, c) for the keyboard. E = { rgb, rect, rbox, add_hit, utf8_chop, ST, hu(), open_panel(name),
-- run_script(file), run_cmd(id), run_named(name), open_edu(topic, idx), edu_cards(topic), fn(name), dir }.
local U = {}
-- MANUAL tab: the REAPER User Guide on the user's own Mac
local AS = { open = false, tab = "search", q = "", sel = 1, scroll = 0, guide = nil, step = 1 }
U.S = AS
U.IMG = 1016                                     -- image slot of a manual page (1015 = Education figures, 1022 = loader)

local LIB
local function lib(E) LIB = LIB or dofile(E.dir .. "assistant_lib.lua"); return LIB end

-- ------------------------------------------------------------------ search
local ACC = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ö"] = "o", ["ő"] = "o", ["ú"] = "u", ["ü"] = "u", ["ű"] = "u",
  ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ö"] = "o", ["Ő"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ű"] = "u" }
local function norm(s)
  s = tostring(s or ""):gsub("[\195\197][\128-\191]", function(ch) return ACC[ch] or ch end):lower()
  return (s:gsub("[^%w]+", " "))
end
local MAN
local function man(E) MAN = MAN or dofile(E.dir .. "manual_lib.lua")(E.dir, norm, lib(E).HU_EN); return MAN end
local function tokens(s) local t = {}; for w in norm(s):gmatch("%S+") do t[#t + 1] = w end; return t end
local function fuzzy(hay, w)                     -- typos like "compresor": all letters of w in order, close together, in one word
  for word in hay:gmatch("%S+") do
    if #word >= #w - 1 then
      local p, first = 1, nil
      local ok = true
      for i = 1, #w do
        p = word:find(w:sub(i, i), p, true)
        if not p then ok = false; break end
        first = first or p; p = p + 1
      end
      if ok and first <= 2 and (p - first) <= #w + 2 then return true end
    end
  end
  return false
end
local function score(fields, toks)
  local total = 0
  for _, w in ipairs(toks) do
    local best = 0
    for _, f in ipairs(fields) do
      local hay, wt = f[1], f[2]
      if hay:find(" " .. w, 1, true) or hay:sub(1, #w) == w then best = math.max(best, wt * 2)
      elseif hay:find(w, 1, true) then best = math.max(best, wt)
      elseif #w >= 5 and wt >= 2 and fuzzy(hay, w) then best = math.max(best, wt * 0.3) end
    end
    if best == 0 then return 0 end
    total = total + best
  end
  return total
end

local INDEX, IDX_LANG
local function build_index(E)
  local hu = E.hu()
  local L = lib(E)
  local idx = {}
  for _, f in ipairs(L.FEATURES) do
    local t = hu and f.hu or f.en
    idx[#idx + 1] = { kind = "feature", g = f.g, name = t[1], what = t[2], where = t[3], act = f.act,
      f = { { " " .. norm(t[1] .. " " .. f.en[1] .. " " .. f.hu[1]), 3 }, { " " .. norm(f.kw or ""), 2 }, { " " .. norm(t[2] .. " " .. t[3]), 1 } } }
  end
  for _, g in ipairs(L.GUIDES) do
    local t = hu and g.hu or g.en
    idx[#idx + 1] = { kind = "guide", g = "guide", name = t[1], what = t[2], where = (hu and "Útmutató · " or "Guide · ") .. #g.steps .. (hu and " lépés" or " steps"),
      act = { "guide", g[1] }, f = { { " " .. norm(t[1] .. " " .. g.en[1]), 3 }, { " " .. norm(L.GUIDE_KW[g[1]] or ""), 2 }, { " " .. norm(t[2]), 1 } } }
  end
  -- Education cards (titles)
  for _, tp in ipairs({ "mics", "instr", "mix", "terms" }) do
    local ok, list = pcall(E.edu_cards, tp)
    if ok and list then
      for i, c in ipairs(list) do
        idx[#idx + 1] = { kind = "card", g = "card", name = c.title, what = c.key or "", where = "Education", act = { "edu_card", tp, i },
          f = { { " " .. norm(c.title), 2 }, { " " .. norm(c.key or ""), 0.5 } } }
      end
    end
  end
  INDEX, IDX_LANG = idx, hu
end
-- REAPER's own actions (last group, so anything can be found). REAPER names them in English: a Hungarian word is looked up with its
-- English ones (assistant_lib.lua A.HU_EN: beginning of the word, so endings do not matter)
local function english(w)
  local best
  for k, v in pairs(LIB.HU_EN) do if (#k <= 3 and w == k or #k > 3 and w:sub(1, #k) == k) and (not best or #k > #best) then best = k end end
  return best and LIB.HU_EN[best] or nil
end
local function action_score(hay, toks)
  local total = 0
  for _, w in ipairs(toks) do
    local s = 0
    local function try(x) local v = hay:find(" " .. x .. " ", 1, true) and 3 or hay:find(" " .. x, 1, true) and 2 or 0; if v > s then s = v end end
    try(w)
    local en = english(w)
    if en then local s0 = s; s = 0; for x in en:gmatch("%S+") do try(x) end; s = math.max(s0, s - 0.5) end       -- the typed word itself counts more
    if s == 0 then return 0 end
    total = total + s
  end
  return total - #hay * 0.004                     -- among equals the short, plain action first
end
local RA
local function reaper_actions()
  if RA then return RA end
  RA = {}
  local i = 0
  while true do
    local cid = reaper.kbd_enumerateActions(0, i)
    if not cid or cid == 0 then break end
    local nm = reaper.kbd_getTextFromCmd(cid, 0)
    if nm and nm ~= "" then RA[#RA + 1] = { cid, nm, " " .. norm(nm) .. " " } end
    i = i + 1
  end
  return RA
end
function U.results(E)
  if not INDEX or IDX_LANG ~= E.hu() then build_index(E) end
  local toks = tokens(AS.q)
  if #toks == 0 then return {} end
  local out = {}
  for _, it in ipairs(INDEX) do
    local s = score(it.f, toks)
    if s > 0 then
      if it.kind == "card" then s = s * 0.6 end
      out[#out + 1] = { it = it, s = s }
    end
  end
  table.sort(out, function(a, b) return a.s > b.s end)
  local res = {}
  for i = 1, math.min(#out, 30) do res[#res + 1] = out[i].it end
  if #AS.q >= 3 and man(E).ready() then          -- the best places of the manual, before REAPER's actions
    local R = man(E).search(AS.q, 40)
    for i = 1, math.min(4, #R) do
      local c = R[i].c
      res[#res + 1] = { kind = "manual", g = "manual", name = c.title, what = R[i].snip, where = (E.hu() and "Kézikönyv · " or "Manual · ") .. c.page .. (E.hu() and ". oldal" or ""), act = { "manual", R[i].i, R[i].line } }
    end
  end
  if #AS.q >= 3 then
    if AS.aq ~= AS.q then                         -- some 5000 names: only when the text changes
      AS.aq, AS.ar = AS.q, {}
      for _, a in ipairs(reaper_actions()) do
        local s = action_score(a[3], toks)
        if s > 0 then AS.ar[#AS.ar + 1] = { a, s } end
      end
      table.sort(AS.ar, function(x, y) if x[2] ~= y[2] then return x[2] > y[2] end return x[1][2] < y[1][2] end)
    end
    for i = 1, math.min(20, #AS.ar) do
      local a = AS.ar[i][1]
      local okk, key = false, ""
      if reaper.GetActionShortcutDesc then okk, key = reaper.GetActionShortcutDesc(0, a[1], 0) end
      key = okk and key or ""
      res[#res + 1] = { kind = "reaper", g = "reaper", name = a[2], what = key ~= "" and ((E.hu() and "Billentyű: " or "Key: ") .. key) or "", where = "REAPER › Actions", act = { "cid", a[1] } }
    end
  end
  return res
end

-- ------------------------------------------------------------------ running things
function U.run(E, act)
  if not act then return end
  local t = act[1]
  if t == "panel" then AS.open = false; E.open_panel(act[2])
  elseif t == "script" then AS.open = false; E.run_script(act[2])
  elseif t == "cmd" or t == "cid" then AS.open = false; E.run_cmd(act[2])
  elseif t == "action" then AS.open = false; E.run_named(act[2])
  elseif t == "edu" then AS.open = false; E.open_edu(act[2])
  elseif t == "edu_card" then AS.open = false; E.open_edu(act[2], act[3])
  elseif t == "fn" then AS.open = false; E.fn(act[2])
  elseif t == "manual" then AS.back = AS.tab; AS.tab = "manual"; AS.mread, AS.mfind, AS.mimg, AS.mscroll = act[2], act[3], nil, 0
  elseif t == "guide" then U.start(act[2]) end
end
function U.start(id)
  AS.guide, AS.step, AS.open = id, 1, false
  AS.base_items = reaper.CountMediaItems(0)
  AS.done = {}
end

-- ------------------------------------------------------------------ drawing helpers
local E, z, HU
local function font(sz, bold) gfx.setfont(8, "Arial", math.floor(sz * z), bold and string.byte("b") or 0) end
local function col(c, k) k = k or 1; E.rgb(c[1] * k, c[2] * k, c[3] * k) end
local function hov(x, y, w, h) return gfx.mouse_x >= x and gfx.mouse_x <= x + w and gfx.mouse_y >= y and gfx.mouse_y <= y + h end
local function fit(t, w)
  t = tostring(t or "")
  if gfx.measurestr(t) <= w then return t end
  while #t > 1 and gfx.measurestr(t .. "…") > w do t = E.utf8_chop(t) end
  return t .. "…"
end
local function wrap(txt, maxw)
  local out, rest = {}, tostring(txt or "")
  while rest ~= "" do
    if gfx.measurestr(rest) <= maxw then out[#out + 1] = rest; break end
    local best
    for pos in rest:gmatch("()%s") do if gfx.measurestr(rest:sub(1, pos - 1)) <= maxw then best = pos else break end end
    if not best then out[#out + 1] = fit(rest, maxw); break end
    out[#out + 1] = rest:sub(1, best - 1); rest = rest:sub(best):gsub("^%s+", "")
  end
  return out
end
local function button(x, y, label, c, fn, solid, h)
  font(13, true)
  h = h or 30 * z
  local w = gfx.measurestr(label) + 26 * z
  local hv = hov(x, y, w, h)
  if solid then col(c, hv and 1.1 or 1) elseif hv then E.rgb(0.32, 0.32, 0.35) else E.rgb(0.22, 0.22, 0.24) end
  E.rbox(x, y, w, h, h / 2)
  if solid then E.rgb(0.07, 0.07, 0.08) else E.rgb(0.93, 0.93, 0.91) end
  local tw, th = gfx.measurestr(label)
  gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2; gfx.drawstr(label)
  if fn then E.add_hit(x, y, x + w, y + h, { type = "btn", click = fn }) end
  return w
end
local AMB = { 1.0, 0.68, 0.18 }
local GREEN = { 0.30, 0.85, 0.50 }

-- ------------------------------------------------------------------ overlay
function U.draw(env, tbh)
  E = env; HU = E.hu()
  if E.card then local c = E.card(); if c then AMB = c end end   -- the card accent follows the look (Classic amber, Modern blue)
  local L = lib(E)
  local W, Hh = gfx.w, gfx.h - tbh
  z = math.max(E.RET(), math.min(1.6 * E.RET(), W / 1500))
  E.rgb(0, 0, 0, 0.62); E.rect(0, 0, W, Hh)
  local pw, ph = math.min(W - 30, 1000 * z), math.min(Hh - 24, 680 * z)
  local px, py = math.floor((W - pw) / 2), math.floor((Hh - ph) / 2)
  E.add_hit(0, 0, W, Hh, { type = "btn", click = function() AS.open = false end })
  E.add_hit(px, py, px + pw, py + ph, { type = "sheet" })
  E.rgb(0.115, 0.115, 0.125); E.rbox(px, py, pw, ph, 16 * z)
  -- header
  font(22, true); col(AMB); gfx.x, gfx.y = px + 28 * z, py + 22 * z; gfx.drawstr("IYLAV AGENT")
  local tx = px + 28 * z + gfx.measurestr("IYLAV AGENT") + 24 * z
  tx = tx + button(tx, py + 20 * z, HU and "Keresés" or "Search", AMB, function() AS.tab = "search"; AS.scroll = 0 end, AS.tab == "search") + 8 * z
  button(tx, py + 20 * z, HU and "Útmutatók" or "Guides", AMB, function() AS.tab = "guides"; AS.scroll = 0 end, AS.tab == "guides")
  tx = tx + gfx.measurestr(HU and "Útmutatók" or "Guides") + 34 * z
  button(tx, py + 20 * z, HU and "REAPER kézikönyv" or "REAPER manual", AMB, function() AS.tab = "manual"; AS.mread, AS.mimg = nil, nil; AS.scroll, AS.sel = 0, 1 end, AS.tab == "manual")
  font(13, true)
  local cw = gfx.measurestr(HU and "✕  Bezárás" or "✕  Close") + 26 * z
  button(px + pw - cw - 20 * z, py + 20 * z, HU and "✕  Bezárás" or "✕  Close", AMB, function() AS.open = false end)
  local top = py + 70 * z
  if AS.tab == "guides" then
    font(13, false); E.rgb(0.70, 0.70, 0.68); gfx.x, gfx.y = px + 28 * z, top
    gfx.drawstr(HU and "Válassz egy feladatot – lépésről lépésre végigvezet, és jelzi, ha egy lépés kész." or "Pick a job – it walks you through step by step and ticks the steps it can check.")
    local cols = pw > 900 * z and 3 or 2
    local gap = 14 * z
    local tw = (pw - 56 * z - gap * (cols - 1)) / cols
    local th = 96 * z
    local y0 = top + 30 * z - AS.scroll
    for i, g in ipairs(L.GUIDES) do
      local t = HU and g.hu or g.en
      local r, k = (i - 1) // cols, (i - 1) % cols
      local x, y = px + 28 * z + k * (tw + gap), y0 + r * (th + gap)
      if y + th > top + 24 * z and y < py + ph - 10 * z then
        local h_ = hov(x, y, tw, th)
        E.rgb(h_ and 0.22 or 0.17, h_ and 0.22 or 0.17, h_ and 0.24 or 0.19); E.rbox(x, y, tw, th, 12 * z)
        col(AMB); E.rbox(x, y, 6 * z, th, 3 * z)
        font(16, true); E.rgb(0.96, 0.96, 0.94); gfx.x, gfx.y = x + 20 * z, y + 16 * z; gfx.drawstr(fit(t[1], tw - 30 * z))
        font(12, false); E.rgb(0.72, 0.72, 0.70); gfx.x, gfx.y = x + 20 * z, y + 44 * z; gfx.drawstr(fit(t[2], tw - 30 * z))
        font(11, true); col(AMB); gfx.x, gfx.y = x + 20 * z, y + th - 24 * z
        gfx.drawstr(#g.steps .. (HU and " lépés  →  indítás" or " steps  →  start"))
        E.add_hit(x, y, x + tw, y + th, { type = "btn", click = function() U.start(g[1]) end })
      end
    end
    return
  end
  if AS.tab == "manual" and U.draw_manual(px, py, pw, ph, top) then return end
  -- search field
  local fy, fh = top, 50 * z
  E.rgb(0.19, 0.19, 0.21); E.rbox(px + 28 * z, fy, pw - 56 * z, fh, 12 * z)
  col(AMB); gfx.circle(px + 52 * z, fy + fh / 2 - 2 * z, 8 * z, 0, 1); gfx.line(px + 58 * z, fy + fh / 2 + 4 * z, px + 64 * z, fy + fh / 2 + 10 * z)
  font(19, false)
  if AS.q == "" then
    E.rgb(0.50, 0.50, 0.50); gfx.x, gfx.y = px + 78 * z, fy + 14 * z
    gfx.drawstr(AS.tab == "manual" and (HU and "Keresés a REAPER kézikönyvében, magyarul vagy angolul: pl. sáv fagyasztása, sidechain, render" or "Search the REAPER manual: e.g. freeze track, sidechain, render stems")
      or HU and "Mit szeretnél? pl. kompresszor, export, playlist, kattanás, ének felvétele" or "What do you want to do? e.g. compressor, export, playlist, click, record vocals")
  else
    E.rgb(0.96, 0.96, 0.94); gfx.x, gfx.y = px + 78 * z, fy + 14 * z; gfx.drawstr(AS.q)
    if (reaper.time_precise() * 2) % 2 < 1 then gfx.line(gfx.x + 2, fy + 12 * z, gfx.x + 2, fy + fh - 12 * z) end
  end
  local y = fy + fh + 18 * z
  if AS.tab == "manual" then U.draw_manual_list(px, py, pw, ph, y) return end
  local res = U.results(E)
  AS.res = res
  local listTop, listBot = y, py + ph - 14 * z
  if #res == 0 then
    font(14, true); E.rgb(0.80, 0.80, 0.78); gfx.x, gfx.y = px + 30 * z, y
    gfx.drawstr(AS.q == "" and (HU and "Kezdd egy útmutatóval:" or "Start with a guide:") or (HU and "Nincs találat – próbálj más szót." or "Nothing found – try another word."))
    if AS.q == "" then
      local x = px + 30 * z
      local yy = y + 30 * z
      for _, g in ipairs(L.GUIDES) do
        local t = HU and g.hu or g.en
        font(13, true)
        local w = gfx.measurestr(t[1]) + 26 * z
        if x + w > px + pw - 30 * z then x = px + 30 * z; yy = yy + 40 * z end
        button(x, yy, t[1], AMB, function() U.start(g[1]) end)
        x = x + w + 10 * z
      end
    end
    return
  end
  AS.sel = math.max(1, math.min(#res, AS.sel))
  local rh = 62 * z
  if AS.follow then
    local sy = (AS.sel - 1) * rh
    if sy < AS.scroll then AS.scroll = sy elseif sy + rh > AS.scroll + (listBot - listTop) then AS.scroll = sy + rh - (listBot - listTop) end
    AS.follow = false
  end
  AS.max = math.max(0, #res * rh - (listBot - listTop))
  AS.scroll = math.max(0, math.min(AS.max, AS.scroll))
  for i, it in ipairs(res) do
    local yy = listTop + (i - 1) * rh - AS.scroll
    if yy + rh > listTop and yy < listBot and yy >= listTop - 1 and yy + rh <= listBot + 1 then
      local g = L.GROUPS[it.g] or L.GROUPS.setup
      local on = i == AS.sel
      local h_ = hov(px + 28 * z, yy, pw - 56 * z, rh - 6 * z)
      if on then E.rgb(0.23, 0.23, 0.26) elseif h_ then E.rgb(0.19, 0.19, 0.21) else E.rgb(0.15, 0.15, 0.165) end
      E.rbox(px + 28 * z, yy, pw - 56 * z, rh - 6 * z, 10 * z)
      col(g[1]); E.rbox(px + 28 * z, yy, 5 * z, rh - 6 * z, 2 * z)
      font(10, true)
      local chip = HU and g[3] or g[2]
      local cw_ = gfx.measurestr(chip) + 14 * z
      col(g[1], 0.35); E.rbox(px + 44 * z, yy + 10 * z, cw_, 18 * z, 9 * z)
      col(g[1]); gfx.x, gfx.y = px + 51 * z, yy + 13 * z; gfx.drawstr(chip)
      local nx = px + 44 * z + cw_ + 10 * z
      local btnw = 100 * z
      font(15, true); E.rgb(0.96, 0.96, 0.94); gfx.x, gfx.y = nx, yy + 9 * z; gfx.drawstr(fit(it.name, pw - (nx - px) - btnw - 70 * z))
      font(12, false); E.rgb(0.72, 0.72, 0.70); gfx.x, gfx.y = px + 44 * z, yy + 34 * z
      local w2 = pw - 100 * z - btnw
      local line2 = it.what ~= "" and (it.what .. "   ·   ") or ""
      gfx.drawstr(fit(line2, w2 * 0.6))
      col(g[1], 0.9); gfx.drawstr(fit(it.where, w2 - (gfx.x - px - 44 * z)))
      local act = it.act
      local lab = act and act[1] == "manual" and (HU and "OLVASOM" or "READ") or act and ((act[1] == "guide") and (HU and "INDÍTÁS" or "START") or (HU and "MEHET" or "GO")) or (HU and "HOL VAN" or "WHERE")
      local bx = px + pw - 40 * z - btnw
      if act then
        button(bx, yy + 14 * z, lab, g[1], function() U.run(E, act) end, on, 30 * z)
      end
      E.add_hit(px + 28 * z, yy, bx - 6 * z, yy + rh - 6 * z, { type = "btn", click = function() AS.sel = i end })
    end
  end
end

-- ------------------------------------------------------------------ MANUAL tab
local function para(x, y, w, txt, sz, bold, gap)
  font(sz, bold)
  for _, ln in ipairs(wrap(txt, w)) do gfx.x, gfx.y = x, y; gfx.drawstr(ln); y = y + sz * 1.45 * z end
  return y + (gap or 0) * z
end
local BLU = { 0.561, 0.690, 0.800 }
-- what comes instead of the list: the first download, a section to read, a page as a picture. Returns true when it has drawn the tab
function U.draw_manual(px, py, pw, ph, top)
  local M = man(E); M.tick()
  local x, w = px + 30 * z, pw - 60 * z
  if not M.ready() then
    E.rgb(0.96, 0.96, 0.94)
    local y = para(x, top + 6 * z, w, HU and "A REAPER kézikönyve, kereshetően" or "The REAPER manual, searchable", 19, true, 10)
    E.rgb(0.78, 0.78, 0.76)
    y = para(x, y, w, HU and "Egy kattintással letöltöd a reaper.fm-ről a REAPER hivatalos, angol nyelvű kézikönyvét (több mint 400 oldal, kb. 29 MB). Utána itt kereshetsz benne, internet nélkül is. Magyar szavakkal is működik."
      or "One click downloads REAPER's official manual from reaper.fm (more than 400 pages, about 29 MB). After that you can search in it here, without the internet, too.", 14, false, 8)
    y = para(x, y, w, HU and "A kézikönyv Geoffrey Francis műve, minden jog az övé. Nem része az IYLAV-nak: a saját példányod kerül a gépedre, és a szövegét is a géped olvassa ki. A letöltésen kívül semmi nem megy az internetre."
      or "The manual is by Geoffrey Francis, all rights reserved. It is not part of IYLAV: your own copy goes onto your computer, and your computer reads its text. Nothing but the download uses the internet.", 14, false, 14)
    if not M.mac() then E.rgb(1, 0.55, 0.45); para(x, y, w, HU and "Ez a funkció csak macOS-en működik." or "This works on macOS only.", 14, true)
    elseif M.busy then
      col(AMB); para(x, y + 4 * z, w, (HU and "Letöltés és beolvasás" or "Downloading and reading") .. ("."):rep(1 + math.floor(reaper.time_precise() * 2) % 3), 15, true)
    else
      button(x, y, HU and "LETÖLTÉS A REAPER.FM-RŐL" or "DOWNLOAD FROM REAPER.FM", AMB, function() M.fetch() end, true, 34 * z); y = y + 50 * z
      if M.msg and M.msg:find("^error") then
        E.rgb(1, 0.55, 0.45)
        para(x, y, w, M.msg:find("download") and (HU and "Nem sikerült a letöltés. Ellenőrizd az internetkapcsolatot, és próbáld újra." or "The download failed. Check the internet connection and try again.")
          or (HU and "A kézikönyv letöltődött, de a szövegét nem sikerült kiolvasni. Jelentsd a hibát: Console menü > Hiba jelentése." or "The manual was downloaded, but its text could not be read. Please report it: Console menu > Report a problem."), 14, true)
      end
    end
    return true
  end
  local S = AS.mread and M.sections()
  local c = S and S[AS.mread]
  if not c then return false end
  local bh = 30 * z
  local function back() if AS.mimg then AS.mimg = nil else AS.mread = nil; if AS.back == "search" then AS.tab = "search" end AS.back = nil end end
  local bx = x + button(x, top, HU and "‹  Vissza" or "‹  Back", AMB, back, false, bh) + 8 * z
  local botY, areaT = py + ph - 16 * z, top + 46 * z
  if AS.mimg then                                -- one page as a picture
    local n = AS.mimg
    local last = S[#S].last
    bx = bx + button(bx, top, "◂", AMB, function() AS.mimg = math.max(1, n - 1); AS.mscroll = 0 end, false, bh) + 8 * z
    bx = bx + button(bx, top, "▸", AMB, function() AS.mimg = math.min(last, n + 1); AS.mscroll = 0 end, false, bh) + 8 * z
    button(bx, top, HU and "A teljes PDF megnyitása" or "Open the whole PDF", AMB, function() M.open_pdf() end, false, bh)
    font(13, true); E.rgb(0.7, 0.7, 0.68)
    local t = HU and (n .. ". oldal") or ("Page " .. n)
    gfx.x, gfx.y = px + pw - 30 * z - gfx.measurestr(t), top + 8 * z; gfx.drawstr(t)
    local st, f = M.page(n)
    if st == "ok" then
      local id = AS.mimg_f == f and U.IMG or gfx.loadimg(U.IMG, f); AS.mimg_f = id == U.IMG and f or nil
      local iw, ih = gfx.getimgdim(U.IMG)
      if id == U.IMG and iw > 0 then
        local k = w / iw
        local dh, vis = ih * k, botY - areaT
        AS.mscroll = math.max(0, math.min(math.max(0, dh - vis), AS.mscroll))
        local h = math.min(vis, dh)
        gfx.set(1, 1, 1, 1); gfx.blit(U.IMG, 1, 0, 0, AS.mscroll / k, iw, h / k, x, areaT, w, h)
      else st = "error" end
    end
    if st ~= "ok" then
      E.rgb(0.78, 0.78, 0.76)
      para(x, areaT + 10 * z, w, st == "wait" and (HU and "Az oldal képe készül…" or "Making the picture of the page…") or (HU and "Az oldal képe nem készült el. A teljes PDF a fenti gombbal nyitható meg." or "The picture of the page could not be made. The key above opens the whole PDF."), 14, true)
    end
    return true
  end
  local function go(d) AS.mread = math.max(1, math.min(#S, AS.mread + d)); AS.mfind = nil; AS.mscroll = 0 end
  bx = bx + button(bx, top, HU and "◂  Előző" or "◂  Previous", AMB, function() go(-1) end, false, bh) + 8 * z
  bx = bx + button(bx, top, HU and "Következő  ▸" or "Next  ▸", AMB, function() go(1) end, false, bh) + 8 * z
  button(bx, top, (HU and "Az oldal képpel" or "The page with pictures"), AMB, function() AS.mimg = c.page; AS.mscroll = 0 end, true, bh)
  local yy = areaT
  col(BLU); font(12, true); gfx.x, gfx.y = x, yy
  gfx.drawstr(fit((c.chap ~= c.title and c.chap .. "   ·   " or "") .. (HU and (c.page .. ". oldal") or ("page " .. c.page)) .. (HU and "   ·   Geoffrey Francis: REAPER User Guide, saját példányod" or "   ·   Geoffrey Francis: REAPER User Guide, your own copy"), w)); yy = yy + 20 * z
  E.rgb(0.96, 0.96, 0.94); yy = para(x, yy, w, c.title, 19, true, 6)
  -- the text, wrapped once per section and width
  font(15, false)
  local id = AS.mread .. "|" .. math.floor(w) .. "|" .. z
  if AS.mwrap_id ~= id then
    local L = {}
    for _, p in ipairs(M.paragraphs(c)) do for _, ln in ipairs(wrap(p, w - 14 * z)) do L[#L + 1] = ln end L[#L + 1] = "" end
    AS.mwrap, AS.mwrap_id = L, id
  end
  local lh, vis = 21 * z, botY - yy
  if AS.mfind then                               -- start at the place that was found
    local want = norm(c.lines[AS.mfind] or ""):sub(1, 24)
    for i, ln in ipairs(AS.mwrap) do if #want > 5 and norm(ln .. " " .. (AS.mwrap[i + 1] or "")):find(want, 1, true) then AS.mscroll = (i - 3) * lh; AS.mhit = i; break end end
    AS.mfind = nil
  end
  AS.mscroll = math.max(0, math.min(math.max(0, #AS.mwrap * lh - vis), AS.mscroll))
  if #AS.mwrap == 0 then E.rgb(0.7, 0.7, 0.68); para(x, yy, w, HU and "Ezen a helyen csak ábra vagy alcímek vannak: nézd meg az oldalt képpel." or "Only a picture or subheadings here: look at the page with pictures.", 14, false) end
  for i = 1 + math.floor(AS.mscroll / lh), #AS.mwrap do
    local ly = yy + (i - 1) * lh - AS.mscroll
    if ly + lh > botY then break end
    if ly >= yy - 1 then E.rgb(0.88, 0.88, 0.86); gfx.x, gfx.y = x, ly; gfx.drawstr(AS.mwrap[i]) end
  end
  if #AS.mwrap * lh > vis then                   -- where we are in it
    local th = math.max(20 * z, vis * vis / (#AS.mwrap * lh))
    E.rgb(0.3, 0.3, 0.32); E.rbox(px + pw - 16 * z, yy + (vis - th) * AS.mscroll / math.max(1, #AS.mwrap * lh - vis), 5 * z, th, 2 * z)
  end
  return true
end
function U.draw_manual_list(px, py, pw, ph, y)
  local M = man(E)
  local x, w = px + 28 * z, pw - 56 * z
  local listTop, listBot = y, py + ph - 48 * z
  -- foot: edition, a newer one only when asked for
  local ed, app = M.edition(), (reaper.GetAppVersion and reaper.GetAppVersion() or ""):match("^%d+%.%d+") or ""
  font(12, false); E.rgb(0.6, 0.6, 0.58); gfx.x, gfx.y = x + 2 * z, py + ph - 33 * z
  local old = tonumber(app) and tonumber(ed) and tonumber(app) > tonumber(ed)
  local t = (HU and "Kiadás: REAPER " or "Edition: REAPER ") .. ed .. (old and ((HU and "   ·   a te REAPER-ed újabb: " or "   ·   your REAPER is newer: ") .. app) or "")
  if M.busy then t = HU and "Új kiadás keresése…" or "Looking for a new edition…"
  elseif M.msg == "same" then t = t .. (HU and "   ·   ez a legújabb kiadás" or "   ·   this is the newest edition")
  elseif M.msg == "ok" then t = t .. (HU and "   ·   frissítve" or "   ·   updated")
  elseif M.msg and M.msg:find("^error") then t = t .. (HU and "   ·   nem sikerült, a régi megmaradt" or "   ·   failed, the old one is kept") end
  gfx.drawstr(t)
  if not M.busy then
    font(13, true); local l1, l2 = HU and "Új kiadás keresése" or "Look for a new edition", HU and "PDF megnyitása" or "Open the PDF"
    local w1, w2 = gfx.measurestr(l1) + 26 * z, gfx.measurestr(l2) + 26 * z
    button(px + pw - 28 * z - w1, py + ph - 40 * z, l1, AMB, function() M.fetch() end, old, 28 * z)
    button(px + pw - 36 * z - w1 - w2, py + ph - 40 * z, l2, AMB, function() M.open_pdf() end, false, 28 * z)
  end
  -- nothing typed: the chapters
  local R = {}
  if AS.q == "" then for i, c in ipairs(M.sections()) do if c.lv == 1 then R[#R + 1] = { c = c, i = c.head and M.sections()[i + 1] and i + 1 or i, snip = "" } end end
  elseif #AS.q >= 2 then R = M.search(AS.q, 40) end
  AS.mres = R
  if #R == 0 then
    font(14, true); E.rgb(0.80, 0.80, 0.78); gfx.x, gfx.y = px + 30 * z, y
    gfx.drawstr(HU and "Nincs találat. Próbálj más szót; a kézikönyv angol." or "Nothing found – try another word."); return
  end
  AS.sel = math.max(1, math.min(#R, AS.sel))
  local rh = (AS.q == "" and 40 or 82) * z
  if AS.follow then
    local sy = (AS.sel - 1) * rh
    if sy < AS.scroll then AS.scroll = sy elseif sy + rh > AS.scroll + (listBot - listTop) then AS.scroll = sy + rh - (listBot - listTop) end
    AS.follow = false
  end
  AS.scroll = math.max(0, math.min(math.max(0, #R * rh - (listBot - listTop)), AS.scroll))
  for i, it in ipairs(R) do
    local yy = listTop + (i - 1) * rh - AS.scroll
    if yy >= listTop - 1 and yy + rh <= listBot + 1 then
      local on, h_ = i == AS.sel, hov(x, yy, w, rh - 6 * z)
      if on then E.rgb(0.23, 0.23, 0.26) elseif h_ then E.rgb(0.19, 0.19, 0.21) else E.rgb(0.15, 0.15, 0.165) end
      E.rbox(x, yy, w, rh - 6 * z, 10 * z); col(BLU); E.rbox(x, yy, 5 * z, rh - 6 * z, 2 * z)
      font(12, true); local pt = HU and (it.c.page .. ". oldal") or ("p. " .. it.c.page); local ptw = gfx.measurestr(pt)
      gfx.x, gfx.y = x + w - ptw - 14 * z, yy + 11 * z; gfx.drawstr(pt)
      font(15, true); E.rgb(0.96, 0.96, 0.94); gfx.x, gfx.y = x + 18 * z, yy + 9 * z; gfx.drawstr(fit(it.c.title, w - ptw - 60 * z))
      if it.snip ~= "" then
        font(12, false); E.rgb(0.74, 0.74, 0.72)
        local L = wrap(it.snip, w - 36 * z)
        gfx.x, gfx.y = x + 18 * z, yy + 33 * z; gfx.drawstr(L[1] or "")
        if L[2] then gfx.x, gfx.y = x + 18 * z, yy + 51 * z; gfx.drawstr(fit(L[2] .. (L[3] and " …" or ""), w - 36 * z)) end
      end
      E.add_hit(x, yy, x + w, yy + rh - 6 * z, { type = "btn", click = function() AS.sel = i; AS.back = nil; AS.mread, AS.mfind, AS.mimg, AS.mscroll = it.i, it.line, nil, 0 end })
    end
  end
end

-- ------------------------------------------------------------------ guide card (stays on while you work)
local function check(name)
  if name == "armed" then
    for i = 0, reaper.CountTracks(0) - 1 do if reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_RECARM") == 1 then return true end end
    return false
  elseif name == "level" then
    local pk = 0
    for i = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, i)
      if reaper.GetMediaTrackInfo_Value(tr, "I_RECARM") == 1 or reaper.IsTrackSelected(tr) then
        pk = math.max(pk, reaper.Track_GetPeakInfo(tr, 0), reaper.Track_GetPeakInfo(tr, 1))
      end
    end
    local now = reaper.time_precise()
    if pk > (AS.pk or 0) or now - (AS.pk_t or 0) > 3 then AS.pk, AS.pk_t = pk, now end
    local db = AS.pk > 0 and 20 * math.log(AS.pk, 10) or -150
    AS.lvl_db = db
    if db >= -18 and db <= -6 then AS.lvl_ok_t = AS.lvl_ok_t or now else AS.lvl_ok_t = nil end
    return AS.lvl_ok_t ~= nil and now - AS.lvl_ok_t > 1.0
  elseif name == "loop_range" then
    local a, b = reaper.GetSet_LoopTimeRange(false, true, 0, 0, false); return b - a > 0.1
  elseif name == "repeat" then return reaper.GetSetRepeat(-1) == 1
  elseif name == "loop_pl" then return reaper.GetExtState("Console", "loop_pl") == "1"
  elseif name == "recorded" then return reaper.CountMediaItems(0) > (AS.base_items or 0)
  elseif name == "lanes2" then
    for i = 0, reaper.CountTracks(0) - 1 do if reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_NUMFIXEDLANES") >= 2 then return true end end
    return false
  elseif name == "selitem" then return reaper.CountSelectedMediaItems(0) > 0
  elseif name == "seltrack" then return reaper.CountSelectedTracks(0) > 0
  elseif name == "twotracks" then return reaper.CountSelectedTracks(0) >= 2
  elseif name == "playing" then return (reaper.GetPlayState() & 1) == 1
  elseif name == "lufs" then local v = reaper.gmem_read(3102); return v > -149 and v >= -15 and v <= -13
  elseif name == "tp" then local v = reaper.gmem_read(3103); return v > -149 and v <= -1
  end
  return false
end
function U.draw_guide(env)
  if not AS.guide then return end
  E = env; HU = E.hu()
  if E.card then local c = E.card(); if c then AMB = c end end
  local L = lib(E)
  local g
  for _, x in ipairs(L.GUIDES) do if x[1] == AS.guide then g = x end end
  if not g then AS.guide = nil return end
  z = math.max(E.RET(), math.min(1.4 * E.RET(), gfx.w / 1600))
  local n = #g.steps
  AS.step = math.max(1, math.min(n, AS.step))
  local st = g.steps[AS.step]
  local auto = st.check and check(st.check)
  if auto then AS.done[AS.step] = true end
  local done = AS.done[AS.step]
  local pw = math.min(gfx.w - 40 * z, 640 * z)
  font(15, true)
  local lines = wrap(HU and st.hu or st.en, pw - 40 * z)
  local ph = (96 + 22 * #lines) * z
  local px, py = math.floor((gfx.w - pw) / 2), math.floor(10 * z)
  E.add_hit(px, py, px + pw, py + ph, { type = "sheet" })
  E.rgb(0, 0, 0, 0.35); E.rbox(px + 3 * z, py + 5 * z, pw, ph, 14 * z)
  E.rgb(0.13, 0.13, 0.145); E.rbox(px, py, pw, ph, 14 * z)
  col(done and GREEN or AMB); E.rbox(px, py, pw, 4 * z, 2 * z)
  local t = HU and g.hu or g.en
  font(12, true); col(AMB); gfx.x, gfx.y = px + 20 * z, py + 14 * z; gfx.drawstr(t[1]:upper())
  font(12, true); E.rgb(0.6, 0.6, 0.58)
  local cnt = AS.step .. " / " .. n
  gfx.x, gfx.y = px + pw - 54 * z - gfx.measurestr(cnt), py + 14 * z; gfx.drawstr(cnt)
  -- progress dots
  for i = 1, n do
    if AS.done[i] then col(GREEN) elseif i == AS.step then col(AMB) else E.rgb(0.3, 0.3, 0.32) end
    gfx.circle(px + 20 * z + (i - 1) * 14 * z, py + 40 * z, 4 * z, 1, 1)
  end
  -- close
  font(14, true); E.rgb(0.7, 0.7, 0.68)
  gfx.x, gfx.y = px + pw - 28 * z, py + 12 * z; gfx.drawstr("✕")
  E.add_hit(px + pw - 36 * z, py + 6 * z, px + pw - 6 * z, py + 32 * z, { type = "btn", click = function() AS.guide = nil end })
  -- step text
  font(15, true); E.rgb(0.96, 0.96, 0.94)
  for i, ln in ipairs(lines) do gfx.x, gfx.y = px + 20 * z, py + 52 * z + (i - 1) * 22 * z; gfx.drawstr(ln) end
  local by = py + 58 * z + #lines * 22 * z
  if st.check == "level" and AS.lvl_db then
    font(12, true)
    local db = AS.lvl_db
    if db >= -18 and db <= -6 then col(GREEN) elseif db > -6 then E.rgb(1, 0.35, 0.3) else E.rgb(0.7, 0.7, 0.68) end
    gfx.x, gfx.y = px + pw - 170 * z, py + 40 * z - 6 * z
    gfx.drawstr((HU and "csúcs: " or "peak: ") .. (db > -149 and string.format("%.1f dBFS", db) or "—"))
  end
  -- buttons
  local bx = px + 20 * z
  if AS.step > 1 then bx = bx + button(bx, by, "◂", AMB, function() AS.step = AS.step - 1 end, false, 28 * z) + 8 * z end
  if st.act then bx = bx + button(bx, by, HU and "Csináld meg" or "Do it", AMB, function() U.run(E, st.act) end, not done, 28 * z) + 8 * z end
  if st.check and not done then
    font(12, false); E.rgb(0.6, 0.6, 0.58); gfx.x, gfx.y = bx + 4 * z, by + 7 * z
    gfx.drawstr(HU and "figyelem…" or "watching…")
  end
  local last = AS.step == n
  local nl = last and (HU and "✓ Kész" or "✓ Finish") or ((done and "✓ " or "") .. (HU and "Tovább ▸" or "Next ▸"))
  font(13, true)
  local nw = gfx.measurestr(nl) + 26 * z
  button(px + pw - 20 * z - nw, by, nl, done and GREEN or AMB, function()
    AS.done[AS.step] = true
    if last then AS.guide = nil else AS.step = AS.step + 1; AS.base_items = reaper.CountMediaItems(0) end
  end, done or not st.check, 28 * z)
end

-- ------------------------------------------------------------------ keys (returns the key, or 0 when used)
function U.key(env, c)
  E = env
  if c == 11 then AS.open = not AS.open; AS.q = ""; AS.sel = 1; AS.scroll = 0; AS.tab = "search"; return 0 end  -- Cmd+K
  if not AS.open then return c end
  if AS.tab == "manual" and AS.mread then        -- reading: Esc = back, arrows = scroll / section; typing starts a new search
    if c == 27 then if AS.mimg then AS.mimg = nil else AS.mread = nil; if AS.back == "search" then AS.tab = "search" end AS.back = nil end return 0
    elseif c == 30064 then AS.mscroll = (AS.mscroll or 0) - 63 * (z or 1); return 0
    elseif c == 1685026670 then AS.mscroll = (AS.mscroll or 0) + 63 * (z or 1); return 0
    elseif c == 1818584692 or c == 1919379572 then
      local d = c == 1919379572 and 1 or -1
      if AS.mimg then AS.mimg = math.max(1, AS.mimg + d) else AS.mread, AS.mfind = math.max(1, math.min(#man(E).sections(), AS.mread + d)), nil end
      AS.mscroll = 0; return 0
    elseif c == 13 then return 0
    elseif c ~= 9 then AS.mread, AS.mimg, AS.back = nil, nil, nil end
  end
  if c == 27 then if AS.q ~= "" then AS.q = ""; AS.sel = 1 else AS.open = false end; return 0
  elseif c == 9 then AS.tab = AS.tab == "search" and "guides" or AS.tab == "guides" and "manual" or "search"; AS.mread, AS.mimg, AS.back = nil, nil, nil; AS.scroll, AS.sel = 0, 1; return 0
  elseif c == 13 and AS.tab == "manual" then
    local it = man(E).ready() and AS.mres and AS.mres[AS.sel]
    if it then AS.back = nil; AS.mread, AS.mfind, AS.mimg, AS.mscroll = it.i, it.line, nil, 0 end
    return 0
  elseif c == 13 then
    local it = AS.res and AS.res[AS.sel]
    if it and it.act then U.run(E, it.act) end
    return 0
  elseif c == 30064 then AS.sel = math.max(1, AS.sel - 1); AS.follow = true; return 0
  elseif c == 1685026670 then AS.sel = AS.sel + 1; AS.follow = true; return 0
  elseif c == 8 then AS.q = AS.q:gsub("[%z\1-\127\194-\244][\128-\191]*$", ""); AS.sel, AS.scroll = 1, 0; return 0
  end
  local ch
  if c >= 32 and c < 127 then ch = string.char(c)
  elseif (c >> 24) == 0x75 then ch = utf8.char(c & 0xFFFFFF)
  elseif c >= 160 and c < 0x110000 then ch = utf8.char(c) end
  if ch then if AS.tab ~= "manual" then AS.tab = "search" end AS.q = AS.q .. ch; AS.sel, AS.scroll = 1, 0; return 0 end
  return 0
end
function U.wheel(v) if AS.tab == "manual" and AS.mread then AS.mscroll = (AS.mscroll or 0) - v * 0.6 else AS.scroll = AS.scroll - v * 0.6 end end

return U
