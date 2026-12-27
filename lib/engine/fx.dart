import 'dart:math';

import 'frame.dart';
import 'fx_basic.dart';
import 'fx_draw.dart';
import 'fx_film.dart';
import 'fx_glitch.dart';
import 'fx_more.dart';
import 'fx_power.dart';
import 'mask.dart';
import 'fx_util.dart';

class ParamSpec {
  final String key;
  final String label;
  final double min;
  final double max;
  final double def;
  final int? divisions;
  const ParamSpec(this.key, this.label, this.min, this.max, this.def, {this.divisions});

  /// Volba ano nebo ne.
  /// Rychlost a posun v case: ma smysl, jen kdyz se efekt hybe.
  bool get isMotion => key == 'speed' || key == 'scroll';

  bool get isToggle => min == 0 && max == 1 && divisions == 1 && key != 'variant';
}

class FxDef {
  final String id;
  final String name;
  final String group;
  final List<ParamSpec> params;
  final void Function(Frame, FxCtx, P) apply;
  final bool moves; // efekt pro video, hybe se uz od pridani
  const FxDef(this.id, this.name, this.group, this.params, this.apply, {this.moves = false});
}

/// Smer efektu: cely se otoci, pruhy a posuny pak jdou treba shora dolu nebo sikmo.
const _dir = ParamSpec('dir', 'Směr', 0, 360, 0);

