import 'dart:math';
import 'dart:typed_data';

import 'frame.dart';
import 'fx_util.dart';

// Filmove efekty a textury pro nastroje GRAIN, INFRA a FILM.

/// Plynuly 1D sum: nahodne hodnoty v uzlech, mezi nimi hladky prechod. Vysledek -1..1.
class _Noise1 {
  final List<double> v;
  final double step;
  _Noise1(int seed, int length, this.step) : v = _gen(seed, (length / step).ceil() + 3);

  static List<double> _gen(int seed, int n) {
    final r = Rng(seed);
    return [for (var i = 0; i < n; i++) r.next() * 2 - 1];
  }

  double at(double t) {
    final x = t / step;
    final i = clampInt(x.floor(), 0, v.length - 2);
    final f = x - x.floorToDouble();
    final s = f * f * (3 - 2 * f);
    return v[i] * (1 - s) + v[i + 1] * s;
  }
}

/// Filmove zrno: velikost zrna, vic ve stredních tonech nez v cerne a bile.
void fxFilmGrain(Frame f, FxCtx c, P p) {
  final amt = p['amount']! * 110;
  final sz = max(1.0, p['size']! * c.u);
  final ch = p['color']! > 0.5 ? 3 : 1;
  final gw = (f.w / sz).ceil() + 2, gh = (f.h / sz).ceil() + 2;
  final px = f.rgba;
  final rng = Rng(c.seed * 7919 + 101);
  // sum -1..1 jako cela cisla (4096 = 1), stejne tak sila podle jasu
  final n = Int32List(gw * gh * ch);
  for (var i = 0; i < n.length; i++) {
    n[i] = ((rng.nextInt() + rng.nextInt()) >> 20) - 4096;
  }
  final power = table256((v) => (0.35 + 2.6 * v / 255 * (1 - v / 255)) * amt * 256);
  final x0 = Int32List(f.w), tx = Int32List(f.w);
  for (var x = 0; x < f.w; x++) {
    final fx = x / sz;
    x0[x] = fx.floor() * ch;
    tx[x] = ((fx - fx.floor()) * 256).toInt();
  }
  final row = Int32List(gw * ch);
  var i = 0;
  for (var y = 0; y < f.h; y++) {
    final fy = y / sz;
    final p0 = fy.floor() * gw * ch, p1 = p0 + gw * ch;
    final ty = ((fy - fy.floor()) * 256).toInt(), uy = 256 - ty;
    for (var j = 0; j < row.length; j++) {
      row[j] = n[p0 + j] * uy + n[p1 + j] * ty;
    }
    for (var x = 0; x < f.w; x++) {
      final q = x0[x], t = tx[x], u = 256 - t;
      final k = power[luma8(px[i], px[i + 1], px[i + 2])];
      if (ch == 1) {
        final d = (((row[q] * u + row[q + 1] * t) >> 16) * k) >> 20;
        px[i] = clampInt(px[i] + d, 0, 255);
        px[i + 1] = clampInt(px[i + 1] + d, 0, 255);
        px[i + 2] = clampInt(px[i + 2] + d, 0, 255);
      } else {
        for (var cc = 0; cc < 3; cc++) {
          final d = (((row[q + cc] * u + row[q + cc + 3] * t) >> 16) * k) >> 20;
          px[i + cc] = clampInt(px[i + cc] + d, 0, 255);
        }
      }
      i += 4;
    }
  }
}

/// Bloom: svetla se jemne rozzari do okoli.
void fxBloom(Frame f, FxCtx c, P p) {
  final thr = p['thr']!, inten = p['intensity']!;
  final r = max(1, (p['radius']! * c.u).round());
  final px = f.rgba;
  final weight = table256((v) {
    var w = (v / 255 - thr) / max(0.01, 1 - thr);
    w = w < 0 ? 0 : (w > 1 ? 1 : w);
    return w * w * (3 - 2 * w) * 4096;
  });
  final bright = Uint8List(px.length);
  for (var i = 0; i < px.length; i += 4) {
    final w = weight[luma8(px[i], px[i + 1], px[i + 2])];
    bright[i] = (px[i] * w) >> 12;
    bright[i + 1] = (px[i + 1] * w) >> 12;
    bright[i + 2] = (px[i + 2] * w) >> 12;
    bright[i + 3] = 255;
  }
  final bl = boxBlur(bright, f.w, f.h, r, passes: 3);
  final keep = table256((v) => (1 - min(1.0, v / 255 * inten)) * 4096);
  for (var i = 0; i < px.length; i += 4) {
    px[i] = 255 - (((255 - px[i]) * keep[bl[i]] + 2048) >> 12);
    px[i + 1] = 255 - (((255 - px[i + 1]) * keep[bl[i + 1]] + 2048) >> 12);
    px[i + 2] = 255 - (((255 - px[i + 2]) * keep[bl[i + 2]] + 2048) >> 12);
  }
}

