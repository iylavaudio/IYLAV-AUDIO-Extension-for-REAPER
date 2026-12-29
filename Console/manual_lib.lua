-- manual_lib.lua – search in the REAPER User Guide that the user has on his own Mac. The guide is © Geoffrey Francis, all rights reserved: no text of it is in the package, the
-- repository or the tests. manual_fetch.sh downloads it from reaper.fm on a click and reads it with macOS's PDFKit; here: sections, search, reading text.
return function(dir, norm, HU_EN)
local M = {}
local r = reaper
M.out = r.GetResourcePath() .. "/Data/TheFlow/Manual"

local function read(f) local h = io.open(M.out .. "/" .. f, "rb"); if not h then return nil end local s = h:read("a"); h:close(); return s end
local function q(s) return '"' .. s .. '"' end                          -- ExecProcess: double quotes only, as everywhere in the package
function M.mac() return r.GetOS():find("OSX") ~= nil or r.GetOS():find("macOS") ~= nil end

-- ------------------------------------------------------------------ on this Mac? · download
local have, have_t
function M.ready()
  local now = r.time_precise()
  if have == nil or now - (have_t or 0) > 2 then have_t = now; have = r.file_exists(M.out .. "/text.txt") and r.file_exists(M.out .. "/chapters.txt") and r.file_exists(M.out .. "/edition.txt") end
  return have
end
function M.edition()                               -- "ReaperUserGuide786c.pdf" → "7.86"
  local a, b = (read("edition.txt") or ""):match("Guide(%d)(%d+)"); return a and (a .. "." .. b) or "?"
end
function M.fetch()
  if M.busy then return end
  r.RecursiveCreateDirectory(M.out, 0); os.remove(M.out .. "/status.txt")
  M.busy, M.msg = r.time_precise(), nil
  r.ExecProcess("/bin/sh " .. q(dir .. "manual_fetch.sh") .. " " .. q(M.out), -1)
end
function M.tick()                                  -- called while the tab is drawn
  if not M.busy then return end
  local now = r.time_precise(); if now - (M.poll or 0) < 0.4 then return end
  M.poll = now
  local s = read("status.txt")
  if s then
    M.busy = nil; M.msg = s:match("^%a+ ?%a*") or "error"; M.msg = s:match("^error") and s:gsub("%s+$", "") or s:match("^%a+")
    have = nil; if M.msg == "ok" then M.S = nil end
  elseif now - M.busy > 1200 then M.busy = nil; M.msg = "error download" end
end

