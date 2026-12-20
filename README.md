# MLAB

Čtyři fotolaboratoře v jedné aplikaci pro iPhone, Android, macOS a Windows.

| Nástroj | Co dělá |
| --- | --- |
| **DITHR** | Dithering (36 algoritmů, 40 palet), glitch efekty, animace, GIF a video |
| **GRAIN** | Analogový film: 128 hotových úprav, filtry, zrno, rámečky, papír, prach, text |
| **INFRA** | Infračervený film: 18 infra filtrů, čistota, zrno, vinětace, datum |
| **FILM** | Filmové emulace: negativ, diapozitiv, instantní, vintage, ČB, křivky, HSL |

Všechny nástroje mají vrstvy (objekt, text, obrázky, retro ikony), masky, křivky, HSL, úrovně, porovnání před a po, seznam úprav, vlastní úpravy a kód úpravy pro sdílení.

### Střih videa

Video se ve všech čtyřech nástrojích stříhá na časové ose ve stylu DaVinci Resolve:

* **Rozdělit** klip v místě playheadu (Blade)
* **Ořez** začátku a konce tažením oranžových úchytů vybraného klipu, v náhledu je vidět krajní snímek
* **Duplikovat** a **Smazat** klip, mezera se sama zavře
* **Přesun** klipu: podrž ho a táhni na nové místo
* **Rychlost** 0,25× až 4× a **Pozpátku**
* časový kód, krokování po snímcích, skok na předchozí a další střih, přehrávání střihu s efekty
* přiblížení osy dvěma prsty, na počítači kolečkem s Ctrl nebo Cmd
* všechno jde vrátit tlačítkem Zpět a střih se uloží do historie
* export **Celý střih** jako MP4 nebo GIF

## Stažení

Hotové verze jsou v **Releases** (vpravo na stránce repozitáře).

| Soubor | Systém | Instalace |
| --- | --- | --- |
| `MLAB.ipa` | iPhone a iPad, iOS 13+ | Nahraj do SideStore nebo FlareStore. IPA není podepsaná, podepíše ji instalátor. |
| `MLAB.apk` | Android 7+ | Otevři soubor v telefonu a povol instalaci z tohoto zdroje. |
| `MLAB-macOS.zip` | macOS 11+ | Rozbal a přesuň MLAB do Aplikací. Poprvé: pravé tlačítko, Otevřít (aplikace není notarizovaná). |
| `MLAB-Windows.zip` | Windows 10 a 11 | Rozbal kamkoliv a spusť `MLAB.exe`. Když se ozve SmartScreen: Další informace, Přesto spustit. |

### Rozdíly mezi systémy

* **Automatický výběr objektu (AI)** jen na iPhonu (Apple Vision). Jinde se objekt vybírá ručně štětcem.
* **Fotoaparát a natáčení** jen na telefonu. Na počítači se fotky a videa otevírají ze souboru.
* **Export MP4** není na Windows, GIF a fotky ano.
* Písma textových vrstev se na Androidu a Windows nahradí nejbližšími systémovými.

## Nová verze

Vydání se postaví samo přes GitHub Actions:

```
git tag v9.1.0
git push origin v9.1.0
```

Za zhruba 20 minut jsou v Releases všechny čtyři soubory. Build bez vydání jde spustit v záložce **Actions**, workflow **Build MLAB**, tlačítko **Run workflow** (soubory jsou pak dole v Artifacts).

## Lokální build

Potřebuješ [Flutter](https://docs.flutter.dev/get-started/install) (stable).

| Příkaz | Výsledek | Kde |
| --- | --- | --- |
| `bash build_ipa.sh` | `MLAB.ipa` | Mac s Xcode |
| `bash build_apk.sh` | `MLAB.apk` | Mac s Android Studiem |
| `bash build_macos.sh` | `MLAB-macOS.zip` | Mac s Xcode |
| `bash ci/windows.sh` | `MLAB-Windows.zip` | Windows s Visual Studiem (Git Bash) |

Složky `ios`, `android`, `macos` a `windows` v repozitáři nejsou, skripty v `ci/` si je vytvoří a nastaví (název MLAB, identifikátor `cz.m.lab`, oprávnění a ikonu).

Testy enginu: `flutter test test/engine_test.dart`

## Struktura

* `lib/engine` výpočty bez Flutteru: dithering, filmové filtry, efekty, textury, křivky, masky
* `lib/media` dekódování, export (PNG, JPG, GIF, MP4, SVG), vykreslování na pozadí
* `lib/ui` obrazovky, nástroje a vzhled každého nástroje
* `plugins/subject_mask` výběr objektu přes Apple Vision (iOS)
* `ci` build skripty pro všechny čtyři systémy
