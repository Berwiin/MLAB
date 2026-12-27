import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;

import '../engine/fx.dart';
import '../engine/mask.dart';
import 'desk.dart';
import 'fx_icons.dart';
import 'lang.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'style.dart';
import 'tabs_fx.dart';

/// Barvy masek, kazda vrstva ve slozce ma svoji.
const List<Color> kMaskColors = [
  Color(0xFFFF3B30),
  Color(0xFF30C8FF),
  Color(0xFFFFD60A),
  Color(0xFF34D43A),
  Color(0xFFFF4FD8),
  Color(0xFFFF9500),
];

Color maskColor(int i) => kMaskColors[i % kMaskColors.length];

/// Pouzite efekty. Stejne efekty jsou ve slozce, prepnout jdou slova a ikony.
class AppliedFx extends StatefulWidget {
  final EditorModel m;
  const AppliedFx(this.m, {super.key});

  @override
  State<AppliedFx> createState() => _AppliedFxState();
}

class _AppliedFxState extends State<AppliedFx> {
  EditorModel get m => widget.m;
  String? _folder; // otevrena slozka
  bool _big = false;
  List<MaskRef>? _hint;

  @override
  void dispose() {
    final h = _hint;
    if (h != null) WidgetsBinding.instance.addPostFrameCallback((_) => m.clearMaskHint(h));
    super.dispose();
  }

  void _open(String? id, List<int> items) {
    setState(() => _folder = id);
    if (_hint != null) m.clearMaskHint(_hint!);
    _hint = null;
    if (id != null) {
      _hint = m.showMaskHint([for (final i in items) if (m.p.fx[i].mask.active) ('fx', i)]);
    }
  }

  void _remove(List<int> items) {
    Inspector.close();
    if (_hint != null) m.clearMaskHint(_hint!);
    m.change((x) {
      for (final i in items.reversed) {
        x.fx.removeAt(i);
      }
    }, instant: true);
  }

  @override
  Widget build(BuildContext context) {
    final fx = m.p.fx;
    final groups = <String, List<int>>{};
    for (var i = 0; i < fx.length; i++) {
      groups.putIfAbsent(fx[i].id, () => []).add(i);
    }
    final folder = (groups[_folder]?.length ?? 0) > 1 ? _folder : null;
    // pevna vyska, takze seznam pod tim neposkoci; vic mista az po rozbaleni
    final tall = _big || folder != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
        child: Row(children: [
          Expanded(
            child: Text(tr('Použité efekty ({0})', [fx.length]),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: St.t70, fontWeight: FontWeight.w600)),
          ),
          IconButton(
            key: const ValueKey('fx_mode'),
            visualDensity: VisualDensity.compact,
            tooltip: tr(m.fxIcons ? 'Ukázat názvy' : 'Ukázat jen ikony'),
            icon: Icon(m.fxIcons ? Icons.notes : Icons.apps, size: 19, color: St.t70),
            onPressed: () => m.setFxIcons(!m.fxIcons),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: tr(tall ? 'Sbalit' : 'Rozbalit'),
            icon: Icon(tall ? Icons.unfold_less : Icons.unfold_more, size: 19, color: St.t70),
            onPressed: () {
              setState(() => _big = !tall);
              _open(null, const []);
            },
          ),
        ]),
      ),
      AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        height: tall ? (deskUi ? 260 : 190) : 82,
        child: fx.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                      byInput('Klepni na efekt níže. Plusko přidá další vrstvu.', 'Klikni na efekt níže. Plusko přidá další vrstvu.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: St.t54)),
                ),
              )
            : SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final g in groups.entries) _chip(g.key, g.value, folder == g.key),
                  ]),
                  if (folder != null) _content(folder, groups[folder]!),
                ]),
              ),
      ),
    ]);
  }

  Widget _chip(String id, List<int> items, bool open) {
    final fx = [for (final i in items) m.p.fx[i]];
    final on = fx.any((e) => e.on);
    final many = items.length > 1;
    final masked = fx.any((e) => e.mask.active);
    final ink = open ? St.onAccent : St.text;
    void toggle() => m.change((x) {
          for (final i in items) {
            x.fx[i].on = !on;
          }
        }, instant: true);
    final icon = Icon(fxIcon(id), size: m.fxIcons ? 22 : 17, color: ink.withOpacity(on ? 1 : 0.35));
    final count = Container(
      constraints: const BoxConstraints(minWidth: 16),
      height: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      color: open ? St.onAccent : St.accent,
      child: Text('${items.length}',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: open ? St.accent : St.onAccent, height: 1)),
    );
    final dot = Container(width: 8, height: 8, decoration: BoxDecoration(color: maskColor(items.first), shape: BoxShape.circle));
    return Tooltip(
      message: '${tr(fxById(id).name)}${many ? ' ×${items.length}' : ''}${masked ? tr(' (část)') : ''}',
      waitDuration: const Duration(milliseconds: 500),
      triggerMode: TooltipTriggerMode.manual,
      child: Material(
        color: open ? St.accent : St.card,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: open ? St.accent : St.t24), borderRadius: BorderRadius.circular(St.pixel ? 4 : St.chipRadius)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('fx_$id'),
          onTap: () => many ? _open(open ? null : id, items) : showFxSheet(context, m, items.first),
          onLongPress: deskUi ? null : toggle,
          onSecondaryTap: toggle,
          child: m.fxIcons
              ? SizedBox(
                  width: 38,
                  height: 36,
                  child: Stack(children: [
                    Center(child: icon),
                    if (many) Positioned(right: 0, bottom: 0, child: count),
                    if (masked) Positioned(left: 3, top: 3, child: dot),
                  ]),
                )
              : Container(
                  height: 34,
                  constraints: const BoxConstraints(maxWidth: 240),
                  padding: const EdgeInsets.only(left: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    icon,
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(fxById(id).name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: ink.withOpacity(on ? 1 : 0.45), fontWeight: FontWeight.w600)),
                    ),
                    if (masked) Padding(padding: const EdgeInsets.only(left: 6), child: dot),
                    if (many) Padding(padding: const EdgeInsets.only(left: 6), child: count),
                    InkWell(
                      onTap: () => _remove(items),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
                        child: Icon(Icons.close, size: 15, color: ink.withOpacity(0.7), semanticLabel: tr('Smazat')),
                      ),
                    ),
                  ]),
                ),
        ),
      ),
    );
  }

  /// Obsah slozky: kazda vrstva efektu zvlast a kde plati.
  Widget _content(String id, List<int> items) => Container(
        margin: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(color: St.card, border: Border.all(color: St.t24)),
        child: Column(children: [
          for (var k = 0; k < items.length; k++) _layer(id, items[k], k),
        ]),
      );

  Widget _layer(String id, int i, int k) {
    final it = m.p.fx[i];
    final color = maskColor(i);
    return InkWell(
      onTap: () => showFxSheet(context, m, i),
      child: SizedBox(
        height: 42,
        child: Row(children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: tr(it.on ? 'Vypnout' : 'Zapnout'),
            icon: Icon(it.on ? Icons.visibility : Icons.visibility_off, size: 17, color: it.on ? St.text : St.t38),
            onPressed: () => m.change((x) => x.fx[i].on = !x.fx[i].on, instant: true),
          ),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${tr(fxById(id).name)} ${k + 1}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: it.on ? St.text : St.t38)),
              Text(it.mask.summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: it.mask.active ? color : St.t54, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (it.mask.active)
            Container(
              width: 44,
              height: 30,
              decoration: BoxDecoration(border: Border.all(color: color, width: 1.5)),
              child: CustomPaint(painter: _MaskThumb(it.mask, color)),
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: tr('Smazat'),
            icon: Icon(Icons.close, size: 16, color: St.t54),
            onPressed: () => _remove([i]),
          ),
        ]),
      ),
    );
  }
}

