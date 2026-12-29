-- quick_lib_hu.lua  –  az Education gyorstáblázatai magyarul (ugyanazok a sorok, ugyanabban a sorrendben, mint a quick_lib.lua-ban).
local Q = {}

Q.MICS_HEAD = { "FORRÁS", "MIKROFON", "TÁVOLSÁG", "CÉLZÁS", "EQ UTÁNA" }
Q.MICS = {
  { "Lábdob – bent", "dinamikus / határfelületi (D112, Beta 91A)", "10–20 cm-re a verőbőrtől", "a verőre", "vágás 300–500 Hz · kattanás +3–5 kHz", cat = "drums", fig = "drum_kit" },
  { "Lábdob – kint", "LDC / nagy dinamikus (FET 47, RE20)", "20–50 cm-re a rezonánsbőrtől", "középre, a nyílás mellé", "mély 50–80 Hz · vágás 200–400 Hz", cat = "drums", fig = "drum_kit" },
  { "Pergő – felül", "dinamikus (SM57)", "3–5 cm-re a perem fölött", "a bőr közepére, háttal a lábcinnek", "test 150–250 Hz · csattanás 2–5 kHz", cat = "drums", fig = "drum_kit" },
  { "Pergő – alul", "dinamikus / SDC", "5–10 cm-re alatta", "a húrozatra · polaritás fordítva", "HPF 200–400 Hz · húrozat 5–8 kHz", cat = "drums" },
  { "Tamok", "dinamikus (MD 421) / csipeszes", "3–5 cm-re a perem fölött", "a bőr közepére", "vágás 300–600 Hz · ütés 3–5 kHz", cat = "drums", fig = "drum_kit" },
  { "Lábcin", "SDC (KM 184)", "10–15 cm-re fölötte", "kúp és perem közé, el a pergőtől", "HPF 300–500 Hz", cat = "drums", fig = "drum_kit" },
  { "Overheadek", "SDC pár / szalagpár", "1–1,5 m-re a cinek fölött", "A/B egyenlő távolság a pergőtől · X/Y · ORTF", "HPF 150–400 Hz · levegő 10–12 kHz", cat = "drums", fig = "ab" },
  { "Dob – 3–4 mikrofon", "LDC / SDC pár (Glyn Johns, Recorderman)", "≈ 1 m", "mindkettő a pergőre, egyenlő távolság", "HPF 60 Hz", cat = "drums", fig = "glynjohns" },
  { "Dob – tér", "gömb / vese pár · LDC", "2–5 m", "a dobra vagy a falakra", "HPF 100–200 Hz · erős kompresszió", cat = "drums", fig = "room" },
  { "Gitárláda", "dinamikus (SM57, e906) + szalag", "0–5 cm", "kupak széle (közép = fényes, membrán = sötét)", "vágás 200–400 Hz · LPF 6–8 kHz", cat = "amps", fig = "cab" },
  { "Basszusláda", "nagy dinamikus / LDC", "5–20 cm", "kupak széle", "közép 0,7–1,5 kHz · LPF 5 kHz", cat = "amps", fig = "bass_di" },
  { "Basszus DI", "DI-doboz", "—", "mindig vedd fel", "mély · vágás 200–300 Hz", cat = "amps", fig = "bass_di" },
  { "Akusztikus gitár", "SDC (KM 184, C451)", "15–30 cm", "12–14. bund, ne a hanglyuk", "vágás 100–200 Hz · csillogás 10 kHz", cat = "amps", fig = "acoustic" },
  { "Szárnyas zongora", "SDC / LDC pár · gömbök", "15–30 cm bent · 1–3 m kint", "a basszus- és diszkanthúrok fölé", "vágás 300–600 Hz · 2–4 kHz szelídítés", cat = "piano", fig = "grand" },
  { "Pianínó", "SDC / LDC pár", "20–30 cm-re a nyitott tető fölött", "lefelé a húrokra", "vágás 300–500 Hz (doboz)", cat = "piano", fig = "upright" },
  { "Leslie", "2 × dinamikus / SDC + 1 nagy dinamikus", "10–20 cm", "felső rotor B / J · alsó nyílás", "a felsőket szélesre", cat = "piano" },
  { "Konga, bongó", "dinamikus / SDC", "5–10 cm", "minden bőr, a játékos felé", "HPF · pofon 3–5 kHz", cat = "perc" },
  { "Shaker, csörgődob", "SDC / LDC", "30–60 cm", "kicsit a tengelyen kívül", "HPF 200–400 Hz · 5–8 kHz szelídítés", cat = "perc" },
  { "Cajón", "dinamikus + LDC", "15–30 cm elöl · hátsó lyuk", "ütőfelület + basszuslyuk", "mint a lábdob bent / kint", cat = "perc" },
  { "Vibrafon, marimba", "SDC pár", "50–100 cm-re fölötte", "X/Y vagy A/B a lapok fölött", "HPF 100 Hz", cat = "perc" },
  { "Trombita, harsona", "szalag (R-121) / dinamikus (MD 421)", "30–60 cm", "20–30°-kal a tölcsér tengelyén kívül", "2–4 kHz szelídítés · HPF 100 Hz", cat = "winds", fig = "horn" },
  { "Szaxofon", "LDC / szalag", "20–40 cm", "a tölcsér és az alsó billentyűk közé", "vágás 200–300 Hz · jelenlét 3 kHz", cat = "winds", fig = "sax" },
  { "Klarinét, oboa", "SDC / LDC", "30–50 cm", "a test közepére (billentyűk)", "HPF 100 Hz", cat = "winds" },
  { "Fuvola", "SDC / LDC", "20–40 cm", "felülről, fúvóka és billentyűk közé", "levegőzaj 6–10 kHz szelídítés", cat = "winds" },
  { "Hegedű, brácsa", "SDC / LDC / szalag", "50–150 cm-re fölötte", "lefelé a húrlábra", "karcosság 2–5 kHz vágás · HPF 150 Hz", cat = "strings", fig = "violin" },
  { "Cselló", "LDC / SDC", "30–60 cm", "húrláb / f-lyukak", "HPF 60 Hz · vágás 200–300 Hz", cat = "strings", fig = "cello" },
  { "Nagybőgő", "LDC / szalag + hangszedő", "20–40 cm", "a húrláb alá, ne az f-lyukba", "HPF 40 Hz · vágás 200 Hz", cat = "strings" },
  { "Kórus", "A/B vagy ORTF pár", "1,5–3 m", "az első sor fölé", "HPF 80 Hz", cat = "strings", fig = "ortf" },
  { "Zenekar", "Decca tree / A/B (gömbök)", "3–4 m magasan", "a karmester fölé / mögé", "—", cat = "strings", fig = "decca" },
  { "Szólóének", "LDC + popszűrő", "15–25 cm", "kicsit a száj fölé / alá", "HPF 80–100 Hz · 3–5 kHz · de-ess 5–8 kHz", cat = "vocals", fig = "vocal" },
  { "Hangos rockének", "dinamikus (SM7B, SM58)", "5–15 cm", "egyenesen a szájra", "HPF 100 Hz · 2–4 kHz", cat = "vocals", fig = "vocal" },
  { "Térmikrofonok", "gömb / nyolcas pár", "közeli 1–2 m · távoli 3–8 m", "a forrásra vagy a falakra", "HPF 100–200 Hz · ne igazítsd időben", cat = "room", fig = "room" },
}