/// Cistota: mistni kontrast. Kladna hodnota zvyrazni strukturu, zaporna zjemni.
void fxClarity(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  if (amt.abs() < 0.01) return;
  final r = max(2, (18 * c.u).round());
  final px = f.rgba;
  final bl = boxBlur(px, f.w, f.h, r, passes: 2);
  final power = table256((v) => amt * 1.4 * (0.3 + 2.8 * v / 255 * (1 - v / 255)) * 4096);
  for (var i = 0; i < px.length; i += 4) {
    final k = power[luma8(px[i], px[i + 1], px[i + 2])];
    px[i] = clampInt(px[i] + (((px[i] - bl[i]) * k) >> 12), 0, 255);
    px[i + 1] = clampInt(px[i + 1] + (((px[i + 1] - bl[i + 1]) * k) >> 12), 0, 255);
    px[i + 2] = clampInt(px[i + 2] + (((px[i + 2] - bl[i + 2]) * k) >> 12), 0, 255);
  }
}

/// Mekkost stareho objektivu: ke krajum vic rozmazane.
void fxFilmBlur(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  final r = max(1, (p['radius']! * c.u).round());
  final bl = boxBlur(f.rgba, f.w, f.h, r, passes: 2);
  for (var y = 0; y < f.h; y++) {
    final ny = y / max(1, f.h - 1) * 2 - 1;
    for (var x = 0; x < f.w; x++) {
      final nx = x / max(1, f.w - 1) * 2 - 1;
      final d = (nx * nx + ny * ny) / 2;
      final w = (amt * (0.3 + 0.7 * d)).clamp(0.0, 1.0);
      final i = (y * f.w + x) * 4;
      for (var cc = 0; cc < 3; cc++) {
        f.rgba[i + cc] = clamp255(f.rgba[i + cc] * (1 - w) + bl[i + cc] * w);
      }
    }
  }
}

/// Vintage cocka: barevne okraje ke krajum a duhovy odlesk.
void fxPrism(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  final ang = p['angle']! * pi / 180;
  final src = Uint8List.fromList(f.rgba);
  final cx = f.w / 2, cy = f.h / 2;
  final k = amt * 0.012;
  final ca = cos(ang), sa = sin(ang);
  final diag = sqrt(f.w * f.w + f.h * f.h.toDouble());
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final dx = x - cx, dy = y - cy;
      final i = (y * f.w + x) * 4;
      final rx = clampInt((cx + dx * (1 + k)).round(), 0, f.w - 1);
      final ry = clampInt((cy + dy * (1 + k)).round(), 0, f.h - 1);
      final bx = clampInt((cx + dx * (1 - k)).round(), 0, f.w - 1);
      final by = clampInt((cy + dy * (1 - k)).round(), 0, f.h - 1);
      var r = src[(ry * f.w + rx) * 4].toDouble();
      var g = src[i + 1].toDouble();
      var b = src[(by * f.w + bx) * 4 + 2].toDouble();
      // duhovy pruh pres obraz pod zadanym uhlem
      final t = ((dx * ca + dy * sa) / diag) * 3.2;
      final band = exp(-t * t * 2.2) * amt * 0.45;
      if (band > 0.003) {
        final h = (t * 0.5 + 0.5) * 2 * pi;
        final fr = 0.5 + 0.5 * cos(h), fg = 0.5 + 0.5 * cos(h - 2.1), fb = 0.5 + 0.5 * cos(h + 2.1);
        r = 255 - (255 - r) * (1 - fr * band);
        g = 255 - (255 - g) * (1 - fg * band);
        b = 255 - (255 - b) * (1 - fb * band);
      }
      f.rgba[i] = clamp255(r);
      f.rgba[i + 1] = clamp255(g);
      f.rgba[i + 2] = clamp255(b);
    }
  }
}

// ----- sedmisegmentove cislice (datum, cisla policek na negativu) -----

const _seg = {
  '0': 'abcdef',
  '1': 'bc',
  '2': 'abged',
  '3': 'abgcd',
  '4': 'fgbc',
  '5': 'afgcd',
  '6': 'afgedc',
  '7': 'abc',
  '8': 'abcdefg',
  '9': 'abcdfg',
  'A': 'abcefg',
};

/// Sirka textu ze sedmisegmentovych cislic pri vysce hh.
double _segWidth(String text, double hh) {
  final cw = hh * 0.55, t = max(1.0, hh * 0.13), gap = hh * 0.22;
  var x = 0.0;
  for (final ch in text.split('')) {
    if (ch == ' ') {
      x += cw * 0.7;
    } else if (ch == "'" || ch == '.') {
      x += t + gap;
    } else {
      x += cw + gap;
    }
  }
  return x;
}

