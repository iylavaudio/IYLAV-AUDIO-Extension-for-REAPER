-- glossary_lib_hu.lua – a Education GLOSSARY / INSTRUMENTS / GEAR lapjainak magyar szövegei
-- (glossary_lib.lua tölti be, ha a Console nyelve HU). A kategóriakulcsok ugyanazok, mint angolul.
local G = {}

G.CATS = {
  { "basics",     "ALAPOK" },
  { "dynamics",   "DINAMIKA" },
  { "eq",         "EQ" },
  { "space",      "ZENGETŐ ÉS DELAY" },
  { "colour",     "TELÍTÉS ÉS SZALAG" },
  { "modulation", "MODULÁCIÓ ÉS HANGMAGASSÁG" },
  { "mixing",     "KEVERÉS" },
  { "mastering",  "MASTERING ÉS HANGOSSÁG" },
  { "recording",  "FELVÉTEL" },
  { "midi",       "MIDI" },
}

G.INSTR_CATS = { { "drums", "DOB ÉS ÜTŐSÖK" }, { "bass", "BASSZUS" }, { "guitars", "GITÁROK ÉS NÉPI PENGETŐSÖK" },
  { "keys", "BILLENTYŰK" }, { "vocals", "ÉNEK" }, { "winds", "REZEK ÉS FAFÚVÓK" }, { "strings", "VONÓSOK" },
  { "genres", "JAZZ / BLUES / AKUSZTIKUS KEVERÉS" }, { "mixbus", "MIX BUSZ" } }

