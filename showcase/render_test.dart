// Ukazky do README: fotky a snimky driftu projdou skutecnym enginem MLAB.
// Spousti se v GitHub Actions: flutter test showcase/render_test.dart, vysledky jsou v out/.
import 'dart:io';

import 'package:dithr/engine/algos.dart';
import 'package:dithr/engine/frame.dart';
import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/looks.dart';
import 'package:dithr/engine/palettes.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:dithr/engine/presets.dart';
import 'package:dithr/media/media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

int pal(String n) => kPalettes.indexWhere((p) => p.name == n);
int look(int tool, String n) {
  final i = looksFor(tool).indexWhere((l) => l.name.startsWith(n));
  if (i < 0) throw Exception('neznam filtr $n');
  return i;
}

Params preset(String n) => kPresets.firstWhere((p) => p.name == n).build();
Params film(int tool, String name, [List<FxItem> fx = const []]) =>
    Params(tool: tool, pixelSize: 1, look: look(tool, name), fx: [...fx]);

/// Nazev vystupu: fotka, sirka a nastaveni.
Map<String, (String, int, Params)> stills() => {
      // DITHR
      'dithr_city': ('city', 1200, Params(algo: algoIndex('Atkinson'), palette: pal('Neon noir'), pixelSize: 3, contrast: 0.1, fx: [FxItem('glow')])),
      'dithr_car': ('car', 1200, Params(algo: algoIndex('Bayer 4x4'), palette: pal('Vaporwave'), pixelSize: 4, contrast: 0.15)),
      'dithr_balloon': ('balloon', 1200, Params(algo: algoIndex('Floyd Steinberg'), palette: pal('Pico 8'), pixelSize: 4, saturation: 1.3)),
      'dithr_acid': ('car', 1200, preset('Acid Cat')),
      'dithr_gameboy': ('balloon', 1200, preset('Game Boy')),
      'dithr_mac': ('city', 1200, preset('Macintosh')),
      'dithr_cmyk': ('balloon', 1200, preset('CMYK tisk')),
      'dithr_amber': ('city', 1200, preset('Jantarový terminál')),
      'dithr_ascii': ('car', 1200, preset('ASCII terminál')),
      'dithr_blueprint': ('car', 1200, preset('Modrotisk')),
      'dithr_vhs': ('city', 1200, preset('VHS páska')),
      'dithr_sunset': ('balloon', 1200, preset('Šestiúhelníky')),
      // GRAIN
      'grain_city': ('city', 1200, film(1, 'FLM 03', [
          fxWith('fgrain', {'amount': 0.35, 'size': 2}), fxWith('halation', {'thr': 0.55, 'radius': 18, 'intensity': 0.8}),
          fxWith('dust', {'amount': 0.3}), fxWith('border', {'variant': 4, 'size': 0.4})])),
      'grain_car': ('car', 1200, film(1, 'VNTG 03', [
          fxWith('fgrain', {'amount': 0.4, 'size': 2}), fxWith('leak', {'amount': 0.7, 'position': 0.08}),
          fxWith('dust', {'amount': 0.35}), fxWith('border', {'variant': 1, 'size': 0.35})])),
      'grain_balloon': ('balloon', 1200, film(1, 'TRND 03', [
          fxWith('fgrain', {'amount': 0.3, 'size': 1.8}), fxWith('paper', {'variant': 0, 'amount': 0.4}),
          fxWith('border', {'variant': 2, 'size': 0.4, 'fit': 1})])),
      'grain_mono': ('city', 1200, film(1, 'MONO 02', [
          fxWith('fgrain', {'amount': 0.5, 'size': 2.4}), fxWith('border', {'variant': 6, 'size': 0.4})])),
      // INFRA
      'infra_a': ('valley', 1200, film(2, 'Infra 01', [fxWith('fgrain', {'amount': 0.25, 'size': 1.6})])),
      'infra_b': ('valley', 1200, film(2, 'Infra 06', [fxWith('fgrain', {'amount': 0.2})])),
      'infra_c': ('valley', 1200, film(2, 'Infra 07', [fxWith('fgrain', {'amount': 0.2})])),
      // FILM
      'film_city': ('city', 1200, film(3, 'Teal a oranž', [fxWith('halation', {'thr': 0.55}), fxWith('fgrain', {'amount': 0.2})])),
      'film_car': ('car', 1200, film(3, 'Diák 50', [
          fxWith('fgrain', {'amount': 0.2}), fxWith('date', {'day': 23, 'month': 12, 'year': 1998})])),
      'film_balloon': ('balloon', 1200, film(3, 'Zlatá hodinka', [fxWith('bloom', {'intensity': 0.6}), fxWith('fgrain', {'amount': 0.2})])),
      'film_bw': ('car', 1200, film(3, 'ČB 400', [fxWith('fgrain', {'amount': 0.45, 'size': 1.8})])),
      // palety a algoritmy
      for (final n in ['Mono', 'Acidic', 'Game Boy', 'CGA 1', 'Sunset', 'Cyberpunk', 'Ocean', 'Láva', 'Pastel', 'Blueprint', 'Rose gold', 'Matcha'])
        'pal_${kPalettes.indexWhere((p) => p.name == n)}': ('car', 420, Params(algo: algoIndex('Floyd Steinberg'), palette: pal(n), pixelSize: 5, contrast: 0.15)),
      for (final n in ['Floyd Steinberg', 'Atkinson', 'Bayer 4x4', 'Blue noise', 'Halftone dot', 'Hex dots', 'Line screen', 'Concentric rings', 'Spiral', 'Crosshatch', 'Wave modulation', 'Dot diffusion'])
        'alg_${kAlgos.indexWhere((a) => a.name.startsWith(n))}': ('balloon', 420, Params(
            algo: kAlgos.indexWhere((a) => a.name.startsWith(n)), palette: pal('Mono'), pixelSize: 3, patternScale: 7, contrast: 0.2)),
    };

