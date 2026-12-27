import 'package:flutter/material.dart' hide Text;

import '../engine/fx_draw.dart';
import '../engine/fx_film.dart' show kBorderNames, kPaperNames;
import '../engine/fx_power.dart';
import 'desk.dart';
import 'lang.dart';
import 'style.dart';

/// Popisy nastroju: podrzenim radku se zobrazi, co nastroj dela (jako Know Your Tools v RNI).
const Map<String, String> kFxAbout = {
  'glow': 'Světlá místa se rozzáří do okolí. Práh určuje, od jakého jasu záře začíná.',
  'vignette': 'Ztmaví okraje a přitáhne pohled doprostřed, jako starý objektiv.',
  'chroma': 'Rozdělí barevné kanály na hranách, jako levná nebo stará optika.',
  'crt': 'Zakřiví obraz a přidá masku jako u staré obrazovky.',
  'scan': 'Vodorovné řádky jako u starého monitoru nebo televize.',
  'lcd': 'Mřížka mezi pixely jako u malého LCD displeje.',
  'vhs': 'Rozmazané barvy, šum a posun řádků jako z kazety VHS.',
  'grain': 'Jednoduchý šum přes celý obraz.',
  'outline': 'Zvýrazní obrysy předmětů.',
  'slices': 'Posune vodorovné pruhy obrazu do stran.',
  'wave': 'Rozvlní obraz do stran.',
  'sort': 'Seřadí pixely podle jasu, typický glitch vzhled.',
  'jpeg': 'Rozbitá komprese s bloky a barevnými chybami.',
  'halation': 'Teplá červená svatozář kolem světel, jako když světlo projde filmem a odrazí se zpět.',
  'blur': 'Rozmaže celý obraz nebo jen zvolenou část.',
  'motion': 'Rozmazání v jednom směru, jako by se fotka nebo předmět pohnuly. S maskou ho dáš jen na pozadí.',
  'zoomblur': 'Rozmazání od středu ven, jako při změně zoomu během expozice.',
  'spinblur': 'Rozmazání do kruhu kolem středu.',
  'mirror': 'Zrcadlí polovinu obrazu.',
  'tint': 'Přebarví celý obraz do jednoho odstínu.',
  'desat': 'Ubere barvy. S maskou barvy necháš jen tam, kde chceš.',
  'poster': 'Sníží počet tónů, obraz bude plakátový.',
  'ascii': 'Překreslí obraz písmeny jako na starém terminálu.',
  'emboss': 'Plastický reliéf jako ražba.',
  'static': 'Televizní šum, hodí se i jako textura pro video.',
  'blocks': 'Posunuté bloky obrazu, digitální glitch.',
  'interlace': 'Prokládané řádky jako u starého videa.',
  'bitcrush': 'Sníží barevnou hloubku na málo bitů.',
  'tearing': 'Roztrhaný obraz jako při výpadku signálu.',
  'chshift': 'Posune barevné kanály proti sobě.',
  'datamosh': 'Rozteklé pixely jako u poškozeného videa.',
  'stretch': 'Natáhne řádek pixelů přes zbytek obrazu.',
  'fgrain': 'Skutečné filmové zrno. Velikost určuje hrubost, barevné zrno je jako u barevného negativu. Nejvíc je vidět ve středních tónech.',
  'bloom': 'Jemná záře celých světlých ploch, obraz působí měkce a snově.',
  'clarity': 'Místní kontrast. Kladná hodnota zvýrazní strukturu, záporná ji zjemní.',
  'filmblur': 'Měkkost starého objektivu: střed zůstane ostřejší, ke krajům se obraz rozmaže.',
  'prism': 'Vintage čočka: barevné okraje ke krajům a duhový odlesk přes obraz.',
  'date': 'Datum jako z kinofilmového fotoaparátu. Můžeš vložit dnešní datum nebo datum pořízení fotky.',
  'splittone': 'Barevný tón: jiný odstín do stínů a jiný do světel. Vyvážení posune hranici mezi nimi.',
  'shoulder': 'Rameno filmu: světla se místo ostrého přepalu měkce zastaví.',
  'analog': 'Analogový pocit: zjemní nejjemnější detaily a barvy se lehce rozlijí jako u barevného filmu.',
  'pulse': 'Jas se snímek po snímku nepatrně mění jako u staré kamery. Pro video a GIF.',
  'jitter': 'Obraz se snímek po snímku lehce chvěje jako film v kameře. Pro video a GIF.',
  'framerate': 'Sníží počet snímků za sekundu, pohyb bude trhaný jako u staré kamery. Pro video a GIF.',
  'border': 'Rámeček: náhled filmu, okénko, instantní fotka, papír, negativ s čísly, kontaktní arch, starý tisk, zaoblené rohy nebo rámeček diáku. Volba Zmenšit fotku ji vloží celou dovnitř.',
  'paper': 'Struktura papíru: Bristol, Kraft, novinový, akvarel nebo karton.',
  'dust': 'Prach, chlupy a škrábance jako na naskenovaném filmu. Varianta zamíchá jejich rozmístění.',
  'leak': 'Světelný únik: teplé světlo prosvítá od okraje filmu. Místo ho posune dokola po okraji.',
  'fscan': 'Jemné pruhy a šum jako ze starého skeneru.',
  'overscan': 'Zaoblené tmavé okraje jako u staré televize nebo projekce.',
  'banding': 'Široké pruhy jasu jako u slabého signálu.',
  'lens': 'Rybí oko, dveřní kukátko, vyboulení, štípnutí, vír nebo pohled pod vodou.',
  'kaleido': 'Zrcadla kolem středu, dlaždice nebo tunel. Ve videu se otáčí.',
  'mosaic': 'Obraz složený z tvarů: šestiúhelníky, trojúhelníky, cihly, LED stěna a další.',
  'neon': 'Z obrazu zůstanou jen svítící hrany.',
  'sketch': 'Překreslí obraz tužkou, křídou, jako technický plán nebo komiks.',
  'thermal': 'Barva podle jasu: termokamera, noční vidění, rentgen nebo žár.',
  'acid': 'Barvy protékají obrazem podle jasu. Ve videu se přelévají.',
  'anaglyph': 'Obraz pro 3D brýle s barevnými skly.',
  'signal': 'Vlnění, šum a duha jako z analogové kamery, která ztrácí signál.',
  'trace': 'Obraz jako vytištěný na pauzovacím papíře: inkoust se rozpíjí do vláken a hromadí se na hranách.',
  'track': 'Rámečky, čísla a spojnice kolem výrazných míst, jako když obraz sleduje počítač. Ve videu běží s obrazem.',
  'mag': 'Tiskový rastr z drobných bodů jako v časopise.',
};

