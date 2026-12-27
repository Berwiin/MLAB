import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../engine/pipeline.dart';
import 'camera_page.dart';
import 'desk.dart';
import 'lang.dart';
import 'editor_page.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'style.dart';
import 'widgets.dart';

part 'home_desk.dart';

const _bg = Color(0xFF0A0A0A);
const _card = Color(0xFF161616);

/// Domovska obrazovka MLAB: ctyri nastroje v rade a spolecna historie.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final m = EditorModel();
  final _picker = ImagePicker();
  int _filter = -1; // -1 vse, jinak nastroj
  int _sel = 0; // vybrany nastroj na pocitaci

  @override
  void dispose() {
    m.dispose();
    super.dispose();
  }

  /// Otevre editor s vybranym nastrojem. Nacitani bezi, editor mezitim ukazuje nacitani.
  Future<void> _openEditor(int tool, Future<void> Function() load) async {
    m.activeTool = tool;
    St.apply(tool, dark: m.grainDark);
    themeTick.value++;
    load();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EditorPage(m)));
    await m.closeSource();
  }

  /// Fotak MLAB. Vyfocena fotka jde z nej rovnou otevrit v editoru i s efekty.
  Future<void> _openCamera() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CameraPage(
          onEdit: (int tool, Uint8List bytes, Params? p) => _openEditor(tool, () async {
                await m.loadImage(bytes);
                if (p != null && m.error == null) m.setParams(p.clone());
              }))));

  Future<void> _toolMenu(int tool) async {
    final def = kTools[tool];
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _card,
      showDragHandle: true,
      builder: (ctx) {
        Widget item(IconData icon, String text, String v) => ListTile(
              leading: Icon(icon, color: def.accent),
              title: Text(text, style: const TextStyle(color: Colors.white)),
              onTap: () => Navigator.pop(ctx, v),
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(children: [
                ToolIcon(tool, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(def.name,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 2)),
                    Text(def.tagline, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
            item(Icons.photo_library_outlined, isMobile ? 'Fotka z galerie' : 'Otevřít fotku', 'gallery'),
            // fotak a video jen na telefonu, na pocitaci fotky ze souboru
            if (isMobile) item(Icons.photo_camera_outlined, 'Vyfotit', 'camera'),
            item(Icons.video_library_outlined, isMobile ? 'Video z galerie' : 'Otevřít video', 'video'),
            if (isMobile) item(Icons.videocam_outlined, 'Natočit video', 'videocam'),
            if (m.history.isNotEmpty)
              item(Icons.auto_awesome_motion_outlined, 'Výsledek z jiného nástroje', 'history'),
          ]),
        );
      },
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'gallery':
      case 'camera':
        {
          final f = await _picker.pickImage(
              source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery, imageQuality: 95);
          if (f == null) return;
          final bytes = await f.readAsBytes();
          await _openEditor(tool, () => m.loadImage(bytes));
        }
      case 'video':
      case 'videocam':
        {
          final v = await _picker.pickVideo(source: choice == 'videocam' ? ImageSource.camera : ImageSource.gallery);
          if (v == null) return;
          await _openEditor(tool, () => m.loadVideo(v.path));
        }
      case 'history':
        {
          if (!mounted) return;
          final it = await showHistoryPicker(context, m);
          if (it == null) return;
          await _openEditor(tool, () => m.openResultAsNew(it));
        }
    }
  }

  Future<void> _confirmDelete(List<HistoryItem> items) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(items.length == 1 ? 'Smazat z historie?' : tr('Smazat vybrané z historie? Počet: {0}', [items.length]),
            style: const TextStyle(color: Colors.white, fontSize: 19)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zrušit')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Smazat')),
        ],
      ),
    );
    if (ok != true) return;
    if (mounted) setState(_picked.clear);
    await m.deleteMany(items);
  }

  // ----- vyber vice fotek a pripinani -----

  bool _picking = false;
  final _picked = <String>{};

  List<HistoryItem> get _shown => [for (final h in m.history) if (_filter < 0 || h.tool == _filter) h];
  List<HistoryItem> get _chosen => [for (final h in m.history) if (_picked.contains(h.id)) h];

  void _setPicking(bool on, [HistoryItem? first]) => setState(() {
        _picking = on;
        _picked.clear();
        if (first != null) _picked.add(first.id);
      });

  void _pick(HistoryItem it) => setState(() {
        if (!_picked.remove(it.id)) _picked.add(it.id);
      });

  void _pin(List<HistoryItem> items, bool on) {
    if (!m.setPinned(items, on)) {
      showToast(context, tr('Připnout jde nejvýš {0} fotek', [EditorModel.maxPins]));
    }
  }

  /// Podrzeni fotky: pripnout, vybrat vic, smazat.
  Future<void> _itemMenu(HistoryItem it) async {
    HapticFeedback.mediumImpact();
    final pinned = m.isPinned(it);
    final c = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: _card,
      showDragHandle: true,
      builder: (ctx) {
        Widget item(IconData icon, String text, int v, [Color color = Colors.white]) => ListTile(
              leading: Icon(icon, color: color),
              title: Text(text, style: TextStyle(color: color)),
              onTap: () => Navigator.pop(ctx, v),
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item(pinned ? Icons.push_pin : Icons.push_pin_outlined, pinned ? 'Odepnout' : 'Připnout nahoru', 0),
            item(Icons.checklist_rounded, 'Vybrat více', 1),
            item(Icons.delete_outline, 'Smazat', 2, Colors.redAccent),
          ]),
        );
      },
    );
    if (!mounted || c == null) return;
    if (c == 0) _pin([it], !pinned);
    if (c == 1) _setPicking(true, it);
    if (c == 2) _confirmDelete([it]);
  }

  Widget _tile(HistoryItem it, {void Function(Offset at)? onSecondary}) => _HistoryTile(
        it,
        pinned: m.isPinned(it),
        picked: _picking ? _picked.contains(it.id) : null,
        onTap: () => _picking ? _pick(it) : _openEditor(it.tool, () => m.openHistory(it)),
        onLongPress: deskUi || _picking ? null : () => _itemMenu(it),
        onSecondary: onSecondary,
      );

  /// Lista pri vyberu: kolik je vybrano a co s tim.
  Widget _pickBar() {
    final c = _chosen;
    final allPinned = c.isNotEmpty && c.every(m.isPinned);
    Widget b(IconData i, String t, VoidCallback? f, [Color color = Colors.white]) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: f,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(i, size: 22, color: f == null ? Colors.white24 : color),
                const SizedBox(height: 4),
                FittedBox(
                    child: Text(t,
                        style: TextStyle(color: f == null ? Colors.white24 : color, fontSize: 11, fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        );
    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
          color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24, width: 1)),
      child: Row(children: [
        SizedBox(
          width: 64,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${c.length}', style: const TextStyle(color: kAccent, fontSize: 22, fontWeight: FontWeight.w900)),
            const FittedBox(child: Text('VYBRÁNO', style: TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 1))),
          ]),
        ),
        b(Icons.select_all_rounded, 'Vše', () {
          final all = _shown;
          final has = all.every((h) => _picked.contains(h.id));
          setState(() => has ? _picked.clear() : _picked.addAll([for (final h in all) h.id]));
        }),
        b(allPinned ? Icons.push_pin : Icons.push_pin_outlined, allPinned ? 'Odepnout' : 'Připnout',
            c.isEmpty ? null : () => _pin(c, !allPinned)),
        b(Icons.delete_outline, 'Smazat', c.isEmpty ? null : () => _confirmDelete(c), Colors.redAccent),
        b(Icons.close_rounded, 'Hotovo', () => _setPicking(false)),
      ]),
    );
  }

  Widget _filters() => FitRow(height: 34, children: [
        _FilterChip('VŠE', _filter < 0, Colors.white, () => setState(() => _filter = -1)),
        for (var t = 0; t < kTools.length; t++)
          _FilterChip(kTools[t].name, _filter == t, kTools[t].accent, () => setState(() => _filter = t)),
      ]);

  /// Logo, nastroje a filtry: stoji na miste, hybe se jen mrizka s fotkami.
  List<Widget> _header() => [
        const Row(children: [
          Expanded(
            child: Text('MLAB',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 34, letterSpacing: 6)),
          ),
          LangButton(),
        ]),
        const Text('Čtyři laboratoře pro tvoje fotky a videa',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white54, fontSize: 13)),
        const SizedBox(height: 18),
        // ctyri nastroje v jedne rade
        Row(children: [
          for (var t = 0; t < kTools.length; t++) ...[
            if (t > 0) const SizedBox(width: 8),
            Expanded(child: _ToolTile(t, onTap: () => _toolMenu(t))),
          ],
        ]),
        if (m.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(m.error!, maxLines: 3, style: const TextStyle(color: Colors.redAccent)),
          ),
        const SizedBox(height: 16),
        SizedBox(
          height: 34,
          child: Row(children: [
            const Expanded(
              child: Text('HISTORIE', style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: 1.6)),
            ),
            if (m.history.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => _setPicking(!_picking),
                child: Text(_picking ? 'Hotovo' : 'Vybrat', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        SizedBox(height: 34, child: _filters()),
        const SizedBox(height: 10),
      ];

  @override
  Widget build(BuildContext context) {
    if (deskUi) return ListenableBuilder(listenable: m, builder: (context, _) => _deskBuild(context));
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        LangScope.watch(context);
        final items = _shown;
        const empty = Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Zatím tu nic není. Vyber nástroj nahoře a otevři fotku nebo video.',
              style: TextStyle(color: Colors.white38, fontSize: 13)),
        );
        final photos = [
          SliverGrid.builder(
            itemCount: items.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 160, mainAxisSpacing: 8, crossAxisSpacing: 8),
            itemBuilder: (context, i) => _tile(items[i]),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Podržením fotku připneš, vybereš nebo smažeš.',
                  style: TextStyle(fontSize: 11, color: Colors.white38)),
            ),
          ),
        ];
        return PopScope(
          canPop: !_picking,
          onPopInvokedWithResult: (done, _) {
            if (!done) _setPicking(false);
          },
          child: Scaffold(
            backgroundColor: _bg,
            bottomNavigationBar: _CameraBar(_openCamera, instead: _picking ? _pickBar() : null),
            body: SafeArea(
              bottom: false,
              child: LayoutBuilder(builder: (context, c) {
                const side = EdgeInsets.symmetric(horizontal: 16);
                // telefon na sirku: na pevnou hlavicku neni misto
                if (c.maxHeight < 430) {
                  return CustomScrollView(physics: const ClampingScrollPhysics(), slivers: [
                    SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        sliver: SliverList.list(children: [..._header(), if (items.isEmpty) empty])),
                    if (items.isNotEmpty)
                      for (final s in photos) SliverPadding(padding: side, sliver: s),
                  ]);
                }
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _header()),
                  ),
                  if (items.isEmpty)
                    const Padding(padding: side, child: empty)
                  else
                    Expanded(
                      // kdyz se fotky vejdou, neda se s nimi hnout
                      child: CustomScrollView(
                        key: const ValueKey('photos'),
                        physics: const ClampingScrollPhysics(),
                        slivers: [for (final s in photos) SliverPadding(padding: side, sliver: s)],
                      ),
                    ),
                ]);
              }),
            ),
          ),
        );
      },
    );
  }
}

