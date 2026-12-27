import 'dart:math';
import 'dart:typed_data';

import 'algos.dart';
import 'dither.dart';
import 'dither_core.dart';
import 'frame.dart';
import 'fx.dart';
import 'fx_turn.dart';
import 'looks.dart';
import 'fx_util.dart';
import 'grade.dart';
import 'mask.dart';
import 'palettes.dart';
import 'stickers.dart';
import 'timeline.dart';

/// Casove efekty pro animace.
const List<String> kAnimModes = [
  'Žádná',
  'Tremor',
  'Pulz',
  'Posun vzoru',
  'Cyklus odstínu',
  'Cyklus palety',
  'Vodní hladina',
  'Kapky',
  'Proudění',
  'Stékání',
];

class AspectDef {
  final String label;
  final double ratio; // sirka / vyska, 0 = puvodni
  const AspectDef(this.label, this.ratio);
}

const List<AspectDef> kAspects = [
  AspectDef('Původní', 0),
  AspectDef('1:1', 1),
  AspectDef('4:5', 4 / 5),
  AspectDef('5:4', 5 / 4),
  AspectDef('3:4', 3 / 4),
  AspectDef('4:3', 4 / 3),
  AspectDef('2:3', 2 / 3),
  AspectDef('3:2', 3 / 2),
  AspectDef('9:16', 9 / 16),
  AspectDef('16:9', 16 / 9),
];

class Params {
  int algo;
  int palette;
  List<int>? custom; // vlastni paleta ma prednost
  double pixelSize; // v pixelech pri referencni sirce 900
  double strength;
  double patternScale;
  double angle;
  bool serpentine;
  double brightness;
  double contrast;
  double gamma;
  double saturation;
  double hue; // stupne
  double blur;
  double sharpen;
  bool invert;
  int anim;
  double animAmount;
  int rot; // ctvrtotoceni po smeru hodin
  bool flipH;
  bool flipV;
  int aspect;
  double zoom;
  double panX;
  double panY;
  double threshold; // prah jasu -1..1 (Dither Boy Luminance Threshold, Retro Dither threshold)
  bool linear; // dithering v linearnim svetle, gama korektne
  double exposure; // clony -2..2
  double vibrance; // -1..1, vic zvedne malo syte barvy
  double shadows; // -1..1
  double highlights; // -1..1
  List<int> colorsOff; // indexy barev palety, ktere jsou vypnute
  double meltSlow; // stekani: hladke plochy, napr. oblicej
  double meltFast; // stekani: detaily a tmave plochy, napr. vlasy
  double meltWave; // vlneni detailu
  double meltBuzz; // bzuceni ostatniho, napr. obleceni
  List<StyleLayer> layers; // dalsi styly pres masku
  List<SceneLayer> scene; // vrstvy nad pozadim, index 0 je nejnize
  Mask ditherMask; // kde se ma ditherovat, jinak zustane puvodni fotka
  List<FxItem> fx;
  int tool; // 0 DITHR, 1 GRAIN, 2 INFRA, 3 FILM
  int look; // filmovy vzhled, -1 zadny
  double lookAmount;
  double temp; // teplota barev -1..1
  double tint; // zelena a purpurova -1..1
  double fade; // vybledle cerne 0..1
  int lookVar; // varianta filtru: 0 zaklad, 1 vybledly, 2 teply, 3 v2
  List<double> curves; // krivky RGB, R, G, B po 5 bodech
  List<double> hsl; // 8 barev x (odstin, sytost, jas)
  double lvBlack; // urovne: cerny bod 0..0.5
  double lvWhite; // bily bod 0.5..1
  double lvMid; // stredni tony (gama)
  double straighten; // narovnani ve stupnich
  List<VClip> clips; // strih videa na casove ose, prazdne = cele video

  Params({
    this.algo = 0,
    this.palette = 3,
    this.custom,
    this.pixelSize = 3,
    this.strength = 1,
    this.patternScale = 6,
    this.angle = 45,
    this.serpentine = true,
    this.brightness = 0,
    this.contrast = 0,
    this.gamma = 1,
    this.saturation = 1,
    this.hue = 0,
    this.blur = 0,
    this.sharpen = 0,
    this.invert = false,
    this.anim = 0,
    this.animAmount = 0.5,
    this.rot = 0,
    this.flipH = false,
    this.flipV = false,
    this.aspect = 0,
    this.zoom = 1,
    this.panX = 0,
    this.panY = 0,
    this.threshold = 0,
    this.linear = false,
    this.exposure = 0,
    this.vibrance = 0,
    this.shadows = 0,
    this.highlights = 0,
    List<int>? colorsOff,
    this.meltSlow = 0.3,
    this.meltFast = 0.7,
    this.meltWave = 0.5,
    this.meltBuzz = 0.4,
    List<StyleLayer>? layers,
    List<SceneLayer>? scene,
    Mask? ditherMask,
    List<FxItem>? fx,
    this.tool = 0,
    this.look = -1,
    this.lookAmount = 1,
    this.temp = 0,
    this.tint = 0,
    this.fade = 0,
    this.lookVar = 0,
    List<double>? curves,
    List<double>? hsl,
    this.lvBlack = 0,
    this.lvWhite = 1,
    this.lvMid = 1,
    this.straighten = 0,
    List<VClip>? clips,
  })  : clips = clips ?? [],
        curves = (curves != null && curves.length == 20) ? curves : identityCurves(),
        hsl = (hsl != null && hsl.length == 24) ? hsl : identityHsl(),
        fx = fx ?? [],
        colorsOff = colorsOff ?? [],
        layers = layers ?? [],
        scene = scene ?? [],
        ditherMask = ditherMask ?? Mask();

  /// Cela paleta vcetne vypnutych barev.
  List<int> get baseColors => custom ?? kPalettes[clampInt(palette, 0, kPalettes.length - 1)].colors;

  /// Barvy, ktere se opravdu pouziji (bez vypnutych, vzdy alespon dve).
  /// Hybe se neco v case? Animace nebo modulator na zapnutem efektu.
  bool get animated => anim != 0 || fx.any((e) => e.on && (e.mods.isNotEmpty || e.moves(video)));

  List<int> get colors {
    final base = baseColors;
    if (colorsOff.isEmpty) return base;
    final on = [for (var i = 0; i < base.length; i++) if (!colorsOff.contains(i)) base[i]];
    return on.length >= 2 ? on : base;
  }

  /// Uprava patri k videu (neuklada se, nastavi ji editor podle otevreneho souboru).
  bool video = false;

  Params clone() => Params.fromJson(toJson())..video = video;

  Map<String, dynamic> toJson() => {
        'algo': algo,
        'palette': palette,
        'custom': custom,
        'pixelSize': pixelSize,
        'strength': strength,
        'patternScale': patternScale,
        'angle': angle,
        'serpentine': serpentine,
        'brightness': brightness,
        'contrast': contrast,
        'gamma': gamma,
        'saturation': saturation,
        'hue': hue,
        'blur': blur,
        'sharpen': sharpen,
        'invert': invert,
        'anim': anim,
        'animAmount': animAmount,
        'rot': rot,
        'flipH': flipH,
        'flipV': flipV,
        'aspect': aspect,
        'zoom': zoom,
        'panX': panX,
        'panY': panY,
        'threshold': threshold,
        'linear': linear,
        'exposure': exposure,
        'vibrance': vibrance,
        'shadows': shadows,
        'highlights': highlights,
        'colorsOff': colorsOff,
        'meltSlow': meltSlow,
        'meltFast': meltFast,
        'meltWave': meltWave,
        'meltBuzz': meltBuzz,
        'layers': layers.map((e) => e.toJson()).toList(),
        'scene': scene.map((e) => e.toJson()).toList(),
        'ditherMask': ditherMask.toJson(),
        'fx': fx.map((e) => e.toJson()).toList(),
        'tool': tool,
        'look': look,
        'lookAmount': lookAmount,
        'temp': temp,
        'tint': tint,
        'fade': fade,
        'lookVar': lookVar,
        'curves': curves,
        'hsl': hsl,
        'lvBlack': lvBlack,
        'lvWhite': lvWhite,
        'lvMid': lvMid,
        'straighten': straighten,
        'clips': clips.map((e) => e.toJson()).toList(),
      };

