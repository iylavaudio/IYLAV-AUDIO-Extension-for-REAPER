<p align="center"><img src="images/icon.png" width="120" alt=""></p>
<h1 align="center">IYLAV AUDIO – Extension for REAPER</h1>
<p align="center"><b>Keverőpult, mastering-lánc, referencia-stúdió és egy kis zenekar a REAPER-ben.</b><br>Ingyenes. Csak Apple Silicon Macre (M1 vagy újabb).</p>
<p align="center">
<a href="https://github.com/iylavaudio/IYLAV-AUDIO-Extension-for-REAPER/releases/latest"><b>Letöltés</b></a> ·
<a href="docs/IYLAV_Extension_Felhasznaloi_utmutato_HU.pdf">Felhasználói útmutató (PDF)</a> ·
<a href="docs/IYLAV_Extension_Kepessegek_HU.pdf">Minden képesség (PDF)</a> ·
<a href="README.md">English</a>
</p>

![A Console: csatornák, buszok és faderek egy ablakban](images/console.jpg)

## Mi ez?

A REAPER szinte mindent tud, de sok minden menükben, műveletlistákban és külön pluginablakokban van. Ez a bővítmény egyetlen felületre teszi a felvétel, a keverés és a mastering mindennapi munkáját, és úgy működik, mint egy keverőpult.

Megnyitsz egy projektet, és minden sávnak már megvan a csatornája. Elforgatsz egy gombot, és mögötte a REAPER saját ReaEQ, ReaComp vagy ReaGate pluginja dolgozik. A projektjeid rendes REAPER-projektek maradnak, és a saját pluginjaidnak is megvan a helyük a pulton.

Egy gitáros készíti, aki REAPER-ben vesz fel és kever, azoknak, akik inkább zenélnének, mint hogy szoftvert állítgassanak.

## A keverőpult

<img src="images/strips.jpg" width="62%" alt="Négy csatorna"> <img src="images/master.jpg" width="25%" alt="A master csatorna">

- **Csatorna minden sávon:** szűrők, de-esser, kompresszor sidechainnel, gate, 4 sávos EQ, hat aux send, panoráma és fader. Kezdetben minden ki van kapcsolva.
- **Csoport-, reverb- és delay-buszok,** amelyek az első használatkor jönnek létre. A mappák saját kompresszoros csoportbuszként működnek.
- **Master csatorna** EQ-val, buszkompresszorral, multibanddel, limiterrel és hangosságmérőkkel. Kiválasztod a célt (Spotify, Apple Music vagy YouTube), és a **CALIBRATE** beállítja a szintet.
- **Mix presetek** műfaj és keverési stílus szerint, kiindulásnak az egész projekthez.
- **Minden mozdulat visszavonható,** és minden kezelőhöz magyarázatot kapsz, ha rámutatsz.

Minden modul nagyítható ablakban nyílik, az összes paraméterével, a görbe mögött pedig fut a jel:

![A kompresszor ablaka](images/compressor.jpg)

## Hasonlítsd a mixedet ismert dalokhoz

![A referencia-stúdió](images/reference.jpg)

- **Két referenciát** tölthetsz be fájlból, YouTube-ról vagy az Apple Musicból, és azonos hangerőn válthatsz köztük és a saját mixed között.
- Egymás mellett látod a hangosságot, a dinamikát, a sztereó szélességet és a spektrumot.
- A **Mix Advisor** megméri a mixedet, és szól, ha valami kilóg: elfedett hangszer, énekszint, technikai hiba. A legtöbb javaslatnak van **APPLY** gombja. A saját Maceden, mérésekkel és szabályokkal dolgozik, és semmit nem tölt fel.
- Az **Analyzer** mélyebbre megy: hangosság, spektrum, sztereó kép, torzítás és dinamika, akár négy csatorna összehasonlításával.

![Az Analyzer](images/analyzer.jpg)

## Zenekar az ötleteidhez

<img src="images/drums.jpg" width="49%" alt="Drum Sampler"> <img src="images/keys.jpg" width="49%" alt="Keys">

![Bass](images/bass.jpg)

