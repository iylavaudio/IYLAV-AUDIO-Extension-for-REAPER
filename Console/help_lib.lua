-- help_lib.lua  –  súgószövegek a Console minden szabályzójához + keverési Education adatai.
-- Kulcs: "SZEKCIÓ:FELIRAT" (pl. "COMP:RATIO"), EQ-sávoknál "EQ:HMF:FREQ"; tartalék: csak a felirat.
local H = {}

H.TIPS = {
  -- ---------------- Clean Strip
  ["TAPE:IN"]          = { "TAPE", "Tape saturation from your own tape / character plug-in (the first switch-on opens the plug-in menu).", "Rounds off peaks, adds warmth, glue and a little low-end bump.", "Great on drums, bass and the master; skip it on clean acoustic sources." },
  ["FILTERS:HPF"]      = { "HIGH-PASS FILTER", "Removes everything below the set frequency.", "Cleans rumble and mud, makes room for kick and bass.", "Typical: vocals 80–120 Hz, guitars 80–120 Hz, overheads 150–300 Hz. OFF = bypass." },
  ["FILTERS:LPF"]      = { "LOW-PASS FILTER", "Removes everything above the set frequency.", "Tames fizz and hiss, pushes a sound back in the mix, gives a darker, analog feel.", "Typical: distorted guitars 8–12 kHz, bass 5–8 kHz. OFF = bypass." },
  ["FILTERS:IN"]       = { "FILTERS IN", "Switches the high-pass / low-pass filters on or off." },
  ["COMP:RATIO"]       = { "RATIO", "How strongly the level is reduced above the threshold.", "2:1 gentle control, 4:1 clearly compressed, 8:1+ limiting / aggressive.", "Vocals 3–6:1, bass 4:1, drum bus 2–4:1." },
  ["COMP:THRESH"]      = { "THRESHOLD", "Level where compression starts. Lower = more compression.", "Aim for 3–6 dB gain reduction on peaks for natural control." },
  ["COMP:RELEASE"]     = { "RELEASE", "How fast the compressor lets go after the peak.", "Short (50–150 ms): punchy, aggressive, can pump. Long (300 ms+): smooth, even.", "Set it so the gain reduction recovers in time with the groove." },
  ["COMP:MAKE-UP"]     = { "MAKE-UP GAIN", "Adds the level back that compression removed.", "Match the bypassed loudness so you judge the sound, not the volume." },
  ["COMP:ATTACK"]      = { "ATTACK", "How fast the compressor reacts (0.05 – 200 ms).", "Fast (under 3 ms): tames spiky peaks, flattens / thickens (vocals, bass). Slow (10 – 30 ms): lets the attack through = more punch (drums).", "Typical: kick / snare 10–30 ms, bass 5–15 ms, vocals 3–10 ms, acoustic guitar 10–20 ms." },
  ["COMP:IN"]          = { "COMPRESSOR IN", "Switches the channel compressor on or off." },
  ["GATE:THRESH"]      = { "GATE THRESHOLD", "Below this level the gate closes.", "Set it just above the bleed / noise so the instrument opens it reliably." },
  ["GATE:RANGE"]       = { "RANGE", "How much the gate turns down when closed.", "10–15 dB keeps it natural (bleed only softer), FULL = complete silence (80s gated sound)." },
  ["GATE:HOLD"]        = { "HOLD", "How long the gate stays open after opening.", "Longer hold keeps decays / room; short hold = tight, choppy.", "Typical: toms 50–150 ms, snare 20–60 ms, kick 20–50 ms." },
  ["GATE:RELEASE"]     = { "GATE RELEASE", "How fast the gate closes.", "Fast = tight and dry; slow = natural decay.", "Typical: toms 150–400 ms, snare 80–150 ms, kick 50–120 ms, guitar amp noise 100–300 ms." },
  ["GATE:ATTACK"]      = { "GATE ATTACK", "How fast the gate opens (0.05 – 50 ms).", "Under 0.5 ms: opens at once, the transient stays whole (kick, snare, toms). 1 – 5 ms: softer, no clicks on bass or vocals. Longer: a swell, the attack is softened." },
  ["GATE:IN"]          = { "GATE IN", "Switches the expander / gate on or off." },
  ["EQ:HF"]            = { "HIGH SHELF GAIN", "Boosts / cuts everything above the frequency.", "+ adds air, brightness, sparkle. – darker, smoother, vintage.", "Where it lives: cymbals and 's' sounds 5–9 kHz, air of vocals and acoustics above 10 kHz. Boost = closer and brighter, cut = further back." },
  ["EQ:HF:FREQ"]       = { "HIGH SHELF FREQUENCY", "Corner of the high shelf.", "8–12 kHz = air; 4–6 kHz = presence and bite (careful: harshness)." },
  ["EQ:HMF"]           = { "HIGH-MID GAIN", "Bell boost / cut in the upper mids.", "+ presence, attack, intelligibility (2–5 kHz). – removes harshness and nasal bite.", "Where it lives: vocal presence 3–5 kHz, guitar bite 2–3 kHz, kick beater click 2–4 kHz, snare snap 4–5 kHz. Boost to bring forward, cut to soften." },
  ["EQ:HMF:FREQ"]      = { "HIGH-MID FREQUENCY", "Centre of the high-mid bell (600 Hz – 7 kHz).", "Vocal presence 3–5 kHz, guitar bite 2–3 kHz, snare crack 4–5 kHz." },
  ["EQ:HMF:Q"]         = { "HIGH-MID Q", "Bandwidth of the bell. Low Q = broad and musical, high Q = narrow and surgical.", "Cut narrow, boost wide." },
  ["EQ:LMF"]           = { "LOW-MID GAIN", "Bell boost / cut in the low mids.", "– clears mud and boxiness (250–500 Hz). + adds body and warmth (150–300 Hz).", "Where it lives: snare and guitar body 150–300 Hz, kick and tom box 300–600 Hz, vocal honk 800 Hz – 1 kHz. Usually a cut." },
  ["EQ:LMF:FREQ"]      = { "LOW-MID FREQUENCY", "Centre of the low-mid bell (200 Hz – 2.5 kHz).", "Mud 250–400 Hz, boxiness 400–800 Hz, honk 800 Hz–1.5 kHz." },
  ["EQ:LMF:Q"]         = { "LOW-MID Q", "Bandwidth of the low-mid bell. Wide cuts sound natural, narrow ones fix resonances." },
  ["EQ:LF"]            = { "LOW SHELF GAIN", "Boosts / cuts everything below the frequency.", "+ weight, thump, warmth. – thins out, clears space for kick and bass.", "Where it lives: kick and bass weight 50–100 Hz, guitar / piano / male vocal warmth 100–250 Hz. Cut it on everything that is not kick or bass." },
  ["EQ:LF:FREQ"]       = { "LOW SHELF FREQUENCY", "Corner of the low shelf.", "Kick / bass weight 50–80 Hz, warmth of guitars / vocals 100–200 Hz." },
  ["EQ:IN"]            = { "EQ IN", "Switches the 4-band EQ on or off – compare before / after." },
  ["DE-ESSER:FREQ"]    = { "DE-ESSER FREQUENCY", "Where the sibilance is detected.", "Male vocals 5–7 kHz, female vocals 6–9 kHz, cymbals / bright guitars 8–10 kHz." },
  ["DE-ESSER:THRESH"]  = { "DE-ESSER THRESHOLD", "Lower = more de-essing.", "Pull it down until the 's' and 't' sounds just stop poking out – too much makes a lisp." },
  ["DE-ESSER:IN"]      = { "DE-ESSER IN", "Switches the de-esser on (it is added on first use)." },
  ["AUX SENDS:"]       = { "AUX SEND", "Sends this channel to an AUX bus (groups, reverb, delay).", "Reverb / delay: start around -15 dB and raise until you just hear it.", "Click the label above to rename the bus. OFF = no send." },
  ["MIX:TRIM"]         = { "INPUT TRIM", "Level at the very start of the strip (gain staging).", "Aim for about -18 dBFS RMS so the comp, EQ and amp sims work as intended." },
  ["MIX:PAN"]          = { "PAN", "Position in the stereo field.", "Keep kick, bass, snare and lead vocal centred; spread guitars, keys, backing vocals." },
  ["MIX:AUTO"]         = { "AUTO GAIN", "Listens to 12 s of signal and sets TRIM to about -18 dBFS RMS (peaks at most -6 dBFS).", "Right-click = AUTO on every channel at once (folder buses follow when their channels are done)." },
  ["MIX:MUTE"]         = { "MUTE", "Silences the channel." },
  ["MIX:SOLO"]         = { "SOLO", "Listens to this channel only (AUX buses stay audible)." },
  ["MIX:REC"]          = { "RECORD ARM", "Arms the track for recording – synced with the REAPER track.", "The selected track is armed by itself (switch it off in the Console menu)." },
  -- ---------------- 1.101.408: controls that had no help
  ["PRESET:LIST"]      = { "PRESETS", "The settings of this whole channel by instrument and mix style; your own can be saved here too.", "* after the name = you have changed something since." },
  ["PRESET:PREV"]      = { "PREVIOUS PRESET", "Loads the preset before this one." },
  ["PRESET:NEXT"]      = { "NEXT PRESET", "Loads the preset after this one." },
  ["KEY:start"]        = { "TO THE START", "Jumps to the start of the project." },
  ["KEY:rew"]          = { "REWIND", "Moves back while you hold it." },
  ["KEY:ff"]           = { "FORWARD", "Moves forward while you hold it." },
  ["KEY:end"]          = { "TO THE END", "Jumps to the end of the project." },
  ["KEY:stop"]         = { "STOP", "Stops playing or recording. Space = play / stop." },
  ["KEY:play"]         = { "PLAY", "Plays from the cursor. Space = play / stop." },
  ["KEY:pause"]        = { "PAUSE", "Stops where it is; PLAY goes on from there." },
  ["KEY:rec"]          = { "RECORD", "Records on every channel whose REC key is lit." },
  ["KEY:loop"]         = { "LOOP", "Repeats the selected time range." },
  ["KEY:◂ MRK"]        = { "PREVIOUS MARKER", "Jumps to the marker before the cursor." },
  ["KEY:+ MRK"]        = { "ADD MARKER", "Puts a marker at the cursor – verse, chorus, a mistake to fix." },
  ["KEY:▸ MRK"]        = { "NEXT MARKER", "Jumps to the marker after the cursor." },
  ["HEAD:"]            = { "", "Click = opens its window." },
  ["HEAD:AUX SENDS"]   = { "AUX SENDS", "Click = the track's routing: sends, receives, outputs, channels.", "Click again = closes it." },
  ["SEND:NAME"]        = { "", "Click = rename this bus." },
  ["SEND"]             = { "AUX SEND", "Sends this channel to an AUX bus (groups, reverb, delay).", "Reverb / delay: start around -15 dB and raise until you just hear it.", "Double-click = -10 dB / OFF. Click the name = rename the bus." },
  ["⋯"]                = { "ALL CONTROLS", "Opens the card with every control; click again for the compact view." },
  ["▾"]                = { "MENU", "Opens this module's menu: another plug-in in this place, its window, reset." },
  ["+ PLUGIN"]         = { "ADD PLUGIN", "Adds a plug-in here.", "Click a plug-in in the list = its window, right-click = more." },
  ["MIX:MON"]          = { "INPUT MONITORING", "Hear the input through the channel: OFF, ON, or AUTO (only while stopped or recording – like a tape machine).", "Playing an instrument through a plug-in: ON. Mind the latency of the plug-ins on the channel." },
  ["MIX:DIM"]          = { "DIM", "Turns the monitors down by the DIM amount – to talk, or to check the balance quietly. The render is not affected." },
  ["MIX:OUTPUT"]       = { "MONITOR LEVEL", "Listening level only – it changes nothing in the mix or the render." },
  ["MASTER:CLEAR"]     = { "CLEAR", "All band solos and mutes off." },
  ["MASTER:S"]         = { "BAND SOLO", "Hear only this frequency band – to find what fills it.", "Listening only: the mix and the render do not change." },
  ["MASTER:M"]         = { "BAND MUTE", "Take this frequency band out of what you hear.", "Listening only: the mix and the render do not change." },
  ["MASTER:ON"]        = { "MONITOR ON", "Switches the whole monitor section on or off (listening only)." },
  ["MASTER:STEREO"]    = { "STEREO", "Normal listening." },
  ["MASTER:MONO"]      = { "MONO", "Left and right added together. What gets quiet or thin here has a phase problem – phones and club systems play mono." },
  ["MASTER:SIDE"]      = { "SIDE", "Only the difference of left and right: reverbs, wide guitars, doubles. Bass and lead vocal should be almost silent here." },
  ["MASTER:LEFT"]      = { "LEFT", "Only the left channel, on both speakers." },
  ["MASTER:RIGHT"]     = { "RIGHT", "Only the right channel, on both speakers." },
  ["MASTER:SWAP"]      = { "SWAP", "Left and right exchanged. If the mix still leans to the same side, it is your room or your ears, not the mix." },
  ["MASTER:Ø L"]       = { "POLARITY LEFT", "Turns the left channel's polarity over – to check the wiring of the speakers." },
  ["MASTER:Ø R"]       = { "POLARITY RIGHT", "Turns the right channel's polarity over – to check the wiring of the speakers." },
  ["MASTER:X1"]        = { "CROSSOVER SUB / LOW", "Where the SUB band ends and the LOW band begins (listening bands only)." },
  ["MASTER:X2"]        = { "CROSSOVER LOW / MID", "Where the LOW band ends and the MID band begins (listening bands only)." },
  ["MASTER:X3"]        = { "CROSSOVER MID / HI-MID", "Where the MID band ends and the HI-MID band begins (listening bands only)." },
  ["MASTER:X4"]        = { "CROSSOVER HI-MID / HIGH", "Where the HI-MID band ends and the HIGH band begins (listening bands only)." },
  ["AUX RETURN:MUTE"]  = { "MUTE", "Silences this AUX bus." },
  ["AUX RETURN:FX"]    = { "FX", "Opens the bus's effect chain." },
  ["AUX RETURN:"]      = { "RETURN LEVEL", "How loud the whole bus comes back into the mix." },
  ["AUX RETURN:+ ADD"] = { "ADD BUS", "Creates this AUX bus. It is also made by itself when you turn up a send to it." },
  ["TAPE:DRIVE"]       = { "DRIVE", "How hard the tape is hit: more = rounder peaks, more harmonics. The level stays the same (auto gain)." },
  ["TAPE:BIAS"]        = { "BIAS", "Under-biased (−) = brighter and grittier, over-biased (+) = darker and cleaner. 0 = as the tape should be set." },
  ["TAPE:TONE"]        = { "TONE", "Darker or brighter." },
  ["TAPE:BUMP"]        = { "HEAD BUMP", "The small lift in the lows that a tape head makes." },
  ["TAPE:SPEED"]       = { "SPEED", "Tape speed: 7.5 ips = dark and fat, 15 ips = warm, 30 ips = clean and open." },
  ["TAPE:FLUTTER"]     = { "WOW & FLUTTER", "The tape's small speed changes: a little = life, a lot = a worn cassette. On a master keep it near 0." },
  ["LOUDNESS TARGET:HI-RES"]  = { "HI-RES TARGET", "-16 LUFS, true peak at most -1 dBTP: quieter than for streaming, with more dynamics." },
  ["LOUDNESS TARGET:SPOTIFY"] = { "SPOTIFY TARGET", "-14 LUFS, true peak at most -1 dBTP." },
  ["LOUDNESS TARGET:APPLE"]   = { "APPLE MUSIC TARGET", "-16 LUFS, true peak at most -1 dBTP." },
  ["LOUDNESS TARGET:YOUTUBE"] = { "YOUTUBE TARGET", "-14 LUFS, true peak at most -1 dBTP." },
  ["LOUDNESS TARGET:CALIBRATE"] = { "CALIBRATE", "Measures the song faster than it plays, then sets the limiter so the master meets the chosen target." },
  ["LOUDNESS TARGET:REAL TIME"] = { "REAL TIME", "The same calibration while the song plays and you listen – for hardware or plug-ins that only work in real time." },
  ["INSERTS:+  PLUGIN"] = { "ADD PLUGIN", "Adds a plugin to the end of the chain (after the strip = POST).", "Use ▲ to move it before the strip (PRE), e.g. amp sims." },

  -- ---------------- busz / folder
  ["COMP:MAKEUP"]      = { "BUS MAKE-UP", "Adds back the level lost to compression." },
  ["COMP:SC HPF"]      = { "SIDECHAIN HIGH-PASS", "Keeps the low end from triggering the compressor.", "80–150 Hz stops the kick / bass from pumping the whole bus." },
  ["COMP:MIX"]         = { "MIX (PARALLEL)", "Blend of compressed and dry signal.", "50–70 % = parallel ('New York') compression: thick but keeps the transients." },
  ["COMP:SC"]          = { "SIDECHAIN", "Lets another track control this compressor (ducking)." },
  ["BUS COMP:THRESH"]  = { "BUS THRESHOLD", "Lower = more glue. On a group, 2–4 dB of gain reduction is usually enough." },
  ["BUS COMP:RATIO"]   = { "BUS RATIO", "2:1 gentle glue, 4:1 classic console bus glue, 10:1 smash (parallel)." },
  ["BUS COMP:ATK"]     = { "BUS ATTACK", "Slow (10–30 ms) = punchy drums; fast = controlled, flatter." },
  ["BUS COMP:ATTACK"]  = { "BUS ATTACK", "Slow (10–30 ms) = punchy; fast = controlled, flatter." },
  ["BUS COMP:REL"]     = { "BUS RELEASE", "AUTO follows the music. Fast release breathes with the groove, slow is smoother." },
  ["BUS COMP:RELEASE"] = { "BUS RELEASE", "AUTO follows the music. Fast release breathes with the groove, slow is smoother." },
  ["BUS COMP:GAIN"]    = { "BUS MAKE-UP", "Adds back the level lost to compression." },
  ["BUS COMP:MAKE-UP"] = { "BUS MAKE-UP", "Adds back the level lost to compression." },
  ["BUS COMP:SC HPF"]  = { "SIDECHAIN HIGH-PASS", "80–150 Hz stops the kick from pumping the bus." },
  ["BUS COMP:MIX"]     = { "MIX (PARALLEL)", "100 % = normal; 40–70 % = parallel compression (thick, keeps transients)." },
  ["BUS COMP:IN"]      = { "BUS COMP IN", "Switches the bus compressor on or off." },
  ["EQ:MID"]           = { "MID GAIN", "Broad bell in the middle. Small moves (±1–2 dB) on a bus go a long way." },
  ["EQ:MID:FREQ"]      = { "MID FREQUENCY", "Mud 250–400 Hz, boxiness 500–800 Hz, presence 2–4 kHz." },
  ["EQ:MID:Q"]         = { "MID Q", "Keep it wide (0.5–1) on buses and the master." },
  ["EQ:HPF"]           = { "HIGH-PASS", "Removes sub rumble from the bus / master: 12 dB/oct, no bump at the corner. 20–30 Hz on the master is safe. Another slope: in the EQ's window." },
  ["DE-ESS:FREQ"]      = { "DE-ESSER FREQUENCY", "On reverb / delay returns 6–8 kHz keeps the 's' sounds from splashing." },
  ["DE-ESS:THRESH"]    = { "DE-ESSER THRESHOLD", "Lower = more de-essing." },
  ["REAVERBATE:WET"]   = { "REVERB WET", "Output level of the reverb (keep 0 dB on an AUX bus; use the sends)." },
  ["REAVERBATE:ROOM"]  = { "ROOM SIZE", "Bigger = longer decay. Plates 45–65, halls 80–95, rooms 20–40." },
  ["REAVERBATE:DAMP"]  = { "DAMPING", "How fast the highs die away. Higher = darker, more natural, sits further back." },
  ["REAVERBATE:WIDTH"] = { "STEREO WIDTH", "100 = full stereo; lower keeps the reverb more centred." },
  ["REAVERBATE:PRE-DLY"] = { "PRE-DELAY", "Gap before the reverb starts. 40–80 ms keeps vocals upfront and clear." },
  ["REAVERBATE:LPF"]   = { "REVERB LOW-PASS", "Darker reverb tails sit behind the mix (6–9 kHz)." },
  ["REAVERBATE:HPF"]   = { "REVERB HIGH-PASS", "Keeps the reverb from muddying the low end (200–400 Hz)." },
  ["READELAY:WET"]     = { "DELAY WET", "Output level of the delay (keep 0 dB on an AUX bus; use the sends)." },
  ["READELAY:TIME"]    = { "DELAY TIME", "Repeat time. Musical values (1/4, 1/8 dotted) lock to the groove." },
  ["READELAY:MUSICAL"] = { "MUSICAL LENGTH", "Delay length in note values (follows the tempo)." },
  ["READELAY:FEEDBK"]  = { "FEEDBACK", "Number of repeats. -inf = single slap, -6 dB = long trail." },
  ["READELAY:LPF"]     = { "DELAY LOW-PASS", "Darker repeats (2.5–5 kHz) sound like tape and stay out of the way." },
  ["READELAY:HPF"]     = { "DELAY HIGH-PASS", "Thin repeats (300–500 Hz) keep the low end clean." },
  ["READELAY:WIDTH"]   = { "DELAY WIDTH", "Stereo width of the repeats." },
  ["READELAY:LEVEL"]   = { "DELAY LEVEL", "Level of the delay tap." },

  -- ---------------- master
  ["LIMITER:THRESH"]   = { "LIMITER THRESHOLD", "Lower = louder master (more gain into the limiter).", "Watch METERING at the top of the master: about -14 LUFS for streaming, limiter GR under 3 dB." },
  ["LIMITER:CEILING"]  = { "CEILING", "Maximum output level. -1.0 dB keeps true peaks safe for streaming." },
  ["LIMITER:RELEASE"]  = { "LIMITER RELEASE", "Fast = louder but can distort; slow = cleaner, can pump." },
  ["LIMITER:IN"]       = { "LIMITER IN", "Switches the brickwall limiter on or off." },
  ["MULTIBAND:IN"]     = { "MULTIBAND", "Band-split compression (ReaXcomp, 4 bands) – controls problem bands without touching the rest." },
  ["METERING:ANALYZER"] = { "ANALYZER", "Every meter in one window: loudness (LUFS, true peak, LRA), spectrum, stereo, distortion, dynamics." },
  ["METERING:ALL"]     = { "ALL METERS", "Opens LUFS, goniometer and spectrum side by side." },
  ["METERING:LUFS"]    = { "LOUDNESS METER", "Cockos loudness meter window." },
  ["STREAMING METER:RESET"] = { "RESET", "Restarts the loudness / true-peak measurement." },
  ["MASTER:PAN"]       = { "MASTER BALANCE", "Left / right balance of the whole mix – normally centre." },
  ["MASTER:MUTE"]      = { "MASTER MUTE", "Silences the master output." },
}