/// Vykresli text do masky m (sirka w, vyska h) od bodu (x0, y0).
void _drawSeg(Float32List m, int w, int h, String text, double x0, double y0, double hh) {
  final cw = hh * 0.55, t = max(1.0, hh * 0.13), gap = hh * 0.22;
  var x = x0;
  void rect(double rx, double ry, double rw, double rh) {
    final xa = max(0, rx.floor()), xb = min(w - 1, (rx + rw).ceil());
    final ya = max(0, ry.floor()), yb = min(h - 1, (ry + rh).ceil());
    for (var yy = ya; yy <= yb; yy++) {
      for (var xx = xa; xx <= xb; xx++) {
        m[yy * w + xx] = 1;
      }
    }
  }

  for (final ch in text.split('')) {
    if (ch == ' ') {
      x += cw * 0.7;
      continue;
    }
    if (ch == "'") {
      rect(x, y0, t, hh * 0.28);
      x += t + gap;
      continue;
    }
    if (ch == '.') {
      rect(x, y0 + hh - t, t, t);
      x += t + gap;
      continue;
    }
    final segs = _seg[ch] ?? '';
    final half = hh / 2;
    for (final sg in segs.split('')) {
      switch (sg) {
        case 'a':
          rect(x + t * 0.6, y0, cw - t * 1.2, t);
        case 'b':
          rect(x + cw - t, y0 + t * 0.6, t, half - t * 0.9);
        case 'c':
          rect(x + cw - t, y0 + half + t * 0.3, t, half - t * 0.9);
        case 'd':
          rect(x + t * 0.6, y0 + hh - t, cw - t * 1.2, t);
        case 'e':
          rect(x, y0 + half + t * 0.3, t, half - t * 0.9);
        case 'f':
          rect(x, y0 + t * 0.6, t, half - t * 0.9);
        case 'g':
          rect(x + t * 0.6, y0 + half - t / 2, cw - t * 1.2, t);
      }
    }
    x += cw + gap;
  }
}

/// Rozmery razitka (vcetne mista na zar), na vysku prohozene.
(int, int) _segBox(String text, double hh, bool vertical) {
  final pad = hh * 0.45;
  final w = (_segWidth(text, hh) + pad * 2).ceil(), h = (hh + pad * 2).ceil();
  return vertical ? (h, w) : (w, h);
}

/// Svitici cislice v barve col s jemnou zari. (x, y) je levy horni roh razitka.
/// Na vysku se text cte zdola nahoru jako u kinofilmovych fotaku.
void _stampSeg(Frame f, String text, double x, double y, double hh, int col, double glow, {bool vertical = false}) {
  final pad = hh * 0.45;
  final bw = (_segWidth(text, hh) + pad * 2).ceil(), bh = (hh + pad * 2).ceil();
  if (bw <= 0 || bh <= 0) return;
  final m = Float32List(bw * bh);
  _drawSeg(m, bw, bh, text, pad, pad, hh);
  final g = Uint8List(bw * bh * 4);
  for (var i = 0; i < m.length; i++) {
    g[i * 4] = (m[i] * 255).round();
    g[i * 4 + 3] = 255;
  }
  final bl = boxBlur(g, bw, bh, max(1, (hh * 0.18).round()), passes: 2);
  final cr = (col >> 16) & 255, cg = (col >> 8) & 255, cb = col & 255;
  final ox = x.round(), oy = y.round();
  for (var v = 0; v < bh; v++) {
    for (var u = 0; u < bw; u++) {
      final i = v * bw + u;
      final core = m[i];
      final halo = bl[i * 4] / 255 * glow;
      if (core <= 0 && halo <= 0.002) continue;
      final dx = vertical ? ox + v : ox + u;
      final dy = vertical ? oy + (bw - 1 - u) : oy + v;
      if (dx < 0 || dy < 0 || dx >= f.w || dy >= f.h) continue;
      final o = (dy * f.w + dx) * 4;
      for (var cc = 0; cc < 3; cc++) {
        final cv = cc == 0 ? cr : (cc == 1 ? cg : cb);
        var val = f.rgba[o + cc].toDouble();
        val = 255 - (255 - val) * (1 - cv / 255 * halo);
        if (core > 0) val = val * 0.15 + min(255, cv + 40) * 0.85;
        f.rgba[o + cc] = clamp255(val);
      }
    }
  }
}

const List<int> _dateColors = [0xFF8A2A, 0xFF3A2A, 0xFFD23A, 0xF4F4F4];

/// Text data podle formatu: 0 "28 4 '18", 1 "'18 4 28", 2 "28.04.2018", 3 "2018 04 28".
String dateText(int d, int m, int y, int format) {
  final yy = (y % 100).toString().padLeft(2, '0');
  final full = y.toString();
  switch (format) {
    case 1:
      return "'$yy $m $d";
    case 2:
      return '${d.toString().padLeft(2, '0')}.${m.toString().padLeft(2, '0')}.$full';
    case 3:
      return '$full ${m.toString().padLeft(2, '0')} ${d.toString().padLeft(2, '0')}';
    default:
      return "$d $m '$yy";
  }
}

/// Datum jako z kinofilmoveho fotaku: svitici cislice v rohu, vodorovne nebo na vysku.
void fxDateStamp(Frame f, FxCtx c, P p) {
  final text = dateText(p['day']!.round(), p['month']!.round(), p['year']!.round(), (p['format'] ?? 0).round());
  final vertical = (p['vertical'] ?? 0) > 0.5;
  final col = _dateColors[clampInt((p['color'] ?? 0).round(), 0, _dateColors.length - 1)];
  final hh = max(8.0, min(f.w, f.h) * 0.04 * p['size']!);
  final box = _segBox(text, hh, vertical);
  final corner = p['corner']!.round();
  final pad = min(f.w, f.h) * 0.045;
  final x = (corner == 1 || corner == 2) ? f.w - pad - box.$1 : pad;
  final y = corner >= 2 ? f.h - pad - box.$2 : pad;
  _stampSeg(f, text, x, y, hh, col, 0.9, vertical: vertical);
}

