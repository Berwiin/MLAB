import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import 'fx_util.dart';

// Pauzovaci papir s rozpitym inkoustem a sledovani objektu (blob tracking).

const List<String> kTraceNames = ['Černý inkoust', 'Barevný', 'Modrý inkoust', 'Červený inkoust'];
const List<String> kTrackNames = ['Světlá místa', 'Tmavá místa', 'Detaily'];
const List<String> kTrackShapes = ['Čtverce', 'Rohy', 'Kruhy', 'Kříže'];
const List<String> kTrackColors = ['Bílá', 'Zelená', 'Červená', 'Žlutá'];

/// Hladky sum 0..255 s velikosti skvrn [cx] x [cy] pixelu.
Uint8List _noise(int w, int h, double cx, double cy, int seed) {
  final gw = (w / cx).ceil() + 2, gh = (h / cy).ceil() + 2;
  final r = Random(seed);
  final g = Uint8List(gw * gh);
  for (var i = 0; i < g.length; i++) {
    g[i] = r.nextInt(256);
  }
  final xi = Int32List(w), xf = Int32List(w);
  int ease(double t) => (t * t * (3 - 2 * t) * 256).round();
  for (var x = 0; x < w; x++) {
    final t = x / cx;
    xi[x] = t.floor();
    xf[x] = ease(t - t.floor());
  }
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final t = y / cy, a = t.floor() * gw, b = a + gw;
    final fy = ease(t - t.floor()), ey = 256 - fy;
    var o = y * w;
    for (var x = 0; x < w; x++) {
      final i = xi[x], fx = xf[x], ex = 256 - fx;
      out[o++] = ((g[a + i] * ex + g[a + i + 1] * fx) * ey + (g[b + i] * ex + g[b + i + 1] * fx) * fy) >> 16;
    }
  }
  return out;
}

/// Mraky bez videt mrizky: dve pootocene vrstvy hladkeho sumu pres sebe, 0..255.
Uint8List _cloud(int w, int h, double cell, int seed) {
  final r = Random(seed);
  final g = Uint8List(65536);
  for (var i = 0; i < g.length; i++) {
    g[i] = r.nextInt(256);
  }
  final out = Uint8List(w * h);
  // souradnice v 1/65536 bunky
  final ca = (cos(0.6) / cell * 65536).round(), sa = (sin(0.6) / cell * 65536).round();
  final cb = (cos(-0.35) / cell * 0.57 * 65536).round(), sb = (sin(-0.35) / cell * 0.57 * 65536).round();
  final ease = Uint16List(256);
  for (var i = 0; i < 256; i++) {
    final t = i / 256;
    ease[i] = (t * t * (3 - 2 * t) * 256).round();
  }
  int at(int u, int v) {
    final x = (u >> 16) & 255, y = (v >> 16) & 255, x1 = (x + 1) & 255, y1 = ((y + 1) & 255) << 8, y0 = y << 8;
    final fx = ease[(u >> 8) & 255], fy = ease[(v >> 8) & 255];
    return ((g[y0 + x] * (256 - fx) + g[y0 + x1] * fx) * (256 - fy) + (g[y1 + x] * (256 - fx) + g[y1 + x1] * fx) * fy) >> 16;
  }

  var o = 0;
  for (var y = 0; y < h; y++) {
    var ua = -sa * y + (1 << 30), va = ca * y + (1 << 30), ub = -sb * y + (3 << 28), vb = cb * y + (5 << 28);
    for (var x = 0; x < w; x++) {
      out[o++] = (at(ua, va) + at(ub, vb)) >> 1;
      ua += ca;
      va += sa;
      ub += cb;
      vb += sb;
    }
  }
  return out;
}

