import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';

import 'lang.dart';
import '../engine/mask.dart';
import '../engine/pipeline.dart';
import '../engine/stickers.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'widgets.dart';
import 'style.dart';

/// Barvy stop podle typu, jako klipy ve strihacim programu.
const _trackColors = [
  Color(0xFF3FD17A), // objekt
  Color(0xFF9B6CFF), // text
  Color(0xFF4C85F9), // obrazek
  Color(0xFFFF4FA3), // ikona
];
const _trackIcons = [Icons.person_outline, Icons.title, Icons.image_outlined, Icons.star_outline];

/// Zalozka Vrstvy: stopy nad sebou, vyssi prekryva nizsi. Dole je vzdy pozadi.
class SceneTab extends StatelessWidget {
  final EditorModel m;
  const SceneTab(this.m, {super.key});

  Future<void> _addImage(BuildContext context) async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 95);
    if (f == null) return;
    await m.addImageLayer(await f.readAsBytes());
  }

  Future<void> _addSticker(BuildContext context) async {
    final s = await showModalBottomSheet<Sticker>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: St.panel,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, controller) => GridView.builder(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.8),
          itemCount: kStickers.length,
          itemBuilder: (ctx, i) {
            final st = kStickers[i];
            return InkWell(
              onTap: () => Navigator.pop(ctx, st),
              child: Column(children: [
                Expanded(
                  child: Container(
                    color: St.card,
                    padding: const EdgeInsets.all(6),
                    child: Image.memory(st.png, filterQuality: FilterQuality.none),
                  ),
                ),
                const SizedBox(height: 4),
                Text(st.name, style: const TextStyle(fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            );
          },
        ),
      ),
    );
    if (s != null) m.addStickerLayer(s.id, s.name);
  }

  Future<void> _detect(BuildContext context) async {
    final msg = await m.detectSubject();
    if (context.mounted) showToast(context, msg);
  }

  Future<void> _editSubject(BuildContext context) async {
    final img = m.originalPng;
    if (img == null) return;
    final mask = m.subjectForEditing();
    final res = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (_) => SubjectEditorPage(image: img, mask: mask, w: m.subjectW, h: m.subjectH),
      ),
    );
    if (res != null) await m.setSubject(res);
  }

  @override
  Widget build(BuildContext context) {
    final layers = m.p.scene;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          PixelToggle(label: '+ Text', selected: false, onTap: m.addTextLayer),
          PixelToggle(label: '+ Obrázek', selected: false, onTap: () => _addImage(context)),
          PixelToggle(label: '+ Ikona', selected: false, onTap: () => _addSticker(context)),
          PixelToggle(
            label: '+ Vyříznout objekt',
            selected: false,
            onTap: () {
              if (!m.hasSubject) {
                showToast(context, 'Nejdřív najdi objekt automaticky nebo ho vyber ručně');
                return;
              }
              m.addSubjectLayer();
            },
          ),
        ]),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(12, 2, 12, 2),
        child: Text('Vrstvu chytni prstem přímo v obrázku: tažením ji posuneš, dvěma prsty zvětšíš a otočíš.',
            style: TextStyle(fontSize: 12, color: St.t54)),
      ),
      // objekt: automaticky (AI) nebo rucne
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Row(children: [
          Icon(m.hasSubject ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 16, color: m.hasSubject ? St.accent : St.t38),
          const SizedBox(width: 6),
          Expanded(
            child: Text(m.hasSubject ? 'Objekt vybraný' : 'Objekt zatím není vybraný',
                style: TextStyle(fontSize: 12, color: St.t70)),
          ),
          TextButton.icon(
            onPressed: () => _detect(context),
            icon: const Icon(Icons.auto_awesome, size: 16),
            label: const Text('Najít AI'),
          ),
          TextButton(onPressed: () => _editSubject(context), child: const Text('Ručně')),
        ]),
      ),
      Expanded(
        child: ReorderableListView.builder(
          key: const PageStorageKey('vrstvy'),
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          buildDefaultDragHandles: false,
          itemCount: layers.length,
          // nahore je nejvyssi vrstva, v datech je na konci seznamu
          onReorder: (from, to) {
            final n = layers.length;
            final a = n - 1 - from;
            var b = n - 1 - (to > from ? to - 1 : to);
            m.change((x) {
              final l = x.scene.removeAt(a);
              if (b > x.scene.length) b = x.scene.length;
              x.scene.insert(b, l);
            }, instant: true);
          },
          itemBuilder: (context, i) {
            final idx = layers.length - 1 - i;
            final l = layers[idx];
            return _Track(
              key: ValueKey(l.id),
              m: m,
              index: idx,
              listIndex: i,
            );
          },
        ),
      ),
      Container(
        height: 46,
        margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: St.card2,
          border: Border.all(color: St.t12),
        ),
        child: Row(children: [
          Icon(Icons.landscape_outlined, size: 18, color: St.t54),
          SizedBox(width: 8),
          Text('POZADÍ', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 12)),
          SizedBox(width: 8),
          Expanded(
            child: Text('fotka s ditherem a efekty',
                style: TextStyle(fontSize: 11, color: St.t38), overflow: TextOverflow.ellipsis),
          ),
        ]),
      ),
      const SizedBox(height: 6),
    ]);
  }
}