/// Zmensi obraz do vnitrniho obdelniku (cely se vejde, zbytek vyplni barva ramecku).
void _fitInto(Frame f, double l, double t, double r, double b, int col) {
  final src = f.copy();
  final iw = f.w - l - r, ih = f.h - t - b;
  if (iw < 4 || ih < 4) return;
  final k = min(iw / f.w, ih / f.h);
  final dw = f.w * k, dh = f.h * k;
  final ox = l + (iw - dw) / 2, oy = t + (ih - dh) / 2;
  final cr = (col >> 16) & 255, cg = (col >> 8) & 255, cb = col & 255;
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final i = (y * f.w + x) * 4;
      final sx = (x + 0.5 - ox) / k - 0.5, sy = (y + 0.5 - oy) / k - 0.5;
      if (sx < -0.5 || sy < -0.5 || sx > f.w - 0.5 || sy > f.h - 0.5) {
        f.rgba[i] = cr;
        f.rgba[i + 1] = cg;
        f.rgba[i + 2] = cb;
        continue;
      }
      final x0 = clampInt(sx.floor(), 0, f.w - 1), y0 = clampInt(sy.floor(), 0, f.h - 1);
      final x1 = clampInt(x0 + 1, 0, f.w - 1), y1 = clampInt(y0 + 1, 0, f.h - 1);
      final tx = sx - sx.floorToDouble(), ty = sy - sy.floorToDouble();
      for (var cc = 0; cc < 3; cc++) {
        final a = src.rgba[(y0 * f.w + x0) * 4 + cc] * (1 - tx) + src.rgba[(y0 * f.w + x1) * 4 + cc] * tx;
        final bb = src.rgba[(y1 * f.w + x0) * 4 + cc] * (1 - tx) + src.rgba[(y1 * f.w + x1) * 4 + cc] * tx;
        f.rgba[i + cc] = clamp255(a * (1 - ty) + bb * ty);
      }
    }
  }
}

/// Nazvy druhu ramecku (parametr Druh).
const List<String> kBorderNames = [
  'Náhled',
  'Okénko',
  'Instantní',
  'Papír',
  'Negativ',
  'Tenký bílý',
  'Kontaktní arch',
  'Starý tisk',
  'Zaoblené rohy',
  'Rámeček diáku',
];

