import 'dart:math';

class Palette {
  final String name;
  final List<int> colors; // 0xRRGGBB
  const Palette(this.name, this.colors);
}

/// Prednastavene palety. Poradi od nejtmavsi po nejsvetlejsi.
const List<Palette> kPalettes = [
  Palette('Mono', [0x000000, 0xFFFFFF]),
  Palette('Paper', [0x1B1B1F, 0xE8E6D0]),
  Palette('Newsprint', [0x2B2B2B, 0xD9D4C5]),
  Palette('Acidic', [0x28282C, 0x242985, 0x2834EE, 0x4C85F9, 0xC6F81F, 0x81F27E, 0x76D2ED]),
  Palette('Game Boy', [0x0F380F, 0x306230, 0x8BAC0F, 0x9BBC0F]),
  Palette('Game Boy Pocket', [0x000000, 0x545454, 0xA9A9A9, 0xFFFFFF]),
  Palette('Game Boy Color', [0x081820, 0x346856, 0x88C070, 0xE0F8D0]),
  Palette('CGA 1', [0x000000, 0x55FFFF, 0xFF55FF, 0xFFFFFF]),
  Palette('CGA 2', [0x000000, 0x55FF55, 0xFF5555, 0xFFFF55]),
  Palette('EGA', [
    0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xAA5500, 0xAAAAAA,
    0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF
  ]),
  Palette('C64', [
    0x000000, 0x352879, 0x433900, 0x574200, 0x68372B, 0x6C5EB5, 0x6F4F25, 0x6F3D86,
    0x58A9A9, 0x70A4B2, 0x588D43, 0x9AD284, 0xB8C76F, 0xB55E56, 0xFFFFFF, 0xCCCCCC
  ]),
  Palette('ZX Spectrum', [
    0x000000, 0x0000D7, 0xD70000, 0xD700D7, 0x00D700, 0x00D7D7, 0xD7D700, 0xD7D7D7
  ]),
  Palette('Amber CRT', [0x1A0F00, 0x6B3A00, 0xE08A00, 0xFFC95C]),
  Palette('Green CRT', [0x001A00, 0x006B1A, 0x00E040, 0xA8FFB0]),
  Palette('Vaporwave', [0x1B1042, 0x5A2A9E, 0xFF4FA3, 0x3FE0D0, 0xFFF3B0]),
  Palette('Sunset', [0x1D1135, 0x6A1B5E, 0xC8365B, 0xF28C38, 0xFFE9A8]),
  Palette('Cyberpunk', [0x0B0B1E, 0x2B1B5E, 0xFF2A6D, 0x05D9E8, 0xFFF200]),
  Palette('Ocean', [0x03141F, 0x0B3C5D, 0x328CC1, 0x8FD3F4, 0xF1FAFF]),
  Palette('Forest', [0x0D1B12, 0x1F4D2B, 0x4C8C3A, 0xA6C36F, 0xEFE7B0]),
  Palette('Blood Moon', [0x0A0000, 0x4A0A0A, 0xB01E1E, 0xFF6B3D, 0xFFE0B0]),
  Palette('Pico 8', [
    0x000000, 0x1D2B53, 0x7E2553, 0x008751, 0xAB5236, 0x5F574F, 0xC2C3C7, 0xFFF1E8,
    0xFF004D, 0xFFA300, 0xFFEC27, 0x00E436, 0x29ADFF, 0x83769C, 0xFF77A8, 0xFFCCAA
  ]),
  Palette('Gray 4', [0x000000, 0x555555, 0xAAAAAA, 0xFFFFFF]),
  Palette('Gray 8', [0x000000, 0x242424, 0x494949, 0x6D6D6D, 0x929292, 0xB6B6B6, 0xDBDBDB, 0xFFFFFF]),
  Palette('RGB primaries', [0x000000, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFFFF]),
  Palette('CMYK', [0xFFFFFF, 0x00FFFF, 0xFF00FF, 0xFFFF00, 0x000000]),
  Palette('Blueprint', [0x0A2A66, 0x2E5FB5, 0xBFD7FF, 0xFFFFFF]),
  Palette('Sepia', [0x2B1A0E, 0x6B4A2B, 0xB48A5A, 0xEBD5A8]),
  Palette('Pastel', [0x2E2A4F, 0x7A6FB3, 0xF2A7C3, 0xFDE2B3, 0xFFF8F0]),
  Palette('Nord', [0x2E3440, 0x4C566A, 0x88C0D0, 0xD8DEE9, 0xECEFF4]),
  Palette('Dracula', [0x282A36, 0x6272A4, 0xFF79C6, 0x8BE9FD, 0xF8F8F2]),
  Palette('Solarized', [0x002B36, 0x268BD2, 0xB58900, 0xCB4B16, 0xFDF6E3]),
  Palette('Matcha', [0x1E2A1E, 0x4F6B3A, 0x9DBA6B, 0xE8E4C9]),
  Palette('Láva', [0x120404, 0x5C0A0A, 0xD9381E, 0xFFA62B, 0xFFF1C1]),
  Palette('Led', [0x0B132B, 0x1C2541, 0x3A506B, 0x5BC0BE, 0xEAF6FF]),
  Palette('Rose gold', [0x2B1B1F, 0x7D4E57, 0xD4A5A5, 0xF6E1D3]),
  Palette('Neon noir', [0x050505, 0x3A0CA3, 0xF72585, 0x4CC9F0]),
  Palette('Poušť', [0x3D2B1F, 0x9C6644, 0xD9A066, 0xF2E3C6]),
  Palette('Laguna', [0x03252B, 0x0A6E73, 0x2BC4B0, 0xF4F1DE]),
  Palette('Riso', [0x1B1B1B, 0x0078BF, 0xFF48B0, 0xFFE800, 0xF7F3E8]),
  Palette('Mint a čokoláda', [0x2B1D14, 0x5E3A25, 0x98D7C2, 0xEFFFF8]),
];

