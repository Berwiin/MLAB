import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'camera_tilt.dart';
import 'style.dart';

/// Mrizky do hledacku. Poradi se uklada, nove pridavat na konec.
const List<String> kGridNames = [
  'Bez mřížky',
  'Třetiny',
  'Čtvrtiny',
  'Jemná síť',
  'Zlatý řez',
  'Zlatá spirála',
  'Diagonály',
  'Trojúhelníky',
  'Střed',
  'Terč',
  'Čtverec 1:1',
  'Formát 16:9',
  'Filmové pruhy',
  'Hledáček',
];

/// Mrizky, ktere jde otacet (spirala a trojuhelniky miri do jednoho rohu).
bool gridTurns(int g) => g == 5 || g == 7;

/// Barvy kulicek na obtazeni tvaru.
const List<Color> kDotColors = [
  Color(0xFFFF3B30),
  Color(0xFF34D43A),
  Color(0xFFFFD60A),
  Color(0xFF30C8FF),
  Color(0xFFFF4FD8),
  Colors.white,
];

/// Tvary vyrovnavacich bodu.
const List<String> kPointShapes = ['Zaměřovač', 'Kříž', 'Kruh', 'Čtverec', 'Trojúhelník', 'Kosočtverec'];

/// Kulicka nebo bod, poloha 0..1 v hledacku.
class Dot {
  final Offset at;
  final int color;
  final int shape; // jen u bodu, viz kPointShapes
  final double size; // 0.5 az 3
  const Dot(this.at, this.color, {this.shape = 0, this.size = 1});

  Dot copyWith({Offset? at, int? color, int? shape, double? size}) =>
      Dot(at ?? this.at, color ?? this.color, shape: shape ?? this.shape, size: size ?? this.size);

  List<num> toJson() => [at.dx, at.dy, color, shape, size];

  /// Starsi zapis mel u bodu jen polohu, u kulicek polohu a barvu.
  static Dot fromJson(List o, {int color = 0}) => Dot(
      Offset((o[0] as num).toDouble(), (o[1] as num).toDouble()),
      o.length > 2 ? (o[2] as num).toInt().clamp(0, kDotColors.length - 1).toInt() : color,
      shape: o.length > 3 ? (o[3] as num).toInt().clamp(0, kPointShapes.length - 1).toInt() : 0,
      size: o.length > 4 ? (o[4] as num).toDouble().clamp(0.5, 3.0).toDouble() : 1);
}

Path pointShape(int shape, Offset o, double r) {
  final p = Path();
  void line(double x0, double y0, double x1, double y1) => p
    ..moveTo(o.dx + x0, o.dy + y0)
    ..lineTo(o.dx + x1, o.dy + y1);
  void poly(List<(double, double)> l) => p.addPolygon([for (final (x, y) in l) o + Offset(x * r, y * r)], true);
  switch (shape) {
    case 1:
      line(-r, 0, r, 0);
      line(0, -r, 0, r);
    case 2:
      p.addOval(Rect.fromCircle(center: o, radius: r));
      p.addOval(Rect.fromCircle(center: o, radius: 0.8));
    case 3:
      p.addRect(Rect.fromCircle(center: o, radius: r * 0.9));
      p.addOval(Rect.fromCircle(center: o, radius: 0.8));
    case 4:
      poly(const [(0, -1.05), (1, 0.75), (-1, 0.75)]);
      p.addOval(Rect.fromCircle(center: o, radius: 0.8));
    case 5:
      poly(const [(0, -1.1), (1.1, 0), (0, 1.1), (-1.1, 0)]);
      p.addOval(Rect.fromCircle(center: o, radius: 0.8));
    default:
      p.addOval(Rect.fromCircle(center: o, radius: r));
      final a = r * 1.5, b = min(3.0, r * 0.3);
      line(-a, 0, -b, 0);
      line(b, 0, a, 0);
      line(0, -a, 0, -b);
      line(0, b, 0, a);
  }
  return p;
}