final List<FxDef> kFx = [
  FxDef('glow', 'Epsilon glow', 'Světlo', const [
    ParamSpec('thr', 'Práh', 0, 1, 0.55),
    ParamSpec('radius', 'Poloměr', 1, 40, 12),
    ParamSpec('intensity', 'Síla', 0, 2, 0.8),
  ], fxGlow),
  FxDef('vignette', 'Vinětace', 'Světlo', const [
    ParamSpec('strength', 'Síla', 0, 1, 0.6),
    ParamSpec('softness', 'Měkkost', 0.1, 1, 0.6),
  ], fxVignette),
  FxDef('chroma', 'Chromatická aberace', 'Optika', const [
    ParamSpec('amount', 'Posun', 0, 30, 6),
    ParamSpec('angle', 'Úhel', 0, 360, 0),
  ], fxChromatic),
  FxDef('crt', 'CRT zakřivení', 'Retro', const [
    ParamSpec('curve', 'Zakřivení', 0, 1, 0.5),
    ParamSpec('mask', 'Maska', 0, 1, 0.3),
  ], fxCrt),
  FxDef('scan', 'Scanlines', 'Retro', const [
    ParamSpec('period', 'Perioda', 2, 12, 4, divisions: 10),
    ParamSpec('strength', 'Síla', 0, 1, 0.35),
    ParamSpec('scroll', 'Posun v čase', 0, 2, 0),
    _dir,
  ], fxScanlines),
  FxDef('lcd', 'LCD mřížka', 'Retro', const [
    ParamSpec('strength', 'Síla', 0, 1, 0.5),
    ParamSpec('gap', 'Šířka mezery', 0.05, 0.3, 0.12),
  ], fxLcdGrid),
  FxDef('vhs', 'VHS', 'Retro', const [
    ParamSpec('amount', 'Množství', 0, 1, 0.5),
    _dir,
  ], fxVhs),
  FxDef('grain', 'Zrno', 'Textura', const [
    ParamSpec('amount', 'Množství', 0, 1, 0.25),
    ParamSpec('mono', 'Černobílé', 0, 1, 1, divisions: 1),
  ], fxGrain),
  FxDef('outline', 'Obrys', 'Textura', const [
    ParamSpec('threshold', 'Práh', 0, 1, 0.35),
    ParamSpec('width', 'Tloušťka', 1, 6, 1, divisions: 5),
  ], fxOutline),
  FxDef('slices', 'Posun pruhů', 'Glitch', const [
    ParamSpec('count', 'Počet', 0, 60, 12, divisions: 60),
    ParamSpec('amount', 'Posun', 0, 120, 40),
    _dir,
  ], fxSlices),
  FxDef('wave', 'Vlnění', 'Glitch', const [
    ParamSpec('amount', 'Výchylka', 0, 60, 12),
    ParamSpec('freq', 'Frekvence', 1, 30, 6),
    ParamSpec('speed', 'Rychlost', 0, 4, 0.5),
    _dir,
  ], fxWave),
  FxDef('sort', 'Pixel sort', 'Glitch', const [
    ParamSpec('low', 'Dolní práh', 0, 1, 0.2),
    ParamSpec('high', 'Horní práh', 0, 1, 0.9),
    ParamSpec('amount', 'Podíl řádků', 0, 1, 0.5),
    ParamSpec('vertical', 'Svisle', 0, 1, 0, divisions: 1),
    _dir,
  ], fxPixelSort),
  FxDef('jpeg', 'JPEG glitch', 'Glitch', const [
    ParamSpec('quality', 'Kvalita', 1, 60, 12),
    ParamSpec('damage', 'Poškození', 0, 30, 0, divisions: 30),
    _dir,
  ], fxJpeg),
  FxDef('halation', 'Halace', 'Světlo', const [
    ParamSpec('thr', 'Práh', 0, 1, 0.6),
    ParamSpec('radius', 'Poloměr', 1, 40, 14),
    ParamSpec('intensity', 'Síla', 0, 2, 0.9),
  ], fxHalation),
  FxDef('blur', 'Rozmazání', 'Optika', const [
    ParamSpec('radius', 'Poloměr', 1, 40, 8),
  ], fxBlur),
  FxDef('motion', 'Rozmazání pohybem', 'Optika', const [
    ParamSpec('length', 'Délka', 2, 80, 24),
    ParamSpec('angle', 'Úhel', 0, 180, 0),
  ], fxMotionBlur),
  FxDef('zoomblur', 'Rozmazání zoomem', 'Optika', const [
    ParamSpec('amount', 'Síla', 0, 0.5, 0.15),
    ParamSpec('x', 'Střed vodorovně', 0, 1, 0.5),
    ParamSpec('y', 'Střed svisle', 0, 1, 0.5),
  ], fxZoomBlur),
  FxDef('spinblur', 'Rotační rozmazání', 'Optika', const [
    ParamSpec('angle', 'Úhel', 0, 60, 12),
    ParamSpec('x', 'Střed vodorovně', 0, 1, 0.5),
    ParamSpec('y', 'Střed svisle', 0, 1, 0.5),
  ], fxSpinBlur),
  FxDef('mirror', 'Zrcadlo', 'Optika', const [
    ParamSpec('mode', 'Druh zrcadla', 0, 2, 0, divisions: 2),
    _dir,
  ], fxMirror),
  FxDef('tint', 'Tónování', 'Barva', const [
    ParamSpec('hue', 'Odstín', 0, 360, 200),
    ParamSpec('amount', 'Síla', 0, 1, 0.7),
  ], fxTint),
  FxDef('desat', 'Odbarvení', 'Barva', const [
    ParamSpec('amount', 'Síla', 0, 1, 1),
  ], fxDesaturate),
  FxDef('poster', 'Posterizace', 'Barva', const [
    ParamSpec('levels', 'Úrovně', 2, 16, 4, divisions: 14),
  ], fxPosterize),
  FxDef('ascii', 'ASCII art', 'Textura', const [
    ParamSpec('cell', 'Velikost znaku', 4, 40, 10),
    ParamSpec('color', 'Barevné písmo', 0, 1, 0, divisions: 1),
  ], fxAscii),
  FxDef('emboss', 'Reliéf', 'Textura', const [
    ParamSpec('amount', 'Síla', 0, 2, 0.8),
    ParamSpec('depth', 'Hloubka', 1, 8, 2),
    _dir,
  ], fxEmboss),
  FxDef('static', 'TV šum', 'Retro', const [
    ParamSpec('amount', 'Sníh', 0, 1, 0.2),
    ParamSpec('lines', 'Pruhy', 0, 1, 0.3),
    _dir,
  ], fxStatic),
  FxDef('blocks', 'Blokový glitch', 'Glitch', const [
    ParamSpec('count', 'Počet', 0, 80, 20, divisions: 80),
    ParamSpec('size', 'Velikost', 4, 60, 16),
    _dir,
  ], fxBlocks),
  FxDef('interlace', 'Prokládání', 'Glitch', const [
    ParamSpec('amount', 'Posun', 0, 60, 12),
    ParamSpec('lines', 'Výška řádku', 1, 12, 2),
    _dir,
  ], fxInterlace),
  FxDef('bitcrush', 'Bitcrush', 'Glitch', const [
    ParamSpec('bits', 'Bity', 1, 7, 3, divisions: 6),
    ParamSpec('noise', 'Šum', 0, 1, 0.3),
  ], fxBitcrush),
  FxDef('tearing', 'Trhání obrazu', 'Glitch', const [
    ParamSpec('count', 'Počet', 1, 20, 5, divisions: 19),
    ParamSpec('amount', 'Posun', 4, 200, 60),
    _dir,
  ], fxTearing),
  FxDef('chshift', 'Posun kanálů', 'Glitch', const [
    ParamSpec('horizontal', 'Vodorovně', -60, 60, 10),
    ParamSpec('vertical', 'Svisle', -60, 60, 6),
    _dir,
  ], fxChannelShift),
  FxDef('datamosh', 'Datamosh', 'Glitch', const [
    ParamSpec('count', 'Počet', 1, 40, 12, divisions: 39),
    ParamSpec('size', 'Velikost', 4, 60, 18),
    _dir,
  ], fxDatamosh),
  FxDef('stretch', 'Roztažení pixelů', 'Glitch', const [
    ParamSpec('pos', 'Pozice', 0, 1, 0.7),
    ParamSpec('vertical', 'Svisle', 0, 1, 0, divisions: 1),
    _dir,
  ], fxStretch),
  // ----- z M-POWERPLAY-FX -----
  FxDef('lens', 'Čočka', 'Optika', const [
    ParamSpec('variant', 'Druh', 0, 5, 0, divisions: 5),
    ParamSpec('amount', 'Síla', 0, 1, 0.6),
  ], fxLens),
  FxDef('kaleido', 'Kaleidoskop', 'Optika', const [
    ParamSpec('variant', 'Druh', 0, 6, 2, divisions: 6),
    ParamSpec('size', 'Velikost', 0.4, 2, 1),
    ParamSpec('angle', 'Úhel', 0, 360, 0),
    ParamSpec('speed', 'Rychlost', 0, 4, 0.5),
  ], fxKaleido),
  FxDef('mosaic', 'Mozaika', 'Kresba', const [
    ParamSpec('variant', 'Druh', 0, 6, 1, divisions: 6),
    ParamSpec('size', 'Velikost', 8, 80, 24),
    ParamSpec('gap', 'Šířka mezery', 0, 1, 0.4),
  ], fxMosaic),
  FxDef('neon', 'Neon', 'Kresba', const [
    ParamSpec('variant', 'Druh', 0, 4, 0, divisions: 4),
    ParamSpec('amount', 'Síla', 0, 1, 0.6),
  ], fxNeon),
  FxDef('sketch', 'Kresba', 'Kresba', const [
    ParamSpec('variant', 'Druh', 0, 3, 0, divisions: 3),
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
  ], fxSketch),
  FxDef('thermal', 'Termokamera', 'Barva', const [
    ParamSpec('variant', 'Druh', 0, 3, 0, divisions: 3),
    ParamSpec('amount', 'Síla', 0, 1, 1),
  ], fxThermal),
  FxDef('acid', 'Kyselina', 'Barva', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
    ParamSpec('speed', 'Rychlost', 0, 4, 1),
  ], fxAcid),
  FxDef('anaglyph', '3D brýle', 'Retro', const [
    ParamSpec('variant', 'Druh', 0, 1, 0, divisions: 1),
    ParamSpec('amount', 'Síla', 0, 1, 0.4),
  ], fxAnaglyph),
  FxDef('signal', 'Slabý signál', 'Retro', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
  ], fxWeakSignal),
  FxDef('trace', 'Pauzovací papír', 'Kresba', const [
    ParamSpec('variant', 'Druh', 0, 3, 0, divisions: 3),
    ParamSpec('amount', 'Rozpití', 0, 1, 0.5),
    ParamSpec('paper', 'Papír', 0, 1, 0.5),
    ParamSpec('spots', 'Skvrny', 0, 1, 0.4),
  ], fxTracePaper),
  FxDef('track', 'Sledování', 'Kresba', const [
    ParamSpec('variant', 'Co sledovat', 0, 2, 0, divisions: 2),
    ParamSpec('count', 'Počet', 2, 40, 14, divisions: 38),
    ParamSpec('size', 'Velikost', 0.5, 3, 1),
    ParamSpec('shape', 'Tvar', 0, 3, 0, divisions: 3),
    ParamSpec('color', 'Barva', 0, 3, 0, divisions: 3),
    ParamSpec('lines', 'Spojnice', 0, 1, 1, divisions: 1),
    ParamSpec('text', 'Čísla', 0, 1, 1, divisions: 1),
    ParamSpec('invert', 'Negativ uvnitř', 0, 1, 0, divisions: 1),
  ], fxTracking),
  // ----- filmove efekty (GRAIN, INFRA, FILM) -----
  FxDef('fgrain', 'Filmové zrno', 'Film', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.35),
    ParamSpec('size', 'Velikost', 1, 4, 1.6),
    ParamSpec('color', 'Barevné', 0, 1, 0, divisions: 1),
  ], fxFilmGrain),
  FxDef('bloom', 'Bloom', 'Film', const [
    ParamSpec('thr', 'Práh', 0, 1, 0.6),
    ParamSpec('radius', 'Poloměr', 2, 60, 20),
    ParamSpec('intensity', 'Síla', 0, 2, 0.7),
  ], fxBloom),
  FxDef('clarity', 'Čistota', 'Film', const [
    ParamSpec('amount', 'Síla', -1, 1, 0.4),
  ], fxClarity),
  FxDef('filmblur', 'Měkkost objektivu', 'Film', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
    ParamSpec('radius', 'Poloměr', 1, 12, 4),
  ], fxFilmBlur),
  FxDef('prism', 'Vintage čočka', 'Film', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
    ParamSpec('angle', 'Úhel', 0, 360, 35),
  ], fxPrism),
  FxDef('date', 'Datum', 'Film', const [
    ParamSpec('day', 'Den', 1, 31, 28, divisions: 30),
    ParamSpec('month', 'Měsíc', 1, 12, 4, divisions: 11),
    ParamSpec('year', 'Rok', 1970, 2035, 1998, divisions: 65),
    ParamSpec('format', 'Formát', 0, 3, 0, divisions: 3),
    ParamSpec('vertical', 'Na výšku', 0, 1, 0, divisions: 1),
    ParamSpec('color', 'Barva', 0, 3, 0, divisions: 3),
    ParamSpec('size', 'Velikost', 0.5, 2, 1),
    ParamSpec('corner', 'Roh', 0, 3, 2, divisions: 3),
  ], fxDateStamp),
  FxDef('splittone', 'Barevný tón', 'Film', const [
    ParamSpec('shadow', 'Odstín stínů', 0, 360, 200),
    ParamSpec('highlight', 'Odstín světel', 0, 360, 35),
    ParamSpec('balance', 'Vyvážení', -1, 1, 0),
    ParamSpec('amount', 'Síla', 0, 1, 0.35),
  ], fxSplitTone),
  FxDef('shoulder', 'Rameno (měkká světla)', 'Film', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
  ], fxShoulder),
  FxDef('analog', 'Analogový pocit', 'Film', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
  ], fxAnalogFeel),
  FxDef('pulse', 'Pulz snímku', 'Video', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.4),
  ], fxFramePulse, moves: true),
  FxDef('jitter', 'Chvění filmu', 'Video', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.4),
  ], fxJitter, moves: true),
  FxDef('framerate', 'Snímková frekvence', 'Video', const [
    ParamSpec('fps', 'Snímků za sekundu', 4, 24, 8, divisions: 20),
  ], fxFrameRate, moves: true),
  // ----- textury -----
  FxDef('border', 'Rámeček', 'Textura filmu', const [
    ParamSpec('variant', 'Druh', 0, 9, 0, divisions: 9),
    ParamSpec('size', 'Šířka', 0, 1, 0.4),
    ParamSpec('shape', 'Tvar okraje', 0, 1, 0.3),
    ParamSpec('fit', 'Zmenšit fotku do rámečku', 0, 1, 0, divisions: 1),
  ], fxBorder),
  FxDef('paper', 'Papír', 'Textura filmu', const [
    ParamSpec('variant', 'Druh', 0, 4, 0, divisions: 4),
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
    ParamSpec('warm', 'Teplota', -1, 1, 0.4),
  ], fxPaper),
  FxDef('dust', 'Prach a škrábance', 'Textura filmu', const [
    ParamSpec('amount', 'Množství', 0, 1, 0.4),
    ParamSpec('tone', 'Tmavý / světlý', -1, 1, 0.5),
    ParamSpec('variant', 'Varianta', 0, 9, 0, divisions: 9),
  ], fxDust),
  FxDef('leak', 'Světelný únik', 'Textura filmu', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.6),
    ParamSpec('position', 'Místo', 0, 1, 0.1),
    ParamSpec('hue', 'Barva', 0, 1, 0.3),
  ], fxLightLeak),
  FxDef('fscan', 'Sken', 'Textura filmu', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.4),
    _dir,
  ], fxScan),
  FxDef('overscan', 'Overscan', 'Textura filmu', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
  ], fxOverscan),
  FxDef('banding', 'Pruhy', 'Textura filmu', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.4),
    ParamSpec('size', 'Velikost', 0.2, 3, 1),
    _dir,
  ], fxBanding),
  FxDef('mag', 'Tiskový rastr', 'Textura filmu', const [
    ParamSpec('amount', 'Síla', 0, 1, 0.5),
    ParamSpec('size', 'Velikost bodů', 0.5, 3, 1),
  ], fxMagazine),
];

