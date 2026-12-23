// Fotak MLAB s nahrazenym fotoaparatem: rozlozeni, anglictina, efekty, prekryv, body, mrizky a foceni.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dithr/l10n.dart';
import 'package:dithr/ui/camera_guides.dart';
import 'package:dithr/ui/camera_page.dart';
import 'package:dithr/ui/desk.dart';
import 'package:dithr/ui/home_page.dart';
import 'package:dithr/ui/model.dart';
import 'package:dithr/ui/style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'ui_test.dart' show czechTexts;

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

/// Dum se strechou, [shift] = o kolik se posunul, jako dalsi snimek hyperlapse.
img.Image house(int w, int h, [double shift = 0]) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    final x = p.x / w - shift, y = p.y / h - shift / 2;
    final roof = 0.34 + (x - 0.5).abs() * 0.7;
    if (y > 0.86) {
      p.setRgb(70, 96, 60);
    } else if (x > 0.16 && x < 0.84 && y > max(roof, 0.34) && y < 0.56) {
      p.setRgb(150 - (y * 200).toInt() % 14, 62, 48);
    } else if (x > 0.24 && x < 0.76 && y >= 0.52) {
      final win = (x * 9 % 1 > 0.35) && (y * 9 % 1 > 0.4);
      win ? p.setRgb(70, 92, 120) : p.setRgb(214, 200, 172);
    } else {
      p.setRgb(110 + (y * 110).toInt(), 160 + (y * 60).toInt(), 225);
    }
  }
  return im;
}

