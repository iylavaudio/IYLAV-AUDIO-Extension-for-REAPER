-- glossary_lib.lua  –  IYLAV Glossary: audio-production terms by category, and an instrument guide
-- Shown in the Education (GLOSSARY and INSTRUMENTS pages). Written for students: short, practical, with the
-- place in IYLAV where it applies ("In IYLAV: …").
-- Your own additions: ~/Reaper/Console/my_glossary.lua, e.g.
--   return { terms = { { "dynamics", "Upward compression", "Raises quiet parts instead of lowering loud ones." } },
--            instruments = { { "UKULELE", { "HPF around 120 Hz.", "Light compression, 2:1." } } } }
-- Part of IYLAV AUDIO – Extension for REAPER (licence: LICENSE.txt). The texts are original.
local G = {}

G.CATS = {
  { "basics",     "BASICS" },
  { "dynamics",   "DYNAMICS" },
  { "eq",         "EQ" },
  { "space",      "REVERB & DELAY" },
  { "colour",     "SATURATION & TAPE" },
  { "modulation", "MODULATION & PITCH" },
  { "mixing",     "MIXING" },
  { "mastering",  "MASTERING & LOUDNESS" },
  { "recording",  "RECORDING" },
  { "midi",       "MIDI" },
}

-- { category, term, explanation }
G.TERMS = {
  -- BASICS
  { "basics", "Decibel (dB)", "A ratio on a logarithmic scale. +6 dB is about double the amplitude, +10 dB sounds roughly twice as loud. dBFS = relative to digital full scale (0 dBFS is the maximum)." },
  { "basics", "dBFS / dBu / dBV", "dBFS: digital level, 0 = the top. dBu: analog voltage (0 dBu = 0.775 V), used for studio gear and interfaces. dBV: 0 dBV = 1 V, consumer gear. Interfaces state their maximum input in dBu." },
  { "basics", "Frequency (Hz)", "How many times per second a sound wave repeats. Human hearing: about 20 Hz – 20 kHz. Low notes = low frequencies, cymbals and air = high frequencies." },
  { "basics", "Fundamental and harmonics", "A pitched note has a fundamental (the note itself) and harmonics at whole-number multiples above it. The harmonics give an instrument its timbre." },
  { "basics", "Octave", "Double (or half) the frequency. A2 = 110 Hz, A3 = 220 Hz. Twelve semitones." },
  { "basics", "Phase", "Where in its cycle a wave is at a given moment. Two similar signals out of phase cancel each other (thin, hollow sound); in phase they add up." },
  { "basics", "Polarity", "Flipping a signal upside down (Ø button). Not the same as a time delay, but fixes e.g. a snare top and bottom mic that work against each other." },
  { "basics", "Headroom", "The space between the loudest peaks and the clipping point. Leave headroom on every stage so nothing distorts by accident." },
  { "basics", "Clipping", "The signal tries to go above the maximum and is cut flat. In digital it is harsh distortion; avoid it except as a deliberate effect." },
  { "basics", "Sample rate / bit depth", "Sample rate (44.1 / 48 / 96 kHz): how many samples per second – sets the highest frequency that can be stored. Bit depth (24 / 32-bit float): the resolution of each sample – sets the noise floor and headroom." },
  { "basics", "Signal flow", "The path the sound takes: source → input → track (insert effects) → sends → buses → master → output. Knowing it is half of mixing." },
  { "basics", "Mono / stereo", "Mono: one channel, sits in the centre. Stereo: left and right channels, creates width. Kick, bass, lead vocal are usually mono and centred." },

  -- DYNAMICS
  { "dynamics", "Dynamic range", "The difference between the quietest and loudest parts. Dynamics processors make it smaller (compressor, limiter) or larger (expander, gate, transient boost)." },
  { "dynamics", "Compressor", "Turns the signal down when it goes above the threshold, by the ratio. Evens out the level, adds punch or density. In IYLAV: COMP on every channel strip, BUS COMP on groups and the master." },
  { "dynamics", "Threshold", "The level above which the compressor starts to work. Lower threshold = more of the signal is compressed." },
  { "dynamics", "Ratio", "How strongly it compresses above the threshold. 2:1 = 2 dB over the threshold comes out as 1 dB. 2:1–3:1 gentle, 4:1–8:1 firm, 10:1 and up = limiting." },
  { "dynamics", "Attack", "How fast the compressor reacts. Slow attack (10–30 ms) lets the transient through = punch. Fast attack (under 1 ms) catches peaks but can dull the sound." },
  { "dynamics", "Release", "How fast the compressor lets go. Too fast = distortion and pumping, too slow = the compressor never recovers. Auto release follows the music." },
  { "dynamics", "Knee", "How the compressor eases in around the threshold. Soft knee = gradual, transparent. Hard knee = sudden, more obvious." },
  { "dynamics", "Make-up gain", "Gain after the compressor to bring back the level it took away – so you compare the sound, not just a louder / quieter version." },
  { "dynamics", "Gain reduction (GR)", "How many dB the compressor is turning down right now. 2–4 dB is gentle, 6–10 dB is heavy." },
  { "dynamics", "VCA compressor", "Voltage-controlled amplifier – fast, precise, clean, can punch hard. Classic on drums and the mix bus (SSL bus compressor, dbx 160 style)." },
  { "dynamics", "FET compressor", "Field-effect transistor – very fast, aggressive, adds colour and excitement. Classic on vocals, drums, bass (1176 style)." },
  { "dynamics", "Optical compressor", "A light and a light-sensitive cell control the gain – slow, smooth, program-dependent, very musical. Classic on vocals and bass (LA-2A style)." },
  { "dynamics", "Vari-mu (tube) compressor", "The tube's own gain changes with level – gentle, thick, glues. Classic on the mix bus and mastering (Fairchild style)." },
  { "dynamics", "Digital / look-ahead compressor", "Can see the signal a moment early, so it catches every peak without distortion. Transparent, no colour of its own (ReaComp)." },
  { "dynamics", "Bus compression / glue", "Light compression (1–3 dB) on a group or the whole mix so the parts move together as one. In IYLAV: GROUP bus and master BUS COMP." },
  { "dynamics", "Parallel (New York) compression", "A heavily compressed copy mixed under the original: keeps the transients and adds weight. In IYLAV: the MIX knob on the compressors." },
  { "dynamics", "Sidechain", "The compressor listens to another signal than the one it processes – e.g. the bass ducks under the kick, or the music ducks under the voice. In IYLAV: SC on the compressor." },
  { "dynamics", "Limiter", "A compressor with a very high ratio and fast attack: nothing goes above the ceiling. Used last on the master. In IYLAV: master LIMITER with CALIBRATE." },
  { "dynamics", "Gate / expander", "Turns the signal down below the threshold – removes noise or spill between hits (drums), or makes a sound tighter. Range sets how far down." },
  { "dynamics", "De-esser", "A compressor that reacts only to the harsh 's', 'sh', 't' sounds (about 5–9 kHz). In IYLAV: DE-ESS on channels and buses." },
  { "dynamics", "Transient", "The very start of a sound (pick, stick hit, consonant) – short and loud. A transient shaper makes it stronger or softer." },
  { "dynamics", "Multiband compressor", "Splits the sound into frequency bands and compresses each on its own – e.g. only the boomy lows. In IYLAV: master MULTIBAND." },
  { "dynamics", "Dynamic EQ", "An EQ band that moves only when its frequency range gets loud – fixes a problem only when it happens." },
  { "dynamics", "Resonance suppressor", "Finds frequencies that stick out of their surroundings (harsh, ringing) and turns them down only while they stick out." },

  -- EQ
  { "eq", "Equaliser (EQ)", "Turns frequency ranges up or down. Cut what you don't need before you boost what you want." },
  { "eq", "Bell (peak) band", "Boosts or cuts around one frequency, shaped like a bell. Q sets how wide." },
  { "eq", "Q / bandwidth", "How wide an EQ band is. High Q (5–10) = narrow, for surgical cuts. Low Q (0.5–1) = wide, musical tone shaping." },
  { "eq", "Shelf", "Lifts or lowers everything above (high shelf) or below (low shelf) a frequency – 'more air', 'less bottom'." },
  { "eq", "High-pass / low-cut filter (HPF)", "Removes everything below a frequency. The most useful EQ move: clears rumble and mud from everything that has no real low end (vocals, guitars, overheads)." },
  { "eq", "Low-pass / high-cut filter (LPF)", "Removes everything above a frequency – softens, darkens, pushes a sound back in the mix." },
  { "eq", "Slope (dB/octave)", "How steep a filter is: 6, 12, 18, 24 dB per octave. Steeper = sharper cut." },
  { "eq", "Parametric EQ", "Every band has adjustable frequency, gain and Q. The Console EQ is a 4-band parametric EQ with HPF / LPF." },
  { "eq", "Graphic EQ", "Many fixed bands with sliders (e.g. 10 or 31 bands). Quick, visual." },
  { "eq", "Passive / program EQ", "Classic tube-era design (Pultec style): broad, musical curves; boosting and cutting the same low frequency gives a famous tight low end." },
  { "eq", "Linear-phase EQ", "Changes no phase – useful in mastering and on parallel signals, but adds latency and can smear transients (pre-ringing)." },
  { "eq", "Masking", "Two sounds in the same frequency range hide each other (e.g. kick and bass around 60–100 Hz). Fix with EQ (make room), panning or sidechain." },
  { "eq", "Mud / boxiness / harshness", "Typical problem areas: mud 200–400 Hz, boxiness 400–800 Hz, honk around 1 kHz, harshness 2–5 kHz, sibilance 5–9 kHz. Sweep to find them, then cut gently." },
  { "eq", "Air / presence", "Presence 2–5 kHz brings a sound forward; air 10–16 kHz makes it open and expensive. Boost gently." },
  { "eq", "Match EQ", "Measures the tone of a reference and shapes your mix toward it. Useful as a guide, not as an autopilot. In IYLAV: reference studio > MATCH ▾ > Tone Match." },

  -- REVERB & DELAY
  { "space", "Reverb", "The reflections of a room: puts a sound in a space, gives depth. Usually on a bus (aux) that several tracks send to. In IYLAV: the REVERB bus." },
  { "space", "Plate", "A vibrating steel plate (or its model): bright, dense, smooth, no real 'room'. Classic on vocals and snares." },
  { "space", "Hall", "A large concert hall: long, lush, wide. Ballads, pads, strings." },
  { "space", "Room / chamber", "Small to medium spaces: short, natural, they glue and thicken (drums, guitars). Chamber = a dedicated echo room, warm and dense." },
  { "space", "Spring reverb", "Springs inside guitar amps and tape echoes: boingy, vintage, surf and dub." },
  { "space", "Pre-delay", "The time before the reverb starts. 20–60 ms keeps the dry sound clear in front and the reverb behind it." },
  { "space", "Decay (RT60)", "How long the reverb takes to fade by 60 dB. Short decay for fast songs, long for slow and spacious ones." },
  { "space", "Gated reverb", "A big reverb cut off by a gate – the 80s snare sound (Phil Collins). In IYLAV: 'Gated Snare' reverb preset." },
  { "space", "Delay / echo", "A repeat of the sound after a time. Tempo-synced delays (1/4, 1/8, dotted 1/8) sit in the groove." },
  { "space", "Slapback", "One short repeat (80–140 ms): 50s rock'n'roll vocals and guitars, thickens without a tail." },
  { "space", "Feedback (delay)", "How much of the repeat is fed back for more repeats. Higher = longer echo tail." },
  { "space", "Tape echo", "Echo from a tape loop with several heads: each repeat gets darker and wobblier. In IYLAV: your own tape-echo plug-in (the DELAY bus is a digital delay)." },
  { "space", "Ping-pong delay", "Repeats bounce between left and right." },
  { "space", "Send / return (aux)", "A send copies part of a track's signal to an effect bus; the return brings the effect back into the mix. One reverb for many tracks = cohesion and less CPU. In IYLAV: AUX SENDS and the AUX buses." },

  -- SATURATION & TAPE
  { "colour", "Saturation", "Gentle distortion that adds harmonics: warmth, density, presence – the 'analog' sound in small doses." },
  { "colour", "Tape saturation", "Recording to tape softly rounds peaks, adds low-end bump and gentle high-end loss, plus wow and flutter. In IYLAV: the TAPE slot of the strip and master takes your own tape plug-in." },
  { "colour", "Tube (valve) colour", "Tubes add mostly even harmonics: warm, round, pleasant." },
  { "colour", "Wow and flutter", "Slow (wow) and fast (flutter) speed variation of tape machines – a subtle pitch wobble that sounds 'alive'." },
  { "colour", "Bias", "A tape setting that trades clean highs against more saturation and noise. Over-bias = darker and cleaner, under-bias = brighter and grittier." },
  { "colour", "Harmonic distortion (even / odd)", "Even harmonics sound warm and musical (tubes, tape); odd harmonics sound edgier and more aggressive (transistors, hard clipping)." },
  { "colour", "Bitcrusher", "Lowers bit depth and sample rate on purpose: lo-fi, gritty, digital." },

  -- MODULATION & PITCH
  { "modulation", "Chorus", "Detuned, slightly delayed copies: wider and thicker. Guitars, synths, backing vocals." },
  { "modulation", "Flanger / phaser", "Moving comb filters / phase notches: the swooshing, jet-like sound." },
  { "modulation", "Tremolo / vibrato", "Tremolo: the volume wobbles. Vibrato: the pitch wobbles." },
  { "modulation", "Pitch shifter / octaver", "Moves the pitch up or down. An octaver adds an octave below or above – e.g. a bass line from a guitar. In IYLAV: the OCT key on audio tracks with \"Bass\" in the name – the recording sounds one octave lower (REAPER's item pitch)." },
  { "modulation", "Pitch correction", "Pulls sung notes to the nearest correct pitch – gently (natural) or hard (the robotic effect). REAPER: ReaTune." },
  { "modulation", "Granular", "Cuts the sound into tiny grains and rearranges them: textures, clouds, glitches." },

  -- MIXING
  { "mixing", "Gain staging", "Setting healthy levels at every stage – around -18 dBFS RMS on tracks, peaks well below 0 – so plug-ins work as designed and nothing clips. In IYLAV: AUTO GAIN and TRIM." },
  { "mixing", "Insert vs send", "Insert: the effect processes the whole track (EQ, compressor). Send: a copy goes to a shared effect (reverb, delay)." },
  { "mixing", "Bus / group / folder", "A track that collects several others (drums, guitars, vocals) so you can process and level them together. In IYLAV: folder and GROUP buses." },
  { "mixing", "VCA group", "One fader controls the levels of several tracks without mixing their audio together." },
  { "mixing", "Panning / pan law", "Placing sounds left–right. Pan law sets how much a centred sound is turned down so it is not louder than when panned." },
  { "mixing", "Mono compatibility", "The mix must still work when summed to mono (phones, clubs, radio). Check with MONO on the Monitor; watch the correlation meter." },
  { "mixing", "Correlation meter", "+1 = mono-like, 0 = very wide, below 0 = phase problems that will cancel in mono. In IYLAV: METERING > CORREL. on the master." },
  { "mixing", "Reference track", "A finished song in a similar style you compare your mix with – level-matched, so loudness does not fool you. In IYLAV: the reference studio (REF A / REF B)." },
  { "mixing", "Automation", "Changes over time – fader rides, mutes, effect sends. Read / Write / Touch / Latch modes. In IYLAV: the automation key on every track." },
  { "mixing", "Comping", "Building one best take from several recorded takes. In IYLAV: Playlists > Show all playlists, then swipe across them." },
  { "mixing", "Latency / PDC", "Delay added by plug-ins (look-ahead, FFT, oversampling). REAPER compensates it on playback (PDC); while recording it delays what you hear. In IYLAV: master plug-ins with latency go offline while you record." },
  { "mixing", "Stem", "A submix of one part (drums, bass, vocals…) exported separately – for mastering, remixes, live playback." },

  -- MASTERING & LOUDNESS
  { "mastering", "Mastering", "The last stage: the final tone, level and consistency of a song or album, ready for release." },
  { "mastering", "LUFS", "Loudness Units relative to Full Scale (ITU-R BS.1770): perceived loudness. Integrated = the whole song, short-term = 3 s, momentary = 0.4 s." },
  { "mastering", "True peak (dBTP)", "The real peak between samples after conversion. Streaming services ask for at most -1 dBTP." },
  { "mastering", "Loudness normalisation", "Streaming services turn every song to the same loudness (Spotify, YouTube about -14 LUFS, Apple Music -16 LUFS). Mastering much louder only costs dynamics. In IYLAV: CALIBRATE." },
  { "mastering", "PLR / crest factor", "Peak-to-loudness ratio: how much room the peaks have above the average. Higher = more dynamic, punchier; very low = squashed." },
  { "mastering", "Dither", "Low-level noise added when reducing bit depth (e.g. to 16-bit) so quiet fades do not turn into distortion. Only on the very last export." },
  { "mastering", "Inter-sample peaks / codec headroom", "MP3 / AAC conversion can add peaks; -1 dBTP leaves room for them." },
  { "mastering", "Mid / side (M/S)", "Processing the centre (mid) and the sides separately – e.g. a cleaner, mono low end and wider highs." },

  -- RECORDING
  { "recording", "Microphone types", "Dynamic: robust, handles loud sources (guitar amps, snare, live vocals). Condenser: detailed, sensitive (vocals, acoustic, overheads). Ribbon: smooth, dark, figure-8." },
  { "recording", "Polar pattern", "Where the mic listens: cardioid (front), figure-8 (front and back), omni (all around)." },
  { "recording", "Proximity effect", "The closer a directional mic is, the more bass it picks up – warmth on purpose, boom by accident." },
  { "recording", "DI (direct input)", "Recording an instrument straight from its output (guitar, bass, keys) through a high-impedance (Hi-Z) input – clean, and it can be re-amped later. In IYLAV: AUTO GAIN sets the right level on DI tracks." },
  { "recording", "Amp simulation / modelling", "Software that models amplifiers and speaker cabinets (add your own amp plug-in with + PLUGIN). Needs the right input level – In IYLAV: AUTO GAIN with IYLAV – Amp Input." },
  { "recording", "Re-amping", "Sending a recorded DI signal back through an amp or amp model later, so the tone can still be chosen in the mix." },
  { "recording", "Buffer size", "The audio driver's block size. Small (64–128 samples) = low latency for recording, more CPU load. Large (512–1024) = safe for mixing." },
  { "recording", "Input monitoring", "Hearing yourself through the computer while you record. Needs low latency; direct monitoring on the interface has none." },
  { "recording", "Punch-in / loop recording", "Punch-in: re-record only a part. Loop recording: several takes of the same part in a row, to comp later." },
  { "recording", "Click / count-in", "Metronome and the bars before recording starts. In IYLAV: CLICK on the transport." },
  { "recording", "Bleed / spill", "Other instruments leaking into a microphone. Some is natural; too much fights the EQ and the phase." },

  -- MIDI
  { "recording", "Stereo mic techniques", "XY: two cardioids at the same point, 90°, mono-safe. ORTF: two cardioids 17 cm apart, 110°, natural width. Spaced pair (AB): two mics 0.5–3 m apart, wide and airy, less mono-safe. Blumlein: two figure-8 mics crossed at 90°, room-rich. Mid / side: one forward mic + one figure-8, width adjustable afterwards." },
  { "recording", "Spot mic", "A close mic on one instrument that supports the main stereo pair (jazz, acoustic, orchestral). Blend it low and delay-align it to the main pair if needed." },
  { "recording", "Ribbon microphone", "A thin metal ribbon in a magnetic field: smooth, dark, natural highs, figure-8 pattern. Loved on horns, strings, guitar amps and room sound. Fragile: no phantom power on old models." },
  { "modulation", "Leslie (rotary speaker)", "A speaker with a spinning horn and drum: slow (chorale) and fast (tremolo) speeds give the moving, swirling sound of the Hammond organ – also used on guitars and vocals." },
  { "mixing", "Call and response", "A phrase answered by another instrument (vocal and guitar in blues, horns in jazz). In the mix: bring the answer up where the lead rests, and down under the lead." },
  { "mixing", "Live / ensemble recording", "The band plays together in one room. Bleed is part of the sound; the main pair and the room set the picture, spot mics only support it." },
  { "midi", "MIDI", "Musical instructions, not audio: which note, how hard (velocity), when, and controller moves. An instrument plug-in turns it into sound." },
  { "midi", "Velocity", "How hard a note is played (1–127). Usually sets loudness and brightness." },
  { "midi", "CC (continuous controller)", "Control data: CC1 mod wheel, CC7 volume, CC10 pan, CC11 expression, CC64 sustain pedal." },
  { "midi", "Quantise", "Moves notes onto the grid. 100 % is robotic; 50–80 % or swing keeps the feel." },
  { "midi", "Step input / step sequencer", "Entering notes one by one without playing in real time. In IYLAV: the step sequencer and Chord keys in the MIDI editor." },
  { "midi", "Chord symbols", "Short names of chords (Cm7, G/B, Dsus4). In IYLAV: the chord box shows the chord you play or edit." },
}

