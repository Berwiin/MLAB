import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import 'fx_util.dart';

// Efekty z M-POWERPLAY-FX (zivy obraz analogove kamery) prevedene do MLAB.
// Vsechny jsou rychle: bezi i nazivo ve fotaku.

const List<String> kLensNames = ['Rybí oko', 'Kukátko', 'Vyboulení', 'Štípnutí', 'Vír', 'Pod vodou'];
const List<String> kKaleidoNames = ['4 díly', 'Trojcípé', 'Šesticípé', 'Osmicípé', 'Dvanácticípé', 'Dlaždice', 'Tunel'];
const List<String> kMosaicNames = ['Čtverce', 'Šestiúhelníky', 'Trojúhelníky', 'Kosočtverce', 'Cihly', 'LED stěna', 'Kruhy'];
const List<String> kNeonNames = ['Duha', 'Modrý', 'Růžový', 'Zelený', 'Bílý'];
const List<String> kSketchNames = ['Tužka', 'Křída', 'Plán', 'Komiks'];
const List<String> kThermalNames = ['Termokamera', 'Noční vidění', 'Rentgen', 'Žár'];
const List<String> k3dNames = ['Červená a azurová', 'Zelená a purpurová'];

/// Posun obrazu: [at] pro bod (x, y) vrati, odkud se vezme barva. Stred je 0, kratsi polovina strany je 1.
/// Pocita se v hrube mrizce a mezi uzly se prolozi, proto je to rychle.
void _warp(Frame f, void Function(Float64List p) at, {bool mirror = false}) {
  const cell = 8;
  final w = f.w, h = f.h;
  final half = min(w, h) / 2;
  final gw = (w + cell - 1) ~/ cell + 1, gh = (h + cell - 1) ~/ cell + 1;
  final gx = Int32List(gw * gh), gy = Int32List(gw * gh);
  final p = Float64List(2);
  for (var j = 0; j < gh; j++) {
    for (var i = 0; i < gw; i++) {
      p[0] = (i * cell - w / 2) / half;
      p[1] = (j * cell - h / 2) / half;
      at(p);
      gx[j * gw + i] = ((p[0] * half + w / 2).clamp(-w * 4.0, w * 5.0) * 1024).round();
      gy[j * gw + i] = ((p[1] * half + h / 2).clamp(-h * 4.0, h * 5.0) * 1024).round();
    }
  }
  int fold(int v, int n) {
    final m = 2 * n;
    var k = v % m;
    if (k < 0) k += m;
    return k < n ? k : m - 1 - k;
  }

  final dst = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  final src = Uint32List.fromList(dst);
  for (var y = 0; y < h; y++) {
    final j = y ~/ cell, ty = y % cell, uy = cell - ty;
    var o = y * w;
    for (var i = 0; i + 1 < gw; i++) {
      final a = j * gw + i, b = min(gh - 1, j + 1) * gw + i;
      var sx = (gx[a] * uy + gx[b] * ty) ~/ cell, sy = (gy[a] * uy + gy[b] * ty) ~/ cell;
      final ex = (gx[a + 1] * uy + gx[b + 1] * ty) ~/ cell, ey = (gy[a + 1] * uy + gy[b + 1] * ty) ~/ cell;
      final dx = (ex - sx) ~/ cell, dy = (ey - sy) ~/ cell;
      final n = min(cell, w - i * cell);
      for (var k = 0; k < n; k++) {
        var qx = sx >> 10, qy = sy >> 10;
        if (qx < 0 || qx >= w) qx = mirror ? fold(qx, w) : (qx < 0 ? 0 : w - 1);
        if (qy < 0 || qy >= h) qy = mirror ? fold(qy, h) : (qy < 0 ? 0 : h - 1);
        dst[o++] = src[qy * w + qx];
        sx += dx;
        sy += dy;
      }
    }
  }
}

