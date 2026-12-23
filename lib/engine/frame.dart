import 'dart:typed_data';

/// Surovy snimek RGBA, 4 bajty na pixel.
class Frame {
  final int w;
  final int h;
  final Uint8List rgba;

  Frame(this.w, this.h, this.rgba);

  factory Frame.blank(int w, int h) => Frame(w, h, Uint8List(w * h * 4));

  Frame copy() => Frame(w, h, Uint8List.fromList(rgba));

  int get length => w * h;
}

@pragma('vm:prefer-inline')
double luma(num r, num g, num b) => 0.299 * r + 0.587 * g + 0.114 * b;

@pragma('vm:prefer-inline')
int clamp255(num v) => v < 0 ? 0 : (v > 255 ? 255 : v.toInt());

/// Jas v celych cislech 0..255.
@pragma('vm:prefer-inline')
int luma8(int r, int g, int b) => (r * 19595 + g * 38470 + b * 7471) >> 16;

@pragma('vm:prefer-inline')
int min255(int v) => v > 255 ? 255 : v;

@pragma('vm:prefer-inline')
double cl(double v) => v < 0 ? 0.0 : (v > 255 ? 255.0 : v);

@pragma('vm:prefer-inline')
int clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

/// Jednoduchy deterministicky generator, rychlejsi nez dart:math Random.
class Rng {
  int _s;
  Rng(int seed) : _s = (seed * 2654435761) & 0xFFFFFFFF {
    if (_s == 0) _s = 0x9E3779B9;
  }

  @pragma('vm:prefer-inline')
  int nextInt() {
    _s ^= (_s << 13) & 0xFFFFFFFF;
    _s ^= _s >> 17;
    _s ^= (_s << 5) & 0xFFFFFFFF;
    return _s & 0xFFFFFFFF;
  }

  /// 0..1
  @pragma('vm:prefer-inline')
  double next() => nextInt() / 4294967296.0;

  int range(int n) => n <= 0 ? 0 : nextInt() % n;
}