-- what to use on which instrument: starting points, not rules
G.INSTRUMENTS = {
  { "HOW TO USE THIS PAGE", {
    "Starting points – always listen and adjust; every recording is different. Pop / rock instruments first, then jazz, blues and acoustic instruments, then genre guidelines for jazz, blues and acoustic / folk mixes.",
    "Order of a typical channel: HPF → EQ (cuts) → compressor → EQ (tone) → saturation → sends (reverb / delay).",
    "In IYLAV the channel strip has the TAPE place, FILTER, GATE, COMP, EQ and DE-ESS in this order; drag a module's title to change it." } },
  { "KICK DRUM", cat = "drums", {
    "HPF 30–40 Hz (only rumble). Weight 50–70 Hz, cut boxiness 300–500 Hz, click 3–5 kHz.",
    "Compressor: 4:1, attack 10–30 ms (lets the click through), release 80–120 ms.",
    "Gate to remove spill. Sidechain the bass to the kick if they fight." } },
  { "SNARE", cat = "drums", {
    "HPF 80–100 Hz. Body 180–250 Hz, ring: find and cut narrow 600 Hz – 1 kHz, crack 4–5 kHz.",
    "Compressor: FET style, 4:1, medium attack. Transient shaper for more or less snap.",
    "Plate or room reverb on a send; gated reverb for the 80s." } },
  { "OVERHEADS / ROOM", cat = "drums", {
    "HPF 150–300 Hz (the kick and toms have their own mics). Tame harsh cymbals 3–6 kHz, air above 10 kHz.",
    "Room mics: heavy parallel compression for size. Check the phase against the snare and kick mics." } },
  { "BASS", cat = "bass", {
    "HPF 30–40 Hz. Weight 60–100 Hz, growl / definition 700 Hz – 1.5 kHz, cut mud 200–300 Hz.",
    "Optical or FET compressor, 4:1, steady level. Saturation helps it on small speakers.",
    "Keep it mono and centred. Make room for the kick (EQ or sidechain)." } },
  { "ELECTRIC GUITAR", cat = "guitars", {
    "HPF 80–120 Hz (rhythm guitars: higher). Cut mud 200–400 Hz, presence 2–4 kHz, LPF 8–12 kHz on distorted guitars.",
    "Distorted guitars are already compressed – little or no compression. Clean guitars: light compression.",
    "Double-tracked rhythm parts panned hard left / right. Amp model input: AUTO GAIN (-14 dBFS peaks)." } },
  { "ACOUSTIC GUITAR", cat = "guitars", {
    "HPF 80–100 Hz. Cut boom 150–250 Hz, sparkle 8–12 kHz.",
    "Optical compressor, 2:1–3:1, gentle. Room or plate reverb." } },
  { "LEAD VOCAL", cat = "vocals", {
    "HPF 80–100 Hz. Cut mud 200–400 Hz, presence 2–5 kHz, air 10–14 kHz. De-esser 5–8 kHz.",
    "Two compressors in series: FET for peaks, optical for smooth level. Or automation / Vocal Auto-Level.",
    "Plate reverb + tempo delay on sends; keep it dry enough to stay in front." } },
  { "BACKING VOCALS", cat = "vocals", {
    "HPF higher than the lead (150–200 Hz), less presence than the lead so it stays in front.",
    "Heavier compression, wider panning, more reverb. Group them on a bus." } },
  { "PIANO / KEYS", cat = "keys", {
    "HPF 40–80 Hz depending on the part. Cut mud 200–400 Hz, presence 2–5 kHz.",
    "Light compression. Hall or chamber reverb." } },
  { "SYNTH PAD", cat = "keys", {
    "HPF generously (150–300 Hz) – pads fill space, not the low end. LPF to push them back.",
    "Wide stereo, long reverb or none (most pads have their own). Sidechain to the kick for movement." } },
  { "SYNTH BASS", cat = "bass", {
    "Treat like bass: mono low end, check against the kick, saturation for small speakers." } },
  { "HORNS / SAX", cat = "winds", {
    "HPF 80–150 Hz. Cut harshness 2–4 kHz if needed. Optical compression, room or plate reverb." } },
  -- JAZZ, BLUES AND ACOUSTIC INSTRUMENTS
  { "UPRIGHT (DOUBLE) BASS", cat = "bass", {
    "Record: a mic 15–30 cm in front of the f-hole or the bridge (not into the f-hole – boomy) plus the pickup; blend them and check the phase between them.",
    "HPF 35–40 Hz. Cut boom 100–200 Hz, wood and finger sound 700 Hz – 1.5 kHz, string click 2–4 kHz. Do not cut it as thin as an electric bass.",
    "Optical compressor, 3:1, 2–4 dB – keep the natural swell of the notes. Mono, centred, very little reverb." } },
  { "JAZZ DRUM KIT", cat = "drums", {
    "The kit is one instrument: build the sound from the overheads (or a stereo pair in front of the kit), then add kick and snare mics only as support.",
    "Overheads: HPF low (60–80 Hz), keep the ride and the cymbals natural – the ride carries the time. Little or no gating, no heavy compression.",
    "Kick: higher tuned, open, resonant – less low-end click than in rock. Snare: keep the ghost notes; a light room or plate reverb." } },
  { "BRUSHES", cat = "drums", {
    "The sound is the sweep, not the hit: keep 4–10 kHz open, no de-essing or harsh limiting on the overheads.",
    "No transient shaping or gate on the snare – it would cut the sweeps. Raise the snare mic a little if the sweeps get lost." } },
  { "RIDE CYMBAL", cat = "drums", {
    "The time-keeper of jazz. Tame only a harsh ring (narrow cut 3–6 kHz); keep the 'ping' and the wash.",
    "If it sits too low, a spot mic under or above the ride, blended low. Pan it where it sits on the kit." } },
  { "JAZZ (ARCHTOP) GUITAR", cat = "guitars", {
    "Mic the amp (dynamic or ribbon, 10–20 cm) and/or the guitar's body; the classic tone is warm and round, not bright.",
    "HPF 70–90 Hz. Cut boom around 200 Hz, gentle presence 1.5–3 kHz, LPF around 8–10 kHz for the dark, round sound.",
    "Light compression (optical, 2:1). Small room or plate reverb; no tape echo unless it is part of the style." } },
  { "PIANO (JAZZ / ACOUSTIC)", cat = "keys", {
    "Record: a stereo pair inside (low and high strings) or outside the lid; check mono compatibility.",
    "HPF 30–40 Hz (only rumble – the left hand needs its low end). Cut boxiness 300–600 Hz, gentle clarity 3–5 kHz.",
    "Very light compression or none; jazz piano lives on dynamics. Natural room or hall, pan as the player hears it or as the audience sees it – stay consistent with the drums." } },
  { "HAMMOND ORGAN & LESLIE", cat = "keys", {
    "The Leslie speaker spins: the horn (top) and the drum (bottom) are miked separately – horn in stereo (two mics left and right), drum with one mic.",
    "HPF 40–60 Hz. Low mids around 250 Hz carry the body; tame harshness 2–4 kHz on overdriven sounds.",
    "Pan the horn mics wide, the drum near the centre. Little compression – the drawbars and the volume pedal are the dynamics." } },
  { "RHODES / WURLITZER (ELECTRIC PIANO)", cat = "keys", {
    "DI and / or an amp mic. HPF 50–70 Hz, warmth 150–300 Hz, bark 1–2 kHz, bell 3–5 kHz.",
    "Light compression; tremolo (auto-pan) is part of the sound. Chorus or a small room keep it soft." } },
  { "VIBRAPHONE", cat = "keys", {
    "A stereo pair above the bars (40–60 cm). HPF 100–150 Hz. Watch the 2–4 kHz attack of the mallets.",
    "No or very light compression – the motor's vibrato and the pedal sustain are the sound. Natural room." } },
  { "TRUMPET / FLUGELHORN", cat = "winds", {
    "Ribbon or dynamic mic, 30–60 cm, slightly off the bell axis (straight into the bell = harsh). Harmon mute: closer.",
    "HPF 100–150 Hz. Cut harshness 2–4 kHz if needed, warmth 200–400 Hz. Flugelhorn is darker – less cut.",
    "Optical compressor 2:1–3:1, 2–4 dB. Plate or room reverb; jazz solos stay fairly dry and close." } },
  { "TROMBONE", cat = "winds", {
    "Ribbon or large condenser, 50–100 cm. HPF 70–90 Hz – it has real low end.",
    "Cut 250–400 Hz if it gets thick in a horn section; presence 1–2 kHz. Light optical compression." } },
  { "SAXOPHONE (JAZZ)", cat = "winds", {
    "Aim the mic between the bell and the keys (30–50 cm) – the bell alone is honky and harsh.",
    "Tenor: HPF 80–100 Hz; alto / soprano: 120–150 Hz. Honk around 1 kHz, harshness 2.5–4 kHz.",
    "Optical compression, 2–4 dB. Plate or hall; a ballad sax can take a longer reverb." } },
  { "CLARINET", cat = "winds", {
    "The sound comes from the tone holes, not only the bell: mic from the front at 50–100 cm.",
    "HPF 100–150 Hz. Very gentle EQ – it is a soft, round instrument. Light compression, natural room." } },
  { "BLUES HARMONICA", cat = "winds", {
    "Two sounds: acoustic (a mic in front of the cupped hands) or 'amplified' – a bullet mic into a small overdriven amp, then mic the amp.",
    "HPF 150–200 Hz. Cut piercing 2–3 kHz; for the amplified sound a midrange push around 1 kHz and an LPF at 6–8 kHz.",
    "FET compression for bite; short slapback delay or a small spring reverb." } },
  { "BLUES ELECTRIC GUITAR", cat = "guitars", {
    "Small tube amp on the edge of breakup: the dynamics come from the player's hands – compress lightly.",
    "HPF 80–100 Hz, cut mud 200–300 Hz, midrange bite 800 Hz – 2 kHz, LPF 8–10 kHz.",
    "Spring reverb or short slapback (80–140 ms). In IYLAV: your own amp plug-in with AUTO GAIN." } },
  { "SLIDE / RESONATOR GUITAR", cat = "guitars", {
    "Resonator (metal cone): a mic in front of the cone, 15–30 cm. It is loud in the mids – cut 800 Hz – 1.5 kHz gently.",
    "HPF 80–100 Hz. Tame the slide's squeak around 3–5 kHz with a narrow, dynamic cut (a dynamic EQ) rather than a static one." } },
  { "BANJO", cat = "guitars", {
    "Mic the head off-centre (15–30 cm); the centre is very bright. HPF 100–150 Hz.",
    "Cut the pinging 2–4 kHz if needed; warmth 200–400 Hz. A transient shaper can soften the attack. Little reverb." } },
  { "MANDOLIN", cat = "guitars", {
    "Mic at the 12th fret / body join, 20–30 cm. HPF 120–200 Hz – it has almost no low end.",
    "Body 300–600 Hz, sparkle 5–10 kHz. Light compression, small room." } },
  { "VIOLIN / FIDDLE", cat = "strings", {
    "Mic above the instrument (50–100 cm, pointing at the bridge / f-holes) – the sound radiates upward. A pickup alone sounds thin and nasal.",
    "HPF 150–200 Hz. Cut harshness 2.5–4 kHz, nasal 1 kHz; air 10–12 kHz. Ribbon mics smooth the bow noise.",
    "Optical compression 2:1, gently. Hall or room – strings love space." } },
  { "CELLO", cat = "strings", {
    "Mic 50–100 cm in front, toward the bridge / f-holes. HPF 50–60 Hz.",
    "Body 150–300 Hz, cut boxiness 400–600 Hz, bow and presence 2–4 kHz. Light compression, natural room or hall." } },
  { "UKULELE", cat = "guitars", {
    "Mic at the 12th fret, 15–25 cm. HPF 150–200 Hz. Body 300–500 Hz, sparkle 8–10 kHz.",
    "Light compression; it sits easily – usually more level than EQ is needed." } },
  { "ACCORDION", cat = "keys", {
    "Two sides: treble (right hand, keyboard side) and bass (left hand) – a mic on each, 20–40 cm, panned slightly apart.",
    "HPF 60–80 Hz. Watch the 1–3 kHz reeds and bellows noise. Light compression, room reverb." } },
  { "CAJÓN / HAND PERCUSSION", cat = "drums", {
    "Cajón: one mic at the sound hole (bass), one at the front (slap). Treat like a small kick + snare.",
    "Shakers, tambourine: HPF 300–500 Hz, tame 3–6 kHz, pan off-centre; low in the mix sits best." } },
  -- GENRE GUIDES
  { "JAZZ MIX – GUIDELINES", cat = "genres", {
    "Goal: the sound of musicians in a room, as if you were sitting in front of the band. Balance by ear and by fader first; processing comes second.",
    "Dynamics are the music: little compression, no hard limiting. Master quieter (around -16 to -18 LUFS integrated is common) and let the solos breathe.",
    "Panning like a stage: drums from the drummer's or the audience's view (choose one and keep it), bass and lead centred or near centre, piano and guitar to the sides.",
    "Bass is the foundation: upright bass clearly audible, as loud as the kick or louder. Ride cymbal and bass together carry the time.",
    "One shared room or hall reverb for the whole band, so everyone sits in the same space; solos a little dryer and closer.",
    "Bleed between the mics is normal – use it rather than gating it away; check the phase of the main pair against the spot mics." } },
  { "BLUES MIX – GUIDELINES", cat = "genres", {
    "Goal: raw, warm, live energy. The vocal, the guitar (or harmonica) and the groove are the story.",
    "Guitar and vocal answer each other (call and response): automate so the fill comes up when the singer rests, and down under the lines.",
    "Warm midrange, not hyped highs: saturation and tape (TAPE on the buses) suit the style. Moderate compression on the mix bus (1–3 dB).",
    "Spring reverb, plate and short slapback are the classic spaces. Keep the bass and the kick locked; the shuffle feel must stay loose – don't over-quantise.",
    "Loudness: moderate (around -12 to -14 LUFS); keep the dynamics of the solos." } },
  { "ACOUSTIC / FOLK MIX – GUIDELINES", cat = "genres", {
    "Goal: natural and intimate – the listener should hear wood, fingers and breath. Minimal processing; good mic placement does most of the work.",
    "Stereo miking (XY, ORTF or a spaced pair) on guitar or piano gives width without effects; check mono.",
    "HPF on everything that has no real low end (mandolin, fiddle, banjo, vocals), so the guitar and the bass have their space.",
    "Gentle optical compression (2–3 dB), a little more on the vocal. Small room or hall – a shared space for all instruments.",
    "Instruments with similar ranges (guitar, mandolin, banjo, fiddle): separate them by panning and by small EQ cuts, not boosts.",
    "Loudness: dynamic (around -14 to -16 LUFS); don't squash the quiet verses." } },
  { "MIX BUS / MASTER", cat = "mixbus", {
    "Bus compressor: 2:1–4:1, slow attack, auto release, 1–3 dB of gain reduction (glue).",
    "Gentle EQ, optional tape. Limiter last, then CALIBRATE to the streaming target (-14 LUFS, -1 dBTP)." } },
}


