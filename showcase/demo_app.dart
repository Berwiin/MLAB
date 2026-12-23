// Ukazkova prochazka aplikaci pro README. Bezi v opravdovem MLABu na Windows:
// kresleny kurzor posila skutecne udalosti mysi a kazdy krok se fotografuje.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/looks.dart';
import 'package:dithr/engine/palettes.dart';
import 'package:dithr/engine/algos.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:dithr/media/media.dart';
import 'package:dithr/ui/desk.dart';
import 'package:dithr/ui/editor_page.dart';
import 'package:dithr/ui/home_page.dart';
import 'package:dithr/ui/lang.dart' show Lang, LangScope;
import 'package:dithr/ui/model.dart';
import 'package:dithr/ui/style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

final _shot = GlobalKey();
final _nav = GlobalKey<NavigatorState>();
final _size = ValueNotifier<Size>(const Size(1440, 860));
final _cursor = ValueNotifier<Offset?>(null);
final _down = ValueNotifier<bool>(false);
final log = <String>[];
late Directory outDir;
Offset pos = const Offset(720, 430);
String scene = '';
int n = 0;

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) => log.add('chyba: ${d.exceptionAsString().split('\n').first}');
    await Lang.load();
    runApp(LangScope(
      child: ValueListenableBuilder<Size>(
        valueListenable: _size,
        builder: (context, s, _) => Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: FittedBox(
              child: SizedBox(
                width: s.width,
                height: s.height,
                child: RepaintBoundary(
                  key: _shot,
                  child: MediaQuery(
                    data: MediaQueryData(size: s, devicePixelRatio: 1),
                    child: Stack(children: [
                      ValueListenableBuilder<int>(
                        valueListenable: themeTick,
                        builder: (_, __, ___) => MaterialApp(
                          navigatorKey: _nav,
                          debugShowCheckedModeBanner: false,
                          theme: St.theme(),
                          home: HomePage(key: ValueKey(s)),
                        ),
                      ),
                      IgnorePointer(
                        child: AnimatedBuilder(
                          animation: Listenable.merge([_cursor, _down]),
                          builder: (_, __) => CustomPaint(size: s, painter: _CursorPainter(_cursor.value, _down.value)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    try {
      await _run();
    } catch (e, s) {
      log.add('KONEC: $e\n$s');
    }
    await File('${outDir.path}/report.json').writeAsString(jsonEncode({
      'os': 'windows', 'version': '', 'mode': 'release', 'done': true, 'errors': log, 'steps': <Object>[],
    }).replaceAll('"done": true', '"done":true'));
    await wait(500);
    exit(0);
  }, (e, s) => log.add('zona: $e'));
}

class _CursorPainter extends CustomPainter {
  final Offset? p;
  final bool down;
  _CursorPainter(this.p, this.down);

  @override
  void paint(Canvas c, Size s) {
    final o = p;
    if (o == null) return;
    if (down) {
      c.drawCircle(o, 17, Paint()..color = const Color(0x55FFFFFF));
      c.drawCircle(o, 17, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xCCFFFFFF));
    }
    final a = Path()
      ..moveTo(o.dx, o.dy)
      ..relativeLineTo(0, 22)
      ..relativeLineTo(5.2, -4.6)
      ..relativeLineTo(3.6, 8.2)
      ..relativeLineTo(3.8, -1.7)
      ..relativeLineTo(-3.6, -8)
      ..relativeLineTo(7, -.5)
      ..close();
    c.drawShadow(a, Colors.black, 4, false);
    c.drawPath(a, Paint()..color = Colors.white);
    c.drawPath(a, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..strokeJoin = StrokeJoin.round..color = Colors.black);
  }

  @override
  bool shouldRepaint(_CursorPainter o) => true;
}

Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

/// Ulozi snimek. [hold] rika, kolikrat se pri skladani zopakuje.
Future<void> snap({int hold = 1, String? name}) async {
  await WidgetsBinding.instance.endOfFrame;
  final b = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final im = await b.toImage(pixelRatio: name == null ? 1 : (_size.value.width < 600 ? 2 : 1.25));
  final d = await im.toByteData(format: ui.ImageByteFormat.png);
  im.dispose();
  final f = name ?? '${scene}_${(n++).toString().padLeft(4, '0')}_$hold';
  await File('${outDir.path}/$f.png').writeAsBytes(d!.buffer.asUint8List());
}

Offset _global(Offset p) => (_shot.currentContext!.findRenderObject()! as RenderBox).localToGlobal(p);

void _send(PointerEvent e) => GestureBinding.instance.handlePointerEvent(e);

int _ptr = 100;

Future<void> move(Offset to, {int steps = 9}) async {
  final from = pos;
  for (var i = 1; i <= steps; i++) {
    final t = Curves.easeInOut.transform(i / steps);
    pos = Offset.lerp(from, to, t)!;
    _cursor.value = pos;
    _send(PointerHoverEvent(position: _global(pos), kind: PointerDeviceKind.mouse));
    await snap();
  }
}

Future<void> click(Offset at, {int steps = 9}) async {
  await move(at, steps: steps);
  final id = ++_ptr;
  _down.value = true;
  _send(PointerDownEvent(pointer: id, position: _global(at), kind: PointerDeviceKind.mouse, buttons: kPrimaryButton));
  await wait(40);
  await snap();
  _send(PointerUpEvent(pointer: id, position: _global(at), kind: PointerDeviceKind.mouse));
  await wait(40);
  await snap();
  _down.value = false;
}

Future<void> drag(Offset a, Offset b, {int steps = 14, int settleMs = 60}) async {
  await move(a);
  final id = ++_ptr;
  _down.value = true;
  _send(PointerDownEvent(pointer: id, position: _global(a), kind: PointerDeviceKind.mouse, buttons: kPrimaryButton));
  var last = a;
  for (var i = 1; i <= steps; i++) {
    final p = Offset.lerp(a, b, Curves.easeInOut.transform(i / steps))!;
    _send(PointerMoveEvent(
        pointer: id, position: _global(p), delta: _global(p) - _global(last), kind: PointerDeviceKind.mouse, buttons: kPrimaryButton));
    last = p;
    pos = p;
    _cursor.value = p;
    await wait(settleMs);
    await snap();
  }
  _send(PointerUpEvent(pointer: id, position: _global(b), kind: PointerDeviceKind.mouse));
  _down.value = false;
}

Future<void> wheel(double dy, {int steps = 8}) async {
  for (var i = 0; i < steps; i++) {
    _send(PointerScrollEvent(position: _global(pos), scrollDelta: Offset(0, dy / steps)));
    await wait(30);
    await snap();
  }
}

/// Stred viditelneho prvku podle textu, klice nebo typu.
Offset find(bool Function(Widget w) test, {int index = 0, Offset align = const Offset(.5, .5)}) {
  final hits = <Rect>[];
  final root = _shot.currentContext!.findRenderObject()! as RenderBox;
  void walk(Element e) {
    if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
    if (test(e.widget)) {
      final r = e.findRenderObject();
      if (r is RenderBox && r.hasSize && r.attached) {
        final a = root.globalToLocal(r.localToGlobal(Offset.zero)), b = root.globalToLocal(r.localToGlobal(r.size.bottomRight(Offset.zero)));
        final rect = Rect.fromPoints(a, b);
        if ((Offset.zero & _size.value).contains(rect.center)) hits.add(rect);
      }
    }
    e.visitChildren(walk);
  }

  _shot.currentContext!.visitChildElements(walk);
  if (index >= hits.length) throw Exception('nenasel jsem prvek ($index z ${hits.length})');
  final r = hits[index];
  return Offset(r.left + r.width * align.dx, r.top + r.height * align.dy);
}

Offset text(String s, {int index = 0}) => find((w) => w is RichText && w.text.toPlainText() == s, index: index);
Offset key(String k) => find((w) => w.key == ValueKey(k));
Offset icon(IconData i, {int index = 0}) => find((w) => w is Icon && w.icon == i, index: index);

Future<Uint8List> photo(String s) async => (await rootBundle.load('showcase/photos/$s.jpg')).buffer.asUint8List();

Future<void> settle(EditorModel m, {bool thumbs = false}) async {
  for (var i = 0; i < 600; i++) {
    await wait(50);
    final t = m.p.tool == 0 ? m.paletteThumbs : m.lookThumbs;
    if (!m.busy && m.previewImage != null && (!thumbs || t != null)) break;
  }
  await wait(250);
}

Future<void> open(EditorModel m) async {
  St.apply(m.p.tool);
  themeTick.value++;
  unawaited(_nav.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, __, ___) => EditorPage(m))));
  await wait(700);
}

Future<void> _run() async {
  outDir = Directory('${(await getApplicationSupportDirectory()).path}/selftest');
  if (await outDir.exists()) await outDir.delete(recursive: true);
  await outDir.create(recursive: true);
  await Lang.set(true);
  deskOverride = true;
  await wait(1200);
  final m = EditorModel();
  Future<void> part(String name, Future<void> Function() f) async {
    scene = name;
    n = 0;
    try {
      await f();
    } catch (e, s) {
      log.add('$name: $e ${s.toString().split('\n').take(3).join(' | ')}');
      await snap(name: 'chyba_$name');
    }
    _down.value = false;
  }

  // ----- 1. uprava fotky -----
  await part('edit', () async {
    m.activeTool = 0;
    await m.loadImage(await photo('city'));
    await open(m);
    await settle(m, thumbs: true);
    _cursor.value = pos;
    await snap(hold: 10);
    await move(const Offset(270, 520));
    await wheel(620);
    await click(text('Vaporwave'));
    await settle(m);
    await snap(hold: 9);
    // glitch, posun pruhu a jeho smer
    await click(key('rail_5'));
    await settle(m);
    await snap(hold: 4);
    await click(text('Strip shift'));
    await settle(m);
    await snap(hold: 8);
    // vetsi posun: tazeni posuvniku
    final sl = find((w) => w is Slider, index: 2, align: const Offset(.37, .5));
    await drag(sl, sl + const Offset(125, 0), steps: 8, settleMs: 260);
    await settle(m);
    await snap(hold: 6);
    for (final i in [Icons.arrow_downward, Icons.south_east]) {
      await click(icon(i));
      await settle(m);
      await snap(hold: 8);
    }
    // kolecko smeru dokola
    final dial = find((w) => w is Semantics && w.properties.label == 'Effect rotation');
    for (var i = 0; i <= 14; i++) {
      final a = pi / 4 + i * pi / 9;
      final p = dial + Offset(cos(a), sin(a)) * 26;
      if (i == 0) {
        await move(p);
        _down.value = true;
        _send(PointerDownEvent(pointer: ++_ptr, position: _global(p), kind: PointerDeviceKind.mouse, buttons: kPrimaryButton));
      } else {
        _send(PointerMoveEvent(pointer: _ptr, position: _global(p), delta: _global(p) - _global(pos), kind: PointerDeviceKind.mouse, buttons: kPrimaryButton));
      }
      pos = p;
      _cursor.value = p;
      await settle(m);
      await snap(hold: 2);
    }
    _send(PointerUpEvent(pointer: _ptr, position: _global(pos), kind: PointerDeviceKind.mouse));
    _down.value = false;
    await snap(hold: 6);
    // porovnani s puvodni fotkou
    await click(icon(Icons.compare));
    await wait(900);
    await snap(hold: 4);
    final h = icon(Icons.compare_arrows);
    await drag(h, h + const Offset(-210, 0));
    await drag(h + const Offset(-210, 0), h + const Offset(190, 0), steps: 18);
    await snap(hold: 5);
    await click(icon(Icons.compare));
    await snap(hold: 4);
    await click(text('Export'));
    await wait(400);
    await snap(hold: 14);
    _nav.currentState!.pop();
  });
  _nav.currentState!.popUntil((r) => r.isFirst);
  _cursor.value = null;

  // ----- 2. strih videa -----
  await part('video', () async {
    m.activeTool = 0;
    final f = File('${(await tempDir()).path}/drift.mp4');
    await f.writeAsBytes((await rootBundle.load('showcase/drift.mp4')).buffer.asUint8List(), flush: true);
    await m.loadVideo(f.path);
    m.p = Params(algo: algoIndex('Bayer 4x4'), palette: kPalettes.indexWhere((p) => p.name == 'Sunset'), pixelSize: 4, exposure: .4, contrast: .15)
      ..clips = m.p.clips;
    await m.render();
    await open(m);
    await settle(m, thumbs: true);
    await wait(5000); // filmovy pas
    pos = const Offset(900, 500);
    _cursor.value = pos;
    await snap(hold: 8);
    Future<void> play(int from, int to) async {
      for (var t = from; t <= to; t += 100) {
        await m.scrubTo(t, delayMs: 0);
        await wait(160);
        await settle(m);
        await snap();
      }
    }

    await play(0, 1400);
    await click(icon(Icons.content_cut_rounded));
    await wait(300);
    await snap(hold: 6);
    await play(1400, 2700);
    await click(icon(Icons.content_cut_rounded));
    await wait(300);
    await snap(hold: 5);
    // prvni klip na konec
    const y = 860 - 34.0;
    await drag(const Offset(210, y), const Offset(1330, y), steps: 16);
    await wait(400);
    await snap(hold: 8);
    await click(icon(Icons.library_add_outlined));
    await wait(400);
    await snap(hold: 6);
    await m.scrubTo(0, delayMs: 0);
    await settle(m);
    await play(0, 1600);
    await snap(hold: 5);
  });
  _nav.currentState!.popUntil((r) => r.isFirst);
  _cursor.value = null;
  await m.closeSource();

  // ----- 3. snimky pocitacove verze -----
  Future<void> still(String name, int tool, String src, void Function(Params p) f, int rail, {int? fx}) => part(name, () async {
        m.activeTool = tool;
        await m.loadImage(await photo(src));
        m.change(f, instant: true);
        await open(m);
        await click(key('rail_$rail'));
        _cursor.value = null;
        await settle(m, thumbs: true);
        await wait(2500);
        if (fx != null) await click(find((w) => w is InputChip, index: fx));
        _cursor.value = null;
        await settle(m);
        await wait(700);
        for (final f in outDir.listSync().whereType<File>()) {
          if (f.path.contains('${name}_0')) f.deleteSync();
        }
        await snap(name: 'desk_$name');
        _nav.currentState!.popUntil((r) => r.isFirst);
        await m.closeSource();
      });
  int look(int t, String s) => looksFor(t).indexWhere((l) => l.name.startsWith(s));
  await still('dithr', 0, 'car', (p) {
    p.palette = kPalettes.indexWhere((x) => x.name == 'Vaporwave');
    p.algo = algoIndex('Bayer 4x4');
    p.pixelSize = 4;
    p.fx = [fxWith('sort', {'amount': .5, 'low': .35, 'dir': 270})];
  }, 5, fx: 0);
  await still('grain', 1, 'balloon', (p) {
    p.look = look(1, 'TRND 03');
    p.fx = [fxWith('fgrain', {'amount': .35, 'size': 2}), fxWith('border', {'variant': 2, 'size': .4, 'fit': 1})];
  }, 0);
  await still('infra', 2, 'valley', (p) => p.look = look(2, 'Infra 01'), 0);
  await still('film', 3, 'city', (p) {
    p.look = look(3, 'Teal');
    p.fx = [fxWith('halation', {'thr': .55}), fxWith('fgrain', {'amount': .2})];
  }, 1);

  await part('home', () async {
    _nav.currentState!.popUntil((r) => r.isFirst);
    await wait(600);
    await snap(name: 'desk_home');
  });

  // ----- 4. telefon -----
  deskOverride = false;
  _size.value = const Size(400, 860);
  St.apply(0);
  themeTick.value++;
  await wait(800);
  await part('phone_home', () async => snap(name: 'phone_home'));
  Future<void> phone(String name, int tool, String src, void Function(Params p) f, int tab) => part(name, () async {
        m.activeTool = tool;
        await m.loadImage(await photo(src));
        m.showHoldHint = false;
        m.change(f, instant: true);
        await open(m);
        DefaultTabController.of(_find<TabBarView>()).animateTo(tab);
        await settle(m, thumbs: true);
        await wait(2500);
        await snap(name: 'phone_$name');
        _nav.currentState!.popUntil((r) => r.isFirst);
        await m.closeSource();
      });
  await phone('dithr', 0, 'balloon', (p) {
    p.palette = kPalettes.indexWhere((x) => x.name == 'Pico 8');
    p.pixelSize = 5;
  }, 0);
  await phone('grain', 1, 'car', (p) {
    p.look = look(1, 'VNTG 03');
    p.fx = [fxWith('fgrain', {'amount': .4, 'size': 2}), fxWith('leak', {'amount': .7, 'position': .08}), fxWith('border', {'variant': 1, 'size': .35})];
  }, 1);
  await phone('infra', 2, 'valley', (p) => p.look = look(2, 'Infra 03'), 0);
  await phone('film', 3, 'city', (p) => p.look = look(3, 'Zlatá'), 1);
}

BuildContext _find<T extends Widget>() {
  Element? f;
  void walk(Element e) {
    if (e.widget is T) f = e;
    e.visitChildren(walk);
  }

  _shot.currentContext!.visitChildElements(walk);
  return f!;
}
