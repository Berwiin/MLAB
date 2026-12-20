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

Uint8List boxBlur(Uint8List src, int w, int h, int r, {int passes = 2}) {
  var a = Uint8List.fromList(src);
  if (r < 1) return a;
  var b = Uint8List(src.length);
  for (var p = 0; p < passes; p++) {
    _blurH(a, b, w, h, r);
    _blurV(b, a, w, h, r);
  }
  return a;
}

void _blurH(Uint8List s, Uint8List d, int w, int h, int r) {
  final win = 2 * r + 1;
  for (var y = 0; y < h; y++) {
    final row = y * w * 4;
    for (var c = 0; c < 4; c++) {
      var sum = 0;
      for (var i = -r; i <= r; i++) {
        sum += s[row + clampInt(i, 0, w - 1) * 4 + c];
      }
      d[row + c] = sum ~/ win;
      for (var x = 1; x < w; x++) {
        sum += s[row + min(w - 1, x + r) * 4 + c] - s[row + max(0, x - r - 1) * 4 + c];
        d[row + x * 4 + c] = sum ~/ win;
      }
    }
  }
}

void _blurV(Uint8List s, Uint8List d, int w, int h, int r) {
  final win = 2 * r + 1;
  for (var x = 0; x < w; x++) {
    for (var c = 0; c < 4; c++) {
      var sum = 0;
      for (var i = -r; i <= r; i++) {
        sum += s[clampInt(i, 0, h - 1) * w * 4 + x * 4 + c];
      }
      d[x * 4 + c] = sum ~/ win;
      for (var y = 1; y < h; y++) {
        sum += s[min(h - 1, y + r) * w * 4 + x * 4 + c] - s[max(0, y - r - 1) * w * 4 + x * 4 + c];
        d[y * w * 4 + x * 4 + c] = sum ~/ win;
      }
    }
  }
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