  static Params fromJson(Map<String, dynamic> j) {
    double d(String k, double def) => ((j[k] as num?) ?? def).toDouble();
    int n(String k, int def) => ((j[k] as num?) ?? def).toInt();
    final fx = <FxItem>[];
    for (final e in (j['fx'] as List? ?? [])) {
      final it = FxItem.fromJson(Map<String, dynamic>.from(e as Map));
      if (it != null) fx.add(it);
    }
    final custom = (j['custom'] as List?)?.map((e) => (e as num).toInt()).toList();
    return Params(
      algo: clampInt(n('algo', 0), 0, kAlgos.length - 1),
      palette: clampInt(n('palette', 0), 0, kPalettes.length - 1),
      custom: (custom == null || custom.length < 2) ? null : custom,
      pixelSize: d('pixelSize', 3),
      strength: d('strength', 1),
      patternScale: d('patternScale', 6),
      angle: d('angle', 45),
      serpentine: (j['serpentine'] as bool?) ?? true,
      brightness: d('brightness', 0),
      contrast: d('contrast', 0),
      gamma: d('gamma', 1),
      saturation: d('saturation', 1),
      hue: d('hue', 0),
      blur: d('blur', 0),
      sharpen: d('sharpen', 0),
      invert: (j['invert'] as bool?) ?? false,
      anim: clampInt(n('anim', 0), 0, kAnimModes.length - 1),
      animAmount: d('animAmount', 0.5),
      rot: ((n('rot', 0) % 4) + 4) % 4,
      flipH: (j['flipH'] as bool?) ?? false,
      flipV: (j['flipV'] as bool?) ?? false,
      aspect: clampInt(n('aspect', 0), 0, kAspects.length - 1),
      zoom: d('zoom', 1),
      panX: d('panX', 0),
      panY: d('panY', 0),
      threshold: d('threshold', 0),
      linear: (j['linear'] as bool?) ?? false,
      exposure: d('exposure', 0),
      vibrance: d('vibrance', 0),
      shadows: d('shadows', 0),
      highlights: d('highlights', 0),
      colorsOff: [for (final e in (j['colorsOff'] as List? ?? [])) (e as num).toInt()],
      meltSlow: d('meltSlow', 0.3),
      meltFast: d('meltFast', 0.7),
      meltWave: d('meltWave', 0.5),
      meltBuzz: d('meltBuzz', 0.4),
      scene: [
        for (final e in (j['scene'] as List? ?? []))
          SceneLayer.fromJson(Map<String, dynamic>.from(e as Map))
      ],
      layers: [
        for (final e in (j['layers'] as List? ?? []))
          StyleLayer.fromJson(Map<String, dynamic>.from(e as Map))
      ],
      ditherMask: Mask.fromJson(j['ditherMask'] == null
          ? null
          : Map<String, dynamic>.from(j['ditherMask'] as Map)),
      fx: fx,
      tool: clampInt(n('tool', 0), 0, 3),
      look: n('look', -1),
      lookAmount: d('lookAmount', 1),
      temp: d('temp', 0),
      tint: d('tint', 0),
      fade: d('fade', 0),
      lookVar: clampInt(n('lookVar', 0), 0, 3),
      curves: (j['curves'] as List?)?.map((e) => (e as num).toDouble()).toList(),
      hsl: (j['hsl'] as List?)?.map((e) => (e as num).toDouble()).toList(),
      lvBlack: d('lvBlack', 0),
      lvWhite: d('lvWhite', 1),
      lvMid: d('lvMid', 1),
      straighten: d('straighten', 0),
      clips: [
        for (final e in (j['clips'] as List? ?? []))
          VClip.fromJson(Map<String, dynamic>.from(e as Map))
      ],
    );
  }
}

/// Snimkova frekvence z efektu (Labbet Frame rate), null kdyz neni zapnuty.
int? frameRateOf(Params p) {
  for (final it in p.fx) {
    if (it.on && it.id == 'framerate') return clampInt((it.params['fps'] ?? 8).round(), 1, 60);
  }
  return null;
}

/// Index snimku zaokrouhleny dolu podle snimkove frekvence (snimek se drzi).
int heldIndex(Params p, int index, num fps) {
  final fr = frameRateOf(p);
  if (fr == null || fr >= fps) return index;
  final hold = fps / fr;
  return ((index / hold).floor() * hold).round();
}

/// Krivky, urovne a HSL v poradi jako ve filmovych aplikacich (po filtru).
void applyGrade(Frame f, Params p) {
  if (hslActive(p.hsl)) applyHsl(f, p.hsl);
  if (levelsActive(p.lvBlack, p.lvWhite, p.lvMid)) applyLevels(f, p.lvBlack, p.lvWhite, p.lvMid);
  if (curvesActive(p.curves)) applyCurves(f, p.curves);
}

/// Dalsi styl pres masku: vlastni algoritmus, paleta a pixel, nebo puvodni fotka.
class StyleLayer {
  String name;
  bool on;
  bool original;
  Mask mask;
  int algo;
  int palette;
  List<int>? custom;
  double pixelSize;
  double strength;

  StyleLayer({
    this.name = 'Maska',
    this.on = true,
    this.original = false,
    Mask? mask,
    this.algo = 14,
    this.palette = 0,
    this.custom,
    this.pixelSize = 4,
    this.strength = 1,
  }) : mask = mask ?? Mask();

  Map<String, dynamic> toJson() => {
        'name': name,
        'on': on,
        'original': original,
        'mask': mask.toJson(),
        'algo': algo,
        'palette': palette,
        'custom': custom,
        'pixelSize': pixelSize,
        'strength': strength,
      };

  static StyleLayer fromJson(Map<String, dynamic> j) {
    final mj = j['mask'] as Map?;
    final custom = (j['custom'] as List?)?.map((e) => (e as num).toInt()).toList();
    return StyleLayer(
      name: (j['name'] as String?) ?? 'Maska',
      on: (j['on'] as bool?) ?? true,
      original: (j['original'] as bool?) ?? false,
      mask: Mask.fromJson(mj == null ? null : Map<String, dynamic>.from(mj)),
      algo: clampInt(((j['algo'] as num?) ?? 14).toInt(), 0, kAlgos.length - 1),
      palette: clampInt(((j['palette'] as num?) ?? 0).toInt(), 0, kPalettes.length - 1),
      custom: (custom == null || custom.length < 2) ? null : custom,
      pixelSize: ((j['pixelSize'] as num?) ?? 4).toDouble(),
      strength: ((j['strength'] as num?) ?? 1).toDouble(),
    );
  }
}

class RenderJob {
  final Uint8List rgba;
  final int w;
  final int h;
  final Params params;
  final int outW; // sirka vystupu v pixelech
  final int index; // cislo snimku
  final double time; // sekundy
  final double phase; // 0..1 v ramci smycky
  final SceneExtras? extras; // maska objektu a vykresleny text
  final bool video; // barvy pres tabulku: rychlejsi, pro pohyblivy obraz k nerozeznani
  const RenderJob(this.rgba, this.w, this.h, this.params, this.outW,
      {this.index = 0, this.time = 0, this.phase = 0, this.extras, this.video = false});
}

/// Bitmapa vrstvy (RGBA s primou alfou).
class SceneBitmap {
  final Uint8List rgba;
  final int w;
  final int h;
  const SceneBitmap(this.rgba, this.w, this.h);
}