/// Cocky: rybi oko, dverni kukatko, vybouleni, stipnuti, vir a voda.
void fxLens(Frame f, FxCtx c, P p) {
  final kind = p['variant']!.round();
  final a = p['amount']!;
  final far = (f.w * f.w + f.h * f.h) / (min(f.w, f.h) * min(f.w, f.h)); // ctverec vzdalenosti rohu
  _warp(f, (q) {
    final x = q[0], y = q[1], r2 = x * x + y * y;
    var g = 1.0;
    switch (kind) {
      case 0: // rohy zustanou na miste, stred se zvetsi
        g = 1 - a * 0.75 + a * 0.75 * r2 / far;
      case 1:
        g = 0.42 + (r2 * 0.32 + r2 * r2 * 0.24) * (0.5 + a);
      case 2:
        if (r2 < 1) g = max(0.15, 1 - (1 - r2) * a * 0.85);
      case 3:
        if (r2 < 1) g = 1 + (1 - r2) * a * 1.4;
      case 4:
        final d = 1.25 - sqrt(r2);
        if (d > 0) {
          final t = d * d * a * 4, co = cos(t), si = sin(t);
          q[0] = x * co - y * si;
          q[1] = x * si + y * co;
        }
        return;
      default:
        q[0] = x + sin(y * 7 + c.time * 2.2) * a * 0.09;
        q[1] = y + sin(x * 7 + c.time * 1.5) * a * 0.09;
        return;
    }
    q[0] = x * g;
    q[1] = y * g;
  });
  if (kind == 1) {
    // kukatko: kulaty vyhled, okolo tma
    final half = min(f.w, f.h) / 2, px = f.rgba;
    var i = 0;
    for (var y = 0; y < f.h; y++) {
      final dy = (y - f.h / 2) / half;
      for (var x = 0; x < f.w; x++) {
        final dx = (x - f.w / 2) / half, r2 = dx * dx + dy * dy;
        if (r2 > 0.8) {
          final k = r2 > 0.96 ? 0 : ((0.96 - r2) * 1600).toInt();
          px[i] = (px[i] * k) >> 8;
          px[i + 1] = (px[i + 1] * k) >> 8;
          px[i + 2] = (px[i + 2] * k) >> 8;
        }
        i += 4;
      }
    }
  }
}

double _tri(double v, double n) {
  final k = v % (2 * n);
  return k < n ? k : 2 * n - k;
}

/// Kaleidoskop: zrcadla kolem stredu, dlazdice nebo tunel. Rychlost ho v case otaci.
void fxKaleido(Frame f, FxCtx c, P p) {
  final kind = p['variant']!.round();
  final size = p['size']!, turn = p['angle']! * pi / 180 + c.time * p['speed']! * 0.8;
  const parts = [2, 3, 6, 8, 12];
  _warp(f, mirror: true, (q) {
    final x = q[0], y = q[1];
    if (kind < 5) {
      final r = sqrt(x * x + y * y) / size;
      final seg = pi / parts[kind];
      final t = _tri(atan2(y, x) + pi * 4 + turn, seg) + turn * 0.6 - pi / 2; // klin miri nahoru
      q[0] = r * cos(t);
      q[1] = r * sin(t);
    } else if (kind == 5) {
      final s = 0.8 * size;
      q[0] = (_tri(x + s / 2 + 40 * s, s) * 2 - s) * 0.9;
      q[1] = (_tri(y + s / 2 + 40 * s, s) * 2 - s) * 0.9;
    } else {
      final r = sqrt(x * x + y * y) + 0.001;
      final z = _tri(0.35 * size / (r + 0.06) + c.time * p['speed']! * 0.5 + 10, 0.9);
      q[0] = x * z / r;
      q[1] = y * z / r;
    }
  });
}