/// Ramecky jako z naskenovaneho filmu, kontaktniho archu, instantni fotky nebo papiru.
void fxBorder(Frame f, FxCtx c, P p) {
  final v = p['variant']!.round();
  final size = p['size']!;
  final md = min(f.w, f.h).toDouble();
  final seed = 17 + v * 31 + (p['shape']! * 10).round();
  late double l, r, t, b; // sirka okraje na kazde strane
  var col = 0x0C0C0C;
  var rough = 1.0;
  var fineAmp = 0.4;
  var radius = 0.0;
  var soft = 0.8;
  switch (v) {
    case 0: // nahled: tenky cerny, nerovny
      l = r = t = b = md * (0.012 + size * 0.03);
      rough = 0.8;
    case 1: // okenko: silny cerny se zakulacenymi rohy
      l = r = t = b = md * (0.03 + size * 0.05);
      rough = 1.4;
      radius = md * 0.03;
    case 2: // instantni fotka: svetly, dole siroky
      l = r = t = md * (0.04 + size * 0.04);
      b = md * (0.16 + size * 0.08);
      col = 0xF1EEE7;
      rough = 0;
    case 3: // papir: kremovy s mekkym okrajem
      l = r = t = b = md * (0.04 + size * 0.06);
      col = 0xEDE6D8;
      rough = 0.5;
      soft = md * 0.01;
    case 4: // negativ: cerny pas s cisly policek
      l = r = md * (0.015 + size * 0.02);
      t = b = md * (0.07 + size * 0.04);
      rough = 0.3;
    case 6: // kontaktni arch: pas filmu s perforaci
      l = r = md * (0.01 + size * 0.015);
      t = b = md * (0.09 + size * 0.04);
      rough = 0.2;
    case 7: // stary tisk: bily vroubkovany okraj
      l = r = t = b = md * (0.035 + size * 0.05);
      col = 0xF5F2EA;
      rough = 1.0;
      fineAmp = 2.2;
    case 8: // zaoblene rohy
      l = r = t = b = md * (0.004 + size * 0.01);
      radius = md * (0.05 + size * 0.06);
      rough = 0;
    case 9: // ramecek diaku
      l = r = md * (0.08 + size * 0.05);
      t = b = md * (0.1 + size * 0.05);
      col = 0xE6E3DC;
      rough = 0;
      radius = md * 0.025;
    default: // tenky bily
      l = r = t = b = md * (0.015 + size * 0.025);
      col = 0xFAFAFA;
      rough = 0;
  }
  if ((p['fit'] ?? 0) > 0.5) _fitInto(f, l, t, r, b, col);
  final amp = md * 0.006 * rough;
  final nl = _Noise1(seed, f.h, md * 0.02), nr = _Noise1(seed + 1, f.h, md * 0.02);
  final nt = _Noise1(seed + 2, f.w, md * 0.02), nb = _Noise1(seed + 3, f.w, md * 0.02);
  final fine = _Noise1(seed + 4, max(f.w, f.h) + 2000, 2.5);
  final rng = Rng(seed + 9);
  final cr = (col >> 16) & 255, cg = (col >> 8) & 255, cb = col & 255;
  final light = col > 0x808080;
  for (var y = 0; y < f.h; y++) {
    final el = l + nl.at(y.toDouble()) * amp + fine.at(y.toDouble()) * amp * fineAmp;
    final er = r + nr.at(y.toDouble()) * amp + fine.at(y + 500.0) * amp * fineAmp;
    for (var x = 0; x < f.w; x++) {
      final et = t + nt.at(x.toDouble()) * amp + fine.at(x + 900.0) * amp * fineAmp;
      final eb = b + nb.at(x.toDouble()) * amp + fine.at(x + 1400.0) * amp * fineAmp;
      var dist = min(min(x - el, f.w - 1 - er - x), min(y - et, f.h - 1 - eb - y));
      if (radius > 0) {
        // zakulacene rohy
        final ix = x < el + radius ? el + radius - x : (x > f.w - 1 - er - radius ? x - (f.w - 1 - er - radius) : 0.0);
        final iy = y < et + radius ? et + radius - y : (y > f.h - 1 - eb - radius ? y - (f.h - 1 - eb - radius) : 0.0);
        if (ix > 0 && iy > 0) dist = radius - sqrt(ix * ix + iy * iy);
      }
      var a = 1 - (dist + soft) / (2 * soft); // 1 = ramecek, 0 = obraz
      a = a < 0 ? 0 : (a > 1 ? 1 : a);
      final i = (y * f.w + x) * 4;
      if (a <= 0) {
        // diak: jemny stin uvnitr okenka
        if (v == 9 && dist < md * 0.02) {
          final k = 1 - 0.35 * (1 - dist / (md * 0.02));
          f.rgba[i] = (f.rgba[i] * k).round();
          f.rgba[i + 1] = (f.rgba[i + 1] * k).round();
          f.rgba[i + 2] = (f.rgba[i + 2] * k).round();
        }
        continue;
      }
      final n = light ? (rng.next() - 0.5) * 10 : (rng.next() - 0.5) * 6;
      f.rgba[i] = clamp255(f.rgba[i] * (1 - a) + (cr + n) * a);
      f.rgba[i + 1] = clamp255(f.rgba[i + 1] * (1 - a) + (cg + n) * a);
      f.rgba[i + 2] = clamp255(f.rgba[i + 2] * (1 - a) + (cb + n) * a);
    }
  }
  if (v == 4 || v == 6) {
    // cisla policek na okraji negativu
    final hh = t * (v == 6 ? 0.22 : 0.32);
    final n = 10 + (p['shape']! * 20).round();
    final ty = v == 6 ? t * 0.58 : t * 0.3;
    _stampSeg(f, '$n', f.w * 0.12, ty - hh * 0.45, hh, 0xE88A3A, 0.5);
    _stampSeg(f, '${n}A', f.w * 0.62, ty - hh * 0.45, hh, 0xE88A3A, 0.5);
    _stampSeg(f, '${n + 1}', f.w * 0.4, f.h - b + (v == 6 ? b * 0.1 : b * 0.38) - hh * 0.45, hh, 0xE88A3A, 0.5);
  }
  if (v == 6) {
    // perforace nahore a dole
    final hw = md * 0.03, hhole = md * 0.022, step = md * 0.065;
    for (final yy in [t * 0.12, f.h - b + b * 0.66]) {
      for (var xx = step * 0.3; xx < f.w - hw; xx += step) {
        for (var y = yy.round(); y < (yy + hhole).round() && y < f.h; y++) {
          for (var x = xx.round(); x < (xx + hw).round() && x < f.w; x++) {
            if (y < 0) continue;
            final i = (y * f.w + x) * 4;
            f.rgba[i] = 205;
            f.rgba[i + 1] = 200;
            f.rgba[i + 2] = 190;
          }
        }
      }
    }
  }
}

const List<String> kPaperNames = ['Bristol', 'Kraft', 'Novinový', 'Akvarel', 'Karton'];

