-- IYLAV: new genre / mix-style presets, made on request (MIX PRESETS > + NEW …). No artist or engineer names.
-- Same fields as the built-in profiles in preset_lib.lua (P.ARTISTS / ENG), including an = 1 / 0 (ANALOG on / off with
-- the preset; missing = off, the clean strips). Loaded without a REAPER restart.
return {
  artists = {
    { "French House / Disco", note = "tight dry drums, deep bass, filtered synths, vocoder, pumping bus glue",
      about = { "Punchy, dry disco drums and a deep, round bass; filtered synths and vocoder; warm analog / tape colour; little reverb, short filtered echoes; strong mix-bus glue." },
      c = 1.4, fast = 1, br = 1.5, lo = 2, sc = 1, eq = 1.1, an = 1, tape = 1,
      rv = { "Short Disco Room", 30, 40, 100, 5, 9000, 300 },
      dl = { "1/16 Filtered Echo", beats = 0.25, fb = -12, lp = 4000, hp = 500, width = 100 },
      m = { 2, 1, 3, -5, 0, 1 }, srv = { -28, -60, -24, -20, -20 }, sdl = { -60, -60, -24, -20, -20 } },
  },
  engineers = {
  },
}