- **Drum Sampler:** természetes hangú akusztikus dob 13 mikrofonnal, egy sztereó sávon vagy mikrofononként külön sávon.
- **Keys:** zongora, elektromos zongora, orgona és clav.
- **Bass:** két mintavételezett basszusgitár, csúszásokkal, hammer-onnal és szellemhangokkal.
- **1150 dobgroove,** élő dobosok játékából.
- **Backing Track:** zenekar, amely a te hangnemedben játszik, és követi az akkordjaidat. Játssz el pár ütemet, és megtalálja a tempót, az akkordokat és a lüktetést, majd ezekből építi fel a kíséretet.

A hangok külön, ingyenesen tölthetők le. A telepítés után egy ablakban választod ki őket.

## Mindennapi eszközök

- **Hangból MIDI, akkordfelismerés és sávszétválasztás,** a saját Maceden számolva
- **Hangnem, tempó és ütemmutató felismerése,** ha szeretnéd, a projektbe is beírja
- **Fázisigazítás** és **ének automatikus szintezése**
- **Gitárból basszus:** a gitáron feljátszott basszus egy gombnyomásra egy oktávval mélyebben szól
- **Trainer:** ismétli a szakaszt, és lépésenként gyorsít
- **Export:** a mix vagy a stemek egy gombbal
- **IYLAV Agent:** beírod, mit szeretnél csinálni, és megmutatja, hol találod

![A gyakorló](images/trainer.jpg)

## Telepítés

**Apple Silicon Mac** (M1 vagy újabb), **macOS 14.2 vagy újabb** és **REAPER 7** kell hozzá (a 6-os is működik). Intel Macen, Windowson és Linuxon nem működik.

1. **[Töltsd le](https://github.com/iylavaudio/IYLAV-AUDIO-Extension-for-REAPER/releases/latest)** a ZIP-et, csomagold ki, és lépj ki a REAPER-ből.
2. Kattints duplán az **Install IYLAV AUDIO Extension.command** fájlra. Ha a macOS letiltja: Rendszerbeállítások > Adatvédelem és biztonság > **Megnyitás mindenképp**.
3. Válaszd ki, beállíthatja-e az IYLAV a REAPER-t (eszköztár, színek, néhány gyorsbillentyű), vagy maradnak a saját beállításaid.
4. Indítsd el a REAPER-t, és a **Letöltések** ablakban válaszd ki a hangokat.

A REAPER beállításait előbb elmenti. Ha meggondolod magad, a **Restore my REAPER settings.command** visszateszi őket. A későbbi verziók a REAPER-en belül települnek, és csak a fejlesztő által aláírt csomagot fogadja el.

## Jó tudni

- **Ingyenes,** fizetett zenei munkára is. Nem adható el, és nem adható tovább más termék részeként. A teljes szöveg: [LICENSE](LICENSE).
- **A licenc zárt,** de a scripteket a saját Maceden, saját használatra módosíthatod. A más szerzőktől származó részek a saját licencük alatt maradnak, a listájuk a `Console/THIRD_PARTY_NOTICES.txt` fájlban és az INFO ablakban van.
- **A projektjeidből semmit nem küld el.** Hogy mi megy az internetre és mikor, azt az INFO > ONLINE lap sorolja fel.
- **Nem utánoz híres hardvereket.** Erősítő- vagy szalaghangzáshoz használd a kedvenc pluginjaidat. A saját gitárerősítőnk, az [IYLAV AUDIO – Amp Suite](https://github.com/iylavaudio/IYLAV-AUDIO-Amp-Suite) szintén ingyenes.
- **Ez az 1.0-s verzió.** Eddig kevés Macen próbáltuk ki, ezért minden visszajelzés számít.

## Kérdés, hiba

Írj a **support@iylavaudio.com** címre, magyarul vagy angolul. A programban: jobb klikk a Console-on > **Hiba jelentése…**, ez előkészíti a levelet.

---

<sub>Az IYLAV AUDIO független projekt. A REAPER a Cockos Incorporated bejegyzett védjegye; a Cockos nem áll a projekt mögött, és nem támogatja. A többi terméknév a tulajdonosaié.</sub>
