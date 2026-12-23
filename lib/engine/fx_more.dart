import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import 'fx_util.dart';

List<double> hueRgb(double deg) {
  final hh = ((deg % 360) + 360) % 360 / 60;
  final x = 1 - ((hh % 2) - 1).abs();
  if (hh < 1) return [1, x, 0];
  if (hh < 2) return [x, 1, 0];
  if (hh < 3) return [0, 1, x];
  if (hh < 4) return [0, x, 1];
  if (hh < 5) return [x, 0, 1];
  return [1, 0, x];
}

void fxEmboss(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final src = Uint8List.fromList(f.rgba);
  final amt = p['amount']!;
  final d = max(1, (p['depth']! * c.u).round());
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final a = (clampInt(y - d, 0, h - 1) * w + clampInt(x - d, 0, w - 1)) * 4;
      final b = (clampInt(y + d, 0, h - 1) * w + clampInt(x + d, 0, w - 1)) * 4;
      final e = (luma(src[a], src[a + 1], src[a + 2]) - luma(src[b], src[b + 1], src[b + 2])) * amt;
      final i = (y * w + x) * 4;
      f.rgba[i] = clamp255(src[i] + e);
      f.rgba[i + 1] = clamp255(src[i + 1] + e);
      f.rgba[i + 2] = clamp255(src[i + 2] + e);
    }
  }
}

void fxMirror(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final mode = p['mode']!.round();
  final px = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  final mx = mode == 0 || mode == 2, my = mode == 1 || mode == 2;
  for (var y = 0; y < h; y++) {
    final sy = (my && y >= h ~/ 2) ? h - 1 - y : y;
    for (var x = 0; x < w; x++) {
      final sx = (mx && x >= w ~/ 2) ? w - 1 - x : x;
      if (sx != x || sy != y) px[y * w + x] = px[sy * w + sx];
    }
  }
}

void fxMotionBlur(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final px = f.rgba;
  final src = Uint8List.fromList(px);
  final len = max(1.0, p['length']! * c.u);
  final a = p['angle']! * pi / 180;
  final n = clampInt(len.round(), 2, 16);
  // posuny jsou pro vsechny pixely stejne
  final ox = Int32List(n), oy = Int32List(n), off = Int32List(n);
  var mx = 0, my = 0;
  for (var k = 0; k < n; k++) {
    final t = (k / (n - 1) - 0.5) * len;
    ox[k] = (cos(a) * t).round();
    oy[k] = (sin(a) * t).round();
    off[k] = (oy[k] * w + ox[k]) * 4;
    mx = max(mx, ox[k].abs());
    my = max(my, oy[k].abs());
  }
  final mul = (1 << 16) ~/ n + 1;
  for (var y = 0; y < h; y++) {
    final inY = y >= my && y < h - my;
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      var r = 0, g = 0, b = 0;
      if (inY && x >= mx && x < w - mx) {
        for (var k = 0; k < n; k++) {
          final j = i + off[k];
          r += src[j];
          g += src[j + 1];
          b += src[j + 2];
        }
      } else {
        for (var k = 0; k < n; k++) {
          final j = (clampInt(y + oy[k], 0, h - 1) * w + clampInt(x + ox[k], 0, w - 1)) * 4;
          r += src[j];
          g += src[j + 1];
          b += src[j + 2];
        }
      }
      px[i] = min255((r * mul) >> 16);
      px[i + 1] = min255((g * mul) >> 16);
      px[i + 2] = min255((b * mul) >> 16);
    }
  }
}

void fxBlur(Frame f, FxCtx c, P p) {
  final r = max(1, (p['radius']! * c.u).round());
  final out = boxBlur(f.rgba, f.w, f.h, r, passes: 3);
  f.rgba.setAll(0, out);
}

void fxBlocks(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final rng = Rng(c.seed * 59 + 11);
  final src = Uint8List.fromList(f.rgba);
  final count = p['count']!.round();
  final size = max(4, (p['size']! * c.u).round());
  for (var k = 0; k < count; k++) {
    final bw = size * (1 + rng.range(4));
    final bh = max(2, (size ~/ 2) * (1 + rng.range(3)));
    final x0 = rng.range(w), y0 = rng.range(h);
    final ox = x0 + rng.range(size * 4 + 1) - size * 2;
    final oy = y0 + rng.range(size + 1) - size ~/ 2;
    final swap = rng.range(3);
    for (var yy = 0; yy < bh; yy++) {
      final ty = y0 + yy;
      if (ty >= h) break;
      final sy = clampInt(oy + yy, 0, h - 1);
      for (var xx = 0; xx < bw; xx++) {
        final tx = x0 + xx;
        if (tx >= w) break;
        final sx = clampInt(ox + xx, 0, w - 1);
        final i = (ty * w + tx) * 4, j = (sy * w + sx) * 4;
        f.rgba[i] = src[j + (swap) % 3];
        f.rgba[i + 1] = src[j + (1 + swap) % 3];
        f.rgba[i + 2] = src[j + (2 + swap) % 3];
      }
    }
  }
}