/// Spojeni kulicek do obrysu. Kazda barva zvlast: hleda se nejkratsi cara pres vsechny kulicky,
/// takze kazda ma nejvys dva sousedy a cara jde i pres spicky. Dal nez [reach] (podil sirky
/// hledacku) se nespojuje. Obrys zustane otevreny, uzavre se jen kdyz jsou jeho konce u sebe
/// stejne blizko jako ostatni kulicky.
List<(int, int)> linkDots(List<Dot> dots, double reach, {double aspect = 0.75}) {
  final out = <(int, int)>[];
  for (final color in {for (final d in dots) d.color}) {
    final ids = [for (var i = 0; i < dots.length; i++) if (dots[i].color == color) i];
    final n = ids.length;
    if (n < 2) continue;
    final dist = Float64List(n * n);
    for (var a = 0; a < n; a++) {
      for (var b = 0; b < n; b++) {
        final d = dots[ids[a]].at - dots[ids[b]].at;
        dist[a * n + b] = Offset(d.dx, d.dy / aspect).distance;
      }
    }
    // preruseni cary stoji vic nez kterekoli povolene spojeni; n = volny konec, ten je zadarmo
    final gap = reach * 1.6;
    double cost(int a, int b) {
      if (a == n || b == n) return 0;
      final d = dist[a * n + b];
      return d <= reach ? d : gap;
    }

    // zacatek: vzdy nejblizsi dalsi kulicka
    final left = {for (var k = 1; k < n; k++) k};
    final t = [n, 0];
    while (left.isNotEmpty) {
      final from = t.last;
      final next = left.reduce((a, b) => dist[from * n + b] < dist[from * n + a] ? b : a);
      left.remove(next);
      t.add(next);
    }
    // vylepsovani: prevraceni useku a presun kratkych useku jinam
    final m = t.length;
    for (var pass = 0; pass < 24; pass++) {
      var better = false;
      for (var i = 0; i < m - 1; i++) {
        for (var j = i + 2; j < m; j++) {
          if (i == 0 && j == m - 1) continue;
          final a = t[i], b = t[i + 1], c = t[j], e = t[(j + 1) % m];
          if (cost(a, c) + cost(b, e) < cost(a, b) + cost(c, e) - 1e-9) {
            t.setRange(i + 1, j + 1, t.sublist(i + 1, j + 1).reversed.toList());
            better = true;
          }
        }
      }
      for (var len = 1; len <= 3 && len < m - 2; len++) {
        for (var i = 1; i + len <= m; i++) {
          final a = t[i - 1], b = t[i], c = t[i + len - 1], e = t[(i + len) % m];
          final gain = cost(a, b) + cost(c, e) - cost(a, e);
          if (gain <= 1e-9) continue;
          var best = 1e-9, at = -1;
          var flip = false;
          for (var j = 0; j < m; j++) {
            if (j >= i - 1 && j < i + len) continue;
            final x = t[j], y = t[(j + 1) % m];
            final keep = gain + cost(x, y) - cost(x, b) - cost(c, y);
            final turned = gain + cost(x, y) - cost(x, c) - cost(b, y);
            if (keep > best) (best, at, flip) = (keep, j, false);
            if (turned > best) (best, at, flip) = (turned, j, true);
          }
          if (at < 0) continue;
          final part = t.sublist(i, i + len);
          t.removeRange(i, i + len);
          t.insertAll(at < i ? at + 1 : at + 1 - len, flip ? part.reversed.toList() : part);
          better = true;
        }
      }
      if (!better) break;
    }
    // cara se rozdeli tam, kde je mezera moc velka
    final z = t.indexOf(n);
    final path = [...t.sublist(z + 1), ...t.sublist(0, z)];
    var start = 0;
    for (var k = 1; k <= n; k++) {
      if (k < n && dist[path[k - 1] * n + path[k]] <= reach) {
        out.add((ids[path[k - 1]], ids[path[k]]));
        continue;
      }
      if (k - start > 3) {
        final l = [for (var q = start + 1; q < k; q++) dist[path[q - 1] * n + path[q]]]..sort();
        final d = dist[path[start] * n + path[k - 1]];
        if (d <= reach && d <= l[l.length ~/ 2] * 1.6) out.add((ids[path[k - 1]], ids[path[start]]));
      }
      start = k;
    }
  }
  return out;
}

