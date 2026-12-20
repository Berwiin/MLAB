import 'dart:typed_data';

import 'frame.dart';

/// Hledani nejblizsi barvy v palete. Pro velke palety se pouzije tabulka 32x32x32.
class Quant {
  final int n;
  final Int32List pr;
  final Int32List pg;
  final Int32List pb;
  final Float64List pl; // jas barev palety
  Uint8List? _lut;

  Quant(List<int> cols)
      : n = cols.length,
        pr = Int32List(cols.length),
        pg = Int32List(cols.length),
        pb = Int32List(cols.length),
        pl = Float64List(cols.length) {
    for (var i = 0; i < n; i++) {
      pr[i] = (cols[i] >> 16) & 255;
      pg[i] = (cols[i] >> 8) & 255;
      pb[i] = cols[i] & 255;
      pl[i] = luma(pr[i], pg[i], pb[i]);
    }
    if (n > 24) _buildLut();
  }

  void _buildLut() {
    final lut = Uint8List(32768);
    for (var r = 0; r < 32; r++) {
      for (var g = 0; g < 32; g++) {
        for (var b = 0; b < 32; b++) {
          lut[(r << 10) | (g << 5) | b] =
              _search((r << 3) + 4.0, (g << 3) + 4.0, (b << 3) + 4.0);
        }
      }
    }
    _lut = lut;
  }

  int _search(double r, double g, double b) {
    var best = 0;
    var bestD = double.infinity;
    for (var k = 0; k < n; k++) {
      final dr = r - pr[k], dg = g - pg[k], db = b - pb[k];
      final d = dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11;
      if (d < bestD) {
        bestD = d;
        best = k;
      }
    }
    return best;
  }

  int nearest(double r, double g, double b) {
    final lut = _lut;
    if (lut != null) {
      final ri = clamp255(r) >> 3, gi = clamp255(g) >> 3, bi = clamp255(b) >> 3;
      return lut[(ri << 10) | (gi << 5) | bi];
    }
    return _search(r, g, b);
  }
}

class DitherCfg {
  final int algo;
  final List<int> palette;
  final double strength; // 0..1
  final double patternScale; // perioda vzoru v dither pixelech
  final double angle; // stupne
  final bool serpentine;
  final int seed;
  final int ox;
  final int oy;
  final double bias; // prah jasu -1..1, posouva rozhodnuti, chyba se pocita bez nej

  const DitherCfg({
    this.algo = 0,
    this.palette = const [0x000000, 0xFFFFFF],
    this.strength = 1,
    this.patternScale = 6,
    this.angle = 45,
    this.serpentine = true,
    this.seed = 1,
    this.ox = 0,
    this.oy = 0,
    this.bias = 0,
  });
}

const List<List<int>> _b2 = [
  [0, 2],
  [3, 1]
];
const List<List<int>> _b4 = [
  [0, 8, 2, 10],
  [12, 4, 14, 6],
  [3, 11, 1, 9],
  [15, 7, 13, 5]
];

List<List<int>> _bayer(int n) {
  if (n == 2) return _b2;
  if (n == 4) return _b4;
  final h = _bayer(n ~/ 2);
  final m = n ~/ 2;
  final r = List.generate(n, (_) => List.filled(n, 0));
  const add = [
    [0, 2],
    [3, 1]
  ];
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      r[y][x] = h[y % m][x % m] * 4 + add[y ~/ m][x ~/ m];
    }
  }
  return r;
}

final Map<int, List<double>> _bayerCache = {};

/// Normalizovana Bayerova matice (0..1) jako plocha.
List<double> bayerFlat(int n) {
  return _bayerCache.putIfAbsent(n, () {
    final m = _bayer(n);
    final total = n * n;
    return [for (final row in m) for (final v in row) (v + 0.5) / total];
  });
}

double ign(int x, int y) {
  final a = (0.06711056 * x + 0.00583715 * y) % 1.0;
  return (52.9829189 * a) % 1.0;
}

/// Hilbertova krivka: souradnice pro index d v mrizce n x n (n je mocnina dvou).
void d2xy(int n, int d, List<int> out) {
  var t = d, x = 0, y = 0;
  for (var s = 1; s < n; s *= 2) {
    final rx = 1 & (t ~/ 2);
    final ry = 1 & (t ^ rx);
    if (ry == 0) {
      if (rx == 1) {
        x = s - 1 - x;
        y = s - 1 - y;
      }
      final tmp = x;
      x = y;
      y = tmp;
    }
    x += s * rx;
    y += s * ry;
    t ~/= 4;
  }
  out[0] = x;
  out[1] = y;
}
