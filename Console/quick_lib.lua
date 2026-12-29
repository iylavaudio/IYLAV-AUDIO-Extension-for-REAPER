-- quick_lib.lua  –  Education quick tables: one row per source, short labels instead of sentences.
-- MICS: { source, mic, distance, aim, eq, cat = <MICS category>, fig = <figure name or nil> }
-- INSTR: { instrument, filters, eq, compression, effects, cat = <INSTRUMENTS category> }
-- Hungarian: quick_lib_hu.lua (same rows, same order). Model names are only well-known examples of a type.
local Q = {}

Q.MICS_HEAD = { "SOURCE", "MIC", "DISTANCE", "AIM", "EQ AFTERWARDS" }
Q.MICS = {
  { "Kick – inside", "dynamic / boundary (D112, Beta 91A)", "10–20 cm from the beater head", "at the beater", "cut 300–500 Hz · click +3–5 kHz", cat = "drums", fig = "drum_kit" },
  { "Kick – outside", "LDC / large dynamic (FET 47, RE20)", "20–50 cm from the front head", "centre, beside the port", "low end 50–80 Hz · cut 200–400 Hz", cat = "drums", fig = "drum_kit" },
  { "Snare – top", "dynamic (SM57)", "3–5 cm above the rim", "centre of the head, back to the hi-hat", "body 150–250 Hz · crack 2–5 kHz", cat = "drums", fig = "drum_kit" },
  { "Snare – bottom", "dynamic / SDC", "5–10 cm below", "at the wires · polarity flipped", "HPF 200–400 Hz · wires 5–8 kHz", cat = "drums" },
  { "Toms", "dynamic (MD 421) / clip-on", "3–5 cm above the rim", "middle of the head", "cut 300–600 Hz · attack 3–5 kHz", cat = "drums", fig = "drum_kit" },
  { "Hi-hat", "SDC (KM 184)", "10–15 cm above", "bell–edge, away from the snare", "HPF 300–500 Hz", cat = "drums", fig = "drum_kit" },
  { "Overheads", "SDC pair / ribbon pair", "1–1.5 m above the cymbals", "A/B same distance to the snare · X/Y · ORTF", "HPF 150–400 Hz · air 10–12 kHz", cat = "drums", fig = "ab" },
  { "Drums – 3–4 mics", "LDC / SDC pair (Glyn Johns, Recorderman)", "≈ 1 m", "both at the snare, same distance", "HPF 60 Hz", cat = "drums", fig = "glynjohns" },
  { "Drum room", "omni / cardioid pair · LDC", "2–5 m", "at the kit or at the walls", "HPF 100–200 Hz · compress hard", cat = "drums", fig = "room" },
  { "Guitar cabinet", "dynamic (SM57, e906) + ribbon", "0–5 cm", "cap edge (centre = bright, cone = dark)", "cut 200–400 Hz · LPF 6–8 kHz", cat = "amps", fig = "cab" },
  { "Bass cabinet", "large dynamic / LDC", "5–20 cm", "cap edge", "mids 0.7–1.5 kHz · LPF 5 kHz", cat = "amps", fig = "bass_di" },
  { "Bass DI", "DI box", "—", "record it always", "low end · cut 200–300 Hz", cat = "amps", fig = "bass_di" },
  { "Acoustic guitar", "SDC (KM 184, C451)", "15–30 cm", "12th–14th fret, not the sound hole", "cut 100–200 Hz · sparkle 10 kHz", cat = "amps", fig = "acoustic" },
  { "Grand piano", "SDC / LDC pair · omnis", "15–30 cm inside · 1–3 m outside", "over the bass + treble strings", "cut 300–600 Hz · tame 2–4 kHz", cat = "piano", fig = "grand" },
  { "Upright piano", "SDC / LDC pair", "20–30 cm above the open top", "down at the strings", "cut 300–500 Hz (box)", cat = "piano", fig = "upright" },
  { "Leslie", "2 × dynamic / SDC + 1 large dynamic", "10–20 cm", "top rotor L / R · bass vent", "pan the top wide", cat = "piano" },
  { "Congas, bongos", "dynamic / SDC", "5–10 cm", "each head, toward the player", "HPF · slap 3–5 kHz", cat = "perc" },
  { "Shaker, tambourine", "SDC / LDC", "30–60 cm", "slightly off-axis", "HPF 200–400 Hz · tame 5–8 kHz", cat = "perc" },
  { "Cajón", "dynamic + LDC", "15–30 cm front · back hole", "slap face + bass hole", "like kick in / out", cat = "perc" },
  { "Vibraphone, marimba", "SDC pair", "50–100 cm above", "X/Y or A/B over the bars", "HPF 100 Hz", cat = "perc" },
  { "Trumpet, trombone", "ribbon (R-121) / dynamic (MD 421)", "30–60 cm", "20–30° off the bell axis", "tame 2–4 kHz · HPF 100 Hz", cat = "winds", fig = "horn" },
  { "Saxophone", "LDC / ribbon", "20–40 cm", "between bell and lower keys", "cut 200–300 Hz · presence 3 kHz", cat = "winds", fig = "sax" },
  { "Clarinet, oboe", "SDC / LDC", "30–50 cm", "middle of the body (keys)", "HPF 100 Hz", cat = "winds" },
  { "Flute", "SDC / LDC", "20–40 cm", "from above, mouthpiece–keys", "tame breath 6–10 kHz", cat = "winds" },
  { "Violin, viola", "SDC / LDC / ribbon", "50–150 cm above", "down at the bridge", "cut scratch 2–5 kHz · HPF 150 Hz", cat = "strings", fig = "violin" },
  { "Cello", "LDC / SDC", "30–60 cm", "bridge / f-holes", "HPF 60 Hz · cut 200–300 Hz", cat = "strings", fig = "cello" },
  { "Double bass", "LDC / ribbon + pickup", "20–40 cm", "below the bridge, not into the f-hole", "HPF 40 Hz · cut 200 Hz", cat = "strings" },
  { "Choir", "A/B or ORTF pair", "1.5–3 m", "above the first row", "HPF 80 Hz", cat = "strings", fig = "ortf" },
  { "Orchestra", "Decca tree / A/B (omnis)", "3–4 m high", "above / behind the conductor", "—", cat = "strings", fig = "decca" },
  { "Lead vocal", "LDC + pop filter", "15–25 cm", "slightly above / below the mouth", "HPF 80–100 Hz · 3–5 kHz · de-ess 5–8 kHz", cat = "vocals", fig = "vocal" },
  { "Loud rock vocal", "dynamic (SM7B, SM58)", "5–15 cm", "straight at the mouth", "HPF 100 Hz · 2–4 kHz", cat = "vocals", fig = "vocal" },
  { "Room mics", "omni / figure-8 pair", "near 1–2 m · far 3–8 m", "at the source or the walls", "HPF 100–200 Hz · do not time-align", cat = "room", fig = "room" },
}