/// Maly obrys malovane masky.
class _MaskThumb extends CustomPainter {
  final Mask mask;
  final Color color;
  _MaskThumb(this.mask, this.color);

  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = Colors.black);
    final p = mask.paint;
    final q = Paint()..color = color;
    if (p == null) {
      // vyber podle barvy nebo objektu nema vlastni kresbu
      if (mask.useColor) q.color = Color(0xFF000000 | mask.color);
      c.drawCircle(s.center(Offset.zero), s.height * 0.3, q);
      return;
    }
    const n = 22;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final v = p[(y * kMaskRes ~/ n) * kMaskRes + x * kMaskRes ~/ n] > 127;
        if (v != mask.invert) c.drawRect(Rect.fromLTWH(x * s.width / n, y * s.height / n, s.width / n + 0.4, s.height / n + 0.4), q);
      }
    }
  }

  @override
  bool shouldRepaint(_MaskThumb old) => true;
}

/// Bezici carky kolem masek prave upravovanych efektu, jako vyber ve Photoshopu.
class MaskAnts extends StatefulWidget {
  final EditorModel m;
  final double zoom;
  const MaskAnts(this.m, this.zoom, {super.key});

  @override
  State<MaskAnts> createState() => _MaskAntsState();
}

class _MaskAntsState extends State<MaskAnts> {
  final _phase = ValueNotifier<int>(0);
  Timer? _t;
  final _paths = <MaskRef, (String, List<Float32List>)>{};

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 80), (_) => _phase.value++);
  }

  @override
  void dispose() {
    _t?.cancel();
    _phase.dispose();
    super.dispose();
  }

  Future<void> _load(MaskRef ref) async {
    final r = await widget.m.maskLoops(ref);
    if (r == null || !mounted || _paths[ref]?.$1 == r.$1) return;
    setState(() => _paths[ref] = r);
  }

  @override
  Widget build(BuildContext context) {
    final refs = widget.m.maskHints.value;
    for (final r in refs) {
      _load(r);
    }
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _AntsPainter([
          for (final r in refs)
            if (_paths[r] != null) (_paths[r]!.$2, maskColor(r.$2))
        ], widget.zoom, _phase),
      ),
    );
  }
}

class _AntsPainter extends CustomPainter {
  final List<(List<Float32List>, Color)> items;
  final double zoom;
  final ValueNotifier<int> phase;
  _AntsPainter(this.items, this.zoom, this.phase) : super(repaint: phase);

  @override
  void paint(Canvas c, Size s) {
    final dash = 7 / zoom;
    for (final (loops, color) in items) {
      final all = Path();
      final dashes = Path();
      for (final l in loops) {
        final one = Path()..moveTo(l[0] * s.width, l[1] * s.height);
        for (var i = 2; i + 1 < l.length; i += 2) {
          one.lineTo(l[i] * s.width, l[i + 1] * s.height);
        }
        one.close();
        all.addPath(one, Offset.zero);
        for (final pm in one.computeMetrics()) {
          var d = (phase.value * dash * 0.22) % (dash * 2) - dash * 2;
          while (d < pm.length) {
            if (d + dash > 0) dashes.addPath(pm.extractPath(max(0, d), min(pm.length, d + dash)), Offset.zero);
            d += dash * 2;
          }
        }
      }
      c.drawPath(all..fillType = PathFillType.evenOdd, Paint()..color = color.withOpacity(0.14));
      Paint line(Color k, double w) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w / zoom
        ..color = k;
      c.drawPath(all, line(Colors.black, 2.6));
      c.drawPath(dashes, line(color, 2.2));
    }
  }

  @override
  bool shouldRepaint(_AntsPainter old) => true;
}
