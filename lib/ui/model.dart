import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:subject_mask/subject_mask.dart';

import '../engine/algos.dart';
import '../engine/edits.dart';
import '../engine/grade.dart';
import '../engine/frame.dart';
import '../engine/fx.dart';
import '../engine/looks.dart';
import '../engine/mask.dart';
import '../engine/palettes.dart';
import '../engine/pipeline.dart';
import '../engine/timeline.dart';
import '../l10n.dart';
import '../media/media.dart';
import '../media/render_pool.dart';
import '../media/render_worker.dart';
import 'text_render.dart';

class _ExtractJob {
  final Frame f;
  final int count;
  const _ExtractJob(this.f, this.count);
}

List<int> _extractJob(_ExtractJob j) {
  final small = resizeBox(j.f, 48, clampInt((48 * j.f.h / j.f.w).round(), 1, 4096));
  return extractPalette(small.rgba, j.count);
}

/// Odkaz na masku: druh ('fx' nebo 'layer') a poradi.
typedef MaskRef = (String, int);

List<Float32List> _outlineJob((RenderJob?, Mask, int, int) j) {
  final (job, mask, w, h) = j;
  if (job != null) return maskOutline(renderMaskShape(job, mask));
  // malovana maska nepotrebuje fotku
  final f = Frame.blank(w, h);
  final a = maskAlpha(mask, f);
  for (var i = 0; i < a.length; i++) {
    f.rgba[i * 4] = clamp255(a[i] * 255);
  }
  return maskOutline(f);
}

class HistoryItem {
  final String id;
  final File source;
  final bool isVideo;
  final Uint8List? thumb;
  final int tool; // ve kterem nastroji MLAB vznikla
  HistoryItem({required this.id, required this.source, required this.isVideo, this.thumb, this.tool = 0});
}

class UserPreset {
  final String name;
  final Params params;
  UserPreset(this.name, this.params);
}

class EditorModel extends ChangeNotifier {
  // cisty zacatek: zadne efekty, uzivatel jde postupne barvy, styl, upravy, orez, efekty
  Params _p = Params();
  Params get p => _p..video = video != null; // u videa se efekty hybou samy
  set p(Params v) => _p = v;

  Uint8List? stillBytes; // puvodni soubor fotky
  VideoInfo? video;
  Frame? _src; // zdroj pro nahled
  Uint8List? originalPng;
  /// Hlavni nahled jako obrazek pro GPU (bez PNG, kvuli rychlosti).
  ui.Image? previewImage;
  int previewW = 0;
  int previewH = 0;

  /// Vrstva vybrana na platne (zelenym ramem), da se tahat a menit dvema prsty.
  String? selLayer;

  final _worker = RenderWorker();
  Frame? _sentSrc;
  String? _sentExtrasSig;
  bool _rendering = false;
  bool _renderAgain = false;

  int scrubMs = 0;
  bool busy = false;
  bool showOriginal = false;
  bool playing = false;
  int animIndex = 0;
  String? error;
  List<UserPreset> userPresets = [];
  List<Uint8List>? algoThumbs;
  List<Uint8List>? fxThumbs;
  List<Uint8List>? paletteThumbs;
  List<Uint8List>? lookThumbs; // filmove vzhledy (GRAIN, INFRA, FILM)

  /// Nastroj, ve kterem se otevre dalsi nova fotka nebo video.
  int activeTool = 0;

  List<Uint8List>? editThumbs; // nahledy hotovych uprav (GRAIN)
  String? _editKey;
  bool _editBusy = false;

  DateTime? captureDate; // datum porizeni fotky z EXIF
  Frame? _lastFrame; // posledni nahled pro kapatko
  void Function(int color)? pickColor; // kapatko: dalsi klepnuti do obrazku vybere barvu

  bool compare = false; // porovnani pred a po
  double compareX = 0.5;
  Uint8List? compareImage;
  String? _compareKey;

  bool grainDark = false; // GRAIN v tmavem vzhledu
  final Map<int, Params> _lastEdits = {}; // posledni uprava v kazdem nastroji
  List<List<Uint8List>>? animThumbs;
  bool _animDirty = true;
  bool _animBusy = false;
  Set<String> favorites = {}; // klice typu pal:3, fx:glow, algo:5, anim:6
  Set<String> favOnly = {}; // kategorie, kde je zapnuty filtr Oblibene
  bool hideHoldHint = false; // uzivatel zvolil Uz neukazovat
  bool showHoldHint = false;
  int styleView = 0; // 0 = celkovy styl, 1 = masky
  List<HistoryItem> history = [];
  static const maxPins = 6;
  List<String> pins = []; // pripnute polozky historie, drzi se nahore
  String? _currentId;

  int _token = 0;
  Timer? _scrubTimer;
  Timer? _saveTimer;
  Timer? _play;
  Timer? _thumbTimer;
  int _thumbToken = 0;