-- { kategória, fogalom, magyarázat }
G.TERMS = {
  -- ALAPOK
  { "basics", "Decibel (dB)", "Arány logaritmikus skálán. +6 dB nagyjából kétszeres amplitúdó, +10 dB körülbelül kétszer olyan hangosnak hallatszik. dBFS = a digitális maximumhoz képest (0 dBFS a legnagyobb szint)." },
  { "basics", "dBFS / dBu / dBV", "dBFS: digitális szint, 0 = a teteje. dBu: analóg feszültség (0 dBu = 0,775 V), stúdiógépeknél és hangkártyáknál használják. dBV: 0 dBV = 1 V, fogyasztói eszközök. A hangkártyák a legnagyobb bemeneti szintjüket dBu-ban adják meg." },
  { "basics", "Frekvencia (Hz)", "Hányszor ismétlődik a hanghullám másodpercenként. Emberi hallás: kb. 20 Hz – 20 kHz. Mély hang = alacsony frekvencia, cintányér és „levegő” = magas frekvencia." },
  { "basics", "Alaphang és felharmonikusok", "Egy hangmagasságú hangnak van alaphangja (maga a hang) és felette egész számú többszörösein felharmonikusai. A felharmonikusok adják a hangszer hangszínét." },
  { "basics", "Oktáv", "Kétszeres (vagy fele) frekvencia. A2 = 110 Hz, A3 = 220 Hz. Tizenkét félhang." },
  { "basics", "Fázis", "Hol tart egy hullám a ciklusában egy adott pillanatban. Két hasonló, ellentétes fázisú jel kioltja egymást (vékony, üreges hang); azonos fázisban összeadódnak." },
  { "basics", "Polaritás", "A jel fejjel lefelé fordítása (Ø gomb). Nem azonos az időbeli késleltetéssel, de megoldja pl. az egymás ellen dolgozó felső és alsó pergőmikrofont." },
  { "basics", "Headroom (tartalék)", "A legnagyobb csúcsok és a vágási pont közötti hely. Minden fokozaton hagyj tartalékot, hogy semmi ne torzuljon véletlenül." },
  { "basics", "Clipping (vágás)", "A jel a maximum fölé akar menni, és laposra vágódik. Digitálisan durva torzítás; kerüld, hacsak nem szándékos effekt." },
  { "basics", "Mintavételi frekvencia / bitmélység", "Mintavételi frekvencia (44,1 / 48 / 96 kHz): másodpercenként hány minta – ez szabja meg a tárolható legmagasabb frekvenciát. Bitmélység (24 / 32 bit float): egy minta felbontása – ez szabja meg a zajszintet és a tartalékot." },
  { "basics", "Jelút", "Az út, amit a hang bejár: forrás → bemenet → sáv (insert effektek) → küldések → buszok → master → kimenet. Ennek ismerete a keverés fele." },
  { "basics", "Mono / sztereó", "Mono: egy csatorna, középen szól. Sztereó: bal és jobb csatorna, szélességet ad. A lábdob, a basszus és a főének általában mono és középen van." },

  -- DINAMIKA
  { "dynamics", "Dinamikatartomány", "A leghalkabb és a leghangosabb részek közötti különbség. A dinamikaprocesszorok szűkítik (kompresszor, limiter) vagy tágítják (expander, kapu, tranziens-erősítés)." },
  { "dynamics", "Kompresszor", "A küszöb fölé érő jelet az arány szerint lehalkítja. Kiegyenlíti a szintet, ütést vagy sűrűséget ad. Az IYLAV-ban: COMP minden channel stripen, BUS COMP a csoportokon és a masteren." },
  { "dynamics", "Threshold (küszöb)", "Az a szint, amely felett a kompresszor dolgozni kezd. Alacsonyabb küszöb = a jel nagyobb része tömörül." },
  { "dynamics", "Ratio (arány)", "Mennyire erősen tömörít a küszöb felett. 2:1 = a küszöb feletti 2 dB-ből 1 dB lesz. 2:1–3:1 finom, 4:1–8:1 határozott, 10:1 felett = limitálás." },
  { "dynamics", "Attack (felfutás)", "Milyen gyorsan reagál a kompresszor. Lassú attack (10–30 ms) átengedi a tranzienst = ütés. Gyors (1 ms alatt) elkapja a csúcsokat, de tompíthatja a hangot." },
  { "dynamics", "Release (elengedés)", "Milyen gyorsan enged el a kompresszor. Túl gyors = torzítás és pumpálás, túl lassú = a kompresszor sosem áll vissza. Az auto release követi a zenét." },
  { "dynamics", "Knee (térd)", "Hogyan lép be a kompresszor a küszöb körül. Soft knee = fokozatos, átlátszó. Hard knee = hirtelen, hallhatóbb." },
  { "dynamics", "Make-up gain (visszaerősítés)", "Erősítés a kompresszor után, hogy visszaadja az elvett szintet – így a hangot hasonlítod össze, nem csak egy hangosabb / halkabb változatot." },
  { "dynamics", "Gain reduction (GR)", "Hány dB-lel halkít most a kompresszor. 2–4 dB finom, 6–10 dB erős." },
  { "dynamics", "VCA kompresszor", "Feszültségvezérelt erősítő – gyors, pontos, tiszta, keményen tud ütni. Klasszikus a dobon és a mixbuszon (SSL buszkompresszor, dbx 160 stílus)." },
  { "dynamics", "FET kompresszor", "Térvezérlésű tranzisztor – nagyon gyors, agresszív, színez és izgalmat ad. Klasszikus éneken, dobon, basszuson (1176 stílus)." },
  { "dynamics", "Optikai kompresszor", "Egy fényforrás és egy fényérzékeny cella vezérli az erősítést – lassú, sima, a műsortól függő, nagyon zenei. Klasszikus éneken és basszuson (LA-2A stílus)." },
  { "dynamics", "Vari-mu (csöves) kompresszor", "A cső saját erősítése változik a szinttel – finom, vastag, összefog. Klasszikus a mixbuszon és masteringen (Fairchild stílus)." },
  { "dynamics", "Digitális / look-ahead kompresszor", "Egy pillanattal előre látja a jelet, így torzítás nélkül elkap minden csúcsot. Átlátszó, nincs saját színe (ReaComp)." },
  { "dynamics", "Buszkompresszió / összefogás", "Enyhe kompresszió (1–3 dB) egy csoporton vagy az egész mixen, hogy a részek együtt mozogjanak. Az IYLAV-ban: GROUP busz és master BUS COMP." },
  { "dynamics", "Párhuzamos (New York) kompresszió", "Egy erősen tömörített másolat az eredeti alá keverve: megmaradnak a tranziensek, és súlyt ad. Az IYLAV-ban: a kompresszorok MIX gombja." },
  { "dynamics", "Sidechain", "A kompresszor egy másik jelet figyel, mint amit feldolgoz – pl. a basszus a lábdob alatt lehalkul, vagy a zene a beszéd alatt. Az IYLAV-ban: SC a kompresszoron." },
  { "dynamics", "Limiter", "Nagyon magas arányú, gyors attackú kompresszor: semmi nem megy a plafon fölé. A masteren utolsónak használják. Az IYLAV-ban: master LIMITER a CALIBRATE-tel." },
  { "dynamics", "Kapu / expander", "A küszöb alatt halkít – eltünteti a zajt vagy az áthallást az ütések között (dob), vagy feszesebbé teszi a hangot. A Range adja meg, mennyit halkít." },
  { "dynamics", "De-esser", "Csak az éles „sz”, „s”, „t” hangokra (kb. 5–9 kHz) reagáló kompresszor. Az IYLAV-ban: DE-ESS a csatornákon és buszokon." },
  { "dynamics", "Tranziens", "A hang legeleje (pengetés, ütés, mássalhangzó) – rövid és hangos. A transient shaper erősíti vagy lágyítja." },
  { "dynamics", "Multiband kompresszor", "Frekvenciasávokra bontja a hangot, és mindegyiket külön tömöríti – pl. csak a búgó mélyet. Az IYLAV-ban: master MULTIBAND." },
  { "dynamics", "Dinamikus EQ", "Olyan EQ-sáv, amely csak akkor mozdul, ha a frekvenciatartománya hangossá válik – csak akkor javít, amikor a hiba jelentkezik." },
  { "dynamics", "Rezonancia-elnyomó", "Megkeresi a környezetükből kiugró (éles, gyűrűző) frekvenciákat, és csak addig halkítja őket, amíg kiugranak." },

  -- EQ
  { "eq", "Hangszínszabályzó (EQ)", "Frekvenciatartományokat emel vagy vág. Előbb vágd ki, ami nem kell, és csak utána emeld, amit szeretnél." },
  { "eq", "Harang (peak) sáv", "Egy frekvencia körül emel vagy vág, harang alakban. A Q adja meg, milyen széles." },
  { "eq", "Q / sávszélesség", "Milyen széles egy EQ-sáv. Magas Q (5–10) = keskeny, sebészi vágáshoz. Alacsony Q (0,5–1) = széles, zenei hangszínformáláshoz." },
  { "eq", "Polc (shelf)", "Egy frekvencia felett (magas polc) vagy alatt (mély polc) mindent emel vagy süllyeszt – „több levegő”, „kevesebb alj”." },
  { "eq", "Felüláteresztő / mélyvágó szűrő (HPF)", "Egy frekvencia alatt mindent eltávolít. A leghasznosabb EQ-mozdulat: kitakarítja a dübörgést és a sarat mindenből, aminek nincs valódi mélye (ének, gitár, overhead)." },
  { "eq", "Aluláteresztő / magasvágó szűrő (LPF)", "Egy frekvencia felett mindent eltávolít – lágyít, sötétít, hátrébb tolja a hangot a mixben." },
  { "eq", "Meredekség (dB/oktáv)", "Milyen meredek egy szűrő: 6, 12, 18, 24 dB oktávonként. Meredekebb = élesebb vágás." },
  { "eq", "Parametrikus EQ", "Minden sávnak állítható a frekvenciája, az erősítése és a Q-ja. A Console EQ egy 4 sávos parametrikus EQ HPF / LPF szűrővel." },
  { "eq", "Grafikus EQ", "Sok rögzített sáv csúszkákkal (pl. 10 vagy 31 sáv). Gyors, szemléletes." },
  { "eq", "Passzív / program EQ", "Klasszikus csöves korszakbeli felépítés (Pultec stílus): széles, zenei görbék; ugyanazon mély frekvencia emelése és vágása adja a híres feszes mélyet." },
  { "eq", "Lineáris fázisú EQ", "Nem változtatja a fázist – hasznos masteringben és párhuzamos jeleken, de késleltetést ad, és elkenheti a tranzienseket (pre-ringing)." },
  { "eq", "Maszkolás (elfedés)", "Két hang ugyanabban a frekvenciatartományban elfedi egymást (pl. lábdob és basszus 60–100 Hz körül). Javítás: EQ (helycsinálás), panoráma vagy sidechain." },
  { "eq", "Sár / dobozosság / élesség", "Tipikus problémás tartományok: sár 200–400 Hz, dobozosság 400–800 Hz, orrhang 1 kHz körül, élesség 2–5 kHz, sziszegés 5–9 kHz. Söpörj végig, hogy megtaláld, aztán vágj óvatosan." },
  { "eq", "Levegő / jelenlét", "A jelenlét (2–5 kHz) előrébb hozza a hangot; a levegő (10–16 kHz) nyitottá és „drágává” teszi. Finoman emeld." },
  { "eq", "Match EQ", "Megméri egy referencia hangszínét, és a mixedet felé formálja. Útmutatónak hasznos, nem robotpilótának. Az IYLAV-ban: referencia stúdió > ILLESZTÉS ▾ > Tone Match." },

  -- ZENGETŐ ÉS DELAY
  { "space", "Zengetés (reverb)", "Egy terem visszaverődései: térbe helyezi a hangot, mélységet ad. Általában buszon (aux), amire több sáv küld. Az IYLAV-ban: a REVERB busz." },
  { "space", "Plate (lemez)", "Rezgő acéllemez (vagy modellje): fényes, sűrű, sima, nincs valódi „terme”. Klasszikus éneken és pergőn." },
  { "space", "Hall (koncertterem)", "Nagy koncertterem: hosszú, dús, széles. Balladák, padek, vonósok." },
  { "space", "Room / chamber (szoba / kamra)", "Kis és közepes terek: rövid, természetes, összefog és vastagít (dob, gitár). A chamber külön visszhangszoba, meleg és sűrű." },
  { "space", "Rugós zengető", "Rugók gitárerősítőkben és szalagos visszhanggépekben: rugózó, vintage, surf és dub." },
  { "space", "Pre-delay (előkésleltetés)", "Az idő a zengés kezdete előtt. 20–60 ms elöl és tisztán tartja a száraz hangot, a zengést mögötte." },
  { "space", "Lecsengés (RT60)", "Mennyi idő alatt halkul a zengés 60 dB-t. Gyors dalhoz rövid, lassú, tágas dalhoz hosszú." },
  { "space", "Kapuzott zengetés", "Kapuval levágott nagy zengés – a 80-as évek pergőhangja (Phil Collins). Az IYLAV-ban: „Gated Snare” zengető-preset." },
  { "space", "Delay / visszhang", "A hang ismétlése valamennyi idő után. A tempóhoz szinkronizált delay-ek (1/4, 1/8, pontozott 1/8) a groove-ba ülnek." },
  { "space", "Slapback", "Egyetlen rövid ismétlés (80–140 ms): az 50-es évek rock and roll énekei és gitárjai, uszály nélkül vastagít." },
  { "space", "Feedback (delay)", "Az ismétlés mekkora része megy vissza újabb ismétlésekre. Több = hosszabb visszhanguszály." },
  { "space", "Szalagos visszhang", "Több fejes szalaghurok visszhangja: minden ismétlés sötétebb és ingadozóbb. Az IYLAV-ban: a saját szalagecho-pluginod (a DELAY busz digitális késleltető)." },
  { "space", "Ping-pong delay", "Az ismétlések bal és jobb között pattognak." },
  { "space", "Send / return (aux)", "A küldés (send) a sáv jelének egy részét egy effektbuszra másolja; a visszatérés (return) visszahozza az effektet a mixbe. Egy zengető sok sávnak = egységesség és kevesebb CPU. Az IYLAV-ban: AUX SENDS és az AUX buszok." },

  -- TELÍTÉS ÉS SZALAG
  { "colour", "Telítés (saturation)", "Felharmonikusokat adó finom torzítás: meleg, sűrűség, jelenlét – kis adagban az „analóg” hang." },
  { "colour", "Szalagtelítés", "A szalagra vétel lágyan lekerekíti a csúcsokat, mélyemelést és enyhe magas-veszteséget ad, plusz wow és flutter. Az IYLAV-ban: a strip és a master TAPE helye a saját szalagpluginodat fogadja." },
  { "colour", "Csöves színezés", "A csövek főleg páros felharmonikusokat adnak: meleg, kerek, kellemes." },
  { "colour", "Wow és flutter", "A szalaggépek lassú (wow) és gyors (flutter) sebességingadozása – finom hangmagasság-lebegés, ami „élővé” teszi a hangot." },
  { "colour", "Bias (előmágnesezés)", "Szalagbeállítás, amely a tiszta magasakat cseréli több telítésre és zajra. Túl-bias = sötétebb és tisztább, alul-bias = fényesebb és szemcsésebb." },
  { "colour", "Harmonikus torzítás (páros / páratlan)", "A páros felharmonikusok melegek és zeneiek (cső, szalag); a páratlanok élesebbek és agresszívabbak (tranzisztor, kemény vágás)." },
  { "colour", "Bitcrusher", "Szándékosan csökkenti a bitmélységet és a mintavételi frekvenciát: lo-fi, szemcsés, digitális." },

  -- MODULÁCIÓ ÉS HANGMAGASSÁG
  { "modulation", "Chorus", "Elhangolt, kissé késleltetett másolatok: szélesebb és vastagabb. Gitár, szinti, vokál." },
  { "modulation", "Flanger / phaser", "Mozgó fésűszűrők / fázisbevágások: a suhogó, sugárhajtású hang." },
  { "modulation", "Tremolo / vibrato", "Tremolo: a hangerő hullámzik. Vibrato: a hangmagasság hullámzik." },
  { "modulation", "Pitch shifter / oktávosztó", "Feljebb vagy lejjebb viszi a hangmagasságot. Az oktávosztó egy oktávval mélyebb vagy magasabb hangot ad hozzá – pl. basszusvonalat egy gitárból. Az IYLAV-ban: az OCT gomb azokon az audiosávokon, amelyek nevében benne van a „Bass” – a felvétel egy oktávval lejjebb szól (a REAPER saját item pitch-e)." },
  { "modulation", "Hangmagasság-korrekció", "Az énekelt hangokat a legközelebbi helyes hangra húzza – finoman (természetes) vagy keményen (robotos effekt). REAPER: ReaTune." },
  { "modulation", "Granuláris", "Apró szemcsékre vágja a hangot, és átrendezi őket: textúrák, felhők, glitchek." },
  { "modulation", "Leslie (forgó hangszóró)", "Forgó kürttel és dobbal szerelt hangszóró: a lassú (chorale) és gyors (tremolo) sebesség adja a Hammond orgona mozgó, örvénylő hangját – gitáron és éneken is használják." },

  -- KEVERÉS
  { "mixing", "Gain staging (szintezés)", "Egészséges szintek minden fokozaton – a sávokon kb. -18 dBFS RMS, a csúcsok jóval 0 alatt –, így a pluginek úgy működnek, ahogy tervezték, és semmi nem vág. Az IYLAV-ban: AUTO GAIN és TRIM." },
  { "mixing", "Insert vagy send", "Insert: az effekt az egész sávot feldolgozza (EQ, kompresszor). Send: egy másolat megy egy közös effektre (zengető, delay)." },
  { "mixing", "Busz / csoport / mappa", "Egy sáv, amely többet összegyűjt (dob, gitárok, ének), hogy együtt dolgozd fel és szintezd őket. Az IYLAV-ban: mappa és GROUP buszok." },
  { "mixing", "VCA csoport", "Egy fader több sáv szintjét vezérli anélkül, hogy összekeverné a hangjukat." },
  { "mixing", "Panoráma / pan law", "A hangok elhelyezése balra–jobbra. A pan law adja meg, mennyit halkul a középre tett hang, hogy ne legyen hangosabb, mint oldalra panorámázva." },
  { "mixing", "Mono kompatibilitás", "A mixnek monóra összegezve is működnie kell (telefon, klub, rádió). Ellenőrizd a Monitor MONO gombjával; figyeld a korrelációmérőt." },
  { "mixing", "Korrelációmérő", "+1 = monószerű, 0 = nagyon széles, 0 alatt = fázisproblémák, amelyek monóban kioltódnak. Az IYLAV-ban: METERING > CORREL. a masteren." },
  { "mixing", "Referenciasáv", "Egy hasonló stílusú kész dal, amihez a mixedet hasonlítod – azonos hangerőre igazítva, hogy a hangosság ne csapjon be. Az IYLAV-ban: a referencia stúdió (REF A / REF B)." },
  { "mixing", "Automáció", "Időbeli változások – fader-mozgatás, némítás, effekt-küldés. Read / Write / Touch / Latch módok. Az IYLAV-ban: az automáció gomb minden sávon." },
  { "mixing", "Comping (take-összeállítás)", "Több felvett take-ből egyetlen legjobb összeállítása. Az IYLAV-ban: Playlists > Show all playlists, aztán húzz végig rajtuk." },
  { "mixing", "Késleltetés / PDC", "A pluginek által hozzáadott késés (look-ahead, FFT, túlmintavételezés). A REAPER lejátszáskor kiegyenlíti (PDC); felvételkor viszont késlelteti, amit hallasz. Az IYLAV-ban: a késleltetést okozó master pluginek felvétel közben offline-ba kerülnek." },
  { "mixing", "Stem", "Egy rész (dob, basszus, ének…) külön exportált almixe – masteringhez, remixhez, élő lejátszáshoz. Az IYLAV-ban: Delivery > Stems." },
  { "mixing", "Kérdés–felelet", "Egy frázisra egy másik hangszer felel (ének és gitár a bluesban, rezek a jazzben). A mixben: a felelet jöjjön fel, ahol a szólista pihen, és menjen le a dallam alatt." },
  { "mixing", "Élő / együttes felvétel", "A zenekar együtt játszik egy teremben. Az áthallás a hangzás része; a fő mikrofonpár és a terem adja a képet, a spot mikrofonok csak segítik." },

  -- MASTERING ÉS HANGOSSÁG
  { "mastering", "Mastering", "Az utolsó lépés: egy dal vagy album végső hangszíne, szintje és egysége, kiadásra készen." },
  { "mastering", "LUFS", "Loudness Units relative to Full Scale (ITU-R BS.1770): az érzékelt hangosság. Integrált = az egész dal, short-term = 3 s, momentary = 0,4 s." },
  { "mastering", "True peak (dBTP)", "A valódi csúcs a minták között, átalakítás után. A streamingszolgáltatók legfeljebb -1 dBTP-t kérnek." },
  { "mastering", "Hangerő-normalizálás", "A streamingszolgáltatók minden dalt azonos hangosságra állítanak (Spotify, YouTube kb. -14 LUFS, Apple Music -16 LUFS). Sokkal hangosabb master csak dinamikát veszít. Az IYLAV-ban: CALIBRATE." },
  { "mastering", "PLR / crest factor", "Csúcs–hangosság arány: mennyi helyük van a csúcsoknak az átlag felett. Nagyobb = dinamikusabb, ütősebb; nagyon kicsi = összenyomott." },
  { "mastering", "Dither", "Alacsony szintű zaj, amit a bitmélység csökkentésekor (pl. 16 bitre) adnak hozzá, hogy a halk lecsengések ne torzuljanak. Csak a legutolsó exportnál." },
  { "mastering", "Mintaközi csúcsok / kodek-tartalék", "Az MP3 / AAC átalakítás csúcsokat adhat hozzá; a -1 dBTP helyet hagy nekik." },
  { "mastering", "Közép / oldal (M/S)", "A közép (mid) és az oldalak (side) külön feldolgozása – pl. tisztább, mono mély és szélesebb magasak." },

  -- FELVÉTEL
  { "recording", "Mikrofontípusok", "Dinamikus: strapabíró, bírja a hangos forrásokat (gitárerősítő, pergő, élő ének). Kondenzátor: részletes, érzékeny (ének, akusztikus, overhead). Szalag: sima, sötét, nyolcas karakterisztika." },
  { "recording", "Iránykarakterisztika", "Merre figyel a mikrofon: vese (előre), nyolcas (előre és hátra), gömb (körbe)." },
  { "recording", "Közelhatás", "Minél közelebb van egy irányított mikrofon, annál több mélyet vesz fel – szándékosan meleg, véletlenül búgás." },
  { "recording", "DI (direkt bemenet)", "A hangszer közvetlenül a kimenetéről vétele (gitár, basszus, billentyű) nagy impedanciás (Hi-Z) bemeneten át – tiszta, és később újra lehet erősítőzni. Az IYLAV-ban: az AUTO GAIN állítja be a DI sávok helyes szintjét." },
  { "recording", "Erősítő-szimuláció / modellezés", "Erősítőket és hangfaldobozokat modellező szoftver (a saját erősítő-pluginodat a + PLUGIN menüből teszed fel). Helyes bemeneti szint kell neki – az IYLAV-ban: AUTO GAIN az IYLAV – Amp Input-tal." },
  { "recording", "Re-amping", "Egy felvett DI jel későbbi visszaküldése egy erősítőn vagy erősítőmodellen át, így a hangszín a keverésnél is választható." },
  { "recording", "Pufferméret", "A hangkártya-meghajtó blokkmérete. Kicsi (64–128 minta) = alacsony késés felvételhez, több CPU-terhelés. Nagy (512–1024) = biztonságos keveréshez." },
  { "recording", "Bemeneti monitorozás", "Felvétel közben a számítógépen át hallod magad. Alacsony késés kell hozzá; a hangkártya direkt monitorozásának nincs késése." },
  { "recording", "Punch-in / loop felvétel", "Punch-in: csak egy részt veszel fel újra. Loop felvétel: ugyanannak a résznek több take-je egymás után, későbbi összeállításhoz." },
  { "recording", "Klikk / beszámolás", "Metronóm és az ütemek a felvétel indulása előtt. Az IYLAV-ban: CLICK a transporton." },
  { "recording", "Áthallás", "Más hangszerek beszűrődése egy mikrofonba. Egy kevés természetes; a túl sok harcol az EQ-val és a fázissal." },
  { "recording", "Sztereó mikrofontechnikák", "XY: két vese egy pontban, 90°-ban, monóbiztos. ORTF: két vese 17 cm-re, 110°-ban, természetes szélesség. AB (távolra tett pár): két mikrofon 0,5–3 m-re, széles és levegős, kevésbé monóbiztos. Blumlein: két nyolcas 90°-ban keresztezve, sok terem. M/S: egy előre néző + egy nyolcas mikrofon, a szélesség utólag állítható." },
  { "recording", "Spot mikrofon", "Egy hangszer közeli mikrofonja, amely a fő sztereó párt segíti (jazz, akusztikus, zenekar). Halkan keverd be, és ha kell, igazítsd időben a fő párhoz." },
  { "recording", "Szalagmikrofon", "Mágneses térben feszülő vékony fémszalag: sima, sötét, természetes magasak, nyolcas karakterisztika. Rezeken, vonósokon, gitárerősítőn és teremhangon kedvelt. Érzékeny: régi típusokra nem szabad fantomtápot adni." },

  -- MIDI
  { "midi", "MIDI", "Zenei utasítások, nem hang: melyik hang, milyen erősen (velocity), mikor, és vezérlőmozgások. Egy hangszer-plugin alakítja hanggá." },
  { "midi", "Velocity (leütési erő)", "Milyen erősen szól egy hang (1–127). Általában a hangerőt és a fényességet szabja meg." },
  { "midi", "CC (folyamatos vezérlő)", "Vezérlőadat: CC1 modulációs kerék, CC7 hangerő, CC10 panoráma, CC11 expression, CC64 kitartó pedál. Az IYLAV-ban: Velocity & CC (arányos szerkesztés)." },
  { "midi", "Kvantálás", "A hangokat a rácsra igazítja. A 100 % robotos; az 50–80 % vagy a swing megtartja az érzést." },
  { "midi", "Lépésenkénti bevitel / step sequencer", "Hangok bevitele egyenként, valós idejű játék nélkül. Az IYLAV-ban: a step sequencer és a Chord keys a MIDI-szerkesztőben." },
  { "midi", "Akkordjelölés", "Az akkordok rövid nevei (Cm7, G/B, Dsus4). Az IYLAV-ban: az akkorddoboz mutatja a játszott vagy szerkesztett akkordot." },
}

