import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;

import 'lang.dart';
import '../engine/frame.dart';
import '../engine/mask.dart';
import '../media/media.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'widgets.dart';
import 'style.dart';

enum _Tool { brush, eraser, picker }

/// Editor masky jako ve Photoshopu: malovani oblasti, guma, kapatko na barvu.
class MaskEditorPage extends StatefulWidget {
  final String title;
  final Uint8List image; // PNG ve vyrezu vystupu
  final Mask initial;
  const MaskEditorPage({super.key, required this.title, required this.image, required this.initial});

  @override
  State<MaskEditorPage> createState() => _MaskEditorPageState();
}

class _MaskEditorPageState extends State<MaskEditorPage> {
  late Mask mask = widget.initial.copy();
  final tick = ValueNotifier<int>(0);
  _Tool tool = _Tool.brush;
  double brush = 10;
  Frame? pixels;

  @override
  void initState() {
    super.initState();
    compute(decodeToFrame, DecodeJob(widget.image, 0)).then((f) {
      if (mounted) setState(() => pixels = f);
    });
  }

  @override
  void dispose() {
    tick.dispose();
    super.dispose();
  }

  void _paintAt(Offset pos, Size size) {
    final nx = (pos.dx / size.width).clamp(0.0, 1.0).toDouble();
    final ny = (pos.dy / size.height).clamp(0.0, 1.0).toDouble();
    if (tool == _Tool.picker) {
      final f = pixels;
      if (f == null) return;
      final x = clampInt((nx * f.w).floor(), 0, f.w - 1);
      final y = clampInt((ny * f.h).floor(), 0, f.h - 1);
      final i = (y * f.w + x) * 4;
      setState(() {
        mask.color = (f.rgba[i] << 16) | (f.rgba[i + 1] << 8) | f.rgba[i + 2];
        mask.useColor = true;
      });
      return;
    }
    // prvni tah zacne s prazdnou oblasti, guma na prazdne masce zacne z plne
    if (mask.paint == null) {
      mask.paint = Uint8List(kMaskRes * kMaskRes);
      if (tool == _Tool.eraser) mask.paint!.fillRange(0, mask.paint!.length, 255);
    }
    paintMask(mask.paint!, nx, ny, brush, erase: tool == _Tool.eraser);
    tick.value++;
  }

