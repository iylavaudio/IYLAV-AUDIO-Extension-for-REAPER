<p align="center"><img src="images/icon.png" width="120" alt=""></p>
<h1 align="center">IYLAV AUDIO – Extension for REAPER</h1>
<p align="center"><b>A mixing console, a mastering chain, a reference studio and a small band, inside REAPER.</b><br>Free. For Macs with Apple Silicon (M1 or newer) only.</p>
<p align="center">
<a href="https://github.com/iylavaudio/IYLAV-AUDIO-Extension-for-REAPER/releases/latest"><b>Download</b></a> ·
<a href="docs/IYLAV_Extension_User_Guide_EN.pdf">User guide (PDF)</a> ·
<a href="docs/IYLAV_Extension_Features_EN.pdf">All features (PDF)</a> ·
<a href="README_HU.md">Magyarul</a>
</p>

![The Console: channel strips, buses and faders in one window](images/console.jpg)

## What is it?

REAPER can do almost everything, but much of it sits in menus, action lists and separate plug-in windows. This extension puts the daily work of recording, mixing and mastering on one surface that looks and works like a mixing desk.

You open a project, and every track already has its channel strip. You turn a knob, and REAPER's own ReaEQ, ReaComp or ReaGate does the work behind it. Your projects stay ordinary REAPER projects, and your own plug-ins have their places in the console.

It is made by a guitarist who records and mixes in REAPER, for people who would rather make music than set up software.

## The console

<img src="images/strips.jpg" width="62%" alt="Four channel strips"> <img src="images/master.jpg" width="25%" alt="The master channel">

- **A channel strip on every track:** filters, de-esser, compressor with sidechain, gate, 4-band EQ, six aux sends, pan and fader. Everything starts switched off.
- **Group, reverb and delay buses,** created when you first use them. Folders work as group buses with their own compressor.
- **A master channel** with EQ, bus compressor, multiband, limiter and loudness meters. Choose a loudness target for Spotify, Apple Music or YouTube, and **CALIBRATE** sets the level.
- **Mix presets** by genre and mix style, as a starting point for the whole project.
- **Undo for every move,** and an explanation for every control when you point at it.

Every module opens in a window that scales and shows all its parameters, with the signal running behind the curve:

![The compressor window](images/compressor.jpg)

## Compare your mix with songs you know

![The reference studio](images/reference.jpg)

- Load **two references** from a file, YouTube or Apple Music, and switch between them and your mix at matched loudness.
- See loudness, dynamics, stereo width and spectrum side by side.
- The **Mix Advisor** measures your mix and says what stands out: masked instruments, vocal level, technical faults. Most suggestions have an **APPLY** key. It works with measurements and rules on your own Mac, and uploads nothing.
- The **Analyzer** goes deeper: loudness, spectrum, stereo, distortion and dynamics, up to four channels compared.

![The Analyzer](images/analyzer.jpg)

## A band for your ideas

<img src="images/drums.jpg" width="49%" alt="Drum Sampler"> <img src="images/keys.jpg" width="49%" alt="Keys">

![Bass](images/bass.jpg)

- **Drum Sampler:** a natural acoustic kit with 13 microphones, as one stereo track or one track per microphone.
- **Keys:** grand piano, electric piano, organ and clav.
- **Bass:** two sampled bass guitars with slides, hammer-ons and ghost notes.
- **1150 drum grooves** played by human drummers.
- **Backing Track:** a band that plays in your key and follows your chords. Play a few bars yourself, and it finds the tempo, the chords and the feel, and builds the backing from them.

The sounds are separate, free downloads. You pick them in one window after the installation.

## Tools for every day

- **Audio to MIDI, chord detection and stem separation,** computed on your Mac
- **Key, tempo and meter detection,** also written into the project if you like
- **Phase alignment** and **Vocal Auto-Level**
- **Guitar as a bass:** record a bass line on the guitar, press one key, and it sounds an octave lower
- **Trainer:** loops a passage and raises the speed step by step
- **Export** of the mix or the stems with one key
- **IYLAV Agent:** type what you want to do, and it shows you where to find it

![The practice trainer](images/trainer.jpg)

## Installation

You need a **Mac with Apple Silicon** (M1 or newer), **macOS 14.2 or newer** and **REAPER 7** (version 6 works). Intel Macs, Windows and Linux are not supported.

1. **[Download](https://github.com/iylavaudio/IYLAV-AUDIO-Extension-for-REAPER/releases/latest)** the ZIP, unzip it and quit REAPER.
2. Double-click **Install IYLAV AUDIO Extension.command**. If macOS blocks it: System Settings > Privacy & Security > **Open Anyway**.
3. Choose whether IYLAV may set REAPER up (toolbar, colours, a few shortcuts) or your own settings stay.
4. Start REAPER, and pick your sounds in the **Downloads** window.

Your REAPER settings are saved first. If you change your mind, **Restore my REAPER settings.command** puts them back. Later versions install from inside REAPER, and only packages signed by the developer are accepted.

## Good to know

- **It is free,** for paid music work too. It may not be sold or passed on as part of another product. Full text: [LICENSE](LICENSE).
- **The licence is closed,** but you may change the scripts on your own Mac for your own use. Parts by other authors keep their own licences, listed in `Console/THIRD_PARTY_NOTICES.txt` and in the INFO window.
- **Nothing is sent from your projects.** What goes online, and when, is listed in INFO > ONLINE.
- **It does not imitate famous hardware.** For amp or tape colour, use the plug-ins you like. Our own guitar amp, [IYLAV AUDIO – Amp Suite](https://github.com/iylavaudio/IYLAV-AUDIO-Amp-Suite), is free, too.
- **This is version 1.0.** It has been tested on few Macs so far, so your reports count.

## Questions and problems

Write to **support@iylavaudio.com**, in English or Hungarian. In the program: Console right-click > **Report a problem…** prepares the e-mail for you.

---

<sub>IYLAV AUDIO is an independent project. REAPER is a registered trademark of Cockos Incorporated, which neither endorses nor supports it. Other product names belong to their owners.</sub>
