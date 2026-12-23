// Telefonni rozlozeni na ruznych velikostech: maly a velky telefon, na sirku, tablet a rozdelena obrazovka.
import 'dart:io';
import 'dart:typed_data';

import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/timeline.dart';
import 'package:dithr/l10n.dart';
import 'package:dithr/media/media.dart';
import 'package:dithr/ui/desk.dart';
import 'package:dithr/ui/editor_page.dart';
import 'package:dithr/ui/export_sheet.dart';
import 'package:dithr/ui/home_page.dart';
import 'package:dithr/ui/model.dart';
import 'package:dithr/ui/style.dart';
import 'package:dithr/ui/tabs_fx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakePaths extends PathProviderPlatform {
  final String root;
  _FakePaths(this.root);
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
  @override
  Future<String?> getTemporaryPath() async => root;
}

const sizes = {
  'iPhone SE': Size(375, 667),
  'iPhone Pro Max': Size(430, 932),
  'maly Android': Size(360, 640),
  'telefon na sirku': Size(844, 390),
  'tablet': Size(820, 1180),
  'okno Mac': Size(800, 600),
  'okno Windows': Size(520, 980),
  'cela obrazovka': Size(1920, 1050),
};

Uint8List photo() {
  final im = img.Image(width: 120, height: 90);
  for (final p in im) {
    p.setRgb(p.x * 2, p.y * 2, 120);
  }
  return Uint8List.fromList(img.encodePng(im));
}

final _czech = RegExp('[ěščřžýáíéůúťďňĚŠČŘŽÝÁÍÉŮÚŤĎŇ]');

/// Texty na obrazovce, ktere zustaly cesky.
Set<String> czechTexts(WidgetTester t) => {
      for (final w in t.widgetList<RichText>(find.byType(RichText, skipOffstage: false)))
        if (_czech.hasMatch(w.text.toPlainText())) w.text.toPlainText(),
      for (final w in t.widgetList<Tooltip>(find.byType(Tooltip, skipOffstage: false)))
        if (_czech.hasMatch(w.message ?? '')) w.message!,
    };

