-- projects_lib.lua  –  Console PROJECTS: legutóbbi projektek, sablonok, projektmappák egy helyen.
-- Keresés, kedvencek, projekt-részletek (tempó, ütem, sávok, méret, dátum), megnyitás (új fülön is),
-- sablonból új projekt. A projektmappákat a háttérben, képkockánként kis adagokban vizsgálja, az eredményt
-- a ~/Reaper/Console/projects_cache.txt fájlba menti.
-- Az ötlet és a módszer a Reapertips (Alejandro Hernandez) "Project Launcher" scriptjéből származik (MIT,
-- lásd THIRD_PARTY_NOTICES.txt); a Console-hoz átdolgozva, ReaImGui nélkül.
local P = {}
local EXT = "Console"
local SEP = package.config:sub(1, 1)
local OSN = reaper.GetOS and reaper.GetOS() or ""
local IS_MAC = OSN:find("OSX") or OSN:find("mac")
local HOME = os.getenv("HOME") or ""
local DATA = HOME .. "/Reaper/Console"

local function lower(s) return (s or ""):lower() end
local function key(p) return IS_MAC and lower(p) or p end
local function basename(p) return (p:match("([^/\\]+)$") or p) end
local function dirname(p) return p:match("^(.*)[/\\][^/\\]+$") or "" end
local function strip_ext(n) return (n:gsub("%.[Rr][Pp][Pp]$", "")) end
P.basename, P.dirname, P.strip_ext = basename, dirname, strip_ext