  @override
  Widget build(BuildContext context) {
    final f = pixels;
    final aspect = f == null ? 1.0 : f.w / f.h;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, mask),
            child: const Text('Hotovo'),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          // na sirku (pocitac, telefon na lezato) je ovladani vedle obrazku
          final wide = c.maxWidth > c.maxHeight && c.maxWidth >= 640;
          return Flex(direction: wide ? Axis.horizontal : Axis.vertical, children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: aspect,
                child: LayoutBuilder(builder: (context, box) {
                  final size = Size(box.maxWidth, box.maxHeight);
                  return MouseRegion(
                    cursor: SystemMouseCursors.precise,
                    child: GestureDetector(
                    onPanStart: (d) => _paintAt(d.localPosition, size),
                    onPanUpdate: (d) => _paintAt(d.localPosition, size),
                    onTapUp: (d) => _paintAt(d.localPosition, size),
                    child: Stack(fit: StackFit.expand, children: [
                      Image.memory(widget.image, fit: BoxFit.fill, filterQuality: FilterQuality.none),
                      CustomPaint(painter: _MaskPainter(mask, tick)),
                    ]),
                    ),
                  );
                }),
              ),
            ),
          ),
          if (wide)
            Container(
              width: min(380.0, c.maxWidth * 0.45),
              height: double.infinity,
              color: St.panel,
              child: SingleChildScrollView(child: _controls()),
            )
          else
            _controls(),
          ]);
        }),
      ),
    );
  }

  Widget _controls() {
    return Container(
      color: St.panel,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        SegmentedButton<_Tool>(
          segments: const [
            ButtonSegment(value: _Tool.brush, icon: Icon(Icons.brush), label: Text('Štětec')),
            ButtonSegment(value: _Tool.eraser, icon: Icon(Icons.auto_fix_normal), label: Text('Guma')),
            ButtonSegment(value: _Tool.picker, icon: Icon(Icons.colorize), label: Text('Kapátko')),
          ],
          selected: {tool},
          onSelectionChanged: (s) => setState(() => tool = s.first),
        ),
        LSlider('Velikost štětce', brush, 2, 40, (v) => setState(() => brush = v), decimals: 0),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton(
            onPressed: () {
              mask.paint = Uint8List(kMaskRes * kMaskRes)..fillRange(0, kMaskRes * kMaskRes, 255);
              tick.value++;
              setState(() {});
            },
            child: const Text('Vyplnit'),
          ),
          OutlinedButton(
            onPressed: () {
              mask.paint = null;
              tick.value++;
              setState(() {});
            },
            child: const Text('Smazat oblast'),
          ),
          FilterChip(
            label: const Text('Obrátit masku'),
            selected: mask.invert,
            onSelected: (v) => setState(() => mask.invert = v),
          ),
        ]),
        const SectionLabel('Objekt a pozadí'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in const [[0, 'Všude'], [1, 'Jen objekt'], [2, 'Jen pozadí']])
            PixelToggle(
              label: e[1] as String,
              selected: mask.subject == e[0],
              onTap: () => setState(() => mask.subject = e[0] as int),
            ),
        ]),
        Text('Potřebuje vybraný objekt (záložka Vrstvy, Najít AI nebo Ručně).',
            style: TextStyle(fontSize: 11, color: St.t38)),
        const SectionLabel('Jen vybraná barva'),
        Row(children: [
          Switch(value: mask.useColor, onChanged: (v) => setState(() => mask.useColor = v)),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () async {
              final c = await showColorDialog(context, mask.color);
              if (c != null && c >= 0) {
                setState(() {
                  mask.color = c;
                  mask.useColor = true;
                });
              }
            },
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Color(0xFF000000 | mask.color),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: St.t24),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Barvu vyber kapátkem přímo v obrázku',
                style: TextStyle(fontSize: 12, color: St.t54)),
          ),
        ]),
        if (mask.useColor) ...[
          LSlider('Tolerance', mask.tolerance, 0, 1, (v) => setState(() => mask.tolerance = v)),
          LSlider('Měkkost', mask.softness, 0, 1, (v) => setState(() => mask.softness = v)),
        ],
        Text(tr('Maska: {0}', [mask.summary]), style: TextStyle(fontSize: 12, color: St.t54)),
      ]),
    );
  }
}

class _MaskPainter extends CustomPainter {
  final Mask mask;
  _MaskPainter(this.mask, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final m = mask.paint;
    if (m == null) return;
    final cw = size.width / kMaskRes, ch = size.height / kMaskRes;
    final paint = Paint();
    // ztmavit to, co maska nezasahuje, aby byla vybrana oblast videt
    for (var y = 0; y < kMaskRes; y++) {
      for (var x = 0; x < kMaskRes; x++) {
        final v = m[y * kMaskRes + x];
        final shade = mask.invert ? v : 255 - v;
        if (shade < 8) continue;
        paint.color = Color.fromARGB((shade * 0.55).round(), 0, 0, 0);
        canvas.drawRect(Rect.fromLTWH(x * cw, y * ch, cw + 0.5, ch + 0.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_MaskPainter old) => true;
}

/// Otevre editor masky pro dither (fxIndex null) nebo pro efekt na danem indexu.
Future<void> editMask(BuildContext context, EditorModel m, {int? fxIndex, int? layerIndex}) async {
  final img = fxIndex == null ? await m.sourceViewPng() : await m.previewPng();
  if (img == null || !context.mounted) return;
  final initial = layerIndex != null
      ? m.p.layers[layerIndex].mask
      : (fxIndex == null ? m.p.ditherMask : m.p.fx[fxIndex].mask);
  final res = await Navigator.of(context, rootNavigator: true).push<Mask>(
    MaterialPageRoute(
      builder: (_) => MaskEditorPage(
        title: layerIndex != null
            ? tr('Kde použít: {0}', [m.p.layers[layerIndex].name])
            : (fxIndex == null ? 'Maska ditheru' : 'Maska efektu'),
        image: img,
        initial: initial,
      ),
    ),
  );
  if (res == null) return;
  m.change((x) {
    if (layerIndex != null) {
      if (layerIndex < x.layers.length) x.layers[layerIndex].mask = res;
    } else if (fxIndex == null) {
      x.ditherMask = res;
    } else if (fxIndex < x.fx.length) {
      x.fx[fxIndex].mask = res;
    }
  }, instant: true);
}
