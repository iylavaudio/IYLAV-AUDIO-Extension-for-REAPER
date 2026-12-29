-- headphone_lib.lua – headphone correction on REAPER's ReaEQ in the MONITORING FX chain (1.101.482; until then our own plug-in Flow_HeadphoneEQ.jsfx).
-- Only what you hear, never the render. The values: AutoEq (Jaakko Pasanen, MIT licence, github.com/jaakkopasanen/AutoEq), the 10-band parametric results
-- computed from oratory1990's measurements against the Harman over-ear 2018 target; type (1 low shelf, 2 bell, 4 high shelf), frequency, gain, Q.
-- Level: the average of the correction over 40 Hz – 8 kHz is taken back out, so what goes in comes out equally loud.
--   HP = dofile(dir .. "headphone_lib.lua").init(L, RU, E)
local HP = {}
local L, RU, E
HP.NAME = "IYLAV – Headphone EQ"
HP.LIST = {
  { "Beyerdynamic DT 990 PRO (250 ohm)", { { 1, 105, 10.1, 0.7 }, { 2, 541, 3.1, 0.52 }, { 2, 64, -7.4, 0.38 }, { 2, 7731, -4.6, 1.06 }, { 2, 640, 0.6, 2.47 }, { 4, 10000, -9.8, 0.7 }, { 2, 7136, 3.1, 2.08 }, { 2, 5897, -4.8, 5.3 }, { 2, 4193, 1.1, 1.51 }, { 2, 9436, 2.7, 3.53 } } },
  { "AKG K371", { { 1, 105, -2.7, 0.7 }, { 2, 182, -2.3, 1.23 }, { 2, 4038, 5.0, 3.6 }, { 2, 67, 3.1, 1.41 }, { 2, 1066, -0.8, 2.57 }, { 4, 10000, 2.4, 0.7 }, { 2, 5564, -1.6, 3.89 }, { 2, 4232, 0.9, 5.03 }, { 2, 524, 0.3, 1.66 }, { 2, 2048, 0.5, 4.67 } } },
  { "Beyerdynamic DT 770 PRO", { { 1, 105, -3.0, 0.7 }, { 2, 6430, -4.2, 0.97 }, { 2, 3684, 6.8, 2.88 }, { 2, 213, 3.5, 2.46 }, { 2, 139, -3.9, 4.92 }, { 4, 10000, -5.4, 0.7 }, { 2, 93, 3.5, 3 }, { 2, 9561, 2.3, 1.86 }, { 2, 45, -1.3, 1.74 }, { 2, 119, -2.1, 5.83 } } },
  { "Beyerdynamic DT 880", { { 1, 105, 7.4, 0.7 }, { 2, 112, -3.4, 0.3 }, { 2, 1320, 2.1, 0.54 }, { 2, 5760, -6.1, 4.97 }, { 2, 4480, 3.9, 4.24 }, { 4, 10000, -3.1, 0.7 }, { 2, 480, 0.5, 2.4 }, { 2, 234, -0.4, 2.41 }, { 2, 940, -0.6, 4.04 }, { 2, 2939, -0.5, 4.92 } } },
  { "Beyerdynamic DT 1990 PRO (balanced pads)", { { 1, 105, 3.3, 0.7 }, { 2, 206, -3.8, 0.38 }, { 2, 2099, 2.5, 2.08 }, { 2, 787, 3.3, 0.75 }, { 2, 4397, 4.2, 4.53 }, { 4, 10000, -5.2, 0.7 }, { 2, 7240, -2.1, 3.48 }, { 2, 54, -0.4, 1.48 }, { 2, 85, 0.6, 2.98 }, { 2, 4716, 1.0, 5.98 } } },
  { "Sony MDR-7506", { { 1, 105, 10.3, 0.7 }, { 2, 5435, -3.8, 0.9 }, { 2, 847, 1.9, 0.7 }, { 2, 230, 3.7, 2.08 }, { 2, 48, -9.5, 0.52 }, { 4, 10000, 3.8, 0.7 }, { 2, 7530, -1.4, 3.26 }, { 2, 2916, -1.9, 5.57 }, { 2, 3748, 2.6, 5.91 }, { 2, 4456, -1.6, 6 } } },
  { "Audio-Technica ATH-M50x", { { 1, 105, 0.6, 0.7 }, { 2, 156, -5.2, 0.73 }, { 2, 326, 5.3, 1.59 }, { 2, 7077, 2.8, 2.22 }, { 2, 3483, 2.1, 5.82 }, { 4, 10000, -4.1, 0.7 }, { 2, 45, -1.1, 1.9 }, { 2, 66, 1.4, 3.59 }, { 2, 787, -0.5, 1.79 }, { 2, 1640, 0.9, 3.41 } } },
  { "Audio-Technica ATH-M40x", { { 1, 105, 17.6, 0.7 }, { 2, 48, -16.9, 0.29 }, { 2, 348, 6.0, 0.87 }, { 2, 5150, 3.3, 4.1 }, { 2, 2979, 1.8, 1.99 }, { 4, 10000, -6.9, 0.7 }, { 2, 1378, -1.4, 2.13 }, { 2, 796, 0.6, 1.67 }, { 2, 6306, 1.6, 5.1 }, { 2, 2225, 0.8, 3.7 } } },
  { "Audio-Technica ATH-R70x", { { 1, 105, 7.5, 0.7 }, { 2, 4308, 4.8, 0.51 }, { 2, 93, -4.4, 0.43 }, { 2, 3519, -3.2, 4.05 }, { 2, 2149, -3.1, 0.96 }, { 4, 10000, -1.5, 0.7 }, { 2, 4518, 1.3, 6 }, { 2, 58, -0.6, 2.31 }, { 2, 34, 0.7, 3.6 }, { 2, 106, 0.3, 1.84 } } },
  { "Sennheiser HD 280 PRO", { { 1, 105, -4.2, 0.7 }, { 2, 475, -2.1, 0.42 }, { 2, 3946, 5.9, 1.82 }, { 2, 77, 4.7, 2.17 }, { 2, 41, -3.0, 1.35 }, { 4, 10000, 3.0, 0.7 }, { 2, 126, -3.7, 3.71 }, { 2, 178, 2.3, 3.81 }, { 2, 101, 2.7, 6 }, { 2, 7834, 1.1, 3.95 } } },
  { "Sennheiser HD 560S", { { 1, 105, 9.0, 0.7 }, { 2, 8983, 4.4, 2.63 }, { 2, 54, -5.4, 0.48 }, { 2, 1148, -1.5, 2.38 }, { 2, 491, 0.6, 1.23 }, { 4, 10000, -3.9, 0.7 }, { 2, 7451, 2.0, 3.91 }, { 2, 4502, -1.7, 6 }, { 2, 1937, 0.9, 3.93 }, { 2, 5639, -0.9, 6 } } },
  { "Sennheiser HD 600", { { 1, 105, 6.5, 0.7 }, { 2, 125, -2.7, 0.55 }, { 2, 8445, 3.3, 1.61 }, { 2, 522, 0.7, 1.02 }, { 2, 1298, -1.2, 2.14 }, { 4, 10000, -3.1, 0.7 }, { 2, 3158, -1.8, 3.67 }, { 2, 2166, 0.9, 3.32 }, { 2, 6639, 2.2, 5.82 }, { 2, 5433, -1.2, 5.7 } } },
  { "Sennheiser HD 650", { { 1, 105, 6.4, 0.7 }, { 2, 8800, 5.1, 1.42 }, { 2, 118, -3.1, 0.5 }, { 2, 37, 0.7, 3.96 }, { 2, 3169, -1.7, 3.89 }, { 4, 10000, -2.1, 0.7 }, { 2, 1227, -1.2, 2.53 }, { 2, 2055, 1.2, 3.23 }, { 2, 587, 0.4, 1.19 }, { 2, 5332, -1.1, 5.75 } } },
  { "Sennheiser HD 800 S", { { 1, 105, 6.6, 0.7 }, { 2, 142, -2.3, 0.3 }, { 2, 1959, 2.5, 0.88 }, { 2, 5679, -4.4, 4.36 }, { 2, 212, -0.5, 2.36 }, { 4, 10000, -4.3, 0.7 }, { 2, 1043, -1.0, 2.89 }, { 2, 1445, 1.0, 3.43 }, { 2, 2640, -0.9, 4.01 }, { 2, 3421, 1.3, 5.47 } } },
  { "AKG K240 Studio", { { 1, 105, 6.3, 0.7 }, { 2, 204, -3.2, 0.33 }, { 2, 4207, 5.2, 3.07 }, { 2, 1585, 5.4, 3.15 }, { 2, 75, 2.9, 1.48 }, { 4, 10000, 1.8, 0.7 }, { 2, 6459, -2.3, 2.56 }, { 2, 5428, 2.7, 3.81 }, { 2, 2689, -1.7, 4.63 }, { 2, 9322, -2.0, 2.55 } } },
  { "AKG K271 MKII", { { 1, 105, 6.2, 0.7 }, { 2, 812, -3.2, 0.18 }, { 2, 4439, 8.0, 1.08 }, { 2, 145, 6.6, 1.69 }, { 2, 8134, -4.5, 0.99 }, { 4, 10000, 2.3, 0.7 }, { 2, 1771, -3.4, 2.92 }, { 2, 830, 3.3, 2.86 }, { 2, 2453, 2.0, 2.96 }, { 2, 650, -2.9, 5.06 } } },
  { "AKG K361", { { 1, 105, -2.3, 0.7 }, { 2, 149, -3.3, 1.47 }, { 2, 4019, 5.9, 2.87 }, { 2, 75, 1.3, 2.02 }, { 2, 42, -1.4, 1.64 }, { 4, 10000, -1.2, 0.7 }, { 2, 2560, -1.0, 2.54 }, { 2, 378, 0.7, 1.79 }, { 2, 7330, 2.4, 5.94 }, { 2, 1338, -1.0, 2.72 } } },
  { "AKG K702", { { 1, 105, 7.1, 0.7 }, { 2, 119, -2.7, 0.23 }, { 2, 9459, 3.2, 3.19 }, { 2, 730, 3.2, 1.22 }, { 2, 2241, -3.5, 3.8 }, { 4, 10000, -1.7, 0.7 }, { 2, 3721, 3.4, 2.02 }, { 2, 5483, -4.7, 4.79 }, { 2, 2633, -2.0, 5.29 }, { 2, 56, -0.6, 2.62 } } },
  { "AKG K712 PRO", { { 1, 105, 6.9, 0.7 }, { 2, 143, -3.6, 0.23 }, { 2, 1217, 5.0, 1.43 }, { 2, 3049, 4.8, 3.18 }, { 2, 2178, -3.4, 3.3 }, { 4, 10000, -0.3, 0.7 }, { 2, 5868, -2.6, 5.87 }, { 2, 67, -0.6, 1.75 }, { 2, 157, 0.9, 1.87 }, { 2, 243, -0.5, 2.27 } } },
  { "Shure SRH840", { { 1, 105, 6.2, 0.7 }, { 2, 107, -8.3, 0.8 }, { 2, 279, 2.9, 0.36 }, { 2, 58, 2.4, 4.17 }, { 2, 5991, -1.8, 2.6 }, { 4, 10000, -2.0, 0.7 }, { 2, 1946, -0.7, 2.63 }, { 2, 39, -0.4, 3.26 }, { 2, 261, 0.6, 3.14 }, { 2, 332, -0.8, 4.7 } } },
  { "Shure SRH1840", { { 1, 105, 6.2, 0.7 }, { 2, 3060, -4.5, 1.4 }, { 2, 581, 2.0, 0.95 }, { 2, 4732, 4.2, 3.22 }, { 2, 180, -1.2, 0.82 }, { 4, 10000, -1.1, 0.7 }, { 2, 59, 0.5, 2.87 }, { 2, 89, -0.2, 2.05 }, { 2, 6333, -1.0, 6 }, { 2, 7292, 1.3, 5.96 } } },
  { "Neumann NDH 20", { { 1, 105, -2.7, 0.7 }, { 2, 194, -3.7, 0.86 }, { 2, 2307, 6.0, 1.68 }, { 2, 3430, -4.7, 2.52 }, { 2, 1753, 2.5, 2.42 }, { 4, 10000, 3.0, 0.7 }, { 2, 797, -0.8, 1.69 }, { 2, 83, 1.2, 3.07 }, { 2, 40, -0.6, 1.43 }, { 2, 7033, 2.7, 5.9 } } },
  { "Neumann NDH 30", { { 1, 105, 3.7, 0.7 }, { 2, 160, -2.3, 0.19 }, { 2, 9234, 6.1, 1 }, { 2, 2262, 3.5, 1.99 }, { 2, 3647, -3.9, 3.86 }, { 4, 10000, -0.0, 0.7 }, { 2, 504, 0.6, 1.11 }, { 2, 1033, -1.2, 2.73 }, { 2, 53, -0.8, 1.98 }, { 2, 66, 0.6, 4.36 } } },
  { "Audeze LCD-X (2021)", { { 1, 105, 6.0, 0.7 }, { 2, 771, -2.3, 1.95 }, { 2, 3763, 6.7, 1.86 }, { 2, 121, -3.4, 0.22 }, { 2, 8942, 2.0, 2.46 }, { 4, 10000, -4.9, 0.7 }, { 2, 59, -0.6, 1.38 }, { 2, 108, 0.6, 1.44 }, { 2, 1919, 1.5, 4.66 }, { 2, 5625, -1.4, 6 } } },}
