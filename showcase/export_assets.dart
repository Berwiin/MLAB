// Vyveze z enginu veci pouzitelne i jinde (repozitar RESOURCES-BY-BERWIN): vzhledy jako LUT,
// ramecky, papir, prach, svetelne uniky, zrno a rastry. Dal je zpracuje tools/mlab.py v tom repozitari.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dithr/engine/algos.dart';
import 'package:dithr/engine/edits.dart';
import 'package:dithr/engine/frame.dart';
import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/looks.dart';
import 'package:dithr/engine/palettes.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:dithr/l10n.dart';
import 'package:dithr/media/media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void save(String name, Frame f) => (File('out/$name.png')..parent.createSync(recursive: true))
    .writeAsBytesSync(img.encodePng(img.Image.fromBytes(width: f.w, height: f.h, bytes: f.rgba.buffer, numChannels: 4)));

Frame solid(int w, int h, int v) {
  final f = Frame.blank(w, h);
  for (var i = 0; i < f.rgba.length; i++) {
    f.rgba[i] = i % 4 == 3 ? 255 : v;
  }
  return f;
}

Frame run(Frame f, List<FxItem> fx) =>
    renderFrame(RenderJob(Uint8List.fromList(f.rgba), f.w, f.h, Params(tool: 3, pixelSize: 1)..fx = fx, f.w));

void main() {
  lang = 'en';

  test('vzhledy jako LUT', () {
    const n = 33;
    final id = Frame.blank(n * n, n);
    for (var b = 0; b < n; b++) {
      for (var g = 0; g < n; g++) {
        for (var r = 0; r < n; r++) {
          final o = (g * n * n + b * n + r) * 4;
          id.rgba[o] = (r * 255 / (n - 1)).round();
          id.rgba[o + 1] = (g * 255 / (n - 1)).round();
          id.rgba[o + 2] = (b * 255 / (n - 1)).round();
          id.rgba[o + 3] = 255;
        }
      }
    }
    final list = <Map<String, Object>>[];
    for (final t in [1, 2, 3]) {
      final looks = looksFor(t);
      for (var i = 0; i < looks.length; i++) {
        final p = Params(tool: t, pixelSize: 1)..look = i;
        final name = '${t}_${i.toString().padLeft(3, '0')}';
        save('lut/$name', renderFrame(RenderJob(Uint8List.fromList(id.rgba), id.w, id.h, p, id.w)));
        list.add({'file': name, 'tool': kTools(t), 'name': looks[i].name, 'en': tr(looks[i].name), 'cat': tr(looks[i].cat)});
      }
    }
    File('out/lut.json').writeAsStringSync(jsonEncode(list));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('prekryvy', () {
    // kazdy na cerne i na bile, z rozdilu se dopocita pruhlednost
    void both(String name, int w, int h, List<FxItem> Function() fx) {
      save('over/${name}__b', run(solid(w, h, 0), fx()));
      save('over/${name}__w', run(solid(w, h, 255), fx()));
    }

    const frames = ['preview', 'window', 'instant', 'paper', 'negative', 'thin_white', 'contact_sheet', 'old_print', 'round_corners', 'slide_mount'];
    const sizes = {'3x2': (1800, 1200), '2x3': (1200, 1800), '1x1': (1500, 1500), '9x16': (1080, 1920)};
    for (var v = 0; v < frames.length; v++) {
      for (final s in sizes.entries) {
        both('frame_${frames[v]}_${s.key}', s.value.$1, s.value.$2, () => [fxWith('border', {'variant': v * 1.0})]);
      }
    }
    for (var v = 0; v < 10; v++) {
      both('dust_light_$v', 1800, 1200, () => [fxWith('dust', {'variant': v * 1.0, 'amount': 0.6, 'tone': 1})]);
      if (v < 4) both('dust_dark_$v', 1800, 1200, () => [fxWith('dust', {'variant': v * 1.0, 'amount': 0.6, 'tone': -1})]);
    }
    both('scanlines', 1920, 1080, () => [fxWith('scan', {})]);
    both('lcd_grid', 1200, 1200, () => [fxWith('lcd', {})]);
    both('vignette', 1800, 1200, () => [fxWith('vignette', {'strength': 0.8})]);
    both('overscan', 1440, 1080, () => [fxWith('overscan', {'amount': 0.8})]);
    both('banding', 1920, 1080, () => [fxWith('banding', {'amount': 0.8})]);
  }, timeout: const Timeout(Duration(minutes: 9)));

  test('textury', () {
    const papers = ['bristol', 'kraft', 'newsprint', 'watercolor', 'cardboard'];
    for (var v = 0; v < 5; v++) {
      save('tex/paper_${papers[v]}', run(solid(2000, 2000, 255), [fxWith('paper', {'variant': v * 1.0, 'amount': 1})]));
    }
    save('tex/trace_paper', run(solid(2000, 2000, 255), [fxWith('trace', {'paper': 1.0, 'spots': 0.6})]));
    for (final (n, s) in [('fine', 1.0), ('medium', 1.8), ('coarse', 3.0)]) {
      save('tex/grain_$n', run(solid(2000, 2000, 128), [fxWith('fgrain', {'amount': 0.8, 'size': s})]));
    }
    save('tex/tv_static', run(solid(1440, 1080, 128), [fxWith('static', {})]));
    for (var i = 0; i < 8; i++) {
      save('tex/light_leak_${i + 1}', run(solid(1800, 1200, 0), [fxWith('leak', {'amount': 1, 'position': (i * 0.137 + 0.05) % 1, 'hue': (i * 0.29) % 1})]));
    }
  }, timeout: const Timeout(Duration(minutes: 9)));

  test('seznamy', () {
    File('out/names.json').writeAsStringSync(jsonEncode({
      'palettes': [for (final p in kPalettes) {'name': tr(p.name), 'colors': p.colors}],
      'algos': [for (final a in kAlgos) {'name': a.name, 'group': tr(a.group)}],
      'fx': [for (final d in kFx) {'id': d.id, 'name': tr(d.name), 'group': tr(d.group)}],
      'edits': kGrainEdits.length,
    }));
    // kazdy efekt na stejnem aute, at je z ceho vybirat
    final car = decodeToFrame(DecodeJob(File('showcase/photos/car.jpg').readAsBytesSync(), 640));
    for (final d in kFx) {
      save('fx/${d.id}', run(car, [fxWith(d.id, {})]));
    }
  }, timeout: const Timeout(Duration(minutes: 9)));
}

String kTools(int t) => const ['DITHR', 'GRAIN', 'INFRA', 'FILM'][t];