-- ---------------------------------------------------------------- keverési Education
-- frekvencia-tartományok (Hz): alaphang (fund) és felharmonikusok (harm)
H.RANGES = {
  { "Kick",            { 40, 120 },   { 120, 5000 },  { 0.85, 0.25, 0.20 } },
  { "Snare",           { 120, 250 },  { 250, 10000 }, { 0.90, 0.45, 0.25 } },
  { "Toms",            { 70, 300 },   { 300, 6000 },  { 0.85, 0.55, 0.30 } },
  { "Hi-hat / Cymbals",{ 300, 600 },  { 600, 18000 }, { 0.95, 0.80, 0.35 } },
  { "Bass",            { 40, 250 },   { 250, 5000 },  { 0.95, 0.55, 0.15 } },
  { "Electric guitar", { 80, 1200 },  { 1200, 8000 }, { 0.35, 0.75, 0.35 } },
  { "Acoustic guitar", { 80, 1200 },  { 1200, 12000 },{ 0.55, 0.80, 0.45 } },
  { "Piano / Keys",    { 27, 4200 },  { 4200, 12000 },{ 0.561, 0.690, 0.800 } },
  { "Synth pad",       { 60, 2000 },  { 2000, 12000 },{ 0.561, 0.690, 0.800 } },
  { "Lead vocal (male)",   { 90, 500 },  { 500, 12000 }, { 0.95, 0.80, 0.25 } },
  { "Lead vocal (female)", { 180, 1100 },{ 1100, 14000 },{ 0.98, 0.70, 0.45 } },
  { "Sax / Brass",     { 100, 1000 }, { 1000, 10000 },{ 0.75, 0.45, 0.85 } },
}