/// Podoby jedouciho videa.
Map<String, Params> videoLooks() => {
      'acid': Params(algo: algoIndex('Bayer 4x4'), palette: pal('Acidic'), pixelSize: 4, exposure: 0.7, contrast: 0.15),
      'noir': Params(algo: algoIndex('Bayer 8x8'), palette: pal('Neon noir'), pixelSize: 4, exposure: 0.2, contrast: 0.2),
      'gameboy': Params(algo: algoIndex('Bayer 4x4'), palette: pal('Game Boy'), pixelSize: 5, exposure: 0.8, contrast: 0.1),
      'grain': film(1, 'VNTG 03', [
        fxWith('fgrain', {'amount': 0.4, 'size': 2}, move: true),
        fxWith('dust', {'amount': 0.45}, move: true),
        fxWith('border', {'variant': 1, 'size': 0.3}),
      ]),
      'mono': film(1, 'MONO 02', [fxWith('fgrain', {'amount': 0.5, 'size': 2.2}, move: true), fxWith('dust', {'amount': 0.4}, move: true), fxWith('border', {'variant': 6, 'size': 0.3})]),
      'film': film(3, 'Teal a oranž', [fxWith('halation', {'thr': 0.55}), fxWith('fgrain', {'amount': 0.2}, move: true)]),
      'vhs': preset('VHS páska')..fx = [fxWith('vhs', {'amount': 0.6}, move: true), fxWith('chroma', {}), fxWith('scan', {})],
    };

void main() {
  final out = Directory('out')..createSync(recursive: true);
  Future<void> write(String n, RenderJob j) async =>
      File('${out.path}/$n.png').writeAsBytesSync(await compute(renderPng, j));

  test('ukazky', () async {
    final src = <String, Frame>{
      for (final n in ['city', 'car', 'balloon', 'valley']) n: decodeToFrame(DecodeJob(File('showcase/photos/$n.jpg').readAsBytesSync(), 1800)),
    };
    File('${out.path}/order.txt').writeAsStringSync(stills().keys.where((k) => k.startsWith('pal_') || k.startsWith('alg_')).join('\n'));
    for (final e in stills().entries) {
      final f = src[e.value.$1]!;
      await write(e.key, RenderJob(f.rgba, f.w, f.h, e.value.$3, e.value.$2));
    }

    // otaceni efektu: cely kruh po deseti stupnich
    final city = src['city']!;
    for (var i = 0; i < 36; i++) {
      final n = i.toString().padLeft(2, '0'), a = i * 10.0;
      await write('rot_slices_$n', RenderJob(city.rgba, city.w, city.h,
          Params(algo: algoIndex('Atkinson'), palette: pal('Neon noir'), pixelSize: 3, contrast: 0.1,
              fx: [fxWith('slices', {'count': 22, 'amount': 60, 'dir': a})]), 600));
      await write('rot_sort_$n', RenderJob(city.rgba, city.w, city.h,
          Params(algo: algoIndex('Floyd Steinberg'), palette: pal('Sunset'), pixelSize: 3, exposure: 0.3,
              fx: [fxWith('sort', {'amount': 0.7, 'low': 0.38, 'high': 0.95, 'dir': a})]), 600));
    }
    // stekani pixelu
    final car = src['car']!;
    for (var i = 0; i < 24; i++) {
      await write('melt_${i.toString().padLeft(2, '0')}', RenderJob(car.rgba, car.w, car.h,
          Params(algo: algoIndex('Floyd Steinberg'), palette: pal('Sunset'), pixelSize: 3, anim: 9, animAmount: 0.7), 600,
          index: i, time: i / 10, phase: i / 24));
    }

    final frames = Directory('drift').existsSync()
        ? (Directory('drift').listSync().whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path)))
        : <File>[];
    for (var i = 0; i < frames.length; i++) {
      final f = decodeToFrame(DecodeJob(frames[i].readAsBytesSync(), 1200));
      for (final e in videoLooks().entries) {
        await write('drift_${e.key}_${i.toString().padLeft(3, '0')}',
            RenderJob(f.rgba, f.w, f.h, e.value, 800, index: i, time: i / 10, phase: i / frames.length));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 40)));
}
