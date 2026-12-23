import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:video_frames/video_frames.dart';

import '../engine/algos.dart';
import '../engine/edits.dart';
import '../engine/frame.dart';
import '../engine/fx.dart';
import '../engine/palettes.dart';
import '../engine/looks.dart';
import '../engine/pipeline.dart';
import '../engine/svg.dart';

// ---------- Prace s obrazky v isolate ----------

class DecodeJob {
  final Uint8List bytes;
  final int maxSide; // 0 = bez zmenseni
  const DecodeJob(this.bytes, this.maxSide);
}

Frame decodeToFrame(DecodeJob j) {
  var im = img.decodeImage(j.bytes);
  if (im == null) throw Exception('Obrázek nelze načíst');
  im = img.bakeOrientation(im);
  final longest = im.width > im.height ? im.width : im.height;
  if (j.maxSide > 0 && longest > j.maxSide) {
    im = img.copyResize(
      im,
      width: im.width >= im.height ? j.maxSide : null,
      height: im.height > im.width ? j.maxSide : null,
      interpolation: img.Interpolation.average,
    );
  }
  final rgba = im.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba);
  return Frame(im.width, im.height, Uint8List.fromList(rgba));
}

/// Formaty, ktere neumi balicek image (hlavne HEIC z iPhonu), nacte system
/// a prevedou se na PNG. Ostatni soubory se vrati beze zmeny.
Future<Uint8List> ensureReadable(Uint8List bytes) async {
  if (img.findDecoderForData(bytes) != null) return bytes;
  try {
    final codec = await ui.instantiateImageCodec(bytes).timeout(const Duration(seconds: 10));
    final im = (await codec.getNextFrame()).image;
    final d = await im.toByteData(format: ui.ImageByteFormat.png);
    im.dispose();
    codec.dispose();
    if (d != null) return d.buffer.asUint8List();
  } catch (_) {}
  throw Exception('Tenhle formát fotky neumím otevřít. Zkus JPG nebo PNG.');
}

Uint8List encodePngFrame(Frame f) {
  final im = img.Image.fromBytes(
      width: f.w, height: f.h, bytes: f.rgba.buffer, numChannels: 4);
  return Uint8List.fromList(img.encodePng(im));
}

Uint8List renderPng(RenderJob j) => encodePngFrame(renderFrame(j));

/// H.264 vyzaduje sude rozmery.
Frame renderEven(RenderJob j) {
  final f = renderFrame(j);
  final w = f.w & ~1, h = f.h & ~1;
  if (w == f.w && h == f.h) return f;
  final out = Frame.blank(w, h);
  for (var y = 0; y < h; y++) {
    out.rgba.setRange(y * w * 4, (y + 1) * w * 4, f.rgba, y * f.w * 4);
  }
  return out;
}

class GifJob {
  final List<Frame> frames;
  final int fps;
  const GifJob(this.frames, this.fps);
}

Uint8List encodeGif(GifJob j) {
  final enc = img.GifEncoder(
    repeat: 0,
    numColors: 256,
    quantizerType: img.QuantizerType.octree,
    dither: img.DitherKernel.none,
  );
  final cs = (100 / j.fps).round();
  for (final f in j.frames) {
    final im = img.Image.fromBytes(
        width: f.w, height: f.h, bytes: f.rgba.buffer, numChannels: 4);
    enc.addFrame(im, duration: cs < 2 ? 2 : cs);
  }
  final out = enc.finish();
  if (out == null) throw Exception('GIF se nepodařilo vytvořit');
  return Uint8List.fromList(out);
}

// ---------- Video ----------

class VideoInfo {
  final String path;
  final int durationMs;
  final int w;
  final int h;
  final double fps; // 0 = nezname
  const VideoInfo(this.path, this.durationMs, this.w, this.h, [this.fps = 0]);
}