/// Vsechno, co je v hledacku videt pres obraz.
class CameraView {
  ui.Image? live;
  int liveTurn = 0; // telefon na sirku: snimek je spravne nahoru, do hledacku se otoci
  ui.Image? ghost;
  int ghostTurn = 0; // fotka na sirku se do hledacku na vysku otoci
  Offset ghostShift = Offset.zero; // posun rukou, podil hledacku
  double ghostScale = 1;
  double ghostAngle = 0; // doladeni otoceni v radianech
  double ghostOpacity = 0.5;
  double ghostContrast = 0; // -1 az 1
  double ghostLight = 0; // -1 az 1
  double ghostEdges = 0; // sila obrysu 0..1
  ui.Image? ghostLines; // obrysy fotky v prekryvu
  bool ghostDiff = false; // rozdil: presne sedici mista zcernaji
  int grid = 1;
  int gridTurn = 0;
  List<Dot> points = [];
  List<(int, int)> pointLinks = [];
  int selected = -1;
  List<Dot> dots = [];
  List<(int, int)> links = [];
  int dotSel = -1;
  Offset? focus; // kam se ostri
  Offset? expo; // odkud se meri jas
  bool afLock = false;
  bool aeLock = false;
  List<int>? histogram;
  bool level = false;
  double? roll; // naklon telefonu ve stupnich
  int turn = 0; // jak je telefon otoceny
  bool front = false;
  Pose? pose;
  bool tube = false; // trubicove vodovahy
  bool bubble = false; // kruhova vodovaha
  bool degrees = false; // naklon a sklon cislem
  TiltGuide? tilt; // hlidani uhlu
  double tiltStep = 0; // krok pri foceni dokola
  bool low = false; // dole pres celou sirku je posuvnik expozice
  Offset? loupe; // pri tahani bodu lupa v rohu
}

class CameraPainter extends CustomPainter {
  final CameraView v;
  final Color accent;
  CameraPainter(this.v, this.accent, {super.repaint});

  @override
  void paint(Canvas c, Size s) {
    final all = Offset.zero & s;
    c.save();
    c.clipRect(all);
    _live(c, s);
    _ghost(c, s);
    _grid(c, s);
    if (v.level) _level(c, s);
    if (v.tube) _tubes(c, s);
    if (v.bubble) _bubble(c, s);
    if (v.degrees) _numbers(c, s);
    _dots(c, s);
    _points(c, s);
    _tilt(c, s);
    _loupe(c, s);
    _meter(c, s);
    final h = v.histogram;
    if (h != null && h.isNotEmpty) {
      const w = 84.0, hh = 40.0;
      final box = Rect.fromLTWH(s.width - w - 10, 10, w, hh);
      c.drawRect(box, Paint()..color = Colors.black54);
      final top = h.reduce(max);
      final path = Path()..moveTo(box.left, box.bottom);
      for (var i = 0; i < h.length; i++) {
        path.lineTo(box.left + w * i / (h.length - 1), box.bottom - (top == 0 ? 0 : hh * h[i] / top));
      }
      path
        ..lineTo(box.right, box.bottom)
        ..close();
      c.drawPath(path, Paint()..color = Colors.white70);
    }
    c.restore();
  }