/// Data, ktera nejsou v nastaveni: maska objektu (zarovnana se zdrojem pred otocenim a orezem)
/// a bitmapy vrstev (text vykresleny na hlavnim isolate, vlozene obrazky).
class SceneExtras {
  final Uint8List? subject;
  final int sw;
  final int sh;
  final Map<String, SceneBitmap> bitmaps;
  const SceneExtras({this.subject, this.sw = 0, this.sh = 0, this.bitmaps = const {}});
}

/// Pisma pro text (systemova pisma iOS).
const List<List<String>> kFonts = [
  ['Systém', ''],
  ['Helvetica Neue', 'Helvetica Neue'],
  ['Futura', 'Futura'],
  ['Avenir Condensed', 'Avenir Next Condensed'],
  ['Didot', 'Didot'],
  ['Bodoni', 'Bodoni 72'],
  ['Georgia', 'Georgia'],
  ['Psací stroj', 'American Typewriter'],
  ['Courier', 'Courier New'],
  ['Menlo', 'Menlo'],
  ['Copperplate', 'Copperplate'],
  ['Marker', 'Marker Felt'],
  ['Křída', 'Chalkduster'],
  // dalsi pisma ve stylu textoveho nastroje z filmovych aplikaci
  ['Block', 'DIN Condensed'],
  ['Bold', 'Arial Rounded MT Bold'],
  ['Draft', 'Snell Roundhand'],
  ['Foundry', 'Rockwell'],
  ['Saint', 'Hoefler Text'],
  ['Serif', 'Baskerville'],
  ['Shift', 'Superclarendon'],
  ['Trace', 'DIN Alternate'],
  ['Rush', 'Noteworthy'],
  ['Gill', 'Gill Sans'],
  ['Optima', 'Optima'],
  ['Palatino', 'Palatino'],
];

const List<String> kLayerTypes = ['Objekt', 'Text', 'Obrázek', 'Ikona'];

/// Vrstva nad pozadim, jako stopa ve strihacim programu. Vyssi vrstva prekryva nizsi.
class SceneLayer {
  String id;
  int type; // 0 vyrizly objekt, 1 text, 2 obrazek, 3 ikona
  String name;
  bool visible;
  double x; // stred 0..1
  double y;
  double scale; // sirka jako podil sirky vystupu
  double rotation; // stupne
  double opacity;
  bool pixel; // rozpixelovat do mrizky ditheru
  bool dither; // obrazek projde stejnym ditherem jako fotka
  String text;
  int font;
  int color;
  bool bold;
  double spacing;
  String sticker;
  String image; // soubor obrazku v historii

  SceneLayer({
    required this.id,
    required this.type,
    this.name = '',
    this.visible = true,
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 1,
    this.rotation = 0,
    this.opacity = 1,
    this.pixel = false,
    this.dither = true,
    this.text = 'DITHR',
    this.font = 2,
    this.color = 0xFFFFFF,
    this.bold = true,
    this.spacing = 0.02,
    this.sticker = 'vhs',
    this.image = '',
  });

  /// Co meni vykresleny text (klic pro cache bitmapy).
  String get textKey => '$text|$font|$color|$bold|$spacing';

  SceneLayer copyWith({required String id}) => SceneLayer.fromJson({...toJson(), 'id': id});

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'name': name,
        'visible': visible,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'opacity': opacity,
        'pixel': pixel,
        'dither': dither,
        'text': text,
        'font': font,
        'color': color,
        'bold': bold,
        'spacing': spacing,
        'sticker': sticker,
        'image': image,
      };

  static SceneLayer fromJson(Map<String, dynamic> j) {
    double d(String k, double def) => ((j[k] as num?) ?? def).toDouble();
    return SceneLayer(
      id: (j['id'] as String?) ?? 'l${DateTime.now().microsecondsSinceEpoch}',
      type: clampInt(((j['type'] as num?) ?? 1).toInt(), 0, 3),
      name: (j['name'] as String?) ?? '',
      visible: (j['visible'] as bool?) ?? true,
      x: d('x', 0.5),
      y: d('y', 0.5),
      scale: d('scale', 1),
      rotation: d('rotation', 0),
      opacity: d('opacity', 1),
      pixel: (j['pixel'] as bool?) ?? false,
      dither: (j['dither'] as bool?) ?? true,
      text: (j['text'] as String?) ?? 'DITHR',
      font: clampInt(((j['font'] as num?) ?? 2).toInt(), 0, kFonts.length - 1),
      color: ((j['color'] as num?) ?? 0xFFFFFF).toInt(),
      bold: (j['bold'] as bool?) ?? true,
      spacing: d('spacing', 0.02),
      sticker: (j['sticker'] as String?) ?? 'vhs',
      image: (j['image'] as String?) ?? '',
    );
  }
}

/// Prumerovani oblasti zdroje do mrizky dw x dh.
Frame resizeBoxRegion(Frame s, double rx, double ry, double rw, double rh, int dw, int dh) {
  final out = Frame.blank(dw, dh);
  final src = s.rgba, dst = out.rgba;
  // stejna velikost: jen kopie
  if (rw == dw && rh == dh && rx == rx.floorToDouble() && ry == ry.floorToDouble()) {
    final ox = rx.toInt(), oy = ry.toInt();
    if (ox >= 0 && oy >= 0 && ox + dw <= s.w && oy + dh <= s.h) {
      for (var y = 0; y < dh; y++) {
        dst.setRange(y * dw * 4, (y + 1) * dw * 4, src, ((y + oy) * s.w + ox) * 4);
      }
      for (var i = 3; i < dst.length; i += 4) {
        dst[i] = 255;
      }
      return out;
    }
  }
  final xa = Int32List(dw), xb = Int32List(dw);
  for (var x = 0; x < dw; x++) {
    xa[x] = clampInt((rx + x * rw / dw).floor(), 0, s.w - 1);
    xb[x] = clampInt(max(xa[x] + 1, (rx + (x + 1) * rw / dw).floor()), xa[x] + 1, s.w);
  }
  var j = 0;
  for (var y = 0; y < dh; y++) {
    final y0 = clampInt((ry + y * rh / dh).floor(), 0, s.h - 1);
    final y1 = clampInt(max(y0 + 1, (ry + (y + 1) * rh / dh).floor()), y0 + 1, s.h);
    for (var x = 0; x < dw; x++) {
      final x0 = xa[x], x1 = xb[x];
      final n = (y1 - y0) * (x1 - x0);
      var i = (y0 * s.w + x0) * 4;
      if (n == 1) {
        dst[j] = src[i];
        dst[j + 1] = src[i + 1];
        dst[j + 2] = src[i + 2];
      } else {
        var r = 0, g = 0, b = 0;
        for (var yy = y0; yy < y1; yy++) {
          i = (yy * s.w + x0) * 4;
          for (var xx = x0; xx < x1; xx++) {
            r += src[i];
            g += src[i + 1];
            b += src[i + 2];
            i += 4;
          }
        }
        dst[j] = r ~/ n;
        dst[j + 1] = g ~/ n;
        dst[j + 2] = b ~/ n;
      }
      dst[j + 3] = 255;
      j += 4;
    }
  }
  return out;
}

Frame resizeBox(Frame s, int dw, int dh) =>
    resizeBoxRegion(s, 0, 0, s.w.toDouble(), s.h.toDouble(), dw, dh);

Frame resizeNearest(Frame s, int w, int h) {
  if (s.w == w && s.h == h) return s;
  final out = Frame.blank(w, h);
  final s32 = s.rgba.buffer.asUint32List(s.rgba.offsetInBytes, s.w * s.h);
  final o32 = out.rgba.buffer.asUint32List(0, w * h);
  for (var y = 0; y < h; y++) {
    final sy = clampInt((y * s.h / h).floor(), 0, s.h - 1);
    for (var x = 0; x < w; x++) {
      o32[y * w + x] = s32[sy * s.w + clampInt((x * s.w / w).floor(), 0, s.w - 1)];
    }
  }
  return out;
}

