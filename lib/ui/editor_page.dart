import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'lang.dart';
import '../engine/pipeline.dart';
import 'applied_fx.dart';
import 'batch_sheet.dart';
import 'camera_guides.dart' show GridPainter;
import 'desk.dart';
import 'export_sheet.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'tabs_basic.dart';
import 'scene_tab.dart';
import 'tabs_fx.dart';
import 'tabs_film.dart';
import 'home_page.dart';
import 'thumb_picker.dart';
import 'style.dart';
import 'timeline.dart';
import 'widgets.dart';

part 'editor_desk.dart';

/// Jak daleko nad vrstvou je kolecko na otaceni (pocitac).
const double kKnob = 26;

/// Editor jednoho nastroje MLAB. Model patri domovske obrazovce, vzhled urcuje St.
class EditorPage extends StatefulWidget {
  final EditorModel m;
  const EditorPage(this.m, {super.key});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  EditorModel get m => widget.m;
  final _picker = ImagePicker();
  double _panelH = 400; // vyska panelu, meni se tazenim delici listy
  double _panelMax = 400; // kolik se ted vejde

  // pocitacova verze
  int _cat = 0; // vybrana skupina nastroju vlevo
  String? _seenLayer;
  int _grab = 0; // co drzi mys: 1 roh vrstvy, 2 otaceni
  MouseCursor _cursor = SystemMouseCursors.basic;
  Size _canvasSize = Size.zero;
  final _parts = <String, Widget>{}; // hotove panely, viz _part
  String _partsKey = '';
  final _inspectorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    if (deskUi) {
      Inspector.key = _inspectorKey;
      Inspector.layer = null;
    }
  }

  @override
  void dispose() {
    if (Inspector.key == _inspectorKey) {
      Inspector.key = null;
      final f = Inspector.floats;
      WidgetsBinding.instance.addPostFrameCallback((_) => f.value = const []);
    }
    super.dispose();
  }

  Future<void> _fromHistory() async {
    final it = await showHistoryPicker(context, m);
    if (it == null) return;
    Inspector.close();
    await m.openResultAsNew(it);
  }

  Future<void> _pickImage(ImageSource s) async {
    final f = await _picker.pickImage(source: s, imageQuality: 95);
    if (f == null) return;
    await m.loadImage(await f.readAsBytes());
  }

  Future<void> _pickVideo(ImageSource s) async {
    final f = await _picker.pickVideo(source: s);
    if (f == null) return;
    await m.loadVideo(f.path);
  }

  Future<void> _pickBatch() async {
    final files = await _picker.pickMultiImage(imageQuality: 95);
    if (files.isEmpty || !mounted) return;
    showSheet<void>(context, dismissible: false, handle: false, builder: (_, __) => BatchSheet(m, files));
  }

  void _openMenu() {
    Widget item(IconData icon, String text, VoidCallback onTap, BuildContext ctx) => ListTile(
          leading: Icon(icon),
          title: Text(text),
          onTap: () {
            Navigator.pop(ctx);
            onTap();
          },
        );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: St.panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          item(Icons.photo_library_outlined, isMobile ? 'Fotka z galerie' : 'Otevřít fotku',
              () => _pickImage(ImageSource.gallery), ctx),
          if (isMobile) item(Icons.photo_camera_outlined, 'Vyfotit', () => _pickImage(ImageSource.camera), ctx),
          item(Icons.video_library_outlined, isMobile ? 'Video z galerie' : 'Otevřít video',
              () => _pickVideo(ImageSource.gallery), ctx),
          if (isMobile) item(Icons.videocam_outlined, 'Natočit video', () => _pickVideo(ImageSource.camera), ctx),
          item(Icons.burst_mode_outlined, 'Dávka více fotek', _pickBatch, ctx),
          item(Icons.auto_awesome_motion_outlined, 'Výsledek z jiného nástroje', _fromHistory, ctx),
          if (m.hasSource) item(Icons.copy_all_outlined, 'Kopírovat všechny úpravy', () => copyAllEdits(context, m), ctx),
          if (m.hasSource && m.hasCopied) item(Icons.content_paste_go, 'Vložit zkopírované úpravy', () => pasteAllEdits(context, m), ctx),
          if (m.p.tool == 1)
            item(m.grainDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                m.grainDark ? 'Světlý vzhled' : 'Tmavý vzhled', () {
              m.setGrainDark(!m.grainDark);
              St.apply(1, dark: m.grainDark);
              themeTick.value++;
              setState(() {});
            }, ctx),
        ]),
      ),
    );
  }

  void _openExport() {
    showSheet<void>(context, handle: false, builder: (_, __) => ExportSheet(m));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        LangScope.watch(context); // jazyk jde na pocitaci prepnout i tady
        if (deskUi) return _deskBuild(context);
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            centerTitle: false,
            leadingWidth: 48,
            leading: PixelButton(PixelIcons.back,
                tooltip: tr('Zpět na MLAB'), onPressed: () => Navigator.of(context).maybePop()),
            title: Text(St.name, style: St.titleStyle()),
            actions: [
              PixelButton(PixelIcons.undo, tooltip: tr('Zpět'), onPressed: m.canUndo ? m.undo : null),
              PixelButton(PixelIcons.redo, tooltip: tr('Znovu'), onPressed: m.canRedo ? m.redo : null),
              IconButton(
                tooltip: tr('Seznam úprav'),
                onPressed: m.hasSource ? () => showEditStack(context, m) : null,
                icon: Icon(Icons.format_list_bulleted, color: m.hasSource ? St.text : St.t24, size: 22),
              ),
              PixelButton(PixelIcons.add, tooltip: tr('Otevřít'), onPressed: _openMenu),
              PixelButton(PixelIcons.share, tooltip: tr('Export'), onPressed: m.hasSource ? _openExport : null),
              const SizedBox(width: 4),
            ],
            // cela oddelovaci cara je zaroven nacitani
            bottom: LoaderLine(active: m.busy),
          ),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              final panel = m.hasSource && !_hideUi;
              // sirsi nez vyssi (telefon na sirku, pocitac): panel vedle obrazku
              if (c.maxWidth > c.maxHeight && c.maxWidth >= 640) {
                final pw = (c.maxWidth * 0.42).clamp(320.0, 460.0).toDouble();
                return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: Column(children: [
                      Expanded(child: _canvas()),
                      if (m.isVideo) VideoTimeline(m),
                    ]),
                  ),
                  if (panel) SizedBox(width: pw, child: _panel(c.maxHeight)),
                ]);
              }
              // na vysku: obrazku zustane aspon petina vysky
              final free = c.maxHeight - (m.isVideo ? kTimelineHeight : 0) - 22;
              _panelMax = max(120.0, free - c.maxHeight * 0.2);
              return Column(children: [
                Expanded(child: _canvas()),
                if (m.isVideo) VideoTimeline(m),
                if (panel) _divider(),
                if (panel) _panel(min(_panelH, _panelMax)),
              ]);
            }),
          ),
        );
      },
    );
  }

  // ----- platno: priblizeni obrazku a vrstvy ovladane prsty -----

  double _vs = 1; // priblizeni obrazku
  Offset _vo = Offset.zero; // posun obrazku
  double _vs0 = 1;
  Offset _vo0 = Offset.zero;
  Offset _f0 = Offset.zero;
  int? _dragLayer; // vrstva, kterou prave tahame
  SceneLayer? _l0; // jeji stav na zacatku gesta
  Rect _imgRect = Rect.zero; // obrazek v souradnicich platna (bez priblizeni)
  bool _hideUi = false; // klepnutim do obrazku se skryje panel (jako Tap to hide UI v RNI)
  bool _snapX = false, _snapY = false; // vodítka na stred pri tahani vrstvy

  Offset _toContent(Offset local) => (local - _vo) / _vs;

  bool _inLayer(SceneLayer l, Offset q, {double pad = 0}) {
    final r = _imgRect;
    final c = Offset(r.left + l.x * r.width, r.top + l.y * r.height);
    final w = l.scale * r.width;
    final h = w * m.layerAspect(l);
    final a = -l.rotation * pi / 180;
    final d = q - c;
    final lx = d.dx * cos(a) - d.dy * sin(a);
    final ly = d.dx * sin(a) + d.dy * cos(a);
    return lx.abs() <= w / 2 + pad && ly.abs() <= h / 2 + pad;
  }

  /// Nejvyssi vrstva pod prstem. Vyrizly objekt pokryva cely obrazek, proto ho
  /// chytne jen kdyz je vybrany (jinak by neslo priblizovat obrazek).
  int? _hitLayer(Offset local) {
    if (m.previewImage == null || m.showOriginal) return null;
    final q = _toContent(local);
    final sc = m.p.scene;
    for (var i = sc.length - 1; i >= 0; i--) {
      final l = sc[i];
      if (!l.visible) continue;
      if (l.type == 0 && l.id != m.selLayer) continue;
      if (_inLayer(l, q, pad: 14 / _vs)) return i;
    }
    return null;
  }

  void _onScaleStart(ScaleStartDetails d) {
    _f0 = d.localFocalPoint;
    _vs0 = _vs;
    _vo0 = _vo;
    _grab = deskUi && d.pointerCount < 2 ? _hitHandle(d.localFocalPoint) : 0;
    _dragLayer = _grab > 0
        ? m.p.scene.indexWhere((l) => l.id == m.selLayer)
        // na pocitaci dva prsty na trackpadu vzdy hybou obrazkem
        : (deskUi && d.pointerCount >= 2 ? null : _hitLayer(d.localFocalPoint));
    final i = _dragLayer;
    if (i != null) {
      _l0 = SceneLayer.fromJson(m.p.scene[i].toJson());
      m.selectLayer(m.p.scene[i].id);
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final i = _dragLayer;
    final l0 = _l0;
    if (i != null && l0 != null && i < m.p.scene.length) {
      if (_grab > 0) {
        _dragHandle(l0, i, d.localFocalPoint);
        return;
      }
      // vrstva: jeden prst posouva, dva prsty zvetsuji a otaceji
      final dx = (d.localFocalPoint.dx - _f0.dx) / (_imgRect.width * _vs);
      final dy = (d.localFocalPoint.dy - _f0.dy) / (_imgRect.height * _vs);
      m.change((x) {
        final l = x.scene[i];
        var nx = (l0.x + dx).clamp(-0.5, 1.5).toDouble();
        var ny = (l0.y + dy).clamp(-0.5, 1.5).toDouble();
        // prichyceni na stred s vodítkem
        _snapX = (nx - 0.5).abs() < 0.015;
        _snapY = (ny - 0.5).abs() < 0.015;
        if (_snapX) nx = 0.5;
        if (_snapY) ny = 0.5;
        l.x = nx;
        l.y = ny;
        if (d.pointerCount >= 2) {
          l.scale = (l0.scale * d.scale).clamp(0.03, 4.0).toDouble();
          var r = l0.rotation + d.rotation * 180 / pi;
          // jemne prichyceni k 0, 90, 180 a 270 stupnum
          final snap = (r / 90).round() * 90.0;
          if ((r - snap).abs() < 3) r = snap;
          l.rotation = ((r + 180) % 360) - 180;
        }
      });
      return;
    }
    // obrazek: priblizeni a posun jako v galerii
    final ns = (_vs0 * d.scale).clamp(1.0, 8.0).toDouble();
    final q = (_f0 - _vo0) / _vs0;
    setState(() {
      _vs = ns;
      _vo = d.localFocalPoint - q * ns;
    });
  }

  void _onScaleEnd(ScaleEndDetails d) {
    _dragLayer = null;
    _l0 = null;
    _grab = 0;
    if (_snapX || _snapY) {
      setState(() {
        _snapX = false;
        _snapY = false;
      });
    }
    if (_vs <= 1.01 && _vo != Offset.zero) {
      setState(() {
        _vs = 1;
        _vo = Offset.zero;
      });
    }
  }

  void _onTapUp(TapUpDetails d) {
    // kapatko: klepnuti vybere barvu z obrazku
    if (m.pickColor != null) {
      final q = _toContent(d.localPosition);
      m.pickAt((q.dx - _imgRect.left) / _imgRect.width, (q.dy - _imgRect.top) / _imgRect.height);
      return;
    }
    final i = _hitLayer(d.localPosition);
    if (i != null) {
      m.selectLayer(m.p.scene[i].id);
    } else if (m.selLayer != null) {
      m.selectLayer(null);
    } else if (!deskUi) {
      setState(() => _hideUi = !_hideUi);
    }
  }

  Widget _canvas() {
    if (!m.hasSource) {
      return Center(
        child: m.error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(m.error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)),
              )
            : PixelLoader(width: 80, color: St.accent),
      );
    }
    final loop = m.loopFrames;
    final img = m.previewImage;
    return LayoutBuilder(builder: (context, cons) {
      final cw = cons.maxWidth, ch = cons.maxHeight;
      _canvasSize = Size(cw, ch);
      Widget picture;
      if (img == null || m.previewW == 0) {
        // jeste neni hotovy prvni nahled
        _imgRect = Offset.zero & Size(cw, ch);
        picture = m.originalPng == null
            ? const SizedBox()
            : Image.memory(m.originalPng!, fit: BoxFit.contain, filterQuality: FilterQuality.none, gaplessPlayback: true);
      } else {
        final k = min(cw / m.previewW, ch / m.previewH);
        final fw = m.previewW * k, fh = m.previewH * k;
        _imgRect = Rect.fromLTWH((cw - fw) / 2, (ch - fh) / 2, fw, fh);
        if (m.showOriginal && m.originalPng != null) {
          picture = Image.memory(m.originalPng!, fit: BoxFit.contain, filterQuality: FilterQuality.none, gaplessPlayback: true);
        } else if (loop != null && loop.isNotEmpty) {
          // animace: prehrava se predpocitana smycka, prekresluje se jen obrazek
          picture = ValueListenableBuilder<int>(
            valueListenable: m.loopTick,
            builder: (context, i, _) => Image.memory(loop[i % loop.length],
                fit: BoxFit.fill, filterQuality: FilterQuality.none, gaplessPlayback: true),
          );
        } else {
          picture = ValueListenableBuilder<int>(
            valueListenable: m.frameTick,
            builder: (context, _, __) => RawImage(
                image: m.previewImage,
                fit: BoxFit.fill,
                filterQuality: m.videoPlaying && m.p.tool != 0 ? FilterQuality.low : FilterQuality.none),
          );
        }
      }
      SceneLayer? sel;
      for (final l in m.p.scene) {
        if (l.id == m.selLayer && l.visible) sel = l;
      }

      final content = SizedBox(
        width: cw,
        height: ch,
        child: Stack(children: [
          Positioned.fromRect(rect: _imgRect, child: picture),
          if (img != null && !m.showOriginal) ...[
            // orez: mrizka na vyrovnani, rovne cary jsou pod ni hned videt
            Positioned.fromRect(
              rect: _imgRect,
              child: IgnorePointer(
                child: ListenableBuilder(
                  listenable: Listenable.merge([m.cropOpen, m.cropGrid]),
                  builder: (_, __) => m.cropOpen.value && m.cropGrid.value > 0
                      ? CustomPaint(size: Size.infinite, painter: GridPainter(m.cropGrid.value, 0, St.accent))
                      : const SizedBox(),
                ),
              ),
            ),
            if (!m.compare)
              Positioned.fromRect(
                rect: _imgRect,
                child: ValueListenableBuilder<List<MaskRef>>(
                  valueListenable: m.maskHints,
                  builder: (_, refs, __) => refs.isEmpty ? const SizedBox() : MaskAnts(m, _vs),
                ),
              ),
          ],
          // porovnani pred a po: vlevo od deliciho pruhu puvodni fotka
          if (m.compare && m.compareImage != null && !m.showOriginal)
            Positioned.fromRect(
              rect: _imgRect,
              child: ClipRect(
                clipper: _LeftClip(m.compareX),
                child: Image.memory(m.compareImage!, fit: BoxFit.fill, gaplessPlayback: true),
              ),
            ),
          if (sel != null && !m.showOriginal && img != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                    painter: _LayerBoxPainter(_imgRect, sel, m.layerAspect(sel), _vs)),
              ),
            ),
          if (_snapX || _snapY)
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _GuidePainter(_imgRect, _snapX, _snapY, _vs))),
            ),
        ]),
      );

      return Listener(
        // kolecko mysi priblizuje obrazek k mistu pod kurzorem
        onPointerSignal: (e) {
          if (e is! PointerScrollEvent) return;
          final ns = (_vs * (e.scrollDelta.dy > 0 ? 0.88 : 1.14)).clamp(1.0, 8.0).toDouble();
          final q = _toContent(e.localPosition);
          setState(() {
            _vs = ns;
            _vo = ns <= 1.01 ? Offset.zero : e.localPosition - q * ns;
          });
        },
        child: MouseRegion(
        cursor: _cursor,
        onHover: deskUi ? (e) => _hover(e.localPosition) : null,
        child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // na pocitaci je puvodni snimek na tlacitku a klavese B
        onLongPressStart: deskUi ? null : (_) => m.setShowOriginal(true),
        onLongPressEnd: deskUi ? null : (_) => m.setShowOriginal(false),
        onSecondaryTapUp: deskUi ? _canvasMenu : null,
        onDoubleTap: () => setState(() {
          _vs = 1;
          _vo = Offset.zero;
        }),
        onTapUp: _onTapUp,
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onScaleEnd: _onScaleEnd,
        child: ClipRect(
          child: Stack(children: [
            Transform(
              transform: Matrix4(_vs, 0, 0, 0, 0, _vs, 0, 0, 0, 0, 1, 0, _vo.dx, _vo.dy, 0, 1),
              child: content,
            ),
            if (m.compare && m.compareImage != null && !m.showOriginal)
              Positioned(
                left: _vo.dx + (_imgRect.left + _imgRect.width * m.compareX) * _vs - 22,
                top: _vo.dy + _imgRect.top * _vs,
                width: 44,
                height: _imgRect.height * _vs,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) =>
                      m.setCompareX(m.compareX + d.delta.dx / max(1.0, _imgRect.width * _vs)),
                  child: Center(
                    child: Container(
                      width: 3,
                      color: St.accent,
                      alignment: Alignment.center,
                      child: OverflowBox(
                        maxWidth: 30,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: St.accent,
                            borderRadius: BorderRadius.circular(St.pixel ? 0 : 15),
                          ),
                          child: Icon(Icons.compare_arrows, size: 18, color: St.onAccent),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // prepinac pred a po vlevo dole, na pocitaci je v horni liste
            if (!deskUi) Positioned(
              left: 12,
              bottom: 12,
              child: GestureDetector(
                onTap: m.toggleCompare,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: m.compare ? St.accent : St.cardA,
                    borderRadius: BorderRadius.circular(St.pixel ? 0 : 10),
                    border: Border.all(color: m.compare ? St.accent : St.t24),
                  ),
                  child: Text('PŘED | PO',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          fontFamily: St.font,
                          color: m.compare ? St.onAccent : St.text)),
                ),
              ),
            ),
            if (m.pickColor != null)
              Positioned(
                top: 12,
                left: 16,
                right: 16,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    color: St.cardA,
                    child: Text(byInput('Klepni do obrázku a vyber barvu', 'Klikni do obrázku a vyber barvu'), textAlign: TextAlign.center,
                        style: TextStyle(color: St.text, fontSize: 13)),
                  ),
                ),
              ),
            if (m.p.animated && !m.isVideo && !deskUi)
              Positioned(
                right: 12,
                bottom: 12,
                child: PixelPlayButton(
                  playing: m.playing,
                  loading: m.loopLoading,
                  onTap: m.togglePlay,
                ),
              ),
            if (m.error != null)
              Positioned(
                bottom: 24,
                left: 16,
                right: 72,
                child: Text(m.error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ),
            if (m.showHoldHint && !deskUi)
              Positioned(
                top: 12,
                left: 16,
                right: 16,
                child: Material(
                  color: St.cardA,
                  shape: RoundedRectangleBorder(side: BorderSide(color: St.accent, width: 1.5)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text(
                          'Podrž prst na obrázku a uvidíš původní snímek. Dvěma prsty obrázek přiblížíš, dvojklepnutím vrátíš.',
                          style: const TextStyle(fontSize: 13)),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        TextButton(
                            onPressed: () => m.dismissHoldHint(forever: true),
                            child: const Text('Už neukazovat')),
                        TextButton(onPressed: m.dismissHoldHint, child: const Text('OK')),
                      ]),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        ),
        ),
      );
    });
  }

  Widget _divider() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (d) {
        final now = min(_panelH, _panelMax);
        setState(() => _panelH = (now - d.delta.dy).clamp(min(140.0, _panelMax), _panelMax).toDouble());
      },
      child: SizedBox(
        height: 22,
        child: Center(
          child: Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(color: St.t30, borderRadius: BorderRadius.circular(3)),
          ),
        ),
      ),
    );
  }

  /// Zalozky podle nastroje. Ovladani je vsude stejne, lisi se nabidka.
  List<(String, Widget)> _tabs() {
    switch (m.p.tool) {
      case 0:
        return [
          ('BARVY', PaletteTab(m)),
          ('STYL', StyleTab(m)),
          ('ÚPRAVA', AdjustTab(m)),
          ('OŘEZ', CropTab(m)),
          ('EFEKTY', FxTab(m)),
          ('GLITCH', FxTab(m, kind: 'glitch')),
          ('VRSTVY', SceneTab(m)),
          ('ANIMACE', AnimTab(m)),
          ('PRESETY', PresetTab(m)),
        ];
      case 1:
        return [
          ('EDITS', EditsTab(m)),
          ('FILTRY', LookTab(m)),
          ('ÚPRAVY', FilmAdjustTab(m)),
          ('EFEKTY', FxTab(m, kind: 'film')),
          ('TEXTURY', FxTab(m, kind: 'texture')),
          ('TEXT', SceneTab(m)),
          ('OŘEZ', CropTab(m)),
          ('MOJE', PresetTab(m)),
        ];
      default:
        return [
          ('FILTRY', LookTab(m)),
          ('ÚPRAVY', FilmAdjustTab(m)),
          ('EFEKTY', FxTab(m, kind: 'film')),
          ('TEXTURY', FxTab(m, kind: 'texture')),
          ('VRSTVY', SceneTab(m)),
          ('OŘEZ', CropTab(m)),
          ('MOJE', PresetTab(m)),
        ];
    }
  }

  Widget _panel(double height) {
    final tabs = _tabs();
    final labelUp = TextStyle(
        fontFamily: St.font, fontWeight: St.tabWeight, letterSpacing: 0.2, fontSize: 10.5);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: St.panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(St.radius)),
        border: St.light ? Border(top: BorderSide(color: St.text, width: 1)) : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTabController(
        key: ValueKey('tabs_${m.p.tool}'),
        length: tabs.length,
        child: Column(children: [
          // vsechny zalozky jsou videt najednou, zadna neni schovana vpravo
          Padding(
            padding: EdgeInsets.fromLTRB(5, St.boxedTabs ? 7 : 3, 5, 0),
            child: TabBar(
              dividerColor: Colors.transparent,
              labelColor: St.boxedTabs ? St.onAccent : St.accent,
              unselectedLabelColor: St.boxedTabs ? St.text : St.t60,
              labelStyle: labelUp,
              unselectedLabelStyle: labelUp.copyWith(
                  fontWeight: St.pixel ? FontWeight.w700 : St.tabWeight),
              labelPadding: EdgeInsets.zero,
              indicatorPadding: EdgeInsets.all(St.boxedTabs ? 1.5 : 0),
              indicator: St.boxedTabs
                  // GRAIN: vybrana zalozka jako limetkovy stitek v cernem ramecku
                  ? BoxDecoration(color: St.accent, border: Border.all(color: St.text, width: 1))
                  : UnderlineTabIndicator(
                      borderSide: BorderSide(color: St.accent, width: St.pixel ? 3 : 2),
                      borderRadius: St.pixel ? BorderRadius.zero : BorderRadius.circular(2),
                    ),
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: [
                for (final t in tabs)
                  Tab(
                    key: ValueKey('tab_${t.$1}'),
                    height: 46,
                    child: Container(
                      margin: EdgeInsets.all(St.boxedTabs ? 1.5 : 0),
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: St.boxedTabs ? BoxDecoration(border: Border.all(color: St.text, width: 1)) : null,
                      alignment: Alignment.center,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(_railIcons[t.$1] ?? Icons.circle_outlined, size: 19),
                        const SizedBox(height: 2),
                        SizedBox(height: 14, child: FittedBox(fit: BoxFit.scaleDown, child: Text(t.$1, maxLines: 1))),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: TabBarView(children: [for (final t in tabs) t.$2])),
        ]),
        ),
      ),
    );
  }
}

