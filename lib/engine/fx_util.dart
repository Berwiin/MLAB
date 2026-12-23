import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';

typedef P = Map<String, double>;

/// Kontext pro efekty. u je meritko oproti referencni sirce 900 px.
class FxCtx {
  final double u;
  final int cell; // velikost dither pixelu ve vystupnich pixelech
  final int seed;
  final double time; // sekundy
  final List<int> palette;
  const FxCtx({
    this.u = 1,
    this.cell = 1,
    this.seed = 1,
    this.time = 0,
    this.palette = const [0x000000, 0xFFFFFF],
  });
}

/// Rozmazani prumerem ctverce, opakovane (3 pruchody vypadaji jako Gauss).
/// Velky polomer se pocita na zmensenem obrazu: vysledek je stejne hladky a mnohem rychlejsi.
Uint8List boxBlur(Uint8List src, int w, int h, int r, {int passes = 2}) {
  if (r < 1) return Uint8List.fromList(src);
  final win = 2 * r + 1;
  var k = 1;
  while (passes > 1 && k < 16 && win / (k * 2) >= 8 && w ~/ (k * 2) >= 8 && h ~/ (k * 2) >= 8) {
    k *= 2;
  }
  final sw = (w + k - 1) ~/ k, sh = (h + k - 1) ~/ k;
  var a = k == 1 ? Uint8List.fromList(src) : _shrink(src, w, h, k, sw, sh);
  final b = Uint8List(a.length);
  // sirky pruchodu tak, aby soucet odpovidal presne sirce
  final want = win / k;
  var err = 0.0;
  for (var p = 0; p < passes; p++) {
    final rr = max(0, ((want + err - 1) / 2).round());
    err += want - (2 * rr + 1);
    if (rr == 0) continue;
    _blurH(a, b, sw, sh, rr);
    _blurV(b, a, sw, sh, rr);
  }
  return k == 1 ? a : _grow(a, sw, sh, k, w, h);
}

/// Zmenseni k krat prumerem.
Uint8List _shrink(Uint8List s, int w, int h, int k, int sw, int sh) {
  final out = Uint8List(sw * sh * 4);
  final sum = Int32List(sw * 4);
  final full = w ~/ k;
  for (var y = 0; y < sh; y++) {
    sum.fillRange(0, sum.length, 0);
    final y0 = y * k, y1 = min(h, y0 + k);
    for (var yy = y0; yy < y1; yy++) {
      var i = yy * w * 4;
      for (var x = 0; x < sw; x++) {
        final n = x < full ? k : w - full * k;
        var r = 0, g = 0, b = 0;
        for (var q = 0; q < n; q++) {
          r += s[i];
          g += s[i + 1];
          b += s[i + 2];
          i += 4;
        }
        final o = x * 4;
        sum[o] += r;
        sum[o + 1] += g;
        sum[o + 2] += b;
      }
    }
    final row = y * sw * 4, rows = y1 - y0;
    for (var x = 0; x < sw; x++) {
      final n = (x < full ? k : w - full * k) * rows, o = x * 4;
      out[row + o] = sum[o] ~/ n;
      out[row + o + 1] = sum[o + 1] ~/ n;
      out[row + o + 2] = sum[o + 2] ~/ n;
      out[row + o + 3] = 255;
    }
  }
  return out;
}