Frame upscaleNearest(Frame s, int cell) {
  if (cell <= 1) return s;
  final out = Frame.blank(s.w * cell, s.h * cell);
  final ow = out.w;
  for (var y = 0; y < s.h; y++) {
    for (var x = 0; x < s.w; x++) {
      final i = (y * s.w + x) * 4;
      final r = s.rgba[i], g = s.rgba[i + 1], b = s.rgba[i + 2];
      for (var dy = 0; dy < cell; dy++) {
        var j = ((y * cell + dy) * ow + x * cell) * 4;
        for (var dx = 0; dx < cell; dx++) {
          out.rgba[j++] = r;
          out.rgba[j++] = g;
          out.rgba[j++] = b;
          out.rgba[j++] = 255;
        }
      }
    }
  }
  return out;
}

/// Otoceni po ctvrtotockach po smeru hodin a potom preklopeni.
Frame rotateFlip(Frame f, int rot, bool flipH, bool flipV) {
  final r = ((rot % 4) + 4) % 4;
  final ow = r.isOdd ? f.h : f.w;
  final oh = r.isOdd ? f.w : f.h;
  final out = Frame.blank(ow, oh);
  final s32 = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, f.w * f.h);
  final o32 = out.rgba.buffer.asUint32List(0, ow * oh);
  for (var oy = 0; oy < oh; oy++) {
    final ty = flipV ? oh - 1 - oy : oy;
    for (var ox = 0; ox < ow; ox++) {
      final tx = flipH ? ow - 1 - ox : ox;
      int sx, sy;
      if (r == 0) {
        sx = tx;
        sy = ty;
      } else if (r == 1) {
        sx = ty;
        sy = f.h - 1 - tx;
      } else if (r == 2) {
        sx = f.w - 1 - tx;
        sy = f.h - 1 - ty;
      } else {
        sx = f.w - 1 - ty;
        sy = tx;
      }
      o32[oy * ow + ox] = s32[sy * f.w + sx];
    }
  }
  return out;
}

/// Oblast zdroje, ktera se pouzije: [x, y, sirka, vyska].
List<double> cropRect(int w, int h, Params p) {
  var cw = w.toDouble(), ch = h.toDouble();
  final ar = kAspects[clampInt(p.aspect, 0, kAspects.length - 1)].ratio;
  if (ar > 0) {
    if (cw / ch > ar) {
      cw = ch * ar;
    } else {
      ch = cw / ar;
    }
  }
  final z = p.zoom < 1 ? 1.0 : p.zoom;
  cw /= z;
  ch /= z;
  final px = p.panX < -1 ? -1.0 : (p.panX > 1 ? 1.0 : p.panX);
  final py = p.panY < -1 ? -1.0 : (p.panY > 1 ? 1.0 : p.panY);
  return [(w - cw) / 2 * (1 + px), (h - ch) / 2 * (1 + py), cw, ch];
}

/// Nic z uprav neni zapnute.
bool _plain(Params p, double pulse, double hueDeg) =>
    p.brightness == 0 &&
    p.contrast == 0 &&
    p.exposure == 0 &&
    p.shadows == 0 &&
    p.highlights == 0 &&
    p.vibrance == 0 &&
    p.saturation == 1 &&
    (p.gamma - 1).abs() <= 0.01 &&
    p.temp == 0 &&
    p.tint == 0 &&
    p.fade <= 0 &&
    !p.invert &&
    p.anim != 1 &&
    pulse == 0 &&
    (hueDeg % 360).abs() <= 0.01;

/// Barevna kostka 33 x 33 x 33: vysledek vsech barevnych uprav predem spocitany.
class _Cube {
  static const n = 33;
  final Uint8List t; // RGBA, b nejrychleji
  const _Cube(this.t);

  void apply(Frame f) {
    final px = f.rgba;
    // poloha v kostce pro kazdou hodnotu 0..255: uzel a zbytek 0..256
    final node = Int32List(256), rest = Int32List(256);
    for (var v = 0; v < 256; v++) {
      final q = v * (n - 1) * 256 ~/ 255;
      node[v] = min(n - 2, q >> 8);
      rest[v] = q - (node[v] << 8);
    }
    const sr = n * n * 4, sg = n * 4, sb = 4;
    var last = -1, lr = 0, lg = 0, lb = 0;
    for (var i = 0; i < px.length; i += 4) {
      final r = px[i], g = px[i + 1], b = px[i + 2];
      final key = (r << 16) | (g << 8) | b;
      if (key != last) {
        last = key;
        final fr = rest[r], fg = rest[g], fb = rest[b];
        final o = node[r] * sr + node[g] * sg + node[b] * sb;
        // ctyrsten: ctyri uzly misto osmi, seda zustane seda
        int a, c, w1, w2, w3;
        if (fr >= fg) {
          if (fg >= fb) {
            a = o + sr;
            c = a + sg;
            w1 = fr;
            w2 = fg;
            w3 = fb;
          } else if (fr >= fb) {
            a = o + sr;
            c = a + sb;
            w1 = fr;
            w2 = fb;
            w3 = fg;
          } else {
            a = o + sb;
            c = a + sr;
            w1 = fb;
            w2 = fr;
            w3 = fg;
          }
        } else if (fr >= fb) {
          a = o + sg;
          c = a + sr;
          w1 = fg;
          w2 = fr;
          w3 = fb;
        } else if (fg >= fb) {
          a = o + sg;
          c = a + sb;
          w1 = fg;
          w2 = fb;
          w3 = fr;
        } else {
          a = o + sb;
          c = a + sg;
          w1 = fb;
          w2 = fg;
          w3 = fr;
        }
        final e = o + sr + sg + sb;
        final k0 = 256 - w1, k1 = w1 - w2, k2 = w2 - w3;
        lr = (t[o] * k0 + t[a] * k1 + t[c] * k2 + t[e] * w3 + 128) >> 8;
        lg = (t[o + 1] * k0 + t[a + 1] * k1 + t[c + 1] * k2 + t[e + 1] * w3 + 128) >> 8;
        lb = (t[o + 2] * k0 + t[a + 2] * k1 + t[c + 2] * k2 + t[e + 2] * w3 + 128) >> 8;
      }
      px[i] = lr;
      px[i + 1] = lg;
      px[i + 2] = lb;
    }
  }
}

String? _cubeKey;
_Cube? _cube;

/// Kostka pro aktualni barvy, zustane v pameti pro dalsi snimky. Null = barvy se nemeni.
_Cube? _colorCube(Params p, double pulse, double hueDeg) {
  final looks = looksFor(p.tool);
  final look = p.look >= 0 && p.look < looks.length && p.lookAmount > 0.001;
  final grade = hslActive(p.hsl) || levelsActive(p.lvBlack, p.lvWhite, p.lvMid) || curvesActive(p.curves);
  if (!look && !grade && _plain(p, pulse, hueDeg)) return null;
  final key = [
    p.tool, look ? p.look : -1, p.lookVar, p.lookAmount, p.brightness, p.contrast, p.exposure, p.shadows, //
    p.highlights, p.vibrance, p.saturation, p.gamma, p.temp, p.tint, p.fade, p.invert, pulse, hueDeg, //
    p.lvBlack, p.lvWhite, p.lvMid, p.curves, p.hsl,
  ].join('|');
  if (key == _cubeKey) return _cube;
  const n = _Cube.n;
  final f = Frame.blank(n * n, n);
  var i = 0;
  for (var r = 0; r < n; r++) {
    for (var g = 0; g < n; g++) {
      for (var b = 0; b < n; b++) {
        f.rgba[i] = (r * 255 / (n - 1)).round();
        f.rgba[i + 1] = (g * 255 / (n - 1)).round();
        f.rgba[i + 2] = (b * 255 / (n - 1)).round();
        f.rgba[i + 3] = 255;
        i += 4;
      }
    }
  }
  _adjust(f, p, pulse, hueDeg, 1);
  if (look) applyLook(f, lookVariant(looks[p.look], p.lookVar), p.lookAmount);
  applyGrade(f, p);
  _cubeKey = key;
  return _cube = _Cube(f.rgba);
}

