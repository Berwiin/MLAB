// Verze 1.1: uvodni obrazovka, pripinani, vyber, plovouci nastaveni, slozky efektu, masky, kopirovani uprav.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dithr/engine/frame.dart';
import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/mask.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:dithr/l10n.dart';
import 'package:dithr/media/media.dart';
import 'package:dithr/ui/applied_fx.dart';
import 'package:dithr/ui/camera_guides.dart' show GridPainter;
import 'package:dithr/ui/desk.dart';
import 'package:dithr/ui/editor_page.dart';
import 'package:dithr/ui/fx_icons.dart';
import 'package:dithr/ui/home_page.dart';
import 'package:dithr/ui/lang.dart' show LangScope;
import 'package:dithr/ui/model.dart';
import 'package:dithr/ui/style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'side.dart';

class _Paths extends PathProviderPlatform {
  final String root;
  _Paths(this.root);
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
  @override
  Future<String?> getTemporaryPath() async => root;
}

final _shot = GlobalKey();

void main() {
  late Directory data;
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    final dir = '$root/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        final b = File('$dir/$f');
        if (b.existsSync()) l.addFont(Future.value(ByteData.sublistView(b.readAsBytesSync())));
      }
      await l.load();
    }

    for (final f in ['Roboto', 'FlutterTest', 'Avenir Next', 'Helvetica Neue']) {
      await load(f, ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf', 'Roboto-Light.ttf']);
    }
    await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
    PathProviderPlatform.instance = _Paths(Directory.systemTemp.createTempSync('mlab').path);
    data = await EditorModel.dataDir();
  });
  tearDown(() {
    lang = 'cs';
    deskOverride = null;
  });

  Uint8List car(int w, int h) =>
      img.encodeJpg(img.copyResizeCropSquare(img.decodeJpg(File('showcase/photos/car.jpg').readAsBytesSync())!, size: w)
          .let((i) => h == w ? i : img.copyCrop(i, x: 0, y: (w - h) ~/ 2, width: w, height: h)));

  void history(int n) {
    final root = Directory('${data.path}/history');
    if (root.existsSync()) root.deleteSync(recursive: true);
    for (final f in ['mlab_pins.json', 'mlab_copied.json', 'dithr_prefs.json']) {
      final x = File('${data.path}/$f');
      if (x.existsSync()) x.deleteSync();
    }
    final im = img.decodeJpg(car(240, 240))!;
    for (var i = 0; i < n; i++) {
      final d = Directory('${root.path}/${1700000000000 + i}')..createSync(recursive: true);
      File('${d.path}/source.jpg').writeAsBytesSync(img.encodeJpg(im));
      File('${d.path}/thumb.png').writeAsBytesSync(img.encodePng(img.adjustColor(im.clone(), hue: i * 25)));
      File('${d.path}/params.json').writeAsStringSync(jsonEncode(Params(tool: i % 4).toJson()));
    }
  }

  void size(WidgetTester t, Size s) {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> shot(WidgetTester t, String name) => t.runAsync(() async {
        final b = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final d = await (await b.toImage()).toByteData(format: ui.ImageByteFormat.png);
        (File('out/$name.png')..parent.createSync(recursive: true)).writeAsBytesSync(d!.buffer.asUint8List());
      });

  Future<void> run(WidgetTester t, int ms) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// Nacitani historie je hodne malych kroku na disku.
  Future<void> until(WidgetTester t, bool Function() ok) async {
    for (var i = 0; i < 1500 && !ok(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 1));
    }
    await run(t, 400);
  }

  bool ready() => find.byKey(const ValueKey('photos')).evaluate().isNotEmpty;

  Widget app(Widget home) => RepaintBoundary(
      key: _shot, child: LangScope(child: MaterialApp(debugShowCheckedModeBanner: false, theme: St.theme(), home: home)));

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await run(t, 200);
    await t.pump(const Duration(seconds: 6));
  }

  testWidgets('telefon: hlavicka stoji, hybe se jen s fotkami a jen kdyz se nevejdou', (t) async {
    deskOverride = false;
    size(t, const Size(430, 932));
    history(5);
    await t.pumpWidget(app(const HomePage()));
    await until(t, ready);
    Offset top(String s) => t.getTopLeft(find.text(s).first);
    double offset() => t.state<ScrollableState>(
        find.descendant(of: find.byKey(const ValueKey('photos')), matching: find.byType(Scrollable)).first).position.pixels;
    final logo = top('MLAB');
    await t.drag(find.byKey(const ValueKey('photos')), const Offset(0, -300));
    await run(t, 200);
    expect(offset(), 0, reason: 'vse je videt, neni proc hybat');
    await close(t);

    history(40);
    await t.pumpWidget(app(const HomePage()));
    await until(t, ready);
    await shot(t, 'domu_1');
    await t.drag(find.byKey(const ValueKey('photos')), const Offset(0, -300));
    await run(t, 200);
    expect(offset(), greaterThan(100));
    expect(top('MLAB'), logo);
    expect(sideways(t), isEmpty);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('telefon: pripnout, vybrat vic, hromadne smazat, jazyk', (t) async {
    deskOverride = false;
    size(t, const Size(430, 932));
    history(12);
    await t.pumpWidget(app(const HomePage()));
    await until(t, ready);
    final tiles = find.descendant(of: find.byKey(const ValueKey('photos')), matching: find.byType(Image));
    final n = tiles.evaluate().length;
    await t.longPress(tiles.at(4));
    await run(t, 400);
    await shot(t, 'domu_2_podrzeni');
    await t.tap(find.text('Připnout nahoru'));
    await run(t, 400);
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
    // vyber: tri fotky pryc
    await t.tap(find.text('Vybrat'));
    await run(t, 200);
    for (final i in [1, 2, 3]) {
      await t.tap(tiles.at(i));
      await run(t, 60);
    }
    expect(find.text('3'), findsOneWidget);
    await shot(t, 'domu_3_vyber');
    await t.tap(find.text('Smazat'));
    await run(t, 300);
    await t.tap(find.text('Smazat').last);
    await run(t, 500);
    await until(t, () => Directory('${data.path}/history').listSync().length == 9);
    expect(Directory('${data.path}/history').listSync().length, 9);
    expect(tiles.evaluate().length, n - 3 < 9 ? greaterThanOrEqualTo(n - 3) : 9);
    // nejvys sest pripnutych
    await t.tap(find.text('Vše').last);
    await run(t, 100);
    await t.tap(find.text('Připnout'));
    await run(t, 300);
    expect(find.byIcon(Icons.push_pin), findsNWidgets(6));
    expect((jsonDecode(File('${data.path}/mlab_pins.json').readAsStringSync()) as List).length, 6);
    await t.tap(find.text('Hotovo').last);
    await run(t, 300);
    // jazyky
    await t.tap(find.byKey(const ValueKey('lang')));
    await run(t, 400);
    await shot(t, 'domu_4_jazyky');
    expect(find.byType(ListTile), findsNWidgets(8));
    await t.tap(find.byKey(const ValueKey('lang_de')));
    await run(t, 400);
    expect(lang, 'de');
    await shot(t, 'domu_5_nemecky');
    expect(t.takeException(), isNull);
    await close(t);
  });

  for (final l in kLangs) {
    testWidgets('vejde se text: ${l.$3}', (t) async {
      lang = l.$1;
      for (final desk in [false, true]) {
        deskOverride = desk;
        size(t, desk ? const Size(980, 640) : const Size(360, 640));
        history(3);
        await t.pumpWidget(app(const HomePage()));
        await run(t, 400);
        expect(t.takeException(), isNull, reason: 'domu');
        await t.pumpWidget(const SizedBox());
        late EditorModel m;
        await t.runAsync(() async {
          m = EditorModel()..activeTool = 0;
          await m.loadImage(car(500, 400));
          m.showHoldHint = false;
        });
        St.apply(0);
        await t.pumpWidget(app(EditorPage(m)));
        await run(t, 300);
        expect(t.takeException(), isNull, reason: 'editor');
        m.change((x) => x.fx = [FxItem('track'), FxItem('trace'), FxItem('slices')], instant: true);
        if (desk) {
          for (final i in [1, 2, 3, 4, 7, 8]) {
            await t.tap(find.byKey(ValueKey('rail_$i')));
            await run(t, 150);
            expect(t.takeException(), isNull, reason: 'nastroj $i');
          }
        } else {
          for (var i = 1; i < 9; i++) {
            DefaultTabController.of(t.element(find.byType(TabBarView))).animateTo(i);
            await run(t, 400);
            expect(t.takeException(), isNull, reason: 'zalozka $i');
            expect(sideways(t), isEmpty, reason: 'zalozka $i');
          }
        }
        await close(t);
        await t.runAsync(() async => m.dispose());
        await t.pump(const Duration(seconds: 3));
      }
    });
  }

  testWidgets('telefon: vsechny zalozky a volby jsou videt', (t) async {
    deskOverride = false;
    for (final (w, h) in [(360.0, 640.0), (430.0, 932.0)]) {
      size(t, Size(w, h));
      for (var tool = 0; tool < 4; tool++) {
        late EditorModel m;
        await t.runAsync(() async {
          m = EditorModel()..activeTool = tool;
          await m.loadImage(car(700, 500));
          m.showHoldHint = false;
        });
        St.apply(tool);
        await t.pumpWidget(app(EditorPage(m)));
        await run(t, 700);
        final n = tabCount(t);
        for (var i = 0; i < n; i++) {
          DefaultTabController.of(t.element(find.byType(TabBarView))).animateTo(i);
          await run(t, 500);
          expect(t.takeException(), isNull, reason: 'nastroj $tool zalozka $i');
          expect(sideways(t), isEmpty, reason: 'nastroj $tool zalozka $i');
          final (px, what) = smallestText(t);
          expect(px, greaterThan(6.5), reason: what);
          if (w > 400 && (i < 2 || tool == 0 && i == 3)) await shot(t, 'tel_${tool}_$i');
        }
        if (w < 400) await shot(t, 'tel_maly_$tool');
        await close(t);
        await t.runAsync(() async => m.dispose());
        await t.pump(const Duration(seconds: 3));
      }
    }
  });

  testWidgets('pocitac: zapnuti ukaze nastaveni, okno, slozka, masky, orez a kopirovani', (t) async {
    deskOverride = true;
    size(t, const Size(1360, 840));
    history(0);
    late EditorModel m;
    await t.runAsync(() async {
      m = EditorModel()..activeTool = 0;
      await m.loadImage(car(900, 700));
    });
    St.apply(0);
    await t.pumpWidget(app(EditorPage(m)));
    await run(t, 600);
    await t.tap(find.byKey(const ValueKey('rail_4')));
    await run(t, 300);
    // zapnuti prepinacem rovnou otevre nastaveni vpravo
    await t.tap(find.byType(Switch).first);
    await run(t, 400);
    expect(m.p.fx.length, 1);
    expect(find.byKey(const ValueKey('undock')), findsOneWidget);
    // odepnout do okna a posunout
    await t.tap(find.byKey(const ValueKey('undock')));
    await run(t, 400);
    expect(find.byKey(const ValueKey('undock')), findsNothing);
    final bar = find.byKey(const ValueKey('float_bar'));
    final from = t.getTopLeft(bar);
    await t.drag(bar, const Offset(-420, 160));
    await run(t, 200);
    expect(t.getTopLeft(bar).dx, lessThan(from.dx - 300));
    expect(t.takeException(), isNull);

    await shot(t, 'pc_0_okno');
    await t.tap(find.descendant(of: bar, matching: find.byIcon(Icons.close)));
    await run(t, 200);
    expect(bar, findsNothing);

    // vic stejnych efektu je slozka, masky maji bezici carky
    Uint8List blob(double x, double y, double r) {
      final p = Uint8List(kMaskRes * kMaskRes);
      paintMask(p, x, y, r, hardness: 0.9);
      return p;
    }

    m.change((x) => x.fx = [
          FxItem('slices'),
          FxItem('glow'),
          FxItem('slices', mask: Mask(paint: blob(0.35, 0.55, 26))),
          FxItem('slices', on: false),
          FxItem('slices', mask: Mask(paint: blob(0.75, 0.4, 18))),
          FxItem('vignette'),
          FxItem('kaleido', opacity: 0.2),
          FxItem('track'),
        ], instant: true);
    await run(t, 700);
    await shot(t, 'pc_1_slova');
    await t.tap(find.byKey(const ValueKey('fx_slices')));
    await run(t, 700);
    expect(m.maskHints.value.length, 2);
    expect(find.byType(MaskAnts), findsOneWidget);
    await shot(t, 'pc_2_slozka');
    await t.tap(find.byKey(const ValueKey('fx_slices')));
    await t.tap(find.byKey(const ValueKey('fx_mode')));
    await run(t, 300);
    expect(m.fxIcons, isTrue);
    expect(m.maskHints.value, isEmpty);
    await shot(t, 'pc_3_ikony');

    // stojici efekt nema rychlost, hybajici ano
    m.change((x) => x.fx = [FxItem('wave')], instant: true);
    await run(t, 300);
    await t.tap(find.byKey(const ValueKey('fx_wave')));
    await run(t, 400);
    expect(find.text('Rychlost'), findsNothing);
    m.change((x) => x.fx[0]
      ..move = true
      ..moveSet = true, instant: true);
    await run(t, 400);
    expect(find.text('Rychlost'), findsWidgets);

    // orez: mrizka a vraceni uhlu
    Finder grid() => find.byWidgetPredicate((w) => w is CustomPaint && w.painter is GridPainter);
    expect(grid(), findsNothing);
    await t.tap(find.byKey(const ValueKey('rail_3')));
    await run(t, 300);
    m.change((x) => x.straighten = 4, instant: true);
    await run(t, 500);
    expect(grid(), findsNWidgets(15)); // 14 nahledu v panelu a jedna pres obraz
    await shot(t, 'pc_4_orez');
    await t.tap(find.byKey(const ValueKey('angle_reset')));
    await run(t, 200);
    expect(m.p.straighten, 0);
    await t.tap(find.byKey(const ValueKey('rail_4')));
    await run(t, 300);
    expect(grid(), findsNothing);

    // kopirovani vseho do dalsi fotky
    m.change((x) => x
      ..contrast = 0.4
      ..fx = [FxItem('trace', params: {'variant': 2, 'amount': 0.8, 'paper': 0.5, 'spots': 0.1})], instant: true);
    m.addTextLayer();
    await t.runAsync(m.copyEdits);
    await t.runAsync(() => m.loadImage(car(600, 600)));
    await run(t, 300);
    expect(m.p.fx, isEmpty);
    expect(m.pasteEdits(), isTrue);
    await run(t, 500);
    expect(m.p.contrast, 0.4);
    expect(m.p.fx.single.id, 'trace');
    expect(m.p.fx.single.params['variant'], 2);
    expect(m.p.scene.single.type, 1);
    m.undo();
    expect(m.p.fx, isEmpty);
    expect(t.takeException(), isNull);
    await close(t);
    await t.runAsync(() async => m.dispose());
    await t.pump(const Duration(seconds: 3));
  });

  test('kazdy efekt ma vlastni ikonu', () {
    for (final d in kFx) {
      expect(kFxIcons.containsKey(d.id), isTrue, reason: d.id);
    }
    expect(kFxIcons.values.toSet().length, kFxIcons.length);
    expect(kAnimIcons.length, kAnimModes.length);
  });

  test('obrys masky: kruh je jedna uzavrena cara', () {
    final p = Uint8List(kMaskRes * kMaskRes);
    paintMask(p, 0.5, 0.5, 30, hardness: 0.95);
    final f = Frame.blank(200, 200);
    final a = maskAlpha(Mask(paint: p), f);
    for (var i = 0; i < a.length; i++) {
      f.rgba[i * 4] = (a[i] * 255).round();
    }
    final l = maskOutline(f);
    expect(l.length, 1);
    for (var i = 0; i < l.first.length; i += 2) {
      final dx = l.first[i] - 0.5, dy = l.first[i + 1] - 0.5;
      expect(dx * dx + dy * dy, closeTo(0.055, 0.02));
    }
  });

  test('ukazka novych efektu', () {
    final src = decodeToFrame(DecodeJob(File('showcase/photos/car.jpg').readAsBytesSync(), 900));
    final city = decodeToFrame(DecodeJob(File('showcase/photos/city.jpg').readAsBytesSync(), 900));
    final list = [
      for (var v = 0; v < 4; v++) (src, fxWith('trace', {'variant': v * 1.0, 'amount': 0.35 + v * 0.15})),
      (city, fxWith('trace', {})),
      (src, fxWith('track', {})),
      (city, fxWith('track', {'variant': 2, 'count': 30, 'color': 1, 'shape': 1})),
      (src, fxWith('track', {'variant': 1, 'color': 2, 'shape': 2, 'invert': 1})),
    ];
    final out = img.Image(width: 900 * 4, height: 600 * 2);
    for (var i = 0; i < list.length; i++) {
      final (f, fx) = list[i];
      final sw = Stopwatch()..start();
      final r = renderFrame(RenderJob(f.rgba, f.w, f.h, Params(tool: 3, pixelSize: 1)..fx = [fx], 900));
      // ignore: avoid_print
      print('${fx.id} $i: ${sw.elapsedMilliseconds} ms');
      img.compositeImage(out, img.Image.fromBytes(width: r.w, height: r.h, bytes: r.rgba.buffer, numChannels: 4),
          dstX: i % 4 * 900, dstY: i ~/ 4 * 600);
    }
    (File('out/efekty_nove.jpg')..parent.createSync(recursive: true)).writeAsBytesSync(img.encodeJpg(out, quality: 85));
  });
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