-- sávok (a Education fejléce)
H.BANDS = {
  { 20, 60, "SUB", "felt, not heard" },
  { 60, 250, "BASS", "weight, warmth, thump" },
  { 250, 500, "LOW-MIDS", "body / mud" },
  { 500, 2000, "MIDS", "tone, honk, nasal" },
  { 2000, 5000, "UPPER MIDS", "presence, attack, harshness" },
  { 5000, 10000, "HIGHS", "sibilance, cymbals" },
  { 10000, 20000, "AIR", "sparkle, openness" },
}

-- hangszerenként: kulcs-frekvenciák és "ha ilyen irányba vinnéd" mozdulatok a Console moduljaival
H.MOVES = {
  { "KICK", {
    "Thump / weight: +2–4 dB LF @ 50–70 Hz",
    "Less boxy: -3–5 dB LMF @ 300–500 Hz (Q 1.5)",
    "More click / beater: +2–4 dB HMF @ 3–5 kHz",
    "Punch: COMP 4:1, ATTACK 20–30 ms, RELEASE 80–120 ms" } },
  { "SNARE", {
    "Body / fatness: +2–3 dB LMF @ 180–250 Hz",
    "Less ring: narrow cut @ 600 Hz – 1 kHz (find the ring)",
    "Crack: +2–4 dB HMF @ 4–5 kHz;  sizzle / wires: HF +2 dB @ 8–10 kHz",
    "80s: GATE RANGE FULL + big plate on the REVERB bus" } },
  { "DRUM FOLDER / BUS", {
    "Glue: BUS COMP 4:1, ATK 30 ms, REL AUTO, 2–4 dB GR, SC HPF 100 Hz",
    "Smash: 10:1, ATK 1 ms, MIX 40–50 % (parallel)",
    "Air on cymbals: HF +1.5 dB @ 10–12 kHz;  less mud: MID -1.5 dB @ 400 Hz" } },
  { "BASS", {
    "Weight: +2–3 dB LF @ 60–80 Hz",
    "Clear the mud: -2–4 dB LMF @ 200–300 Hz",
    "Growl / definition: +2–3 dB HMF @ 700 Hz – 1 kHz (Q 1.5)",
    "Steady level: COMP 4:1, ATTACK 1–3 ms, RELEASE 200–300 ms;  LPF 5–8 kHz",
    "Pitched-down guitar as bass: TAPE on for roundness, LPF 6 kHz" } },
  { "ELECTRIC GUITAR", {
    "Less mud: HPF 80–120 Hz, -2–3 dB LMF @ 300 Hz",
    "Bite / cut: +2–3 dB HMF @ 2–3 kHz;  less fizz: LPF 8–11 kHz",
    "Warmer: +1–2 dB LMF @ 150–200 Hz;  less harsh: -2 dB @ 3–4 kHz",
    "Wall of guitars: double-track, pan hard L/R, Guitar Folder bus glue" } },
  { "ACOUSTIC GUITAR", {
    "Less boom: HPF 80–100 Hz, -3 dB @ 150–250 Hz",
    "Sparkle: HF +2–3 dB @ 10–12 kHz;  string detail: +2 dB @ 5 kHz",
    "Less boxy: -2–3 dB @ 400–600 Hz" } },
  { "LEAD VOCAL", {
    "Clean: HPF 80–120 Hz;  less mud: -2 dB LMF @ 250–350 Hz",
    "Presence / upfront: +2–3 dB HMF @ 3–5 kHz",
    "Air: HF +2–4 dB @ 10–12 kHz, then DE-ESSER 6–8 kHz",
    "Less nasal: -2 dB @ 800 Hz – 1.2 kHz",
    "Even level: COMP 4:1, ATTACK 1–3 ms, RELEASE 100–150 ms, 4–6 dB GR",
    "Space: send to a plate (pre-delay 60 ms) + 1/4 delay throws" } },
  { "BACKING VOCALS", {
    "Thinner than the lead: HPF 150–200 Hz, -3 dB @ 300–400 Hz",
    "Sit behind: LPF or less 3–5 kHz;  more de-essing than the lead",
    "Glue the stack: Vocal Stack folder, 2–3 dB GR" } },
  { "SYNTH / PAD", {
    "Make room: HPF 80–200 Hz (below the bass)",
    "Less mud: -2 dB @ 300–400 Hz;  shine: HF +1.5 dB @ 10 kHz",
    "Pumping with the kick: SC from the Drums track, fast RELEASE" } },
  { "PIANO / KEYS", {
    "Less boom: -2 dB @ 150–250 Hz;  clarity: +2 dB @ 2–4 kHz",
    "Brighter, more 80s: HF +2 dB @ 8–10 kHz" } },
  { "SAX / BRASS", {
    "Body: +1–2 dB @ 200–300 Hz;  less honk: -2–3 dB @ 800 Hz – 1.5 kHz",
    "Bite: +2 dB @ 2–3 kHz;  tame squeal: DE-ESSER @ 5–6 kHz" } },
  { "MASTER (STREAMING)", {
    "Target about -14 LUFS integrated, true peak ≤ -1 dBTP",
    "BUS COMP 2:1, ATK 30 ms, REL AUTO, 1–2 dB GR;  limiter GR ≤ 3 dB",
    "Keep PLR ≥ 8 dB and correlation above +0.3" } },
}

-- language: Hungarian texts (help_lib_hu.lua) replace the English ones when the Console language is HU
H.LANG = "en"
if reaper then
  local d0 = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local okl, LG = pcall(dofile, d0 .. "lang_lib.lua")
  if okl and LG then H.LANG = LG.lang() end
end
if H.LANG == "hu" then
  local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local ok, hu = pcall(dofile, d .. "help_lib_hu.lua")
  if ok and type(hu) == "table" then
    for k, v in pairs(hu.TIPS or {}) do H.TIPS[k] = v end
    for i, nm in ipairs(hu.RANGE_NAMES or {}) do if H.RANGES[i] then H.RANGES[i][1] = nm end end
    if hu.BANDS then H.BANDS = hu.BANDS end
    if hu.MOVES then H.MOVES = hu.MOVES end
  end
end

return H