String fxAbout(String id) => kFxAbout[id] ?? byInput('Efekt upraví vzhled fotky. Nastavení najdeš po klepnutí.', 'Efekt upraví vzhled fotky. Nastavení najdeš po kliknutí.');

/// Popisy uprav v zalozce Upravy.
const Map<String, String> kAdjustAbout = {
  'Expozice': 'Celkové světlo fotky v clonových číslech.',
  'Kontrast': 'Rozdíl mezi světlými a tmavými místy.',
  'Jas': 'Posune všechny tóny světleji nebo tmavěji.',
  'Stíny': 'Zesvětlí nebo ztmaví jen tmavá místa.',
  'Světla': 'Zesvětlí nebo ztmaví jen světlá místa.',
  'Vybledlé': 'Zvedne černou do šedé jako u starého vybledlého filmu.',
  'Teplota': 'Barva světla: doleva studenější a modřejší, doprava teplejší a žlutější.',
  'Odstín': 'Doleva purpurovější, doprava zelenější.',
  'Sytost': 'Síla všech barev.',
  'Živost': 'Síla barev, víc zvedne málo syté barvy a šetří pleť.',
  'Ostrost': 'Zvýrazní jemné detaily.',
  'Rozmazání': 'Změkčí celý obraz.',
  'Úrovně': 'Černý a bílý bod a střední tóny, jako úrovně ve Photoshopu.',
  'Křivky': 'Tónová křivka: táhni body nahoru a dolů. Můžeš upravit všechny kanály najednou nebo zvlášť červenou, zelenou a modrou.',
  'HSL': 'Odstín, sytost a jas zvlášť pro každou barvu, třeba jen zelenou trávu nebo modré nebe.',
};

/// Pojmenovane hodnoty nekterych posuvniku efektu.
List<String>? paramNames(String fx, String key) {
  if (fx == 'border' && key == 'variant') return kBorderNames;
  if (fx == 'paper' && key == 'variant') return kPaperNames;
  if (fx == 'date' && key == 'format') return const ["28 4 '98", "'98 4 28", '28.04.1998', '1998 04 28'];
  if (fx == 'date' && key == 'color') return const ['Oranžová', 'Červená', 'Žlutá', 'Bílá'];
  if (fx == 'date' && key == 'corner') return const ['Vlevo nahoře', 'Vpravo nahoře', 'Vpravo dole', 'Vlevo dole'];
  if (fx == 'mirror' && key == 'mode') return const ['Vodorovně', 'Svisle', '4×'];
  if (fx == 'track' && key == 'shape') return kTrackShapes;
  if (fx == 'track' && key == 'color') return kTrackColors;
  if (key == 'variant') {
    return const {
      'lens': kLensNames,
      'kaleido': kKaleidoNames,
      'mosaic': kMosaicNames,
      'neon': kNeonNames,
      'sketch': kSketchNames,
      'thermal': kThermalNames,
      'anaglyph': k3dNames,
      'trace': kTraceNames,
      'track': kTrackNames,
    }[fx];
  }
  return null;
}

/// Dialog s popisem nastroje.
Future<void> showAbout(BuildContext context, String title, String text) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: St.panel,
      title: Text(title, style: TextStyle(color: St.text, fontFamily: St.font)),
      content: Text(text, style: TextStyle(color: St.t70, fontFamily: St.font, height: 1.35)),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Rozumím'))],
    ),
  );
}