/// Spodni lista s fotakem.
class _CameraBar extends StatelessWidget {
  final VoidCallback onTap;
  final Widget? instead; // pri vyberu fotek je tu jina lista
  const _CameraBar(this.onTap, {this.instead});

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: instead ?? Material(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: const ValueKey('camera'),
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                height: 76,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24, width: 1)),
                child: const Row(children: [
                  ShutterIcon(size: 52),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('FOŤÁK',
                              style: TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, letterSpacing: 3)),
                          SizedBox(height: 2),
                          Text('Živé efekty, overlay, body a mřížky',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white54, fontSize: 12)),
                        ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: Colors.white38),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _ToolTile extends StatelessWidget {
  final int tool;
  final VoidCallback onTap;
  const _ToolTile(this.tool, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = kTools[tool];
    return Material(
      color: _card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: d.accent.withOpacity(0.5), width: 1),
          ),
          child: Column(children: [
            ToolIcon(tool, size: 46),
            const SizedBox(height: 8),
            FittedBox(
              child: Text(d.name,
                  style: TextStyle(color: d.accent, fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1.5)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool on;
  final Color color;
  final VoidCallback onTap;
  const _FilterChip(this.label, this.on, this.color, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? color : Colors.transparent,
            border: Border.all(color: on ? color : Colors.white24, width: 1.2),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: on ? Colors.black : Colors.white70)),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final HistoryItem it;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final void Function(Offset at)? onSecondary; // prave tlacitko mysi
  final bool pinned;
  final bool? picked; // null = zrovna se nevybira
  const _HistoryTile(this.it,
      {required this.onTap, this.onLongPress, this.onSecondary, this.pinned = false, this.picked});

  @override
  Widget build(BuildContext context) {
    final d = kTools[it.tool.clamp(0, kTools.length - 1).toInt()];
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTapUp: onSecondary == null ? null : (d) => onSecondary!(d.globalPosition),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(fit: StackFit.expand, children: [
          it.thumb != null
              ? Image.memory(it.thumb!, fit: BoxFit.cover, filterQuality: FilterQuality.medium)
              : Container(color: _card, child: const Icon(Icons.image_outlined, color: Colors.white38)),
          // stitek nastroje, ve kterem fotka vznikla
          Positioned(
            left: 5,
            bottom: 5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              color: d.accent,
              child: Text(d.name,
                  style: const TextStyle(
                      color: Colors.black, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
            ),
          ),
          if (it.isVideo)
            const Positioned(right: 6, bottom: 6, child: Icon(Icons.videocam, size: 18, color: Colors.white70)),
          if (pinned)
            Positioned(
              left: 5,
              top: 5,
              child: Container(
                padding: const EdgeInsets.all(3),
                color: Colors.black87,
                child: const Icon(Icons.push_pin, size: 13, color: kAccent, semanticLabel: 'pin'),
              ),
            ),
          if (picked != null) ...[
            if (picked!) Container(decoration: BoxDecoration(color: Colors.black38, border: Border.all(color: kAccent, width: 3), borderRadius: BorderRadius.circular(10))),
            Positioned(
              right: 6,
              top: 6,
              child: Icon(picked! ? Icons.check_circle : Icons.circle_outlined, size: 22, color: picked! ? kAccent : Colors.white),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Vyber hotoveho vysledku z historie (z libovolneho nastroje).
Future<HistoryItem?> showHistoryPicker(BuildContext context, EditorModel m) {
  final items = [for (final h in m.history) if (!h.isVideo && h.thumb != null) h];
  return showSheet<HistoryItem>(
    context,
    color: _card,
    deskWidth: 760,
    builder: (ctx, _) => SizedBox(
      height: MediaQuery.of(ctx).size.height * 0.6,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text('Výsledek z jiného nástroje',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text('Hotová úprava se otevře jako nová fotka, třeba dithering a pak filmové zrno.',
              style: TextStyle(color: Colors.white54, fontSize: 12)),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('V historii zatím nejsou žádné fotky.', style: TextStyle(color: Colors.white54)))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: items.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: deskUi ? 5 : 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
                  itemBuilder: (c, i) => _HistoryTile(items[i], onTap: () => Navigator.pop(ctx, items[i])),
                ),
        ),
      ]),
    ),
  );
}

/// Ikona nastroje, kreslena kodem.
class ToolIcon extends StatelessWidget {
  final int tool;
  final double size;
  const ToolIcon(this.tool, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    if (tool == 0) {
      // DITHR: rozpad do bayerovske mrizky, pixelove
      return Container(
        width: size,
        height: size,
        color: Colors.black,
        padding: EdgeInsets.all(size * 0.12),
        child: PixelIcon(const [
          '########',
          '#.######',
          '###.#.##',
          '#.#.#.#.',
          '.#.#...#',
          '#...#...',
          '..#.....',
          '#.......',
        ], size: size * 0.76, color: kTools[0].accent),
      );
    }
    return SizedBox(width: size, height: size, child: CustomPaint(painter: _ToolIconPainter(tool)));
  }
}

class _ToolIconPainter extends CustomPainter {
  final int tool;
  _ToolIconPainter(this.tool);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final r = Rect.fromLTWH(0, 0, w, h);
    switch (tool) {
      case 1:
        // GRAIN: kremova fotka v nerovnem cernem ramecku se zrnem
        c.drawRect(r, Paint()..color = const Color(0xFF111111));
        final inner = r.deflate(w * 0.12);
        c.drawRect(inner, Paint()..color = const Color(0xFFE9E2D3));
        final sun = Paint()..color = const Color(0xFFD4FF3A);
        c.drawCircle(Offset(w * 0.62, h * 0.42), w * 0.13, sun);
        final hill = Path()
          ..moveTo(inner.left, inner.bottom)
          ..lineTo(inner.left, h * 0.66)
          ..quadraticBezierTo(w * 0.4, h * 0.5, inner.right, h * 0.7)
          ..lineTo(inner.right, inner.bottom)
          ..close();
        c.drawPath(hill, Paint()..color = const Color(0xFF6E6656));
        final rng = Random(7);
        final dot = Paint()..color = const Color(0x55000000);
        for (var i = 0; i < 60; i++) {
          c.drawRect(Rect.fromLTWH(inner.left + rng.nextDouble() * inner.width,
              inner.top + rng.nextDouble() * inner.height, 1, 1), dot);
        }
      case 2:
        // INFRA: modre nebe a ruzovy strom
        c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(w * 0.2)), Paint()..color = const Color(0xFF7FB3E8));
        c.drawRect(Rect.fromLTWH(0, h * 0.72, w, h * 0.28), Paint()..color = const Color(0xFFE0558F));
        c.drawRect(Rect.fromLTWH(w * 0.47, h * 0.45, w * 0.06, h * 0.3), Paint()..color = const Color(0xFF3A2A2A));
        final leaf = Paint()..color = const Color(0xFFFF5C93);
        c.drawCircle(Offset(w * 0.5, h * 0.38), w * 0.22, leaf);
        c.drawCircle(Offset(w * 0.33, h * 0.46), w * 0.14, leaf);
        c.drawCircle(Offset(w * 0.67, h * 0.46), w * 0.14, leaf);
      default:
        // FILM: kazeta s filmem a perforaci
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.12, w * 0.5, h * 0.76), Radius.circular(w * 0.06)),
            Paint()..color = const Color(0xFFF5C84B));
        c.drawRect(Rect.fromLTWH(w * 0.08, h * 0.38, w * 0.5, h * 0.14), Paint()..color = const Color(0xFF111111));
        c.drawRect(Rect.fromLTWH(w * 0.2, h * 0.04, w * 0.26, h * 0.1), Paint()..color = const Color(0xFF8A8A8A));
        final film = Rect.fromLTWH(w * 0.56, h * 0.3, w * 0.4, h * 0.42);
        c.drawRect(film, Paint()..color = const Color(0xFF3A2A12));
        final hole = Paint()..color = const Color(0xFF0D0D0D);
        for (var i = 0; i < 3; i++) {
          c.drawRect(Rect.fromLTWH(film.left + w * 0.04 + i * w * 0.12, film.top + h * 0.03, w * 0.06, h * 0.06), hole);
          c.drawRect(Rect.fromLTWH(film.left + w * 0.04 + i * w * 0.12, film.bottom - h * 0.09, w * 0.06, h * 0.06), hole);
        }
    }
  }

  @override
  bool shouldRepaint(_ToolIconPainter old) => old.tool != tool;
}