/// Mozaika: obraz slozeny z tvaru, kazdy ma prumernou barvu sveho mista.
void fxMosaic(Frame f, FxCtx c, P p) {
  final kind = p['variant']!.round();
  final w = f.w, h = f.h, px = f.rgba;
  final s = max(4, (p['size']! * c.u).round());
  final gap = p['gap']!;
  // prumerne barvy v jemnejsi mrizce, tvary si z ni berou barvu stredu
  final t = max(1, s ~/ 3);
  final tw = (w + t - 1) ~/ t, th = (h + t - 1) ~/ t;
  final small = Uint8List(tw * th * 4);
  for (var y = 0; y < th; y++) {
    for (var x = 0; x < tw; x++) {
      var r = 0, g = 0, b = 0, n = 0;
      final step = max(1, t ~/ 4);
      for (var yy = y * t; yy < min(h, y * t + t); yy += step) {
        for (var xx = x * t; xx < min(w, x * t + t); xx += step) {
          final i = (yy * w + xx) * 4;
          r += px[i];
          g += px[i + 1];
          b += px[i + 2];
          n++;
        }
      }
      final o = (y * tw + x) * 4;
      small[o] = r ~/ n;
      small[o + 1] = g ~/ n;
      small[o + 2] = b ~/ n;
    }
  }
  final edge = gap * s * 0.22;
  final hexH = s * 1.732;
  var i = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var cx = 0.0, cy = 0.0, d = 1e9; // stred bunky a vzdalenost od jejiho okraje
      switch (kind) {
        case 1: // sestiuhelnik: blizsi ze dvou posunutych mrizek
          final ax = (x / s).roundToDouble() * s, ay = (y / hexH).roundToDouble() * hexH;
          final bx = ((x / s - 0.5).roundToDouble() + 0.5) * s, by = ((y / hexH - 0.5).roundToDouble() + 0.5) * hexH;
          final da = (x - ax) * (x - ax) + (y - ay) * (y - ay), db = (x - bx) * (x - bx) + (y - by) * (y - by);
          cx = da < db ? ax : bx;
          cy = da < db ? ay : by;
          d = (sqrt(max(da, db)) - sqrt(min(da, db))) * 0.6;
        case 2: // trojuhelniky v radach
          final row = (y / s).floor();
          final v = y / s - row;
          var u = x / s + (row.isOdd ? 0.5 : 0);
          final k = u.floor();
          u -= k;
          final up = (u - 0.5).abs() * 2 < v;
          final kx = up ? k + 0.5 : (u < 0.5 ? k.toDouble() : k + 1.0);
          cx = (kx - (row.isOdd ? 0.5 : 0)) * s;
          cy = (row + (up ? 0.66 : 0.33)) * s;
          d = min(((u - 0.5).abs() * 2 - v).abs() * s * 0.45, (up ? 1 - v : v) * s);
        case 3: // kosoctverce
          final a = ((x + y) / s).floor(), b = ((x - y) / s).floor();
          cx = (a + b + 1) * s / 2;
          cy = (a - b) * s / 2;
          final ua = (x + y) / s - a, ub = (x - y) / s - b;
          d = min(min(ua, 1 - ua), min(ub, 1 - ub)) * s * 0.7;
        case 4: // cihly
          final row = (y * 2 / s).floor();
          final u = x / (s * 1.6) + (row.isOdd ? 0.5 : 0);
          final k = u.floor();
          cx = (k + 0.5 - (row.isOdd ? 0.5 : 0)) * s * 1.6;
          cy = (row + 0.5) * s / 2;
          final uu = u - k, v = y * 2 / s - row;
          d = min(min(uu, 1 - uu) * s * 1.6, min(v, 1 - v) * s / 2);
        default: // ctverce, LED a kruhy
          final kx = x ~/ s, ky = y ~/ s;
          cx = (kx + 0.5) * s;
          cy = (ky + 0.5) * s;
          final dx = x + 0.5 - cx, dy = y + 0.5 - cy;
          if (kind == 0) {
            d = s / 2 - max(dx.abs(), dy.abs());
          } else {
            d = s * (kind == 5 ? 0.42 : 0.5) - sqrt(dx * dx + dy * dy) + edge;
          }
      }
      final q = (clampInt(cy.toInt() ~/ t, 0, th - 1) * tw + clampInt(cx.toInt() ~/ t, 0, tw - 1)) * 4;
      // spara mezi tvary ztmavne, u kulatych tvaru je tma kolem
      var k = edge <= 0 && kind < 5 ? 256 : (d >= edge ? 256 : (70 + 186 * max(0.0, d) / max(0.5, edge)).toInt());
      if (kind >= 5 && d < edge) k = kind == 5 ? 30 : 60;
      final lift = kind == 5 && d > s * 0.2 + edge ? 26 : 0;
      px[i] = min255(((small[q] * k) >> 8) + lift);
      px[i + 1] = min255(((small[q + 1] * k) >> 8) + lift);
      px[i + 2] = min255(((small[q + 2] * k) >> 8) + lift);
      i += 4;
    }
  }
}