-- upper case that also knows the accented letters (string.upper only knows A–Z)
local UP = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ö"] = "Ö", ["ő"] = "Ő", ["ú"] = "Ú", ["ü"] = "Ü", ["ű"] = "Ű",
  ["ä"] = "Ä", ["à"] = "À", ["è"] = "È", ["ç"] = "Ç", ["ñ"] = "Ñ" }
function G.upper(s)
  return (s:upper():gsub("[\xC3\xC5][\x80-\xBF]", function(c) return UP[c] or c end))
end

-- language: the Hungarian texts (glossary_lib_hu.lua) replace the English ones when the Console language is HU
G.LANG = "en"
if reaper then
  local d0 = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local okl, LG = pcall(dofile, d0 .. "lang_lib.lua")
  if okl and LG then G.LANG = LG.lang() end
end
local HU
if G.LANG == "hu" then
  local d = debug.getinfo(1, "S").source:match("^@(.*[\\/])") or ""
  local ok, t = pcall(dofile, d .. "glossary_lib_hu.lua")
  if ok and type(t) == "table" then
    HU = t
    for _, k in ipairs({ "CATS", "TERMS", "INSTRUMENTS" }) do if t[k] then G[k] = t[k] end end
  end
end

-- your own additions (~/Reaper/Console/my_glossary.lua)
do
  local home = os.getenv("HOME")
  local f = home and io.open(home .. "/Reaper/Console/my_glossary.lua", "r")
  if f then
    local src = f:read("a"); f:close()
    local fn = load(src, "my_glossary", "t", {})
    local ok, t = pcall(fn or function() return {} end)
    if ok and type(t) == "table" then
      for _, e in ipairs(t.terms or {}) do
        if type(e) == "table" and e[1] and e[2] and e[3] then G.TERMS[#G.TERMS + 1] = { e[1], e[2] .. "  (your entry)", e[3] } end
      end
      for _, e in ipairs(t.instruments or {}) do
        if type(e) == "table" and e[1] and type(e[2]) == "table" then G.INSTRUMENTS[#G.INSTRUMENTS + 1] = e end
      end
    end
  end
end

-- blocks for the Education: { title, { lines } } for one category ("all" = every category)
function G.blocks(cat, query)
  local out, q = {}, (query or ""):lower()
  for _, t in ipairs(G.TERMS) do
    if (cat == "all" or t[1] == cat) and (q == "" or (t[2] .. " " .. t[3]):lower():find(q, 1, true)) then
      out[#out + 1] = { G.upper(t[2]), { t[3] } }
    end
  end
  return out
end

-- categories of the INSTRUMENTS page (blocks without a category show under every key)
-- (2026-12-17: the third-party units were removed – only the categories that still have entries)
G.INSTR_CATS = { { "drums", "DRUMS & PERCUSSION" }, { "bass", "BASS" }, { "guitars", "GUITARS & FOLK STRINGS" },
  { "keys", "KEYS" }, { "vocals", "VOCALS" }, { "winds", "HORNS & WINDS" }, { "strings", "BOWED STRINGS" },
  { "genres", "JAZZ / BLUES / ACOUSTIC MIX" }, { "mixbus", "MIX BUS" } }
function G.pick(list, cat)
  if not cat or cat == "all" then return list end
  local out = {}
  for _, b in ipairs(list) do if b.cat == nil or b.cat == cat then out[#out + 1] = b end end
  return out
end

if HU then
  if HU.INSTR_CATS then G.INSTR_CATS = HU.INSTR_CATS end
end

return G
