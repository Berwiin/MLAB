# MLAB

Čtyři fotolaboratoře v jedné aplikaci pro iPhone, Android, macOS a Windows. Česky i anglicky.
*Four photo labs in one app for iPhone, Android, macOS and Windows. [English below](#english).*

| Nástroj | Co dělá |
| --- | --- |
| **DITHR** | Dithering (36 algoritmů, 40 palet), glitch efekty, animace, GIF a video |
| **GRAIN** | Analogový film: 128 hotových úprav, filtry, zrno, rámečky, papír, prach, text |
| **INFRA** | Infračervený film: 18 infra filtrů, čistota, zrno, vinětace, datum |
| **FILM** | Filmové emulace: negativ, diapozitiv, instantní, vintage, ČB, křivky, HSL |

Všechny nástroje mají vrstvy (objekt, text, obrázky, retro ikony), masky, křivky, HSL, úrovně, porovnání před a po, seznam úprav, vlastní úpravy a kód úpravy pro sdílení.

### Střih videa

Časová osa ve stylu DaVinci Resolve ve všech čtyřech nástrojích: rozdělit, ořez tažením, duplikovat, smazat, přesun tažením (na telefonu podržením), rychlost 0,25× až 4×, pozpátku, časový kód, krokování po snímcích a export celého střihu do MP4 nebo GIFu.

### Počítačová verze

Na Windows a macOS má MLAB vlastní rozložení na šířku: nástroje a seznam vlevo, obrázek uprostřed, nastavení vpravo a časová osa dole. K tomu nabídky, klávesové zkratky, pravé tlačítko a přetahování souborů do okna.

| Zkratka (na Macu Command místo Ctrl) | Co dělá |
| --- | --- |
| Ctrl+O, Ctrl+E | Otevřít, exportovat |
| Ctrl+Z, Ctrl+Shift+Z | Zpět, znovu |
| Ctrl++, Ctrl+-, Ctrl+0 | Přiblížit, oddálit, přizpůsobit oknu |
| B, C, H | Původní snímek, porovnání, skrýt panely |
| Mezerník, šipky | Přehrát, krok po snímku a po střizích |
| Ctrl+B, Ctrl+D, Delete | Rozdělit klip, duplikovat, smazat |

### Otáčení efektů

Pruhy, posuny, řádky, vlny a další směrové efekty (17 celkem) jdou otočit do libovolného úhlu kolečkem nebo šipkami: shora dolů, zdola nahoru, zprava doleva i šikmo.

## Stažení

Hotové verze jsou v **[Releases](../../releases/latest)**.

| Soubor | Systém | Instalace |
| --- | --- | --- |
| `MLAB.ipa` | iPhone a iPad, iOS 15+ | Nahraj do SideStore nebo FlareStore. IPA není podepsaná, podepíše ji instalátor. |
| `MLAB.apk` | Android 7+ | Otevři soubor v telefonu a povol instalaci z tohoto zdroje. |
| `MLAB-macOS.dmg` | macOS 13+ | Otevři a přetáhni MLAB do složky Aplikace. Aplikace není notarizovaná: když ji macOS při prvním spuštění odmítne, otevři Nastavení systému, Soukromí a zabezpečení, a dole klikni na Přesto otevřít. |
| `MLAB-Windows.zip` | Windows 10 a 11 | Rozbal kamkoliv a spusť `MLAB.exe`. Když se ozve SmartScreen: Další informace, Přesto spustit. |

Jazyk se nastaví podle systému, přepneš ho vpravo nahoře na úvodní obrazovce (CZ, EN).

### Rozdíly mezi systémy

* **Automatický výběr objektu (AI)** jen na iPhonu (Apple Vision). Jinde se objekt vybírá ručně štětcem.
* **Fotoaparát a natáčení** jen na telefonu. Na počítači se fotky a videa otevírají ze souboru a výsledek jde uložit přes Uložit jako.
* **Windows a videa z iPhonu:** formát HEVC potřebuje z Microsoft Store Rozšíření pro video HEVC. Většina počítačů s Windows 11 ho už má.
* Písma textových vrstev se na Androidu a Windows nahradí nejbližšími systémovými.

## Podpoř projekt

<p align="center"><a href="https://ko-fi.com/martinfilip"><img src="docs/img/kofi.svg" width="760" alt="This project runs on coffee. Support it on Ko-fi, ko-fi.com/martinfilip"></a></p>

A star on GitHub helps too.

## Nová verze

Zvedni číslo ve `pubspec.yaml` a v záložce **Actions** spusť workflow **Build MLAB** (Run workflow). Soubory se objeví v Releases. Stejně funguje i tag `v*`.

Workflow **Kontrola MLAB** spustí aplikaci opravdu na všech čtyřech systémech (simulátor iPhonu, emulátor Androidu, macOS, Windows), projde fotky, efekty, video, střih i exporty a výsledky se snímky obrazovky uloží do větví `check-ios`, `check-android`, `check-macos` a `check-windows`.

## Lokální build

Potřebuješ [Flutter](https://docs.flutter.dev/get-started/install) (stable).

| Příkaz | Výsledek | Kde |
| --- | --- | --- |
| `bash build_ipa.sh` | `MLAB.ipa` | Mac s Xcode |
| `bash build_apk.sh` | `MLAB.apk` | Mac s Android Studiem |
| `bash build_macos.sh` | `MLAB-macOS.dmg` | Mac s Xcode |
| `bash ci/windows.sh` | `MLAB-Windows.zip` | Windows s Visual Studiem (Git Bash) |

Složky `ios`, `android`, `macos` a `windows` v repozitáři nejsou, skripty v `ci/` si je vytvoří a nastaví.

## Struktura

* `lib/engine` výpočty bez Flutteru: dithering, filmové filtry, efekty, textury, křivky, masky, střih
* `lib/media` dekódování, export (PNG, JPG, GIF, MP4, SVG), vykreslování na pozadí
* `lib/ui` obrazovky, nástroje a vzhled každého nástroje
* `lib/l10n.dart` anglický překlad
* `plugins/video_frames` snímky z videa přes systém (AVFoundation, MediaMetadataRetriever, Media Foundation) a MP4 na Windows
* `plugins/subject_mask` výběr objektu přes Apple Vision (iOS)
* `selftest` samokontrola pro workflow Kontrola MLAB
* `ci` build skripty pro všechny čtyři systémy

## English

Four photo labs in one app: **DITHR** (dithering, glitch, animation), **GRAIN** (analog film), **INFRA** (infrared film) and **FILM** (film emulations), all with layers, masks, curves, HSL and a video timeline with split, trim, duplicate, speed and reverse.

On Windows and macOS MLAB is a proper desktop app: a wide layout with tools on the left, settings on the right and the timeline below, menus, keyboard shortcuts, right click and drag and drop. Directional effects can be rotated to any angle.

Download from **[Releases](../../releases/latest)**:

| File | System | How to install |
| --- | --- | --- |
| `MLAB.ipa` | iPhone and iPad, iOS 15+ | Sideload with SideStore or FlareStore. |
| `MLAB.apk` | Android 7+ | Open the file on the phone and allow installing from this source. |
| `MLAB-macOS.dmg` | macOS 13+ | Open it and drag MLAB to Applications. The app is not notarized: if macOS refuses the first launch, go to System Settings, Privacy & Security, and click Open Anyway. |
| `MLAB-Windows.zip` | Windows 10 and 11 | Unzip and run `MLAB.exe`. If SmartScreen appears: More info, Run anyway. |

The language follows your system and can be switched at the top right of the home screen (CZ, EN).