local REC = 0x1000000
function HP.model() return math.floor(tonumber(reaper.GetExtState("Console", "hp_model")) or 0) end      -- 0 = none
function HP.amount() return tonumber(reaper.GetExtState("Console", "hp_amount")) or 100 end
function HP.label(i) local h = HP.LIST[i or HP.model()]; return h and h[1] or nil end
function HP.find()
  local m = reaper.GetMasterTrack(0)
  for k = 0, reaper.TrackFX_GetRecCount(m) - 1 do
    local _, nm = reaper.TrackFX_GetFXName(m, REC + k, "")
    if nm == HP.NAME and RU.kind(m, REC + k) == "reaeq" then return m, REC + k end
  end
  return m, -1
end
function HP.bands(i, amount, sr)
  local o = {}
  for k, b in ipairs(HP.LIST[i][2]) do
    local g = b[3] * amount / 100
    o[k] = { b[1], b[2], g, b[1] == 2 and E.bw_bell(b[4], b[2], sr) or E.bw_shelf(b[4], g) }
  end
  return o, HP.level(o, sr)
end
function HP.level(b, sr)
  local lm = 0
  for j = 0, 31 do lm = lm + E.db(b, 40 * 200 ^ (j / 31), sr) end
  return -lm / 32
end
-- another amount for the headphone that is in: what was changed by hand stays in proportion
function HP.set_amount(k)
  local m, fx = HP.find()
  if fx < 0 or not E.scale(m, fx, k / math.max(1, HP.amount())) then return false end
  E.out(m, fx, HP.level(E.read(m, fx), E.rate()) + (tonumber(reaper.GetExtState("Console", "hp_out")) or 0))
  reaper.SetExtState("Console", "hp_amount", tostring(k), true)
  return true