/// Pauzovaci papir: inkoust se rozpije do vlaken, na hranach se hromadi a uprostred je nerovny.
void fxTracePaper(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, u = max(0.2, c.u);
  final variant = (p['variant'] ?? 0).round();
  final bleed = p['amount'] ?? 0.5, paper = p['paper'] ?? 0.5, spots = p['spots'] ?? 0.4;
  final soft = boxBlur(f.rgba, w, h, max(1, ((0.6 + bleed * 2.2) * u).round()));
  final wide = boxBlur(f.rgba, w, h, max(2, ((3 + bleed * 13) * u).round()));
  final s = c.seed * 131;
  final fine = _noise(w, h, max(1.0, 1.6 * u), max(1.0, 1.6 * u), 11 + s);
  final mid = _cloud(w, h, max(2.0, 5 * u), 12 + s);
  final big = _cloud(w, h, max(4.0, 60 * u), 13 + s);
  final fibH = _noise(w, h, max(3.0, 46 * u), max(1.0, 1.7 * u), 14 + s);
  final fibV = _noise(w, h, max(1.0, 1.7 * u), max(3.0, 46 * u), 15 + s);
  // hustota inkoustu podle tmavosti, ostrejsi nez fotka
  final tone = table256((v) {
    final t = ((v - 34) / 186).clamp(0.0, 1.0);
    return 256 * (t * t * (3 - 2 * t) * 0.72 + t * 0.24);
  });
  final ink = const [
    [30, 28, 32],
    [0, 0, 0],
    [26, 44, 128],
    [150, 26, 34],
  ][clampInt(variant, 0, 3)];
  final kb = (bleed * 256).round(), kp = (paper * 256).round(), ks = (spots * 256).round();
  final d = f.rgba;
  // o kolik vlakna odtahnou inkoust do stran
  final pull = ((0.5 + bleed * 4) * u * 256 / 60).round();
  final n = w * h;
  for (var i = 0, px = 0, py = 0; i < n; i++, px++) {
    if (px == w) {
      px = 0;
      py++;
    }
    final o = i * 4;
    var qx = px + (((mid[i] - 128) * 2 + fibH[i] - 128) * pull >> 9), qy = py + (((128 - mid[n - 1 - i]) * 2 + fibV[i] - 128) * pull >> 9);
    if (qx < 0) qx = 0;
    if (qx >= w) qx = w - 1;
    if (qy < 0) qy = 0;
    if (qy >= h) qy = h - 1;
    final m = (qy * w + qx) * 4;
    final r = soft[m], g = soft[m + 1], b = soft[m + 2];
    final dark = 255 - ((r * 77 + g * 150 + b * 29) >> 8);
    final far = 255 - ((wide[o] * 77 + wide[o + 1] * 150 + wide[o + 2] * 29) >> 8);
    // inkoust leze do okoli, vlakna ho pousti nerovnomerne
    var e = dark + (((mid[i] - 128) * kb) >> 10) + (((fine[i] - 128) * kb) >> 10);
    if (far > dark) e += ((far - dark) * kb * (90 + mid[i])) >> 16;
    var a = tone[clampInt(e, 0, 255)];
    if (dark > far) a += ((dark - far) * (60 + kb)) >> 8; // na hranach se inkoust hromadi
    a -= (a * ks * (big[i] * 2 + fine[i])) >> 18; // nerovny naton
    if (a > 256) a = 256;
    if (a < 0) a = 0;
    // papir: mlecny, s vlakny a mraky
    final grain = ((big[i] - 128) * 22 + (fibH[i] - 128) * 20 + (fibV[i] - 128) * 20 + (fine[i] - 128) * 14) * kp >> 15;
    var pr = 238 + grain, pg = 234 + grain, pb = 222 + grain - (kp >> 5);
    var ir = ink[0], ig = ink[1], ib = ink[2];
    if (variant == 1) {
      // barevny tisk: papirem prosvita puvodni barva
      final m = max(r, max(g, b)), q = m - min<int>(r, min<int>(g, b));
      ir = (r * 170) >> 8;
      ig = (g * 170) >> 8;
      ib = (b * 170) >> 8;
      a = min(256, a + ((q * 190) >> 8));
      pr = (pr * 3 + r) >> 2;
      pg = (pg * 3 + g) >> 2;
      pb = (pb * 3 + b) >> 2;
    }
    final q = 256 - a;
    d[o] = clampInt((pr * q + ir * a) >> 8, 0, 255);
    d[o + 1] = clampInt((pg * q + ig * a) >> 8, 0, 255);
    d[o + 2] = clampInt((pb * q + ib * a) >> 8, 0, 255);
  }
}

// ----- sledovani -----

/// Nalezene misto: stred a rozmery v pixelech.
class TrackBlob {
  final int x, y, w, h;
  const TrackBlob(this.x, this.y, this.w, this.h);
}

