import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import 'fx_util.dart';

void fxGlow(Frame f, FxCtx c, P p) {
  final thr = p['thr']! * 255;
  final radius = max(1, (p['radius']! * c.u).round());
  final px = f.rgba;
  final cut = table256((v) => max(0.0, v - thr));
  final bright = Uint8List(px.length);
  for (var i = 0; i < px.length; i += 4) {
    bright[i] = cut[px[i]];
    bright[i + 1] = cut[px[i + 1]];
    bright[i + 2] = cut[px[i + 2]];
    bright[i + 3] = 255;
  }
  final blur = boxBlur(bright, f.w, f.h, radius, passes: 3);
  final k = p['intensity']! * 255 / max(1.0, 255 - thr);
  final add = table256((v) => v * k);
  for (var i = 0; i < px.length; i += 4) {
    px[i] = min255(px[i] + add[blur[i]]);
    px[i + 1] = min255(px[i + 1] + add[blur[i + 1]]);
    px[i + 2] = min255(px[i + 2] + add[blur[i + 2]]);
  }
}

void fxChromatic(Frame f, FxCtx c, P p) {
  final a = p['angle']! * pi / 180;
  final amt = p['amount']! * c.u;
  shiftChannels(f, (cos(a) * amt).round(), (sin(a) * amt).round());
}

void fxScanlines(Frame f, FxCtx c, P p) {
  final period = max(2, (p['period']! * c.u).round());
  final dark = 1 - p['strength']!;
  final off = (p['scroll']! * c.time * period).floor();
  for (var y = 0; y < f.h; y++) {
    if (((y + off) % period) * 2 < period) continue;
    for (var x = 0; x < f.w; x++) {
      final i = (y * f.w + x) * 4;
      f.rgba[i] = (f.rgba[i] * dark).round();
      f.rgba[i + 1] = (f.rgba[i + 1] * dark).round();
      f.rgba[i + 2] = (f.rgba[i + 2] * dark).round();
    }
  }
}

void fxCrt(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final src = Uint8List.fromList(f.rgba);
  final k = p['curve']!;
  final mask = p['mask']!;
  for (var y = 0; y < h; y++) {
    final ny = (y / (h - 1)) * 2 - 1;
    for (var x = 0; x < w; x++) {
      final nx = (x / (w - 1)) * 2 - 1;
      final sx = nx * (1 + ny * ny * k * 0.25);
      final sy = ny * (1 + nx * nx * k * 0.25);
      final px = ((sx + 1) / 2 * (w - 1)).round();
      final py = ((sy + 1) / 2 * (h - 1)).round();
      final i = (y * w + x) * 4;
      if (px < 0 || px >= w || py < 0 || py >= h) {
        f.rgba[i] = 0;
        f.rgba[i + 1] = 0;
        f.rgba[i + 2] = 0;
        continue;
      }
      final j = (py * w + px) * 4;
      final ph = x % 3;
      final boost = 1 - mask;
      f.rgba[i] = clampInt((src[j] * (ph == 0 ? 1.0 : boost + mask * 0.25)).round(), 0, 255);
      f.rgba[i + 1] = clampInt((src[j + 1] * (ph == 1 ? 1.0 : boost + mask * 0.25)).round(), 0, 255);
      f.rgba[i + 2] = clampInt((src[j + 2] * (ph == 2 ? 1.0 : boost + mask * 0.25)).round(), 0, 255);
    }
  }
}

void fxGrain(Frame f, FxCtx c, P p) {
  final rng = Rng(c.seed * 7919 + 13);
  final amt = p['amount']! * 255;
  final mono = p['mono']! > 0.5;
  for (var i = 0; i < f.rgba.length; i += 4) {
    final n = (rng.next() - 0.5) * amt;
    if (mono) {
      f.rgba[i] = clamp255(f.rgba[i] + n);
      f.rgba[i + 1] = clamp255(f.rgba[i + 1] + n);
      f.rgba[i + 2] = clamp255(f.rgba[i + 2] + n);
    } else {
      f.rgba[i] = clamp255(f.rgba[i] + n);
      f.rgba[i + 1] = clamp255(f.rgba[i + 1] + (rng.next() - 0.5) * amt);
      f.rgba[i + 2] = clamp255(f.rgba[i + 2] + (rng.next() - 0.5) * amt);
    }
  }
}

