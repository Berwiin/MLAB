// Samokontrola MLAB: spusti se na skutecnem systemu (iOS simulator, Android emulator,
// macOS, Windows), projde vsechny casti aplikace a zapise report.json a snimky obrazovky.
// Neni soucasti vydanych aplikaci, stavi se jen v .github/workflows/check.yml.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/looks.dart';
import 'package:dithr/engine/frame.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:dithr/media/media.dart';
import 'package:dithr/ui/camera_guides.dart';
import 'package:dithr/ui/camera_page.dart';
import 'package:dithr/ui/editor_page.dart';
import 'package:dithr/ui/export_screen.dart';
import 'package:dithr/ui/export_sheet.dart';
import 'package:dithr/ui/home_page.dart';
import 'package:dithr/ui/lang.dart' hide Text;
import 'package:dithr/ui/model.dart';
import 'package:dithr/ui/style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_frames/video_frames.dart';

final _shotKey = GlobalKey();
final _nav = GlobalKey<NavigatorState>();
final report = <Map<String, Object?>>[];
final flutterErrors = <String>[];
late Directory outDir;

/// Android 7 a 8: bez HEIC a s omezenym dekoderem v emulatoru.
final oldAndroid = Platform.isAndroid && RegExp(r'(^| )[78]\.').hasMatch(Platform.operatingSystemVersion);

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) {
      flutterErrors.add(d.exceptionAsString().split('\n').first);
      FlutterError.presentError(d);
    };
    await Lang.load();
    runApp(LangScope(child: RepaintBoundary(
      key: _shotKey,
      child: ValueListenableBuilder<int>(
        valueListenable: themeTick,
        builder: (_, __, ___) => MaterialApp(
          navigatorKey: _nav,
          debugShowCheckedModeBanner: false,
          theme: St.theme(),
          home: const HomePage(),
        ),
      ),
    )));
    await _run();
  }, (e, s) => flutterErrors.add('zone: $e'));
}

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> step(String name, Future<Object?> Function() f, {int timeout = 90}) async {
  final sw = Stopwatch()..start();
  debugPrint('SELFTEST start $name');
  final r = <String, Object?>{'name': name};
  try {
    final v = await f().timeout(Duration(seconds: timeout));
    r['ok'] = true;
    if (v != null) r['info'] = v.toString();
  } catch (e) {
    r['ok'] = false;
    r['info'] = e.toString();
  }
  r['ms'] = sw.elapsedMilliseconds;
  report.add(r);
  debugPrint('SELFTEST ${r['ok'] == true ? 'OK  ' : 'FAIL'} $name ${r['ms']} ms ${r['info'] ?? ''}');
  await _write(false);
}

Future<void> _write(bool done) async {
  await File('${outDir.path}/report.json').writeAsString(jsonEncode({
    'os': Platform.operatingSystem,
    'version': Platform.operatingSystemVersion,
    'mode': kReleaseMode ? 'release' : (kProfileMode ? 'profile' : 'debug'),
    'done': done,
    'errors': flutterErrors,
    'steps': report,
  }));
}

Future<void> shot(String name) async {
  await _wait(500);
  final b = _shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final im = await b.toImage(pixelRatio: 1.5);
  final d = await im.toByteData(format: ui.ImageByteFormat.png);
  await File('${outDir.path}/$name.png').writeAsBytes(d!.buffer.asUint8List());
  im.dispose();
}

void check(bool c, String msg) {
  if (!c) throw Exception(msg);
}

Future<Uint8List> asset(String n) async => (await rootBundle.load('selftest/assets/$n')).buffer.asUint8List();

Future<String> assetFile(String n) async {
  final f = File('${(await tempDir()).path}/$n');
  await f.writeAsBytes(await asset(n), flush: true);
  return f.path;
}