/// Najde nejvyraznejsi mista v obraze. [mode]: 0 svetla, 1 tmava, 2 detaily.
List<TrackBlob> findBlobs(Frame f, int mode, int count, double size) {
  final cell = max(2, (min(f.w, f.h) / 80).ceil());
  final gw = max(4, f.w ~/ cell), gh = max(4, f.h ~/ cell);
  final small = resizeForTrack(f, gw, gh);
  final mean = boxBlur(small.rgba, gw, gh, 9);
  int luma(Uint8List d, int i) => (d[i * 4] * 77 + d[i * 4 + 1] * 150 + d[i * 4 + 2] * 29) >> 8;
  final score = Frame.blank(gw, gh);
  for (var i = 0; i < gw * gh; i++) {
    final k = luma(small.rgba, i) - luma(mean, i);
    final v = clampInt(mode == 0 ? k * 2 : (mode == 1 ? -k * 2 : k.abs() * 3), 0, 255);
    score.rgba[i * 4] = v;
    score.rgba[i * 4 + 1] = v;
    score.rgba[i * 4 + 2] = v;
  }
  final sm = boxBlur(score.rgba, gw, gh, 1);
  final v = Int32List(gw * gh);
  for (var i = 0; i < v.length; i++) {
    v[i] = sm[i * 4];
  }
  final out = <TrackBlob>[];
  final gap = max(3, (sqrt(gw * gh / max(4, count)) * 0.55).round());
  while (out.length < count) {
    var best = 14, at = -1;
    for (var i = 0; i < v.length; i++) {
      if (v[i] > best) {
        best = v[i];
        at = i;
      }
    }
    if (at < 0) break;
    final cx = at % gw, cy = at ~/ gw;
    // rozsah skvrny: dokud je kolem dost silna
    var x0 = cx, x1 = cx, y0 = cy, y1 = cy;
    final lim = best * 0.45;
    while (x0 > 0 && cx - x0 < gap && v[cy * gw + x0 - 1] > lim) {
      x0--;
    }
    while (x1 < gw - 1 && x1 - cx < gap && v[cy * gw + x1 + 1] > lim) {
      x1++;
    }
    while (y0 > 0 && cy - y0 < gap && v[(y0 - 1) * gw + cx] > lim) {
      y0--;
    }
    while (y1 < gh - 1 && y1 - cy < gap && v[(y1 + 1) * gw + cx] > lim) {
      y1++;
    }
    out.add(TrackBlob(
        ((x0 + x1 + 1) * f.w / gw / 2).round(),
        ((y0 + y1 + 1) * f.h / gh / 2).round(),
        max(4, ((x1 - x0 + 2) * f.w / gw * size).round()),
        max(4, ((y1 - y0 + 2) * f.h / gh * size).round())));
    for (var y = max(0, cy - gap); y <= min(gh - 1, cy + gap); y++) {
      v.fillRange(y * gw + max<int>(0, cx - gap), y * gw + min<int>(gw - 1, cx + gap) + 1, 0);
    }
  }
  return out;
}

/// Rychle zmenseni: prumer nekolika bodu z kazde bunky.
Frame resizeForTrack(Frame s, int w, int h) {
  final out = Frame.blank(w, h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var r = 0, g = 0, b = 0;
      for (var k = 0; k < 9; k++) {
        final sx = min(s.w - 1, ((x + (k % 3 + 0.5) / 3) * s.w / w).floor());
        final sy = min(s.h - 1, ((y + (k ~/ 3 + 0.5) / 3) * s.h / h).floor());
        final i = (sy * s.w + sx) * 4;
        r += s.rgba[i];
        g += s.rgba[i + 1];
        b += s.rgba[i + 2];
      }
      final o = (y * w + x) * 4;
      out.rgba[o] = r ~/ 9;
      out.rgba[o + 1] = g ~/ 9;
      out.rgba[o + 2] = b ~/ 9;
      out.rgba[o + 3] = 255;
    }
  }
  return out;
}

const Map<String, List<int>> _font = {
  '0': [7, 5, 5, 5, 7], '1': [2, 6, 2, 2, 7], '2': [7, 1, 7, 4, 7], '3': [7, 1, 7, 1, 7], '4': [5, 5, 7, 1, 1], //
  '5': [7, 4, 7, 1, 7], '6': [7, 4, 7, 5, 7], '7': [7, 1, 1, 1, 1], '8': [7, 5, 7, 5, 7], '9': [7, 5, 7, 1, 7], //
  '.': [0, 0, 0, 0, 2], ',': [0, 0, 0, 2, 4], ' ': [0, 0, 0, 0, 0],
};

