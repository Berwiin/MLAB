import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import '../l10n.dart';

/// Rozliseni malovane masky (ctverec, natahuje se na vystup).
const int kMaskRes = 128;

/// Maska jako ve Photoshopu: malovana oblast, vyber podle barvy, nebo obojí.
class Mask {
  Uint8List? paint; // kMaskRes x kMaskRes, 255 = efekt plne, null = vsude
  bool useColor;
  int color; // 0xRRGGBB
  double tolerance; // 0..1
  double softness; // 0..1
  bool invert;
  int subject; // 0 vse, 1 jen objekt, 2 jen pozadi (podle masky objektu)

  Mask({
    this.paint,
    this.useColor = false,
    this.color = 0xE0201E,
    this.tolerance = 0.25,
    this.softness = 0.15,
    this.invert = false,
    this.subject = 0,
  });

  bool get active => paint != null || useColor || invert || subject != 0;

  String get summary {
    if (!active) return tr('Celý obraz');
    final parts = <String>[];
    if (subject == 1) parts.add(tr('objekt'));
    if (subject == 2) parts.add(tr('pozadí'));
    if (paint != null) parts.add(tr('oblast'));
    if (useColor) parts.add(tr('barva'));
    var s = parts.isEmpty ? tr('Celý obraz') : parts.join(' ${tr('a')} ');
    if (invert) s = '$s, ${tr('obráceně')}';
    return s[0].toUpperCase() + s.substring(1);
  }

  Mask copy() => Mask(
        paint: paint == null ? null : Uint8List.fromList(paint!),
        useColor: useColor,
        color: color,
        tolerance: tolerance,
        softness: softness,
        invert: invert,
        subject: subject,
      );

  Map<String, dynamic> toJson() => {
        'paint': paint == null ? null : base64Encode(paint!),
        'useColor': useColor,
        'color': color,
        'tolerance': tolerance,
        'softness': softness,
        'invert': invert,
        'subject': subject,
      };

  static Mask fromJson(Map<String, dynamic>? j) {
    if (j == null) return Mask();
    Uint8List? paint;
    final s = j['paint'] as String?;
    if (s != null) {
      try {
        final b = base64Decode(s);
        if (b.length == kMaskRes * kMaskRes) paint = b;
      } catch (_) {}
    }
    return Mask(
      paint: paint,
      useColor: (j['useColor'] as bool?) ?? false,
      color: ((j['color'] as num?) ?? 0xE0201E).toInt(),
      tolerance: ((j['tolerance'] as num?) ?? 0.25).toDouble(),
      softness: ((j['softness'] as num?) ?? 0.15).toDouble(),
      invert: (j['invert'] as bool?) ?? false,
      subject: ((j['subject'] as num?) ?? 0).toInt(),
    );
  }
}

/// Nakresli kruh stetcem do masky. x, y jsou 0..1, radius v pixelech masky.
void paintMask(Uint8List m, double x, double y, double radius, {bool erase = false, double hardness = 0.6}) {
  final cx = x * kMaskRes, cy = y * kMaskRes;
  final r = radius < 0.5 ? 0.5 : radius;
  final x0 = clampInt((cx - r).floor(), 0, kMaskRes - 1), x1 = clampInt((cx + r).ceil(), 0, kMaskRes - 1);
  final y0 = clampInt((cy - r).floor(), 0, kMaskRes - 1), y1 = clampInt((cy + r).ceil(), 0, kMaskRes - 1);
  for (var py = y0; py <= y1; py++) {
    for (var px = x0; px <= x1; px++) {
      final dx = px + 0.5 - cx, dy = py + 0.5 - cy;
      final d = (dx * dx + dy * dy) / (r * r);
      if (d > 1) continue;
      final t = d <= hardness ? 1.0 : (1 - d) / (1 - hardness);
      final i = py * kMaskRes + px;
      final v = (t * 255).round();
      if (erase) {
        m[i] = clampInt(m[i] - v, 0, 255);
      } else if (v > m[i]) {
        m[i] = v;
      }
    }
  }
}

/// Sila efektu 0..1 pro kazdy pixel. Barva se testuje na [ref] (obraz pred efektem).
Float32List maskAlpha(Mask m, Frame ref, {Float32List? subject}) {
  final w = ref.w, h = ref.h;
  final a = Float32List(w * h);
  final paint = m.paint;
  final tr = (m.color >> 16) & 255, tg = (m.color >> 8) & 255, tb = m.color & 255;
  final tol = m.tolerance * 0.6;
  final soft = m.softness * 0.4 + 0.001;
  for (var y = 0; y < h; y++) {
    final my = (y + 0.5) / h * kMaskRes - 0.5;
    final y0 = clampInt(my.floor(), 0, kMaskRes - 1), y1 = clampInt(y0 + 1, 0, kMaskRes - 1);
    final fy = my - my.floor();
    for (var x = 0; x < w; x++) {
      var v = 1.0;
      if (paint != null) {
        final mx = (x + 0.5) / w * kMaskRes - 0.5;
        final x0 = clampInt(mx.floor(), 0, kMaskRes - 1), x1 = clampInt(x0 + 1, 0, kMaskRes - 1);
        final fx = mx - mx.floor();
        final top = paint[y0 * kMaskRes + x0] * (1 - fx) + paint[y0 * kMaskRes + x1] * fx;
        final bot = paint[y1 * kMaskRes + x0] * (1 - fx) + paint[y1 * kMaskRes + x1] * fx;
        v = (top * (1 - fy) + bot * fy) / 255;
      }
      if (m.useColor) {
        final i = (y * w + x) * 4;
        final dr = (ref.rgba[i] - tr) / 255, dg = (ref.rgba[i + 1] - tg) / 255, db = (ref.rgba[i + 2] - tb) / 255;
        final d = (dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11);
        final dist = d <= 0 ? 0.0 : sqrt(d);
        var c = 1 - (dist - tol) / soft;
        c = c < 0 ? 0.0 : (c > 1 ? 1.0 : c);
        v *= c;
      }
      if (subject != null && m.subject != 0) {
        final sv = subject[y * w + x];
        v *= m.subject == 1 ? sv : 1 - sv;
      }
      if (m.invert) v = 1 - v;
      a[y * w + x] = v;
    }
  }
  return a;
}

