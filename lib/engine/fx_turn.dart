import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import 'fx.dart';
import 'fx_util.dart';

/// Pouzije efekt otoceny do smeru parametru 'dir' (stupne po smeru hodin, 0 = beze zmeny).
void applyFx(FxDef d, Frame f, FxCtx c, P p) {
  final a = ((p['dir'] ?? 0) % 360 + 360) % 360;
  if (a < 0.25 || a > 359.75) {
    d.apply(f, c, p);
  } else {
    turned(f, a, (g) => d.apply(g, c, p));
  }
}

/// Otoci obraz o -[deg], zavola [work] a zmeny vrati zpatky do puvodni polohy.
/// Pixely, ktere efekt nezmenil, zustanou presne stejne, takze se nic nerozmaze.
/// U 90, 180 a 270 stupnu je prevod bezeztratovy.
void turned(Frame f, double deg, void Function(Frame g) work) {
  final w = f.w, h = f.h;
  var ca = cos(deg * pi / 180), sa = sin(deg * pi / 180);
  final right = (deg / 90 - (deg / 90).round()).abs() < 0.003;
  if (right) {
    ca = ca.roundToDouble();
    sa = sa.roundToDouble();
  }
  final bw = max(1, (w * ca.abs() + h * sa.abs()).ceil() + (right ? 0 : 2));
  final bh = max(1, (w * sa.abs() + h * ca.abs()).ceil() + (right ? 0 : 2));
  final src = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  final g = Frame.blank(bw, bh);
  final buf = g.rgba.buffer.asUint32List(g.rgba.offsetInBytes, bw * bh);

  // mimo obraz se zrcadli okraj, aby se dovnitr neposunula cerna
  int mirror(int v, int n) {
    final m = n * 2;
    var k = v % m;
    if (k < 0) k += m;
    return k < n ? k : m - 1 - k;
  }

  final cx = w / 2, cy = h / 2, bx = bw / 2, by = bh / 2;
  for (var y = 0; y < bh; y++) {
    final qy = y + 0.5 - by;
    for (var x = 0; x < bw; x++) {
      final qx = x + 0.5 - bx;
      final px = mirror((qx * ca - qy * sa + cx).floor(), w);
      final py = mirror((qx * sa + qy * ca + cy).floor(), h);
      buf[y * bw + x] = src[py * w + px];
    }
  }
  final before = Uint32List.fromList(buf);
  work(g);
  for (var y = 0; y < h; y++) {
    final dy = y + 0.5 - cy;
    for (var x = 0; x < w; x++) {
      final dx = x + 0.5 - cx;
      final qx = clampInt((dx * ca + dy * sa + bx).floor(), 0, bw - 1);
      final qy = clampInt((dy * ca - dx * sa + by).floor(), 0, bh - 1);
      final i = qy * bw + qx;
      if (buf[i] != before[i]) src[y * w + x] = buf[i];
    }
  }
}