void _adjust(Frame f, Params p, double pulse, double hueDeg, int seed) {
  if (_plain(p, pulse, hueDeg)) return;
  final shimmer = p.anim == 1 ? p.animAmount * 70 : 0.0;
  final rng = Rng(seed * 977 + 1);
  final bright = p.brightness * 255 + pulse;
  final c = p.contrast * 255;
  final cf = (259 * (c + 255)) / (255 * (259 - c));
  final invG = 1 / max(0.05, p.gamma);
  final needGamma = (p.gamma - 1).abs() > 0.01;
  final needHue = (hueDeg % 360).abs() > 0.01;
  final expo = pow(2, p.exposure).toDouble();
  final hr = hueDeg * pi / 180;
  final co = cos(hr), si = sin(hr);
  final m00 = 0.213 + co * 0.787 - si * 0.213;
  final m01 = 0.715 - co * 0.715 - si * 0.715;
  final m02 = 0.072 - co * 0.072 + si * 0.928;
  final m10 = 0.213 - co * 0.213 + si * 0.143;
  final m11 = 0.715 + co * 0.285 + si * 0.140;
  final m12 = 0.072 - co * 0.072 - si * 0.283;
  final m20 = 0.213 - co * 0.213 - si * 0.787;
  final m21 = 0.715 - co * 0.715 + si * 0.715;
  final m22 = 0.072 + co * 0.928 + si * 0.072;
  for (var i = 0; i < f.rgba.length; i += 4) {
    var r = f.rgba[i].toDouble(), g = f.rgba[i + 1].toDouble(), b = f.rgba[i + 2].toDouble();
    if (expo != 1) {
      r *= expo;
      g *= expo;
      b *= expo;
    }
    if (needHue) {
      final nr = m00 * r + m01 * g + m02 * b;
      final ng = m10 * r + m11 * g + m12 * b;
      final nb = m20 * r + m21 * g + m22 * b;
      r = cl(nr);
      g = cl(ng);
      b = cl(nb);
    }
    if (p.vibrance != 0) {
      // vibrance: mene syte barvy se zvednou vic nez uz syte
      final mx = max(r, max(g, b)), mn = min(r, min(g, b));
      final sat = (mx - mn) / 255;
      final k = 1 + p.vibrance * (1 - sat);
      final l = luma(r, g, b);
      r = l + (r - l) * k;
      g = l + (g - l) * k;
      b = l + (b - l) * k;
    }
    if (p.shadows != 0 || p.highlights != 0) {
      final l = cl(luma(r, g, b)) / 255;
      final lift = p.shadows * 90 * (1 - l) * (1 - l) + p.highlights * 90 * l * l;
      r += lift;
      g += lift;
      b += lift;
    }
    if (p.saturation != 1) {
      final l = luma(r, g, b);
      r = l + (r - l) * p.saturation;
      g = l + (g - l) * p.saturation;
      b = l + (b - l) * p.saturation;
    }
    if (needGamma) {
      r = (255 * pow(cl(r) / 255, invG)).toDouble();
      g = (255 * pow(cl(g) / 255, invG)).toDouble();
      b = (255 * pow(cl(b) / 255, invG)).toDouble();
    }
    r = cf * (r - 128) + 128 + bright;
    g = cf * (g - 128) + 128 + bright;
    b = cf * (b - 128) + 128 + bright;
    if (shimmer > 0) {
      final n = (rng.next() - 0.5) * shimmer;
      r += n;
      g += n;
      b += n;
    }
    if (p.temp != 0 || p.tint != 0) {
      r *= 1 + p.temp * 0.15;
      b *= 1 - p.temp * 0.15;
      g *= 1 + p.tint * 0.1;
    }
    if (p.fade > 0) {
      // vybledla cerna jako u stareho filmu
      r = p.fade * 70 + r * (1 - p.fade * 0.3);
      g = p.fade * 70 + g * (1 - p.fade * 0.3);
      b = p.fade * 70 + b * (1 - p.fade * 0.3);
    }
    if (p.invert) {
      r = 255 - r;
      g = 255 - g;
      b = 255 - b;
    }
    f.rgba[i] = clamp255(r);
    f.rgba[i + 1] = clamp255(g);
    f.rgba[i + 2] = clamp255(b);
  }
}

/// Posune barvy po palete (klasicky color cycling).
void cyclePalette(Frame f, List<int> pal, int shift) {
  final n = pal.length;
  if (n < 2 || shift % n == 0) return;
  final map = <int, int>{};
  for (var k = n - 1; k >= 0; k--) {
    map[pal[k] & 0xFFFFFF] = k;
  }
  for (var i = 0; i < f.rgba.length; i += 4) {
    final key = (f.rgba[i] << 16) | (f.rgba[i + 1] << 8) | f.rgba[i + 2];
    final idx = map[key];
    if (idx == null) continue;
    final c = pal[(idx + shift) % n];
    f.rgba[i] = (c >> 16) & 255;
    f.rgba[i + 1] = (c >> 8) & 255;
    f.rgba[i + 2] = c & 255;
  }
}

class _GridOut {
  final Frame grid;
  final Frame src; // zdroj po otoceni
  final List<double> rect; // vyrez ve zdroji
  const _GridOut(this.grid, this.src, this.rect);
}

/// Prvni cast pipeline: zdroj az po dithrovanou mrizku v rozliseni dither pixelu.
Frame renderGrid(RenderJob job) => _gridFull(job).grid;

_GridOut _gridFull(RenderJob job) {
  final p = job.params;
  var src = Frame(job.w, job.h, job.rgba);
  if (p.rot % 4 != 0 || p.flipH || p.flipV) {
    src = rotateFlip(src, p.rot, p.flipH, p.flipV);
  }
  if (p.straighten.abs() > 0.05) src = straightenFrame(src, p.straighten);
  final r = cropRect(src.w, src.h, p);
  // filmove nastroje: bez ditheru a v plnem rozliseni vystupu
  final film = p.tool != 0;
  final gridW = film
      ? clampInt(job.outW, 8, max(8, r[2].floor()))
      : clampInt((900 / max(0.5, p.pixelSize)).round(), 8, max(8, r[2].floor()));
  final gridH = max(1, (gridW * r[3] / r[2]).round());
  final small = resizeBoxRegion(src, r[0], r[1], r[2], r[3], gridW, gridH);

  if (p.blur > 0) {
    final bl = boxBlur(small.rgba, gridW, gridH, max(1, (p.blur * 6).round()), passes: 2);
    small.rgba.setAll(0, bl);
  }
  if (p.sharpen > 0) {
    final soft = boxBlur(small.rgba, gridW, gridH, 1, passes: 1);
    for (var i = 0; i < small.rgba.length; i += 4) {
      for (var c = 0; c < 3; c++) {
        small.rgba[i + c] = clamp255(small.rgba[i + c] + (small.rgba[i + c] - soft[i + c]) * p.sharpen * 3);
      }
    }
  }

  if (p.anim >= 6 && p.anim <= 8) _water(small, p.anim, job.phase, p.animAmount);
  if (p.anim == 9) _melt(small, p, job.phase, job.index);

  final cycles = 1 + (p.animAmount * 3).round();
  final hueDeg = p.hue + (p.anim == 4 ? job.phase * 360 * cycles : 0.0);
  final pulse = p.anim == 2 ? sin(2 * pi * job.phase) * p.animAmount * 90 : 0.0;
  // video a film: vsechny barvy najednou pres jednu tabulku
  if (film && job.video && p.anim != 1) {
    _colorCube(p, pulse, hueDeg)?.apply(small);
    return _GridOut(small, src, r);
  }
  _adjust(small, p, pulse, hueDeg, job.index);
  if (film) {
    final looks = looksFor(p.tool);
    if (p.look >= 0 && p.look < looks.length) applyLook(small, lookVariant(looks[p.look], p.lookVar), p.lookAmount);
    applyGrade(small, p);
    return _GridOut(small, src, r);
  }
  applyGrade(small, p);

  final scroll = p.anim == 3 ? (job.index * p.animAmount * 3).round() : 0;
  final seed = (p.anim == 1 || p.anim == 3) ? job.index + 1 : 1;
  final cfg = DitherCfg(
    algo: p.algo,
    palette: p.colors,
    strength: p.strength,
    patternScale: p.patternScale,
    angle: p.angle,
    serpentine: p.serpentine,
    seed: seed,
    ox: scroll,
    oy: scroll ~/ 2,
    bias: p.threshold,
  );
  final out = (p.linear && kAlgos[clampInt(p.algo, 0, kAlgos.length - 1)].kind != Kind.cmyk)
      ? _ditherLinear(small, cfg)
      : ditherFrame(small, cfg);
  if (p.anim == 5) {
    cyclePalette(out, p.colors, (job.phase * p.colors.length * cycles).floor());
  }
  return _GridOut(out, src, r);
}