void fxStatic(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final px = f.rgba;
  final rng = Rng(c.seed * 7 + 3);
  final snow = (p['amount']! * 0.5 * 4294967296).round();
  final lines = p['lines']!;
  final keep = table256((v) => v * 0.3), noise = table256((v) => v * 0.7);
  var i = 0;
  for (var y = 0; y < h; y++) {
    final line = rng.next() < lines * 0.12 ? (rng.next() * 150).round() : 0;
    for (var x = 0; x < w; x++) {
      if (rng.nextInt() < snow) {
        final v = noise[rng.nextInt() & 255];
        px[i] = min255(keep[px[i]] + v);
        px[i + 1] = min255(keep[px[i + 1]] + v);
        px[i + 2] = min255(keep[px[i + 2]] + v);
      }
      if (line > 0) {
        px[i] = min255(px[i] + line);
        px[i + 1] = min255(px[i + 1] + line);
        px[i + 2] = min255(px[i + 2] + line);
      }
      i += 4;
    }
  }
}

void fxHalation(Frame f, FxCtx c, P p) {
  final thr = p['thr']! * 255;
  final radius = max(1, (p['radius']! * c.u).round());
  final px = f.rgba;
  final cut = table256((v) => max(0.0, v - thr));
  final bright = Uint8List(px.length);
  for (var i = 0; i < px.length; i += 4) {
    final l = cut[luma8(px[i], px[i + 1], px[i + 2])];
    bright[i] = l;
    bright[i + 1] = l;
    bright[i + 2] = l;
    bright[i + 3] = 255;
  }
  final blur = boxBlur(bright, f.w, f.h, radius, passes: 3);
  final k = p['intensity']! * 255 / max(1.0, 255 - thr);
  final ar = table256((v) => v * k), ag = table256((v) => v * k * 0.35), ab = table256((v) => v * k * 0.15);
  for (var i = 0; i < px.length; i += 4) {
    final v = blur[i];
    if (v == 0) continue;
    px[i] = min255(px[i] + ar[v]);
    px[i + 1] = min255(px[i + 1] + ag[v]);
    px[i + 2] = min255(px[i + 2] + ab[v]);
  }
}

void fxStretch(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final px = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  if (p['vertical']! > 0.5) {
    final row = clampInt((p['pos']! * h).round(), 0, h - 1);
    for (var y = row + 1; y < h; y++) {
      for (var x = 0; x < w; x++) {
        px[y * w + x] = px[row * w + x];
      }
    }
  } else {
    final col = clampInt((p['pos']! * w).round(), 0, w - 1);
    for (var y = 0; y < h; y++) {
      final v = px[y * w + col];
      for (var x = col + 1; x < w; x++) {
        px[y * w + x] = v;
      }
    }
  }
}

void fxPosterize(Frame f, FxCtx c, P p) {
  final n = clampInt(p['levels']!.round(), 2, 16);
  final step = 255 / (n - 1);
  for (var i = 0; i < f.rgba.length; i += 4) {
    for (var ch = 0; ch < 3; ch++) {
      f.rgba[i + ch] = clamp255((f.rgba[i + ch] / step).round() * step);
    }
  }
}

void fxTint(Frame f, FxCtx c, P p) {
  final tc = hueRgb(p['hue']!);
  final amt = p['amount']!;
  for (var i = 0; i < f.rgba.length; i += 4) {
    final l = luma(f.rgba[i], f.rgba[i + 1], f.rgba[i + 2]);
    for (var ch = 0; ch < 3; ch++) {
      final t = l < 128 ? 2 * l * tc[ch] : 255 - 2 * (255 - l) * (1 - tc[ch]);
      f.rgba[i + ch] = clamp255(f.rgba[i + ch] + (t - f.rgba[i + ch]) * amt);
    }
  }
}

void fxDesaturate(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  for (var i = 0; i < f.rgba.length; i += 4) {
    final l = luma(f.rgba[i], f.rgba[i + 1], f.rgba[i + 2]);
    for (var ch = 0; ch < 3; ch++) {
      f.rgba[i + ch] = clamp255(f.rgba[i + ch] + (l - f.rgba[i + ch]) * amt);
    }
  }
}