class _Track extends StatelessWidget {
  final EditorModel m;
  final int index; // index v datech
  final int listIndex; // index v seznamu (pro tazeni)
  const _Track({super.key, required this.m, required this.index, required this.listIndex});

  @override
  Widget build(BuildContext context) {
    final l = m.p.scene[index];
    final c = _trackColors[l.type];
    final label = l.type == 1 ? '"${l.text}"' : (l.name.isEmpty ? kLayerTypes[l.type] : l.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: c.withOpacity(l.visible ? 0.28 : 0.1),
        child: InkWell(
          onTap: () => showSceneLayerSheet(context, m, index),
          child: Container(
            height: 46,
            decoration: BoxDecoration(border: Border(left: BorderSide(color: c, width: 4))),
            child: Row(children: [
              ReorderableDragStartListener(
                index: listIndex,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.drag_indicator, size: 20, color: St.t54),
                ),
              ),
              if (l.type == 3)
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Image.memory(
                    kStickers.firstWhere((s) => s.id == l.sticker, orElse: () => kStickers.first).png,
                    filterQuality: FilterQuality.none,
                  ),
                )
              else
                Icon(_trackIcons[l.type], size: 20, color: c),
              const SizedBox(width: 8),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: l.visible ? St.text : St.t38)),
              ),
              IconButton(
                tooltip: tr(l.visible ? 'Skrýt' : 'Zobrazit'),
                icon: Icon(l.visible ? Icons.visibility : Icons.visibility_off, size: 18),
                onPressed: () => m.change((x) => x.scene[index].visible = !x.scene[index].visible, instant: true),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Nastaveni vrstvy: poloha, velikost, rotace, pruhlednost, u textu obsah a pismo.
Future<void> showSceneLayerSheet(BuildContext context, EditorModel m, int index) {
  if (index >= 0 && index < m.p.scene.length) m.selectLayer(m.p.scene[index].id);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    barrierColor: Colors.black12,
    backgroundColor: St.panel,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.45,
      minChildSize: 0.2,
      maxChildSize: 0.92,
      builder: (ctx, controller) => ListenableBuilder(
        listenable: m,
        builder: (ctx, _) {
          if (index >= m.p.scene.length) return const SizedBox(height: 80);
          final l = m.p.scene[index];
          void upd(void Function(SceneLayer l) f, {bool instant = false}) =>
              m.change((x) => f(x.scene[index]), instant: instant);
          return ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Row(children: [
                Expanded(
                  child: Text(kLayerTypes[l.type].toUpperCase(),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 2)),
                ),
                IconButton(
                  tooltip: tr('Duplikovat'),
                  icon: const Icon(Icons.copy),
                  onPressed: () => m.change((x) {
                    final c = x.scene[index].copyWith(id: m.newLayerId());
                    c.x = (c.x + 0.05).clamp(0.0, 1.0).toDouble();
                    c.y = (c.y + 0.05).clamp(0.0, 1.0).toDouble();
                    x.scene.insert(index + 1, c);
                  }, instant: true),
                ),
                IconButton(
                  tooltip: tr('Smazat vrstvu'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    m.change((x) => x.scene.removeAt(index), instant: true);
                    Navigator.pop(ctx);
                  },
                ),
              ]),
              if (l.type == 1) ...[
                _TextField(m: m, index: index),
                const SectionLabel('Písmo'),
                // kazde pismo ukazane samo sebou, jako v textovem nastroji filmovych aplikaci
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (var f = 0; f < kFonts.length; f++)
                    GestureDetector(
                      onTap: () => upd((x) => x.font = f, instant: true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: l.font == f ? St.accent : St.card,
                          borderRadius: BorderRadius.circular(St.chipRadius),
                          border: Border.all(color: St.light ? St.text : (l.font == f ? St.accent : St.t24)),
                        ),
                        child: Text(kFonts[f][0],
                            style: TextStyle(
                                fontFamily: platformFont(kFonts[f][1]),
                                fontSize: 15,
                                color: l.font == f ? St.onAccent : St.text)),
                      ),
                    ),
                ]),
                const SectionLabel('Barva'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final c in {...m.p.colors, 0xFFFFFF, 0x000000})
                    GestureDetector(
                      onTap: () => upd((x) => x.color = c, instant: true),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(0xFF000000 | c),
                          border: Border.all(color: l.color == c ? St.accent : St.t24, width: 2),
                        ),
                      ),
                    ),
                  GestureDetector(
                    onTap: () async {
                      final c = await showColorDialog(ctx, l.color);
                      if (c != null && c >= 0) upd((x) => x.color = c, instant: true);
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(border: Border.all(color: St.t24)),
                      child: const Icon(Icons.palette_outlined, size: 16),
                    ),
                  ),
                  // kapatko: barva primo z fotky
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      m.startPick((c) => m.change((x) {
                            if (index < x.scene.length) x.scene[index].color = c;
                          }, instant: true));
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(border: Border.all(color: St.t24)),
                      child: const Icon(Icons.colorize, size: 16),
                    ),
                  ),
                ]),
                Row(children: [
                  PixelToggle(label: 'Tučně', selected: l.bold, onTap: () => upd((x) => x.bold = !x.bold, instant: true)),
                ]),
                LSlider('Mezery', l.spacing, -0.1, 0.5, (v) => upd((x) => x.spacing = v)),
              ],
              const SectionLabel('Umístění'),
              LSlider('Vodorovně', l.x, -0.2, 1.2, (v) => upd((x) => x.x = v)),
              LSlider('Svisle', l.y, -0.2, 1.2, (v) => upd((x) => x.y = v)),
              LSlider('Velikost', l.scale, 0.05, 2, (v) => upd((x) => x.scale = v)),
              LSlider('Otočení', l.rotation, -180, 180, (v) => upd((x) => x.rotation = v), decimals: 0),
              LSlider('Krytí', l.opacity, 0, 1, (v) => upd((x) => x.opacity = v)),
              const SectionLabel('Vzhled'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (l.type == 2)
                  PixelToggle(
                      label: 'Projít ditherem',
                      selected: l.dither,
                      onTap: () => upd((x) => x.dither = !x.dither, instant: true)),
                if (l.type == 1 || l.type == 2 && !l.dither)
                  PixelToggle(
                      label: 'Rozpixelovat',
                      selected: l.pixel,
                      onTap: () => upd((x) => x.pixel = !x.pixel, instant: true)),
                PixelToggle(
                  label: 'Na střed',
                  selected: false,
                  onTap: () => upd((x) {
                    x.x = 0.5;
                    x.y = 0.5;
                    x.rotation = 0;
                  }, instant: true),
                ),
              ]),
              if (l.type == 0)
                Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Vyříznutý objekt je kopie fotky podle masky objektu. Na místě (velikost 1, střed) '
                    'překryje všechno pod sebou, takže text pod ním bude za objektem. '
                    'Posunem a duplikováním ho můžeš nakopírovat jinam.',
                    style: TextStyle(fontSize: 12, color: St.t54),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _TextField extends StatefulWidget {
  final EditorModel m;
  final int index;
  const _TextField({required this.m, required this.index});

  @override
  State<_TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<_TextField> {
  late final TextEditingController _c = TextEditingController(text: widget.m.p.scene[widget.index].text);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _insert(String t) {
    final sep = _c.text.isEmpty || _c.text.endsWith(' ') ? '' : ' ';
    _c.text = '${_c.text}$sep$t';
    widget.m.change((x) => x.scene[widget.index].text = _c.text, instant: true);
  }

  String _fmt(DateTime d) => '${d.day}. ${d.month}. ${d.year}';

  @override
  Widget build(BuildContext context) {
    final cap = widget.m.captureDate;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _c,
        maxLines: 3,
        minLines: 1,
        decoration: const InputDecoration(labelText: 'Text'),
        onChanged: (v) => widget.m.change((x) => x.scene[widget.index].text = v),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        PixelToggle(label: '+ Dnešní datum', selected: false, onTap: () => _insert(_fmt(DateTime.now()))),
        if (cap != null) PixelToggle(label: '+ Datum pořízení', selected: false, onTap: () => _insert(_fmt(cap))),
      ]),
    ]);
  }
}