/// Smicha [after] (uz v f) s [before] podle alfy.
void blendMasked(Frame f, Uint8List before, Float32List a) {
  for (var p = 0; p < a.length; p++) {
    final t = a[p];
    if (t >= 0.999) continue;
    final i = p * 4;
    if (t <= 0.001) {
      f.rgba[i] = before[i];
      f.rgba[i + 1] = before[i + 1];
      f.rgba[i + 2] = before[i + 2];
      continue;
    }
    f.rgba[i] = (before[i] + (f.rgba[i] - before[i]) * t).round();
    f.rgba[i + 1] = (before[i + 1] + (f.rgba[i + 1] - before[i + 1]) * t).round();
    f.rgba[i + 2] = (before[i + 2] + (f.rgba[i + 2] - before[i + 2]) * t).round();
  }
}

/// Stetec pro masku sirky w a vysky h (maska objektu). x, y jsou 0..1, radius v pixelech masky.
void paintMaskWH(Uint8List m, int w, int h, double x, double y, double radius, {bool erase = false}) {
  final cx = x * w, cy = y * h;
  final r = radius < 0.5 ? 0.5 : radius;
  final x0 = clampInt((cx - r).floor(), 0, w - 1), x1 = clampInt((cx + r).ceil(), 0, w - 1);
  final y0 = clampInt((cy - r).floor(), 0, h - 1), y1 = clampInt((cy + r).ceil(), 0, h - 1);
  for (var py = y0; py <= y1; py++) {
    for (var px = x0; px <= x1; px++) {
      final dx = px + 0.5 - cx, dy = py + 0.5 - cy;
      final d = (dx * dx + dy * dy) / (r * r);
      if (d > 1) continue;
      final t = d <= 0.6 ? 1.0 : (1 - d) / 0.4;
      final v = (t * 255).round();
      final i = py * w + px;
      if (erase) {
        m[i] = clampInt(m[i] - v, 0, 255);
      } else if (v > m[i]) {
        m[i] = v;
      }
    }
  }
}

/// Obrys masky jako uzavrene cary, body 0..1. Vstup je [renderMaskShape], hodnota v cervenem kanalu.
List<Float32List> maskOutline(Frame f) {
  final w = f.w, h = f.h;
  bool on(int x, int y) => x >= 0 && y >= 0 && x < w && y < h && f.rgba[(y * w + x) * 4] > 127;
  final n = w + 1;
  final next = <int, List<int>>{}; // hrany kolem vyplnenych bodu po smeru hodin
  void edge(int x0, int y0, int x1, int y1) => next.putIfAbsent(y0 * n + x0, () => []).add(y1 * n + x1);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (!on(x, y)) continue;
      if (!on(x, y - 1)) edge(x, y, x + 1, y);
      if (!on(x + 1, y)) edge(x + 1, y, x + 1, y + 1);
      if (!on(x, y + 1)) edge(x + 1, y + 1, x, y + 1);
      if (!on(x - 1, y)) edge(x, y + 1, x, y);
    }
  }
  final loops = <Float32List>[];
  while (next.isNotEmpty) {
    final start = next.keys.first;
    final pts = <int>[start];
    var at = start;
    while (true) {
      final l = next[at];
      if (l == null) break;
      final to = l.removeLast();
      if (l.isEmpty) next.remove(at);
      if (to == start) break;
      // rovne useky jen krajnimi body
      if (pts.length > 1 && to - at == at - pts[pts.length - 2]) {
        pts[pts.length - 1] = to;
      } else {
        pts.add(to);
      }
      at = to;
    }
    if (pts.length < 4) continue;
    final out = Float32List(pts.length * 2);
    for (var i = 0; i < pts.length; i++) {
      out[i * 2] = (pts[i] % n) / w;
      out[i * 2 + 1] = (pts[i] ~/ n) / h;
    }
    loops.add(out);
  }
  // vyber podle barvy muze byt rozdrobeny: staci nejvetsi kusy
  loops.sort((a, b) => b.length.compareTo(a.length));
  return loops.take(80).toList();
}
