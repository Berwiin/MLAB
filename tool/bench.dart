// Mereni rychlosti vypoctu a otisky vysledku (aby se zrychlenim nic nezmenilo).
// dart compile exe tool/bench.dart -o bench && ./bench foto.jpg out/
import 'dart:io';
import 'dart:typed_data';

import 'package:dithr/engine/frame.dart';
import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/looks.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:image/image.dart' as img;

void main(List<String> a) {
  final im = img.copyResize(img.decodeImage(File(a[0]).readAsBytesSync())!, width: 1080, height: 1920,
      interpolation: img.Interpolation.linear);
  final src = Uint8List.fromList(im.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba));
  final out = Directory(a[1])..createSync(recursive: true);
  final big = a.length > 2;

  void run(String name, Params p, {int outW = 1080, bool video = false}) {
    var best = 1 << 30;
    late Frame f;
    for (var k = 0; k < (big ? 3 : 2); k++) {
      final sw = Stopwatch()..start();
      f = renderFrame(RenderJob(src, 1080, 1920, p, outW, index: 7, time: 0.7, phase: 0.3, video: video));
      final t = sw.elapsedMicroseconds;
      if (t < best) best = t;
    }
    print('BENCH ${name.padRight(14)} ${(best / 1000).toStringAsFixed(1).padLeft(8)} ms');
    final s = resizeBox(f, 270, (270 * f.h / f.w).round());
    final o = BytesBuilder();
    for (var i = 0; i < s.rgba.length; i += 4) {
      o.add([s.rgba[i], s.rgba[i + 1], s.rgba[i + 2]]);
    }
    File('${out.path}/$name.rgb').writeAsBytesSync(o.takeBytes());
  }

  Params film() => Params(tool: 3, pixelSize: 1);
  run('zaklad', film());
  run('vzhled', film()..look = 0);
  run('upravy', film()
    ..contrast = 0.1
    ..temp = 0.2
    ..saturation = 1.2
    ..shadows = 0.2);
  run('dither', Params());
  run('dither540', Params(), outW: 540);
  run('film540', film()..look = 0, outW: 540);
  Params martin() => film()
    ..look = 0
    ..fx = [fxWith('glow', {}), fxWith('halation', {}), fxWith('fgrain', {}, move: true), fxWith('static', {}, move: true)];
  run('martin', martin());
  run('martin540', martin(), outW: 540);
  run('martin360', martin(), outW: 360);
  run('v_vzhled', film()..look = 0, video: true);
  run('v_martin', martin(), video: true);
  run('v_martin540', martin(), outW: 540, video: true);
  run('v_martin360', martin(), outW: 360, video: true);
  for (var i = 0; i < looksFor(2).length; i++) {
    if (i % 3 != 0) continue;
    run('look2_$i', Params(tool: 2, pixelSize: 1)..look = i);
    run('v_look2_$i', Params(tool: 2, pixelSize: 1)..look = i, video: true);
  }
  for (final id in ['lens', 'kaleido', 'mosaic', 'neon', 'sketch', 'thermal', 'anaglyph']) {
    final n = fxById(id).params.first.max.round();
    for (var v = 0; v <= n; v++) {
      run('st_${id}_$v', film()..fx = [fxWith(id, {'variant': v.toDouble()}, move: true)]);
    }
  }
  for (final d in kFx) {
    run('fx_${d.id}', film()..fx = [fxWith(d.id, {}, move: true)]);
  }
}