G.INSTRUMENTS = {
  { "HOGYAN HASZNÁLD EZT A LAPOT", {
    "Kiindulópontok – mindig hallgasd meg és igazíts; minden felvétel más. Előbb a pop / rock hangszerek, aztán a jazz-, blues- és akusztikus hangszerek, végül a jazz, blues és akusztikus / folk keverés irányelvei.",
    "Egy tipikus csatorna sorrendje: HPF → EQ (vágások) → kompresszor → EQ (hangszín) → telítés → küldések (zengető / delay).",
    "Az IYLAV channel stripjében ez a sorrend: TAPE hely, FILTER, GATE, COMP, EQ, DE-ESS; egy modul címét húzva megváltoztathatod." } },
  { "LÁBDOB", cat = "drums", {
    "HPF 30–40 Hz (csak a dübörgés). Súly 50–70 Hz, dobozosság vágása 300–500 Hz, kattanás 3–5 kHz.",
    "Kompresszor: 4:1, attack 10–30 ms (átengedi a kattanást), release 80–120 ms.",
    "Kapu az áthallás ellen. Ha a basszussal harcol, sidechain-eld a basszust a lábdobra." } },
  { "PERGŐ", cat = "drums", {
    "HPF 80–100 Hz. Test 180–250 Hz, gyűrűzés: keresd meg és vágd keskenyen 600 Hz – 1 kHz között, csattanás 4–5 kHz.",
    "Kompresszor: FET stílus, 4:1, közepes attack. Transient shaper több vagy kevesebb csattanáshoz.",
    "Plate vagy room zengető küldésen; a 80-as évekhez kapuzott zengető." } },
  { "OVERHEAD / TEREM", cat = "drums", {
    "HPF 150–300 Hz (a lábdobnak és a tamoknak saját mikrofonja van). Az éles cintányérok megszelídítése 3–6 kHz, levegő 10 kHz felett.",
    "Teremmikrofonok: erős párhuzamos kompresszió a méretért. Ellenőrizd a fázist a pergő- és lábdobmikrofonhoz." } },
  { "BASSZUS", cat = "bass", {
    "HPF 30–40 Hz. Súly 60–100 Hz, morgás / tisztaság 700 Hz – 1,5 kHz, sár vágása 200–300 Hz.",
    "Optikai vagy FET kompresszor, 4:1, egyenletes szint. A telítés segít a kis hangszórókon.",
    "Maradjon mono és középen. Csinálj helyet a lábdobnak (EQ vagy sidechain)." } },
  { "ELEKTROMOS GITÁR", cat = "guitars", {
    "HPF 80–120 Hz (ritmusgitáron magasabb). Sár vágása 200–400 Hz, jelenlét 2–4 kHz, torzított gitáron LPF 8–12 kHz.",
    "A torzított gitár már eleve tömör – kevés vagy semmi kompresszió. Tiszta gitár: enyhe kompresszió.",
    "Duplán felvett ritmusgitárok teljesen balra / jobbra. Erősítőmodell bemenete: AUTO GAIN (-14 dBFS csúcs)." } },
  { "AKUSZTIKUS GITÁR", cat = "guitars", {
    "HPF 80–100 Hz. Búgás vágása 150–250 Hz, csillogás 8–12 kHz.",
    "Optikai kompresszor, 2:1–3:1, finoman. Room vagy plate zengető." } },
  { "FŐÉNEK", cat = "vocals", {
    "HPF 80–100 Hz. Sár vágása 200–400 Hz, jelenlét 2–5 kHz, levegő 10–14 kHz. De-esser 5–8 kHz.",
    "Két kompresszor sorban: FET a csúcsokra, optikai a sima szintre. Vagy automáció / Vocal Auto-Level.",
    "Plate zengető + tempós delay küldésen; maradjon elég száraz, hogy elöl legyen." } },
  { "VOKÁL", cat = "vocals", {
    "Magasabb HPF, mint a főéneken (150–200 Hz), kevesebb jelenlét, hogy a főének maradjon elöl.",
    "Erősebb kompresszió, szélesebb panoráma, több zengetés. Fogd össze őket egy buszon." } },
  { "ZONGORA / BILLENTYŰK", cat = "keys", {
    "HPF 40–80 Hz a szólamtól függően. Sár vágása 200–400 Hz, jelenlét 2–5 kHz.",
    "Enyhe kompresszió. Hall vagy chamber zengető." } },
  { "SZINTI PAD", cat = "keys", {
    "Bőkezű HPF (150–300 Hz) – a pad teret tölt, nem a mélyet. LPF, hogy hátrébb kerüljön.",
    "Széles sztereó, hosszú zengetés vagy semmi (a legtöbb padnak van saját). Sidechain a lábdobra a mozgásért." } },
  { "SZINTI BASSZUS", cat = "bass", {
    "Úgy kezeld, mint a basszust: mono mély, ellenőrizd a lábdobhoz, telítés a kis hangszórókhoz." } },
  { "REZEK / SZAXOFON", cat = "winds", {
    "HPF 80–150 Hz. Ha kell, az élesség vágása 2–4 kHz. Optikai kompresszió, room vagy plate zengető." } },
  -- JAZZ, BLUES ÉS AKUSZTIKUS HANGSZEREK
  { "NAGYBŐGŐ", cat = "bass", {
    "Felvétel: egy mikrofon 15–30 cm-re az f-lyuk vagy a láb elé (nem az f-lyukba – búg) plusz a hangszedő; keverd őket, és ellenőrizd a fázist köztük.",
    "HPF 35–40 Hz. Búgás vágása 100–200 Hz, fa- és ujjhang 700 Hz – 1,5 kHz, húrcsattanás 2–4 kHz. Ne vágd olyan vékonyra, mint egy elektromos basszust.",
    "Optikai kompresszor, 3:1, 2–4 dB – maradjon meg a hangok természetes dagadása. Mono, középen, nagyon kevés zengetés." } },
  { "JAZZ DOBFELSZERELÉS", cat = "drums", {
    "A dob egyetlen hangszer: a hangot az overheadekből (vagy egy, a dob előtti sztereó párból) építsd fel, a lábdob- és pergőmikrofon csak segít.",
    "Overhead: alacsony HPF (60–80 Hz), a ride és a cintányérok maradjanak természetesek – a ride viszi az időt. Kevés vagy semmi kapu, nincs erős kompresszió.",
    "Lábdob: magasabbra hangolt, nyitott, zengő – kevesebb mély kattanás, mint rockban. Pergő: őrizd meg a ghost note-okat; enyhe room vagy plate zengető." } },
  { "SEPRŰ", cat = "drums", {
    "A hang a söprés, nem az ütés: a 4–10 kHz maradjon nyitva, az overheadeken ne legyen de-esser vagy kemény limiter.",
    "Ne tegyél transient shapert vagy kaput a pergőre – levágná a söpréseket. Ha elvesznek, emeld kicsit a pergőmikrofont." } },
  { "RIDE CINTÁNYÉR", cat = "drums", {
    "A jazz időtartója. Csak az éles gyűrűzést szelídítsd (keskeny vágás 3–6 kHz); a „ping” és a zúgás maradjon meg.",
    "Ha túl halk, egy spot mikrofon alatta vagy felette, halkan bekeverve. Panorámázd oda, ahol a dobon ül." } },
  { "JAZZ (ARCHTOP) GITÁR", cat = "guitars", {
    "Mikrofonozd az erősítőt (dinamikus vagy szalagmikrofon, 10–20 cm) és / vagy a gitár testét; a klasszikus hang meleg és kerek, nem fényes.",
    "HPF 70–90 Hz. Búgás vágása 200 Hz körül, finom jelenlét 1,5–3 kHz, LPF 8–10 kHz körül a sötét, kerek hangért.",
    "Enyhe kompresszió (optikai, 2:1). Kis room vagy plate; szalagos visszhang csak, ha a stílus része." } },
  { "ZONGORA (JAZZ / AKUSZTIKUS)", cat = "keys", {
    "Felvétel: egy sztereó pár belül (mély és magas húrok) vagy a fedél előtt; ellenőrizd a mono kompatibilitást.",
    "HPF 30–40 Hz (csak a dübörgés – a bal kéznek kell a mély). Dobozosság vágása 300–600 Hz, finom tisztaság 3–5 kHz.",
    "Nagyon enyhe vagy semmi kompresszió; a jazzzongora a dinamikából él. Természetes room vagy hall; panorámázd úgy, ahogy a zongorista hallja, vagy ahogy a közönség látja – a dobbal következetesen." } },
  { "HAMMOND ORGONA ÉS LESLIE", cat = "keys", {
    "A Leslie hangszóró forog: a kürt (fent) és a dob (lent) külön mikrofont kap – a kürt sztereóban (két mikrofon balra és jobbra), a dob egy mikrofonnal.",
    "HPF 40–60 Hz. A 250 Hz körüli alsó közép viszi a testet; overdrive-os hangon szelídítsd az élességet 2–4 kHz-en.",
    "A kürtmikrofonokat panorámázd szélesre, a dobot középre. Kevés kompresszió – a regiszterek (drawbar) és a hangerőpedál a dinamika." } },
  { "RHODES / WURLITZER (ELEKTROMOS ZONGORA)", cat = "keys", {
    "DI és / vagy erősítőmikrofon. HPF 50–70 Hz, meleg 150–300 Hz, „ugatás” 1–2 kHz, harangszerű csengés 3–5 kHz.",
    "Enyhe kompresszió; a tremolo (auto-pan) a hang része. Chorus vagy kis room lágyan tartja." } },
  { "VIBRAFON", cat = "keys", {
    "Egy sztereó pár a lapok felett (40–60 cm). HPF 100–150 Hz. Figyelj a verők 2–4 kHz-es megütésére.",
    "Nincs vagy nagyon enyhe kompresszió – a motor vibratója és a pedálos kitartás a hang. Természetes terem." } },
  { "TROMBITA / SZÁRNYKÜRT", cat = "winds", {
    "Szalag- vagy dinamikus mikrofon, 30–60 cm, kicsit a tölcsér tengelyén kívül (egyenesen a tölcsérbe = éles). Harmon szordínóval közelebb.",
    "HPF 100–150 Hz. Ha kell, élesség vágása 2–4 kHz, meleg 200–400 Hz. A szárnykürt sötétebb – kevesebb vágás.",
    "Optikai kompresszor 2:1–3:1, 2–4 dB. Plate vagy room zengető; a jazzszólók elég szárazak és közeliek maradnak." } },
  { "HARSONA", cat = "winds", {
    "Szalag- vagy nagymembrános mikrofon, 50–100 cm. HPF 70–90 Hz – van valódi mélye.",
    "Vágás 250–400 Hz-en, ha a fúvósszekcióban vastag lesz; jelenlét 1–2 kHz. Enyhe optikai kompresszió." } },
  { "SZAXOFON (JAZZ)", cat = "winds", {
    "A mikrofont a tölcsér és a billentyűk közé irányítsd (30–50 cm) – a tölcsér egyedül tülkölő és éles.",
    "Tenor: HPF 80–100 Hz; alt / szoprán: 120–150 Hz. Tülkölés 1 kHz körül, élesség 2,5–4 kHz.",
    "Optikai kompresszió, 2–4 dB. Plate vagy hall; egy balladás szaxofon hosszabb zengetést is elbír." } },
  { "KLARINÉT", cat = "winds", {
    "A hang a hanglyukakból jön, nem csak a tölcsérből: elölről mikrofonozd, 50–100 cm-ről.",
    "HPF 100–150 Hz. Nagyon finom EQ – lágy, kerek hangszer. Enyhe kompresszió, természetes terem." } },
  { "BLUES SZÁJHARMONIKA", cat = "winds", {
    "Két hang: akusztikus (mikrofon az összezárt tenyér előtt) vagy „erősítős” – egy bullet mikrofon egy kis, túlvezérelt erősítőbe, majd az erősítőt mikrofonozod.",
    "HPF 150–200 Hz. A szúrós 2–3 kHz vágása; erősítős hangnál középkiemelés 1 kHz körül és LPF 6–8 kHz-en.",
    "FET kompresszió a harapásért; rövid slapback delay vagy kis rugós zengető." } },
  { "BLUES ELEKTROMOS GITÁR", cat = "guitars", {
    "Kis csöves erősítő a torzítás határán: a dinamika a játékos kezéből jön – csak enyhén tömöríts.",
    "HPF 80–100 Hz, sár vágása 200–300 Hz, középharapás 800 Hz – 2 kHz, LPF 8–10 kHz.",
    "Rugós zengető vagy rövid slapback (80–140 ms). Az IYLAV-ban: a saját erősítő-pluginod és az AUTO GAIN." } },
  { "SLIDE / REZONÁTOROS GITÁR", cat = "guitars", {
    "Rezonátoros (fém kónuszos) gitár: mikrofon a kónusz előtt, 15–30 cm. Középen hangos – a 800 Hz – 1,5 kHz-et finoman vágd.",
    "HPF 80–100 Hz. A slide nyikorgását 3–5 kHz körül keskeny, dinamikus vágással (dinamikus EQ) szelídítsd, ne statikusan." } },
  { "BENDZSÓ", cat = "guitars", {
    "A bőrt a közepén kívül mikrofonozd (15–30 cm); a közepe nagyon fényes. HPF 100–150 Hz.",
    "Ha kell, a pengő 2–4 kHz vágása; meleg 200–400 Hz. Transient shaper lágyíthatja a megütést. Kevés zengetés." } },
  { "MANDOLIN", cat = "guitars", {
    "Mikrofon a 12. bundnál / a nyak és test találkozásánál, 20–30 cm. HPF 120–200 Hz – szinte nincs mélye.",
    "Test 300–600 Hz, csillogás 5–10 kHz. Enyhe kompresszió, kis terem." } },
  { "HEGEDŰ", cat = "strings", {
    "Mikrofon a hangszer felett (50–100 cm, a lábra / f-lyukakra irányítva) – a hang felfelé sugárzik. A hangszedő egyedül vékony és orrhangos.",
    "HPF 150–200 Hz. Élesség vágása 2,5–4 kHz, orrhang 1 kHz; levegő 10–12 kHz. A szalagmikrofon lágyítja a vonózajt.",
    "Optikai kompresszió 2:1, finoman. Hall vagy room – a vonósok szeretik a teret." } },
  { "CSELLÓ", cat = "strings", {
    "Mikrofon 50–100 cm-re elöl, a láb / f-lyukak felé. HPF 50–60 Hz.",
    "Test 150–300 Hz, dobozosság vágása 400–600 Hz, vonó és jelenlét 2–4 kHz. Enyhe kompresszió, természetes room vagy hall." } },
  { "UKULELE", cat = "guitars", {
    "Mikrofon a 12. bundnál, 15–25 cm. HPF 150–200 Hz. Test 300–500 Hz, csillogás 8–10 kHz.",
    "Enyhe kompresszió; könnyen a helyére ül – általában több szint kell, mint EQ." } },
  { "HARMONIKA (TANGÓHARMONIKA)", cat = "keys", {
    "Két oldal: dallam (jobb kéz, billentyűs oldal) és basszus (bal kéz) – mindkettőre egy mikrofon, 20–40 cm, kicsit széttolva panorámában.",
    "HPF 60–80 Hz. Figyelj az 1–3 kHz-es nyelvsípokra és a fújtatózajra. Enyhe kompresszió, room zengető." } },
  { "CAJÓN / KÉZI ÜTŐSÖK", cat = "drums", {
    "Cajón: egy mikrofon a hanglyuknál (mély), egy elöl (csattanás). Úgy kezeld, mint egy kis lábdobot + pergőt.",
    "Shaker, csörgődob: HPF 300–500 Hz, szelídítés 3–6 kHz, panoráma oldalra; halkan ül a legjobban a mixben." } },
  -- MŰFAJI ÚTMUTATÓK
  { "JAZZ KEVERÉS – IRÁNYELVEK", cat = "genres", {
    "Cél: a zenészek hangja egy teremben, mintha a zenekar előtt ülnél. Először fülre és faderrel egyensúlyozz; a feldolgozás csak a második.",
    "A dinamika maga a zene: kevés kompresszió, nincs kemény limitálás. Halkabb master (az integrált -16 és -18 LUFS között gyakori), hadd lélegezzenek a szólók.",
    "Panoráma, mint a színpadon: a dob a dobos vagy a közönség nézőpontjából (válassz egyet, és tartsd), a basszus és a szólista középen vagy közel hozzá, a zongora és a gitár oldalt.",
    "A basszus az alap: a nagybőgő tisztán hallható, legalább olyan hangos, mint a lábdob. A ride és a basszus együtt viszi az időt.",
    "Egy közös room vagy hall zengető az egész zenekarnak, hogy mindenki ugyanabban a térben üljön; a szólók kicsit szárazabbak és közelebbiek.",
    "Az áthallás a mikrofonok között természetes – használd, ne kapuzd ki; ellenőrizd a fő pár fázisát a spot mikrofonokhoz." } },
  { "BLUES KEVERÉS – IRÁNYELVEK", cat = "genres", {
    "Cél: nyers, meleg, élő energia. Az ének, a gitár (vagy a szájharmonika) és a groove a történet.",
    "A gitár és az ének felel egymásnak (kérdés–felelet): automatizáld úgy, hogy a betét feljön, amikor az énekes pihen, és lemegy a dallam alatt.",
    "Meleg közép, nem feltupírozott magas: a telítés és a szalag (TAPE a buszokon) illik a stílushoz. Mérsékelt kompresszió a mixbuszon (1–3 dB).",
    "A rugós zengető, a plate és a rövid slapback a klasszikus terek. A basszus és a lábdob legyen összezárva; a shuffle érzés maradjon laza – ne kvantálj túl.",
    "Hangosság: mérsékelt (kb. -12 és -14 LUFS között); a szólók dinamikája maradjon meg." } },
  { "AKUSZTIKUS / FOLK KEVERÉS – IRÁNYELVEK", cat = "genres", {
    "Cél: természetes és bensőséges – a hallgató hallja a fát, az ujjakat és a levegővételt. Minimális feldolgozás; a munka nagy részét a jó mikrofonelhelyezés végzi.",
    "A sztereó mikrofonozás (XY, ORTF vagy AB pár) gitáron vagy zongorán effekt nélkül ad szélességet; ellenőrizd monóban.",
    "HPF mindenen, aminek nincs valódi mélye (mandolin, hegedű, bendzsó, ének), hogy a gitárnak és a basszusnak legyen helye.",
    "Finom optikai kompresszió (2–3 dB), az éneken kicsit több. Kis room vagy hall – közös tér minden hangszernek.",
    "A hasonló hangfekvésű hangszereket (gitár, mandolin, bendzsó, hegedű) panorámával és kis EQ-vágásokkal válaszd szét, ne emelésekkel.",
    "Hangosság: dinamikus (kb. -14 és -16 LUFS között); ne nyomd össze a halk verzéket." } },
  { "MIX BUSZ / MASTER", cat = "mixbus", {
    "Buszkompresszor: 2:1–4:1, lassú attack, auto release, 1–3 dB szintcsökkentés (összefogás).",
    "Finom EQ, opcionálisan szalag. A limiter az utolsó, utána CALIBRATE a streaming-célra (-14 LUFS, -1 dBTP)." } },
}

return G