void fxZoomBlur(Frame f, FxCtx c, P p) {
  const n = 14;
  final amt = p['amount']!;
  _sweep(f, p['x']! * f.w, p['y']! * f.h, [for (var k = 0; k < n; k++) 1 - amt * k / (n - 1)],
      List<double>.filled(n, 0));
}

void fxSpinBlur(Frame f, FxCtx c, P p) {
  const n = 14;
  final ang = p['angle']! * pi / 180;
  _sweep(f, p['x']! * f.w, p['y']! * f.h, [for (var k = 0; k < n; k++) cos(ang * (k / (n - 1) - 0.5))],
      [for (var k = 0; k < n; k++) sin(ang * (k / (n - 1) - 0.5))]);
}

/// Prumer nekolika zvetsenych (cs) a otocenych (sn) kopii kolem stredu, v celych cislech.
void _sweep(Frame f, double cx, double cy, List<double> cs, List<double> sn) {
  final w = f.w, h = f.h, n = cs.length;
  final px = f.rgba;
  final src = Uint8List.fromList(px);
  final ax = Int32List(n), ay = Int32List(n), sx = Int32List(n), sy = Int32List(n);
  for (var k = 0; k < n; k++) {
    ax[k] = (cs[k] * 65536).round();
    ay[k] = (sn[k] * 65536).round();
  }
  final mul = (1 << 16) ~/ n + 1;
  var i = 0;
  for (var y = 0; y < h; y++) {
    final dy = y - cy;
    for (var k = 0; k < n; k++) {
      sx[k] = ((cx - cx * cs[k] - dy * sn[k] + 0.5) * 65536).round();
      sy[k] = ((cy - cx * sn[k] + dy * cs[k] + 0.5) * 65536).round();
    }
    for (var x = 0; x < w; x++) {
      var r = 0, g = 0, b = 0;
      for (var k = 0; k < n; k++) {
        final u = sx[k], v = sy[k];
        sx[k] = u + ax[k];
        sy[k] = v + ay[k];
        final j = (clampInt(v >> 16, 0, h - 1) * w + clampInt(u >> 16, 0, w - 1)) * 4;
        r += src[j];
        g += src[j + 1];
        b += src[j + 2];
      }
      px[i] = min255((r * mul) >> 16);
      px[i + 1] = min255((g * mul) >> 16);
      px[i + 2] = min255((b * mul) >> 16);
      i += 4;
    }
  }
}

void fxInterlace(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final px = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  final src = Uint32List.fromList(px);
  final shift = (p['amount']! * c.u).round();
  final step = max(1, (p['lines']! * c.u).round());
  for (var y = 0; y < h; y++) {
    if ((y ~/ step).isEven) continue;
    for (var x = 0; x < w; x++) {
      px[y * w + x] = src[y * w + ((x - shift) % w + w) % w];
    }
  }
}

void fxBitcrush(Frame f, FxCtx c, P p) {
  final bits = clampInt(p['bits']!.round(), 1, 7);
  final mask = (0xFF << (8 - bits)) & 0xFF;
  final noise = p['noise']!;
  final rng = Rng(c.seed * 13 + 5);
  for (var i = 0; i < f.rgba.length; i += 4) {
    for (var ch = 0; ch < 3; ch++) {
      var v = f.rgba[i + ch] & mask;
      if (noise > 0 && rng.next() < noise * 0.2) v ^= (1 << (8 - bits));
      f.rgba[i + ch] = v;
    }
  }
}

void fxTearing(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final px = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  final src = Uint32List.fromList(px);
  final rng = Rng(c.seed * 3 + 1);
  final n = p['count']!.round();
  for (var k = 0; k < n; k++) {
    final y0 = rng.range(h);
    final y1 = min(h, y0 + 1 + rng.range(max(2, h ~/ 6)));
    final off = (rng.range(max(1, (p['amount']! * c.u).round()) * 2 + 1) - p['amount']! * c.u).round();
    for (var y = y0; y < y1; y++) {
      for (var x = 0; x < w; x++) {
        px[y * w + x] = src[y * w + ((x - off) % w + w) % w];
      }
    }
    if (y0 < h) {
      for (var x = 0; x < w; x++) {
        px[y0 * w + x] = 0xFFFFFFFF;
      }
    }
  }
}