/// Struktura papiru: vlakna, skvrny a barva podle druhu.
void fxPaper(Frame f, FxCtx c, P p) {
  final amt = p['amount']!, warm = p['warm']!;
  final v = clampInt((p['variant'] ?? 0).round(), 0, 4);
  // sila skvrn, vlaken a barva papiru pro kazdy druh
  const blots = [14.0, 18.0, 10.0, 34.0, 16.0];
  const fibers = [12.0, 24.0, 18.0, 6.0, 26.0];
  const tints = [0xF4F1EA, 0xC9A57E, 0xE6DEC6, 0xF2EEE6, 0xCFCAC0];
  const tintAmt = [0.08, 0.4, 0.25, 0.1, 0.3];
  final big = _Noise1(c.seed + 51, f.w + f.h, (v == 3 ? 90 : 60) * c.u);
  final big2 = _Noise1(c.seed + 77, f.w + f.h, (v == 3 ? 55 : 37) * c.u);
  final rng = Rng(c.seed * 31 + 5);
  final tr = (tints[v] >> 16) & 255, tg = (tints[v] >> 8) & 255, tb = tints[v] & 255;
  final ta = tintAmt[v] * amt;
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final i = (y * f.w + x) * 4;
      final blot = big.at(x + y * 0.37) * big2.at(y + x * 0.21);
      final fib = (rng.next() - 0.5);
      final k = amt * (blot * blots[v] + fib * fibers[v]);
      for (var cc = 0; cc < 3; cc++) {
        final tc = cc == 0 ? tr : (cc == 1 ? tg : tb);
        // nasobeni barvou papiru, jako tisk na papir
        var val = f.rgba[i + cc] * (1 - ta) + f.rgba[i + cc] * tc / 255 * ta + k;
        val = val * (1 - amt * 0.06) + 236 * amt * 0.06;
        if (cc == 0) val += warm * amt * 14;
        if (cc == 2) val -= warm * amt * 14;
        f.rgba[i + cc] = clamp255(val);
      }
    }
  }
}

void _dot(Frame f, double cx, double cy, double rad, int v, double a) {
  final x0 = max(0, (cx - rad - 1).floor()), x1 = min(f.w - 1, (cx + rad + 1).ceil());
  final y0 = max(0, (cy - rad - 1).floor()), y1 = min(f.h - 1, (cy + rad + 1).ceil());
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      final d = sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
      var w = (rad + 0.5 - d);
      w = w < 0 ? 0 : (w > 1 ? 1 : w);
      if (w <= 0) continue;
      final i = (y * f.w + x) * 4;
      final k = w * a;
      for (var cc = 0; cc < 3; cc++) {
        f.rgba[i + cc] = clamp255(f.rgba[i + cc] * (1 - k) + v * k);
      }
    }
  }
}

/// Prach, chlupy a skrabance jako na naskenovanem filmu. Ton: tmavy (-1) az svetly (1).
void fxDust(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  final tone = (p['tone'] ?? 0.5).clamp(-1.0, 1.0);
  final pWhite = 0.5 + tone * 0.5;
  final rng = Rng(c.seed * 13 + (p['variant']! * 97).round() + 3);
  final area = f.w * f.h / (900.0 * 1200.0);
  final specks = (amt * 260 * area).round();
  for (var k = 0; k < specks; k++) {
    final white = rng.next() < pWhite;
    _dot(f, rng.next() * f.w, rng.next() * f.h, (0.4 + rng.next() * 1.8) * c.u, white ? 245 : 15,
        0.45 + rng.next() * 0.5);
  }
  final hairs = (amt * 7 * sqrt(area) + 0.5).floor();
  for (var k = 0; k < hairs; k++) {
    var x = rng.next() * f.w, y = rng.next() * f.h;
    var a = rng.next() * 2 * pi;
    final len = (30 + rng.next() * 130) * c.u;
    final bend = (rng.next() - 0.5) * 0.08;
    final white = rng.next() < pWhite;
    for (var s = 0.0; s < len; s += 0.7) {
      _dot(f, x, y, 0.55 * c.u, white ? 240 : 20, 0.55);
      x += cos(a) * 0.7;
      y += sin(a) * 0.7;
      a += bend;
    }
  }
  final scratches = (amt * 3 + 0.3).floor();
  for (var k = 0; k < scratches; k++) {
    final sx = rng.next() * f.w;
    final drift = _Noise1(c.seed + k * 7, f.h, 120 * c.u);
    final a = 0.15 + rng.next() * 0.25;
    final sv = rng.next() < pWhite ? 235 : 25;
    for (var y = 0; y < f.h; y++) {
      final x = (sx + drift.at(y.toDouble()) * 4 * c.u).round();
      if (x < 0 || x >= f.w) continue;
      final i = (y * f.w + x) * 4;
      for (var cc = 0; cc < 3; cc++) {
        f.rgba[i + cc] = clamp255(f.rgba[i + cc] * (1 - a) + sv * a);
      }
    }
  }
}

/// Svetelny unik: teple svetlo prosvitne od okraje filmu.
void fxLightLeak(Frame f, FxCtx c, P p) {
  final amt = p['amount']!, pos = p['position']!, hue = p['hue']!;
  // bod na obvodu obrazku: 0..1 dokola od leveho horniho rohu
  final per = (pos % 1) * 4;
  double px, py;
  if (per < 1) {
    px = per * f.w;
    py = 0;
  } else if (per < 2) {
    px = f.w.toDouble();
    py = (per - 1) * f.h;
  } else if (per < 3) {
    px = (3 - per) * f.w;
    py = f.h.toDouble();
  } else {
    px = 0;
    py = (4 - per) * f.h;
  }
  final big = max(f.w, f.h) * 0.75;
  final r1 = 255.0, g1 = 58 + hue * 120, b1 = 16 + hue * 20;
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final dx = (x - px) / big, dy = (y - py) / big;
      final d2 = dx * dx + dy * dy;
      final w = exp(-d2 * 3) * amt;
      final core = exp(-d2 * 18) * amt * 0.6;
      if (w < 0.003) continue;
      final i = (y * f.w + x) * 4;
      for (var cc = 0; cc < 3; cc++) {
        final base = f.rgba[i + cc] / 255;
        final cv = cc == 0 ? r1 : (cc == 1 ? g1 : b1);
        final lc = min(1.0, cv / 255 * w + core);
        f.rgba[i + cc] = clamp255((1 - (1 - base) * (1 - lc)) * 255);
      }
    }
  }
}