Q.INSTR_HEAD = { "INSTRUMENT", "FILTERS", "EQ", "COMPRESSION", "EFFECTS" }
Q.INSTR = {
  { "Kick", "HPF 30–40 Hz", "sub 50–60 · cut 300–500 · click 3–5 kHz", "4:1 · attack 10–30 ms · 3–6 dB", "short room / none", cat = "drums" },
  { "Snare", "HPF 80–100 Hz", "body 200 · crack 2–5 kHz · ring cut", "4:1 · attack 5–20 ms", "plate 1–1.5 s", cat = "drums" },
  { "Toms", "HPF 60–80 Hz", "low 80–200 · cut 300–600 · 3–5 kHz", "gate or edit · 3:1", "same plate as snare", cat = "drums" },
  { "Overheads", "HPF 150–400 Hz", "tame 2–4 kHz · air 10–12 kHz", "light bus 2:1", "none / room", cat = "drums" },
  { "Drum bus", "—", "low shelf + air shelf", "2:1–4:1 · 2–4 dB glue · parallel", "tape / saturation", cat = "drums" },
  { "Percussion", "HPF 150–300 Hz", "tame 5–8 kHz", "light / none", "room / hall send", cat = "drums" },
  { "Bass guitar", "HPF 30–40 Hz · LPF 5–8 kHz", "low 60–100 · cut 200–300 · 0.7–1.5 kHz", "4:1 · 3–6 dB · steady level", "saturation, no reverb", cat = "bass" },
  { "Synth bass", "HPF 25–30 Hz", "pick the sub or the mid", "sidechain to kick", "saturation", cat = "bass" },
  { "Electric guitar", "HPF 80–120 Hz · LPF 8–10 kHz", "cut 200–400 · presence 2–4 kHz", "light (distorted is compressed)", "short delay / room", cat = "guitars" },
  { "Acoustic guitar", "HPF 80–100 Hz", "cut 100–200 · sparkle 10 kHz", "3:1 · 2–4 dB", "plate / room", cat = "guitars" },
  { "Piano", "HPF 40–60 Hz", "cut 300–600 · presence 3 kHz", "light 2:1", "hall / plate", cat = "keys" },
  { "Organ, pads", "HPF 80–150 Hz", "cut 200–500 · make room for vocals", "none / light", "long reverb, chorus", cat = "keys" },
  { "Lead vocal", "HPF 80–100 Hz", "mud 200–400 · 3–5 kHz · air 10–14 kHz", "3:1–4:1 · 4–6 dB (+ 2nd stage) · de-ess", "plate + slap / 1/8 delay", cat = "vocals" },
  { "Backing vocals", "HPF 120–200 Hz", "less 3–5 kHz than the lead", "harder 4:1–6:1", "more reverb than the lead", cat = "vocals" },
  { "Brass", "HPF 100 Hz", "tame 2–4 kHz", "3:1 · 3 dB", "hall / room", cat = "winds" },
  { "Woodwinds", "HPF 80–120 Hz", "breath 6–10 kHz", "light", "hall", cat = "winds" },
  { "Strings", "HPF 60–150 Hz", "scratch 2–5 kHz cut · air 10 kHz", "none / very light", "hall", cat = "strings" },
  { "Mix bus", "—", "gentle tilt / air", "2:1 · slow attack · 1–2 dB", "tape", cat = "mixbus" },
}

return Q
