import 'dart:math';
import 'dart:typed_data';

import 'algos.dart';
import 'dither_core.dart';
import 'frame.dart';
import 'blue_noise.dart';
import 'screens.dart';

/// Hlavni vstup: vezme snimek ve velikosti dither pixelu a vrati snimek jen s barvami palety.
Frame ditherFrame(Frame src, DitherCfg cfg) {
  final w = src.w, h = src.h;
  final q = Quant(cfg.palette.isEmpty ? const [0x000000, 0xFFFFFF] : cfg.palette);
  final out = Frame.blank(w, h);
  final o = out.rgba;
  final s = src.rgba;
  final algo = kAlgos[clampInt(cfg.algo, 0, kAlgos.length - 1)];

  void put(int idx, int k) {
    final j = idx * 4;
    o[j] = q.pr[k];
    o[j + 1] = q.pg[k];
    o[j + 2] = q.pb[k];
    o[j + 3] = 255;
  }

  final spread = 255.0 / max(1, q.n - 1) * cfg.strength;
  final bb = cfg.bias * 96;

  switch (algo.kind) {
    case Kind.diffusion:
      _diffuse(src, q, algo, cfg, put);
      break;
    case Kind.riemersma:
      _riemersma(src, q, cfg, put);
      break;
    case Kind.bayer:
      final m = bayerFlat(algo.size);
      final n = algo.size;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          final t = (m[((y + cfg.oy) % n) * n + ((x + cfg.ox) % n)] - 0.5) * spread;
          put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
        }
      }
      break;
    case Kind.clustered:
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          final t = ((_clusterAt(x + cfg.ox, y + cfg.oy) + 0.5) / 64 - 0.5) * spread;
          put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
        }
      }
      break;
    case Kind.pattern:
      final fn = patternFn(algo.pat!, w, h, cfg.patternScale, cfg.angle);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          final t = (fn(x + cfg.ox, y + cfg.oy) - 0.5) * spread;
          put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
        }
      }
      break;
    case Kind.cmyk:
      _cmyk(src, cfg, out);
      break;
    case Kind.blueNoise:
      // blue noise: bez mrizkovych car, pri animaci se maska posouva o zlaty rez
      final bn = blueNoise64();
      final gx = (cfg.seed * 41) % 64, gy = (cfg.seed * 25) % 64;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          final m = bn[((y + cfg.oy + gy) & 63) * 64 + ((x + cfg.ox + gx) & 63)];
          final t = ((m + 0.5) / 256 - 0.5) * spread;
          put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
        }
      }
      break;
    case Kind.dotDiffusion:
      _dotDiffusion(src, q, cfg, put);
      break;
    case Kind.whiteNoise:
      final rng = Rng(cfg.seed);
      for (var i = 0; i < w * h; i++) {
        final t = (rng.next() - 0.5) * spread;
        put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
      }
      break;
    case Kind.ign:
      final off = cfg.seed * 5;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          final t = (ign(x + off + cfg.ox, y + off + cfg.oy) - 0.5) * spread;
          put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
        }
      }
      break;
    case Kind.r2:
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          final v = (0.7548776662466927 * (x + cfg.seed) + 0.5698402909980532 * (y + cfg.seed)) % 1.0;
          final t = (v - 0.5) * spread;
          put(i, q.nearest(s[i * 4] + t + bb, s[i * 4 + 1] + t + bb, s[i * 4 + 2] + t + bb));
        }
      }
      break;
    case Kind.knoll:
      _knoll(src, q, algo, cfg, put);
      break;
    case Kind.threshold:
      for (var i = 0; i < w * h; i++) {
        put(i, q.nearest(s[i * 4] + bb, s[i * 4 + 1] + bb, s[i * 4 + 2] + bb));
      }
      break;
  }
  return out;
}

int _clusterAt(int x, int y) {
  const c = [
    24, 10, 12, 26, 35, 47, 49, 37, 8, 0, 2, 14, 45, 59, 61, 51,
    22, 6, 4, 16, 43, 57, 63, 53, 30, 20, 18, 28, 33, 41, 55, 39,
    34, 46, 48, 36, 25, 11, 13, 27, 44, 58, 60, 50, 9, 1, 3, 15,
    42, 56, 62, 52, 23, 7, 5, 17, 32, 40, 54, 38, 31, 21, 19, 29,
  ];
  return c[(y % 8) * 8 + (x % 8)];
}