void main() {
  tearDown(() => langEn = false);
  late Directory tmp;
  setUp(() {
    deskOverride = false; // telefon a tablet, pocitac ma vlastni test
    tmp = Directory.systemTemp.createTempSync('mlab');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
  });
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  void size(WidgetTester t, Size s) {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  for (var tool = 0; tool < 4; tool++) {
    testWidgets('anglictina ${kTools[tool].name}', (t) async {
      langEn = true;
      size(t, const Size(430, 6000)); // vysoke okno, aby se postavily cele seznamy
      late EditorModel m;
      await t.runAsync(() async {
        m = EditorModel();
        m.activeTool = tool;
        await m.loadImage(photo());
      });
      m.video = const VideoInfo('x.mp4', 5000, 1280, 720);
      m.p.clips = wholeClip(5000);
      St.apply(tool);
      final left = <String>{};
      await t.pumpWidget(MaterialApp(theme: St.theme(), home: const HomePage()));
      await t.pump(const Duration(milliseconds: 100));
      left.addAll(czechTexts(t));
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: St.theme(), home: EditorPage(m)));
      await t.pump(const Duration(milliseconds: 300));
      final n = DefaultTabController.of(t.element(find.byType(TabBarView))).length;
      for (var i = 0; i < n; i++) {
        DefaultTabController.of(t.element(find.byType(TabBarView))).animateTo(i);
        await t.pump(const Duration(milliseconds: 50));
        await t.pump(const Duration(milliseconds: 500));
        left.addAll(czechTexts(t));
      }
      showModalBottomSheet<void>(
          context: t.element(find.byType(EditorPage)), isScrollControlled: true, builder: (_) => ExportSheet(m));
      await t.pump(const Duration(milliseconds: 500));
      left.addAll(czechTexts(t));
      t.takeException();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      await t.runAsync(() async {
        m.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pump(const Duration(seconds: 3));
      expect(left, isEmpty);
    });
  }

  for (final desk in [false, true]) {
    testWidgets('nastaveni vsech efektu${desk ? ' na pocitaci' : ''}: volby ano/ne jsou prepinace', (t) async {
      deskOverride = desk;
      size(t, desk ? const Size(1360, 2400) : const Size(375, 2400));
      late EditorModel m;
      await t.runAsync(() async {
        m = EditorModel();
        m.activeTool = 0;
        await m.loadImage(photo());
      });
      m.showHoldHint = false;
      St.apply(0);
      await t.pumpWidget(MaterialApp(theme: St.theme(), home: EditorPage(m)));
      await t.pump(const Duration(milliseconds: 300));
      for (final d in kFx) {
        m.p.fx = [FxItem(d.id)];
        showFxSheet(t.element(find.byType(EditorPage)), m, 0);
        await t.pump(const Duration(milliseconds: 50));
        await t.pump(const Duration(milliseconds: 500));
        expect(t.takeException(), isNull, reason: d.id);
        for (final s in d.params.where((s) => s.isToggle)) {
          final before = m.p.fx[0].params[s.key]!;
          await t.ensureVisible(find.text(s.label).last);
          await t.tap(find.text(s.label).last);
          await t.pump(const Duration(milliseconds: 100));
          expect(m.p.fx[0].params[s.key], before == 0 ? 1 : 0, reason: '${d.id} ${s.key}');
        }
        if (desk) {
          Inspector.close();
        } else {
          Navigator.of(t.element(find.byType(EditorPage))).pop();
        }
        await t.pump(const Duration(milliseconds: 50));
        await t.pump(const Duration(milliseconds: 500));
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      await t.runAsync(() async {
        m.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pump(const Duration(seconds: 3));
    });
  }

  for (final e in sizes.entries) {
    testWidgets('domu: ${e.key}', (t) async {
      size(t, e.value);
      await t.pumpWidget(MaterialApp(theme: St.theme(), home: const HomePage()));
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.text('GRAIN').first);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });

    for (var tool = 0; tool < 4; tool++) {
      for (final video in [false, true]) {
        testWidgets('editor ${kTools[tool].name}${video ? ' video' : ''}: ${e.key}', (t) async {
          size(t, e.value);
          late EditorModel m;
          await t.runAsync(() async {
            m = EditorModel();
            m.activeTool = tool;
            await m.loadImage(photo());
          });
          if (video) {
            m.video = const VideoInfo('x.mp4', 5000, 1280, 720);
            m.p.clips = wholeClip(5000);
          }
          m.showHoldHint = false;
          St.apply(tool);
          await t.pumpWidget(MaterialApp(theme: St.theme(), home: EditorPage(m)));
          await t.pump(const Duration(milliseconds: 300));
          expect(t.takeException(), isNull, reason: 'prvni zalozka');
          final n = DefaultTabController.of(t.element(find.byType(TabBarView))).length;
          for (var i = 0; i < n; i++) {
            DefaultTabController.of(t.element(find.byType(TabBarView))).animateTo(i);
            await t.pump(const Duration(milliseconds: 50));
            await t.pump(const Duration(milliseconds: 500));
            expect(t.takeException(), isNull, reason: 'zalozka $i');
          }
          showModalBottomSheet<void>(
              context: t.element(find.byType(EditorPage)), isScrollControlled: true, builder: (_) => ExportSheet(m));
          await t.pump(const Duration(milliseconds: 50));
          await t.pump(const Duration(milliseconds: 500));
          expect(t.takeException(), isNull, reason: 'export');
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 3));
          await t.runAsync(() async {
            m.dispose();
            await Future<void>.delayed(const Duration(milliseconds: 50));
          });
          await t.pump(const Duration(seconds: 3));
        });
      }
    }
  }
}
