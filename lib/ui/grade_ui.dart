import 'package:flutter/material.dart' hide Text;

import 'lang.dart';
import '../engine/grade.dart';
import 'about.dart';
import 'model.dart';
import 'style.dart';
import 'widgets.dart';

/// Krivky, HSL a urovne pohromade, pro zalozku Upravy.
class GradeSection extends StatelessWidget {
  final EditorModel m;
  const GradeSection(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Head('Úrovně', onReset: levelsActive(p.lvBlack, p.lvWhite, p.lvMid)
          ? () => m.change((x) {
                x.lvBlack = 0;
                x.lvWhite = 1;
                x.lvMid = 1;
              }, instant: true)
          : null),
      LSlider('Černý bod', p.lvBlack, 0, 0.5, (v) => m.change((x) => x.lvBlack = v)),
      LSlider('Bílý bod', p.lvWhite, 0.5, 1, (v) => m.change((x) => x.lvWhite = v)),
      LSlider('Střední tóny', p.lvMid, 0.3, 3, (v) => m.change((x) => x.lvMid = v)),
      _Head('Křivky',
          onReset: curvesActive(p.curves) ? () => m.change((x) => x.curves = identityCurves(), instant: true) : null),
      CurveEditor(m),
      _Head('HSL', onReset: hslActive(p.hsl) ? () => m.change((x) => x.hsl = identityHsl(), instant: true) : null),
      HslEditor(m),
    ]);
  }
}

class _Head extends StatelessWidget {
  final String title;
  final VoidCallback? onReset;
  const _Head(this.title, {this.onReset});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: SectionLabel(title)),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: tr('Co to dělá'),
        icon: Icon(Icons.info_outline, size: 18, color: St.t38),
        onPressed: () => showAbout(context, title, kAdjustAbout[title] ?? ''),
      ),
      if (onReset != null)
        TextButton(onPressed: onReset, child: const Text('Obnovit')),
    ]);
  }
}

/// Tonova krivka s peti body. Body se tahaji nahoru a dolu, kanaly RGB, R, G, B.
class CurveEditor extends StatefulWidget {
  final EditorModel m;
  const CurveEditor(this.m, {super.key});

  @override
  State<CurveEditor> createState() => _CurveEditorState();
}

class _CurveEditorState extends State<CurveEditor> {
  int ch = 0; // 0 RGB, 1 R, 2 G, 3 B
  int? drag;
  static const _names = ['RGB', 'R', 'G', 'B'];
  static const _colors = [Color(0xFFBDBDBD), Color(0xFFE53935), Color(0xFF43A047), Color(0xFF1E88E5)];

  void _set(int i, double y) {
    final v = y < 0 ? 0.0 : (y > 1 ? 1.0 : y);
    widget.m.change((x) {
      final c = List<double>.of(x.curves);
      c[ch * 5 + i] = v;
      x.curves = c;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.m.p.curves;
    final ys = c.sublist(ch * 5, ch * 5 + 5);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(_names[i]),
              selected: ch == i,
              visualDensity: VisualDensity.compact,
              avatar: CircleAvatar(backgroundColor: _colors[i], radius: 5),
              onSelected: (_) => setState(() => ch = i),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      LayoutBuilder(builder: (context, cons) {
        final w = cons.maxWidth;
        const h = 190.0;
        Offset pt(int i) => Offset(i / 4 * w, (1 - ys[i]) * h);
        return GestureDetector(
          onPanStart: (d) {
            var best = 0;
            var bd = double.infinity;
            for (var i = 0; i < 5; i++) {
              final dd = (pt(i) - d.localPosition).distance;
              if (dd < bd) {
                bd = dd;
                best = i;
              }
            }
            drag = best;
            _set(best, 1 - d.localPosition.dy / h);
          },
          onPanUpdate: (d) {
            final i = drag;
            if (i != null) _set(i, 1 - d.localPosition.dy / h);
          },
          onPanEnd: (_) => drag = null,
          child: SizedBox(
            width: w,
            height: h,
            child: CustomPaint(painter: _CurvePainter(c, ch, _colors[ch])),
          ),
        );
      }),
    ]);
  }
}

class _CurvePainter extends CustomPainter {
  final List<double> curves;
  final int ch;
  final Color color;
  _CurvePainter(this.curves, this.ch, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final grid = Paint()
      ..color = St.t12
      ..strokeWidth = 1;
    canvas.drawRect(Offset.zero & size, Paint()..color = St.card);
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(Offset(w * i / 4, 0), Offset(w * i / 4, h), grid);
      canvas.drawLine(Offset(0, h * i / 4), Offset(w, h * i / 4), grid);
    }
    canvas.drawLine(Offset(0, h), Offset(w, 0), grid);
    // ostatni kanaly slabe v pozadi
    for (var k = 0; k < 4; k++) {
      if (k == ch) continue;
      final ys = curves.sublist(k * 5, k * 5 + 5);
      if (!_moved(ys)) continue;
      _drawCurve(canvas, size, ys, St.t24, 1.2);
    }
    final ys = curves.sublist(ch * 5, ch * 5 + 5);
    _drawCurve(canvas, size, ys, color, 2.2);
    final dot = Paint()..color = color;
    final ring = Paint()
      ..color = St.panel
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i < 5; i++) {
      final o = Offset(i / 4 * w, (1 - ys[i]) * h);
      canvas.drawCircle(o, 7, dot);
      canvas.drawCircle(o, 7, ring);
    }
  }

  bool _moved(List<double> ys) {
    for (var i = 0; i < 5; i++) {
      if ((ys[i] - i * 0.25).abs() > 0.004) return true;
    }
    return false;
  }

  void _drawCurve(Canvas canvas, Size size, List<double> ys, Color col, double width) {
    final lut = curveLut(ys);
    final path = Path();
    for (var k = 0; k < 256; k += 3) {
      final x = k / 255 * size.width, y = (1 - lut[k]) * size.height;
      if (k == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.lineTo(size.width, (1 - lut[255]) * size.height);
    canvas.drawPath(
        path,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = width);
  }

  @override
  bool shouldRepaint(_CurvePainter old) => true;
}

/// HSL po barvach: vyber barvu a pak jeji odstin, sytost a jas.
class HslEditor extends StatefulWidget {
  final EditorModel m;
  const HslEditor(this.m, {super.key});

  @override
  State<HslEditor> createState() => _HslEditorState();
}

class _HslEditorState extends State<HslEditor> {
  int sel = 3; // zelena

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final h = m.p.hsl;
    void setV(int k, double v) => m.change((x) {
          final n = List<double>.of(x.hsl);
          n[sel * 3 + k] = v;
          x.hsl = n;
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i < 8; i++)
          GestureDetector(
            onTap: () => setState(() => sel = i),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Color(0xFF000000 | kHslColors[i]),
                shape: BoxShape.circle,
                border: Border.all(color: sel == i ? St.text : Colors.transparent, width: 2.5),
              ),
              child: (h[i * 3].abs() + h[i * 3 + 1].abs() + h[i * 3 + 2].abs()) > 0.004
                  ? const Icon(Icons.circle, size: 7, color: Colors.white)
                  : null,
            ),
          ),
      ]),
      const SizedBox(height: 4),
      Text(kHslNames[sel], style: TextStyle(fontSize: 12, color: St.t54)),
      LSlider('Odstín', h[sel * 3], -1, 1, (v) => setV(0, v)),
      LSlider('Sytost', h[sel * 3 + 1], -1, 1, (v) => setV(1, v)),
      LSlider('Jas', h[sel * 3 + 2], -1, 1, (v) => setV(2, v)),
    ]);
  }
}