void _diffuse(Frame src, Quant q, Algo algo, DitherCfg cfg, void Function(int, int) put) {
  final w = src.w, h = src.h;
  final buf = Float32List(w * h * 3);
  for (var i = 0, j = 0; i < w * h; i++) {
    buf[j++] = src.rgba[i * 4].toDouble();
    buf[j++] = src.rgba[i * 4 + 1].toDouble();
    buf[j++] = src.rgba[i * 4 + 2].toDouble();
  }
  final kern = algo.kernel!;
  final inv = cfg.strength / algo.divisor;
  for (var y = 0; y < h; y++) {
    final ltr = !cfg.serpentine || y % 2 == 0;
    for (var st = 0; st < w; st++) {
      final x = ltr ? st : w - 1 - st;
      final i = (y * w + x) * 3;
      final r = cl(buf[i].toDouble()), g = cl(buf[i + 1].toDouble()), b = cl(buf[i + 2].toDouble());
      final bb = cfg.bias * 96;
      final k = q.nearest(r + bb, g + bb, b + bb);
      put(y * w + x, k);
      final er = r - q.pr[k], eg = g - q.pg[k], eb = b - q.pb[k];
      for (final t in kern) {
        final nx = x + (ltr ? t[0] : -t[0]);
        final ny = y + t[1];
        if (nx < 0 || nx >= w || ny >= h) continue;
        final j = (ny * w + nx) * 3;
        final f = t[2] * inv;
        buf[j] += er * f;
        buf[j + 1] += eg * f;
        buf[j + 2] += eb * f;
      }
    }
  }
}

void _riemersma(Frame src, Quant q, DitherCfg cfg, void Function(int, int) put) {
  const size = 16;
  final w = src.w, h = src.h;
  final weights = List<double>.generate(size, (i) => pow(16, i / (size - 1)).toDouble());
  final sum = weights.fold(0.0, (a, b) => a + b);
  for (var i = 0; i < size; i++) {
    weights[i] = weights[i] / sum * cfg.strength;
  }
  final eq = List.generate(3, (_) => Float64List(size));
  var n = 1;
  while (n < max(w, h)) {
    n *= 2;
  }
  final xy = [0, 0];
  for (var d = 0; d < n * n; d++) {
    d2xy(n, d, xy);
    final x = xy[0], y = xy[1];
    if (x >= w || y >= h) continue;
    final i = (y * w + x) * 4;
    final v = [src.rgba[i].toDouble(), src.rgba[i + 1].toDouble(), src.rgba[i + 2].toDouble()];
    for (var c = 0; c < 3; c++) {
      var e = 0.0;
      for (var k = 0; k < size; k++) {
        e += eq[c][k] * weights[k];
      }
      v[c] = cl(v[c] + e);
    }
    final k = q.nearest(v[0] + cfg.bias * 96, v[1] + cfg.bias * 96, v[2] + cfg.bias * 96);
    put(y * w + x, k);
    final pc = [q.pr[k], q.pg[k], q.pb[k]];
    for (var c = 0; c < 3; c++) {
      for (var j = 0; j < size - 1; j++) {
        eq[c][j] = eq[c][j + 1];
      }
      eq[c][size - 1] = v[c] - pc[c];
    }
  }
}

void _knoll(Frame src, Quant q, Algo algo, DitherCfg cfg, void Function(int, int) put) {
  const cnt = 16;
  final w = src.w, h = src.h;
  final cand = List<int>.filled(cnt, 0);
  final m = algo.size > 0 ? bayerFlat(algo.size) : null;
  final n = algo.size;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final tr = src.rgba[i].toDouble(), tg = src.rgba[i + 1].toDouble(), tb = src.rgba[i + 2].toDouble();
      var er = 0.0, eg = 0.0, eb = 0.0;
      for (var c = 0; c < cnt; c++) {
        final bb = cfg.bias * 96;
        final k = q.nearest(tr + er * cfg.strength + bb, tg + eg * cfg.strength + bb, tb + eb * cfg.strength + bb);
        cand[c] = k;
        er += tr - q.pr[k];
        eg += tg - q.pg[k];
        eb += tb - q.pb[k];
      }
      // razeni podle jasu, vkladanim
      for (var a = 1; a < cnt; a++) {
        final v = cand[a];
        var b = a - 1;
        while (b >= 0 && q.pl[cand[b]] > q.pl[v]) {
          cand[b + 1] = cand[b];
          b--;
        }
        cand[b + 1] = v;
      }
      final t = m != null ? m[((y + cfg.oy) % n) * n + ((x + cfg.ox) % n)] : ign(x + cfg.seed * 5 + cfg.ox, y + cfg.seed * 5 + cfg.oy);
      put(y * w + x, cand[min(cnt - 1, (t * cnt).floor())]);
    }
  }
}

const List<List<double>> _inks = [
  [0, 174, 239], // cyan
  [236, 0, 140], // magenta
  [255, 242, 0], // zluta
  [35, 31, 32], // cerna
];