/// Zeleny ram vybrane vrstvy s rohovymi ctverecky, otoceny stejne jako vrstva.
class _LayerBoxPainter extends CustomPainter {
  final Rect img;
  final SceneLayer l;
  final double aspect;
  final double zoom;
  _LayerBoxPainter(this.img, this.l, this.aspect, this.zoom);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(img.left + l.x * img.width, img.top + l.y * img.height);
    final w = l.scale * img.width;
    final h = w * aspect;
    final px = 2 / zoom;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(l.rotation * pi / 180);
    final r = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = px
          ..color = St.accent);
    final k = 8 / zoom;
    final fill = Paint()..color = St.accent;
    for (final p in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      canvas.drawRect(Rect.fromCenter(center: p, width: k, height: k), fill);
    }
    if (deskUi) {
      // kolecko na otaceni nad vrstvou
      final o = Offset(0, -h / 2 - kKnob / zoom);
      canvas.drawLine(r.topCenter, o, Paint()..strokeWidth = px..color = St.accent);
      canvas.drawCircle(o, 6 / zoom, fill);
      canvas.drawCircle(o, 6 / zoom, Paint()..style = PaintingStyle.stroke..strokeWidth = px..color = St.onAccent);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LayerBoxPainter old) => true;
}

/// Oreze obrazek zprava: zustane levy podil (porovnani pred a po).
class _LeftClip extends CustomClipper<Rect> {
  final double fraction;
  _LeftClip(this.fraction);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClip old) => old.fraction != fraction;
}