/// Rovnomerne rozlozena sedotonova paleta o n urovnich.
List<int> grayLevels(int n) {
  final out = <int>[];
  for (var i = 0; i < n; i++) {
    final v = (255 * i / max(1, n - 1)).round();
    out.add((v << 16) | (v << 8) | v);
  }
  return out;
}

/// Barevne urovne na kanal, napriklad 3 urovne dava 27 barev.
List<int> rgbLevels(int n) {
  final out = <int>[];
  for (var r = 0; r < n; r++) {
    for (var g = 0; g < n; g++) {
      for (var b = 0; b < n; b++) {
        int c(int i) => (255 * i / max(1, n - 1)).round();
        out.add((c(r) << 16) | (c(g) << 8) | c(b));
      }
    }
  }
  return out;
}

double _l(int c) =>
    0.299 * ((c >> 16) & 255) + 0.587 * ((c >> 8) & 255) + 0.114 * (c & 255);

List<int> sortByLuma(List<int> cols) {
  final r = List<int>.from(cols);
  r.sort((a, b) => _l(a).compareTo(_l(b)));
  return r;
}

/// Median cut nad RGBA bajty (staci maly nahled).
List<int> extractPalette(List<int> rgba, int count) {
  final px = <List<int>>[];
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    px.add([rgba[i], rgba[i + 1], rgba[i + 2]]);
  }
  if (px.isEmpty) return [0x000000, 0xFFFFFF];
  var boxes = <List<List<int>>>[px];
  while (boxes.length < count) {
    boxes.sort((a, b) => b.length.compareTo(a.length));
    final big = boxes.removeAt(0);
    if (big.length < 2) {
      boxes.add(big);
      break;
    }
    var ch = 0;
    var span = -1;
    for (var c = 0; c < 3; c++) {
      var lo = 255, hi = 0;
      for (final e in big) {
        if (e[c] < lo) lo = e[c];
        if (e[c] > hi) hi = e[c];
      }
      if (hi - lo > span) {
        span = hi - lo;
        ch = c;
      }
    }
    big.sort((a, b) => a[ch].compareTo(b[ch]));
    final mid = big.length ~/ 2;
    boxes.add(big.sublist(0, mid));
    boxes.add(big.sublist(mid));
  }
  final res = <int>[];
  for (final b in boxes) {
    if (b.isEmpty) continue;
    var r = 0, g = 0, bl = 0;
    for (final e in b) {
      r += e[0];
      g += e[1];
      bl += e[2];
    }
    final n = b.length;
    res.add(((r ~/ n) << 16) | ((g ~/ n) << 8) | (bl ~/ n));
  }
  return sortByLuma(res);
}

/// Prechod mezi dvema barvami o n krocich (n je alespon 2).
List<int> gradientPalette(int a, int b, int n) {
  final steps = max(2, n);
  final out = <int>[];
  for (var i = 0; i < steps; i++) {
    final t = i / (steps - 1);
    int ch(int s) {
      final x = (a >> s) & 255, y = (b >> s) & 255;
      return (x + (y - x) * t).round();
    }

    out.add((ch(16) << 16) | (ch(8) << 8) | ch(0));
  }
  return out;
}

String hexOf(int c) => '#${c.toRadixString(16).padLeft(6, '0').toUpperCase()}';

String paletteToText(List<int> cols) => cols.map(hexOf).join(' ');

/// Najde sestimistne hex kody v textu, funguje s radky z Lospecu i s mezerami.
List<int> parseHexPalette(String text) {
  final re = RegExp(r'(?<![0-9a-fA-F])#?([0-9a-fA-F]{6})(?![0-9a-fA-F])');
  final out = <int>[];
  for (final m in re.allMatches(text)) {
    out.add(int.parse(m.group(1)!, radix: 16));
    if (out.length >= 64) break;
  }
  return out;
}
