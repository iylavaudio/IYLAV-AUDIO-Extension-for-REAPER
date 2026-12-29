-- info_lib_hu.lua  –  az INFO ablak magyar szövegei (csak ha a felhasználó a magyart választotta, lang_lib).
-- A NÉVJEGY és az ONLINE lap teljesen magyar; a TECHNOLOGY / THIRD PARTY részletsorai és a külső licencek szövege
-- szándékosan angol marad (szerzők, licencnevek, pontos jogi szöveg) – ezeket az info_lib.lua tartja karban.
-- FONTOS: ha az info_lib.lua ABOUT vagy ONLINE lapja változik, ezt is frissíteni kell ugyanabban a kiadásban.
return function(I)
  local P = {}
  for _, pg in ipairs(I.PAGES) do P[pg[1]] = pg end
  local TITLES = { ABOUT = "NÉVJEGY", TECHNOLOGY = "TECHNOLÓGIA", ["THIRD PARTY"] = "KÜLSŐ RÉSZEK", ONLINE = "ONLINE", LICENSE = "LICENC" }
  local HEAD = {
    ["Files"] = "Fájlok", ["Built with"] = "Amivel készült", ["Methods used by the functions"] = "A funkciók mögötti módszerek",
    ["Included in the package, or downloaded on click"] = "A csomagban, vagy kattintásra letöltve", ["Ideas and methods re-implemented in our own code"] = "Saját kódban újraírt ötletek és módszerek",
    ["Used, not included"] = "Használt, de nem a csomag része",
  }
  if P.LICENSE and I.licence_page then P.LICENSE[2] = I.licence_page(true) end
  if P.ABOUT then P.ABOUT[2] = {
    { "h", "IYLAV AUDIO – Extension for REAPER" },
    "Keverőpult, mastering lánc, referencia-stúdió és eszközkészlet, amely a REAPER-en belül fut (macOS).",
    "Minden egy csomagban van: semmilyen más REAPER-bővítményt, scriptet vagy plugint nem kell telepíteni.",
    "Az első telepítéskor megkérdezi, beállíthatja-e a REAPER-t; a saját beállításaidat előbb elmenti, és visszaállíthatók (Restore my REAPER settings.command).",
    "Licenc: IYLAV AUDIO végfelhasználói licenc, ingyenes (LICENC lap). A külső részek megtartják a saját licencüket (KÜLSŐ RÉSZEK lap);",
    "a Console Modern téma (a Cockos REAPER Default 7.0 témájára épül) a GNU LGPL v2.1 vagy újabb alatt marad.",
    "A keverési presetek csak műfajt és keverési megközelítést viselnek a nevükben – előadó- vagy mérnöknevet nem.",
    "A terméknevek a tulajdonosaik védjegyei.",
    "A REAPER a Cockos Incorporated bejegyzett védjegye. Az IYLAV független projekt, a Cockos nem áll mögötte és nem támogatja.",
    { "h", "Fájlok" },
    "Program: REAPER erőforrás-mappa / Scripts/Console.  A te adataid: ~/Reaper/Console (presetek, bankok, naplók, kérések).",
    "Teljes közlemények: Scripts/Console/THIRD_PARTY_NOTICES.txt.  Licencszöveg: a csomag LICENSE fájlja.",
    "A technológiai részletek és a licencek az eredeti angol szövegükkel szerepelnek a többi lapon (a pontosság miatt).",
  } end
  if P.ONLINE then P.ONLINE[2] = {
    { "h", "Mi megy az internetre – és mikor" },
    { "net", "ONLINE", "FRISSÍTÉS – a REAPER indulása után 5 másodperccel (ha az 'Új verziók automatikus keresése' be van kapcsolva): az IYLAV nyilvános GitHub-repójából (raw.githubusercontent.com) kulcs nélkül kiolvassa a legújabb verziószámot és a változásokat. Ha ott még nincs kiadás, valamint a kiadások jóváhagyójának Macén a privát műhelyrepót kérdezi, az olvasókulccsal, ha van megadva. Frissítés telepítésekor a csomag a GitHubról töltődik le (codeload.github.com). Internetkapcsolat nélkül nem próbálkozik: egy üzenet (legfeljebb naponta egyszer), aztán 5 percenként csendes ellenőrzés." },
    { "net", "ONLINE", "REAPER-VERZIÓ ELLENŐRZÉS – naponta egyszer, a REAPER indulása után 30 másodperccel: elolvassa a reaper.fm nyilvános letöltési oldalát (a legújabb verziószámot) és a GitHubról az IYLAV-val már ellenőrzött REAPER-verziók listáját. Semmit nem küld. Az új REAPER-t bejelenti, de csak az ellenőrzés után ajánlja." },
    { "net", "KATTINTÁSRA", "REAPER-FRISSÍTÉS – Console menü > Updates > Install REAPER … now (csak az IYLAV-val ellenőrzött verzió): letölti a hivatalos macOS telepítőt a reaper.fm-ről (www.reaper.fm/files/<fő>.x/reaper<verzió>_universal.dmg – sima letöltés, semmit nem küld), a REAPER kilép, az új REAPER.app a régi helyére kerül (ha bármi hiba van, a régi marad), és a REAPER újra elindul (reaper_update.sh, hdiutil, ditto; napló: ~/Reaper/Console/reaper_update.log)." },
    { "net", "ON CLICK", "LETÖLTÉSEK (Console jobb klikk > Letöltések…; az első telepítés után egyszer magától megnyílik) – egy ablakban a hangminták, a REAPER kézikönyv és a sávszétválasztó modell (lásd lejjebb), valamint az IYLAV AUDIO – Amp Suite: csak az töltődik le, amit kijelölsz, és csak a LETÖLTÉS gomb után. Amp Suite: az api.github.com megmondja a legújabb verziót, a telepítő az IYLAV nyilvános GitHub-repójából jön, kulcs nélkül. Csak akkor nyílik meg, ha az IYLAV Apple Developer ID-jával van aláírva, és a macOS is elfogadja; a telepítést te végzed el a macOS telepítőjében. Semmit nem küld." },
    { "net", "ON CLICK", "DRUM SAMPLER KITEK – kitenként egyszer, amikor az IYLAV – Drum Sampler DOWNLOAD KIT gombját megnyomod (vagy a \"IYLAV - Drum Sampler\" akcióval), és igent mondasz: a DRS Kit (kb. 450 MB) az IYLAV nyilvános GitHub-repójának \"drumkit\" ágáról jön, kulcs nélkül (SHA-256 ellenőrzi; ha ott nem olvasható, a privát repóból, az olvasókulccsal, ha van megadva), és a REAPER/Data/TheFlow mappába kerül. Utána a sampler internet nélkül működik." },
    { "net", "ON CLICK", "SMDRUMS (Drum Sampler) – az IYLAV semmit nem tölt le: az IMPORT KIT csak megnyitja a szerzők REAPER-fórumos témáját a böngésződben, ha ezt választod (forum.cockos.com, semmit nem küld); a mintákat te töltöd le, és a Console a lemezedről másolja be őket a REAPER/Data/TheFlow/SMDrums mappába." },
    { "net", "ON CLICK", "KEYS MINTÁK – egyszer, amikor az IYLAV – Keys DOWNLOAD gombját megnyomod (vagy az akciójával), és igent mondasz: a zongora és az e-zongora mintái együtt, kb. 135 MB (az orgona és a clav nem kér letöltést) – ugyanennek a repónak a \"keys\" ágáról jönnek, ugyanígy, és a REAPER/Data/TheFlow mappába kerülnek. Utána internet nélkül működnek." },
    { "net", "ON CLICK", "BASS MINTÁK – hangszerenként egyszer, amikor az IYLAV – Bass DOWNLOAD gombját megnyomod (vagy basszussávot adsz hozzá), és igent mondasz: a DARK kb. 81 MB, a GROWL kb. 49 MB ugyanennek a repónak a \"bass\" és \"bass-growl2\" ágáról, ugyanígy, a REAPER/Data/TheFlow mappába. Utána internet nélkül működik." },
    { "net", "ON CLICK", "HIBAJELENTÉS – csak ha a Console jobb klikk > Hiba jelentése… pontot (vagy az akciót) választod, és jóváhagyod: az IYLAV a saját levelezőprogramodban megnyit egy e-mailt a support@iylavaudio.com címre, a szövegeddel, az IYLAV / REAPER / macOS verziójával és az önellenőrzés eredményével. Az IYLAV naplóinak utolsó sorai (a home mappa útvonalai és az e-mail-címek nélkül) és, csak ha készítesz, egy képernyőkép egy mappába kerül az asztalodon, hogy csatolhasd. Az IYLAV maga semmit nem küld: a levél akkor megy el, amikor megnyomod a Küldést, és a címedet feladóként látjuk." },
    { "net", "ON CLICK", "SÁVSZÉTVÁLASZTÓ MODELL – a sávszétválasztás (vagy az akkordfelismerés stem módja) első használatakor az IYLAV licencfigyelmeztetést mutat; ha elfogadod, a modell eredeti fájlja (55 MB) egyszer letöltődik a szerző oldaláról (huggingface.co), kulcs nélkül. Semmit nem küld; utána offline működik. A modell nem az IYLAV része." },
    { "net", "ON CLICK", "DALBÓL (MIX PRESETS) – a + APPLE MUSIC… az Apple Zene appjában, a + YOUTUBE… a böngésződben nyit keresést. Csak a beírt előadó és dalcím megy el, az Apple-nek vagy a YouTube-nak. Az IYLAV a gépeden méri a dalt, miközben te lejátszod: hangot nem rögzít, az előadót és a címet nem menti el." },
    { "net", "ON CLICK", "REAPER KÉZIKÖNYV – csak ha az IYLAV Agent REAPER KÉZIKÖNYV fülén megnyomod a LETÖLTÉS (vagy az Új kiadás keresése) gombot: a reaper.fm/manual.php oldalról kiolvassa a legújabb kiadást, és letölti a REAPER User Guide-ot (kb. 29 MB, © Geoffrey Francis, nem része az IYLAV-nak) a REAPER erőforrásmappájába, a Data/TheFlow/Manual mappába. Semmit nem küld; a keresés és az olvasás offline." },
    { "net", "ON CLICK", "WIKIPÉDIA – minden Education-kártya Wikipedia gombja a böngésződben megnyitja az en.wikipedia.org-ot az adott névre / eredeti készülékre keresve. Csak a keresett szó megy a Wikipédiának." },
    { "net", "ON CLICK", "A SEGÉDPROGRAMOK ALÁÍRÁSA – csak annak a Macén, aki az IYLAV kiadásait jóváhagyja (Console menü > A segédprogramok aláírása): a két segédprogram felkerül az Apple ellenőrző szolgáltatásához, a codesign pedig időbélyeget kér az Apple szerverétől. A projektjeidből semmi nem megy ki; más felhasználó nem látja ezt a menüpontot." },
    { "net", "ON CLICK", "Az INFO ablak linkjei csak kattintásra nyitják meg a böngésződet." },
    { "net", "OFFLINE", "Minden más internet nélkül működik: keverő, presetek, mérők, referencia-stúdió, Console Listener, akkorddoboz, step sequencer, Guitar to MIDI és Keys (a minták letöltése után), rács, trainer, projektek, Audio → MIDI, sávszétválasztás és akkordfelismerés, sávelnevezés a hang alapján (a stem-modell egyszer töltődik le, lásd fent)." },
    { "h", "Mit küld" },
    "GitHub olvasókulcsot csak akkor, ha megadtál egyet (a macOS Kulcskarikában tárolva), és csak a privát repónak. Projekt, hang, pluginlista vagy személyes adat nem hagyja el a Macet a Console-on keresztül.",
    "Mint minden internetkapcsolatnál, az elért oldal (GitHub, reaper.fm, Hugging Face, Apple, YouTube, Wikipédia) látja az IP-címedet.",
    "A presetkérések a ~/Reaper/Console mappába íródnak. Az IYLAV sehová sem küldi el őket; az új presetek frissítéssel érkeznek.",
    "Kikapcsolás: Console jobb klikk > Frissítés > Új verziók automatikus keresése.",
  } end
  for _, pg in ipairs(I.PAGES) do
    for _, it in ipairs(pg[2]) do
      if type(it) == "table" and it[1] == "h" and HEAD[it[2]] then it[2] = HEAD[it[2]] end
    end
  end
  for _, pg in ipairs(I.PAGES) do pg[1] = TITLES[pg[1]] or pg[1] end
end