/// Vodítka na stred obrazku pri tahani vrstvy.
class _GuidePainter extends CustomPainter {
  final Rect img;
  final bool vx;
  final bool vy;
  final double zoom;
  _GuidePainter(this.img, this.vx, this.vy, this.zoom);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = St.accent
      ..strokeWidth = 1.5 / zoom;
    if (vx) canvas.drawLine(Offset(img.center.dx, img.top), Offset(img.center.dx, img.bottom), p);
    if (vy) canvas.drawLine(Offset(img.left, img.center.dy), Offset(img.right, img.center.dy), p);
  }

  @override
  bool shouldRepaint(_GuidePainter old) => true;
}

Future<void> copyAllEdits(BuildContext context, EditorModel m) async {
  await m.copyEdits();
  if (context.mounted) showToast(context, 'Úpravy jsou zkopírované. Otevři další fotku a dej Vložit.');
}

void pasteAllEdits(BuildContext context, EditorModel m) {
  if (m.pasteEdits()) showToast(context, 'Úpravy jsou vložené');
}

/// Seznam pouzitych uprav: kazdou jde odebrat, nebo vsechny najednou.
Future<void> showEditStack(BuildContext context, EditorModel m) {
  return showSheet<void>(context,
      builder: (ctx, _) => SizedBox(height: MediaQuery.of(ctx).size.height * 0.55, child: EditStack(m)));
}