bool get isDesktop => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// Docasna slozka. Na Macu ji system sam nevytvori, proto se vzdy zalozi.
Future<Directory> tempDir() async {
  final d = await getTemporaryDirectory();
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

Future<VideoInfo> probeVideo(String path) async {
  final m = await VideoFrames.open(path).timeout(const Duration(seconds: 20));
  if (m.w <= 0 || m.h <= 0) throw Exception('Video se nepodařilo otevřít');
  return VideoInfo(path, m.ms, m.w, m.h, m.fps);
}

Future<void> _frameQueue = Future.value();

/// Snimek z videa v case [ms], siroky nejvys [maxW]. Pozadavky jdou postupne za sebou.
/// Kdyz se nepovede, vrati null.
Future<Frame?> grabVideoFrame(String path, int ms, int maxW) {
  final done = Completer<Frame?>();
  _frameQueue = _frameQueue.then((_) async {
    try {
      // zaseknuty snimek nesmi zastavit celou frontu
      final f = await VideoFrames.frame(path, ms, maxW).timeout(const Duration(seconds: 15));
      done.complete(Frame(f.w, f.h, f.rgba));
    } catch (_) {
      done.complete(null);
    }
  });
  return done.future;
}

/// Zavre video, ze ktereho se braly snimky.
Future<void> releaseVideoGrabber() async {
  try {
    await VideoFrames.close();
  } catch (_) {}
}

// ---------- Export ----------

class ExportCancelled implements Exception {}

typedef SourceAt = Future<Frame> Function(int index, int ms);
typedef ProgressCb = void Function(double v);

Future<Frame> _render(SourceAt src, Params p, int i0, int n, int fps, int outW, SceneExtras? extras) async {
  // snimkova frekvence: snimek se drzi, pohyb je trhany jako u stare kamery
  final i = heldIndex(p, i0, fps);
  final ms = (i * 1000 / fps).round();
  final f = await src(i, ms);
  return compute(
    renderEven,
    RenderJob(f.rgba, f.w, f.h, p.clone(), outW,
        index: i, time: ms / 1000.0, phase: n <= 1 ? 0 : i / n, extras: extras),
  );
}

/// Kolik snimku se pocita najednou. Velke snimky zaberou hodne pameti, proto jich je min.
int _lanes(int outW, double aspect) {
  final big = outW * outW * aspect > 4500000;
  return clampInt(Platform.numberOfProcessors - 2, 1, big ? 2 : 4);
}

/// Vykresli vsechny snimky na vice jadrech a preda je do [use] ve spravnem poradi.
Future<void> _renderAll(SourceAt src, Params p, int frames, int fps, int outW, SceneExtras? extras,
    bool Function() cancelled, Future<void> Function(int i, Frame f) use) async {
  final ahead = <Future<Frame>>[];
  var next = 0;
  var lanes = 1; // prvni snimek ukaze rozmery
  try {
    for (var i = 0; i < frames; i++) {
      while (next < frames && ahead.length < lanes) {
        ahead.add(_render(src, p, next++, frames, fps, outW, extras)..ignore());
      }
      final f = await ahead.removeAt(0);
      if (cancelled()) throw ExportCancelled();
      await use(i, f);
      if (i == 0) lanes = _lanes(f.w, f.h / f.w);
    }
  } finally {
    // rozdelane snimky nechat dobehnout, aby nesahaly na zavrene video
    for (final f in ahead) {
      try {
        await f;
      } catch (_) {}
    }
  }
}

Future<File> exportGif({
  required SourceAt source,
  required Params params,
  required int frames,
  required int fps,
  required int outW,
  required ProgressCb onProgress,
  required bool Function() cancelled,
  SceneExtras? extras,
}) async {
  final list = <Frame>[];
  await _renderAll(source, params, frames, fps, outW, extras, cancelled, (i, f) async {
    list.add(f);
    onProgress(0.9 * (i + 1) / frames);
  });
  if (cancelled()) throw ExportCancelled();
  final bytes = await compute(encodeGif, GifJob(list, fps));
  final dir = await tempDir();
  final file = File('${dir.path}/MLAB_${DateTime.now().millisecondsSinceEpoch}.gif');
  await file.writeAsBytes(bytes);
  onProgress(1);
  return file;
}

Future<File> exportMp4({
  required SourceAt source,
  required Params params,
  required int frames,
  required int fps,
  required int outW,
  required ProgressCb onProgress,
  required bool Function() cancelled,
  SceneExtras? extras,
}) async {
  final dir = await tempDir();
  final path = '${dir.path}/MLAB_${DateTime.now().millisecondsSinceEpoch}.mp4';
  var started = false;
  try {
    await _renderAll(source, params, frames, fps, outW, extras, cancelled, (i, f) async {
      if (!started) {
        started = true;
        await _mp4Start(path, f, fps);
      }
      await SystemMp4.addFrame(f.rgba);
      onProgress((i + 1) / frames);
    });
  } catch (e) {
    if (started) {
      try {
        await SystemMp4.finish();
      } catch (_) {}
    }
    rethrow;
  }
  await SystemMp4.finish();
  return File(path);
}

Future<void> _mp4Start(String path, Frame f, int fps) => SystemMp4.start(
    path: path,
    width: f.w,
    height: f.h,
    fps: fps,
    bitrate: clampInt((f.w * f.h * fps * 0.2).round(), 1000000, 30000000));

Future<File> exportPng(Uint8List bytes) async {
  final dir = await tempDir();
  final file = File('${dir.path}/MLAB_${DateTime.now().millisecondsSinceEpoch}.png');
  await file.writeAsBytes(bytes);
  return file;
}

// ---------- SVG a davka ----------

class SvgJob {
  final RenderJob job;
  final bool transparentBg;
  const SvgJob(this.job, this.transparentBg);
}

/// Vektorova verze: kazdy dither pixel zustane ctvercem, bez efektu.
String renderSvg(SvgJob j) {
  final grid = renderGrid(j.job);
  final cell = max(1, (j.job.outW / grid.w).round());
  return gridToSvg(grid, cell: cell, transparentBg: j.transparentBg);
}

Future<File> exportSvg(String svg) async {
  final dir = await tempDir();
  final file = File('${dir.path}/MLAB_${DateTime.now().millisecondsSinceEpoch}.svg');
  await file.writeAsString(svg);
  return file;
}

/// Zpracuje jednu fotku z bajtu do PNG souboru v docasne slozce.
Future<File> renderStillToFile({
  required Uint8List bytes,
  required Params params,
  required int outW,
}) async {
  final f = await compute(decodeToFrame, DecodeJob(bytes, outW));
  final png = await compute(renderPng, RenderJob(f.rgba, f.w, f.h, params, outW));
  return exportPng(png);
}

// ---------- Miniatury a pohled pro masku ----------

class ThumbJob {
  final Uint8List rgba;
  final int w;
  final int h;
  final Params params;
  final bool algos; // true = vsechny algoritmy, false = vsechny efekty
  final SceneExtras? extras;
  const ThumbJob(this.rgba, this.w, this.h, this.params, this.algos, {this.extras});
}

/// Vyrenderuje miniaturu pro kazdy algoritmus nebo efekt s aktualnim nastavenim.
List<Uint8List> renderThumbs(ThumbJob j) {
  final p = j.params;
  final tw = clampInt((900 / max(0.5, p.pixelSize)).round(), 60, 200);
  final th = max(1, (tw * j.h / j.w).round());
  final small = resizeBox(Frame(j.w, j.h, j.rgba), tw, th);
  final out = <Uint8List>[];
  if (j.algos) {
    for (var a = 0; a < kAlgos.length; a++) {
      final q = p.clone()
        ..algo = a
        ..fx = [];
      out.add(encodePngFrame(renderFrame(RenderJob(small.rgba, tw, th, q, tw))));
    }
  } else {
    for (final d in kFx) {
      final q = p.clone();
      q.fx.add(FxItem(d.id));
      out.add(encodePngFrame(renderFrame(RenderJob(small.rgba, tw, th, q, tw))));
    }
  }
  return out;
}

Uint8List renderSourcePng(RenderJob j) => encodePngFrame(renderSourceView(j));

/// Miniatury v jednom behu isolate.
/// DITHR: algoritmy, efekty, palety. Filmove nastroje: efekty a pak filmove vzhledy.
List<Uint8List> renderAllThumbs(ThumbJob j) => j.params.tool == 0
    ? [
        ...renderThumbs(ThumbJob(j.rgba, j.w, j.h, j.params, true)),
        ...renderThumbs(ThumbJob(j.rgba, j.w, j.h, j.params, false)),
        ...renderPaletteThumbs(j),
      ]
    : [
        ...renderThumbs(ThumbJob(j.rgba, j.w, j.h, j.params, false)),
        ...renderLookThumbs(j),
      ];

/// Miniatura pro kazdy filmovy vzhled aktualniho nastroje.
List<Uint8List> renderLookThumbs(ThumbJob j) {
  final p = j.params;
  const tw = 200;
  final th = max(1, (tw * j.h / j.w).round());
  final small = resizeBox(Frame(j.w, j.h, j.rgba), tw, th);
  final looks = looksFor(p.tool);
  return [
    for (var i = 0; i < looks.length; i++)
      encodePngFrame(renderFrame(RenderJob(
          small.rgba,
          tw,
          th,
          p.clone()
            ..look = i
            ..lookAmount = 1
            ..fx = [],
          tw)))
  ];
}

/// Miniatura pro kazdou predvolenou paletu s aktualnim algoritmem.
List<Uint8List> renderPaletteThumbs(ThumbJob j) {
  final p = j.params;
  final tw = clampInt((900 / max(0.5, p.pixelSize)).round(), 60, 200);
  final th = max(1, (tw * j.h / j.w).round());
  final small = resizeBox(Frame(j.w, j.h, j.rgba), tw, th);
  return [
    for (var i = 0; i < kPalettes.length; i++)
      encodePngFrame(renderFrame(RenderJob(
          small.rgba,
          tw,
          th,
          p.clone()
            ..palette = i
            ..custom = null
            ..fx = [],
          tw)))
  ];
}

/// Pocet snimku pohybliveho nahledu animace.
const int kAnimThumbFrames = 8;

/// Pro kazdou animaci kratka smycka snimku, poradi: animace po animaci.
List<Uint8List> renderAnimThumbs(ThumbJob j) {
  final p = j.params;
  final tw = clampInt((900 / max(0.5, p.pixelSize)).round(), 60, 150);
  final th = max(1, (tw * j.h / j.w).round());
  final small = resizeBox(Frame(j.w, j.h, j.rgba), tw, th);
  final out = <Uint8List>[];
  for (var a = 0; a < kAnimModes.length; a++) {
    final q = p.clone()
      ..anim = a
      ..animAmount = p.animAmount < 0.15 ? 0.5 : p.animAmount;
    for (var f = 0; f < kAnimThumbFrames; f++) {
      out.add(encodePngFrame(renderFrame(RenderJob(small.rgba, tw, th, q, tw,
          index: f, time: f / 10.0, phase: f / kAnimThumbFrames))));
    }
  }
  return out;
}

/// Pocet snimku smycky v hlavnim nahledu.
const int kLoopFrames = 12;

/// Smycka animace pro hlavni nahled ve stejnem rozliseni jako nahled.
List<Uint8List> renderLoop(ThumbJob j) {
  final out = <Uint8List>[];
  final cache = <int, Uint8List>{};
  for (var f0 = 0; f0 < kLoopFrames; f0++) {
    final f = heldIndex(j.params, f0, 10);
    out.add(cache[f] ??= encodePngFrame(renderFrame(RenderJob(j.rgba, j.w, j.h, j.params, 900,
        index: f, time: f / 10.0, phase: f / kLoopFrames, extras: j.extras))));
  }
  return out;
}


/// Nahledy hotovych uprav (GRAIN Edits). Vyrez a otoceni zustanou jako na fotce.
List<Uint8List> renderEditThumbs(ThumbJob j) {
  final p = j.params;
  const tw = 150;
  final th = max(1, (tw * j.h / j.w).round());
  final small = resizeBox(Frame(j.w, j.h, j.rgba), tw, th);
  return [
    for (final e in kGrainEdits)
      encodePngFrame(renderFrame(RenderJob(
          small.rgba,
          tw,
          th,
          e.build()
            ..rot = p.rot
            ..flipH = p.flipH
            ..flipV = p.flipV
            ..aspect = p.aspect
            ..zoom = p.zoom
            ..panX = p.panX
            ..panY = p.panY
            ..straighten = p.straighten,
          tw)))
  ];
}

/// JPEG s volitelnou kvalitou (mensi soubory nez PNG).
Uint8List encodeJpgFrame(Frame f, int quality) {
  final im = img.Image.fromBytes(width: f.w, height: f.h, bytes: f.rgba.buffer, numChannels: 4);
  return Uint8List.fromList(img.encodeJpg(im, quality: quality));
}

class JpgJob {
  final RenderJob job;
  final int quality;
  const JpgJob(this.job, this.quality);
}

Uint8List renderJpg(JpgJob j) => encodeJpgFrame(renderFrame(j.job), j.quality);

Future<File> exportJpg(Uint8List bytes) async {
  final dir = await tempDir();
  final f = File('${dir.path}/MLAB_${DateTime.now().millisecondsSinceEpoch}.jpg');
  await f.writeAsBytes(bytes);
  return f;
}