/// Sken: jemne vodorovne pruhy a sum jako ze stareho skeneru.
void fxScan(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  final rows = _Noise1(c.seed + 3, f.h, 3 * c.u);
  final bands = _Noise1(c.seed + 8, f.h, 90 * c.u);
  final rng = Rng(c.seed * 5 + 1);
  for (var y = 0; y < f.h; y++) {
    final off = (rows.at(y.toDouble()) * 7 + bands.at(y.toDouble()) * 10) * amt;
    final line = rng.next() < 0.004 * amt ? 18 * amt : 0.0;
    for (var x = 0; x < f.w; x++) {
      final i = (y * f.w + x) * 4;
      for (var cc = 0; cc < 3; cc++) {
        f.rgba[i + cc] = clamp255(f.rgba[i + cc] + off + line);
      }
    }
  }
}

/// Barevny tonovani stinu a svetel (split toning). Odstiny ve stupnich.
void fxSplitTone(Frame f, FxCtx c, P p) {
  final amt = p['amount']! * 150;
  final bal = p['balance']!;
  final sh = p['shadow']! * pi / 180, hi = p['highlight']! * pi / 180;
  final sr = 0.5 * cos(sh), sg = 0.5 * cos(sh - 2.094), sb = 0.5 * cos(sh + 2.094);
  final hr = 0.5 * cos(hi), hg = 0.5 * cos(hi - 2.094), hb = 0.5 * cos(hi + 2.094);
  final pivot = 0.5 + bal * 0.3;
  for (var i = 0; i < f.rgba.length; i += 4) {
    final l = luma(f.rgba[i], f.rgba[i + 1], f.rgba[i + 2]) / 255;
    var ws = l < pivot ? (pivot - l) / pivot : 0.0;
    var wh = l > pivot ? (l - pivot) / (1 - pivot) : 0.0;
    ws = ws * ws * (3 - 2 * ws);
    wh = wh * wh * (3 - 2 * wh);
    f.rgba[i] = clamp255(f.rgba[i] + (sr * ws + hr * wh) * amt);
    f.rgba[i + 1] = clamp255(f.rgba[i + 1] + (sg * ws + hg * wh) * amt);
    f.rgba[i + 2] = clamp255(f.rgba[i + 2] + (sb * ws + hb * wh) * amt);
  }
}

/// Rameno filmu: svetla se mekce zastavi misto ostreho prepalu.
void fxShoulder(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  if (amt < 0.01) return;
  final knee = 1 - 0.5 * amt;
  final t = Uint8List(256);
  final norm = 1 - exp(-3.0);
  for (var i = 0; i < 256; i++) {
    final v = i / 255;
    double o = v;
    if (v > knee) o = knee + (1 - knee) * (1 - exp(-3 * (v - knee) / (1 - knee))) / norm * 0.92;
    t[i] = clamp255(o * 255);
  }
  for (var i = 0; i < f.rgba.length; i += 4) {
    f.rgba[i] = t[f.rgba[i]];
    f.rgba[i + 1] = t[f.rgba[i + 1]];
    f.rgba[i + 2] = t[f.rgba[i + 2]];
  }
}

/// Analogovy pocit: zjemni nejjemnejsi detaily a barvy se lehce rozlijou jako na barevnem filmu.
void fxAnalogFeel(Frame f, FxCtx c, P p) {
  final a = p['amount']!;
  if (a < 0.01) return;
  final soft = boxBlur(f.rgba, f.w, f.h, max(1, (1.2 * c.u).round()), passes: 1);
  final chroma = boxBlur(f.rgba, f.w, f.h, max(2, (4 * c.u).round()), passes: 2);
  final k = 0.6 * a;
  for (var i = 0; i < f.rgba.length; i += 4) {
    final br = f.rgba[i] * (1 - k) + soft[i] * k;
    final bg = f.rgba[i + 1] * (1 - k) + soft[i + 1] * k;
    final bb = f.rgba[i + 2] * (1 - k) + soft[i + 2] * k;
    final lb = luma(br, bg, bb);
    final lc = luma(chroma[i], chroma[i + 1], chroma[i + 2]);
    f.rgba[i] = clamp255(lb + (br - lb) * (1 - k) + (chroma[i] - lc) * k);
    f.rgba[i + 1] = clamp255(lb + (bg - lb) * (1 - k) + (chroma[i + 1] - lc) * k);
    f.rgba[i + 2] = clamp255(lb + (bb - lb) * (1 - k) + (chroma[i + 2] - lc) * k);
  }
}