/// Cela pipeline pro jeden snimek. Bezi v isolate.
Frame renderFrame(RenderJob job) {
  final b = renderBase(job);
  composeScene(b.out, job, b.gw, b.subject);
  return b.out;
}

/// Vysledek bez vrstev sceny: da se ulozit a vrstvy pak skladat znovu a rychle.
class BaseOut {
  final Frame out;
  final int gw; // sirka mrizky ditheru
  final Float32List? subject; // maska objektu ve velikosti vystupu
  const BaseOut(this.out, this.gw, this.subject);
}

/// Pozadi: dither, styly pres masky a efekty. Vrstvy sceny se pridavaji az v [composeScene].
BaseOut renderBase(RenderJob job) {
  final p = job.params;
  final g = _gridFull(job);
  final film = p.tool != 0;
  final cell = film ? 1 : max(1, (job.outW / g.grid.w).round());
  final Frame out;
  if (film && g.grid.w != job.outW) {
    out = _resizeRgba(g.grid, job.outW, max(1, (job.outW * g.grid.h / g.grid.w).round()));
  } else {
    out = film ? g.grid : upscaleNearest(g.grid, cell);
  }

  Frame? origCache;
  Frame orig() => origCache ??=
      resizeBoxRegion(g.src, g.rect[0], g.rect[1], g.rect[2], g.rect[3], out.w, out.h);

  // maska objektu ve velikosti vystupu (jen kdyz je potreba)
  Float32List? subjCache;
  Float32List? subj() {
    final ex = job.extras;
    if (ex == null || ex.subject == null) return null;
    return subjCache ??= _subjectAlpha(ex, p, out.w, out.h);
  }

  // DITHR: slabsi intenzita prolne dither s fotkou
  if (!film && p.lookAmount < 0.999) {
    final a = (p.lookAmount.clamp(0.0, 1.0) * 256).round(), q = 256 - a;
    final o = orig().rgba, d = out.rgba;
    for (var i = 0; i < d.length; i++) {
      if (i & 3 != 3) d[i] = (d[i] * a + o[i] * q) >> 8;
    }
  }

  // maska ditheru: mimo ni zustane puvodni fotka v plnem rozliseni
  if (p.ditherMask.active) {
    // alfa 1 = dither, alfa 0 = puvodni fotka; barva se testuje na puvodni fotce
    blendMasked(out, orig().rgba, maskAlpha(p.ditherMask, orig(), subject: subj()));
  }

  // dalsi styly pres masky, kazdy s vlastnim algoritmem, paletou a pixelem
  for (final l in p.layers) {
    if (!l.on) continue;
    Frame img;
    if (l.original) {
      img = orig().copy();
    } else {
      final q = p.clone()
        ..algo = l.algo
        ..palette = l.palette
        ..custom = l.custom
        ..pixelSize = l.pixelSize
        ..strength = l.strength
        ..fx = []
        ..layers = []
        ..ditherMask = Mask();
      final lg = _gridFull(RenderJob(job.rgba, job.w, job.h, q, job.outW,
          index: job.index, time: job.time, phase: job.phase));
      img = resizeNearest(lg.grid, out.w, out.h);
    }
    final a = l.mask.active ? maskAlpha(l.mask, orig(), subject: subj()) : null;
    if (a == null) {
      out.rgba.setAll(0, img.rgba);
    } else {
      blendMasked(img, out.rgba, a);
      out.rgba.setAll(0, img.rgba);
    }
  }

  final ctx = FxCtx(
    u: out.w / 900.0,
    cell: cell,
    seed: job.index + 1,
    time: job.time,
    palette: p.colors,
  );
  // efekt, ktery se nema hybat, dostane vzdy stejny nahodny zaklad a cas
  final still = FxCtx(u: ctx.u, cell: ctx.cell, seed: 1, time: 0, palette: ctx.palette);
  for (final it in p.fx) {
    if (!it.on || it.opacity <= 0.001) continue;
    final c = it.moves(p.video) ? ctx : still;
    final part = it.opacity < 0.999;
    if (it.mask.active || part) {
      // maska a viditelnost: vysledek se smicha s obrazem pred efektem
      final before = Uint8List.fromList(out.rgba);
      applyFx(fxById(it.id), out, c, it.paramsAt(job.phase));
      final a = it.mask.active
          ? maskAlpha(it.mask, Frame(out.w, out.h, before), subject: subj())
          : (Float32List(out.w * out.h)..fillRange(0, out.w * out.h, 1.0));
      if (part) {
        for (var k = 0; k < a.length; k++) {
          a[k] *= it.opacity;
        }
      }
      blendMasked(out, before, a);
    } else {
      applyFx(fxById(it.id), out, c, it.paramsAt(job.phase));
    }
  }
  return BaseOut(out, g.grid.w, subj());
}

/// Maska objektu otocena a orezana stejne jako zdroj, ve velikosti vystupu, alfa 0..1.
Float32List _subjectAlpha(SceneExtras ex, Params p, int w, int h) {
  final m = Frame.blank(ex.sw, ex.sh);
  for (var i = 0; i < ex.sw * ex.sh; i++) {
    final v = ex.subject![i];
    m.rgba[i * 4] = v;
    m.rgba[i * 4 + 1] = v;
    m.rgba[i * 4 + 2] = v;
    m.rgba[i * 4 + 3] = 255;
  }
  var f = m;
  if (p.rot % 4 != 0 || p.flipH || p.flipV) f = rotateFlip(m, p.rot, p.flipH, p.flipV);
  if (p.straighten.abs() > 0.05) f = straightenFrame(f, p.straighten);
  final r = cropRect(f.w, f.h, p);
  final s = resizeBoxRegion(f, r[0], r[1], r[2], r[3], w, h);
  final a = Float32List(w * h);
  for (var i = 0; i < w * h; i++) {
    a[i] = s.rgba[i * 4] / 255;
  }
  return a;
}

/// Kde maska plati: 0..255 pro kazdy bod obrazku sirky [RenderJob.outW]. Pro obrys masky v editoru.
Frame renderMaskShape(RenderJob job, Mask mask) {
  final ref = renderSourceView(job);
  final ex = job.extras;
  final s = ex == null || ex.subject == null ? null : _subjectAlpha(ex, job.params, ref.w, ref.h);
  final a = maskAlpha(mask, ref, subject: s);
  for (var i = 0; i < a.length; i++) {
    ref.rgba[i * 4] = clamp255(a[i] * 255);
  }
  return ref;
}

