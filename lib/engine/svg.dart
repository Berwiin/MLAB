import 'dart:typed_data';

import 'frame.dart';

String _hex(int c) => '#${c.toRadixString(16).padLeft(6, '0')}';

/// Prevede dithrovanou mrizku na SVG. Kazda barva je jedna cesta z vodorovnych useku,
/// takze soubor zustane maly a hodi se pro tisk, vinyl nebo vysivku.
/// Pri [transparentBg] se nejsvetlejsi barva nekresli a pozadi zustane pruhledne.
String gridToSvg(Frame g, {int cell = 1, bool transparentBg = true}) {
  final w = g.w, h = g.h;
  final px = g.rgba.buffer.asUint32List(g.rgba.offsetInBytes, w * h);
  int rgbOf(int i) {
    final b = g.rgba;
    return (b[i * 4] << 16) | (b[i * 4 + 1] << 8) | b[i * 4 + 2];
  }

  // nejsvetlejsi barva = pozadi
  var bg = rgbOf(0);
  var bgLuma = -1.0;
  final seen = <int>{};
  for (var i = 0; i < w * h; i++) {
    final c = rgbOf(i);
    if (seen.add(c)) {
      final l = luma((c >> 16) & 255, (c >> 8) & 255, c & 255);
      if (l > bgLuma) {
        bgLuma = l;
        bg = c;
      }
    }
  }

  final paths = <int, StringBuffer>{};
  for (var y = 0; y < h; y++) {
    var x = 0;
    while (x < w) {
      final c = rgbOf(y * w + x);
      var e = x + 1;
      while (e < w && px[y * w + e] == px[y * w + x]) {
        e++;
      }
      final len = e - x;
      if (!(transparentBg && c == bg)) {
        final sb = paths.putIfAbsent(c, () => StringBuffer());
        sb.write('M$x $y' 'h$len' 'v1' 'h-$len' 'z');
      }
      x = e;
    }
  }

  final out = StringBuffer();
  out.write('<svg xmlns="http://www.w3.org/2000/svg" width="${w * cell}" height="${h * cell}" '
      'viewBox="0 0 $w $h" shape-rendering="crispEdges">\n');
  if (!transparentBg) {
    out.write('<rect width="$w" height="$h" fill="${_hex(bg)}"/>\n');
  }
  paths.forEach((c, sb) {
    out.write('<path fill="${_hex(c)}" d="$sb"/>\n');
  });
  out.write('</svg>\n');
  return out.toString();
}

Uint8List svgBytes(String svg) => Uint8List.fromList(svg.codeUnits);
