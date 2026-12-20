import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';

// Barevne korekce jako v RNI Films a Labbet: krivky, urovne, HSL a narovnani.

/// Vychozi krivky: 4 kanaly (RGB, R, G, B) po 5 bodech na x = 0, 1/4, 1/2, 3/4, 1.
List<double> identityCurves() => [for (var c = 0; c < 4; c++) ...<double>[0, 0.25, 0.5, 0.75, 1]];

bool curvesActive(List<double> c) {
  if (c.length != 20) return false;
  for (var i = 0; i < 20; i++) {
    if ((c[i] - (i % 5) * 0.25).abs() > 0.004) return true;
  }
  return false;
}

/// Hladka monotonni krivka pres 5 bodu (Fritsch a Carlson), vysledek tabulka 256 hodnot 0..1.
List<double> curveLut(List<double> ys) {
  const n = 5;
  const xs = [0.0, 0.25, 0.5, 0.75, 1.0];
  final d = List<double>.filled(n - 1, 0);
  for (var i = 0; i < n - 1; i++) {
    d[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]);
  }
  final m = List<double>.filled(n, 0);
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (var i = 1; i < n - 1; i++) {
    m[i] = (d[i - 1] * d[i] <= 0) ? 0 : (d[i - 1] + d[i]) / 2;
  }
  for (var i = 0; i < n - 1; i++) {
    if (d[i].abs() < 1e-9) {
      m[i] = 0;
      m[i + 1] = 0;
      continue;
    }
    final a = m[i] / d[i], b = m[i + 1] / d[i];
    final s = a * a + b * b;
    if (s > 9) {
      final t = 3 / sqrt(s);
      m[i] = t * a * d[i];
      m[i + 1] = t * b * d[i];
    }
  }
  final out = List<double>.filled(256, 0);
  for (var k = 0; k < 256; k++) {
    final x = k / 255;
    var i = (x * 4).floor();
    if (i > 3) i = 3;
    final h = xs[i + 1] - xs[i];
    final t = (x - xs[i]) / h;
    final t2 = t * t, t3 = t2 * t;
    final v = (2 * t3 - 3 * t2 + 1) * ys[i] +
        (t3 - 2 * t2 + t) * h * m[i] +
        (-2 * t3 + 3 * t2) * ys[i + 1] +
        (t3 - t2) * h * m[i + 1];
    out[k] = v < 0 ? 0 : (v > 1 ? 1 : v);
  }
  return out;
}

/// Krivky: nejdriv spolecna RGB, pak kazdy kanal zvlast.
void applyCurves(Frame f, List<double> c) {
  final master = curveLut(c.sublist(0, 5));
  final luts = <Uint8List>[];
  for (var ch = 0; ch < 3; ch++) {
    final own = curveLut(c.sublist((ch + 1) * 5, (ch + 2) * 5));
    final t = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      final v = own[(master[i] * 255).round()];
      t[i] = (v * 255).round();
    }
    luts.add(t);
  }
  final px = f.rgba;
  for (var i = 0; i < px.length; i += 4) {
    px[i] = luts[0][px[i]];
    px[i + 1] = luts[1][px[i + 1]];
    px[i + 2] = luts[2][px[i + 2]];
  }
}

bool levelsActive(double black, double white, double mid) =>
    black > 0.002 || white < 0.998 || (mid - 1).abs() > 0.01;

/// Urovne: cerny a bily bod a stredni tony (gama).
void applyLevels(Frame f, double black, double white, double mid) {
  final t = Uint8List(256);
  final span = max(0.01, white - black);
  for (var i = 0; i < 256; i++) {
    var v = (i / 255 - black) / span;
    v = v < 0 ? 0 : (v > 1 ? 1 : v);
    v = pow(v, 1 / max(0.05, mid)).toDouble();
    t[i] = (v * 255).round();
  }
  final px = f.rgba;
  for (var i = 0; i < px.length; i += 4) {
    px[i] = t[px[i]];
    px[i + 1] = t[px[i + 1]];
    px[i + 2] = t[px[i + 2]];
  }
}

/// Barvy HSL: cervena, oranzova, zluta, zelena, akvamarinova, modra, fialova, purpurova.
const List<String> kHslNames = ['Červená', 'Oranžová', 'Žlutá', 'Zelená', 'Akvamarínová', 'Modrá', 'Fialová', 'Purpurová'];
const List<int> kHslColors = [0xE53935, 0xFB8C00, 0xFDD835, 0x43A047, 0x00ACC1, 0x1E88E5, 0x8E24AA, 0xD81B60];
const List<double> _hslCenters = [0, 30, 60, 120, 180, 240, 270, 300];

List<double> identityHsl() => List<double>.filled(24, 0);

bool hslActive(List<double> h) => h.length == 24 && h.any((v) => v.abs() > 0.004);