/// Cislo snimku z carovveho kodu nahore a kontrola barev ctyr poli.
({int frame, String colors, bool colorsOk}) readFrame(Frame f) {
  List<int> px(double u, double v) {
    final x = (u * f.w).floor(), y = (v * f.h).floor();
    final i = (y * f.w + x) * 4;
    return [f.rgba[i], f.rgba[i + 1], f.rgba[i + 2]];
  }

  var n = 0;
  for (var b = 0; b < 8; b++) {
    n = (n << 1) | (px((b + 0.5) / 8, 0.12)[1] > 128 ? 1 : 0);
  }
  final r = px(0.25, 0.45), g = px(0.75, 0.45), bl = px(0.25, 0.85), w = px(0.75, 0.85);
  bool near(List<int> a, List<int> b) =>
      (a[0] - b[0]).abs() < 45 && (a[1] - b[1]).abs() < 45 && (a[2] - b[2]).abs() < 45;
  return (
    frame: n,
    colors: 'R$r G$g B$bl W$w',
    colorsOk: near(r, [220, 30, 30]) && near(g, [30, 200, 30]) && near(bl, [30, 30, 220]) && near(w, [225, 225, 225]),
  );
}

/// Je na obrazovce tenhle text?
bool find(String text) {
  var hit = false;
  void walk(Element e) {
    final w = e.widget;
    if (w is RichText && w.text.toPlainText() == text) hit = true;
    if (!hit) e.visitChildren(walk);
  }

  _nav.currentContext!.visitChildElements(walk);
  return hit;
}

Future<void> openEditor(EditorModel m) async {
  St.apply(m.p.tool);
  themeTick.value++;
  _nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => EditorPage(m)));
  await _wait(700);
}

Future<void> tab(int i) async {
  Element? found;
  void walk(Element e) {
    if (e.widget is TabBarView) found = e;
    // pocitac: svisly pruh s nastroji
    if (e.widget.key == ValueKey('rail_$i')) {
      void tap(Element x) {
        final w = x.widget;
        if (w is InkWell) {
          w.onTap?.call();
        } else {
          x.visitChildren(tap);
        }
      }

      e.visitChildren(tap);
    }
    e.visitChildren(walk);
  }

  _nav.currentContext!.visitChildElements(walk);
  if (found != null) DefaultTabController.of(found!).animateTo(i);
  await _wait(700);
}

Future<void> settle(EditorModel m) async {
  for (var i = 0; i < 400; i++) {
    await _wait(50);
    if (!m.busy && m.previewImage != null) break;
  }
  check(m.error == null, 'chyba modelu: ${m.error}');
  check(m.previewImage != null, 'nahled se nevykreslil');
}