  void _live(Canvas c, Size s) {
    final live = v.live;
    if (live == null) {
      c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF101010));
      return;
    }
    c.save();
    c.translate(s.width / 2, s.height / 2);
    c.rotate(v.liveTurn * pi / 2);
    final box = v.liveTurn.isOdd ? Size(s.height, s.width) : s;
    c.drawImageRect(live, Rect.fromLTWH(0, 0, live.width.toDouble(), live.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: box.width, height: box.height), Paint()..filterQuality = FilterQuality.low);
    c.restore();
  }

  /// Vodovaha: cara je rovne s horizontem, v rovine zmeni barvu.
  void _level(Canvas c, Size s) {
    final r = v.roll;
    if (r == null) return;
    final near = (r / 90).round() * 90.0;
    final flat = (r - near).abs() < 0.8;
    final l = min(s.width, s.height);
    void line(double deg, double from, double to, Color color, double width) {
      c.save();
      c.translate(s.width / 2, s.height / 2);
      c.rotate(deg * pi / 180);
      for (final k in [-1.0, 1.0]) {
        c.drawLine(Offset(k * from * l, 0), Offset(k * to * l, 0), Paint()..strokeWidth = width + 1.6..color = Colors.black45);
        c.drawLine(Offset(k * from * l, 0), Offset(k * to * l, 0), Paint()..strokeWidth = width..color = color);
      }
      c.restore();
    }

    line(near, 0.24, 0.3, flat ? accent : Colors.white70, 2);
    line(r, 0.06, 0.22, flat ? accent : Colors.white, 2);
  }

  static const _fluid = Color(0xFFB9E334); // zeleny lih ve vodovaze
  static String _deg(double d) {
    final t = d.abs() < 0.05 ? '0.0' : d.toStringAsFixed(d.abs() < 99.95 ? 1 : 0);
    return '${decimals(d > 0.05 ? '+$t' : t.replaceFirst('-', '\u2212'))}°';
  }

  void _text(Canvas c, String t, Offset at, {Color color = Colors.white, double size = 12, double align = 0}) {
    final p = TextPainter(
        text: TextSpan(
            text: t,
            style: TextStyle(
                color: color,
                fontSize: size,
                height: 1.15,
                fontFamily: platformFont('Helvetica Neue'),
                fontWeight: FontWeight.w800,
                fontFeatures: const [ui.FontFeature.tabularFigures()],
                shadows: const [Shadow(blurRadius: 4), Shadow(blurRadius: 2)])),
        textDirection: TextDirection.ltr)
      ..layout();
    p.paint(c, at - Offset(p.width * align, 0));
  }

  /// Sklenena trubice s bublinou. [dev] je odchylka ve stupnich, bublina jde na vyssi stranu.
  void _vial(Canvas c, Offset at, double dev, double scale, {bool up = false}) {
    const w = 116.0, h = 20.0, b = 27.0, full = 8.0;
    final ok = dev.abs() < 0.5;
    c.save();
    c.translate(at.dx, at.dy);
    c.scale(scale);
    if (up) c.rotate(-pi / 2);
    final glass = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: h), const Radius.circular(h / 2));
    c.drawRRect(glass.inflate(2.5), Paint()..color = Colors.black54);
    c.drawRRect(
        glass,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, -h / 2), const Offset(0, h / 2),
              [const Color(0xF2E4FF7A), _fluid.withOpacity(0.92), const Color(0xF2648A12)], const [0, 0.45, 1]));
    final x = (dev / full).clamp(-1.0, 1.0).toDouble() * (w - b - 6) / 2;
    final air = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, -1), width: b, height: h - 6), const Radius.circular(9));
    c.drawRRect(air, Paint()..color = const Color(0xCCF8FFE0));
    c.drawRRect(
        air,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0x99506A10));
    c.drawLine(Offset(x - 7, -4.5), Offset(x + 5, -4.5), Paint()..strokeWidth = 1.8..strokeCap = StrokeCap.round..color = Colors.white);
    for (final k in const [-1.0, 1.0]) {
      c.drawLine(Offset(k * 16, -h / 2), Offset(k * 16, h / 2), Paint()..strokeWidth = 1.6..color = Colors.black87);
    }
    c.drawRRect(
        glass.inflate(1.2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ok ? Colors.white : Colors.black54);
    c.restore();
  }

  /// Maly hledacek na malem telefonu: vodovahy se zmensi, aby se nepotkaly s nahledem overlay.
  static bool _tight(Size s) => s.width < 300;
  static double _fit(Size s) => _tight(s) ? 0.68 : 1;

  /// Dve trubice jako na skutecne vodovaze: dole naklon do strany, vlevo sklon objektivu.
  void _tubes(Canvas c, Size s) {
    final p = v.pose;
    if (p == null) return;
    final (side, tip) = levelOf(p, v.turn, v.front);
    c.save();
    c.translate(s.width / 2, s.height / 2);
    c.rotate(v.turn * pi / 2);
    final b = v.turn.isOdd ? Size(s.height, s.width) : s;
    _vial(c, Offset(0, b.height / 2 - (v.turn == 0 ? 62 : 24)), side, _fit(s));
    _vial(c, Offset(-b.width / 2 + (v.turn.isEven ? 24 : 62), 0), tip, _fit(s), up: true);
    c.restore();
  }

  /// Kruhova vodovaha: funguje i pri foceni kolmo dolu na stul.
  void _bubble(Canvas c, Size s) {
    final p = v.pose;
    if (p == null) return;
    const r = 31.0, full = 8.0;
    final (side, tip) = levelOf(p, v.turn, v.front);
    final k = _fit(s);
    c.save();
    c.translate(10, 52);
    c.scale(k);
    const o = Offset(r + 2, r + 2);
    var d = Offset(side, -tip) / full;
    if (d.distance > 1) d = d / d.distance;
    final a = v.turn * pi / 2;
    d = Offset(d.dx * cos(a) - d.dy * sin(a), d.dx * sin(a) + d.dy * cos(a));
    final ok = side.abs() < 0.5 && tip.abs() < 0.5;
    c.drawCircle(o, r + 2.5, Paint()..color = Colors.black54);
    c.drawCircle(
        o,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
              o - const Offset(8, 10), r * 1.5, [const Color(0xF2E4FF7A), _fluid.withOpacity(0.92), const Color(0xF2648A12)], const [0, 0.5, 1]));
    final at = o + d * (r - 11);
    c.drawCircle(at, 9, Paint()..color = const Color(0xCCF8FFE0));
    c.drawCircle(at - const Offset(3, 3), 2, Paint()..color = Colors.white);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.black87;
    c.drawCircle(o, 11, ink);
    c.drawCircle(at, 9, ink..strokeWidth = 0.8);
    c.drawCircle(
        o,
        r + 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = ok ? Colors.white : Colors.black54);
    c.restore();
  }

  void _numbers(Canvas c, Size s) {
    final p = v.pose;
    if (p == null) return;
    final (side, _) = levelOf(p, v.turn, v.front);
    final tight = _tight(s);
    final y = tight ? (v.histogram == null ? 8.0 : 54.0) : s.height - (s.width >= 340 && !v.low ? 38 : 84);
    final x = tight ? s.width - 8 : 9.0, align = tight ? 1.0 : 0.0;
    _text(c, '${tr('Náklon')} ${_deg(side)}', Offset(x, y), size: 11.5, align: align);
    _text(c, '${tr('Sklon')} ${_deg(p.pitch(v.front))}', Offset(x, y + 15), size: 11.5, align: align);
  }

  /// Hlidani uhlu: telefon natocit tak, aby terc sedl do krouzku uprostred.
  void _tilt(Canvas c, Size s) {
    final t = v.tilt;
    if (t == null) return;
    final o = s.center(Offset.zero);
    const r = 24.0;
    final main = t.level ? accent : Colors.white;
    final k = max(7.0, s.height * 0.017);
    var d = Offset(t.markX, t.markY) * k;
    final far = min(s.width, s.height) * 0.38;
    if (d.distance > far) d = d * (far / d.distance);

    Path wings(double from, double to) => Path()
      ..moveTo(-to, 0)
      ..lineTo(-from, 0)
      ..moveTo(from, 0)
      ..lineTo(to, 0)
      ..moveTo(0, -from)
      ..lineTo(0, -from - 7);
    // pevny krouzek uprostred, v ose sveta
    final a = v.turn * pi / 2;
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(a);
    _pen(c, Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)), main, 2);
    _pen(c, wings(r + 5, r + 26), main, 2);
    c.restore();
    // terc: kam ma objektiv mirit a jak ma byt telefon natoceny
    c.save();
    c.translate(o.dx + d.dx, o.dy + d.dy);
    c.rotate(a + (t.roll ?? 0) * pi / 180);
    if (!t.level) _pen(c, wings(r + 5, r + 26), accent, 2.4);
    c.drawCircle(Offset.zero, t.level ? 8 : 10, Paint()..color = Colors.black45);
    c.drawCircle(Offset.zero, t.level ? 6.5 : 8.5, Paint()..color = accent);
    c.restore();

    final roll = t.roll;
    final low = _tight(s) ? o.dy - r - 78 : o.dy + r + 34; // v malem hledacku je dole nahled overlay
    _text(
        c,
        t.level
            ? tr('ÚHEL SEDÍ')
            : roll == null
                ? '${tr('Mimo o')} ${_deg(t.aim).replaceFirst('+', '')}'
                : '${tr('Sklon')} ${_deg(t.pitch)}   ${tr('Náklon')} ${_deg(roll)}',
        Offset(o.dx, low),
        color: main,
        align: 0.5);
    // krok pri foceni dokola
    final go = t.toGo, turned = t.turned;
    if (go == null || turned == null) return;
    const w = 168.0;
    final y = low + 22, x = o.dx - w / 2, goal = w * 0.8;
    final hit = t.stepOk;
    final fill = (goal * turned.abs() / v.tiltStep).clamp(0.0, w).toDouble();
    c.drawRect(Rect.fromLTWH(x - 1.5, y - 1.5, w + 3, 9), Paint()..color = Colors.black54);
    c.drawRect(Rect.fromLTWH(x, y, fill, 6), Paint()..color = hit ? accent : Colors.white);
    c.drawRect(Rect.fromLTWH(x + goal - 1, y - 5, 2, 16), Paint()..color = accent);
    _text(c, '${_deg(turned.abs()).replaceFirst('+', '')} / ${decimals(v.tiltStep.toStringAsFixed(0))}°', Offset(o.dx, y + 13),
        color: hit ? accent : Colors.white, align: 0.5);
  }

  /// Lupa: okoli tazeneho bodu zvetsene, prst ho jinak zakryva.
  void _loupe(Canvas c, Size s) {
    final p = v.loupe;
    if (p == null) return;
    const r = 58.0, zoom = 3.0;
    final o = Offset(p.dx * s.width, p.dy * s.height);
    final at = Offset(o.dx > s.width / 2 ? r + 12 : s.width - r - 12, r + 12);
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: at, radius: r)));
    c.drawColor(Colors.black, BlendMode.src);
    c.translate(at.dx - o.dx * zoom, at.dy - o.dy * zoom);
    c.scale(zoom);
    _live(c, s);
    _ghost(c, s);
    c.restore();
    c.drawPath(
        Path()
          ..addOval(Rect.fromCircle(center: at, radius: r))
          ..moveTo(at.dx - 14, at.dy)
          ..lineTo(at.dx + 14, at.dy)
          ..moveTo(at.dx, at.dy - 14)
          ..lineTo(at.dx, at.dy + 14),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = accent);
  }

  /// Prekryv: predchozi fotka pres zivy obraz. Cela, nic se neorezava, aby sedelo meritko.
  void _ghost(Canvas c, Size s) {
    final g = v.ghost;
    if (g == null || (v.ghostOpacity <= 0.01 && v.ghostEdges <= 0.01)) return;
    c.save();
    c.translate(s.width * (0.5 + v.ghostShift.dx), s.height * (0.5 + v.ghostShift.dy));
    c.rotate(v.ghostTurn * pi / 2 + v.ghostAngle);
    c.scale(v.ghostScale);
    final box = v.ghostTurn.isOdd ? Size(s.height, s.width) : s;
    final k = min(box.width / g.width, box.height / g.height);
    final p = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Colors.white.withOpacity(v.ghostOpacity);
    if (v.ghostDiff) p.blendMode = BlendMode.difference;
    if (v.ghostContrast != 0 || v.ghostLight != 0) {
      final q = v.ghostContrast < 0 ? 1 + v.ghostContrast * 0.9 : 1 + v.ghostContrast * 3;
      final add = 128 * (1 - q) + v.ghostLight * 128;
      p.colorFilter = ColorFilter.matrix([q, 0, 0, 0, add, 0, q, 0, 0, add, 0, 0, q, 0, add, 0, 0, 0, 1, 0]);
    }
    final to = Rect.fromCenter(center: Offset.zero, width: g.width * k, height: g.height * k);
    if (v.ghostOpacity > 0.01) c.drawImageRect(g, Rect.fromLTWH(0, 0, g.width.toDouble(), g.height.toDouble()), to, p);
    final l = v.ghostLines;
    if (l != null && v.ghostEdges > 0.01) {
      c.drawImageRect(
          l,
          Rect.fromLTWH(0, 0, l.width.toDouble(), l.height.toDouble()),
          to,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ColorFilter.mode(accent.withOpacity(v.ghostEdges), BlendMode.srcIn));
    }
    c.restore();
  }

  void _stroke(Canvas c, Path p, {double width = 1}) {
    // tmavy stin, aby byla cara videt i na bile
    c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width + 1.6
          ..color = Colors.black38);
    c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = Colors.white.withOpacity(0.85));
  }

  void _grid(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final p = Path();
    void ver(double x) => p
      ..moveTo(x * w, 0)
      ..lineTo(x * w, h);
    void hor(double y) => p
      ..moveTo(0, y * h)
      ..lineTo(w, y * h);
    void line(double x0, double y0, double x1, double y1) => p
      ..moveTo(x0 * w, y0 * h)
      ..lineTo(x1 * w, y1 * h);
    // vyrez, okolo ztmavit
    void frame(double fw, double fh) {
      final r = Rect.fromCenter(center: Offset(w / 2, h / 2), width: fw, height: fh);
      c.drawPath(
          Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & s), Path()..addRect(r)),
          Paint()..color = Colors.black.withOpacity(0.6));
      p.addRect(r);
    }

    const g = 0.381966;
    switch (v.grid) {
      case 1:
        ver(1 / 3);
        ver(2 / 3);
        hor(1 / 3);
        hor(2 / 3);
      case 2:
        for (var i = 1; i < 4; i++) {
          ver(i / 4);
          hor(i / 4);
        }
      case 3:
        for (var i = 1; i < 6; i++) {
          ver(i / 6);
        }
        for (var i = 1; i < 8; i++) {
          hor(i / 8);
        }
      case 4:
        ver(g);
        ver(1 - g);
        hor(g);
        hor(1 - g);
      case 5:
        _spiral(p, s);
      case 6:
        line(0, 0, 1, 1);
        line(1, 0, 0, 1);
      case 7:
        // uhlopricka a k ni kolme spojnice z druhych dvou rohu
        final d = w * w / (w * w + h * h);
        if (v.gridTurn.isEven) {
          line(0, 1, 1, 0);
          line(0, 0, d, 1 - d);
          line(1, 1, 1 - d, d);
        } else {
          line(0, 0, 1, 1);
          line(1, 0, 1 - d, 1 - d);
          line(0, 1, d, d);
        }
      case 8:
        ver(0.5);
        hor(0.5);
      case 9:
        ver(0.5);
        hor(0.5);
        for (final r in [0.1, 0.22, 0.36]) {
          p.addOval(Rect.fromCircle(center: Offset(w / 2, h / 2), radius: min(w, h) * r));
        }
      case 10:
        frame(min(w, h), min(w, h));
      case 11:
        w < h ? frame(min(w, h * 9 / 16), min(h, w * 16 / 9)) : frame(min(w, h * 16 / 9), min(h, w * 9 / 16));
      case 12:
        frame(w, w / 2.39);
      case 13:
        // rohy, stred a bezpecna zona jako v hledacku kamery
        const m = 0.06, q = 0.1;
        final qy = q * w / h, my = m * w / h;
        for (final (x, y, dx, dy) in [(m, my, 1, 1), (1 - m, my, -1, 1), (m, 1 - my, 1, -1), (1 - m, 1 - my, -1, -1)]) {
          p
            ..moveTo((x + dx * q) * w, y * h)
            ..lineTo(x * w, y * h)
            ..lineTo(x * w, (y + dy * qy) * h);
        }
        line(0.46, 0.5, 0.54, 0.5);
        final ty = 0.04 * w / h;
        line(0.5, 0.5 - ty, 0.5, 0.5 + ty);
      default:
        return;
    }
    _stroke(c, p);
  }

  /// Zlata spirala: ctvrtkruhy v postupne delenem zlatem obdelniku, roztazena na cely obraz.
  void _spiral(Path p, Size s) {
    const phi = 1.6180339887;
    // obdelnik phi x 1 na sirku, ctverce se odebiraji zleva, shora, zprava, zdola
    var x = 0.0, y = 0.0, w = phi, h = 1.0;
    Offset map(double a, double b) {
      var u = a / phi, t = b;
      if (v.gridTurn & 1 == 1) u = 1 - u;
      if (v.gridTurn & 2 == 2) t = 1 - t;
      // na vysku: osy se prohodi
      return s.width < s.height ? Offset(t * s.width, u * s.height) : Offset(u * s.width, t * s.height);
    }

    for (var i = 0; i < 9; i++) {
      final q = min(w, h);
      double cx, cy, a0;
      switch (i % 4) {
        case 0:
          cx = x + q;
          cy = y + q;
          a0 = pi;
          p
            ..moveTo(map(x + q, y).dx, map(x + q, y).dy)
            ..lineTo(map(x + q, y + h).dx, map(x + q, y + h).dy);
          x += q;
          w -= q;
        case 1:
          cx = x;
          cy = y + q;
          a0 = -pi / 2;
          p
            ..moveTo(map(x, y + q).dx, map(x, y + q).dy)
            ..lineTo(map(x + w, y + q).dx, map(x + w, y + q).dy);
          y += q;
          h -= q;
        case 2:
          cx = x + w - q;
          cy = y;
          a0 = 0;
          p
            ..moveTo(map(x + w - q, y).dx, map(x + w - q, y).dy)
            ..lineTo(map(x + w - q, y + h).dx, map(x + w - q, y + h).dy);
          w -= q;
        default:
          cx = x + q;
          cy = y + h - q;
          a0 = pi / 2;
          p
            ..moveTo(map(x, y + h - q).dx, map(x, y + h - q).dy)
            ..lineTo(map(x + w, y + h - q).dx, map(x + w, y + h - q).dy);
          h -= q;
      }
      for (var k = 0; k <= 16; k++) {
        final a = a0 + pi / 2 * k / 16;
        final o = map(cx + cos(a) * q, cy + sin(a) * q);
        k == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
    }
  }

  void _dots(Canvas c, Size s) {
    Offset at(int i) => Offset(v.dots[i].at.dx * s.width, v.dots[i].at.dy * s.height);
    for (final (a, b) in v.links) {
      if (a >= v.dots.length || b >= v.dots.length) continue;
      c.drawLine(at(a), at(b), Paint()..strokeWidth = 3.4..strokeCap = StrokeCap.round..color = Colors.black38);
      c.drawLine(at(a), at(b), Paint()..strokeWidth = 1.7..strokeCap = StrokeCap.round..color = kDotColors[v.dots[a].color]);
    }
    for (var i = 0; i < v.dots.length; i++) {
      final r = v.dots[i].size * (i == v.dotSel ? 5.4 : 3.6);
      c.drawCircle(at(i), r + 1.2, Paint()..color = i == v.dotSel ? Colors.white : Colors.black54);
      c.drawCircle(at(i), r, Paint()..color = kDotColors[v.dots[i].color]);
    }
  }

  void _pen(Canvas c, Path p, Color color, double width) {
    c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width + 1.8
          ..color = Colors.black45);
    c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color);
  }

  /// Ctverec = ostrost, slunicko = jas. Zamcene maji barvu aplikace.
  void _meter(Canvas c, Size s) {
    final f = v.focus, e = v.expo;
    if (f != null) {
      final o = Offset(f.dx * s.width, f.dy * s.height);
      const r = 33.0, k = 11.0;
      final p = Path();
      for (final (x, y) in const [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)]) {
        p
          ..moveTo(o.dx + x * r, o.dy + y * (r - k))
          ..lineTo(o.dx + x * r, o.dy + y * r)
          ..lineTo(o.dx + x * (r - k), o.dy + y * r);
      }
      _pen(c, p, v.afLock ? accent : Colors.white, v.afLock ? 2.4 : 1.6);
    }
    if (e != null) {
      final o = Offset(e.dx * s.width, e.dy * s.height);
      final p = Path()..addOval(Rect.fromCircle(center: o, radius: 6.5));
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4;
        p
          ..moveTo(o.dx + cos(a) * 10, o.dy + sin(a) * 10)
          ..lineTo(o.dx + cos(a) * 14.5, o.dy + sin(a) * 14.5);
      }
      _pen(c, p, v.aeLock ? accent : Colors.white, v.aeLock ? 2.4 : 1.6);
    }
  }

  void _points(Canvas c, Size s) {
    Offset at(int i) => Offset(v.points[i].at.dx * s.width, v.points[i].at.dy * s.height);
    for (final (a, b) in v.pointLinks) {
      if (a >= v.points.length || b >= v.points.length) continue;
      c.drawLine(at(a), at(b), Paint()..strokeWidth = 3.4..strokeCap = StrokeCap.round..color = Colors.black38);
      c.drawLine(at(a), at(b), Paint()..strokeWidth = 1.7..strokeCap = StrokeCap.round..color = kDotColors[v.points[a].color]);
    }
    for (var i = 0; i < v.points.length; i++) {
      final o = at(i), d = v.points[i];
      final on = i == v.selected;
      final r = 11.0 * d.size * (on ? 1.2 : 1);
      final ink = on ? accent : kDotColors[d.color];
      _pen(c, pointShape(d.shape, o, r), ink, on ? 2 : 1.6);
      final t = TextPainter(
          text: TextSpan(
              text: '${i + 1}',
              style: TextStyle(
                  color: ink,
                  fontSize: 11,
                  fontFamily: platformFont('Helvetica Neue'),
                  fontWeight: FontWeight.w800,
                  shadows: const [Shadow(blurRadius: 3)])),
          textDirection: TextDirection.ltr)
        ..layout();
      final left = o.dx + r + 24 > s.width;
      t.paint(c, Offset(left ? o.dx - r - 6 - t.width : o.dx + r + 4, o.dy - min(r, 20) - 6));
    }
  }

  @override
  bool shouldRepaint(CameraPainter old) => true;
}

/// Jen mrizka, treba pres obrazek pri orezu.
class GridPainter extends CustomPainter {
  final int grid;
  final int turn;
  final Color accent;
  GridPainter(this.grid, this.turn, this.accent);

  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.clipRect(Offset.zero & s);
    CameraPainter(
            CameraView()
              ..grid = grid
              ..gridTurn = turn,
            accent)
        ._grid(c, s);
    c.restore();
  }

  @override
  bool shouldRepaint(GridPainter old) => old.grid != grid || old.turn != turn || old.accent != accent;
}