/// Jas celeho obrazu, mirne zmekceny, aby hrany nebyly ze sumu.
Uint8List _lumaMap(Frame f, int soft) {
  final src = soft > 0 ? boxBlur(f.rgba, f.w, f.h, soft, passes: 1) : f.rgba;
  final out = Uint8List(f.w * f.h);
  for (var i = 0, j = 0; i < out.length; i++, j += 4) {
    out[i] = luma8(src[j], src[j + 1], src[j + 2]);
  }
  return out;
}

/// Neon: z obrazu zustanou jen svitici hrany.
void fxNeon(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, px = f.rgba;
  final kind = p['variant']!.round();
  final gain = ((p['amount']! * 14 + 2) * 16).round();
  final s = max(1, (1.4 * c.u).round());
  final l = _lumaMap(f, s);
  const fixed = [
    [0, 0, 0],
    [40, 150, 255],
    [255, 60, 190],
    [70, 255, 90],
    [235, 245, 255],
  ];
  // duha: barva se otaci podle mista a casu
  final rr = Uint8List(256), rg = Uint8List(256), rb = Uint8List(256);
  for (var k = 0; k < 256; k++) {
    final a = k / 256 * 2 * pi;
    rr[k] = (140 + 115 * cos(a)).round();
    rg[k] = (140 + 115 * cos(a - 2.1)).round();
    rb[k] = (140 + 115 * cos(a + 2.1)).round();
  }
  final spin = (c.time * 60).toInt();
  final col = fixed[clampInt(kind, 0, 4)];
  for (var y = 0; y < h; y++) {
    final up = max(0, y - s) * w, dn = min(h - 1, y + s) * w, row = y * w;
    for (var x = 0; x < w; x++) {
      final gx = l[row + min(w - 1, x + s)] - l[row + max(0, x - s)], gy = l[dn + x] - l[up + x];
      var e = (((gx < 0 ? -gx : gx) + (gy < 0 ? -gy : gy) - 7) * gain) >> 5;
      e = clampInt(e, 0, 330);
      final i = (row + x) * 4;
      // nejsilnejsi hrany prejdou do bile jako trubice
      final hot = e > 210 ? e - 210 : 0;
      if (kind == 0) {
        final k = ((x + y) * 90 ~/ (w + 1) + spin) & 255;
        px[i] = min255(((rr[k] * e) >> 8) + hot + 4);
        px[i + 1] = min255(((rg[k] * e) >> 8) + hot + 3);
        px[i + 2] = min255(((rb[k] * e) >> 8) + hot + 10);
      } else {
        px[i] = min255(((col[0] * e) >> 8) + hot + 4);
        px[i + 1] = min255(((col[1] * e) >> 8) + hot + 3);
        px[i + 2] = min255(((col[2] * e) >> 8) + hot + 10);
      }
    }
  }
}