/// Pulz snimku: jas kazdeho snimku nepatrne kolisa jako u stare kamery.
void fxFramePulse(Frame f, FxCtx c, P p) {
  final rng = Rng(c.seed * 131 + 7);
  final d = (rng.next() - 0.5) * 2 * p['amount']! * 30;
  final g = 1 + (rng.next() - 0.5) * p['amount']! * 0.12;
  for (var i = 0; i < f.rgba.length; i += 4) {
    f.rgba[i] = clamp255(f.rgba[i] * g + d);
    f.rgba[i + 1] = clamp255(f.rgba[i + 1] * g + d);
    f.rgba[i + 2] = clamp255(f.rgba[i + 2] * g + d);
  }
}

/// Chveni filmu v kamere: cely obraz se snimek po snimku lehce posune.
void fxJitter(Frame f, FxCtx c, P p) {
  final rng = Rng(c.seed * 53 + 11);
  final dx = ((rng.next() - 0.5) * 2 * p['amount']! * 6 * c.u).round();
  final dy = ((rng.next() - 0.5) * 2 * p['amount']! * 4 * c.u).round();
  if (dx == 0 && dy == 0) return;
  final src = Uint8List.fromList(f.rgba);
  for (var y = 0; y < f.h; y++) {
    final sy = clampInt(y - dy, 0, f.h - 1);
    for (var x = 0; x < f.w; x++) {
      final sx = clampInt(x - dx, 0, f.w - 1);
      final o = (y * f.w + x) * 4, si = (sy * f.w + sx) * 4;
      f.rgba[o] = src[si];
      f.rgba[o + 1] = src[si + 1];
      f.rgba[o + 2] = src[si + 2];
    }
  }
}

/// Snimkova frekvence: obraz sam nemeni, export a nahled podle ni drzi snimky (trhany pohyb).
void fxFrameRate(Frame f, FxCtx c, P p) {}

/// Overscan: zaoblene tmave okraje jako u stare televize nebo projekce.
void fxOverscan(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  final md = min(f.w, f.h).toDouble();
  final inset = md * 0.05 * amt;
  final radius = md * (0.05 + 0.05 * amt);
  final soft = max(1.5, md * 0.006);
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      var dist = min(min(x - inset, f.w - 1 - inset - x), min(y - inset, f.h - 1 - inset - y));
      final ix = x < inset + radius ? inset + radius - x : (x > f.w - 1 - inset - radius ? x - (f.w - 1 - inset - radius) : 0.0);
      final iy = y < inset + radius ? inset + radius - y : (y > f.h - 1 - inset - radius ? y - (f.h - 1 - inset - radius) : 0.0);
      if (ix > 0 && iy > 0) dist = radius - sqrt(ix * ix + iy * iy);
      var a = 1 - (dist + soft) / (2 * soft);
      a = a < 0 ? 0 : (a > 1 ? 1 : a);
      // jemne ztmaveni u okraje uvnitr
      final edge = (1 - dist / (md * 0.12)).clamp(0.0, 1.0) * 0.25 * amt;
      final k = (1 - a) * (1 - edge);
      final i = (y * f.w + x) * 4;
      f.rgba[i] = (f.rgba[i] * k).round();
      f.rgba[i + 1] = (f.rgba[i + 1] * k).round();
      f.rgba[i + 2] = (f.rgba[i + 2] * k).round();
    }
  }
}

/// Pruhy: siroke vodorovne pasy jasu jako u spatneho signalu nebo skeneru.
void fxBanding(Frame f, FxCtx c, P p) {
  final amt = p['amount']! * 14;
  final period = max(4.0, p['size']! * 24 * c.u);
  final noise = _Noise1(c.seed + 21, f.h, period * 0.7);
  for (var y = 0; y < f.h; y++) {
    final d = (sin(y / period * 2 * pi + c.time * 2) * 0.6 + noise.at(y.toDouble()) * 0.6) * amt;
    for (var x = 0; x < f.w; x++) {
      final i = (y * f.w + x) * 4;
      f.rgba[i] = clamp255(f.rgba[i] + d);
      f.rgba[i + 1] = clamp255(f.rgba[i + 1] + d);
      f.rgba[i + 2] = clamp255(f.rgba[i + 2] + d);
    }
  }
}

/// Tiskovy rastr: jemne body jako v casopise.
void fxMagazine(Frame f, FxCtx c, P p) {
  final amt = p['amount']!;
  final cell = max(2.5, p['size']! * 5 * c.u);
  const ca = 0.7071, sa = 0.7071;
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final u = (x * ca + y * sa) / cell, v = (-x * sa + y * ca) / cell;
      final fu = u - u.floorToDouble() - 0.5, fv = v - v.floorToDouble() - 0.5;
      final d = sqrt(fu * fu + fv * fv);
      final i = (y * f.w + x) * 4;
      final l = luma(f.rgba[i], f.rgba[i + 1], f.rgba[i + 2]) / 255;
      final rad = 0.62 * sqrt(1 - l);
      var ink = (rad - d) * cell;
      ink = ink < 0 ? 0 : (ink > 1 ? 1 : ink);
      final k = 1 - amt * (0.28 * ink + 0.06);
      f.rgba[i] = clamp255(f.rgba[i] * k + amt * 10);
      f.rgba[i + 1] = clamp255(f.rgba[i + 1] * k + amt * 8);
      f.rgba[i + 2] = clamp255(f.rgba[i + 2] * k + amt * 2);
    }
  }
}