end
-- the chosen headphone into the monitoring chain (after Console Monitor); extra = a level kept from the old plug-in's OUTPUT
function HP.set(i, amount, extra)
  if not HP.LIST[i] then return false end
  local m, fx = HP.find()
  if fx < 0 then
    local r = reaper.TrackFX_AddByName(m, "ReaEQ (Cockos)", true, -1)
    if not r or r < 0 then return false end
    fx = r >= REC and r or REC + r
    reaper.TrackFX_SetNamedConfigParm(m, fx, "renamed_name", HP.NAME)
  end
  if extra then reaper.SetExtState("Console", "hp_out", tostring(extra), true) end
  extra = tonumber(reaper.GetExtState("Console", "hp_out")) or 0
  local b, lev = HP.bands(i, amount, E.rate())
  if not E.write(m, fx, b, lev + extra) then return false end
  reaper.SetExtState("Console", "hp_model", tostring(i), true); reaper.SetExtState("Console", "hp_amount", tostring(amount), true)
  return true, fx
end
-- the old plug-in in the monitoring chain → ReaEQ at the same place, with the same headphone and amount. "none" = there was none; its crossfeed is
-- not taken over. Returns what it did, for the log and the notice
function HP.init(l, ru, e) L, RU, E = l, ru, e; return HP end
return HP