Future<void> _run() async {
  final base = Platform.isAndroid ? (await getExternalStorageDirectory())! : await getApplicationSupportDirectory();
  outDir = Directory('${base.path}/selftest');
  if (await outDir.exists()) await outDir.delete(recursive: true);
  await outDir.create(recursive: true);
  await _write(false);
  await _wait(1500);

  final m = EditorModel();

  await step('domovska obrazovka', () async {
    await Lang.set('cs');
    await shot('01_home');
    await Lang.set('en');
    await shot('02_home_en');
    final s = MediaQuery.of(_nav.currentContext!).size;
    return 'okno ${s.width.round()}x${s.height.round()}, dokumenty ${(await getApplicationDocumentsDirectory()).path}';
  });

  for (final f in ['photo.jpg', 'photo.png', 'photo.webp', 'photo.heic']) {
    await step('otevrit $f', () async {
      m.activeTool = 0;
      await m.loadImage(await asset(f));
      if (Platform.isWindows && f == 'photo.heic' && m.error != null) return 'bez rozsireni HEIF: ${m.error}';
      // HEIC umi Android az od verze 9
      if (oldAndroid && f == 'photo.heic') {
        check(m.error != null || m.previewImage != null, 'bez obrazku i bez hlasky');
        return 'stary Android, hlaska: ${m.error}';
      }
      await settle(m);
      if (f == 'photo.jpg') {
        check(m.previewH > m.previewW, 'EXIF otoceni se nepouzilo');
        check(m.captureDate?.year == 2024, 'datum z EXIF chybi');
      }
      return '${m.previewW}x${m.previewH}';
    });
  }

  for (var t = 0; t < 4; t++) {
    final name = kTools[t].name;
    await step('$name fotka', () async {
      m.activeTool = t;
      await m.loadImage(await asset('photo.jpg'));
      if (t != 0) m.change((p) => p.look = 2);
      m.change((p) => p.fx.add(FxItem(t == 0 ? 'glow' : 'fgrain')));
      await settle(m);
      await openEditor(m);
      await _wait(2500);
      await shot('1${t}_${name}_editor');
      await tab(1);
      await shot('1${t}_${name}_tab1');
      return '${m.previewW}x${m.previewH}';
    });
    await step('$name vsechny efekty', () async {
      final bad = <String>[];
      // emulator Androidu je pomaly, tam staci vzorek
      final list = [for (var i = 0; i < kFx.length; i++) if (!Platform.isAndroid || i % 5 == t) kFx[i]];
      for (final d in list) {
        m.change((p) => p.fx = [FxItem(d.id)]);
        await settle(m).catchError((Object e) => bad.add('${d.id}: $e'));
      }
      check(bad.isEmpty, bad.join('; '));
      return '${list.length} efektu';
    }, timeout: 240);
    if (t != 0) {
      await step('$name vsechny filtry', () async {
        final n = looksFor(t).length;
        for (var i = 0; i < n; i += Platform.isAndroid ? 8 : 1) {
          m.change((p) => p
            ..fx = []
            ..look = i);
          await settle(m);
        }
        return '$n filtru';
      }, timeout: 240);
    }
    await step('$name text a ikona', () async {
      m.addTextLayer();
      await settle(m);
      m.undo();
      await settle(m);
      return null;
    });
    _nav.currentState!.popUntil((r) => r.isFirst);
    await _wait(500);
  }

  await step('AI vyber objektu', () async => m.detectSubject());

  // exporty fotky
  m.activeTool = 0;
  await m.loadImage(await asset('photo.png'));
  await settle(m);
  File? pngFile;
  await step('export PNG a JPG', () async {
    final src = m.exportSource(1080, startMs: 0);
    final f = await src(0, 0);
    final png = await compute(renderPng, RenderJob(f.rgba, f.w, f.h, m.p.clone(), 1080, extras: m.extras));
    pngFile = await exportPng(png);
    final jpg = await exportJpg(await compute(renderJpg, JpgJob(RenderJob(f.rgba, f.w, f.h, m.p.clone(), 1080), 90)));
    return 'PNG ${await pngFile!.length()} B, JPG ${await jpg.length()} B';
  });
  await step('export GIF z animace', () async {
    final p = m.p.clone()..anim = 1;
    final f = await exportGif(
        source: m.exportSource(320, startMs: 0), params: p, frames: 10, fps: 10, outW: 320, onProgress: (_) {}, cancelled: () => false);
    return '${await f.length()} B';
  });

  // video
  final videos = [('h264.mp4', 640, 360, 150), ('portrait.mp4', 360, 640, 120), ('hevc8.mp4', 640, 360, 90), ('hevc10.mov', 640, 360, 90),
    // jako z Pixelu (HEVC ulozene na lezato s otocenim) a nahravka obrazovky s vyskou mimo nasobky 16
    ('pixel.mp4', 1080, 1920, 90), ('screen.mp4', 1080, 2340, 90)];
  for (final (file, w, h, n) in videos) {
    final hevc = file.startsWith('hevc') || file == 'pixel.mp4';
    await step('video $file otevreni', () async {
      m.activeTool = 0;
      await m.loadVideo(await assetFile(file));
      if (Platform.isWindows && hevc && (m.error ?? '').contains('HEVC')) {
        return 'bez kodeku HEVC srozumitelna hlaska: ${m.error}';
      }
      if (Platform.isAndroid && file == 'hevc10.mov' && m.error != null) {
        return 'emulator neumi 10bitove HEVC, hlaska: ${m.error}';
      }
      if (oldAndroid && file == 'screen.mp4' && m.error != null) return 'emulator Androidu 7 neumi vysku 2340, hlaska: ${m.error}';
      check(m.error == null, 'chyba: ${m.error}');
      check(m.video != null, 'video se neotevrelo');
      final v = m.video!;
      check(v.w == w && v.h == h, 'rozmery ${v.w}x${v.h}, cekal ${w}x$h');
      check((v.fps - 30).abs() < 0.7, 'fps ${v.fps}');
      check((v.durationMs - n * 1000 / 30).abs() < 150, 'delka ${v.durationMs} ms');
      await settle(m);
      return '${v.w}x${v.h}, ${v.durationMs} ms, ${v.fps.toStringAsFixed(2)} fps';
    });
    await step('video $file snimky', () async {
      if (!Platform.isMacOS && !Platform.isIOS && (hevc || oldAndroid) && m.video == null) return 'preskoceno, chybi kodek';
      final v = m.video!;
      final diffs = <String>[];
      var worst = 0;
      var colors = '';
      var colorsOk = true;
      for (final fr in [0, 10, n ~/ 2, 7, n - 5, n ~/ 3, 61, 60]) {
        final f = await VideoFrames.frame(v.path, ((fr + 0.5) * 1000 / 30).round(), 640);
        final r = readFrame(Frame(f.w, f.h, f.rgba));
        final d = (r.frame - fr).abs();
        if (d > worst) worst = d;
        diffs.add('$fr>${r.frame}');
        colors = r.colors;
        colorsOk = colorsOk && r.colorsOk;
      }
      // plynule cteni za sebou (prehravani a export), i se skokem dopredu
      for (final fr in [3, 4, 5, 6, 9, 12, 13, 70, 71, 72]) {
        final f = await VideoFrames.frame(v.path, ((fr + 0.5) * 1000 / 30).round(), 640, seq: true);
        final r = readFrame(Frame(f.w, f.h, f.rgba));
        final d = (r.frame - fr).abs();
        if (d > worst) worst = d;
        diffs.add('s$fr>${r.frame}');
        colors = r.colors;
        colorsOk = colorsOk && r.colorsOk;
      }
      final info = 'snimky ${diffs.join(' ')}, barvy $colors';
      check(worst <= 1, 'spatny snimek: $info');
      check(colorsOk, 'spatne barvy: $info');
      return info;
    });
  }

  await step('strih videa', () async {
    m.activeTool = 0;
    await m.loadVideo(await assetFile('h264.mp4'));
    await settle(m);
    await openEditor(m);
    await _wait(3500);
    m.scrubTo(2000);
    await _wait(1200);
    check(m.splitAtPlayhead(), 'rozdeleni neproslo');
    m.duplicateClipAt(0);
    m.setClipSpeedAt(1, 2);
    m.reverseClipAt(2);
    await _wait(1500);
    check(m.clips.length == 3, 'klipu ${m.clips.length}');
    check((m.seqLengthMs - 6000).abs() < 120, 'delka ${m.seqLengthMs}');
    check(m.filmFrames.isNotEmpty, 'nahledy klipu chybi');
    await shot('20_video_strih');
    await Lang.set('cs');
    await shot('20_video_strih_cz');
    await Lang.set('en');
    return '${m.clips.length} klipy, ${m.seqLengthMs} ms, ${m.filmFrames.length} nahledu';
  });
  await step('prehravani strihu', () async {
    m.scrubTo(0);
    await _wait(800);
    var shown = 0;
    void l() => shown++;
    m.frameTick.addListener(l);
    m.toggleVideoPlay();
    await _wait(3000);
    await shot('20_prehravani');
    m.stopVideo();
    m.frameTick.removeListener(l);
    check(shown > 6, 'jen $shown snimku za 3 s');
    check(m.error == null, 'chyba: ${m.error}');
    return '${(shown / 3.5).toStringAsFixed(1)} snimku za sekundu, nahled ${m.previewW}x${m.previewH}';
  });
  await step('prehravani FILM 1080 s efekty', () async {
    if (oldAndroid) return 'preskoceno';
    final keep = m.p.clone();
    final n = EditorModel();
    n.activeTool = 3;
    await n.loadVideo(await assetFile('screen.mp4'));
    await settle(n);
    n.change((p) => p
      ..look = 0
      ..fx = [FxItem('glow'), FxItem('halation'), FxItem('fgrain'), FxItem('static')]);
    await settle(n);
    check(n.p.animated, 'efekty se u videa nehybou');
    var shown = 0;
    void l() => shown++;
    n.frameTick.addListener(l);
    n.toggleVideoPlay();
    await _wait(2600);
    final size = '${n.previewW}x${n.previewH}';
    n.stopVideo(regrab: false);
    n.frameTick.removeListener(l);
    check(n.error == null, 'chyba: ${n.error}');
    final sw = Stopwatch()..start();
    await exportMp4(source: n.exportSource(1080, startMs: 0), params: n.p.clone(), frames: 45, fps: 30, outW: 1080,
        onProgress: (_) {}, cancelled: () => false);
    final e = (45000 / sw.elapsedMilliseconds).toStringAsFixed(1);
    await n.closeSource();
    n.dispose();
    m.p = keep;
    return 'ukazano $shown za 2,6 s, nahled $size, export 1080 $e snimku za sekundu';
  }, timeout: 180);
  await step('export GIF ze strihu', () async {
    final f = await exportGif(
        source: m.exportSource(320, startMs: 0), params: m.p.clone(), frames: 12, fps: 10, outW: 320, onProgress: (_) {}, cancelled: () => false);
    return '${await f.length()} B';
  });
  File? mp4;
  await step('export MP4 ze strihu', () async {
    // bez ditheru, aby sel precist carovy kod
    final p = Params(tool: 3, pixelSize: 1)..clips = [for (final c in m.clips) c.copy()];
    mp4 = await exportMp4(
        source: m.exportSource(640, startMs: 0), params: p, frames: 60, fps: 30, outW: 640, onProgress: (_) {}, cancelled: () => false);
    final v = await probeVideo(mp4!.path);
    check((v.durationMs - 2000).abs() < 200, 'delka ${v.durationMs}');
    final res = <String>[];
    for (final fr in [5, 30, 55]) {
      final f = await grabVideoFrame(mp4!.path, ((fr + 0.5) * 1000 / 30).round(), 640);
      final r = readFrame(f!);
      res.add('$fr>${r.frame}');
      check((r.frame - fr).abs() <= 1, 'spatny snimek ${res.join(' ')}');
      check(r.colorsOk, 'spatne barvy ${r.colors}');
    }
    return '${await mp4!.length()} B, ${v.w}x${v.h}, ${v.durationMs} ms, ${res.join(' ')}';
  }, timeout: 180);
  await step('okno exportu', () async {
    showModalBottomSheet<void>(
        context: _nav.currentContext!, isScrollControlled: true, backgroundColor: St.panel, builder: (_) => ExportSheet(m));
    await shot('21_export');
    _nav.currentState!.pop();
    await _wait(400);
    return null;
  });
  await step('obrazovka exportu', () async {
    final p = m.p.clone();
    ExportResult? res;
    _nav.currentState!
        .push<ExportResult>(MaterialPageRoute(
            builder: (_) => ExportScreen(
                  aspect: m.previewW / m.previewH,
                  isVideo: true,
                  start: m.previewImage?.clone(),
                  make: (job) => exportMp4(
                      source: m.exportSource(640, startMs: 0),
                      params: p,
                      frames: 120,
                      fps: 30,
                      outW: 640,
                      onProgress: job.progress,
                      onFrame: job.frame,
                      cancelled: () => job.cancelled),
                  actions: (_, __) => const SizedBox(),
                )))
        .then((v) => res = v);
    await _wait(900);
    await shot('22_export_bezi');
    for (var i = 0; i < 300; i++) {
      await _wait(200);
      if (find('Hotovo') || find('Done')) break;
    }
    await shot('23_export_hotovo');
    await _nav.currentState!.maybePop();
    await _wait(600);
    check(res?.file != null, 'bez souboru: ${res?.error}');
    return '${await res!.file!.length()} B';
  }, timeout: 120);
  if (!Platform.isMacOS) {
    // na macOS v CI by cekalo na potvrzeni pristupu k Fotkam
    await step('ulozit do galerie', () async {
      await Gal.putImage(pngFile!.path);
      if (mp4 != null) await Gal.putVideo(mp4!.path);
      return null;
    }, timeout: 40);
  }
  _nav.currentState!.popUntil((r) => r.isFirst);
  await step('historie', () async {
    await m.closeSource();
    check(m.history.isNotEmpty, 'historie je prazdna');
    // nejnovejsi video je z mereni prehravani, strih ma to pred nim
    for (final v in m.history.where((e) => e.isVideo).take(3).toList()) {
      await m.openHistory(v);
      await settle(m);
      if (m.clips.length == 3) break;
    }
    check(m.clips.length == 3, 'strih se z historie nenacetl: ${m.clips.length}');
    await m.closeSource();
    return '${m.history.length} polozek';
  });

  await step('export MP4 1080 na vysku', () async {
    m.activeTool = 3;
    if (oldAndroid) return 'preskoceno';
    await m.loadVideo(await assetFile('screen.mp4'));
    await settle(m);
    final p = Params(tool: 3, pixelSize: 1)..clips = [for (final c in m.clips) c.copy()];
    final sw = Stopwatch()..start();
    final f = await exportMp4(
        source: m.exportSource(1080, startMs: 0), params: p, frames: 45, fps: 30, outW: 1080, onProgress: (_) {}, cancelled: () => false);
    final ms = sw.elapsedMilliseconds;
    final v = await probeVideo(f.path);
    check(v.w == 1080 && v.h == 2340, 'rozmery ${v.w}x${v.h}');
    final res = <String>[];
    for (final fr in [3, 20, 41]) {
      final x = await grabVideoFrame(f.path, ((fr + 0.5) * 1000 / 30).round(), 640);
      final r = readFrame(x!);
      res.add('$fr>${r.frame}');
      check((r.frame - fr).abs() <= 1 && r.colorsOk, 'snimek $fr: ${r.frame} ${r.colors}');
    }
    return '${v.w}x${v.h}, ${v.durationMs} ms, ${res.join(' ')}, ${(45000 / ms).toStringAsFixed(1)} snimku za sekundu';
  }, timeout: 180);

  await step('fotak', () async {
    if (isDesktop) return 'jen na telefonu';
    final key = GlobalKey<CameraPageState>();
    _nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => CameraPage(key: key)));
    Future<void> until(bool Function() f, String what, [int s = 30]) async {
      for (var i = 0; i < s * 10; i++) {
        if (f()) return;
        await _wait(100);
      }
      throw Exception('$what: ${key.currentState?.fail}');
    }

    await until(() => key.currentState != null && (key.currentState!.view.live != null || key.currentState!.fail != null), 'zadny obraz');
    final c = key.currentState!;
    if (c.fail != null) {
      await shot('30_fotak_neni');
      final f = c.fail!;
      _nav.currentState!.pop();
      // simulator iPhonu a emulator Androidu 9 fotak nemaji
      final android9 = Platform.isAndroid && RegExp(r'(^| )9(\.|;| )').hasMatch('${Platform.operatingSystemVersion} ');
      check((Platform.isIOS || android9 || Platform.operatingSystemVersion.contains('PSR1')) && f.code == (Platform.isIOS ? 'none' : 'busy'), 'fotak: ${f.code} $f, ${Platform.operatingSystemVersion}');
      return 'bez fotaku: $f';
    }
    final raw = '${c.view.live!.width}x${c.view.live!.height}';
    await _wait(2500);
    final rawFps = c.liveFps;
    await shot('30_fotak');
    c.setFx(0, 'neon');
    c.setFx(1, 'vhs');
    await _wait(4000);
    final fxFps = c.liveFps;
    final small = '${c.view.live!.width}x${c.view.live!.height}';
    await c.setGhost(await asset('photo.jpg'));
    c.edit(() {
      c.panel = 2;
      c.setup.grid = 5;
      c.setup.points = const [Dot(Offset(0.3, 0.3), 5), Dot(Offset(0.7, 0.62), 5, shape: 4)];
    });
    await _wait(800);
    await shot('31_fotak_overlay');
    c.setZoom(2);
    c.setEv(1);
    c.focusAt(const Offset(0.4, 0.6));
    c.lockFocusAt(const Offset(0.3, 0.4));
    await _wait(500);
    c.focusAt(const Offset(0.7, 0.3)); // se zamcenou ostrosti jen jas
    check(c.view.focus == const Offset(0.3, 0.4) && c.view.expo == const Offset(0.7, 0.3), 'oddeleni ostrosti a jasu');
    c.setAeLock(true);
    c.edit(() => c.setup
      ..dotLink = true
      ..dots = [for (var i = 0; i < 9; i++) Dot(Offset(0.2 + i * 0.07, 0.8 - (i < 5 ? i : 8 - i) * 0.1), i ~/ 5)]);
    await _wait(1200);
    await shot('31_fotak_zamek');
    // vodovaha a hlidani uhlu ze skutecnych cidel
    c.edit(() {
      c.panel = 5;
      c.setup
        ..level = true
        ..tube = true
        ..bubble = true
        ..degrees = true;
    });
    c.setTilt(true);
    c.holdAngle();
    await _wait(700);
    final pose = c.view.pose;
    if (Platform.isAndroid) {
      check(pose != null, 'poloha telefonu chybi');
      final up = pose!.upX * pose.upX + pose.upY * pose.upY + pose.upZ * pose.upZ;
      check((up - 1).abs() < 0.01, 'smer nahoru ma delku $up');
      check(c.view.tilt?.level == true, 'telefon stoji, uhel ma sedet: ${c.view.tilt?.aim} ${c.view.tilt?.roll}');
    }
    final tilt = pose == null ? 'bez polohy' : 'sklon ${pose.pitch(false).toStringAsFixed(1)} naklon ${pose.roll?.toStringAsFixed(1)} gyro ${pose.gyro}';
    await shot('31_fotak_naklon');
    c.setTilt(false);
    c.unlock();
    c.toggleLock();
    await _wait(800);
    c.shoot();
    await until(() => c.shots.isNotEmpty && !c.shots.last.busy, 'fotka', 90);
    check(c.shots.last.error == null, 'fotka: ${c.shots.last.error}');
    final done = await compute(decodeToFrame, DecodeJob(await File(c.shots.last.file!).readAsBytes(), 0));
    final src = await compute(decodeToFrame, DecodeJob(await File(c.shots.last.original).readAsBytes(), 0));
    check((done.w / done.h - src.w / src.h).abs() < 0.02, 'pomer stran ${done.w}x${done.h} z ${src.w}x${src.h}');
    c.flip();
    await _wait(3000);
    check(c.fail == null, 'predni: ${c.fail}');
    c.openShots();
    await _wait(1500);
    await shot('32_fotak_fotky');
    _nav.currentState!.popUntil((r) => r.isFirst);
    await _wait(800);
    return 'obraz $raw ${rawFps.toStringAsFixed(1)} fps, s efekty $small ${fxFps.toStringAsFixed(1)} fps, fotka ${src.w}x${src.h} > ${done.w}x${done.h}, $tilt';
  }, timeout: 180);

  await _write(true);
  debugPrint('SELFTEST DONE');
  if (isDesktop) exit(0);
}