/// Rucni vyber objektu: stetec prida, guma ubere. Kresli se na puvodni fotku.
class SubjectEditorPage extends StatefulWidget {
  final Uint8List image;
  final Uint8List mask;
  final int w;
  final int h;
  const SubjectEditorPage({super.key, required this.image, required this.mask, required this.w, required this.h});

  @override
  State<SubjectEditorPage> createState() => _SubjectEditorPageState();
}

class _SubjectEditorPageState extends State<SubjectEditorPage> {
  late final Uint8List mask = Uint8List.fromList(widget.mask);
  bool erase = false;
  double brush = 14;
  ui.Image? overlay;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _t?.cancel();
    overlay?.dispose();
    super.dispose();
  }

  /// Prekryv: vybrany objekt normalne, zbytek ztmaveny.
  void _refresh() {
    final rgba = Uint8List(widget.w * widget.h * 4);
    for (var i = 0; i < mask.length; i++) {
      rgba[i * 4 + 3] = ((255 - mask[i]) * 0.6).round();
    }
    ui.decodeImageFromPixels(rgba, widget.w, widget.h, ui.PixelFormat.rgba8888, (img) {
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() {
        overlay?.dispose();
        overlay = img;
      });
    });
  }

  void _paint(Offset p, Size size) {
    paintMaskWH(mask, widget.w, widget.h, p.dx / size.width, p.dy / size.height, brush, erase: erase);
    _t ??= Timer(const Duration(milliseconds: 50), () {
      _t = null;
      _refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final o = overlay;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Výběr objektu'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, mask), child: const Text('Hotovo')),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: widget.w / widget.h,
                child: LayoutBuilder(builder: (context, box) {
                  final size = Size(box.maxWidth, box.maxHeight);
                  return GestureDetector(
                    onPanStart: (d) => _paint(d.localPosition, size),
                    onPanUpdate: (d) => _paint(d.localPosition, size),
                    onTapUp: (d) => _paint(d.localPosition, size),
                    child: Stack(fit: StackFit.expand, children: [
                      Image.memory(widget.image, fit: BoxFit.fill),
                      if (o != null) RawImage(image: o, fit: BoxFit.fill, filterQuality: FilterQuality.low),
                    ]),
                  );
                }),
              ),
            ),
          ),
          Container(
            color: St.panel,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                PixelToggle(label: 'Štětec', selected: !erase, onTap: () => setState(() => erase = false)),
                const SizedBox(width: 6),
                PixelToggle(label: 'Guma', selected: erase, onTap: () => setState(() => erase = true)),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    mask.fillRange(0, mask.length, 0);
                    _refresh();
                  },
                  child: const Text('Vymazat'),
                ),
              ]),
              LSlider('Velikost štětce', brush, 2, 60, (v) => setState(() => brush = v), decimals: 0),
              Text('Světlé je objekt, ztmavené je pozadí.',
                  style: TextStyle(fontSize: 11, color: St.t38)),
            ]),
          ),
        ]),
      ),
    );
  }
}
