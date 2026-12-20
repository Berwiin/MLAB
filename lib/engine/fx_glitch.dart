import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'frame.dart';
import 'fx_util.dart';

void fxSlices(Frame f, FxCtx c, P p) {
  final rng = Rng(c.seed * 31 + 5);
  final src = Uint8List.fromList(f.rgba);
  final w = f.w, h = f.h;
  final n = p['count']!.round();
  final maxShift = max(1, (p['amount']! * c.u).round());
  for (var k = 0; k < n; k++) {
    final y0 = rng.range(h);
    final sh = 2 + rng.range(max(2, h ~/ 12));
    final dx = rng.range(maxShift * 2 + 1) - maxShift;
    for (var y = y0; y < min(h, y0 + sh); y++) {
      for (var x = 0; x < w; x++) {
        final sx = ((x - dx) % w + w) % w;
        final i = (y * w + x) * 4, j = (y * w + sx) * 4;
        f.rgba[i] = src[j];
        f.rgba[i + 1] = src[j + 1];
        f.rgba[i + 2] = src[j + 2];
      }
    }
  }
}

void fxWave(Frame f, FxCtx c, P p) {
  final src = Uint8List.fromList(f.rgba);
  final w = f.w, h = f.h;
  final amp = p['amount']! * c.u;
  final freq = p['freq']!;
  final phase = c.time * p['speed']! * 2 * pi;
  for (var y = 0; y < h; y++) {
    final off = (amp * sin(2 * pi * freq * y / h + phase)).round();
    for (var x = 0; x < w; x++) {
      final sx = ((x + off) % w + w) % w;
      final i = (y * w + x) * 4, j = (y * w + sx) * 4;
      f.rgba[i] = src[j];
      f.rgba[i + 1] = src[j + 1];
      f.rgba[i + 2] = src[j + 2];
    }
  }
}

void fxPixelSort(Frame f, FxCtx c, P p) {
  final w = f.w, h = f.h;
  final lo = p['low']! * 255, hi = p['high']! * 255;
  final vertical = p['vertical']! > 0.5;
  final amount = p['amount']!;
  final rng = Rng(c.seed * 17 + 3);
  final lines = vertical ? w : h;
  final len = vertical ? h : w;
  final px32 = f.rgba.buffer.asUint32List();
  int idx(int line, int k) => vertical ? k * w + line : line * w + k;
  final run = <int>[];
  for (var line = 0; line < lines; line++) {
    if (rng.next() > amount) continue;
    var k = 0;
    while (k < len) {
      final i0 = idx(line, k) * 4;
      final l0 = luma(f.rgba[i0], f.rgba[i0 + 1], f.rgba[i0 + 2]);
      if (l0 < lo || l0 > hi) {
        k++;
        continue;
      }
      var e = k;
      run.clear();
      while (e < len) {
        final i = idx(line, e) * 4;
        final l = luma(f.rgba[i], f.rgba[i + 1], f.rgba[i + 2]);
        if (l < lo || l > hi) break;
        run.add((l.round() << 32) | px32[idx(line, e)]);
        e++;
      }
      run.sort();
      for (var t = 0; t < run.length; t++) {
        px32[idx(line, k + t)] = run[t] & 0xFFFFFFFF;
      }
      k = e + 1;
    }
  }
}

void fxJpeg(Frame f, FxCtx c, P p) {
  final quality = clampInt(p['quality']!.round(), 1, 100);
  final damage = p['damage']!.round();
  final image = img.Image.fromBytes(
      width: f.w, height: f.h, bytes: Uint8List.fromList(f.rgba).buffer, numChannels: 4);
  final bytes = Uint8List.fromList(img.encodeJpg(image, quality: quality));
  img.Image? decoded;
  if (damage > 0) {
    final bad = Uint8List.fromList(bytes);
    var sos = 0;
    for (var i = 0; i + 1 < bad.length; i++) {
      if (bad[i] == 0xFF && bad[i + 1] == 0xDA) {
        sos = i + 14;
        break;
      }
    }
    final rng = Rng(c.seed * 13 + 1);
    for (var k = 0; k < damage && bad.length - sos > 10; k++) {
      final pos = sos + rng.range(bad.length - sos - 2);
      var v = rng.range(255);
      if (v == 0xFF) v = 0xFE;
      bad[pos] = v;
    }
    try {
      decoded = img.decodeJpg(bad);
    } catch (_) {
      decoded = null;
    }
  }
  decoded ??= img.decodeJpg(bytes);
  if (decoded == null || decoded.width != f.w || decoded.height != f.h) return;
  final out = decoded.convert(numChannels: 4).getBytes();
  if (out.length != f.rgba.length) return;
  f.rgba.setAll(0, out);
}

void fxVhs(Frame f, FxCtx c, P p) {
  final a = p['amount']!;
  final w = f.w, h = f.h;
  final rng = Rng(c.seed * 101 + 7);
  final src = Uint8List.fromList(f.rgba);
  var drift = 0.0;
  final maxDrift = 6 * a * c.u;
  for (var y = 0; y < h; y++) {
    drift += (rng.next() - 0.5) * 1.5 * a * c.u;
    if (drift > maxDrift) drift = maxDrift;
    if (drift < -maxDrift) drift = -maxDrift;
    final band = (y + (c.time * 40).floor()) % 97 < 3;
    final off = drift.round() + (band ? (6 * a * c.u).round() : 0);
    for (var x = 0; x < w; x++) {
      final sx = ((x + off) % w + w) % w;
      final i = (y * w + x) * 4, j = (y * w + sx) * 4;
      f.rgba[i] = src[j];
      f.rgba[i + 1] = src[j + 1];
      f.rgba[i + 2] = src[j + 2];
      if (band) {
        final n = (rng.next() * 90 * a).round();
        f.rgba[i] = clamp255(f.rgba[i] + n);
        f.rgba[i + 1] = clamp255(f.rgba[i + 1] + n);
        f.rgba[i + 2] = clamp255(f.rgba[i + 2] + n);
      }
    }
  }
  shiftChannels(f, max(1, (3 * a * c.u).round()), 0);
}