/// Vsechny pouzite upravy, kazda jde samostatne odebrat.
class EditStack extends StatelessWidget {
  final EditorModel m;
  const EditStack(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
        listenable: m,
        builder: (ctx, _) {
          final items = m.appliedEdits();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
              child: Row(children: [
                Expanded(
                  child: Text('Seznam úprav',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: St.text, fontFamily: St.font)),
                ),
                if (items.isNotEmpty)
                  TextButton.icon(
                    onPressed: m.removeAllEdits,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Odebrat vše'),
                  ),
              ]),
            ),
            // vsechny upravy najednou na dalsi fotku
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                OutlinedButton.icon(
                  key: const ValueKey('copy_edits'),
                  onPressed: m.hasSource && items.isNotEmpty ? () => copyAllEdits(context, m) : null,
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: const Text('Kopírovat vše'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('paste_edits'),
                  onPressed: m.hasSource && m.hasCopied ? () => pasteAllEdits(context, m) : null,
                  icon: const Icon(Icons.content_paste_go, size: 18),
                  label: const Text('Vložit'),
                ),
              ]),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text('Zatím žádné úpravy', style: TextStyle(color: St.t54)))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                      children: [
                        for (final it in items)
                          ListTile(
                            dense: true,
                            title: Text(it.$1, style: TextStyle(color: St.text, fontFamily: St.font)),
                            trailing: IconButton(
                              tooltip: tr('Odebrat'),
                              icon: Icon(Icons.close, color: St.t54),
                              onPressed: it.$2,
                            ),
                          ),
                      ],
                    ),
            ),
          ]);
        },
      );
  }
}