/// Zmenseni nebo zvetseni RGBA vcetne alfy (bilinearne).
Frame _resizeRgba(Frame s, int w, int h) {
  final out = Frame.blank(w, h);
  for (var y = 0; y < h; y++) {
    final fy = (y + 0.5) * s.h / h - 0.5;
    final y0 = clampInt(fy.floor(), 0, s.h - 1), y1 = clampInt(y0 + 1, 0, s.h - 1);
    final ty = fy - fy.floorToDouble();
    for (var x = 0; x < w; x++) {
      final fx = (x + 0.5) * s.w / w - 0.5;
      final x0 = clampInt(fx.floor(), 0, s.w - 1), x1 = clampInt(x0 + 1, 0, s.w - 1);
      final tx = fx - fx.floorToDouble();
      final o = (y * w + x) * 4;
      for (var c = 0; c < 4; c++) {
        final a = s.rgba[(y0 * s.w + x0) * 4 + c] * (1 - tx) + s.rgba[(y0 * s.w + x1) * 4 + c] * tx;
        final b = s.rgba[(y1 * s.w + x0) * 4 + c] * (1 - tx) + s.rgba[(y1 * s.w + x1) * 4 + c] * tx;
        out.rgba[o + c] = clamp255(a * (1 - ty) + b * ty);
      }
    }
  }
  return out;
}

/// Slozi vrstvy odspodu nahoru: pozadi (fotka s ditherem a efekty), pak vrstvy v poradi.
void composeScene(Frame out, RenderJob job, int gw, Float32List? subject) {
  final p = job.params;
  if (!p.scene.any((l) => l.visible)) return;
  final ex = job.extras;
  final base = Uint8List.fromList(out.rgba); // pozadi pro vyrizly objekt
  for (final l in p.scene) {
    if (!l.visible) continue;
    Frame? bmp;
    var nearest = l.pixel;
    var natural = l.scale;
    switch (l.type) {
      case 0:
        if (subject == null) continue;
        final f = Frame(out.w, out.h, Uint8List.fromList(base));
        for (var i = 0; i < subject.length; i++) {
          f.rgba[i * 4 + 3] = clamp255(subject[i] * 255);
        }
        bmp = f;
        nearest = true;
        break;
      case 1:
      case 2:
        final b = ex?.bitmaps[l.id];
        if (b == null) continue;
        bmp = Frame(b.w, b.h, b.rgba);
        break;
      default:
        bmp = stickerFrame(l.sticker);
        nearest = true;
    }
    if (bmp == null) continue;
    final gridW = max(2, (natural * gw).round());
    if (l.type == 2 && l.dither) {
      bmp = _ditherBitmap(bmp, p, gridW);
      nearest = true;
    } else if (l.pixel && l.type != 0) {
      bmp = _pixelate(bmp, gridW);
      nearest = true;
    }
    _stamp(out, bmp, l.x * out.w, l.y * out.h, natural * out.w, l.rotation, l.opacity, nearest);
  }
}

Frame _pixelate(Frame b, int gw) {
  final gh = max(1, (gw * b.h / b.w).round());
  final s = _resizeRgba(b, gw, gh);
  for (var i = 3; i < s.rgba.length; i += 4) {
    s.rgba[i] = s.rgba[i] >= 110 ? 255 : 0;
  }
  return s;
}

/// Vlozeny obrazek projde stejnym ditherem a paletou jako fotka.
Frame _ditherBitmap(Frame b, Params p, int gw) {
  final s = _pixelate(b, gw);
  final d = ditherFrame(
    s,
    DitherCfg(
      algo: p.algo,
      palette: p.colors,
      strength: p.strength,
      patternScale: p.patternScale,
      angle: p.angle,
      serpentine: p.serpentine,
      bias: p.threshold,
    ),
  );
  for (var i = 3; i < d.rgba.length; i += 4) {
    d.rgba[i] = s.rgba[i];
  }
  return d;
}

/// Polozi bitmapu se stredem (cx, cy), sirkou tw a rotaci, s pruhlednosti.
void _stamp(Frame out, Frame b, double cx, double cy, double tw, double rotDeg, double op, bool nearest) {
  if (b.w == 0 || b.h == 0 || tw <= 0) return;
  final k = tw / b.w;
  final hw = b.w * k / 2, hh = b.h * k / 2;
  final ang = rotDeg * pi / 180;
  final ca = cos(ang), sn = sin(ang);
  final r = sqrt(hw * hw + hh * hh);
  final x0 = clampInt((cx - r).floor(), 0, out.w - 1), x1 = clampInt((cx + r).ceil(), 0, out.w - 1);
  final y0 = clampInt((cy - r).floor(), 0, out.h - 1), y1 = clampInt((cy + r).ceil(), 0, out.h - 1);
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      final dx = x + 0.5 - cx, dy = y + 0.5 - cy;
      final u = (dx * ca + dy * sn) / k + b.w / 2;
      final v = (-dx * sn + dy * ca) / k + b.h / 2;
      if (u < 0 || v < 0 || u >= b.w || v >= b.h) continue;
      double cr, cg, cb, ca2;
      if (nearest) {
        final j = (v.floor() * b.w + u.floor()) * 4;
        cr = b.rgba[j].toDouble();
        cg = b.rgba[j + 1].toDouble();
        cb = b.rgba[j + 2].toDouble();
        ca2 = b.rgba[j + 3].toDouble();
      } else {
        final fu = u - 0.5, fv = v - 0.5;
        final u0 = clampInt(fu.floor(), 0, b.w - 1), u1 = clampInt(u0 + 1, 0, b.w - 1);
        final v0 = clampInt(fv.floor(), 0, b.h - 1), v1 = clampInt(v0 + 1, 0, b.h - 1);
        final tu = (fu - fu.floorToDouble()).clamp(0.0, 1.0).toDouble();
        final tv = (fv - fv.floorToDouble()).clamp(0.0, 1.0).toDouble();
        double ch(int c) {
          final a = b.rgba[(v0 * b.w + u0) * 4 + c] * (1 - tu) + b.rgba[(v0 * b.w + u1) * 4 + c] * tu;
          final bb = b.rgba[(v1 * b.w + u0) * 4 + c] * (1 - tu) + b.rgba[(v1 * b.w + u1) * 4 + c] * tu;
          return a * (1 - tv) + bb * tv;
        }
        cr = ch(0);
        cg = ch(1);
        cb = ch(2);
        ca2 = ch(3);
      }
      final a = ca2 / 255 * op;
      if (a <= 0.002) continue;
      final o = (y * out.w + x) * 4;
      out.rgba[o] = clamp255(out.rgba[o] + (cr - out.rgba[o]) * a);
      out.rgba[o + 1] = clamp255(out.rgba[o + 1] + (cg - out.rgba[o + 1]) * a);
      out.rgba[o + 2] = clamp255(out.rgba[o + 2] + (cb - out.rgba[o + 2]) * a);
    }
  }
}

/// Puvodni fotka po otoceni a orezu, ve stejnem meritku jako vystup. Pro editor masky.
Frame renderSourceView(RenderJob job) {
  final p = job.params;
  var src = Frame(job.w, job.h, job.rgba);
  if (p.rot % 4 != 0 || p.flipH || p.flipV) {
    src = rotateFlip(src, p.rot, p.flipH, p.flipV);
  }
  if (p.straighten.abs() > 0.05) src = straightenFrame(src, p.straighten);
  final r = cropRect(src.w, src.h, p);
  final outH = max(1, (job.outW * r[3] / r[2]).round());
  return resizeBoxRegion(src, r[0], r[1], r[2], r[3], job.outW, outH);
}

