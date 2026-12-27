// Pocitacova verze: okna na sirku, anglictina, zkratky, prave tlacitko, uchopy vrstev, casova osa.
// Snimky obrazovek uklada do out/ (vetev check-layout).
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/timeline.dart';
import 'package:dithr/l10n.dart';
import 'package:dithr/media/media.dart';
import 'package:dithr/ui/desk.dart';
import 'package:dithr/ui/editor_page.dart';
import 'package:dithr/ui/export_screen.dart';
import 'package:dithr/ui/export_sheet.dart';
import 'package:dithr/ui/home_page.dart';
import 'package:dithr/ui/model.dart';
import 'package:dithr/ui/style.dart';
import 'package:dithr/ui/tabs_fx.dart';
import 'package:flutter/gestures.dart';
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

const sizes = {'nejmensi': Size(980, 640), 'bezne': Size(1360, 812), 'cela obrazovka': Size(1920, 1050)};
final _shot = GlobalKey();

/// Prubeh, aby bylo pri zaseknuti videt kde.
void log(String s) {
  final f = File('out/desk.log')..parent.createSync(recursive: true);
  f.writeAsStringSync('$s\n', mode: FileMode.append);
}

Future<void> _fonts() async {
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
  for (final f in ['Roboto', 'Helvetica Neue', 'Avenir Next', 'Georgia']) {
    await load(f, text);
  }
  await load('FlutterTest', text);
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

/// Obloha, slunce a kopce, aby bylo na snimcich videt, co efekty delaji.
Uint8List bigPhoto() {
  final im = img.Image(width: 480, height: 320);
  for (final p in im) {
    final x = p.x, y = p.y;
    final hill = 210 + 30 * sin(x / 60), near = 260 + 18 * sin(x / 35 + 2);
    if (y > near) {
      p.setRgb(30, 60 + x ~/ 12, 40);
    } else if (y > hill) {
      p.setRgb(70, 110, 90);
    } else if ((x - 340) * (x - 340) + (y - 100) * (y - 100) < 2200) {
      p.setRgb(255, 230, 150);
    } else {
      p.setRgb(90 + y ~/ 2, 120 + y ~/ 3, 220 - y ~/ 3);
    }
  }
  return Uint8List.fromList(img.encodePng(im));
}

void main() {
  late Directory tmp;
  setUpAll(_fonts);
  setUp(() async {
    deskOverride = true;
    tmp = Directory.systemTemp.createTempSync('mlab');
    PathProviderPlatform.instance = _Paths(tmp.path);
    await EditorModel.dataDir(); // drzi se v pameti, musi vzniknout mimo test
  });
  tearDown(() {
    lang = 'cs';
    deskOverride = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  void size(WidgetTester t, Size s) {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> shot(WidgetTester t, String name) => t.runAsync(() async {
        final b = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final im = await b.toImage();
        final d = await im.toByteData(format: ui.ImageByteFormat.png);
        final f = File('out/$name.png')..parent.createSync(recursive: true);
        f.writeAsBytesSync(d!.buffer.asUint8List());
      });

  Widget app(Widget home) => RepaintBoundary(
      key: _shot, child: MaterialApp(debugShowCheckedModeBanner: false, theme: St.theme(), home: home));

  Future<EditorModel> model(WidgetTester t, int tool, {bool video = false}) async {
    late EditorModel m;
    await t.runAsync(() async {
      m = EditorModel();
      m.activeTool = tool;
      log('model $tool');
      await m.loadImage(bigPhoto());
      log('nacteno ${m.error}');
      for (var i = 0; i < 100 && m.previewImage == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    if (video) {
      m.video = const VideoInfo('x.mp4', 9000, 1280, 720);
      m.p.clips = [
        VClip(id: 'a', inMs: 0, outMs: 4000),
        VClip(id: 'b', inMs: 4000, outMs: 7000),
        VClip(id: 'c', inMs: 7000, outMs: 9000),
      ];
    }
    log('nahled ${m.previewImage != null}');
    St.apply(tool);
    return m;
  }

  Future<void> close(WidgetTester t, EditorModel m) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    log('zaviram');
    await t.runAsync(() async {
      m.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await t.pump(const Duration(seconds: 3));
  }

  Future<void> settle(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 60));
    await t.pump(const Duration(milliseconds: 400));
  }

  int rails() => find
      .byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('rail_'))
      .evaluate()
      .length;

  for (final e in sizes.entries) {
    testWidgets('pocitac domu: ${e.key}', (t) async {
      size(t, e.value);
      for (final en in [false, true]) {
        lang = en ? 'en' : 'cs';
        await t.pumpWidget(app(HomePage(key: UniqueKey())));
        await settle(t);
        expect(t.takeException(), isNull);
        if (en) expect(czechTexts(t), isEmpty);
        await t.tap(find.text('INFRA').first);
        await settle(t);
        expect(t.takeException(), isNull);
        if (e.key == 'bezne') await shot(t, 'home_${en ? 'en' : 'cz'}');
      }
      await t.pumpWidget(const SizedBox());
    });

    for (var tool = 0; tool < 4; tool++) {
      for (final video in [false, true]) {
        testWidgets('pocitac ${kTools[tool].name}${video ? ' video' : ''}: ${e.key}', (t) async {
          size(t, e.value);
          final m = await model(t, tool, video: video);
          lang = video ? 'en' : 'cs';
          await t.pumpWidget(app(EditorPage(m)));
          await settle(t);
          expect(t.takeException(), isNull, reason: 'start');
          for (var i = 0; i < rails(); i++) {
            log('nastroj $i');
            await t.ensureVisible(find.byKey(ValueKey('rail_$i')));
            await t.tap(find.byKey(ValueKey('rail_$i')));
            await settle(t);
            expect(t.takeException(), isNull, reason: 'nastroj $i');
            if (langEn) expect(czechTexts(t), isEmpty, reason: 'nastroj $i');
            if (e.key == 'bezne' && i == (tool == 0 ? 0 : 1)) await shot(t, 'editor_${tool}_${video ? 'video' : 'foto'}');
          }
          // efekt v pravem panelu
          await t.runAsync(() async {
            m.change((x) => x.fx.add(FxItem(tool == 0 ? 'slices' : 'fscan')..params['dir'] = video ? 45 : 90), instant: true);
            for (var i = 0; i < 100 && m.busy; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 50));
            }
          });
          await settle(t);
          showFxSheet(t.element(find.byType(EditorPage)), m, 0);
          await settle(t);
          expect(t.takeException(), isNull, reason: 'nastaveni efektu');
          expect(find.byType(EditorPage), findsOneWidget);
          if (langEn) expect(czechTexts(t), isEmpty, reason: 'efekt');
          if (e.key == 'bezne') await shot(t, 'efekt_${tool}_${video ? 'video' : 'foto'}');
          log('smazat efekt');
          // smazani efektu panel zavre
          m.change((x) => x.fx.clear(), instant: true);
          await settle(t);
          await settle(t);
          expect(Inspector.nav!.canPop(), isFalse);
          log('export');
          // export jako dialog
          await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await t.sendKeyEvent(LogicalKeyboardKey.keyE);
          await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await settle(t);
          expect(find.byType(Dialog), findsOneWidget);
          expect(t.takeException(), isNull, reason: 'export');
          if (langEn) expect(czechTexts(t), isEmpty, reason: 'export');
          if (e.key == 'bezne' && tool == 0) await shot(t, 'export_${video ? 'video' : 'foto'}');
          await close(t, m);
        }, timeout: const Timeout(Duration(seconds: 60)));
      }
    }
  }

  testWidgets('pocitac: vrstva mysi, prave tlacitko, zkratky', (t) async {
    size(t, const Size(1360, 812));
    final m = await model(t, 0);
    await t.pumpWidget(app(EditorPage(m)));
    await settle(t);
    m.addStickerLayer('tape', 'Audio kazeta');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await settle(t);
    await settle(t);
    expect(Inspector.layer, m.selLayer, reason: 'vybrana vrstva otevre nastaveni');
    await shot(t, 'vrstva');
    final before = m.p.scene.length;
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyD);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(t);
    expect(m.p.scene.length, before + 1);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await settle(t);
    expect(m.p.scene.length, before);
    // prave tlacitko v obrazku
    final g = await t.startGesture(const Offset(700, 400), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await g.up();
    await settle(t);
    expect(find.text('Porovnat před a po'), findsOneWidget);
    await shot(t, 'prave_tlacitko');
    await t.tapAt(const Offset(5, 780));
    await settle(t);
    // nabidka nahore
    await t.tap(find.text('Zobrazení'));
    await settle(t);
    expect(find.text('Přizpůsobit oknu'), findsWidgets);
    await shot(t, 'nabidka');
    expect(t.takeException(), isNull);
    await close(t, m);
  });

  testWidgets('pocitac: klip jde pretahnout mysi hned', (t) async {
    size(t, const Size(1360, 812));
    final m = await model(t, 0, video: true);
    await t.pumpWidget(app(EditorPage(m)));
    await settle(t);
    final first = m.clips.first.inMs;
    // osa je dole: prvni klip chytim a pretahnu na konec
    final y = 812 - 35.0;
    final g = await t.startGesture(Offset(200, y), kind: PointerDeviceKind.mouse);
    for (var x = 220.0; x <= 1290; x += 90) {
      await g.moveTo(Offset(x, y));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await settle(t);
    expect(m.clips.last.inMs, first);
    await shot(t, 'strih');
    expect(t.takeException(), isNull);
    await close(t, m);
  });

  for (final (name, w, h, fps, chips, frames) in [
    ('na vysku', 1080, 1920, 29.97, ['480p', '720p', '1080p'], 30),
    ('4K 60', 3840, 2160, 59.94, ['480p', '720p', '1080p', '1440p', '4K'], 60),
    ('kino', 1920, 800, 23.976, ['480p', '720p', 'Původní'], 24),
  ]) {
    testWidgets('export videa $name: predvolby rozliseni a FPS podle videa', (t) async {
      deskOverride = false;
      size(t, const Size(400, 860));
      final m = await model(t, 3, video: true);
      m.video = VideoInfo('x.mp4', 9000, w, h, fps);
      m
        ..previewW = w ~/ 2
        ..previewH = h ~/ 2;
      await t.pumpWidget(app(Material(color: St.panel, child: ExportSheet(m))));
      await settle(t);
      bool on(String s) => t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, s)).selected;
      for (final c in chips) {
        expect(find.widgetWithText(ChoiceChip, c), findsOneWidget, reason: c);
      }
      expect(find.widgetWithText(ChoiceChip, '4K'), chips.contains('4K') ? findsOneWidget : findsNothing);
      expect(on('$frames'), isTrue, reason: 'FPS videa je vybrane');
      expect(on(chips.contains('1080p') ? '1080p' : 'Původní'), isTrue);
      if (name == '4K 60') {
        expect(find.text('Výsledek 1920 × 1080 px'), findsOneWidget);
        await t.tap(find.text('4K'));
        await settle(t);
        expect(find.text('Výsledek 3840 × 2160 px'), findsOneWidget);
      } else {
        expect(find.text('Výsledek $w × $h px'), findsOneWidget);
      }
      await shot(t, 'export_${w}x$h');
      await t.tap(find.text('Vlastní'));
      await settle(t);
      expect(find.text('Šířka (px)'), findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t, m);
    });
  }

  for (final (tool, w, h) in [(3, 720, 1280), (0, 1280, 720), (1, 720, 720)]) {
    testWidgets('obrazovka exportu ${kTools[tool].name}', (t) async {
      deskOverride = false;
      size(t, const Size(400, 860));
      St.apply(tool);
      final m = await model(t, tool);
      ExportJob? job;
      final done = Completer<File>();
      await t.pumpWidget(app(ExportScreen(
        aspect: w / h,
        isVideo: true,
        start: m.previewImage?.clone(),
        make: (j) {
          job = j;
          return done.future;
        },
        actions: (_, __) => const FilledButton(onPressed: null, child: Text('Do Fotek')),
      )));
      await t.pump(const Duration(milliseconds: 300));
      job!.progress(0.307);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('30,7 %'), findsOneWidget);
      expect(t.takeException(), isNull);
      await shot(t, 'exportuje_$tool');
      done.complete(File('x.mp4'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Hotovo'), findsOneWidget);
      expect(find.text('Do Fotek'), findsOneWidget);
      expect(t.takeException(), isNull);
      await close(t, m);
      St.apply(0);
    });
  }

  test('efekty se u videa hybou, u fotky stoji, volba uzivatele plati', () {
    final f = FxItem('glow');
    expect(f.moves(true), isTrue);
    expect(f.moves(false), isFalse);
    f
      ..move = false
      ..moveSet = true;
    expect(FxItem.fromJson(f.toJson())!.moves(true), isFalse);
    // starsi ulozene upravy videa: pohyb se zapne sam
    expect(FxItem.fromJson(f.toJson()..remove('moveSet'))!.moves(true), isTrue);
  });
}