/// Kresba: tuzka se srafovanim, krida na tabuli, modry plan nebo komiks s plochymi barvami.
void fxSketch(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, px = f.rgba;
  final kind = p['variant']!.round();
  final gain = ((p['amount']! * 10 + 2) * 16).round();
  final s = max(1, (1.2 * c.u).round());
  final l = _lumaMap(f, s);
  final rng = Rng(c.seed * 41 + 3);
  final step = max(3, (7 * c.u).round());
  final flat = table256((v) => ((v / 255 * 4).round() / 4) * 255);
  for (var y = 0; y < h; y++) {
    final up = max(0, y - s) * w, dn = min(h - 1, y + s) * w, row = y * w;
    for (var x = 0; x < w; x++) {
      final gx = l[row + min(w - 1, x + s)] - l[row + max(0, x - s)], gy = l[dn + x] - l[up + x];
      final e = clampInt((((gx < 0 ? -gx : gx) + (gy < 0 ? -gy : gy) - 6) * gain) >> 5, 0, 235);
      final i = (row + x) * 4;
      if (kind == 3) {
        if (e > 110) {
          px[i] = px[i + 1] = px[i + 2] = 14;
        } else {
          px[i] = min255(flat[px[i]] + 14);
          px[i + 1] = min255(flat[px[i + 1]] + 14);
          px[i + 2] = min255(flat[px[i + 2]] + 10);
        }
        continue;
      }
      final n = (rng.nextInt() & 31) - 16;
      final v = l[row + x];
      int r, g, b;
      if (kind == 0) {
        var ink = e;
        if (v < 112 && (x + y) % step < 2) ink += 74;
        if (v < 66 && (x - y + h * step) % step < 2) ink += 74;
        if (v < 34) ink += 50;
        final q = clampInt(232 - ink + n ~/ 2, 18, 246);
        r = q;
        g = q - 3;
        b = q - 12;
      } else {
        final q = e + (e > 24 ? n : n ~/ 4);
        if (kind == 1) {
          r = 34 + q;
          g = 42 + q;
          b = 38 + q;
        } else {
          r = 22 + q;
          g = 62 + q;
          b = 138 + q;
        }
      }
      px[i] = clampInt(r, 0, 255);
      px[i + 1] = clampInt(g, 0, 255);
      px[i + 2] = clampInt(b, 0, 255);
    }
  }
}

/// Termokamera, nocni videni, rentgen a zar: barva podle jasu.
void fxThermal(Frame f, FxCtx c, P p) {
  final kind = p['variant']!.round();
  final amt = (p['amount']! * 256).round(), keep = 256 - amt;
  const ramps = [
    [0x05031A, 0x3A0A7A, 0xB3127A, 0xF2552C, 0xFFC21F, 0xFFFFE6],
    [0x020A03, 0x07360F, 0x16802A, 0x48D25A, 0xA6FFA8, 0xF0FFF0],
    [0xF4FAFF, 0xBCD4E6, 0x7C9DB8, 0x40607E, 0x182C44, 0x050A12],
    [0x000000, 0x2A0400, 0x8A1500, 0xE5560A, 0xFFB52A, 0xFFF6D0],
  ];
  final r = ramps[clampInt(kind, 0, 3)];
  final t = Uint8List(256 * 3);
  for (var v = 0; v < 256; v++) {
    final q = v / 255 * (r.length - 1);
    final a = min(r.length - 2, q.floor()), k = q - a;
    for (var ch = 0; ch < 3; ch++) {
      final sh = 16 - ch * 8;
      t[v * 3 + ch] = (((r[a] >> sh) & 255) * (1 - k) + ((r[a + 1] >> sh) & 255) * k).round();
    }
  }
  final rng = Rng(c.seed * 23 + 9);
  final noise = kind == 1 ? 31 : 0;
  final px = f.rgba;
  for (var i = 0; i < px.length; i += 4) {
    var v = luma8(px[i], px[i + 1], px[i + 2]);
    if (noise > 0) v = clampInt(v + (v >> 2) + (rng.nextInt() & noise) - 8, 0, 255);
    final q = v * 3;
    px[i] = (px[i] * keep + t[q] * amt) >> 8;
    px[i + 1] = (px[i + 1] * keep + t[q + 1] * amt) >> 8;
    px[i + 2] = (px[i + 2] * keep + t[q + 2] * amt) >> 8;
  }
}