/// Barevny halftone: ctyri rastry v klasickych uhlech, barvy se nasobi na bilem papire.
void _cmyk(Frame src, DitherCfg cfg, Frame out) {
  final w = src.w, h = src.h;
  final period = max(2.0, cfg.patternScale);
  final gcr = cfg.strength < 0 ? 0.0 : (cfg.strength > 1 ? 1.0 : cfg.strength);
  final offset = cfg.angle - 45;
  const base = [15.0, 75.0, 0.0, 45.0];
  final cs = List<double>.generate(4, (i) => cos((base[i] + offset) * pi / 180));
  final sn = List<double>.generate(4, (i) => sin((base[i] + offset) * pi / 180));
  final scr = Screen.of(Pat.dot);
  final cov = List<double>.filled(4, 0);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final c0 = 1 - src.rgba[i] / 255;
      final m0 = 1 - src.rgba[i + 1] / 255;
      final y0 = 1 - src.rgba[i + 2] / 255;
      final k = min(c0, min(m0, y0)) * gcr;
      final d = max(1 - k, 1e-6);
      cov[0] = (c0 - k) / d;
      cov[1] = (m0 - k) / d;
      cov[2] = (y0 - k) / d;
      cov[3] = k;
      var r = 255.0, g = 255.0, b = 255.0;
      final px = (x + cfg.ox).toDouble(), py = (y + cfg.oy).toDouble();
      for (var j = 0; j < 4; j++) {
        final u = (px * cs[j] + py * sn[j]) / period;
        final v = (-px * sn[j] + py * cs[j]) / period;
        final screen = 1 - scr.at(u, v);
        if (cov[j] > screen) {
          r = r * _inks[j][0] / 255;
          g = g * _inks[j][1] / 255;
          b = b * _inks[j][2] / 255;
        }
      }
      out.rgba[i] = r.round();
      out.rgba[i + 1] = g.round();
      out.rgba[i + 2] = b.round();
      out.rgba[i + 3] = 255;
    }
  }
}

/// Knuthova trida pro dot diffusion (D. E. Knuth, Digital halftones by dot diffusion, 1987).
const List<int> _knuthClass = [
  34, 48, 40, 32, 29, 15, 23, 31,
  42, 58, 56, 53, 21, 5, 7, 10,
  50, 62, 61, 45, 13, 1, 2, 18,
  38, 46, 54, 37, 25, 17, 9, 26,
  28, 14, 22, 30, 35, 49, 41, 33,
  20, 4, 6, 11, 43, 59, 57, 52,
  12, 0, 3, 19, 51, 63, 60, 44,
  24, 16, 8, 27, 39, 47, 55, 36,
];

/// Dot diffusion: pixely se zpracuji podle tridy v dlazdici 8 x 8 a chyba jde jen
/// sousedum s vyssi tridou (kolmo vaha 2, sikmo 1). Da se pocitat paralelne a nema smerove artefakty.
void _dotDiffusion(Frame src, Quant q, DitherCfg cfg, void Function(int, int) put) {
  final w = src.w, h = src.h;
  final buf = Float32List(w * h * 3);
  for (var i = 0, j = 0; i < w * h; i++) {
    buf[j++] = src.rgba[i * 4].toDouble();
    buf[j++] = src.rgba[i * 4 + 1].toDouble();
    buf[j++] = src.rgba[i * 4 + 2].toDouble();
  }
  // pozice v dlazdici pro kazdou tridu
  final pos = List<int>.filled(64, 0);
  for (var k = 0; k < 64; k++) {
    pos[_knuthClass[k]] = k;
  }
  int cls(int x, int y) => _knuthClass[(y & 7) * 8 + (x & 7)];
  final bb = cfg.bias * 96;
  for (var c = 0; c < 64; c++) {
    final px = pos[c] % 8, py = pos[c] ~/ 8;
    for (var ty = 0; ty < h; ty += 8) {
      for (var tx = 0; tx < w; tx += 8) {
        final x = tx + px, y = ty + py;
        if (x >= w || y >= h) continue;
        final i = (y * w + x) * 3;
        final r = cl(buf[i].toDouble()), g = cl(buf[i + 1].toDouble()), b = cl(buf[i + 2].toDouble());
        final k = q.nearest(r + bb, g + bb, b + bb);
        put(y * w + x, k);
        final er = (r - q.pr[k]) * cfg.strength, eg = (g - q.pg[k]) * cfg.strength, eb = (b - q.pb[k]) * cfg.strength;
        var wsum = 0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            if (dx == 0 && dy == 0) continue;
            final nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
            if (cls(nx, ny) > c) wsum += (dx == 0 || dy == 0) ? 2 : 1;
          }
        }
        if (wsum == 0) continue;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            if (dx == 0 && dy == 0) continue;
            final nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
            if (cls(nx, ny) <= c) continue;
            final wgt = ((dx == 0 || dy == 0) ? 2 : 1) / wsum;
            final j = (ny * w + nx) * 3;
            buf[j] += er * wgt;
            buf[j + 1] += eg * wgt;
            buf[j + 2] += eb * wgt;
          }
        }
      }
    }
  }
}