-- ---------------------------------------------------------------- tárolt listák (ExtState, "|" elválasztva)
local function list_get(k)
  local out = {}
  for v in (reaper.GetExtState(EXT, "prj_" .. k) .. "\n"):gmatch("(.-)\n") do if v ~= "" then out[#out + 1] = v end end
  return out
end
local function list_set(k, t) reaper.SetExtState(EXT, "prj_" .. k, table.concat(t, "\n"), true) end

function P.roots() return list_get("roots") end
function P.add_root(path)
  if not path or path == "" then return end
  local r = P.roots()
  for _, v in ipairs(r) do if key(v) == key(path) then return end end
  r[#r + 1] = path
  list_set("roots", r)
  P.scan_start()
end
function P.remove_root(path)
  local r, out = P.roots(), {}
  for _, v in ipairs(r) do if key(v) ~= key(path) then out[#out + 1] = v end end
  list_set("roots", out)
  P.scan_start()
end

function P.favs()
  local m = {}
  for _, v in ipairs(list_get("favs")) do m[key(v)] = v end
  return m
end
function P.is_fav(path) return P.favs()[key(path)] ~= nil end
function P.toggle_fav(path)
  local m, out = P.favs(), {}
  if m[key(path)] then m[key(path)] = nil else m[key(path)] = path end
  for _, v in pairs(m) do out[#out + 1] = v end
  table.sort(out)
  list_set("favs", out)
end

-- ---------------------------------------------------------------- fájl-adatok
function P.mtime(path)
  if not reaper.JS_File_Stat then return nil end
  local ok, _, _, _, mt = pcall(reaper.JS_File_Stat, path)
  if not ok then return nil end
  if type(mt) == "number" then return mt end
  if type(mt) ~= "string" then return nil end
  local y, mo, d = mt:match("(%d%d%d%d)[-./](%d%d)[-./](%d%d)")
  if not y or tonumber(y) < 1990 then return nil end
  local h, mi, s = mt:match("(%d%d):(%d%d):(%d%d)")
  return os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h) or 12, min = tonumber(mi) or 0, sec = tonumber(s) or 0 })
end
function P.fmt_date(t)
  if not t then return "" end
  local now = os.time()
  if os.date("%Y%m%d", t) == os.date("%Y%m%d", now) then return "today " .. os.date("%H:%M", t) end
  if os.date("%Y%m%d", t) == os.date("%Y%m%d", now - 86400) then return "yesterday " .. os.date("%H:%M", t) end
  return os.date("%Y-%m-%d", t)
end
function P.fmt_size(b)
  if not b then return "" end
  if b < 1024 then return b .. " B" elseif b < 1048576 then return string.format("%.0f KB", b / 1024) end
  return string.format("%.1f MB", b / 1048576)
end

-- részletek az .RPP-ből (gyorsítótárazva)
P.detail_cache = {}
function P.details(path)
  local c = P.detail_cache[path]
  if c then return c end
  c = { ok = false }
  local f = io.open(path, "rb")
  if f then
    local data = f:read(4 * 1024 * 1024) or ""
    local size = f:seek("end")
    f:close()
    c.ok, c.size = true, size
    local bpm, num, den = data:match("\n%s*TEMPO ([%d%.]+) (%d+) (%d+)")
    c.bpm, c.num, c.den = tonumber(bpm), tonumber(num), tonumber(den)
    c.srate = tonumber(data:match("\n%s*SAMPLERATE (%d+)"))
    local n = 0
    for _ in data:gmatch("\n%s*<TRACK") do n = n + 1 end
    c.tracks = n
    local names = {}
    for raw in data:gmatch("<TRACK[^\n]*\n%s*NAME ([^\n]*)") do
      local nm = raw:gsub('^"(.*)"$', "%1")
      if #names < 24 then names[#names + 1] = nm ~= "" and nm or "–" end
    end
    c.names = names
    local items = 0
    for _ in data:gmatch("\n%s*<ITEM") do items = items + 1 end
    c.items = items
    c.notes = data:match("<NOTES[^\n]*\n%s*|([^\n]*)")
  end
  c.mtime = P.mtime(path)
  P.detail_cache[path] = c
  return c
end

-- ---------------------------------------------------------------- források
function P.recent()
  local ini = reaper.get_ini_file()
  local f = io.open(ini, "rb"); if not f then return {} end
  local text = f:read("a"); f:close()
  local ent, inr = {}, false
  for line in text:gmatch("[^\r\n]+") do
    local sec = line:match("^%[(.-)%]%s*$")
    if sec then inr = lower(sec) == "recent"
    elseif inr then
      local k, v = line:match("^([^=]+)=(.*)$")
      local idx = k and lower(k):match("^recent(%d+)$")
      if idx then
        v = v:gsub("%z", ""):match("^%s*(.-)%s*$")
        if v ~= "" then ent[#ent + 1] = { idx = tonumber(idx), path = v } end
      end
    end
  end
  table.sort(ent, function(a, b) return a.idx > b.idx end)
  local out, seen = {}, {}
  for _, e in ipairs(ent) do
    if not seen[key(e.path)] then seen[key(e.path)] = true; out[#out + 1] = { path = e.path, name = strip_ext(basename(e.path)) } end
  end
  return out
end

local function enum(dir, depth, out, exts)
  local i = 0
  while true do
    local fn = reaper.EnumerateFiles(dir, i)
    if not fn then break end
    local lf = lower(fn)
    for _, e in ipairs(exts) do
      if lf:sub(-#e) == e then out[#out + 1] = { path = dir .. SEP .. fn, name = strip_ext(fn), folder = dir } break end
    end
    i = i + 1
  end
  if depth > 0 then
    i = 0
    while true do
      local sd = reaper.EnumerateSubdirectories(dir, i)
      if not sd then break end
      if sd:sub(1, 1) ~= "." then enum(dir .. SEP .. sd, depth - 1, out, exts) end
      i = i + 1
    end
  end
end

function P.templates()
  local out = {}
  local base = reaper.GetResourcePath() .. SEP .. "ProjectTemplates"
  enum(base, 3, out, { ".rpp" })
  for _, it in ipairs(out) do
    local rel = it.folder:sub(#base + 2)
    it.section = rel ~= "" and rel or "Templates"
  end
  table.sort(out, function(a, b) if a.section ~= b.section then return a.section < b.section end return lower(a.name) < lower(b.name) end)
  return out
end

-- ---------------------------------------------------------------- mappa-vizsgálat (adagolva)
P.scan = { list = nil, queue = nil, busy = false, done_at = nil }
local function cache_file() return DATA .. "/projects_cache.txt" end
function P.cache_load()
  local f = io.open(cache_file(), "r")
  local list = {}
  if f then
    for line in f:lines() do
      local root, path = line:match("^(.-)\t(.+)$")
      if path then list[#list + 1] = { path = path, name = strip_ext(basename(path)), folder = dirname(path), root = root } end
    end
    f:close()
  end
  P.scan.list = list
  return list
end
local function cache_save(list)
  reaper.RecursiveCreateDirectory(DATA, 0)
  local f = io.open(cache_file(), "w"); if not f then return end
  for _, it in ipairs(list) do f:write((it.root or ""), "\t", it.path, "\n") end
  f:close()
end
function P.scan_start()
  local q = {}
  for _, r in ipairs(P.roots()) do q[#q + 1] = { dir = r, depth = 6, root = r } end
  P.scan.queue, P.scan.found, P.scan.busy, P.scan.dirs = q, {}, #q > 0, 0
  if #q == 0 then P.scan.list = {}; cache_save({}) end
end
-- képkockánként hívva: legfeljebb `budget` mappa
function P.scan_step(budget)
  local S = P.scan
  if not S.busy then return end
  local t0 = reaper.time_precise()
  while #S.queue > 0 and reaper.time_precise() - t0 < (budget or 0.008) do
    local job = table.remove(S.queue, 1)
    S.dirs = S.dirs + 1
    local i = 0
    while true do
      local fn = reaper.EnumerateFiles(job.dir, i)
      if not fn then break end
      if lower(fn):sub(-4) == ".rpp" then
        S.found[#S.found + 1] = { path = job.dir .. SEP .. fn, name = strip_ext(fn), folder = job.dir, root = job.root }
      end
      i = i + 1
    end
    if job.depth > 0 then
      i = 0
      while true do
        local sd = reaper.EnumerateSubdirectories(job.dir, i)
        if not sd then break end
        -- a projektek mellett lévő médiamappákba nem megyünk le
        local l = lower(sd)
        if sd:sub(1, 1) ~= "." and l ~= "media" and l ~= "audio files" and l ~= "peaks" and l ~= "backups" and not l:match("%.app$") then
          S.queue[#S.queue + 1] = { dir = job.dir .. SEP .. sd, depth = job.depth - 1, root = job.root }
        end
        i = i + 1
      end
    end
  end
  if #S.queue == 0 then
    S.busy = false
    table.sort(S.found, function(a, b) return lower(a.path) < lower(b.path) end)
    S.list, S.done_at = S.found, os.time()
    cache_save(S.list)
  end
end
function P.folders()
  if not P.scan.list then P.cache_load() end
  return P.scan.list or {}
end

-- ---------------------------------------------------------------- szűrés
local function fold(s)
  s = lower(s)
  local map = { ["á"] = "a", ["é"] = "e", ["í"] = "i", ["ó"] = "o", ["ö"] = "o", ["ő"] = "o", ["ú"] = "u", ["ü"] = "u", ["ű"] = "u",
    ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ö"] = "o", ["Ő"] = "o", ["Ú"] = "u", ["Ü"] = "u", ["Ű"] = "u" }
  return (s:gsub("[\192-\244][\128-\191]*", function(c) return map[c] or c end))
end
function P.filter(list, q)
  if not q or q == "" then return list end
  local words = {}
  for w in fold(q):gmatch("%S+") do words[#words + 1] = w end
  local out = {}
  for _, it in ipairs(list) do
    local hay = fold(it.name .. " " .. (it.folder or dirname(it.path)) .. " " .. (it.section or ""))
    local ok = true
    for _, w in ipairs(words) do if not hay:find(w, 1, true) then ok = false break end end
    if ok then out[#out + 1] = it end
  end
  return out
end

-- ---------------------------------------------------------------- létezés (a Finderben törölt projektek eltűnnek)
P.ex_cache = {}
function P.alive(list)
  local now = reaper.time_precise()
  local out = {}
  for _, it in ipairs(list) do
    local c = P.ex_cache[it.path]
    if not c or now - c.t > 3 then c = { ok = reaper.file_exists(it.path), t = now }; P.ex_cache[it.path] = c end
    if c.ok then out[#out + 1] = it end
  end
  return out
end

-- ---------------------------------------------------------------- törlés (a Kukába, visszaállítható)
-- everything inside a folder, all its subfolders too: { files, bytes, rpp }. nil = could not be looked through to the end
-- (too deep, too many, a folder that cannot be read): then nobody may offer to delete it.
-- 1.101.479: until then only the folder's own files were looked at, and a project folder with other projects in its
-- subfolders was offered to the Trash as a whole.
P.WALK_MAX, P.WALK_DEPTH = 50000, 12
local function walk(dir)
  local r = { files = 0, bytes = 0, rpp = 0 }
  local function go(d, depth)
    if depth > P.WALK_DEPTH then return false end
    reaper.EnumerateFiles(d, -1)              -- REAPER keeps folder listings: read this one anew
    local i = 0
    while true do
      local fn = reaper.EnumerateFiles(d, i)
      if not fn then break end
      r.files = r.files + 1
      if r.files > P.WALK_MAX then return false end
      if lower(fn):sub(-4) == ".rpp" then r.rpp = r.rpp + 1 end
      local f = io.open(d .. SEP .. fn, "rb")
      if f then r.bytes = r.bytes + (f:seek("end") or 0); f:close() end
      i = i + 1
    end
    reaper.EnumerateSubdirectories(d, -1)
    i = 0
    while true do
      local sd = reaper.EnumerateSubdirectories(d, i)
      if not sd then break end
      if sd ~= "." and sd ~= ".." and not go(d .. SEP .. sd, depth + 1) then return false end
      i = i + 1
    end
    return true
  end
  return go(dir, 0) and r or nil
end
-- may the project's folder go to the Trash as a whole? Only when it holds this one project, in its subfolders too, and is
-- not a place of its own (home folder and everything directly in it, a disk, a project folder of the list or one above it).
-- Returns the folder and what is in it, else nil
function P.own_folder(path)
  local d = dirname(path)
  if d == "" or d == "/" or HOME == "" then return nil end
  if key(d) == key(HOME) or key(dirname(d)) == key(HOME) or key(HOME):sub(1, #d + 1) == key(d) .. "/" then return nil end
  if key(d) == key(HOME .. "/Library") or key(d):sub(1, #HOME + 9) == key(HOME .. "/Library/") then return nil end
  if d:match("^/Volumes/[^/]+$") or d:match("^/[^/]+$") or d:match("^%a:[/\\]?$") then return nil end
  for _, r in ipairs(P.roots()) do
    if key(r) == key(d) or key(r):sub(1, #d + 1) == key(d) .. SEP then return nil end
  end
  local w = walk(d)
  if w and w.rpp == 1 then return d, w end
end
function P.is_open(path)
  local i = 0
  while true do
    local proj, fn = reaper.EnumProjects(i)
    if not proj then break end
    if fn and key(fn) == key(path) then return true end
    i = i + 1
  end
  return false
end
local function to_trash(p)
  local name = basename(p)
  local trash = HOME .. "/.Trash/"
  local dst = trash .. name
  if reaper.file_exists(dst) or os.rename(dst, dst) then dst = trash .. name .. " " .. os.date("%H.%M.%S") end
  if os.rename(p, dst) then return true end
  -- másik kötet: a Finder teszi a Kukába
  local sf = (os.getenv("TMPDIR") or "/tmp/") .. "/flow_trash.applescript"
  local f = io.open(sf, "w"); if not f then return false end
  -- the backslash first, then the quotation mark: otherwise a name could end the text and go on as a command
  f:write('tell application "Finder" to delete (POSIX file "' .. p:gsub('\\', '\\\\'):gsub('"', '\\"') .. '")\n'); f:close()
  local r = reaper.ExecProcess('/usr/bin/osascript "' .. sf .. '"', 20000)
  os.remove(sf)
  return r ~= nil and r:match("^%s*0") ~= nil
end
function P.trash(path, whole_folder)
  if whole_folder and not P.own_folder(path) then return false end      -- looked at once more, right before it goes
  local target = whole_folder and dirname(path) or path
  local ok = to_trash(target)
  if ok and not whole_folder then
    -- a projekt mentései (.rpp-bak) is mehetnek
    local bak = path .. "-bak"
    if reaper.file_exists(bak) then to_trash(bak) end
  end
  if not ok then return false end
  P.ex_cache[path] = { ok = false, t = reaper.time_precise() }
  P.detail_cache[path] = nil
  if P.scan.list then
    local keep = {}
    for _, it in ipairs(P.scan.list) do
      if not (whole_folder and it.path:sub(1, #target + 1) == target .. "/") and it.path ~= path then keep[#keep + 1] = it end
    end
    P.scan.list = keep
    cache_save(keep)
  end
  local favs, out = P.favs(), {}
  for _, v in pairs(favs) do if v ~= path then out[#out + 1] = v end end
  list_set("favs", out)
  return ok
end

-- ---------------------------------------------------------------- megnyitás
function P.open(path, new_tab)
  if new_tab then reaper.Main_OnCommand(40859, 0) end      -- New project tab
  reaper.Main_openProject(path)
end
function P.open_template(path, new_tab)
  if new_tab then reaper.Main_OnCommand(40859, 0) end
  reaper.Main_openProject("template:" .. path)
end
function P.reveal(path)
  -- (single quotes: a quotation mark or $(…) in the name stays part of the name)
  if IS_MAC then os.execute("/usr/bin/open -R '" .. path:gsub("'", "'\\''") .. "' &")
  elseif reaper.CF_LocateInExplorer then reaper.CF_LocateInExplorer(path) end
end
function P.pick_folder()
  if reaper.JS_Dialog_BrowseForFolder then
    local ok, p = reaper.JS_Dialog_BrowseForFolder("Add a project folder", HOME)
    if ok == 1 and p and p ~= "" then return p end
    return nil
  end
  local ok, p = reaper.GetUserInputs("Add a project folder", 1, "Folder path:,extrawidth=320", HOME .. "/Documents/REAPER Media")
  if ok and p ~= "" then return p end
end

return P