FxDef fxById(String id) => kFx.firstWhere((d) => d.id == id);

/// Efekt s vychozimi parametry, nektere prepsane.
FxItem fxWith(String id, Map<String, double> over, {bool? move}) => FxItem(id,
    move: move, params: {for (final sp in fxById(id).params) sp.key: over[sp.key] ?? sp.def});

/// Ktera zalozka efekt ukazuje: 'fx' a 'glitch' v DITHR, 'film' a 'texture' ve filmovych nastrojich.
bool fxInKind(FxDef d, String kind) {
  switch (kind) {
    case 'glitch':
      return d.group == 'Glitch';
    case 'film':
      return const ['Film', 'Světlo', 'Optika', 'Barva', 'Kresba', 'Video'].contains(d.group) || d.id == 'grain';
    case 'texture':
      return d.group == 'Textura filmu' || d.id == 'static' || d.id == 'interlace';
    default:
      return d.group != 'Glitch' && d.group != 'Film' && d.group != 'Textura filmu';
  }
}

/// Modulator podle MOSH: parametr se v case sam meni mezi min a max.
const List<String> kModTypes = ['Sinus', 'Pila', 'Odraz', 'Skoky', 'Náhoda'];

class Mod {
  int type;
  double min;
  double max;
  int speed; // pocet obehu za smycku, cele cislo, aby smycka navazovala

