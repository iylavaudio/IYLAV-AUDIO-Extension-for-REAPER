-- stem_model_lib.lua – builds the stem separation model on the user's own Mac (1.101.439).
-- IYLAV does not contain or distribute the HTDemucs weights. The user downloads the author's
-- original file; this puts its values into the Core ML form that IYLAV's helper reads. In the package are only the network
-- description (HTDemucs6s_network.mlmodel, the weights in it are zeros) and the list of positions (HTDemucs6s_recipe.lua).
local M = {}
local sp, su = string.pack, string.unpack

-- the header of a safetensors file: name -> { dtype, first byte, last byte }
function M.index(f)
  local h = f:read(8); if not h or #h < 8 then return nil, "not a safetensors file" end
  local n = su("<I8", h); if n < 2 or n > 10000000 then return nil, "not a safetensors file" end
  local js = f:read(n); if not js or #js < n then return nil, "incomplete file" end
  local t, c = {}, 0
  for name, body in js:gmatch('"([^"]+)"%s*:%s*(%b{})') do
    local dt = body:match('"dtype"%s*:%s*"(%w+)"')
    local a, b = body:match('"data_offsets"%s*:%s*%[%s*(%d+)%s*,%s*(%d+)%s*%]')
    if dt and a then t[name] = { dt = dt, a = 8 + n + tonumber(a), b = 8 + n + tonumber(b) }; c = c + 1 end
  end
  return t, c
end

