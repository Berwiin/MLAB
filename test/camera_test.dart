// Fotak MLAB s nahrazenym fotoaparatem: rozlozeni, anglictina, efekty, prekryv, body, mrizky a foceni.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dithr/engine/fx.dart';
import 'package:dithr/l10n.dart';
import 'package:dithr/ui/camera_guides.dart';
import 'package:dithr/ui/camera_page.dart';
import 'package:dithr/ui/camera_tilt.dart';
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

import 'side.dart';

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
  final meters = <Map>[];
  var turn = 0;
  Pose? pose; // poloha telefonu v prostoru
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
    pose = null;
    calls.clear();
    meters.clear();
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
      if (c.method == 'meter') meters.add(c.arguments as Map);
      switch (c.method) {
        case 'open':
          return {'minZoom': 0.5, 'maxZoom': 15.0, 'flash': true, 'minEv': -3.0, 'maxEv': 3.0, 'hasFront': true};
        case 'grab':
          if (scene != null) return {'w': 600, 'h': 800, 'rgba': Uint8List.fromList(scene!), 'turn': 0, 'roll': 0.3};
          return {
            'w': 360,
            'h': 480,
            'rgba': Uint8List.fromList(live),
            'turn': turn,
            'roll': turn * 90 + 4.0,
            if (pose != null) ...{'pose': pose!.m, 'poseRun': pose!.run, 'gyro': pose!.gyro},
          };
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
    lang = 'cs';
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
        final d = await (await b.toImage(pixelRatio: name.startsWith('readme_') ? 3 : 1)).toByteData(format: ui.ImageByteFormat.png);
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
        lang = en ? 'en' : 'cs';
        final c = await open(t, e.value);
        expect(c.view.live, isNotNull);
        final left = <String>{};
        for (var i = 0; i < 6; i++) {
          if (i == 5) {
            pose = Pose.angles(4, -12, 3, run: 1);
            c.edit(() => c.setup
              ..tube = true
              ..bubble = true
              ..degrees = true
              ..tiltOn = true
              ..tiltRef = Pose.angles(0, -10, 0, run: 1));
          }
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
            c.edit(() => c.setup.points = const [Dot(Offset(0.2, 0.3), 5), Dot(Offset(0.97, 0.5), 5, shape: 3, size: 2)]);
            await run(t, 50);
            if (en) left.addAll(czechTexts(t));
            c.edit(() => c.setup.dotMode = true);
            await run(t, 50);
            if (en) left.addAll(czechTexts(t));
            c.edit(() => c.setup.dotLink = true);
            c.lockFocusAt(const Offset(0.4, 0.4));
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

  for (final l in kLangs) {
    testWidgets('fotak: nic neutika do strany, ${l.$3}', (t) async {
      lang = l.$1;
      final small = <String>[];
      for (final s in const [Size(360, 640), Size(375, 667), Size(430, 932)]) {
        final c = await open(t, s);
        await t.runAsync(() => c.setGhost(Uint8List.fromList(img.encodeJpg(house(300, 400)))));
        c.tuneGhost(x: 0.05);
        Future<void> look(String what) async {
          await run(t, 150);
          expect(t.takeException(), isNull, reason: '$s $what');
          expect(sideways(t), isEmpty, reason: '$s $what');
          final (px, text) = smallestText(t);
          if (px < 8) small.add('${px.toStringAsFixed(1)} $text');
          expect(px, greaterThan(6), reason: '$s $what: $text');
          if (l.$1 == 'cs' && s.width != 375 || l.$1 == 'de' && s.width == 360) await shot(t, 'cam_${l.$1}_${s.width.round()}_$what');
        }

        c.edit(() {
          c.panel = 0;
          c.setup.tool = 2;
        });
        await look('vzhled');
        c.edit(() {
          c.panel = 1;
          c.setup.tool = -1;
          c.setup.fx = [cameraFx('trace'), cameraFx('neon'), cameraFx('signal')];
        });
        await look('efekty');
        c.edit(() => c.setup.fx = [null, null, null]);
        c.edit(() => c.panel = 2);
        await look('overlay');
        for (final k in ['Průhlednost', 'Kontrast', 'Jas', 'Hrany']) {
          expect(find.text(tr(k)), findsOneWidget, reason: k);
        }
        c.edit(() {
          c.panel = 3;
          c.setup
            ..pointLink = true
            ..points = const [Dot(Offset(0.2, 0.3), 5), Dot(Offset(0.7, 0.5), 5, shape: 3, size: 2)];
        });
        await look('body');
        c.edit(() {
          c.setup
            ..dotMode = true
            ..dotLink = true
            ..dots = const [Dot(Offset(0.2, 0.3), 1), Dot(Offset(0.5, 0.3), 1)];
        });
        await look('kulicky');
        c.edit(() => c.setup
          ..dotMode = false
          ..dots = []
          ..points = []);
        c.edit(() => c.panel = 4);
        c.lockFocusAt(const Offset(0.4, 0.4));
        await look('mrizka');
        await t.tap(find.byKey(const ValueKey('grid_9')));
        await run(t, 50);
        expect(c.setup.grid, 9);
        c.unlock();
        pose = Pose.angles(6, -24, 2.4, run: 1);
        c.edit(() {
          c.panel = 5;
          c.setup
            ..grid = 0
            ..tube = true
            ..bubble = true
            ..degrees = true;
        });
        await look('vodovaha');
        c.edit(() => c.setup
          ..tube = false
          ..bubble = false
          ..tiltOn = true
          ..tiltRef = Pose.angles(0, -21, 0, run: 1));
        await look('naklon');
        await close(t);
      }
      // ignore: avoid_print
      print('${l.$1} mala pisma: ${small.toSet().join(', ')}');
    });
  }

  testWidgets('fotak: Vše ukaze vsechny efekty v mrizce', (t) async {
    final c = await open(t, const Size(430, 932));
    c.edit(() => c.panel = 1);
    await run(t, 900);
    await t.tap(find.byKey(const ValueKey('all_fxlist')));
    await run(t, 500);
    await shot(t, 'cam_vse');
    expect(find.byKey(const ValueKey('all_grid')), findsOneWidget);
    await t.tap(find.descendant(of: find.byKey(const ValueKey('all_grid')), matching: find.text(tr(fxById(kCameraFx[4]).name))));
    await run(t, 500);
    expect(find.byKey(const ValueKey('all_grid')), findsNothing);
    expect(c.setup.fx[0]!.id, kCameraFx[4]);
    // posuvnik primo v panelu, bez preklikavani
    await t.runAsync(() => c.setGhost(Uint8List.fromList(img.encodeJpg(house(300, 400)))));
    c.edit(() => c.panel = 2);
    await run(t, 200);
    await t.drag(find.byType(Slider).at(2), const Offset(60, 0));
    await run(t, 50);
    expect(c.setup.ghostLight, greaterThan(0.1));
    await t.tap(find.text('Jas'));
    await run(t, 50);
    expect(c.setup.ghostLight, 0);
    await close(t);
  });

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
    c.edit(() {
      c.setup
        ..ghostContrast = 0.5
        ..ghostEdges = 0.9;
    });
    await run(t, 200);
    await shot(t, 'fotak_4_hrany');
    await t.tap(find.byKey(const ValueKey('pip')));
    await run(t, 100);
    expect(c.setup.ghostPip, isFalse);
    c.edit(() => c.setup
      ..ghostDiff = true
      ..ghostPip = true);
    await run(t, 100);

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
    expect(c.setup.points[1].at.dx, greaterThan(0.24));
    final before = c.setup.points[1];
    c.nudge(0.01, 0);
    expect(c.setup.points[1].at.dx, closeTo(before.at.dx + 0.01, 1e-6));

    // ruzne tvary, velikosti a spojeni bodu
    c.edit(() {
      c.setup
        ..pointLink = true
        ..pointReach = 0.9
        ..points = [
          for (var i = 0; i < 6; i++)
            Dot(Offset(0.15 + i * 0.14, 0.62 - (i < 3 ? i : 5 - i) * 0.12), 5, shape: i, size: 0.8 + i * 0.25)
        ];
    });
    await run(t, 200);
    expect(c.view.pointLinks.length, greaterThan(3));
    await shot(t, 'fotak_5b_tvary');
    c.edit(() => c.setup.points = c.setup.points.sublist(0, 2));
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
    // prvni spoust overlay nemeni, druha fotku rovnou pouzije
    final old = c.view.ghost;
    expect(find.byKey(const ValueKey('pip')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('shutter_multi')));
    for (var i = 0; i < 100 && (c.shots.length < 2 || c.shots.last.busy || identical(c.view.ghost, old)); i++) {
      await run(t, 100);
    }
    expect(c.shots.length, 2);
    expect(identical(c.view.ghost, old), isFalse);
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
    for (var i = 0; i < 60 && again.view.ghost == null; i++) {
      await run(t, 100);
    }
    expect(again.view.ghost, isNotNull);
    await close(t);
  });

  test('poloha telefonu: sklon, naklon, otoceni', () {
    const eps = 1e-6;
    for (final (y, p, r) in const [(0.0, 0.0, 0.0), (30.0, -40.0, 7.0), (-120.0, 25.0, 88.0), (170.0, -60.0, -92.0)]) {
      final q = Pose.angles(y, p, r);
      expect(q.pitch(false), closeTo(p, eps));
      expect(q.roll, closeTo(r, eps));
      // osy jsou na sebe kolme a pravotocive
      final m = q.m;
      expect(m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6]), closeTo(1, eps));
      expect(yawBetween(q, Pose.angles(y - 12, p, r), false), closeTo(12, eps));
      expect(yawBetween(q.turned(9), q, false), closeTo(9, eps));
    }
    // telefon na sirku a vodovaha
    expect(levelOf(Pose.angles(0, 0, 91), 1, false).$1, closeTo(1, eps));
    expect(levelOf(Pose.angles(0, 3, 0), 0, false).$2, closeTo(3, eps));
    // kolmo dolu na stul: rovne lezici telefon je nula, zvednuta prava strana +
    final (a, b) = levelOf(Pose.angles(50, -90, 0), 0, false);
    expect(a.abs() + b.abs(), lessThan(1e-3));
    expect(levelOf(Pose.angles(50, -86, 0), 0, false).$2, closeTo(4, 0.01));

    TiltGuide g(Pose now, Pose ref, {bool orbit = true, double step = 10}) =>
        TiltGuide.of(now, ref, front: false, orbit: orbit, step: step);
    final ref = Pose.angles(100, -30, 1, run: 1);
    // dokola: samotne otoceni nevadi, pocita se do kroku
    var t = g(Pose.angles(104, -30, 1, run: 1), ref);
    expect(t.level, true);
    expect(t.ready, false);
    expect(t.toGo, closeTo(6, 1e-4));
    t = g(Pose.angles(90.4, -30.5, 1.3, run: 1), ref); // na druhou stranu to jde taky
    expect(t.ready, true);
    // objektiv moc nizko: terc je nahore
    t = g(Pose.angles(110, -35, 1, run: 1), ref);
    expect(t.level, false);
    expect(t.pitch, closeTo(-5, 1e-4));
    expect(t.markY, lessThan(-4.5));
    // z mista: otoceny doleva, terc je vpravo
    t = g(Pose.angles(105, -30, 1, run: 1), ref, orbit: false);
    expect(t.level, false);
    expect(t.markX, greaterThan(3.5));
    // naklon
    t = g(Pose.angles(110, -30, 4, run: 1), ref);
    expect(t.roll, closeTo(3, 1e-4));
    expect(t.level, false);
    // kolmo dolu: otoceni dokola se pozna i tam
    t = g(Pose.angles(20, -89, 0, run: 1), Pose.angles(10, -89, 0, run: 1));
    expect(t.turned!, closeTo(10, 0.01));
    expect(t.ready, true);
    // jine mereni: otoceni nejde porovnat
    expect(g(Pose.angles(20, -30, 1, run: 2), ref).turned, isNull);
  });

  testWidgets('foceni dokola: uhel urci prvni fotka, dalsi se vyfoti same', (t) async {
    pose = Pose.angles(40, -20, 2, run: 1);
    final c = await open(t, const Size(430, 932));
    c.edit(() => c.panel = 5);
    await run(t, 100);
    await t.tap(find.text('Hlídat úhel'));
    await run(t, 50);
    await t.tap(find.text('Fotit samo'));
    await run(t, 50);
    expect(c.setup.tiltOn && c.setup.tiltAuto, true);
    expect(c.view.tilt, isNull); // zadny uhel jeste neni
    int photos() => calls.where((e) => e == 'capture').length;
    await t.tap(find.byKey(const ValueKey('shutter_multi')));
    await run(t, 700);
    expect(photos(), 1);
    expect(c.view.tilt!.level, true);
    expect(c.view.tilt!.turned!, closeTo(0, 1e-4));
    // malo pootoceny: nefoti
    pose = Pose.angles(45, -20.4, 2, run: 1);
    await run(t, 700);
    expect(photos(), 1);
    // dost pootoceny, ale nakrivo: taky ne
    pose = Pose.angles(50, -20.4, 6, run: 1);
    await run(t, 700);
    expect(photos(), 1);
    // sedi vsechno: vyfoti jednou a krok se pocita znovu, sklon zustava podle prvni fotky
    pose = Pose.angles(50, -20.4, 2, run: 1);
    await run(t, 1500);
    expect(photos(), 2);
    expect(c.view.tilt!.turned!, closeTo(0, 1e-4));
    expect(c.setup.tiltRef!.pitch(false), closeTo(-20, 1e-4));
    await shot(t, 'cam_dokola');
    // mereni zacalo znovu (jina aplikace): otoceni od ted, sklon zustal
    pose = Pose.angles(-80, -20, 2, run: 2);
    await run(t, 100);
    expect(c.view.tilt!.turned!, closeTo(0, 1e-4));
    expect(c.view.tilt!.level, true);
    // z mista
    await t.tap(find.text('Z místa'));
    pose = Pose.angles(-77, -20, 2, run: 2);
    await run(t, 100);
    expect(c.view.tilt!.level, false);
    // tlacitko v overlay to vypne
    c.edit(() => c.panel = 2);
    await run(t, 100);
    await t.tap(find.text('Úhel'));
    await run(t, 50);
    expect(c.setup.tiltOn, false);
    expect(c.view.tilt, isNull);
    // nastaveni prezije zapis
    final again = CameraSetup()..read(c.setup.toJson());
    expect(again.tiltOrbit, false);
    expect(again.tiltAuto, true);
    expect(again.tiltRef!.pitch(false), closeTo(-20, 1e-4));
    await close(t);
  });

  test('kulicky se spoji do obrysu', () {
    List<Dot> at(List<(double, double)> l, [int c = 0]) => [for (final (x, y) in l) Dot(Offset(x, y), c)];
    Set<String> links(List<Dot> d, double r) => {for (final (a, b) in linkDots(d, r)) '${min(a, b)}-${max(a, b)}'};
    // pyramida, naklepana napreskacku: dole zustane otevrena
    final pyramid = at([(0.2, 0.8), (0.5, 0.35), (0.3, 0.65), (0.4, 0.5), (0.8, 0.8), (0.6, 0.5), (0.7, 0.65)]);
    expect(links(pyramid, 0.3), {'0-2', '2-3', '1-3', '1-5', '5-6', '4-6'});
    // ani velky dosah spodek nespoji, je mnohem dal nez ostatni
    expect(links(pyramid, 0.9), {'0-2', '2-3', '1-3', '1-5', '5-6', '4-6'});
    // kulicka daleko zustane sama
    expect(links(at([(0.1, 0.1), (0.2, 0.1), (0.9, 0.9)]), 0.25), {'0-1'});
    // ctverec se uzavre
    expect(linkDots(at([(0.2, 0.2), (0.4, 0.2), (0.4, 0.35), (0.2, 0.35)]), 0.3).length, 4);
    // jine barvy se nespojuji a nikdo nema vic nez dva sousedy
    expect(linkDots([...at([(0.1, 0.1)]), ...at([(0.12, 0.1)], 1)], 0.5), isEmpty);
    final r = Random(3);
    final many = [for (var i = 0; i < 200; i++) Dot(Offset(r.nextDouble(), r.nextDouble()), i % 2)];
    final n = List<int>.filled(200, 0);
    for (final (a, b) in linkDots(many, 0.4)) {
      n[a]++;
      n[b]++;
      expect(many[a].color, many[b].color);
    }
    expect(n.reduce(max), 2);
  });

  testWidgets('zamek ostrosti, posun prekryvu a kulicky', (t) async {
    final c = await open(t, const Size(430, 932));
    final box = t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CameraPainter).first);
    Offset at(double x, double y) => box.topLeft + Offset(box.width * x, box.height * y);

    // podrzeni zamkne ostrost, dalsi klepnuti uz meni jen jas
    await t.longPressAt(at(0.5, 0.4));
    await run(t, 100);
    expect(c.afLock, isTrue);
    expect(meters.last['afLock'], isTrue);
    expect(meters.last['fx'], closeTo(0.5, 0.01));
    await t.tapAt(at(0.25, 0.7));
    await run(t, 400);
    expect(c.view.focus!.dx, closeTo(0.5, 0.01));
    expect(c.view.expo!.dx, closeTo(0.25, 0.01));
    expect(meters.last['refocus'], isFalse);
    expect(meters.last['ex'], closeTo(0.25, 0.01));
    // slunicko jde pretahnout
    await t.dragFrom(at(0.25, 0.7), const Offset(80, -60));
    await run(t, 100);
    expect(c.view.expo!.dx, greaterThan(0.35));
    expect(c.view.focus!.dx, closeTo(0.5, 0.01));
    expect(meters.last['refocus'], isFalse);
    await run(t, 300);
    await shot(t, 'fotak_9_zamek');
    await t.tap(find.text('JAS'));
    await run(t, 100);
    expect(c.aeLock, isTrue);
    await t.tap(find.text('AUTO').first);
    await run(t, 100);
    expect(c.afLock || c.aeLock, isFalse);
    expect(c.view.focus, isNull);

    // prekryv: prst posouva, dva prsty zvetsuji a otaceji
    await t.runAsync(() => c.setGhost(Uint8List.fromList(img.encodeJpg(house(600, 800)))));
    c.edit(() => c.panel = 2);
    await run(t, 200);
    await t.dragFrom(at(0.5, 0.5), const Offset(60, 40));
    await run(t, 100);
    expect(c.setup.ghostShift.dx, greaterThan(0.08));
    expect(c.setup.ghostShift.dy, greaterThan(0.03));
    final a = await t.startGesture(at(0.35, 0.5), pointer: 7);
    final b = await t.startGesture(at(0.65, 0.5), pointer: 8);
    for (var i = 0; i < 8; i++) {
      await a.moveBy(const Offset(-5, -6));
      await b.moveBy(const Offset(5, 6));
      await t.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await run(t, 100);
    expect(c.setup.ghostScale, greaterThan(1.2));
    expect(c.setup.ghostAngle, greaterThan(0.1));
    expect(c.zoom, 1);
    await shot(t, 'fotak_10_posun');
    c.resetGhost();
    expect(c.ghostMoved, isFalse);

    // kulicky: klepani, spojeni, tah, zpet
    await t.runAsync(c.clearGhost);
    c.edit(() {
      c.panel = 3;
      c.setup
        ..grid = 0
        ..dotMode = true
        ..dotLink = true
        ..dotColor = 0;
    });
    await run(t, 100);
    for (final (x, y) in [(0.21, 0.58), (0.29, 0.51), (0.37, 0.44), (0.45, 0.39), (0.53, 0.36), (0.61, 0.41), (0.69, 0.47), (0.77, 0.53), (0.84, 0.58)]) {
      await t.tapAt(at(x, y));
      await run(t, 350);
    }
    expect(c.setup.dots.length, 9);
    expect(c.view.links.length, 8);
    await t.tap(find.byKey(const ValueKey('dot_1')));
    await run(t, 100);
    c.edit(() => c.setup.dotReach = 0.15);
    final g = await t.startGesture(at(0.27, 0.9));
    for (var i = 0; i < 26; i++) {
      await g.moveBy(Offset(9, i < 13 ? -3 : 3));
      await t.pump(const Duration(milliseconds: 16));
    }
    await shot(t, 'fotak_11_tah');
    await g.up();
    await run(t, 100);
    final all = c.setup.dots.length;
    expect(all, greaterThan(14));
    expect(c.setup.dots.last.color, 1);
    await shot(t, 'fotak_12_kulicky');
    c.undoDots();
    expect(c.setup.dots.length, 9);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('ukazky fotaku do README', (t) async {
    lang = 'en';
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
        ..points = const [Dot(Offset(0.5, 0.545), 5), Dot(Offset(0.28, 0.3), 5), Dot(Offset(0.76, 0.36), 5)];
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
      c.panel = 3;
      c.setup
        ..tool = -1
        ..dotMode = true
        ..dotLink = true
        ..dotReach = 0.5
        ..dotColor = 2
        ..dots = [
          for (final p in const [
            (.54, .078), (.615, .09), (.675, .125), (.712, .175), (.715, .225), (.685, .275), (.64, .32), (.585, .365), //
            (.495, .365), (.44, .32), (.395, .275), (.365, .225), (.368, .175), (.405, .125), (.465, .09),
          ])
            Dot(Offset(p.$1, p.$2), 2)
        ];
    });
    await run(t, 700);
    await shot(t, 'readme_4');
    c.edit(() => c.setup.dots = []);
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