void main() {
  late Directory tmp;
  final calls = <String>[];
  var turn = 0;
  Uint8List? scene; // zivy obraz pro ukazky do README, 600 x 800

  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final dir = '$root/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        final b = File('$dir/$f');
        if (b.existsSync()) l.addFont(Future.value(ByteData.sublistView(b.readAsBytesSync())));
      }
      await l.load();
    }

    const text = ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf', 'Roboto-Light.ttf'];
    for (final f in ['Roboto', 'FlutterTest', 'Avenir Next', 'Helvetica Neue']) {
      await load(f, text);
    }
    await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
  });

  setUp(() async {
    deskOverride = false;
    turn = 0;
    calls.clear();
    tmp = Directory.systemTemp.createTempSync('mlab');
    PathProviderPlatform.instance = _Paths(tmp.path);
    await EditorModel.dataDir();
    // starsi beh si pamatuje jinou slozku: zacit cista
    final d = await EditorModel.dataDir();
    if (!d.existsSync()) d.createSync(recursive: true);
    for (final n in ['camera.json', 'camera_ghost.jpg']) {
      final f = File('${d.path}/$n');
      if (f.existsSync()) f.deleteSync();
    }
    final live = house(360, 480, 0.03).convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
    final msg = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    msg.setMockMethodCallHandler(const MethodChannel('cz.m.live_camera'), (c) async {
      calls.add(c.method);
      switch (c.method) {
        case 'open':
          return {'minZoom': 0.5, 'maxZoom': 15.0, 'flash': true, 'minEv': -3.0, 'maxEv': 3.0, 'hasFront': true};
        case 'grab':
          if (scene != null) return {'w': 600, 'h': 800, 'rgba': Uint8List.fromList(scene!), 'turn': 0, 'roll': 0.3};
          return {'w': 360, 'h': 480, 'rgba': Uint8List.fromList(live), 'turn': turn, 'roll': turn * 90 + 4.0};
        case 'capture':
          File((c.arguments as Map)['path'] as String).writeAsBytesSync(img.encodeJpg(house(900, 1200, 0.03)));
          return null;
      }
      return null;
    });
    msg.setMockMethodCallHandler(const MethodChannel('gal'), (c) async {
      calls.add('gal_${c.method}');
      return c.method == 'putImage' ? null : true;
    });
  });
  tearDown(() {
    langEn = false;
    deskOverride = null;
  });

  Future<void> run(WidgetTester t, int ms) async {
    for (var i = 0; i < ms ~/ 25; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 12)));
      await t.pump(const Duration(milliseconds: 25));
    }
  }

  Future<CameraPageState> open(WidgetTester t, Size s) async {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey<CameraPageState>();
    await t.pumpWidget(RepaintBoundary(
        key: _shot, child: MaterialApp(debugShowCheckedModeBanner: false, theme: St.theme(), home: CameraPage(key: key, onEdit: (_, __, ___) async {}))));
    await run(t, 700);
    return key.currentState!;
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await run(t, 200);
    await t.pump(const Duration(seconds: 6));
  }

  Future<void> shot(WidgetTester t, String name) => t.runAsync(() async {
        final b = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final d = await (await b.toImage()).toByteData(format: ui.ImageByteFormat.png);
        (File('out/$name.png')..parent.createSync(recursive: true)).writeAsBytesSync(d!.buffer.asUint8List());
      });

  for (final e in const {
    'iPhone SE': Size(375, 667),
    'iPhone Pro Max': Size(430, 932),
    'maly Android': Size(360, 640),
    'na sirku': Size(844, 390),
    'tablet': Size(820, 1180),
  }.entries) {
    for (final en in [false, true]) {
      testWidgets('fotak ${e.key} ${en ? 'anglicky' : 'cesky'}', (t) async {
        langEn = en;
        final c = await open(t, e.value);
        expect(c.view.live, isNotNull);
        final left = <String>{};
        for (var i = 0; i < 5; i++) {
          c.edit(() => c.panel = i);
          await run(t, 100);
          if (i < 2) {
            // s vybranym vzhledem a efektem
            c.edit(() {
              c.setup.tool = i == 0 ? 2 : -1;
              c.setup.fx[0] = i == 1 ? cameraFx('mosaic') : null;
            });
            await run(t, 150);
          }
          if (i == 3) {
            c.edit(() => c.setup.points = [const Offset(0.2, 0.3), const Offset(0.97, 0.5)]);
            await run(t, 50);
          }
          expect(t.takeException(), isNull, reason: 'panel $i');
          if (en) left.addAll(czechTexts(t));
        }
        c.setState(() => c.evOpen = true);
        await run(t, 50);
        c.edit(() => c.panel = -1);
        await run(t, 50);
        expect(t.takeException(), isNull);
        expect(left, isEmpty);
        await close(t);
      });
    }
  }

  testWidgets('foceni s efekty, prekryvem, body a mrizkou', (t) async {
    final c = await open(t, const Size(430, 932));
    await shot(t, 'fotak_0');
    c.edit(() {
      c.setup.tool = 2;
      c.setup.look = 1;
    });
    await run(t, 900);
    await shot(t, 'fotak_1_vzhled');
    c.edit(() {
      c.panel = 1;
      c.setup.tool = -1;
    });
    c.setFx(0, 'neon');
    c.setFx(1, 'vhs');
    await run(t, 900);
    expect(c.liveFps, greaterThan(0));
    await shot(t, 'fotak_2_efekty');
    // tah do strany vymeni efekt
    final box = t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CameraPainter).first);
    await t.flingFrom(box.center, const Offset(-200, 0), 800);
    await run(t, 100);
    expect(c.setup.fx[1]!.id, 'signal');
    c.edit(() => c.setup.fx = [null, null, null]);

    await t.runAsync(() => c.setGhost(Uint8List.fromList(img.encodeJpg(house(600, 800)))));
    c.edit(() => c.panel = 2);
    await run(t, 500);
    expect(c.view.ghost, isNotNull);
    await shot(t, 'fotak_3_overlay');
    c.edit(() => c.setup.ghostDiff = true);
    await run(t, 200);
    await shot(t, 'fotak_4_rozdil');

    c.edit(() {
      c.panel = 3;
      c.setup.ghostDiff = false;
    });
    await run(t, 100);
    await t.tapAt(box.topLeft + Offset(box.width * 0.5, box.height * 0.36));
    await run(t, 400);
    await t.tapAt(box.topLeft + Offset(box.width * 0.2, box.height * 0.55));
    await run(t, 400);
    expect(c.setup.points.length, 2);
    final g = await t.startGesture(box.topLeft + Offset(box.width * 0.2, box.height * 0.55));
    await g.moveBy(const Offset(30, 0));
    await g.moveBy(const Offset(30, 10));
    await run(t, 100);
    expect(c.view.loupe, isNotNull);
    await shot(t, 'fotak_5_body');
    await g.up();
    await run(t, 100);
    expect(c.setup.points[1].dx, greaterThan(0.24));
    final before = c.setup.points[1];
    c.nudge(0.01, 0);
    expect(c.setup.points[1].dx, closeTo(before.dx + 0.01, 1e-6));

    c.edit(() {
      c.panel = 4;
      c.setup
        ..grid = 5
        ..level = true
        ..histogram = true;
    });
    await run(t, 400);
    await shot(t, 'fotak_6_mrizka');

    // telefon na sirku: snimek se pocita otoceny, v hledacku lezi stejne
    turn = 1;
    c.edit(() => c.setup.tool = 0);
    await run(t, 900);
    expect(c.view.liveTurn, 1);
    expect(c.view.live!.width, greaterThan(c.view.live!.height));
    await shot(t, 'fotak_7_sirka');

    await t.tap(find.byKey(const ValueKey('shutter')));
    for (var i = 0; i < 100 && (c.shots.isEmpty || c.shots.last.busy); i++) {
      await run(t, 100);
    }
    expect(c.shots.length, 1);
    expect(c.shots.last.error, isNull);
    expect(calls, contains('gal_putImage'));
    final f = img.decodeJpg(File(c.shots.last.file!).readAsBytesSync())!;
    expect(f.width, greaterThanOrEqualTo(900));
    expect(f.width / f.height, closeTo(0.75, 0.01));
    c.openShots();
    await run(t, 900);
    await shot(t, 'fotak_8_fotky');
    expect(t.takeException(), isNull);
    // nastaveni zustane do priste
    await close(t);
    final again = await open(t, const Size(430, 932));
    expect(again.setup.grid, 5);
    expect(again.setup.points.length, 2);
    expect(again.view.ghost, isNotNull);
    await close(t);
  });

  testWidgets('ukazky fotaku do README', (t) async {
    langEn = true;
    img.Image crop(String n, double x, double zoom) {
      final im = img.decodeJpg(File('showcase/photos/$n.jpg').readAsBytesSync())!;
      final h = (im.height / zoom).round(), w = h * 3 ~/ 4;
      return img.copyResize(img.copyCrop(im, x: ((im.width - w) * x).round(), y: (im.height - h) ~/ 2, width: w, height: h),
          width: 600, height: 800, interpolation: img.Interpolation.average);
    }

    Uint8List live(img.Image i) => i.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
    scene = live(crop('city', 0.53, 1.12));
    final c = await open(t, const Size(430, 932));
    await t.runAsync(() => c.setGhost(Uint8List.fromList(img.encodeJpg(crop('city', 0.5, 1), quality: 95))));
    c.edit(() {
      c.panel = 2;
      c.setup
        ..grid = 0
        ..ghostOpacity = 0.45
        ..points = [const Offset(0.5, 0.545), const Offset(0.28, 0.3), const Offset(0.76, 0.36)];
    });
    await run(t, 500);
    await shot(t, 'readme_2');
    await t.runAsync(c.clearGhost);
    c.edit(() {
      c.panel = 1;
      c.setup.points = [];
    });
    scene = live(crop('car', 0.5, 1));
    c.setFx(0, 'neon');
    await run(t, 1500);
    await shot(t, 'readme_0');
    scene = live(crop('valley', 0.62, 1));
    c.edit(() {
      c.panel = 0;
      c.setup
        ..fx = [null, null, null]
        ..tool = 2
        ..look = 1;
    });
    await run(t, 1500);
    await shot(t, 'readme_1');
    c.edit(() {
      c.panel = 4;
      c.setup
        ..tool = -1
        ..grid = 5
        ..level = true;
    });
    await run(t, 700);
    await shot(t, 'readme_3');
    scene = null;
    await close(t);
  });

  testWidgets('uvodni obrazovka ma dole fotak', (t) async {
    t.view.physicalSize = const Size(430, 932);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(
        key: _shot, child: MaterialApp(debugShowCheckedModeBanner: false, theme: St.theme(), home: const HomePage())));
    await run(t, 300);
    await shot(t, 'uvod_fotak');
    await t.tap(find.byKey(const ValueKey('camera')));
    await run(t, 800);
    expect(find.byType(CameraPage), findsOneWidget);
    expect(calls, contains('open'));
    await close(t);
  });
}