  Mod({this.type = 0, required this.min, required this.max, this.speed = 1});

  double valueAt(double phase) {
    final t = (phase * speed) % 1.0;
    double v;
    switch (type) {
      case 1:
        v = t;
        break;
      case 2:
        v = 1 - (2 * t - 1).abs();
        break;
      case 3:
        v = (t * 4).floor() / 3;
        break;
      case 4:
        final k = (t * 8).floor() + speed * 97;
        final x = sin(k * 12.9898) * 43758.5453;
        v = x - x.floorToDouble();
        break;
      default:
        v = 0.5 - 0.5 * cos(2 * pi * t);
    }
    return min + (max - min) * v;
  }

  Mod copy() => Mod(type: type, min: min, max: max, speed: speed);

  Map<String, dynamic> toJson() => {'type': type, 'min': min, 'max': max, 'speed': speed};

  static Mod fromJson(Map<String, dynamic> j) => Mod(
        type: ((j['type'] as num?) ?? 0).toInt(),
        min: ((j['min'] as num?) ?? 0).toDouble(),
        max: ((j['max'] as num?) ?? 1).toDouble(),
        speed: clampInt(((j['speed'] as num?) ?? 1).toInt(), 1, 8),
      );
}

class FxItem {
  final String id;
  bool on;
  bool locked; // nahodny mix tuto vrstvu nezmeni
  bool move; // hybe se v animaci a videu (jinak zustane stejny jako na fotce)
  bool moveSet; // pohyb vybral uzivatel; jinak u videa bezi vzdy a u fotky stoji
  double opacity; // viditelnost efektu 0..1
  final Map<String, double> params;
  final Map<String, Mod> mods;
  Mask mask;