/// Sledovani: ramecky, cisla a spojnice kolem vyraznych mist, jako pocitacove videni.
void fxTracking(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, d = f.rgba;
  final blobs = findBlobs(f, (p['variant'] ?? 0).round(), (p['count'] ?? 14).round(), p['size'] ?? 1);
  final col = const [0xFFFFFF, 0x39FF5A, 0xFF3030, 0xFFE93A][clampInt((p['color'] ?? 0).round(), 0, 3)];
  final cr = col >> 16 & 255, cg = col >> 8 & 255, cb = col & 255;
  final shape = (p['shape'] ?? 0).round();
  final t = max(1, (1.7 * c.u).round());

  void fill(int x0, int y0, int x1, int y1, [int a = 256]) {
    x0 = max(0, x0);
    y0 = max(0, y0);
    x1 = min(w, x1);
    y1 = min(h, y1);
    final q = 256 - a;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final i = (y * w + x) * 4;
        d[i] = (d[i] * q + cr * a) >> 8;
        d[i + 1] = (d[i + 1] * q + cg * a) >> 8;
        d[i + 2] = (d[i + 2] * q + cb * a) >> 8;
      }
    }
  }

  // uvnitr ramecku negativ
  if ((p['invert'] ?? 0) >= 0.5) {
    for (final b in blobs) {
      for (var y = max(0, b.y - b.h ~/ 2); y < min(h, b.y + b.h ~/ 2); y++) {
        for (var x = max(0, b.x - b.w ~/ 2); x < min(w, b.x + b.w ~/ 2); x++) {
          if (shape == 2 && (x - b.x) * (x - b.x) * b.h * b.h + (y - b.y) * (y - b.y) * b.w * b.w > b.w * b.w * b.h * b.h ~/ 4) continue;
          final i = (y * w + x) * 4;
          d[i] = 255 - d[i];
          d[i + 1] = 255 - d[i + 1];
          d[i + 2] = 255 - d[i + 2];
        }
      }
    }
  }
  // spojnice ke dvema nejblizsim
  if ((p['lines'] ?? 1) >= 0.5) {
    final done = <int>{};
    for (var i = 0; i < blobs.length; i++) {
      final near = [for (var j = 0; j < blobs.length; j++) if (j != i) j]
        ..sort((a, b) {
          int q(int k) => (blobs[k].x - blobs[i].x) * (blobs[k].x - blobs[i].x) + (blobs[k].y - blobs[i].y) * (blobs[k].y - blobs[i].y);
          return q(a).compareTo(q(b));
        });
      for (final j in near.take(2)) {
        if (!done.add(min(i, j) * 1000 + max(i, j))) continue;
        final a = blobs[i], b = blobs[j];
        final n = max(1, max((a.x - b.x).abs(), (a.y - b.y).abs()));
        final thin = max(1, t ~/ 2);
        for (var k = 0; k <= n; k += thin) {
          final x = a.x + (b.x - a.x) * k ~/ n, y = a.y + (b.y - a.y) * k ~/ n;
          fill(x, y, x + thin, y + thin, 170);
        }
      }
    }
  }
  final px = max(1, (2 * c.u).round());
  for (final b in blobs) {
    final x0 = b.x - b.w ~/ 2, y0 = b.y - b.h ~/ 2, x1 = x0 + b.w, y1 = y0 + b.h;
    switch (shape) {
      case 1: // jen rohy
        final k = max(t * 2, min(b.w, b.h) ~/ 4);
        for (final (x, y, sx, sy) in [(x0, y0, 1, 1), (x1, y0, -1, 1), (x0, y1, 1, -1), (x1, y1, -1, -1)]) {
          fill(min(x, x + sx * k), min(y, y + sy * t), max(x, x + sx * k), max(y, y + sy * t));
          fill(min(x, x + sx * t), min(y, y + sy * k), max(x, x + sx * t), max(y, y + sy * k));
        }
      case 2: // kruh
        final rx = b.w / 2, ry = b.h / 2;
        final n = max(24, (max(rx, ry) * 6.5).round());
        for (var k = 0; k < n; k++) {
          final x = (b.x + cos(k * 2 * pi / n) * rx).round(), y = (b.y + sin(k * 2 * pi / n) * ry).round();
          fill(x, y, x + t, y + t);
        }
      case 3: // kriz
        final k = max(t * 3, min(b.w, b.h) ~/ 3);
        fill(b.x - k, b.y - t ~/ 2, b.x + k, b.y - t ~/ 2 + t);
        fill(b.x - t ~/ 2, b.y - k, b.x - t ~/ 2 + t, b.y + k);
      default:
        fill(x0, y0, x1, y0 + t);
        fill(x0, y1 - t, x1, y1);
        fill(x0, y0 + t, x0 + t, y1 - t);
        fill(x1 - t, y0 + t, x1, y1 - t);
    }
    if ((p['text'] ?? 1) < 0.5) continue;
    // souradnice stredu, vzdy v meritku sirky 900, aby byly stejne v nahledu i exportu
    final label = '${(b.x / c.u).round()},${(b.y / c.u).round()}';
    var x = x0;
    final y = y0 - px * 7 < 0 ? y1 + px * 2 : y0 - px * 7;
    if (x + label.length * px * 4 > w) x = w - label.length * px * 4;
    for (final ch in label.split('')) {
      final rows = _font[ch]!;
      for (var r = 0; r < 5; r++) {
        for (var q = 0; q < 3; q++) {
          if (rows[r] & (4 >> q) != 0) fill(x + q * px, y + r * px, x + (q + 1) * px, y + (r + 1) * px);
        }
      }
      x += px * 4;
    }
  }
}