void fxVignette(Frame f, FxCtx c, P p) {
  final s = p['strength']!, soft = p['softness']!;
  final px = f.rgba;
  // ztmaveni zavisi jen na vzdalenosti od stredu: tabulka podle jejiho ctverce
  const n = 2048;
  final tab = Int32List(n + 2);
  for (var i = 0; i < tab.length; i++) {
    final d = sqrt(2 * i / n) / 1.414;
    var t = (d - (1 - soft)) / max(0.001, soft);
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    tab[i] = ((1 - s * t * t) * 4096).round();
  }
  final qx = Float64List(f.w);
  for (var x = 0; x < f.w; x++) {
    final nx = (x / max(1, f.w - 1)) * 2 - 1;
    qx[x] = nx * nx * (n / 2);
  }
  var i = 0;
  for (var y = 0; y < f.h; y++) {
    final ny = (y / max(1, f.h - 1)) * 2 - 1;
    final qy = ny * ny * (n / 2);
    for (var x = 0; x < f.w; x++) {
      final m = tab[(qx[x] + qy).toInt()];
      px[i] = (px[i] * m + 2048) >> 12;
      px[i + 1] = (px[i + 1] * m + 2048) >> 12;
      px[i + 2] = (px[i + 2] * m + 2048) >> 12;
      i += 4;
    }
  }
}

void fxLcdGrid(Frame f, FxCtx c, P p) {
  final cell = c.cell;
  if (cell < 3) return;
  final gap = max(1, (cell * p['gap']!).round());
  final dark = 1 - p['strength']!;
  for (var y = 0; y < f.h; y++) {
    final gy = (y % cell) >= cell - gap;
    for (var x = 0; x < f.w; x++) {
      if (!gy && (x % cell) < cell - gap) continue;
      final i = (y * f.w + x) * 4;
      f.rgba[i] = (f.rgba[i] * dark).round();
      f.rgba[i + 1] = (f.rgba[i + 1] * dark).round();
      f.rgba[i + 2] = (f.rgba[i + 2] * dark).round();
    }
  }
}

void fxOutline(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final thr = p['threshold']! * 255;
  final lum = Float32List(w * h);
  for (var i = 0; i < w * h; i++) {
    lum[i] = luma(f.rgba[i * 4], f.rgba[i * 4 + 1], f.rgba[i * 4 + 2]);
  }
  var dark = c.palette.first;
  var best = 1e9;
  for (final col in c.palette) {
    final l = luma((col >> 16) & 255, (col >> 8) & 255, col & 255);
    if (l < best) {
      best = l;
      dark = col;
    }
  }
  final dr = (dark >> 16) & 255, dg = (dark >> 8) & 255, db = dark & 255;
  final t = max(1, (p['width']! * c.u).round());
  final edge = Uint8List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final a = lum[(y - 1) * w + x - 1], b = lum[(y - 1) * w + x], cc = lum[(y - 1) * w + x + 1];
      final d = lum[y * w + x - 1], e = lum[y * w + x + 1];
      final g = lum[(y + 1) * w + x - 1], hh = lum[(y + 1) * w + x], i = lum[(y + 1) * w + x + 1];
      final gx = (cc + 2 * e + i) - (a + 2 * d + g);
      final gy = (g + 2 * hh + i) - (a + 2 * b + cc);
      if (sqrt(gx * gx + gy * gy) > thr * 4) edge[y * w + x] = 1;
    }
  }
  final src = edge;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var hit = false;
      for (var dy = -(t ~/ 2); dy <= t ~/ 2 && !hit; dy++) {
        for (var dx = -(t ~/ 2); dx <= t ~/ 2; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx >= 0 && nx < w && ny >= 0 && ny < h && src[ny * w + nx] == 1) {
            hit = true;
            break;
          }
        }
      }
      if (hit) {
        final i = (y * w + x) * 4;
        f.rgba[i] = dr;
        f.rgba[i + 1] = dg;
        f.rgba[i + 2] = db;
      }
    }
  }
}