  FxItem(this.id,
      {this.on = true,
      this.locked = false,
      bool? move,
      this.moveSet = false,
      this.opacity = 1,
      Map<String, double>? params,
      Map<String, Mod>? mods,
      Mask? mask})
      : move = move ?? fxById(id).moves,
        params = params ?? {for (final p in fxById(id).params) p.key: p.def},
        mods = mods ?? {},
        mask = mask ?? Mask();

  /// Hybe se efekt? Na videu ano, dokud ho uzivatel nezastavi.
  bool moves(bool video) => moveSet ? move : (move || video);

  /// Parametry v dane fazi smycky, s pouzitymi modulatory.
  Map<String, double> paramsAt(double phase) {
    if (mods.isEmpty) return params;
    final out = Map<String, double>.from(params);
    mods.forEach((k, m) => out[k] = m.valueAt(phase));
    return out;
  }

  FxItem copy() => FxItem(id,
      on: on,
      locked: locked,
      move: move,
      moveSet: moveSet,
      opacity: opacity,
      params: Map<String, double>.from(params),
      mods: {for (final e in mods.entries) e.key: e.value.copy()},
      mask: mask.copy());

  Map<String, dynamic> toJson() => {
        'id': id,
        'on': on,
        'locked': locked,
        'move': move,
        'moveSet': moveSet,
        'opacity': opacity,
        'params': params,
        'mods': {for (final e in mods.entries) e.key: e.value.toJson()},
        'mask': mask.toJson(),
      };

  static FxItem? fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String?;
    if (id == null || !kFx.any((d) => d.id == id)) return null;
    final def = fxById(id);
    final raw = (j['params'] as Map?) ?? {};
    final params = {
      for (final p in def.params) p.key: ((raw[p.key] as num?) ?? p.def).toDouble()
    };
    final rawMods = (j['mods'] as Map?) ?? {};
    final mods = <String, Mod>{
      for (final e in rawMods.entries)
        if (def.params.any((p) => p.key == e.key))
          (e.key as String): Mod.fromJson(Map<String, dynamic>.from(e.value as Map))
    };
    final mj = j['mask'] as Map?;
    return FxItem(id,
        on: (j['on'] as bool?) ?? true,
        locked: (j['locked'] as bool?) ?? false,
        move: (j['move'] as bool?) ?? false,
        moveSet: (j['moveSet'] as bool?) ?? false,
        opacity: ((j['opacity'] as num?) ?? 1).toDouble(),
        params: params,
        mods: mods,
        mask: Mask.fromJson(mj == null ? null : Map<String, dynamic>.from(mj)));
  }
}