/// Vodni animace: posun pixelu a odlesky. Vse je periodicke ve fazi, takze smycka navazuje.
void _water(Frame f, int mode, double phase, double amount) {
  final w = f.w, h = f.h;
  final src = Uint8List.fromList(f.rgba);
  final a = 0.5 + amount * 5.5; // vychylka v dither pixelech
  final tp = 2 * pi * phase;
  // kapky: tri stredy s posunutou fazi
  const drops = [
    [0.3, 0.35, 0.0],
    [0.72, 0.6, 0.33],
    [0.45, 0.8, 0.66],
  ];
  final maxR = sqrt(w * w + h * h) * 0.55;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var dx = 0.0, dy = 0.0, light = 0.0;
      if (mode == 6) {
        // vodni hladina: dve sady vln, ruzne smery
        final s1 = sin(2 * pi * (x / 37 + y / 53) + tp);
        final s2 = sin(2 * pi * (x / 23 - y / 31) - 2 * tp);
        final s3 = cos(2 * pi * (y / 29) + tp);
        dx = a * (0.6 * s1 + 0.4 * s3);
        dy = a * (0.6 * s2 + 0.3 * s1);
        light = (s1 * s2) * 22 * amount;
      } else if (mode == 7) {
        for (final d in drops) {
          final ph = (phase + d[2]) % 1.0;
          final cx = d[0] * w, cy = d[1] * h;
          final ddx = x - cx, ddy = y - cy;
          final dist = sqrt(ddx * ddx + ddy * ddy) + 1e-6;
          final r = ph * maxR;
          final k = (dist - r) / 6;
          final env = exp(-k * k) * sin(pi * ph);
          final wv = sin(k * pi) * env;
          dx += a * 1.4 * wv * ddx / dist;
          dy += a * 1.4 * wv * ddy / dist;
          light += wv * 30 * amount;
        }
      } else {
        // proudeni: tok doprava s vlnenim, ktere se posouva
        final s1 = sin(2 * pi * (y / 19 + phase));
        final s2 = sin(2 * pi * (y / 47 - 2 * phase) + x / 41);
        dx = a * 1.6 * (0.7 * s1 + 0.5 * s2);
        dy = a * 0.35 * sin(2 * pi * (x / 31 + phase));
        light = s1 * 12 * amount;
      }
      final sx = clampInt((x + dx).round(), 0, w - 1);
      final sy = clampInt((y + dy).round(), 0, h - 1);
      final i = (y * w + x) * 4, j = (sy * w + sx) * 4;
      f.rgba[i] = clamp255(src[j] + light);
      f.rgba[i + 1] = clamp255(src[j + 1] + light);
      f.rgba[i + 2] = clamp255(src[j + 2] + light * 1.1);
    }
  }
}

double _hash(double v) {
  final x = sin(v * 12.9898) * 43758.5453;
  return x - x.floorToDouble();
}

/// Stekani podle obsahu fotky: hladke teple plochy (plet) tecou pomalu,
/// tmave a detailni (vlasy) rychleji a vlni se, zbytek (obleceni) bzuci.
void _melt(Frame f, Params p, double phase, int index) {
  final w = f.w, h = f.h;
  final src = Uint8List.fromList(f.rgba);
  final lum = Float32List(w * h);
  for (var i = 0; i < w * h; i++) {
    lum[i] = luma(src[i * 4], src[i * 4 + 1], src[i * 4 + 2]);
  }
  final rng = Rng(index * 31 + 7);
  final dSlow = 3 + p.meltSlow * 18;
  final dFast = 6 + p.meltFast * 34;
  final wave = p.meltWave * 5;
  final buzz = p.meltBuzz * 2.5;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      final r = src[i * 4], g = src[i * 4 + 1], b = src[i * 4 + 2];
      final l = lum[i];
      // textura: rozdil proti sousedum
      final n = (lum[y * w + clampInt(x - 1, 0, w - 1)] +
              lum[y * w + clampInt(x + 1, 0, w - 1)] +
              lum[clampInt(y - 1, 0, h - 1) * w + x] +
              lum[clampInt(y + 1, 0, h - 1) * w + x]) /
          4;
      final tex = ((l - n).abs() / 18).clamp(0.0, 1.0).toDouble();
      var skin = (r > g && g > b && r - b > 18 && l > 60 && l < 235) ? 1.0 : 0.0;
      skin *= 1 - tex * 0.8;
      var hair = max(tex, l < 70 ? 1.0 : 0.0) * (1 - skin * 0.7);
      if (hair > 1) hair = 1;
      final rest = (1 - skin - hair).clamp(0.0, 1.0).toDouble();
      // kapani: kazdy sloupec ma jinou fazi, takze to vypada jako stekajici prameny
      final hx = _hash(x + 0.5);
      final dyS = ((phase + hx) % 1.0) * dSlow;
      final dyF = ((phase * 2 + _hash(x + 31.7)) % 1.0) * dFast;
      var dy = skin * dyS + hair * dyF + rest * dyS * 0.25;
      var dx = hair * wave * sin(2 * pi * (phase * 2 + y / 17 + hx));
      if (rest > 0 && buzz > 0) {
        dx += rest * buzz * (rng.next() - 0.5) * 2;
        dy += rest * buzz * (rng.next() - 0.5) * 2;
      }
      final sx = clampInt((x - dx).round(), 0, w - 1);
      final sy = clampInt((y - dy).round(), 0, h - 1);
      final j = (sy * w + sx) * 4;
      f.rgba[i * 4] = src[j];
      f.rgba[i * 4 + 1] = src[j + 1];
      f.rgba[i * 4 + 2] = src[j + 2];
    }
  }
}

/// sRGB 0..255 na linearni svetlo 0..255.
final Uint8List _toLinear = Uint8List.fromList([
  for (var i = 0; i < 256; i++)
    (255 * (i / 255 <= 0.04045 ? i / 255 / 12.92 : pow((i / 255 + 0.055) / 1.055, 2.4))).round()
]);

/// Dithering v linearnim svetle: zdroj i paleta se prevedou, vysledek se vrati do puvodnich barev palety.
Frame _ditherLinear(Frame small, DitherCfg cfg) {
  final lin = Frame(small.w, small.h, Uint8List(small.rgba.length));
  for (var i = 0; i < small.rgba.length; i += 4) {
    lin.rgba[i] = _toLinear[small.rgba[i]];
    lin.rgba[i + 1] = _toLinear[small.rgba[i + 1]];
    lin.rgba[i + 2] = _toLinear[small.rgba[i + 2]];
    lin.rgba[i + 3] = 255;
  }
  int toLin(int c) =>
      (_toLinear[(c >> 16) & 255] << 16) | (_toLinear[(c >> 8) & 255] << 8) | _toLinear[c & 255];
  final back = <int, int>{};
  final linPal = <int>[];
  for (final c in cfg.palette) {
    final l = toLin(c);
    linPal.add(l);
    back.putIfAbsent(l, () => c);
  }
  final out = ditherFrame(
    lin,
    DitherCfg(
      algo: cfg.algo,
      palette: linPal,
      strength: cfg.strength,
      patternScale: cfg.patternScale,
      angle: cfg.angle,
      serpentine: cfg.serpentine,
      seed: cfg.seed,
      ox: cfg.ox,
      oy: cfg.oy,
      bias: cfg.bias,
    ),
  );
  for (var i = 0; i < out.rgba.length; i += 4) {
    final key = (out.rgba[i] << 16) | (out.rgba[i + 1] << 8) | out.rgba[i + 2];
    final c = back[key];
    if (c == null) continue;
    out.rgba[i] = (c >> 16) & 255;
    out.rgba[i + 1] = (c >> 8) & 255;
    out.rgba[i + 2] = c & 255;
  }
  return out;
}