/// Obraz pro 3D bryle: kazde oko vidi jinou barvu.
void fxAnaglyph(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, px = f.rgba;
  final src = Uint8List.fromList(px);
  final d = max(1, (p['amount']! * 26 * c.u).round());
  final green = p['variant']!.round() == 1;
  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      final a = (row + max<int>(0, x - d)) * 4, b = (row + min<int>(w - 1, x + d)) * 4, i = (row + x) * 4;
      px[i] = src[a];
      px[i + 1] = src[(green ? a : b) + 1];
      px[i + 2] = src[b + 2];
      if (green) {
        px[i] = src[a];
        px[i + 1] = src[b + 1];
        px[i + 2] = src[a + 2];
      }
    }
  }
}

/// Slaby signal: obraz se vlni, sumi a prejizdi pres nej pas a duha, jako kdyz dron leti za dum.
void fxWeakSignal(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, px = f.rgba;
  final a = p['amount']!;
  final src = Uint8List.fromList(px);
  final rng = Rng(c.seed * 61 + 17);
  final time = c.time;
  final band = ((time * 0.35) % 1.35 - 0.17) * h;
  final mask = a > 0.66 ? 63 : (a > 0.33 ? 31 : 15);
  for (var y = 0; y < h; y++) {
    final v = y / h;
    var off = (sin(v * 60 + time * 9) * 6 + sin(v * 430 + time * 23) * 3) * a * a * c.u;
    if (rng.nextInt() % 1000 < 30 * a) off += (rng.next() - 0.5) * 90 * a * c.u;
    final o = off.round();
    final dark = y > band && y < band + h / 8 ? 34 : (a * 12).round();
    final hum = (sin(v * 7 + time * 3) * a * 14).round();
    final rainbow = v * 30 + time * 6;
    final row = y * w;
    var i = row * 4;
    for (var x = 0; x < w; x++) {
      final j = (row + ((x + o) % w + w) % w) * 4;
      final n = (rng.nextInt() & mask) - (mask >> 1) - dark + hum + (mask >> 2);
      px[i] = clampInt(src[j] + n, 0, 255);
      px[i + 1] = clampInt(src[j + 1] + n, 0, 255);
      px[i + 2] = clampInt(src[j + 2] + n, 0, 255);
      i += 4;
    }
    // duhove prouzky, jemne
    final cr = (sin(rainbow) * 16 * a).round(), cb = (sin(rainbow + 2) * 16 * a).round();
    i = row * 4;
    for (var x = 0; x < w; x++) {
      px[i] = clampInt(px[i] + cr, 0, 255);
      px[i + 2] = clampInt(px[i + 2] + cb, 0, 255);
      i += 4;
    }
  }
}

/// Kyselina: barvy protekaji podle jasu a mista.
void fxAcid(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h, px = f.rgba;
  final amt = (p['amount']! * 200).round();
  final shift = (c.time * p['speed']! * 60).toInt();
  final cr = Int32List(256), cg = Int32List(256), cb = Int32List(256);
  for (var k = 0; k < 256; k++) {
    final a = k / 256 * 2 * pi;
    cr[k] = (cos(a) * amt * 0.7).round();
    cg[k] = (cos(a - 2.1) * amt * 0.7).round();
    cb[k] = (cos(a + 2.1) * amt * 0.7).round();
  }
  var i = 0;
  for (var y = 0; y < h; y++) {
    final oy = y * 160 ~/ h + shift;
    for (var x = 0; x < w; x++) {
      final v = luma8(px[i], px[i + 1], px[i + 2]);
      final k = (v + (v >> 1) + oy + (x * 60 ~/ w)) & 255;
      px[i] = clampInt(px[i] + cr[k], 0, 255);
      px[i + 1] = clampInt(px[i + 1] + cg[k], 0, 255);
      px[i + 2] = clampInt(px[i + 2] + cb[k], 0, 255);
      i += 4;
    }
  }
}