  final List<Params> _undo = [];
  final List<Params> _redo = [];
  DateTime _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);

  bool get hasSource => _src != null;
  bool get isVideo => video != null;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  EditorModel() {
    _init();
  }

  Future<void> _init() async {
    await _loadPrefs();
    await _loadLastEdits();
    await _loadFavs();
    await _loadPresets();
    await _loadPins();
    await _loadHistory();
    await _loadCopied();
  }

  // ----- zdroj -----

  void _resetForNew() {
    // cisty zacatek v aktivnim nastroji, filmove nastroje bez ditheru a v plnem rozliseni
    p = Params(tool: activeTool, pixelSize: activeTool == 0 ? 3 : 1);
    _undo.clear();
    _redo.clear();
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> loadImage(Uint8List bytes, {String? historyId}) async {
    if (historyId == null) _resetForNew();
    if (historyId == null) _clearScene();
    _stopPlay();
    _vpToken++;
    videoPlaying = false;
    _clearFilmstrip();
    video = null;
    _clearThumbs();
    await _guard(() async {
      captureDate = _exifDate(bytes);
      bytes = await ensureReadable(bytes);
      stillBytes = bytes;
      _src = await compute(decodeToFrame, DecodeJob(bytes, 1400));
      originalPng = await compute(encodePngFrame, _src!);
      _clearPreview();
      animIndex = 0;
      showHoldHint = !hideHoldHint;
      _currentId = historyId ?? await _newHistory(bytes: bytes);
    });
    if (error != null) return _openFailed();
    await render();
  }

  Future<void> loadVideo(String path, {String? historyId}) async {
    if (historyId == null) _resetForNew();
    if (historyId == null) _clearScene();
    _stopPlay();
    stillBytes = null;
    _currentId = historyId;
    _clearThumbs();
    await _guard(() async {
      var src = path;
      if (historyId == null) {
        _currentId = await _newHistory(videoPath: path);
        final copied = await _historySource(_currentId!);
        if (copied != null) src = copied.path;
      } else {
        _currentId = historyId;
      }
      final info = await probeVideo(src);
      video = info;
      // strih z historie zustane, novy video zacina jako jeden klip
      p.clips = sanitizeClips(p.clips, info.durationMs);
      selClip = -1;
      scrubMs = 0;
      await _grabPreviewFrame();
    });
    if (error != null) return _openFailed(isNew: historyId == null);
    await render();
    _buildFilmstrip();
  }

  /// Soubor nejde otevrit: na platne zustane jen duvod, zadny stary obrazek.
  Future<void> _openFailed({bool isNew = false}) async {
    final id = _currentId;
    _src = null;
    video = null;
    stillBytes = null;
    originalPng = null;
    _currentId = null;
    _clearPreview();
    notifyListeners();
    if (isNew && id != null) {
      try {
        await (await _historyDir(id)).delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Zavre aktualni fotku a vrati se na uvodni obrazovku s historii.
  Future<void> closeSource() async {
    _token++;
    selLayer = null;
    pickColor = null;
    compare = false;
    compareImage = null;
    _compareKey = null;
    _stopPlay();
    _vpToken++;
    videoPlaying = false;
    _clearFilmstrip();
    await _rememberLastEdit();
    await _saveLast();
    _src = null;
    if (video != null) releaseVideoGrabber();
    video = null;
    stillBytes = null;
    _clearPreview();
    originalPng = null;
    error = null;
    _currentId = null;
    _clearThumbs();
    notifyListeners();
    await _loadHistory();
  }

  void _clearThumbs() {
    _thumbToken++;
    algoThumbs = null;
    fxThumbs = null;
    paletteThumbs = null;
    lookThumbs = null;
    editThumbs = null;
    _editKey = null;
    animThumbs = null;
    _animDirty = true;
  }

  Future<void> _grabPreviewFrame() async {
    final v = video!;
    final f = await grabVideoFrame(v.path, sourceMsAt(p.clips, scrubMs), 900);
    if (f == null) throw Exception('Snímek z videa se nepodařilo načíst');
    _src = f;
    originalPng = await compute(encodePngFrame, f);
  }

  /// Posune playhead na cas [ms] ve strihu a nacte snimek pod nim.
  /// Behem tahani se prubezne ukazuje maly nahled, po zastaveni plna kvalita.
  Future<void> scrubTo(int ms, {int delayMs = 120}) async {
    if (video == null) return;
    if (videoPlaying) stopVideo(regrab: false);
    scrubMs = clampInt(ms, 0, max(0, seqLengthMs - 1));
    notifyListeners();
    _scrubTimer?.cancel();
    final wait = max(delayMs, _dragging ? 220 : delayMs);
    _scrubTimer = Timer(Duration(milliseconds: wait), () async {
      _dragging = false;
      while (_quick) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      if (_gone) return;
      _previewOut = _fullOut;
      await _guard(_grabPreviewFrame);
      await render();
    });
    // dalsi posun hned po minulem: uzivatel osu taha
    final now = DateTime.now();
    if (now.difference(_lastScrubAt) < const Duration(milliseconds: 200)) {
      _dragging = true;
      if (proxy) _quickFrame();
    }
    _lastScrubAt = now;
  }

  DateTime _lastScrubAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _dragging = false;
  bool _quick = false;

  Future<void> _quickFrame() async {
    final v = video;
    if (_quick || v == null) return;
    _quick = true;
    try {
      while (_dragging && !_gone && video == v) {
        final at = scrubMs;
        final f = await grabVideoFrame(v.path, sourceMsAt(p.clips, at), _proxyWidth);
        if (f == null || !_dragging || video != v) break;
        _src = f;
        _previewOut = _proxyWidth;
        await render();
        while (_rendering) {
          await Future<void>.delayed(const Duration(milliseconds: 4));
        }
        if (scrubMs == at) break;
      }
    } catch (_) {
    } finally {
      _quick = false;
    }
  }

  // ----- proxy: pri prehravani a tahani se pocita mensi obraz -----

  /// Zapnute proxy = plynule prehravani, vypnute = plna kvalita nahledu.
  bool proxy = true;
  static const int _fullOut = 900;
  int _previewOut = _fullOut;
  double _proxyLevel = 0.5; // meni se podle toho, jak zarizeni stiha

  /// Sirka proxy obrazu: podle poctu pixelu, aby lezate i stojate video stalo stejne.
  int get _proxyWidth {
    if (!proxy) return _fullOut;
    final v = video;
    final ratio = v == null || v.h == 0 ? 1.0 : v.w / v.h;
    final w = clampInt((sqrt(720 * 1280 * ratio) * _proxyLevel / 2).round() * 2, 200, _fullOut);
    // dither musi mit stejne velke body jako v exportu
    return p.tool == 0 ? max(w, clampInt((900 / max(0.5, p.pixelSize)).round(), 1, _fullOut)) : w;
  }

  void setProxy(bool on) {
    proxy = on;
    final again = videoPlaying;
    if (again) stopVideo(regrab: false);
    notifyListeners();
    if (again) _playVideo();
  }

  // ----- strih videa: casova osa jako v DaVinci Resolve -----

  /// Vybrany klip na casove ose, -1 zadny.
  int selClip = -1;
  bool videoPlaying = false;
  int _vpToken = 0;

  /// Poradi, cas a faze snimku pod playheadem: zastaveny nahled je stejny jako snimek v exportu.
  int get frameIndex {
    final v = video;
    if (v == null) return animIndex;
    final fps = v.fps < 1 ? 30.0 : v.fps;
    return heldIndex(p, (scrubMs * fps / 1000).round(), fps);
  }

  double get frameTime => video == null ? animIndex / 10.0 : scrubMs / 1000;
  double get framePhase => video == null ? (animIndex % 24) / 24.0 : scrubMs / max(1, seqLengthMs);

  /// Nahledy zdrojoveho videa pro klipy (filmstrip), klic = cas / filmStepMs.
  final Map<int, ui.Image> filmFrames = {};
  final filmTick = ValueNotifier<int>(0);
  int filmStepMs = 1000;
  int _filmToken = 0;

  List<VClip> get clips => p.clips;
  int get seqLengthMs => video == null ? 0 : max(1, seqLength(p.clips));

  /// Snimkova frekvence pro casovy kod a krokovani po snimcich.
  static const int timelineFps = 30;

  void selectClip(int i) {
    selClip = (i == selClip) ? -1 : i;
    notifyListeners();
  }

  /// Klip pod playheadem.
  int get clipUnderPlayhead => clipAt(p.clips, scrubMs).index;

  void _editClips(List<VClip> Function(List<VClip>) f, {bool snapshot = true, bool regrab = true}) {
    if (video == null) return;
    if (videoPlaying) stopVideo(regrab: false);
    if (snapshot) _snapshot(force: true);
    p.clips = f(p.clips);
    if (selClip >= p.clips.length) selClip = p.clips.length - 1;
    scrubMs = clampInt(scrubMs, 0, max(0, seqLengthMs - 1));
    notifyListeners();
    _scheduleSave();
    if (regrab) scrubTo(scrubMs, delayMs: 60);
  }

  /// Strih (Blade) v miste playheadu. Vrati false, kdyz je playhead moc blizko kraje klipu.
  bool splitAtPlayhead() {
    final before = p.clips.length;
    final at = clipUnderPlayhead;
    final next = splitAt(p.clips, scrubMs);
    if (next.length == before) return false;
    _editClips((_) => next, regrab: false);
    selClip = at + 1;
    notifyListeners();
    return true;
  }

  void duplicateClipAt(int i) {
    if (i < 0) return;
    _editClips((c) => duplicateClip(c, i));
    selClip = i + 1;
    notifyListeners();
  }

  void deleteClipAt(int i) {
    if (i < 0 || p.clips.length <= 1) return;
    _editClips((c) => deleteClip(c, i));
    selClip = -1;
    notifyListeners();
  }

  void moveClipTo(int from, int to) {
    if (from == to) return;
    _editClips((c) => moveClip(c, from, to));
    selClip = clampInt(to, 0, p.clips.length - 1);
    notifyListeners();
  }

  void setClipSpeedAt(int i, double s) => _editClips((c) => setClipSpeed(c, i, s));

  void reverseClipAt(int i) => _editClips((c) => reverseClip(c, i));

  /// Zacatek tahani uchytu: jeden krok pro Zpet za cele tahani.
  void beginTrim() {
    if (videoPlaying) stopVideo(regrab: false);
    _snapshot(force: true);
  }

  /// Orez okraje klipu [i] o [deltaSeqMs] (posun prstu na casove ose) od puvodniho stavu [orig].
  /// V nahledu je videt snimek na upravovanem okraji, playhead zustava na miste.
  void trimEdge(int i, VClip orig, bool left, int deltaSeqMs) {
    if (video == null || i < 0 || i >= p.clips.length) return;
    final d = (deltaSeqMs * orig.speed).round();
    int? a, b;
    if (!orig.reverse) {
      if (left) {
        a = orig.inMs + d;
      } else {
        b = orig.outMs + d;
      }
    } else {
      if (left) {
        b = orig.outMs - d;
      } else {
        a = orig.inMs - d;
      }
    }
    final base = [...p.clips];
    base[i] = orig.copy();
    _editClips((_) => trimClip(base, i, video!.durationMs, inMs: a, outMs: b), snapshot: false, regrab: false);
    final c = p.clips[i];
    final edge = left ? (c.reverse ? c.outMs - 1 : c.inMs) : (c.reverse ? c.inMs : c.outMs - 1);
    _previewSourceAt(edge);
  }

  /// Konec tahani uchytu: nahled se vrati na snimek pod playheadem.
  void endTrim() => scrubTo(scrubMs, delayMs: 30);

  void _previewSourceAt(int srcMs) {
    _scrubTimer?.cancel();
    _scrubTimer = Timer(const Duration(milliseconds: 70), () async {
      final v = video;
      if (v == null) return;
      try {
        final f = await grabVideoFrame(v.path, srcMs, 640);
        if (f == null || video != v) return;
        _src = f;
        await render();
      } catch (_) {}
    });
  }

  /// Jeden snimek dopredu nebo dozadu.
  void stepFrame(int n) => scrubTo(scrubMs + (n * 1000 / timelineFps).round(), delayMs: 40);

  /// Skok na predchozi nebo dalsi strih.
  void jumpEdit(bool forward) {
    final starts = <int>[0];
    var t = 0;
    for (final c in p.clips) {
      t += c.len;
      starts.add(t);
    }
    if (forward) {
      for (final s in starts) {
        if (s > scrubMs + 1) {
          scrubTo(s >= seqLengthMs ? seqLengthMs - 1 : s, delayMs: 40);
          return;
        }
      }
    } else {
      for (final s in starts.reversed) {
        if (s < scrubMs - 1) {
          scrubTo(s, delayMs: 40);
          return;
        }
      }
      scrubTo(0, delayMs: 40);
    }
  }

  void toggleVideoPlay() {
    if (videoPlaying) {
      stopVideo();
    } else {
      _playVideo();
    }
  }

  void stopVideo({bool regrab = true}) {
    if (!videoPlaying) return;
    _vpToken++;
    videoPlaying = false;
    notifyListeners();
    if (regrab) scrubTo(scrubMs, delayMs: 30);
  }

  /// Prekresleni jen obrazu a casove osy pri prehravani, zbytek okna stoji.
  final frameTick = ValueNotifier<int>(0);

  /// Kolik snimku za sekundu se pri poslednim prehravani opravdu ukazalo.
  double playFps = 0;

  /// Prehravani strihu: playhead jede v realnem case. Snimky se dekoduji plynule za sebou
  /// a efekty pocita nekolik jader najednou. Kdyz zarizeni nestiha, zmensi se proxy
  /// a az potom se snimky preskakuji.
  Future<void> _playVideo() async {
    final v = video;
    if (v == null) return;
    _scrubTimer?.cancel();
    _dragging = false;
    _stopPlay();
    final my = ++_vpToken;
    videoPlaying = true;
    if (scrubMs >= seqLengthMs - 60) scrubMs = 0;
    notifyListeners();
    final lanes = RenderPool.lanes(most: 5);
    final pool = RenderPool(lanes);
    var live = true; // smycka nahore jeste bezi
    bool on() => live && my == _vpToken && !_gone;
    try {
      await _prepareScene();
      await pool.start();
      if (!on()) return;
      final cut = [for (final c in p.clips) c.copy()];
      final end = seqLengthMs;
      final srcFps = v.fps < 1 ? 30.0 : v.fps;
      final fps = srcFps > 40 ? srcFps / 2 : srcFps; // 60 snimku staci ukazat jako 30
      final total = max(1, (end * fps / 1000).floor());
      final params = p.clone()..clips = [];
      pool.setup(params, extras);
      var cfg = p;
      var cfgSig = jsonEncode(params.toJson());

      final from = scrubMs;
      final first = (from * fps / 1000).ceil();
      final sw = Stopwatch();
      int clock() => sw.elapsedMilliseconds;
      double due(int k) => k * 1000 / fps - from; // kdy ma byt snimek videt

      final queue = <(int, Future<Frame?>)>[];
      var made = first;
      var late = 0.0; // o kolik se snimky opozduji
      var shown = 0, window = 0, windowAt = 0;

      Future<Frame?> make(int k, int w) async {
        final t = min(end - 1, (k * 1000 / fps).round());
        final f = await grabVideoFrame(v.path, sourceMsAt(cut, t), w, seq: true);
        if (f == null || !on()) return null;
        final h = heldIndex(params, k, fps);
        return pool.render(f, outW: w, index: h, time: h / fps, phase: h / total);
      }

      void fill() {
        while (queue.length < lanes + 1 && made < total) {
          // nestihame: rovnou na snimek, ktery bude na rade
          if (sw.isRunning && late > 0) {
            final jump = ((from + clock() + late) * fps / 1000).ceil();
            if (jump > made) made = min(jump, total - 1);
          }
          queue.add((made, make(made, _proxyWidth)..ignore()));
          made++;
        }
      }

      fill();
      while (on() && queue.isNotEmpty) {
        final (k, job) = queue.removeAt(0);
        Frame? f;
        try {
          f = await job;
        } catch (e) {
          if (on()) error = e.toString();
        }
        if (!on()) return;
        if (!sw.isRunning) {
          // prvni snimek ukazat hned, hodiny pusti az kdyz je pripraveny i dalsi
          sw.start();
          windowAt = 0;
        }
        final ahead = due(k) - clock();
        late = ahead < 0 ? late * 0.7 - ahead * 0.3 : max(0, late * 0.7 - ahead * 0.1);
        if (ahead > 1) await Future<void>.delayed(Duration(milliseconds: ahead.round()));
        if (!on()) return;
        scrubMs = min(end - 1, (k * 1000 / fps).round());
        if (f != null) {
          final im = await _toImage(f);
          if (!on()) {
            im.dispose();
            return;
          }
          _lastFrame = f;
          _setPreview(im, f.w, f.h);
          shown++;
          window++;
        }
        if (!_gone) frameTick.value++;
        // zmena efektu behem prehravani se projevi hned
        final now = jsonEncode((p.clone()..clips = []).toJson());
        if (!identical(cfg, p) || now != cfgSig) {
          cfg = p;
          cfgSig = now;
          await _prepareScene();
          pool.setup(p.clone()..clips = [], extras);
        }
        // kazdou pulsekundu: proxy podle skutecne rychlosti
        final span = clock() - windowAt;
        if (span >= 600) {
          final got = window * 1000 / span;
          if (proxy && got < min(fps, 24) * 0.85) {
            _proxyLevel = max(0.3, _proxyLevel * 0.85);
          } else if (proxy && late < 2 && ahead > 1000 / fps * 1.5) {
            _proxyLevel = min(0.7, _proxyLevel * 1.05);
          }
          window = 0;
          windowAt = clock();
        }
        fill();
      }
      if (sw.elapsedMilliseconds > 300) playFps = shown * 1000 / sw.elapsedMilliseconds;
      if (on()) scrubMs = max(0, end - 1);
    } finally {
      live = false;
      pool.close();
    }
    if (my != _vpToken) return;
    videoPlaying = false;
    notifyListeners();
    _previewOut = _fullOut;
    await _guard(_grabPreviewFrame);
    await render();
  }

  void _clearFilmstrip() {
    _filmToken++;
    for (final im in filmFrames.values) {
      im.dispose();
    }
    filmFrames.clear();
    filmTick.value++;
  }

  /// Nahledy zdroje pro klipy na casove ose, nacitaji se postupne na pozadi.
  Future<void> _buildFilmstrip() async {
    final v = video;
    if (v == null) return;
    _clearFilmstrip();
    final my = _filmToken;
    filmStepMs = max(400, (v.durationMs / 60).ceil());
    // nejdriv kazdy ctvrty, at je cela osa rychle pokryta, pak zbytek
    final n = (v.durationMs / filmStepMs).ceil();
    final order = [for (var k = 0; k < n; k += 4) k, for (var k = 0; k < n; k++) if (k % 4 != 0) k];
    for (final k in order) {
      while (videoPlaying && my == _filmToken) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      if (my != _filmToken || video != v) return;
      try {
        final f = await grabVideoFrame(v.path, min(v.durationMs - 1, k * filmStepMs + filmStepMs ~/ 2), 160);
        if (f == null) continue;
        final im = await _toImage(f);
        if (my != _filmToken) {
          im.dispose();
          return;
        }
        filmFrames[k] = im;
        filmTick.value++;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
  }

  /// Nejblizsi nacteny nahled pro cas [srcMs] ve zdroji.
  ui.Image? filmAt(int srcMs) {
    if (filmFrames.isEmpty) return null;
    final k = srcMs ~/ filmStepMs;
    for (var d = 0; d < 6; d++) {
      final a = filmFrames[k - d] ?? filmFrames[k + d];
      if (a != null) return a;
    }
    return null;
  }

  Future<void> _guard(Future<void> Function() f) async {
    error = null;
    busy = true;
    notifyListeners();
    try {
      await f();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  // ----- parametry a historie -----

  void _snapshot({bool force = false}) {
    final now = DateTime.now();
    if (force || now.difference(_lastEdit) > const Duration(milliseconds: 800)) {
      _undo.add(p.clone());
      if (_undo.length > 60) _undo.removeAt(0);
      _redo.clear();
    }
    _lastEdit = now;
  }

  void change(void Function(Params) edit, {bool instant = false}) {
    _snapshot();
    edit(p);
    notifyListeners();
    _scheduleSave();
    // bez cekani: nahled se pocita hned a prubezne, zmeny behem vypoctu se slouci
    render();
  }

  void setParams(Params np) {
    _snapshot(force: true);
    // hotove upravy a predvolby nemeni strih videa
    np.clips = [for (final c in p.clips) c.copy()];
    p = np;
    notifyListeners();
    _scheduleSave();
    render();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(p.clone());
    p = _undo.removeLast();
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    notifyListeners();
    _scheduleSave();
    render();
    _afterCutChange();
  }

  /// Po Zpet a Znovu muze byt jiny strih: nacte se snimek pod playheadem.
  void _afterCutChange() {
    if (video == null) return;
    if (selClip >= p.clips.length) selClip = -1;
    scrubTo(scrubMs, delayMs: 60);
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(p.clone());
    p = _redo.removeLast();
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    notifyListeners();
    _scheduleSave();
    render();
    _afterCutChange();
  }

  /// Prubezne vykreslovani: vzdy jen jeden vypocet najednou. Kdyz se mezitim neco zmeni,
  /// spocita se hned potom jen posledni stav. Pri tahani posuvniku nebo textu tak nahled
  /// stiha za prstem misto cekani na pusteni.
  Future<void> render() async {
    if (_src == null || videoPlaying) return; // pri prehravani se zmena pouzije v dalsim snimku
    _stopPlay(); // stara smycka uz neodpovida nastaveni
    if (_rendering) {
      _renderAgain = true;
      return;
    }
    _rendering = true;
    busy = true;
    _tick();
    var ok = false;
    try {
      do {
        _renderAgain = false;
        final src = _src;
        if (src == null) break;
        final my = ++_token;
        await _prepareScene();
        if (!identical(src, _sentSrc)) {
          await _worker.setSource(src);
          _sentSrc = src;
        }
        final sig = _extrasSig();
        if (sig != _sentExtrasSig) {
          await _worker.setExtras(extras);
          _sentExtrasSig = sig;
        }
        final f = await _worker.render(p.clone(),
            outW: isVideo ? _previewOut : _fullOut, index: frameIndex, time: frameTime, phase: framePhase);
        if (my != _token) continue;
        _lastFrame = f;
        _setPreview(await _toImage(f), f.w, f.h);
        error = null;
        ok = true;
        _tick();
      } while (_renderAgain);
    } catch (e) {
      error = e.toString();
    } finally {
      _rendering = false;
      busy = false;
      _tick();
    }
    if (ok) {
      _scheduleThumbs();
      _scheduleSave();
      _scheduleLoop();
      if (compare) _refreshCompare();
    }
  }

  String _extrasSig() {
    final b = StringBuffer('${identityHashCode(subjectMask)}');
    _bitmaps.forEach((k, v) => b.write('|$k:${identityHashCode(v.rgba)}'));
    return b.toString();
  }

  static Future<ui.Image> _toImage(Frame f) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(f.rgba, f.w, f.h, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  void _setPreview(ui.Image? img, int w, int h) {
    if (_gone) {
      img?.dispose();
      return;
    }
    final old = previewImage;
    previewImage = img;
    previewW = w;
    previewH = h;
    // stary obrazek se uvolni az po vykresleni noveho snimku
    if (old != null) SchedulerBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _clearPreview() => _setPreview(null, 0, 0);

  /// PNG aktualniho nahledu (pro historii a editor masky), kodovane nativne.
  Future<Uint8List?> previewPng() async {
    final img = previewImage?.clone();
    if (img == null) return null;
    try {
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      return d?.buffer.asUint8List();
    } finally {
      img.dispose();
    }
  }

  /// Pomer vyska/sirka vrstvy, aby slo nakreslit jeji ram a trefit ji prstem.
  double layerAspect(SceneLayer l) {
    switch (l.type) {
      case 0:
        return previewW == 0 ? 1 : previewH / previewW;
      case 1:
      case 2:
        final b = _bitmaps[l.id];
        return (b == null || b.w == 0) ? 0.3 : b.h / b.w;
      default:
        return 1;
    }
  }

  void selectLayer(String? id) {
    if (selLayer == id) return;
    selLayer = id;
    notifyListeners();
  }

  // ----- prehravani nahledu animace -----

  // ----- animovana smycka v hlavnim nahledu -----

  /// Predpocitane snimky smycky, kdyz je zapnuta animace.
  List<Uint8List>? loopFrames;
  final loopTick = ValueNotifier<int>(0);
  bool loopPaused = false;
  int _loopToken = 0;
  Timer? _loopDebounce;

  /// Animace je zapnuta, ale smycka se jeste pocita.
  bool get loopLoading => !isVideo && p.animated && loopFrames == null && !loopPaused;

  void togglePlay() {
    loopPaused = !loopPaused;
    _startLoopTimer();
    notifyListeners();
  }

  void _scheduleLoop() {
    _loopDebounce?.cancel();
    // u videa je pohyb videt pri prehravani
    if (!p.animated || isVideo) {
      _stopPlay();
      return;
    }
    _loopDebounce = Timer(const Duration(milliseconds: 400), _computeLoop);
  }

  Future<void> _computeLoop() async {
    final s = _src;
    if (s == null || !p.animated) return;
    final my = ++_loopToken;
    busy = true;
    notifyListeners();
    try {
      final frames = await compute(renderLoop, ThumbJob(s.rgba, s.w, s.h, p.clone(), true, extras: extras));
      if (my != _loopToken) return;
      loopFrames = frames;
      loopTick.value = 0;
      _startLoopTimer();
    } catch (_) {
    } finally {
      if (my == _loopToken) {
        busy = false;
        notifyListeners();
      }
    }
  }

  void _startLoopTimer() {
    _play?.cancel();
    _play = null;
    playing = loopFrames != null && !loopPaused;
    if (!playing) return;
    _play = Timer.periodic(const Duration(milliseconds: 110), (_) {
      final f = loopFrames;
      if (f == null || f.isEmpty) return;
      loopTick.value = (loopTick.value + 1) % f.length;
    });
  }

  void _stopPlay() {
    _loopToken++;
    _loopDebounce?.cancel();
    _play?.cancel();
    _play = null;
    playing = false;
    loopFrames = null;
  }

  void setShowOriginal(bool v) {
    showOriginal = v;
    notifyListeners();
  }

  Future<List<int>?> extractFromSource(int count) async {
    final s = _src;
    if (s == null) return null;
    return compute(_extractJob, _ExtractJob(s, count));
  }

  void _scheduleThumbs() {
    _animDirty = true;
    _thumbTimer?.cancel();
    _thumbTimer = Timer(const Duration(milliseconds: 700), _computeThumbs);
  }

  Future<void> _computeThumbs() async {
    final s = _src;
    if (s == null) return;
    final my = ++_thumbToken;
    try {
      final res = await compute(renderAllThumbs, ThumbJob(s.rgba, s.w, s.h, p.clone(), true));
      if (my != _thumbToken) return;
      if (p.tool == 0) {
        algoThumbs = res.sublist(0, kAlgos.length);
        fxThumbs = res.sublist(kAlgos.length, kAlgos.length + kFx.length);
        paletteThumbs = res.sublist(kAlgos.length + kFx.length);
      } else {
        fxThumbs = res.sublist(0, kFx.length);
        lookThumbs = res.sublist(kFx.length);
      }
      notifyListeners();
    } catch (_) {}
  }

  // ----- hotove upravy, kapatko, porovnani, seznam uprav, kod a posledni uprava -----

  /// Nahledy hotovych uprav se pocitaji, az kdyz je otevrena zalozka Edits.
  void ensureEditThumbs() {
    final s = _src;
    if (s == null || _editBusy) return;
    final key = jsonEncode([p.rot, p.flipH, p.flipV, p.aspect, p.zoom, p.panX, p.panY, p.straighten]);
    if (key == _editKey && editThumbs != null) return;
    _editKey = key;
    _editBusy = true;
    final my = _thumbToken;
    compute(renderEditThumbs, ThumbJob(s.rgba, s.w, s.h, p.clone(), true)).then((res) {
      if (my != _thumbToken) return;
      editThumbs = res;
      notifyListeners();
    }).catchError((_) {}).whenComplete(() => _editBusy = false);
  }

  /// Hotova uprava na fotku: vyrez, otoceni a vrstvy zustanou.
  void applyEdit(EditDef e) => setParams(withGeometry(e.build()));

  /// Prenese vyrez, otoceni, vrstvy a nastroj z aktualni upravy.
  Params withGeometry(Params n) {
    n
      ..tool = p.tool
      ..rot = p.rot
      ..flipH = p.flipH
      ..flipV = p.flipV
      ..aspect = p.aspect
      ..zoom = p.zoom
      ..panX = p.panX
      ..panY = p.panY
      ..straighten = p.straighten
      ..scene = p.scene;
    return n;
  }

  static DateTime? _exifDate(Uint8List bytes) {
    try {
      final ex = img.decodeJpgExif(bytes);
      if (ex == null) return null;
      final v = ex.exifIfd[0x9003] ?? ex.imageIfd[0x0132];
      final m = RegExp(r'(\d{4}):(\d{2}):(\d{2})').firstMatch(v?.toString() ?? '');
      if (m == null) return null;
      return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
    } catch (_) {
      return null;
    }
  }

  /// Barva v miste obrazku (u, v jsou 0..1), pro kapatko.
  int? colorAt(double u, double v) {
    final f = _lastFrame;
    if (f == null || u < 0 || v < 0 || u > 1 || v > 1) return null;
    final x = clampInt((u * f.w).floor(), 0, f.w - 1), y = clampInt((v * f.h).floor(), 0, f.h - 1);
    final i = (y * f.w + x) * 4;
    return (f.rgba[i] << 16) | (f.rgba[i + 1] << 8) | f.rgba[i + 2];
  }

  void startPick(void Function(int color) cb) {
    pickColor = cb;
    notifyListeners();
  }

  /// Vrati true, kdyz klepnuti vybralo barvu.
  bool pickAt(double u, double v) {
    final cb = pickColor;
    if (cb == null) return false;
    pickColor = null;
    final c = colorAt(u, v);
    if (c != null) cb(c);
    notifyListeners();
    return true;
  }

  Future<void> toggleCompare() async {
    compare = !compare;
    notifyListeners();
    if (compare) await _refreshCompare();
  }

  void setCompareX(double v) {
    compareX = v < 0.02 ? 0.02 : (v > 0.98 ? 0.98 : v);
    notifyListeners();
  }

  Future<void> _refreshCompare() async {
    final key = jsonEncode([p.rot, p.flipH, p.flipV, p.aspect, p.zoom, p.panX, p.panY, p.straighten]);
    if (key == _compareKey && compareImage != null) return;
    _compareKey = key;
    compareImage = await sourceViewPng();
    notifyListeners();
  }

  /// Seznam pouzitych uprav s moznosti kazdou odebrat (jako seznam uprav v Labbetu).
  List<(String, void Function())> appliedEdits() {
    final out = <(String, void Function())>[];
    void edit(void Function(Params) f) => change(f, instant: true);
    void val(String label, double v, double def, void Function(Params) reset) {
      if ((v - def).abs() > 0.004) {
        out.add(('${tr(label)} ${v >= def ? '+' : ''}${(v - def).toStringAsFixed(2)}', () => edit(reset)));
      }
    }

    if (p.tool != 0 && p.look >= 0) {
      final looks = looksFor(p.tool);
      if (p.look < looks.length) {
        final varName = p.lookVar > 0 ? ' ${tr(kLookVariants[p.lookVar])}' : '';
        out.add((tr('Filtr {0} {1} %', ['${tr(looks[p.look].name)}$varName', (p.lookAmount * 100).round()]), () => edit((x) => x.look = -1)));
      }
    }
    val('Expozice', p.exposure, 0, (x) => x.exposure = 0);
    val('Kontrast', p.contrast, 0, (x) => x.contrast = 0);
    val('Jas', p.brightness, 0, (x) => x.brightness = 0);
    val('Stíny', p.shadows, 0, (x) => x.shadows = 0);
    val('Světla', p.highlights, 0, (x) => x.highlights = 0);
    val('Vybledlé', p.fade, 0, (x) => x.fade = 0);
    val('Teplota', p.temp, 0, (x) => x.temp = 0);
    val('Odstín', p.tint, 0, (x) => x.tint = 0);
    val('Sytost', p.saturation, 1, (x) => x.saturation = 1);
    val('Živost', p.vibrance, 0, (x) => x.vibrance = 0);
    val('Gama', p.gamma, 1, (x) => x.gamma = 1);
    val('Posun odstínu', p.hue, 0, (x) => x.hue = 0);
    val('Ostrost', p.sharpen, 0, (x) => x.sharpen = 0);
    val('Rozmazání', p.blur, 0, (x) => x.blur = 0);
    val('Narovnání', p.straighten, 0, (x) => x.straighten = 0);
    if (p.invert) out.add(('Invertovat', () => edit((x) => x.invert = false)));
    if (levelsActive(p.lvBlack, p.lvWhite, p.lvMid)) {
      out.add(('Úrovně', () => edit((x) {
            x.lvBlack = 0;
            x.lvWhite = 1;
            x.lvMid = 1;
          })));
    }
    if (curvesActive(p.curves)) out.add(('Křivky', () => edit((x) => x.curves = identityCurves())));
    if (hslActive(p.hsl)) out.add(('HSL', () => edit((x) => x.hsl = identityHsl())));
    if (p.rot != 0 || p.flipH || p.flipV || p.aspect != 0 || (p.zoom - 1).abs() > 0.01 || p.panX != 0 || p.panY != 0) {
      out.add(('Ořez a otočení', () => edit((x) {
            x.rot = 0;
            x.flipH = false;
            x.flipV = false;
            x.aspect = 0;
            x.zoom = 1;
            x.panX = 0;
            x.panY = 0;
          })));
    }
    if (p.anim != 0) out.add((tr('Animace {0}', [tr(kAnimModes[p.anim])]), () => edit((x) => x.anim = 0)));
    for (var i = 0; i < p.layers.length; i++) {
      out.add((tr('Maska stylu {0}', [p.layers[i].name]), () => edit((x) {
            if (i < x.layers.length) x.layers.removeAt(i);
          })));
    }
    for (var i = 0; i < p.fx.length; i++) {
      final it = p.fx[i];
      final extra = '${it.mask.active ? tr(' (část)') : ''}${it.on ? '' : tr(' (vypnuto)')}';
      out.add(('${tr(fxById(it.id).name)}$extra', () => edit((x) {
            if (i < x.fx.length) x.fx.removeAt(i);
          })));
    }
    for (var i = 0; i < p.scene.length; i++) {
      final l = p.scene[i];
      final label = l.type == 1 ? 'Text ${l.text}' : (l.name.isEmpty ? kLayerTypes[l.type] : l.name);
      out.add((label, () => edit((x) {
            if (i < x.scene.length) x.scene.removeAt(i);
          })));
    }
    return out;
  }

  /// Odebere vsechny upravy. Fotka, vyrez a u DITHR i styl zustanou.
  void removeAllEdits() {
    final n = Params(
      tool: p.tool,
      pixelSize: p.tool == 0 ? p.pixelSize : 1,
      algo: p.algo,
      palette: p.palette,
      custom: p.custom,
      colorsOff: List.of(p.colorsOff),
    );
    setParams(withGeometry(n)..scene = []);
  }

  /// Kod upravy pro sdileni (jako Labbet Link, ale bez serveru): text do schranky.
  String exportCode() {
    final q = p.clone()
      ..scene = []
      ..clips = [];
    return 'MLAB1:${base64Url.encode(utf8.encode(jsonEncode(q.toJson())))}';
  }

  /// Vlozi upravu z kodu. Vrati chybu, nebo null kdyz se povedlo.
  String? importCode(String text) {
    final i = text.indexOf('MLAB1:');
    if (i < 0) return 'Ve schránce není kód úpravy MLAB';
    try {
      final raw = text.substring(i + 6).trim().split(RegExp(r'\s')).first;
      final q = Params.fromJson(Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(raw)))) as Map));
      final other = q.tool != p.tool;
      setParams(withGeometry(q));
      return other ? 'Kód je z jiného nástroje, filtry se mohou lišit' : null;
    } catch (_) {
      return 'Kód se nepodařilo přečíst';
    }
  }

  bool get hasLastEdit => _lastEdits.containsKey(p.tool);

  /// Pouzije posledni upravu z tohoto nastroje (jako Use last edits v RNI).
  void useLastEdit() {
    final q = _lastEdits[p.tool];
    if (q != null) setParams(withGeometry(q.clone()));
  }

  Future<void> _rememberLastEdit() async {
    if (_src == null || appliedEdits().isEmpty) return;
    final q = p.clone()
      ..scene = []
      ..clips = [];
    _lastEdits[p.tool] = q;
    try {
      await (await _file('last_edit_${p.tool}.json')).writeAsString(jsonEncode(q.toJson()));
    } catch (_) {}
  }

  Future<void> _loadLastEdits() async {
    for (var t = 0; t < 4; t++) {
      try {
        final f = await _file('last_edit_$t.json');
        if (await f.exists()) {
          _lastEdits[t] = Params.fromJson(Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map));
        }
      } catch (_) {}
    }
  }

  void setGrainDark(bool v) {
    grainDark = v;
    _savePrefs();
    notifyListeners();
  }

  /// Pohyblive nahledy animaci se pocitaji jen kdyz je otevrena zalozka Animace.
  void ensureAnimThumbs() {
    final s = _src;
    if (!_animDirty || _animBusy || s == null) return;
    _animDirty = false;
    _animBusy = true;
    compute(renderAnimThumbs, ThumbJob(s.rgba, s.w, s.h, p.clone(), true)).then((res) {
      animThumbs = [
        for (var a = 0; a < kAnimModes.length; a++)
          res.sublist(a * kAnimThumbFrames, (a + 1) * kAnimThumbFrames)
      ];
      notifyListeners();
    }).catchError((_) {}).whenComplete(() => _animBusy = false);
  }

  /// Nahodny mix jako tlacitko Mosh v MOSH: nahodna paleta, styl a 1 az 3 efekty.
  /// Zamknute efekty zustanou beze zmeny.
  void randomMix() {
    final r = Random();
    change((x) {
      if (x.tool == 0) {
        x.palette = r.nextInt(kPalettes.length);
        x.custom = null;
        x.colorsOff = [];
        x.algo = r.nextInt(kAlgos.length);
        x.pixelSize = 2 + r.nextDouble() * 4;
      } else {
        x.look = r.nextInt(looksFor(x.tool).length);
        x.lookAmount = 1;
      }
      final kept = x.fx.where((e) => e.locked).toList();
      final kinds = x.tool == 0 ? ['fx', 'glitch'] : ['film', 'texture'];
      final pool = kFx
          .where((d) => !kept.any((k) => k.id == d.id) && kinds.any((k) => fxInKind(d, k)) && d.id != 'date')
          .toList()
        ..shuffle(r);
      final added = [
        for (final d in pool.take(1 + r.nextInt(3)))
          FxItem(d.id, params: {
            for (final sp in d.params)
              sp.key: sp.divisions == 1
                  ? r.nextInt(2).toDouble()
                  : sp.min + (sp.max - sp.min) * (0.2 + 0.6 * r.nextDouble())
          })
      ];
      x.fx = [...kept, ...added];
    }, instant: true);
  }

  // ----- vrstvy a objekt -----

  /// Maska objektu zarovnana se zdrojem (pred otocenim a orezem), 255 = objekt.
  Uint8List? subjectMask;
  int subjectW = 0;
  int subjectH = 0;
  final Map<String, SceneBitmap> _bitmaps = {};
  final Map<String, String> _textKeys = {};

  SceneExtras get extras =>
      SceneExtras(subject: subjectMask, sw: subjectW, sh: subjectH, bitmaps: Map.of(_bitmaps));

  bool get hasSubject => subjectMask != null;

  void _clearScene() {
    subjectMask = null;
    subjectW = 0;
    subjectH = 0;
    _bitmaps.clear();
    _textKeys.clear();
  }

  String newLayerId() => 'l${DateTime.now().microsecondsSinceEpoch}';

  /// Text se vykresli znovu jen kdyz se zmenil, obrazky se nactou jednou.
  Future<void> _prepareScene() async {
    final ids = <String>{};
    for (final l in p.scene) {
      ids.add(l.id);
      if (l.type == 1 && _textKeys[l.id] != l.textKey) {
        try {
          _bitmaps[l.id] = await renderTextBitmap(l);
          _textKeys[l.id] = l.textKey;
        } catch (_) {}
      }
      if (l.type == 2 && !_bitmaps.containsKey(l.id) && l.image.isNotEmpty && _currentId != null) {
        try {
          final f = File('${(await _historyDir(_currentId!)).path}/${l.image}');
          if (await f.exists()) {
            final fr = await compute(decodeToFrame, DecodeJob(await f.readAsBytes(), 1024));
            _bitmaps[l.id] = SceneBitmap(fr.rgba, fr.w, fr.h);
          }
        } catch (_) {}
      }
    }
    _bitmaps.removeWhere((k, _) => !ids.contains(k));
  }

  int addSceneLayer(SceneLayer l) {
    selLayer = l.id;
    change((x) => x.scene.add(l), instant: true);
    return p.scene.length - 1;
  }

  void addTextLayer() => addSceneLayer(SceneLayer(
      id: newLayerId(), type: 1, name: 'Text', scale: 0.7, y: 0.3, color: 0xFFFFFF, text: 'DITHR'));

  void addStickerLayer(String sticker, String name) => addSceneLayer(SceneLayer(
      id: newLayerId(), type: 3, name: name, sticker: sticker, scale: 0.3, x: 0.75, y: 0.25));

  void addSubjectLayer() =>
      addSceneLayer(SceneLayer(id: newLayerId(), type: 0, name: 'Vyříznutý objekt', scale: 1));

  Future<void> addImageLayer(Uint8List bytes) async {
    final id = _currentId;
    if (id == null) return;
    final lid = newLayerId();
    final name = 'layer_$lid.jpg';
    try {
      bytes = await ensureReadable(bytes);
      await File('${(await _historyDir(id)).path}/$name').writeAsBytes(bytes);
      final fr = await compute(decodeToFrame, DecodeJob(bytes, 1024));
      _bitmaps[lid] = SceneBitmap(fr.rgba, fr.w, fr.h);
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return;
    }
    addSceneLayer(SceneLayer(id: lid, type: 2, name: 'Obrázek', image: name, scale: 0.5));
  }

  /// Automaticky najde hlavni objekt (Apple Vision). Vrati zpravu pro uzivatele.
  Future<String> detectSubject() async {
    final png = originalPng;
    if (png == null) return 'Nejdřív otevři fotku';
    busy = true;
    notifyListeners();
    try {
      final r = await SubjectMask.detect(png, maxSide: 512);
      subjectMask = r.mask;
      subjectW = r.width;
      subjectH = r.height;
      await _saveSubject();
      render();
      return r.method == 'osoba' ? 'Nalezena osoba' : 'Objekt nalezen';
    } on MissingPluginException {
      return 'Automatický výběr objektu je zatím jen na iPhonu. Jinde ho vyber ručně štětcem.';
    } on PlatformException catch (e) {
      return e.message ?? 'Výběr se nepodařil';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Maska pro rucni upravy. Kdyz zadna neni, vytvori prazdnou ve velikosti fotky (max 512).
  Uint8List subjectForEditing() {
    final s = _src;
    if (subjectMask == null && s != null) {
      final k = min(1.0, 512 / max(s.w, s.h));
      subjectW = max(1, (s.w * k).round());
      subjectH = max(1, (s.h * k).round());
      return Uint8List(subjectW * subjectH);
    }
    return Uint8List.fromList(subjectMask ?? Uint8List(0));
  }

  Future<void> setSubject(Uint8List? mask) async {
    subjectMask = mask;
    if (mask == null) {
      subjectW = 0;
      subjectH = 0;
    }
    await _saveSubject();
    render();
  }

  Future<void> _saveSubject() async {
    final id = _currentId;
    if (id == null) return;
    try {
      final dir = await _historyDir(id);
      final f = File('${dir.path}/subject.bin');
      final meta = File('${dir.path}/subject.json');
      if (subjectMask == null) {
        if (await f.exists()) await f.delete();
        if (await meta.exists()) await meta.delete();
        return;
      }
      await f.writeAsBytes(subjectMask!);
      await meta.writeAsString(jsonEncode({'w': subjectW, 'h': subjectH}));
    } catch (_) {}
  }

  Future<void> _loadSceneFiles(String id) async {
    try {
      final dir = await _historyDir(id);
      final f = File('${dir.path}/subject.bin');
      final meta = File('${dir.path}/subject.json');
      if (await f.exists() && await meta.exists()) {
        final j = jsonDecode(await meta.readAsString()) as Map;
        subjectW = (j['w'] as num).toInt();
        subjectH = (j['h'] as num).toInt();
        final bytes = await f.readAsBytes();
        subjectMask = bytes.length == subjectW * subjectH ? bytes : null;
      }
    } catch (_) {}
  }

  // ----- napoveda a pohled -----

  void dismissHoldHint({bool forever = false}) {
    showHoldHint = false;
    if (forever) {
      hideHoldHint = true;
      _savePrefs();
    }
    notifyListeners();
  }

  // ----- kde plati maska: bezici carky v obrazku -----

  /// Masky, ktere se prave ukazuji.
  final maskHints = ValueNotifier<List<MaskRef>>(const []);
  final _outlines = <String, Future<List<Float32List>>>{};

  List<MaskRef> showMaskHint(List<MaskRef> refs) => maskHints.value = List.of(refs);

  void clearMaskHint(List<MaskRef> mine) {
    if (!_gone && identical(maskHints.value, mine)) maskHints.value = const [];
  }

  Future<(String, List<Float32List>)?> maskLoops(MaskRef r) async {
    final s = _src;
    final (kind, i) = r;
    if (s == null || previewW == 0 || i >= (kind == 'fx' ? p.fx.length : p.layers.length)) return null;
    final mask = (kind == 'fx' ? p.fx[i].mask : p.layers[i].mask).copy();
    if (!mask.active) return null;
    final photo = mask.useColor || mask.subject != 0;
    final sig = [
      jsonEncode(mask.toJson()),
      previewH / previewW,
      if (photo) ...[p.rot, p.flipH, p.flipV, p.aspect, p.zoom, p.panX, p.panY, p.straighten, identityHashCode(s), identityHashCode(subjectMask)],
    ].join('|');
    if (_outlines.length > 24) _outlines.clear();
    final job = _outlines[sig] ??= compute(_outlineJob,
        (photo ? RenderJob(s.rgba, s.w, s.h, p.clone(), 200, extras: extras) : null, mask, 200, max(1, 200 * previewH ~/ previewW)));
    try {
      return (sig, await job);
    } catch (_) {
      return null;
    }
  }

  // ----- vyrovnani pri orezu -----

  final cropOpen = ValueNotifier<bool>(false);
  final cropGrid = ValueNotifier<int>(3);

  // ----- seznam pouzitych efektu: nazvy, nebo jen ikony -----

  bool fxIcons = false;

  void setFxIcons(bool v) {
    fxIcons = v;
    _savePrefs();
    notifyListeners();
  }

  void setStyleView(int v) {
    styleView = v;
    notifyListeners();
  }

  /// Prida dalsi styl pres masku a vrati jeho index.
  int addLayer() {
    change((x) => x.layers.add(StyleLayer(name: tr('Maska {0}', [x.layers.length + 1]))), instant: true);
    return p.layers.length - 1;
  }

  Future<void> _savePrefs() async {
    try {
      await (await _file('dithr_prefs.json'))
          .writeAsString(jsonEncode({'hideHoldHint': hideHoldHint, 'grainDark': grainDark, 'fxIcons': fxIcons}));
    } catch (_) {}
  }

  Future<void> _loadPrefs() async {
    try {
      final f = await _file('dithr_prefs.json');
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map;
      hideHoldHint = (j['hideHoldHint'] as bool?) ?? false;
      grainDark = (j['grainDark'] as bool?) ?? false;
      fxIcons = (j['fxIcons'] as bool?) ?? false;
    } catch (_) {}
  }

  // ----- oblibene -----

  bool isFav(String key) => favorites.contains(key);

  void toggleFav(String key) {
    if (!favorites.remove(key)) favorites.add(key);
    notifyListeners();
    _saveFavs();
  }

  void setFavOnly(String cat, bool v) {
    if (v) {
      favOnly.add(cat);
    } else {
      favOnly.remove(cat);
    }
    notifyListeners();
  }

  Future<void> _saveFavs() async {
    try {
      await (await _file('dithr_favorites.json')).writeAsString(jsonEncode(favorites.toList()));
    } catch (_) {}
  }

  Future<void> _loadFavs() async {
    try {
      final f = await _file('dithr_favorites.json');
      if (!await f.exists()) return;
      favorites = {for (final e in jsonDecode(await f.readAsString()) as List) e as String};
      notifyListeners();
    } catch (_) {}
  }

  /// Miniatury vsech algoritmu nebo efektu s aktualnim nastavenim.
  Future<List<Uint8List>?> thumbs({required bool algos}) async {
    final s = _src;
    if (s == null) return null;
    return compute(renderThumbs, ThumbJob(s.rgba, s.w, s.h, p.clone(), algos));
  }

  /// Puvodni fotka ve vyrezu vystupu, podklad pro masku ditheru.
  Future<Uint8List?> sourceViewPng() async {
    final s = _src;
    if (s == null) return null;
    return compute(renderSourcePng, RenderJob(s.rgba, s.w, s.h, p.clone(), 900));
  }

  // ----- zdroj pro export -----

  SourceAt exportSource(int outW, {required int startMs}) {
    final v = video;
    if (v != null) {
      final cut = [for (final c in p.clips) c.copy()];
      final end = max(1, seqLength(cut));
      return (i, ms) async {
        final t = min(end - 1, startMs + ms);
        final f = await grabVideoFrame(v.path, sourceMsAt(cut, t), outW, seq: true);
        if (f == null) throw Exception(tr('Snímek ve {0} ms se nepodařilo načíst', [ms]));
        return f;
      };
    }
    final bytes = stillBytes!;
    Frame? cached;
    return (i, ms) async {
      cached ??= await compute(decodeToFrame, DecodeJob(bytes, outW));
      return cached!;
    };
  }

  // ----- soubory s nastavenim -----

  static Future<Directory>? _dataDirFuture;

  /// Slozka s daty aplikace. Na telefonu a Macu je slozka Dokumenty jen pro MLAB,
  /// na Windows a Linuxu by to byly osobni Dokumenty, proto tam slozka v AppData.
  static Future<Directory> dataDir() => _dataDirFuture ??= _findDataDir();

  static Future<Directory> _findDataDir() async {
    if (!Platform.isWindows && !Platform.isLinux) return getApplicationDocumentsDirectory();
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    if (Platform.isWindows) await _moveOldData(await getApplicationDocumentsDirectory(), dir);
    return dir;
  }

  /// Verze do 9.1.1 ukladaly na Windows primo do Dokumentu: presune jen soubory MLAB.
  static Future<void> _moveOldData(Directory from, Directory to) async {
    Future<void> move(FileSystemEntity e, String target) async {
      try {
        if (await FileSystemEntity.type(target) != FileSystemEntityType.notFound) return;
        await e.rename(target);
      } catch (_) {}
    }

    try {
      for (final n in ['dithr_last.json', 'dithr_prefs.json', 'dithr_favorites.json', 'dithr_presets.json',
          for (var t = 0; t < 4; t++) 'last_edit_$t.json']) {
        final f = File('${from.path}/$n');
        if (await f.exists()) await move(f, '${to.path}/$n');
      }
      final old = Directory('${from.path}/history');
      if (!await old.exists()) return;
      await Directory('${to.path}/history').create(recursive: true);
      final dirs = [await for (final e in old.list()) if (e is Directory && isHistoryId(_baseName(e))) e];
      for (final d in dirs) {
        await move(d, '${to.path}/history/${_baseName(d)}');
      }
      if (await old.list().isEmpty) await old.delete();
    } catch (_) {}
  }

  static String _baseName(FileSystemEntity e) => e.uri.pathSegments.where((x) => x.isNotEmpty).last;

  /// Slozky historie maji jako jmeno cas vzniku v milisekundach.
  static bool isHistoryId(String s) => RegExp(r'^\d{13}$').hasMatch(s);

  Future<File> _file(String name) async => File('${(await dataDir()).path}/$name');

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 900), _saveLast);
  }

  Future<void> _saveLast() async {
    try {
      final json = jsonEncode(p.toJson());
      final f = await _file('dithr_last.json');
      await f.writeAsString(json);
      final id = _currentId;
      if (id != null) {
        final dir = await _historyDir(id);
        await File('${dir.path}/params.json').writeAsString(json);
        final pv = await previewPng();
        if (pv != null) await File('${dir.path}/thumb.png').writeAsBytes(pv);
      }
    } catch (_) {}
  }

  // ----- historie upravenych fotek -----

  Future<Directory> _historyRoot() async {
    final dir = await dataDir();
    final d = Directory('${dir.path}/history');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<Directory> _historyDir(String id) async {
    final root = await _historyRoot();
    final d = Directory('${root.path}/$id');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<File?> _historySource(String id) async {
    final d = await _historyDir(id);
    await for (final e in d.list()) {
      if (e is File && e.uri.pathSegments.last.startsWith('source.')) return e;
    }
    return null;
  }

  Future<String> _newHistory({Uint8List? bytes, String? videoPath}) async {
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final d = await _historyDir(id);
    if (bytes != null) {
      await File('${d.path}/source.jpg').writeAsBytes(bytes);
    } else if (videoPath != null) {
      final ext = videoPath.contains('.') ? videoPath.split('.').last.toLowerCase() : 'mp4';
      await File(videoPath).copy('${d.path}/source.$ext');
    }
    // nech jen poslednich 80 polozek, cizich slozek se nedotykej
    final root = await _historyRoot();
    final dirs = await root
        .list()
        .where((e) => e is Directory && isHistoryId(_baseName(e)))
        .cast<Directory>()
        .toList();
    dirs.sort((a, b) => b.path.compareTo(a.path));
    for (final old in dirs.where((d) => !pins.contains(_baseName(d))).skip(80)) {
      try {
        await old.delete(recursive: true);
      } catch (_) {}
    }
    return id;
  }

  Future<void> _loadHistory() async {
    try {
      final root = await _historyRoot();
      final dirs = await root.list().where((e) => e is Directory).cast<Directory>().toList();
      dirs.sort((a, b) => b.path.compareTo(a.path));
      final items = <HistoryItem>[];
      for (final d in dirs) {
        final id = d.uri.pathSegments.where((x) => x.isNotEmpty).last;
        final thumb = File('${d.path}/thumb.png');
        final src = await _historySource(id);
        if (src == null) continue;
        var tool = 0;
        try {
          final pf = File('${d.path}/params.json');
          if (await pf.exists()) {
            final j = jsonDecode(await pf.readAsString()) as Map;
            tool = ((j['tool'] as num?) ?? 0).toInt();
          }
        } catch (_) {}
        items.add(HistoryItem(
          id: id,
          source: src,
          isVideo: !src.path.endsWith('.jpg'),
          thumb: await thumb.exists() ? await thumb.readAsBytes() : null,
          tool: tool,
        ));
      }
      history = items;
      _sortPins();
      notifyListeners();
    } catch (_) {}
  }

  bool isPinned(HistoryItem it) => pins.contains(it.id);

  /// Pripnute nahore v poradi pripnuti, ostatni od nejnovejsi.
  void _sortPins() {
    int rank(HistoryItem h) {
      final i = pins.indexOf(h.id);
      return i < 0 ? maxPins : i;
    }

    history.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : b.id.compareTo(a.id);
    });
  }

  /// Pripne nebo odepne. Vrati false, kdyz uz je pripnutych [maxPins].
  bool setPinned(Iterable<HistoryItem> items, bool on) {
    var ok = true;
    for (final it in items) {
      if (!on) {
        pins.remove(it.id);
      } else if (!pins.contains(it.id)) {
        if (pins.length >= maxPins) {
          ok = false;
          break;
        }
        pins.add(it.id);
      }
    }
    _sortPins();
    notifyListeners();
    _savePins();
    return ok;
  }

  Future<void> _savePins() async {
    try {
      await (await _file('mlab_pins.json')).writeAsString(jsonEncode(pins));
    } catch (_) {}
  }

  Future<void> _loadPins() async {
    try {
      final f = await _file('mlab_pins.json');
      if (await f.exists()) pins = [for (final e in jsonDecode(await f.readAsString()) as List) '$e'].take(maxPins).toList();
    } catch (_) {}
  }

  // ----- kopirovani vsech uprav do dalsi fotky -----

  Params? _copied;
  bool get hasCopied => _copied != null;

  /// Zapamatuje si vsechny upravy vcetne textu, ikon a masek. Vyrez a strih zustavaji u fotky.
  Future<void> copyEdits() async {
    final q = p.clone()..clips = [];
    // obrazek a vyrizly objekt patri k jedne fotce, jinde by nemely co ukazat
    q.scene = [for (final l in q.scene) if (l.type == 1 || l.type == 3) l];
    _copied = q;
    notifyListeners();
    try {
      await (await _file('mlab_copied.json')).writeAsString(jsonEncode(q.toJson()));
    } catch (_) {}
  }

  /// Vlozi zkopirovane upravy na otevrenou fotku nebo video. Jde to i v jinem nastroji.
  bool pasteEdits() {
    final c = _copied;
    if (c == null) return false;
    final q = c.clone();
    final scene = [for (final l in q.scene) SceneLayer.fromJson(l.toJson()..['id'] = '${newLayerId()}${q.scene.indexOf(l)}')];
    if (q.tool != p.tool) {
      // jiny nastroj ma jine filtry a palety: prenesou se efekty, barvy a vrstvy
      final n = p.clone()
        ..fx = q.fx
        ..brightness = q.brightness
        ..contrast = q.contrast
        ..exposure = q.exposure
        ..shadows = q.shadows
        ..highlights = q.highlights
        ..saturation = q.saturation
        ..vibrance = q.vibrance
        ..temp = q.temp
        ..tint = q.tint
        ..gamma = q.gamma
        ..curves = q.curves
        ..hsl = q.hsl;
      setParams(n..scene = [...p.scene, ...scene]);
    } else {
      final keep = p.scene;
      setParams(withGeometry(q)..scene = [...keep, ...scene]);
    }
    return true;
  }

  Future<void> _loadCopied() async {
    try {
      final f = await _file('mlab_copied.json');
      if (!await f.exists()) return;
      _copied = Params.fromJson(Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> openHistory(HistoryItem it) async {
    try {
      final pf = File('${(await _historyDir(it.id)).path}/params.json');
      if (await pf.exists()) {
        p = Params.fromJson(Map<String, dynamic>.from(jsonDecode(await pf.readAsString()) as Map));
        activeTool = p.tool;
        _undo.clear();
        _redo.clear();
      }
    } catch (_) {}
    _clearScene();
    await _loadSceneFiles(it.id);
    if (it.isVideo) {
      await loadVideo(it.source.path, historyId: it.id);
    } else {
      await loadImage(await it.source.readAsBytes(), historyId: it.id);
    }
  }

  /// Pouzije hotovy vysledek z jineho nastroje jako novou fotku v aktivnim nastroji.
  Future<void> openResultAsNew(HistoryItem it) async {
    Uint8List? bytes;
    try {
      // radsi plne rozliseni: vyrenderuje se znovu ze zdroje s ulozenym nastavenim
      final pf = File('${(await _historyDir(it.id)).path}/params.json');
      if (!it.isVideo && await pf.exists()) {
        final q = Params.fromJson(Map<String, dynamic>.from(jsonDecode(await pf.readAsString()) as Map));
        q.scene = []; // vrstvy textu a obrazku potrebuji bitmapy, ty tu nejsou
        final f = await renderStillToFile(bytes: await it.source.readAsBytes(), params: q, outW: 1600);
        bytes = await f.readAsBytes();
      }
    } catch (_) {}
    bytes ??= it.thumb;
    if (bytes == null) {
      error = 'Výsledek se nepodařilo načíst';
      notifyListeners();
      return;
    }
    await loadImage(bytes);
  }

  Future<void> deleteHistory(HistoryItem it) => deleteMany([it]);

  Future<void> deleteMany(List<HistoryItem> items) async {
    for (final it in items) {
      history.remove(it);
      pins.remove(it.id);
    }
    notifyListeners();
    await _savePins();
    for (final it in items) {
      try {
        await (await _historyDir(it.id)).delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _loadPresets() async {
    try {
      final f = await _file('dithr_presets.json');
      if (!await f.exists()) return;
      final list = jsonDecode(await f.readAsString()) as List;
      userPresets = [
        for (final e in list)
          UserPreset((e as Map)['name'] as String,
              Params.fromJson(Map<String, dynamic>.from(e['params'] as Map)))
      ];
      notifyListeners();
    } catch (_) {}
  }

  Future<void> savePreset(String name) async {
    userPresets.removeWhere((e) => e.name == name);
    userPresets.add(UserPreset(name, p.clone()));
    await _persistPresets();
    notifyListeners();
  }

  Future<void> deletePreset(UserPreset u) async {
    userPresets.remove(u);
    await _persistPresets();
    notifyListeners();
  }

  Future<void> _persistPresets() async {
    try {
      final f = await _file('dithr_presets.json');
      await f.writeAsString(jsonEncode([
        for (final u in userPresets) {'name': u.name, 'params': u.params.toJson()}
      ]));
    } catch (_) {}
  }

  bool _gone = false;

  /// Vykresleni na pozadi muze dobehnout az po zavreni.
  @override
  void notifyListeners() {
    uiRev++;
    if (!_gone) super.notifyListeners();
  }

  /// Roste se zmenou uprav, nahledu a vyberu, ne s kazdym prehranym snimkem.
  /// Podle ni pocitacova verze pozna, ze se panely nemusi stavet znovu.
  int uiRev = 0;

  /// Zmenil se jen obrazek nebo cas.
  void _tick() {
    if (!_gone) super.notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _token++;
    _thumbToken++;
    _scrubTimer?.cancel();
    _saveTimer?.cancel();
    _thumbTimer?.cancel();
    _stopPlay();
    _vpToken++;
    _clearFilmstrip();
    filmTick.dispose();
    frameTick.dispose();
    _worker.dispose();
    previewImage?.dispose();
    previewImage = null;
    loopTick.dispose();
    maskHints.dispose();
    cropOpen.dispose();
    cropGrid.dispose();
    super.dispose();
  }
}