Q.INSTR_HEAD = { "HANGSZER", "SZŰRŐK", "EQ", "KOMPRESSZIÓ", "EFFEKTEK" }
Q.INSTR = {
  { "Lábdob", "HPF 30–40 Hz", "sub 50–60 · vágás 300–500 · kattanás 3–5 kHz", "4:1 · attack 10–30 ms · 3–6 dB", "rövid tér / semmi", cat = "drums" },
  { "Pergő", "HPF 80–100 Hz", "test 200 · csattanás 2–5 kHz · csengés vágása", "4:1 · attack 5–20 ms", "plate 1–1,5 s", cat = "drums" },
  { "Tamok", "HPF 60–80 Hz", "mély 80–200 · vágás 300–600 · 3–5 kHz", "kapu vagy vágás · 3:1", "ugyanaz a plate, mint a pergőn", cat = "drums" },
  { "Overheadek", "HPF 150–400 Hz", "2–4 kHz szelídítés · levegő 10–12 kHz", "enyhe busz 2:1", "semmi / tér", cat = "drums" },
  { "Dobbusz", "—", "mély polc + levegő polc", "2:1–4:1 · 2–4 dB összetartás · párhuzamos", "szalag / telítés", cat = "drums" },
  { "Ütősök", "HPF 150–300 Hz", "5–8 kHz szelídítés", "enyhe / semmi", "terem / hall küldés", cat = "drums" },
  { "Basszusgitár", "HPF 30–40 Hz · LPF 5–8 kHz", "mély 60–100 · vágás 200–300 · 0,7–1,5 kHz", "4:1 · 3–6 dB · egyenletes szint", "telítés, zengető nélkül", cat = "bass" },
  { "Szintibasszus", "HPF 25–30 Hz", "a sub vagy a közép kiválasztása", "sidechain a lábdobra", "telítés", cat = "bass" },
  { "Elektromos gitár", "HPF 80–120 Hz · LPF 8–10 kHz", "vágás 200–400 · jelenlét 2–4 kHz", "enyhe (a torzított már tömör)", "rövid delay / terem", cat = "guitars" },
  { "Akusztikus gitár", "HPF 80–100 Hz", "vágás 100–200 · csillogás 10 kHz", "3:1 · 2–4 dB", "plate / terem", cat = "guitars" },
  { "Zongora", "HPF 40–60 Hz", "vágás 300–600 · jelenlét 3 kHz", "enyhe 2:1", "hall / plate", cat = "keys" },
  { "Orgona, padek", "HPF 80–150 Hz", "vágás 200–500 · hely az éneknek", "semmi / enyhe", "hosszú zengetés, chorus", cat = "keys" },
  { "Szólóének", "HPF 80–100 Hz", "sár 200–400 · 3–5 kHz · levegő 10–14 kHz", "3:1–4:1 · 4–6 dB (+ 2. fokozat) · de-ess", "plate + slap / 1/8 delay", cat = "vocals" },
  { "Vokál", "HPF 120–200 Hz", "kevesebb 3–5 kHz, mint a szólón", "keményebb 4:1–6:1", "több zengetés, mint a szólón", cat = "vocals" },
  { "Rézfúvósok", "HPF 100 Hz", "2–4 kHz szelídítés", "3:1 · 3 dB", "hall / terem", cat = "winds" },
  { "Fafúvósok", "HPF 80–120 Hz", "levegőzaj 6–10 kHz", "enyhe", "hall", cat = "winds" },
  { "Vonósok", "HPF 60–150 Hz", "karcosság 2–5 kHz vágás · levegő 10 kHz", "semmi / nagyon enyhe", "hall", cat = "strings" },
  { "Mix busz", "—", "finom dőlés / levegő", "2:1 · lassú attack · 1–2 dB", "szalag", cat = "mixbus" },
}

return Q