/// Zvetseni zpatky, bilinearne.
Uint8List _grow(Uint8List s, int sw, int sh, int k, int w, int h) {
  final out = Uint8List(w * h * 4);
  final row = Int32List(sw * 4 + 4); // radek po svislem prechodu, 0..65280
  final x0 = Int32List(w), fx = Int32List(w);
  for (var x = 0; x < w; x++) {
    final t = ((x + 0.5) / k - 0.5).clamp(0.0, sw - 1.0);
    x0[x] = t.floor() * 4;
    fx[x] = ((t - t.floor()) * 256).toInt();
  }
  for (var y = 0; y < h; y++) {
    final t = ((y + 0.5) / k - 0.5).clamp(0.0, sh - 1.0);
    final yi = t.floor();
    final f = ((t - yi) * 256).toInt(), e = 256 - f;
    final p = yi * sw * 4, q = min(sh - 1, yi + 1) * sw * 4;
    final n = sw * 4;
    for (var j = 0; j < n; j++) {
      row[j] = s[p + j] * e + s[q + j] * f;
    }
    for (var j = 0; j < 4; j++) {
      row[n + j] = row[n - 4 + j];
    }
    var o = y * w * 4;
    for (var x = 0; x < w; x++) {
      final i = x0[x], b = fx[x], a = 256 - b;
      out[o] = (row[i] * a + row[i + 4] * b) >> 16;
      out[o + 1] = (row[i + 1] * a + row[i + 5] * b) >> 16;
      out[o + 2] = (row[i + 2] * a + row[i + 6] * b) >> 16;
      out[o + 3] = 255;
      o += 4;
    }
  }
  return out;
}

void _blurH(Uint8List s, Uint8List d, int w, int h, int r) {
  final win = 2 * r + 1;
  final mul = ((1 << 24) + win - 1) ~/ win;
  final last = (w - 1) * 4;
  for (var y = 0; y < h; y++) {
    final row = y * w * 4;
    var sr = 0, sg = 0, sb = 0;
    for (var i = -r; i <= r; i++) {
      final j = row + clampInt(i, 0, w - 1) * 4;
      sr += s[j];
      sg += s[j + 1];
      sb += s[j + 2];
    }
    var o = row;
    for (var x = 0; x < w; x++) {
      d[o] = (sr * mul) >> 24;
      d[o + 1] = (sg * mul) >> 24;
      d[o + 2] = (sb * mul) >> 24;
      d[o + 3] = s[o + 3];
      final a = row + (x + r + 1 < w ? (x + r + 1) * 4 : last);
      final b = row + (x - r > 0 ? (x - r) * 4 : 0);
      sr += s[a] - s[b];
      sg += s[a + 1] - s[b + 1];
      sb += s[a + 2] - s[b + 2];
      o += 4;
    }
  }
}

/// Svisle po radcich (ne po sloupcich), pamet se pak cte popořadě.
void _blurV(Uint8List s, Uint8List d, int w, int h, int r) {
  final win = 2 * r + 1;
  final mul = ((1 << 24) + win - 1) ~/ win;
  final n = w * 4;
  final sum = Int32List(n);
  for (var i = -r; i <= r; i++) {
    final row = clampInt(i, 0, h - 1) * n;
    for (var j = 0; j < n; j++) {
      sum[j] += s[row + j];
    }
  }
  for (var y = 0; y < h; y++) {
    final o = y * n;
    final a = min(h - 1, y + r + 1) * n, b = max(0, y - r) * n;
    for (var j = 0; j < n; j++) {
      final v = sum[j];
      d[o + j] = (v * mul) >> 24;
      sum[j] = v + s[a + j] - s[b + j];
    }
  }
}

/// Tabulka 0..255 -> cele cislo, nahrazuje vypocet pro kazdy pixel.
Int32List table256(double Function(int v) f) {
  final t = Int32List(256);
  for (var i = 0; i < 256; i++) {
    t[i] = f(i).round();
  }
  return t;
}

/// Posune kanaly R a B proti sobe o (dx, dy) pixelu.
void shiftChannels(Frame f, int dx, int dy) {
  final src = Uint8List.fromList(f.rgba);
  final w = f.w, h = f.h;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final rx = clampInt(x - dx, 0, w - 1), ry = clampInt(y - dy, 0, h - 1);
      final bx = clampInt(x + dx, 0, w - 1), by = clampInt(y + dy, 0, h - 1);
      f.rgba[i] = src[(ry * w + rx) * 4];
      f.rgba[i + 2] = src[(by * w + bx) * 4 + 2];
    }
  }
}