void fxChannelShift(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final src = Uint8List.fromList(f.rgba);
  final dy = (p['vertical']! * c.u).round();
  final dx = (p['horizontal']! * c.u).round();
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

void fxDatamosh(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final px = f.rgba.buffer.asUint32List(f.rgba.offsetInBytes, w * h);
  final rng = Rng(c.seed * 17 + 9);
  final size = max(4, (p['size']! * c.u).round());
  final count = p['count']!.round();
  for (var k = 0; k < count; k++) {
    final bx = rng.range(max(1, w - size));
    final by = rng.range(max(1, h - size));
    final len = size * (1 + rng.range(6));
    // blok se rozmaze smerem dolu, jako kdyz chybi klicovy snimek
    for (var yy = 0; yy < len && by + size + yy < h; yy++) {
      final sy = by + (yy % size);
      final ty = by + size + yy;
      for (var xx = 0; xx < size && bx + xx < w; xx++) {
        px[ty * w + bx + xx] = px[sy * w + bx + xx];
      }
    }
  }
}

/// Znaky od nejridsiho po nejhustsi, kazdy 5 x 7 pixelu.
const List<List<String>> _asciiGlyphs = [
  ['.....', '.....', '.....', '.....', '.....', '.....', '.....'], // mezera
  ['.....', '.....', '.....', '.....', '.....', '..##.', '..##.'], // .
  ['.....', '..##.', '..##.', '.....', '..##.', '..##.', '.....'], // :
  ['.....', '.....', '.....', '#####', '.....', '.....', '.....'], // -
  ['.....', '.....', '#####', '.....', '#####', '.....', '.....'], // =
  ['.....', '..#..', '..#..', '#####', '..#..', '..#..', '.....'], // +
  ['.....', '#.#.#', '.###.', '#####', '.###.', '#.#.#', '.....'], // *
  ['.#.#.', '#####', '.#.#.', '.#.#.', '#####', '.#.#.', '.....'], // #
  ['##..#', '##.#.', '..#..', '.#...', '#..##', '...##', '.....'], // %
  ['.###.', '#...#', '#.###', '#.#.#', '#.###', '#....', '.###.'], // @
];

/// ASCII art: kazda bunka se nahradi znakem podle jasu (inspirace: filtr ASCII v aplikaci Glitche).
void fxAscii(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final cw = max(4, (p['cell']! * c.u).round());
  final ch = (cw * 1.4).round();
  final colored = p['color']! > 0.5;
  // pozadi nejtmavsi a pismo nejsvetlejsi barvou palety
  var dark = c.palette.first, light = c.palette.last;
  var dl = 1e9, ll = -1.0;
  for (final col in c.palette) {
    final l = luma((col >> 16) & 255, (col >> 8) & 255, col & 255);
    if (l < dl) {
      dl = l;
      dark = col;
    }
    if (l > ll) {
      ll = l;
      light = col;
    }
  }
  final src = Uint8List.fromList(f.rgba);
  for (var cy = 0; cy < h; cy += ch) {
    for (var cx = 0; cx < w; cx += cw) {
      var r = 0, g = 0, b = 0, n = 0;
      for (var y = cy; y < min(h, cy + ch); y++) {
        for (var x = cx; x < min(w, cx + cw); x++) {
          final i = (y * w + x) * 4;
          r += src[i];
          g += src[i + 1];
          b += src[i + 2];
          n++;
        }
      }
      if (n == 0) continue;
      r ~/= n;
      g ~/= n;
      b ~/= n;
      final l = luma(r, g, b) / 255;
      final glyph = _asciiGlyphs[clampInt((l * (_asciiGlyphs.length - 1)).round(), 0, _asciiGlyphs.length - 1)];
      // barevne pismo se zesvetli, aby bylo na tmavem pozadi videt
      final fr = colored ? clamp255(r * 1.3 + 30) : (light >> 16) & 255;
      final fg = colored ? clamp255(g * 1.3 + 30) : (light >> 8) & 255;
      final fb = colored ? clamp255(b * 1.3 + 30) : light & 255;
      for (var y = cy; y < min(h, cy + ch); y++) {
        final gy = ((y - cy) * 7 ~/ ch).clamp(0, 6).toInt();
        for (var x = cx; x < min(w, cx + cw); x++) {
          final gx = ((x - cx) * 5 ~/ cw).clamp(0, 4).toInt();
          final on = glyph[gy][gx] == '#';
          final i = (y * w + x) * 4;
          f.rgba[i] = on ? fr : (dark >> 16) & 255;
          f.rgba[i + 1] = on ? fg : (dark >> 8) & 255;
          f.rgba[i + 2] = on ? fb : dark & 255;
        }
      }
    }
  }
}