/// HSL po barvach: posun odstinu, sytosti a jasu jen u vybrane barvy.
/// h[i*3] odstin -1..1 (az 30 stupnu), h[i*3+1] sytost -1..1, h[i*3+2] jas -1..1.
void applyHsl(Frame f, List<double> h) {
  final px = f.rgba;
  for (var i = 0; i < px.length; i += 4) {
    final r = px[i] / 255, g = px[i + 1] / 255, b = px[i + 2] / 255;
    final mx = max(r, max(g, b)), mn = min(r, min(g, b));
    final dlt = mx - mn;
    if (dlt < 0.02) continue; // seda se nemeni
    var l = (mx + mn) / 2;
    var s = dlt / (1 - (2 * l - 1).abs());
    double hue;
    if (mx == r) {
      hue = 60 * (((g - b) / dlt) % 6);
    } else if (mx == g) {
      hue = 60 * ((b - r) / dlt + 2);
    } else {
      hue = 60 * ((r - g) / dlt + 4);
    }
    if (hue < 0) hue += 360;
    // dve sousedni barvy se podeli o vahu
    var k = 7;
    for (var c = 0; c < 8; c++) {
      if (hue >= _hslCenters[c]) k = c;
    }
    final c0 = _hslCenters[k];
    final c1 = k == 7 ? 360.0 : _hslCenters[k + 1];
    final t = (hue - c0) / (c1 - c0);
    final k1 = k == 7 ? 0 : k + 1;
    final w0 = 1 - t, w1 = t;
    final dh = (h[k * 3] * w0 + h[k1 * 3] * w1) * 30;
    final ds = h[k * 3 + 1] * w0 + h[k1 * 3 + 1] * w1;
    final dl = h[k * 3 + 2] * w0 + h[k1 * 3 + 2] * w1;
    if (dh.abs() < 0.01 && ds.abs() < 0.001 && dl.abs() < 0.001) continue;
    hue = (hue + dh) % 360;
    if (hue < 0) hue += 360;
    s = (s * (1 + ds)).clamp(0.0, 1.0).toDouble();
    l = (l + dl * 0.25 * min(1.0, s * 2)).clamp(0.0, 1.0).toDouble();
    // zpet do RGB
    final cc = (1 - (2 * l - 1).abs()) * s;
    final x = cc * (1 - ((hue / 60) % 2 - 1).abs());
    final m = l - cc / 2;
    double rr, gg, bb;
    if (hue < 60) {
      rr = cc;
      gg = x;
      bb = 0;
    } else if (hue < 120) {
      rr = x;
      gg = cc;
      bb = 0;
    } else if (hue < 180) {
      rr = 0;
      gg = cc;
      bb = x;
    } else if (hue < 240) {
      rr = 0;
      gg = x;
      bb = cc;
    } else if (hue < 300) {
      rr = x;
      gg = 0;
      bb = cc;
    } else {
      rr = cc;
      gg = 0;
      bb = x;
    }
    px[i] = clamp255((rr + m) * 255);
    px[i + 1] = clamp255((gg + m) * 255);
    px[i + 2] = clamp255((bb + m) * 255);
  }
}

/// Narovnani o maly uhel: otoci a zvetsi tak, aby v rozich nezustalo prazdno.
Frame straightenFrame(Frame s, double deg) {
  final a = deg * pi / 180;
  final ca = cos(a).abs(), sa = sin(a).abs();
  final w = s.w, h = s.h;
  final k = max((w * ca + h * sa) / w, (w * sa + h * ca) / h);
  final out = Frame.blank(w, h);
  final cx = (w - 1) / 2, cy = (h - 1) / 2;
  final co = cos(-a) / k, si = sin(-a) / k;
  final src = s.rgba, dst = out.rgba;
  for (var y = 0; y < h; y++) {
    final dy = y - cy;
    for (var x = 0; x < w; x++) {
      final dx = x - cx;
      final sx = cx + dx * co - dy * si;
      final sy = cy + dx * si + dy * co;
      final x0 = clampInt(sx.floor(), 0, w - 1), y0 = clampInt(sy.floor(), 0, h - 1);
      final x1 = clampInt(x0 + 1, 0, w - 1), y1 = clampInt(y0 + 1, 0, h - 1);
      final tx = (sx - sx.floorToDouble()).clamp(0.0, 1.0), ty = (sy - sy.floorToDouble()).clamp(0.0, 1.0);
      final o = (y * w + x) * 4;
      for (var c = 0; c < 4; c++) {
        final p0 = src[(y0 * w + x0) * 4 + c] * (1 - tx) + src[(y0 * w + x1) * 4 + c] * tx;
        final p1 = src[(y1 * w + x0) * 4 + c] * (1 - tx) + src[(y1 * w + x1) * 4 + c] * tx;
        dst[o + c] = clamp255(p0 * (1 - ty) + p1 * ty);
      }
    }
  }
  return out;
}