-- 16-bit -> 32-bit floats (exact); a table of the 65536 values would cost more than it saves
local function widen(s)
  local o = {}
  for i = 1, #s, 2 do
    local h = su("<I2", s, i)
    local sg, e, m = (h >> 15) == 1 and -1.0 or 1.0, (h >> 10) & 31, h & 1023
    local v = e == 0 and m * 2.0 ^ -24 or e == 31 and (m == 0 and math.huge or 0 / 0) or (1024 + m) * 2.0 ^ (e - 25)
    o[#o + 1] = sp("<f", sg * v)
  end
  return table.concat(o)
end

-- src: the author's file; dir: Console/ai/models/; step(p): called now and then with the progress 0 … 1 (may yield)
function M.build(src, dir, step)
  step = step or function() end
  local ok, R = pcall(dofile, dir .. "HTDemucs6s_recipe.lua"); if not ok then return nil, "recipe: " .. tostring(R) end
  local f = io.open(src, "rb"); if not f then return nil, "the downloaded file is missing" end
  local ix, cnt = M.index(f); if not ix then f:close() return nil, cnt end
  if cnt ~= R.tensors then f:close() return nil, "unexpected content (" .. cnt .. " tensors)" end
  local function values(name, at, n)
    local t = ix[name]; if not t then error("missing: " .. name, 0) end
    if t.dt ~= "F16" then error("unexpected number format: " .. t.dt, 0) end
    if t.a + (at + n) * 2 > t.b then error("too short: " .. name, 0) end
    f:seek("set", t.a + at * 2)
    local s = f:read(n * 2); if not s or #s < n * 2 then error("incomplete file", 0) end
    return s
  end
  local out = dir .. "HTDemucs6s.mlpackage.new/"
  local function floats(hex) local t = {}; for x in hex:gmatch("%x%x%x%x%x%x%x%x") do t[#t + 1] = su("<f", (x:gsub("%x%x", function(c) return string.char(tonumber(c, 16)) end))) end return t end
  local function f32(x) return (su("<f", sp("<f", x))) end
  local w
  local done, err = pcall(function()
    w = io.open(out .. "Data/com.apple.CoreML/weights/weight.bin", "wb"); if not w then error("cannot write the model", 0) end
    -- blocks in ascending order; each one: a 64-byte header, the data, zeros up to the next multiple of 64
    local B = {}
    for _, b in ipairs(R.blobs) do B[#B + 1] = b end
    B[#B + 1] = { R.zeros[1], "", 0, R.zeros[2], "z" }
    for _, q in ipairs({ { R.sin_w, 1 }, { R.cos_w, 2 }, { R.sin_h, 3 }, { R.cos_h, 4 } }) do B[#B + 1] = { q[1], q[2], 0, 258048, "p" } end
    B[#B + 1] = { R.time, "", 0, 516096, "t" }
    table.sort(B, function(a, b) return a[1] < b[1] end)
    w:write(sp("<I4I4", #B, 2), string.rep("\0", 56))
    local pos = 64
    local div, den = floats(R.div), floats(R.den)
    for i, b in ipairs(B) do
      local at, name, first, n, kind = table.unpack(b)
      if at < pos then error("recipe: order", 0) end
      w:write(string.rep("\0", at - pos))
      local half = kind == "h"
      local bytes = n * (half and 2 or 4)
      if kind == "e" then bytes = 48 * 512 * 336 * 4 end
      w:write(sp("<I4I4I8I8", 0xdeadbeef, half and 1 or 2, bytes, at + 64), string.rep("\0", 40))
      if half then w:write(values(name, first, n))
      elseif kind == "f" then w:write(widen(values(name, first, n)))
      elseif kind == "z" then local z = string.rep("\0", 65536); for _ = 1, bytes // 65536 do w:write(z) end; w:write(string.rep("\0", bytes % 65536))
      elseif kind == "e" then            -- [48 channels][512 frequencies], doubled, the same for all the 336 time steps
        local s = widen(values(name, 0, 48 * 512))
        for c = 0, 47 do
          local o = {}
          for q = 0, 511 do o[q + 1] = string.rep(sp("<f", su("<f", s, (q * 48 + c) * 4 + 1) * 2), 336) end
          w:write(table.concat(o)); step(pos / R.size)
        end
      elseif kind == "p" then            -- position in the spectrogram: 96 frequencies, 8 rows, 336 columns
        local fn = (name == 1 or name == 3) and math.sin or math.cos
        for c = 1, 96 do
          local o = {}
          if name <= 2 then
            for x = 0, 335 do o[x + 1] = sp("<f", fn(f32(x * div[c]))) end
            w:write(string.rep(table.concat(o), 8))
          else
            for y = 0, 7 do o[y + 1] = string.rep(sp("<f", fn(f32(y * div[c]))), 336) end
            w:write(table.concat(o))
          end
        end
      elseif kind == "t" then            -- position in time: 1344 steps, 192 cosines and 192 sines
        for x = 0, 1343 do
          local o = {}
          for c = 1, 192 do local p = f32(x / den[c]); o[c] = sp("<f", math.cos(p)); o[c + 192] = sp("<f", math.sin(p)) end
          w:write(table.concat(o))
          if x % 256 == 0 then step(pos / R.size) end
        end
      end
      pos = at + 64 + bytes
      if i % 40 == 0 then step(pos / R.size) end
    end
    w:write(string.rep("\0", R.size - pos)); w:close(); w = nil
    -- the network description, with the shortest tensors put in
    local nf = io.open(dir .. "HTDemucs6s_network.mlmodel", "rb"); if not nf then error("the network description is missing", 0) end
    local s = nf:read("a"); nf:close()
    local o, p = {}, 0
    for _, b in ipairs(R.patch) do
      local d = values(b[2], 0, b[3]); if b[4] == "f" then d = widen(d) end
      o[#o + 1] = s:sub(p + 1, b[1]); o[#o + 1] = d; p = b[1] + #d
    end
    o[#o + 1] = s:sub(p + 1)
    local mf = io.open(out .. "Data/com.apple.CoreML/model.mlmodel", "wb"); if not mf then error("cannot write the model", 0) end
    mf:write(table.concat(o)); mf:close()
  end)
  f:close(); if w then w:close() end
  if not done then return nil, tostring(err) end
  step(1)
  return true
end
return M
