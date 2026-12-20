import 'algos.dart';
import 'fx.dart';
import 'palettes.dart';
import 'pipeline.dart';

class Preset {
  final String name;
  final Params Function() build;
  const Preset(this.name, this.build);
}

int _pal(String n) => kPalettes.indexWhere((p) => p.name == n);

final List<Preset> kPresets = [
  Preset('Acid Cat', () => Params(
      algo: algoIndex('Floyd Steinberg'), palette: _pal('Acidic'), pixelSize: 3, contrast: 0.15,
      fx: [FxItem('glow')])),
  Preset('Game Boy', () => Params(
      algo: algoIndex('Bayer 4x4'), palette: _pal('Game Boy'), pixelSize: 5, contrast: 0.1,
      fx: [FxItem('lcd')])),
  Preset('Macintosh', () => Params(
      algo: algoIndex('Atkinson'), palette: _pal('Mono'), pixelSize: 2, contrast: 0.2)),
  Preset('Noviny', () => Params(
      algo: algoIndex('Halftone dot'), palette: _pal('Newsprint'), pixelSize: 2, patternScale: 5,
      angle: 45, contrast: 0.2, fx: [FxItem('grain')])),
  Preset('CMYK tisk', () => Params(
      algo: algoIndex('CMYK halftone'), pixelSize: 1.5, patternScale: 6, contrast: 0.1,
      saturation: 1.2, fx: [FxItem('grain', params: {'amount': 0.12, 'mono': 1})])),
  Preset('Rytina', () => Params(
      algo: algoIndex('Line screen'), palette: _pal('Paper'), pixelSize: 2, patternScale: 5, angle: 20)),
  Preset('Šestiúhelníky', () => Params(
      algo: algoIndex('Hex dots'), palette: _pal('Sunset'), pixelSize: 2, patternScale: 6, contrast: 0.1)),
  Preset('Arkáda CRT', () => Params(
      algo: algoIndex('Bayer 8x8'), palette: _pal('Pico 8'), pixelSize: 4,
      fx: [FxItem('crt'), FxItem('scan'), FxItem('glow')])),
  Preset('VHS páska', () => Params(
      algo: algoIndex('Sierra Lite'), palette: _pal('Vaporwave'), pixelSize: 2,
      fx: [FxItem('vhs'), FxItem('chroma'), FxItem('scan')])),
  Preset('Jantarový terminál', () => Params(
      algo: algoIndex('Bayer 4x4'), palette: _pal('Amber CRT'), pixelSize: 3,
      fx: [FxItem('scan'), FxItem('glow'), FxItem('vignette')])),
  Preset('Glitch art', () => Params(
      algo: algoIndex('Stucki'), palette: _pal('Cyberpunk'), pixelSize: 2,
      fx: [FxItem('sort'), FxItem('slices'), FxItem('chroma'), FxItem('jpeg')])),
  Preset('Modrotisk', () => Params(
      algo: algoIndex('Knoll IGN'), palette: _pal('Blueprint'), pixelSize: 2,
      fx: [FxItem('grain')])),
  Preset('Hypnóza', () => Params(
      algo: algoIndex('Spiral'), palette: _pal('Mono'), pixelSize: 2, patternScale: 8, contrast: 0.1)),
  Preset('Západ slunce', () => Params(
      algo: algoIndex('Riemersma'), palette: _pal('Sunset'), pixelSize: 2, contrast: 0.1,
      fx: [FxItem('grain')])),
  Preset('Šumící filmové zrno', () => Params(
      algo: algoIndex('Gradient noise'), palette: _pal('Mono'), pixelSize: 2, anim: 1, animAmount: 0.4)),
  Preset('Barevný cyklus', () => Params(
      algo: algoIndex('Bayer 8x8'), palette: _pal('Vaporwave'), pixelSize: 4, anim: 5, animAmount: 0.3)),
  // inspirace: Retro Dither (MacPaint, Atkinson), Glitche (noci videni, ASCII), DitherLab (blue noise)
  Preset('MacPaint', () => Params(
      algo: algoIndex('Atkinson'), palette: _pal('Mono'), pixelSize: 2, linear: true, contrast: 0.1)),
  Preset('Blue noise mono', () => Params(
      algo: algoIndex('Blue noise'), palette: _pal('Mono'), pixelSize: 2, linear: true)),
  Preset('Noční vidění', () => Params(
      algo: algoIndex('Blue noise'), palette: _pal('Green CRT'), pixelSize: 2, exposure: 0.6, contrast: 0.2,
      fx: [FxItem('glow'), FxItem('grain', params: {'amount': 0.35, 'mono': 1}), FxItem('vignette'), FxItem('scan')])),
  Preset('ASCII terminál', () => Params(
      algo: algoIndex('Threshold'), palette: _pal('Green CRT'), pixelSize: 1,
      fx: [FxItem('ascii'), FxItem('glow')])),
  Preset('Knuth tisk', () => Params(
      algo: algoIndex('Dot diffusion (Knuth)'), palette: _pal('Newsprint'), pixelSize: 2, linear: true)),
  Preset('Duhový tremor', () => Params(
      algo: algoIndex('Floyd Steinberg'), palette: _pal('Pico 8'), pixelSize: 3, anim: 4, animAmount: 0.0)),
];