-- ------------------------------------------------------------------ sections: from one chapter title to the next
local function key(s) return (norm(s):gsub(" ", "")) end
function M.parse(text, chapters)
  local P, last = {}, 0
  for n, body in ("\n" .. text):gmatch("\f=== PAGE (%d+)\r?\n([^\f]*)") do
    n = tonumber(n); last = math.max(last, n)
    local L = {}
    for ln in (body .. "\n"):gmatch("(.-)\r?\n") do
      ln = ln:gsub("\239\191\188", ""):gsub("\194\160", " "):gsub("^%s+", ""):gsub("%s+$", "")
      if ln ~= "" and ln ~= tostring(n) then L[#L + 1] = ln end
    end
    if L[1] and L[1]:find("REAPER User Guide", 1, true) and #L[1] < 60 then table.remove(L, 1) end
    P[n] = L
  end
  local C, chap = {}, ""
  for lv, pg, title in (chapters .. "\n"):gmatch("(%d+)\t(%d+)\t(.-)\r?\n") do
    lv, pg = tonumber(lv), tonumber(pg)
    if lv == 1 then chap = title:gsub("^%d+%s+", "") end
    local k, at = key(title):sub(1, 16), nil
    if P[pg] then for i, ln in ipairs(P[pg]) do if k ~= "" and key(ln):sub(1, #k) == k then at = i; break end end end
    C[#C + 1] = { title = title, chap = chap, lv = lv, page = pg, at = at or 1, found = at ~= nil }
  end
  local S = {}
  for i, c in ipairs(C) do
    if not (c.lv == 1 and c.title:find("^Index")) then
      local nx = C[i + 1] or { page = last + 1, at = 1 }
      local L = {}
      for p = c.page, math.min(last, nx.page) do
        local pl = P[p] or {}
        local a, b = 1, #pl
        if p == c.page then a = c.found and c.at + 1 or 1 end
        if p == nx.page then b = nx.at - 1 end
        for k = a, b do if not (k == 1 and p > c.page and key(pl[k]) == key(c.chap)) then L[#L + 1] = pl[k] end end      -- without the running head
        if b >= a then c.last = p end
      end
      c.last = c.last or c.page
      c.lines = L
      c.head = #L == 0 and c.lv == 1               -- a chapter's title page line only: in the list of chapters, not in the search
      c.nt = c.head and " " or " " .. norm(c.title) .. " "; c.nb = " " .. norm(table.concat(L, " ")) .. " "
      S[#S + 1] = c
    end
  end
  return S
end
function M.sections()
  if not M.S then
    local t, c = read("text.txt"), read("chapters.txt")
    M.S = t and c and M.parse(t, c) or {}; M.LQ = nil
  end
  return M.S
end

-- ------------------------------------------------------------------ search
local STOP = {}
for w in ([[a az egy es vagy hogy hogyan mi mit mire miert hol hova mikor melyik van vannak lehet lehetne kell tudok tudom tudja szeretnem szeretnek akarok ben ban nak nek fel le be ki el meg ha csak egyszerre
  the an and or of to in on for with is are do does can how what where when which why i my me you your it this that be from by at as]]):gmatch("%S+") do STOP[w] = true end
-- Hungarian beginnings of words → the guide's English words; own list, on top of assistant_lib's A.HU_EN
local HU = { kompresszor = "compressor compression", kompressz = "compression", zengeto = "reverb", zenget = "reverb", visszhang = "delay echo", keslelt = "delay latency", keses = "latency", hangkartya = "device",
  zajzar = "gate", ekvalizer = "eq equalizer", hangszin = "eq", limiter = "limiter", hangol = "tuner pitch", ravetel = "take overdub", valtozat = "take playlist", sziluett = "peaks", csucs = "peak", hangossag = "loudness",
  telepit = "install", eltavolit = "remove uninstall", frissit = "update", gyorsbillentyu = "shortcut", parancs = "action command", szkript = "script", makro = "macro custom", egerkerek = "mousewheel", eger = "mouse", tema = "theme",
  utvonal = "routing", oldallanc = "sidechain", sztereo = "stereo", mono = "mono", sztem = "stems stem", keveres = "mixing mix", master = "master", hangfajl = "media file", import = "import", video = "video", tempoter = "tempo",
  utemmutato = "signature", hangnem = "key", akkord = "chord", dob = "drum", enek = "vocal", gitar = "guitar", zongora = "piano", hangjegy = "note", vezerlo = "controller control", hibakeres = "troubleshooting", kattog = "clicks pops",
  pattog = "pops clicks", biztonsagi = "backup", mentes = "save backup", keret = "frame", szerkeszt = "edit editing", tulvezerl = "clipping clip", elnemul = "mute", hurok = "loop", reszlet = "region", felven = "record recording", vehet = "record recording", vesz = "record recording", tobb = "multiple", almappa = "subfolder folder", driver = "driver", render = "render", stem = "stem", kabel = "routing", punch = "punch", metronom = "metronome click" }
local function lookup(t, w)
  local best
  for k in pairs(t) do if (#k <= 3 and w == k or #k > 3 and w:sub(1, #k) == k) and (not best or #k > #best) then best = k end end
  return best and t[best], best
end
local function stem(w)
  if #w > 5 then w = w:gsub("ing$", ""):gsub("ed$", "") end
  if #w > 3 then w = w:gsub("e?s$", ""):gsub("e$", "") end
  return w
end
local function terms(text)
  local T = {}
  for w in norm(text):gmatch("%S+") do
    if #w > 1 and not STOP[w] then
      local alt, seen = {}, {}
      local function add(x, k) x = stem(x); if #x > 1 and not seen[x] then seen[x] = true; alt[#alt + 1] = { x, k } end end
      add(w, 1)
      local a, ka = lookup(HU, w); local b, kb = lookup(HU_EN or {}, w)
      if a and b and #kb > #ka then a = b end
      for x in (a or b or ""):gmatch("%S+") do add(x, 0.9) end
      T[#T + 1] = alt
    end
  end
  return T
end
local function count(h, w) local n, p = 0, 1; w = " " .. w; while true do local a = h:find(w, p, true); if not a then return n end n = n + 1; p = a + 1; if n >= 40 then return n end end end
local function best_line(c, T)
  local b, bs = 1, -1
  for i, ln in ipairs(c.lines) do
    local h, s = " " .. norm(ln .. " " .. (c.lines[i + 1] or "")), 0
    for _, alt in ipairs(T) do for _, a in ipairs(alt) do if h:find(" " .. a[1], 1, true) then s = s + 1; break end end end
    if s > bs then b, bs = i, s end
    if s == #T then break end
  end
  return b
end
function M.search(text, max)
  local S = M.sections()
  if M.LQ == text then return M.LR end
  local T, R = terms(text), {}
  if #T > 0 then
    local W = {}
    local hits = {}
    for t, alt in ipairs(T) do
      local df = 0; hits[t] = {}
      -- an English word with a Hungarian ending ("renderelni", "looppal"): shorter and shorter until the guide knows it
      local known = false
      local function known_(x) for _, c in ipairs(S) do if c.nb:find(" " .. x, 1, true) or c.nt:find(" " .. x, 1, true) then return true end end return false end
      for _, a in ipairs(alt) do if known_(a[1]) then known = true; break end end
      if not known then
        local w = alt[1][1]
        for k = #w - 1, math.max(4, math.ceil(#w * 0.5)), -1 do if known_(w:sub(1, k)) then alt[#alt + 1] = { w:sub(1, k), 0.6 }; break end end
      end
      for i, c in ipairs(S) do
        local s = 0
        for _, a in ipairs(alt) do
          local nt, nb = count(c.nt, a[1]), count(c.nb, a[1])
          local v = ((nt > 0 and 5 or 0) + (nb > 0 and 1.6 * math.log(1 + nb) / (1 + #c.nb / 12000) or 0)) * a[2]
          if v > s then s = v end
        end
        if s > 0 then hits[t][i] = s; df = df + 1 end
      end
      W[t] = math.max(0.4, math.log((#S + 1) / (df + 1)))
    end
    local most = 0
    for i, c in ipairs(S) do
      local s, n = 0, 0
      for t = 1, #T do if hits[t][i] then s = s + hits[t][i] * W[t]; n = n + 1 end end
      if n > 0 then R[#R + 1] = { c = c, i = i, s = s * (n / #T) ^ 2 * (c.lv == 1 and 0.8 or 1), n = n }; most = math.max(most, n) end
    end
    for k = #R, 1, -1 do if R[k].n < most then table.remove(R, k) end end        -- the sections with the most of the typed words only
    table.sort(R, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.i < b.i end)
    for k = #R, (max or 40) + 1, -1 do R[k] = nil end
    for _, x in ipairs(R) do
      local b = best_line(x.c, T); local t = {}
      for k = b, math.min(#x.c.lines, b + 4) do t[#t + 1] = x.c.lines[k] end
      x.line, x.snip = b, table.concat(t, " ")
    end
  end
  M.LQ, M.LR = text, R
  return R
end

-- ------------------------------------------------------------------ reading: the PDF's lines joined into paragraphs
function M.paragraphs(c)
  if c.par then return c.par end
  local out, cur = {}, nil
  for i, ln in ipairs(c.lines) do
    local new = not cur or ln:find("^[%d]+[%.%)]%s") or ln:find("^\226\151\143") or ln:find("^\226\128\162") or ln:find("^%-%s") or (cur:find("[%.:!%?]$") and #(c.lines[i - 1] or "") < 88)
    if new then if cur then out[#out + 1] = cur end cur = ln
    elseif cur:find("%a%-$") then cur = cur .. ln
    else cur = cur .. " " .. ln end
  end
  if cur then out[#out + 1] = cur end
  c.par = out
  return out
end

-- ------------------------------------------------------------------ a whole page as a picture (made when asked for)
function M.page_file(n) return M.out .. "/page_" .. n .. ".png" end
function M.page(n)
  local f = M.page_file(n)
  if r.file_exists(f) then return "ok", f end
  if M.pg ~= n then
    M.pg, M.pg_t = n, r.time_precise()
    r.ExecProcess("/bin/sh " .. q(dir .. "manual_fetch.sh") .. " " .. q(M.out) .. " page " .. n, -1)
  end
  return r.time_precise() - M.pg_t > 15 and "error" or "wait"
end
function M.open_pdf() r.ExecProcess("/usr/bin/open " .. q(M.out .. "/guide.pdf"), -2) end
return M
end
