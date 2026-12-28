import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:live_camera/live_camera.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../engine/frame.dart';
import '../engine/fx.dart';
import '../engine/fx_util.dart';
import '../engine/looks.dart';
import '../engine/palettes.dart';
import '../engine/pipeline.dart';
import '../media/media.dart';
import '../media/render_pool.dart';
import 'about.dart';
import 'camera_guides.dart';
import 'camera_tilt.dart';
import 'lang.dart';
import 'model.dart';
import 'style.dart';
import 'widgets.dart';

part 'camera_panels.dart';

/// Efekty ve fotaku, v poradi jako na kolecku PowerPlay.
const List<String> kCameraFx = [
  'lens', 'kaleido', 'mirror', 'mosaic', 'neon', 'sketch', 'thermal', 'acid', 'anaglyph', 'vhs', 'signal',
  'crt', 'scan', 'static', 'interlace', 'glow', 'halation', 'bloom', 'leak', 'fgrain', 'dust', 'border', 'overscan',
  'trace', 'track', 'date', 'vignette', 'chroma', 'prism', 'splittone', 'poster', 'ascii', 'lcd', 'outline', 'blocks', 'slices',
  'wave', 'tearing', 'chshift', 'datamosh', 'stretch', 'bitcrush', 'zoomblur', 'mag',
];

/// Posuvnik, kterym se u efektu ridi sila.
ParamSpec? mainParam(FxDef d) {
  for (final k in const ['amount', 'intensity', 'strength', 'curve', 'levels', 'size', 'cell', 'radius', 'period']) {
    for (final p in d.params) {
      if (p.key == k) return p;
    }
  }
  return null;
}

/// Druh efektu: tvary mozaiky, barvy neonu, zrcadla.
ParamSpec? styleParam(FxDef d) {
  for (final p in d.params) {
    if (paramNames(d.id, p.key) != null) return p;
  }
  return null;
}

FxItem cameraFx(String id) {
  final now = DateTime.now();
  return fxWith(id, id == 'date' ? {'day': now.day * 1.0, 'month': now.month * 1.0, 'year': now.year * 1.0} : const {});
}

/// Vse, co si fotak pamatuje do priste.
class CameraSetup {
  int tool = -1; // -1 bez vzhledu, jinak nastroj MLAB
  int look = 0; // filtr, u DITHR paleta
  double lookAmount = 1; // intenzita vzhledu
  List<FxItem?> fx = [null, null, null];
  int grid = 1;
  int gridTurn = 0;
  bool level = false; // cara horizontu
  bool tube = false; // trubicove vodovahy
  bool bubble = false; // kruhova vodovaha
  bool degrees = false;
  bool tiltOn = false; // hlidat uhel podle ulozene polohy
  bool tiltOrbit = true; // foti se dokola, jinak z jednoho mista
  bool tiltAuto = false; // vyfotit samo, kdyz vsechno sedi
  double tiltStep = 10; // o kolik se pri foceni dokola pootocit, 0 = nehlidat
  double tiltTol = 1; // povolena odchylka ve stupnich
  Pose? tiltRef; // uhel, ktery se hlida
  bool histogram = false;
  List<Dot> points = [];
  int pointShape = 0;
  int pointColor = 5;
  double pointSize = 1;
  bool pointLink = false;
  double pointReach = 0.4;
  bool dotMode = false; // zalozka Body: false krize, true kulicky
  List<Dot> dots = [];
  int dotColor = 0;
  double dotSize = 1;
  bool dotLink = false;
  double dotReach = 0.25; // nejdelsi spojeni, podil sirky hledacku
  bool ghostMove = true; // prstem jde s prekryvem hybat
  Offset ghostShift = Offset.zero;
  double ghostScale = 1;
  double ghostAngle = 0;
  int ghostRot = 0; // rucni otoceni po ctvrtkach
  double ghostOpacity = 0.5;
  bool ghostDiff = false;
  double ghostContrast = 0;
  double ghostLight = 0;
  double ghostEdges = 0;
  bool ghostPip = true; // maly nahled prekryvu v rohu
  int flash = 0;
  int timer = 0;
  bool original = false; // ulozit i fotku bez efektu

  bool get active => tool >= 0 || fx.any((e) => e != null);

  Params params() {
    final t = tool < 0 ? 3 : tool;
    final p = Params(tool: t, pixelSize: t == 0 ? 3 : 1);
    if (tool == 0) p.palette = clampInt(look, 0, kPalettes.length - 1);
    if (tool > 0) p.look = clampInt(look, 0, looksFor(tool).length - 1);
    p.lookAmount = lookAmount;
    p.fx = [for (final e in fx) if (e != null) e.copy()];
    return p;
  }

  Map<String, dynamic> toJson() => {
        'tool': tool,
        'look': look,
        'lookAmount': lookAmount,
        'fx': [for (final e in fx) e?.toJson()],
        'grid': grid,
        'gridTurn': gridTurn,
        'level': level,
        'tube': tube,
        'bubble': bubble,
        'degrees': degrees,
        'tiltOn': tiltOn,
        'tiltOrbit': tiltOrbit,
        'tiltAuto': tiltAuto,
        'tiltStep': tiltStep,
        'tiltTol': tiltTol,
        'tiltRef': tiltRef?.m,
        'histogram': histogram,
        'points': [for (final d in points) d.toJson()],
        'pointShape': pointShape,
        'pointColor': pointColor,
        'pointSize': pointSize,
        'pointLink': pointLink,
        'pointReach': pointReach,
        'dotSize': dotSize,
        'dotMode': dotMode,
        'dots': [for (final d in dots) d.toJson()],
        'dotColor': dotColor,
        'dotLink': dotLink,
        'dotReach': dotReach,
        'ghostMove': ghostMove,
        'ghostX': ghostShift.dx,
        'ghostY': ghostShift.dy,
        'ghostScale': ghostScale,
        'ghostAngle': ghostAngle,
        'ghostRot': ghostRot,
        'ghostOpacity': ghostOpacity,
        'ghostDiff': ghostDiff,
        'ghostContrast': ghostContrast,
        'ghostLight': ghostLight,
        'ghostEdges': ghostEdges,
        'ghostPip': ghostPip,
        'flash': flash,
        'timer': timer,
        'original': original,
      };

  void read(Map j) {
    int i(String k, int d) => (j[k] as num?)?.toInt() ?? d;
    tool = clampInt(i('tool', -1), -1, 3);
    look = max(0, i('look', 0));
    final list = j['fx'] as List? ?? const [];
    fx = [
      for (var k = 0; k < 3; k++)
        k < list.length && list[k] is Map ? FxItem.fromJson(Map<String, dynamic>.from(list[k] as Map)) : null
    ];
    grid = clampInt(i('grid', 1), 0, kGridNames.length - 1);
    gridTurn = i('gridTurn', 0);
    level = j['level'] == true;
    tube = j['tube'] == true;
    bubble = j['bubble'] == true;
    degrees = j['degrees'] == true;
    tiltOn = j['tiltOn'] == true;
    tiltOrbit = j['tiltOrbit'] != false;
    tiltAuto = j['tiltAuto'] == true;
    // otoceni kolem svisle osy z minula uz neplati, sklon a naklon ano
    tiltRef = Pose.read(j['tiltRef'], run: -1);
    histogram = j['histogram'] == true;
    points = [for (final o in j['points'] as List? ?? const []) Dot.fromJson(o as List, color: 5)];
    double x(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
    dotMode = j['dotMode'] == true;
    dots = [for (final o in j['dots'] as List? ?? const []) Dot.fromJson(o as List)];
    double r(String k, double d, double a, double b) => x(k, d).clamp(a, b).toDouble();
    lookAmount = r('lookAmount', 1, 0, 1);
    tiltStep = r('tiltStep', 10, 0, 45).roundToDouble();
    tiltTol = r('tiltTol', 1, 0.3, 3);
    pointShape = clampInt(i('pointShape', 0), 0, kPointShapes.length - 1);
    pointColor = clampInt(i('pointColor', 5), 0, kDotColors.length - 1);
    pointSize = r('pointSize', 1, 0.5, 3);
    pointLink = j['pointLink'] == true;
    pointReach = r('pointReach', 0.4, 0.04, 1.4);
    dotSize = r('dotSize', 1, 0.5, 3);
    ghostContrast = r('ghostContrast', 0, -1, 1);
    ghostLight = r('ghostLight', 0, -1, 1);
    ghostEdges = r('ghostEdges', 0, 0, 1);
    ghostPip = j['ghostPip'] != false;
    dotColor = clampInt(i('dotColor', 0), 0, kDotColors.length - 1);
    dotLink = j['dotLink'] == true;
    dotReach = x('dotReach', 0.25);
    ghostMove = j['ghostMove'] != false;
    ghostShift = Offset(x('ghostX', 0), x('ghostY', 0));
    ghostScale = x('ghostScale', 1);
    ghostAngle = x('ghostAngle', 0);
    ghostRot = i('ghostRot', 0);
    ghostOpacity = ((j['ghostOpacity'] as num?) ?? 0.5).toDouble().clamp(0.0, 1.0).toDouble();
    ghostDiff = j['ghostDiff'] == true;
    flash = clampInt(i('flash', 0), 0, 2);
    timer = i('timer', 0);
    original = j['original'] == true;
  }
}

/// Jedna fotka z tohoto foceni.
class CameraShot {
  final String original; // soubor primo z fotaku
  final Params? params; // null = bez efektu
  final int tool;
  final Pose? pose; // jak byl telefon natoceny
  String? file; // hotova fotka
  Uint8List? thumb;
  String? error;
  CameraShot(this.original, this.params, this.tool, [this.pose]);
  bool get busy => file == null && error == null;
}

class _DevelopJob {
  final String path;
  final String out;
  final Params? params;
  final int side;
  const _DevelopJob(this.path, this.out, this.params, this.side);
}

/// Vyvola fotku v plnem rozliseni a vrati jeji nahled.
Uint8List _develop(_DevelopJob j) {
  final f = decodeToFrame(DecodeJob(File(j.path).readAsBytesSync(), j.params == null ? 900 : j.side));
  final p = j.params;
  var done = f;
  if (p != null) {
    done = renderFrame(RenderJob(f.rgba, f.w, f.h, p, f.w));
    File(j.out).writeAsBytesSync(encodeJpgFrame(done, 95));
  }
  final k = 480 / max(done.w, done.h);
  return encodeJpgFrame(resizeBox(done, max(1, (done.w * k).round()), max(1, (done.h * k).round())), 85);
}

/// Otevre fotku v editoru vybraneho nastroje.
typedef EditShot = Future<void> Function(int tool, Uint8List bytes, Params? params);

/// Fotak MLAB: zive efekty, prekryv predchozi fotky, vlastni body a mrizky.
class CameraPage extends StatefulWidget {
  final EditShot? onEdit;
  const CameraPage({super.key, this.onEdit});

  @override
  State<CameraPage> createState() => CameraPageState();
}

class CameraPageState extends State<CameraPage> with WidgetsBindingObserver {
  final setup = CameraSetup();
  final view = CameraView();
  final shots = <CameraShot>[];
  final _tick = ValueNotifier<int>(0);
  final _picker = ImagePicker();

  CameraInfo? info;
  CameraFail? fail;
  bool front = false;
  bool afLock = false; // ostrost zustava, jak je
  bool aeLock = false; // jas taky
  bool wbLock = false;
  bool get locked => afLock && aeLock && wbLock;
  double zoom = 1;
  double ev = 0;
  bool evOpen = false;
  int panel = 0; // 0 vzhled, 1 efekty, 2 prekryv, 3 body, 4 mrizka, -1 zavreno
  int slot = 0; // upravovany efekt
  bool auto = false; // efekt se meni sam
  int countdown = 0;
  bool shooting = false;
  bool flashOn = false;
  int turn = 0;
  double liveFps = 0;

  int _run = 0; // cislo bezici smycky
  int _show = 0; // posledni zobrazeny snimek
  RenderPool? _pool;
  int _liveW = 420;
  int _rawW = 900; // bez efektu
  String _sent = '';
  Timer? _saveTimer, _focusTimer, _autoTimer, _countTimer;
  Future<void> _work = Future.value();
  double _zoomFrom = 1;
  int _fingers = 0;
  double _drag = 0;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (isMobile) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      WakelockPlus.enable().catchError((_) {});
    }
    _load().whenComplete(start);
  }

  @override
  void dispose() {
    _gone = true;
    WidgetsBinding.instance.removeObserver(this);
    for (final t in [_saveTimer, _focusTimer, _autoTimer, _countTimer, _noteTimer]) {
      t?.cancel();
    }
    _saveNow();
    _run++;
    LiveCamera.close().catchError((_) {});
    _pool?.close();
    view.live?.dispose();
    view.ghost?.dispose();
    view.ghostLines?.dispose();
    _tick.dispose();
    if (isMobile) {
      SystemChrome.setPreferredOrientations([]);
      WakelockPlus.disable().catchError((_) {});
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // na pozadi fotak pustit, jinak by ho nemohly pouzit jine aplikace
    if (s == AppLifecycleState.paused && info != null) {
      _away = true;
      stop();
    } else if (s == AppLifecycleState.paused && _covered) {
      LiveCamera.close().catchError((_) {}); // poloha se na pozadi nemeri
    }
    if (s == AppLifecycleState.resumed && _away) {
      _away = false;
      if (!_covered) start();
    }
  }

  bool _away = false;

  bool _covered = false; // nad fotakem je editor nebo prohlizeni

  // ----- pamet -----

  Future<File> _file(String n) async => File('${(await EditorModel.dataDir()).path}/$n');

  Future<void> _load() async {
    try {
      final f = await _file('camera.json');
      if (await f.exists()) setup.read(jsonDecode(await f.readAsString()) as Map);
      final g = await _file('camera_ghost.jpg');
      if (await g.exists()) await _loadGhost(await g.readAsBytes());
    } catch (_) {}
    _apply();
  }

  void _saveNow() {
    final text = jsonEncode(setup.toJson());
    () async {
      try {
        await (await _file('camera.json')).writeAsString(text);
      } catch (_) {}
    }();
  }

  /// Zmena nastaveni: prekreslit a ulozit.
  void edit(VoidCallback f) {
    if (_gone) return;
    setState(f);
    _apply();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _saveNow);
  }

  void _apply() {
    if (_gone) return;
    view
      ..grid = setup.grid
      ..gridTurn = setup.gridTurn
      ..points = setup.points
      ..pointLinks = setup.pointLink ? linkDots(setup.points, setup.pointReach) : const []
      ..ghostContrast = setup.ghostContrast
      ..ghostLight = setup.ghostLight
      ..ghostEdges = setup.ghostEdges
      ..ghostOpacity = setup.ghostOpacity
      ..ghostDiff = setup.ghostDiff
      ..level = setup.level
      ..tube = setup.tube
      ..bubble = setup.bubble
      ..degrees = setup.degrees
      ..tiltStep = setup.tiltStep
      ..dots = setup.dots
      ..links = setup.dotLink ? linkDots(setup.dots, setup.dotReach) : const []
      ..ghostShift = setup.ghostShift
      ..ghostScale = setup.ghostScale
      ..ghostAngle = setup.ghostAngle;
    if (view.dotSel >= setup.dots.length) view.dotSel = -1;
    if (!setup.histogram) view.histogram = null;
    _guide();
    if (view.selected >= setup.points.length) view.selected = -1;
    _placeGhost();
    _tick.value++;
  }

  // ----- fotak -----

  Future<void> start() async {
    final my = ++_run;
    if (_gone) return;
    try {
      final i = await LiveCamera.open(front: front);
      if (my != _run) return;
      setState(() {
        info = i;
        fail = null;
        zoom = 1;
        ev = 0;
        afLock = aeLock = wbLock = false;
        view.focus = view.expo = null;
        view.afLock = view.aeLock = false;
      });
      _loop(my);
    } on CameraFail catch (e) {
      if (my == _run && mounted) setState(() => fail = e);
    }
  }

  /// [keep]: hned se zase otevre, natoceni telefonu se mezitim meri dal.
  void stop({bool keep = false}) {
    _run++;
    _countTimer?.cancel();
    LiveCamera.close(keep: keep).catchError((_) {});
    if (!_gone && mounted) {
      setState(() {
        info = null;
        countdown = 0;
      });
    }
  }

  static Future<ui.Image> _image(Frame f) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(f.rgba, f.w, f.h, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  void _setLive(ui.Image im, int t) {
    final old = view.live;
    view
      ..live = im
      ..liveTurn = t;
    _tick.value++;
    // stary obrazek uvolnit, az ho malir opravdu nepotrebuje
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// Zivy obraz: nejnovejsi snimek z fotaku dostane efekty na volnem jadre a ukaze se.
  Future<void> _loop(int my) async {
    bool on() => my == _run && !_gone;
    final sw = Stopwatch()..start();
    var flying = 0, seq = 0, frames = 0, since = 0;
    _show = -1;
    while (on()) {
      final live = setup.active;
      if (live && _pool == null) {
        final pool = _pool = RenderPool(RenderPool.lanes(most: 4));
        await pool.start();
        _sent = '';
        if (!on()) return;
      }
      if (flying >= (live ? max(1, _pool!.size) : 2)) {
        await Future<void>.delayed(const Duration(milliseconds: 3));
        continue;
      }
      final dither = setup.tool == 0;
      final want = !live ? _rawW : (dither ? 450 : _liveW);
      CameraPicture? pic;
      try {
        pic = await LiveCamera.grab(want);
      } on CameraFail catch (e) {
        if (on()) setState(() => fail = e);
        return;
      }
      if (!on()) return;
      if (pic == null) {
        await Future<void>.delayed(const Duration(milliseconds: 6));
        continue;
      }
      final pose = Pose.read(pic.pose, run: pic.poseRun, gyro: pic.gyro);
      view
        ..pose = pose
        ..front = front
        ..turn = pic.turn
        ..roll = pose == null ? pic.roll : pose.roll;
      _guide();
      if (pic.turn != turn) {
        turn = pic.turn;
        _placeGhost();
      }
      final f = Frame(pic.w, pic.h, pic.rgba);
      if (setup.histogram && seq % 4 == 0) view.histogram = histogramOf(f);
      final t = pic.turn, n = seq++;
      flying++;
      Future<Frame> job;
      var show = 0;
      if (live) {
        // efekty se pocitaji na spravne otocenem obrazu, stejne jako na hotove fotce
        final p = setup.params()
          ..rot = (4 - t) % 4
          ..video = true;
        final sig = jsonEncode(p.toJson());
        if (sig != _sent) {
          _sent = sig;
          _pool!.setup(p, null);
        }
        final outW = dither ? 600 : (t.isOdd ? f.h : f.w);
        final s = sw.elapsedMilliseconds / 1000;
        show = t;
        job = _pool!.render(f, outW: outW, index: (s * 30).round(), time: s, phase: (s / 4) % 1);
      } else {
        job = Future.value(f);
      }
      job.then((r) async {
        if (!on() || n < _show) return;
        final im = await _image(r);
        if (!on() || n < _show) return im.dispose();
        _show = n;
        _setLive(im, show);
        frames++;
      }).catchError((Object _) {}).whenComplete(() => flying--);
      // velikost zivého obrazu podle toho, jak telefon stiha
      final span = sw.elapsedMilliseconds - since;
      if (span > 900) {
        liveFps = frames * 1000 / span;
        if (live && !dither) {
          if (liveFps < 17) _liveW = max(240, (_liveW * 0.86).round());
          if (liveFps > 25) _liveW = min(600, (_liveW * 1.06).round());
        }
        if (!live) {
          if (liveFps < 15) _rawW = max(480, (_rawW * 0.86).round());
          if (liveFps > 26) _rawW = min(900, (_rawW * 1.06).round());
        }
        frames = 0;
        since = sw.elapsedMilliseconds;
      }
    }
  }

  String note = '';
  Timer? _noteTimer;

  /// Kratka zprava nahore v hledacku, dole by zakryla spoust.
  void _say(String t) {
    if (!mounted) return;
    setState(() => note = t);
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => note = '');
    });
  }

  Future<void> _quiet(Future<void> f) async {
    try {
      await f;
    } catch (_) {}
  }

  void setZoom(double z) {
    final i = info;
    if (i == null) return;
    setState(() => zoom = z.clamp(i.minZoom, max(i.minZoom, i.maxZoom)).toDouble());
    _quiet(LiveCamera.zoom(zoom));
  }

  void setEv(double v) {
    setState(() => ev = v);
    _quiet(LiveCamera.ev(v));
  }

  // ----- ostrost a jas -----

  bool get _split => view.focus != null && view.expo != null && view.focus != view.expo;

  void _meter({bool refocus = false, bool remeter = false}) {
    final f = view.focus, e = view.expo;
    view
      ..afLock = afLock
      ..aeLock = aeLock;
    if (!_gone) _tick.value++;
    _quiet(LiveCamera.meter(
        fx: f?.dx,
        fy: f?.dy,
        ex: e?.dx,
        ey: e?.dy,
        refocus: refocus,
        remeter: remeter,
        afLock: afLock,
        aeLock: aeLock,
        wbLock: wbLock));
    // znacky zmizi, kdyz neni nic zamcene ani oddelene
    _focusTimer?.cancel();
    if (afLock || aeLock || _split) return;
    _focusTimer = Timer(const Duration(milliseconds: 2500), () {
      view.focus = view.expo = null;
      if (!_gone) _tick.value++;
    });
  }

  /// Zamek nahore: vsechno najednou, nebo zase automatika.
  void toggleLock() {
    final on = !locked;
    setState(() => afLock = aeLock = wbLock = on);
    if (!on) view.focus = view.expo = null;
    _meter(refocus: !on, remeter: !on);
    _say(tr(on ? 'Ostrost, expozice a barvy jsou zamčené' : 'Ostrost, expozice a barvy se zase řídí samy'));
  }

  /// Klepnuti: zaostri a zmeri jas. Se zamcenou ostrosti meni uz jen jas.
  void focusAt(Offset p) {
    if (info == null) return;
    if (afLock) {
      view.expo = p;
      _meter(remeter: true);
      return;
    }
    view.focus = view.expo = p;
    setState(() => wbLock = false);
    _meter(refocus: true, remeter: true);
  }

  /// Podrzeni: ostrost se zamkne tady. Jas se dal ridi zvlast.
  void lockFocusAt(Offset p) {
    if (info == null) return;
    HapticFeedback.mediumImpact();
    view.focus = p;
    if (!aeLock || view.expo == null) view.expo = p;
    setState(() => afLock = true);
    if (!_taught) _say(tr('Ostrost je zamčená. Sluníčko přetáhni tam, odkud se má měřit jas.'));
    _taught = true;
    _meter(refocus: true, remeter: !aeLock);
  }

  bool _taught = false;

  void setAfLock(bool v) {
    setState(() => afLock = v);
    if (!v) view.focus = view.expo ?? view.focus;
    _meter(refocus: !v);
  }

  void setAeLock(bool v) {
    setState(() => aeLock = v);
    _meter(remeter: !v);
  }

  /// Zpatky na plnou automatiku.
  void unlock() {
    setState(() {
      afLock = aeLock = wbLock = false;
      note = '';
    });
    view.focus = view.expo = null;
    _meter(refocus: true, remeter: true);
  }

  int _metered = 0;

  /// Tazeni znacky jasu nebo ostrosti, fotaku se posila jen parkrat za sekundu.
  void _dragMeter(Offset p, {bool end = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_marker == 1) view.expo = p;
    if (_marker == 2) view.focus = p;
    _tick.value++;
    if (!end && now - _metered < 140) return;
    _metered = now;
    _meter(refocus: _marker == 2, remeter: _marker == 1);
    if (end && mounted) setState(() {});
  }

  void flip() {
    front = !front;
    setup.tiltRef = _ghostPose = null; // druhy fotak kouka na druhou stranu
    view.tilt = null;
    stop(keep: true);
    start();
  }

  // ----- hlidani uhlu -----

  bool _sat = false; // uhel uz sedel, zavibrovat jen jednou
  int? _readyAt; // od kdy vsechno sedi, pro samocinne foceni

  /// Kazdy snimek: jak daleko je telefon od ulozeneho uhlu.
  void _guide() {
    final now = view.pose;
    var ref = setup.tiltRef;
    if (!setup.tiltOn || now == null || ref == null) {
      view.tilt = null;
      _readyAt = null;
      _sat = false;
      return;
    }
    if (now.gyro && (ref.run != now.run || !ref.gyro)) {
      // mereni zacalo znovu: otoceni dokola se pocita odsud, sklon a naklon zustavaji
      ref = ref.turned(yawBetween(now, ref, front), run: now.run, gyro: true);
      setup.tiltRef = ref;
    }
    final t = view.tilt =
        TiltGuide.of(now, ref, front: front, orbit: setup.tiltOrbit, step: setup.tiltStep, tol: setup.tiltTol);
    if (t.ready != _sat) {
      _sat = t.ready;
      if (_sat) HapticFeedback.lightImpact();
    }
    // samo jen pri foceni dokola: po fotce se krok pocita znovu, takze se nefoti porad
    final auto = setup.tiltAuto && t.ready && t.toGo != null && !shooting && countdown == 0 && info != null;
    if (!auto) {
      _readyAt = null;
      return;
    }
    final ms = DateTime.now().millisecondsSinceEpoch;
    _readyAt ??= ms;
    if (ms - _readyAt! < 250) return; // telefon musi chvilku drzet, jinak by byla fotka rozmazana
    _readyAt = null;
    _multi = true;
    shoot(multi: true);
  }

  void setTilt(bool on) => edit(() {
        setup.tiltOn = on;
        // zadny uhel z drivejska: zacne se tim, jak telefon drzis ted
        if (on && setup.tiltRef == null && view.ghost != null && _ghostPose == null) {
          _say(tr('Srovnej fotku podle overlay a klepni na Uložit úhel'));
        }
        if (on && setup.tiltRef == null) setup.tiltRef = _ghostPose;
      });

  Pose? _ghostPose; // jak byl telefon natoceny u fotky v prekryvu

  void holdAngle() {
    final p = view.pose;
    if (p == null) return;
    HapticFeedback.mediumImpact();
    edit(() => setup.tiltRef = p);
    _say(tr('Úhel je uložený. Další fotky podle něj srovnáš.'));
  }

  /// Po fotce: prvni urci uhel, u foceni dokola se dalsi krok pocita od ni. Sklon a naklon zustavaji
  /// podle prvni fotky, jinak by se male chyby scitaly a uhel by pomalu ujizdel.
  void _anchor(Pose? p) {
    if (!setup.tiltOn || p == null) return;
    final ref = setup.tiltRef;
    if (ref == null) {
      setup.tiltRef = p;
    } else if (setup.tiltOrbit) {
      setup.tiltRef = ref.turned(yawBetween(p, ref, front), run: p.run, gyro: p.gyro);
    }
    _guide();
  }

  // ----- prekryv -----

  Future<void> _loadGhost(Uint8List bytes) async {
    final f = await compute(decodeToFrame, DecodeJob(await ensureReadable(bytes), 1600));
    final im = await _image(f);
    final lines = await _image(await compute(outlineOf, f));
    if (_gone) {
      im.dispose();
      return lines.dispose();
    }
    final old = view.ghost, oldLines = view.ghostLines;
    setState(() {
      view.ghost = im;
      view.ghostLines = lines;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old?.dispose();
      oldLines?.dispose();
    });
    _placeGhost();
    _tick.value++;
  }

  /// Fotka na sirku lezi v hledacku tak, jak telefon prave drzis.
  void _placeGhost() {
    final g = view.ghost;
    if (g == null) return;
    final wide = g.width > g.height;
    view.ghostTurn = ((wide == turn.isOdd ? turn : (wide ? 1 : 0)) + setup.ghostRot) % 4;
  }

  /// [pose]: natoceni telefonu u teto fotky. [series]: dalsi fotka ze serie, hlidany uhel se nemeni.
  Future<void> setGhost(Uint8List bytes, {Pose? pose, bool series = false}) async {
    try {
      _ghostPose = pose;
      if (!series) setup.tiltRef = pose;
      setup.ghostRot = 0;
      resetGhost();
      await _loadGhost(bytes);
      await (await _file('camera_ghost.jpg')).writeAsBytes(bytes);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _say(tr(e.toString().replaceFirst('Exception: ', '')));
    }
  }

  void resetGhost() => edit(() {
        setup.ghostShift = Offset.zero;
        setup.ghostScale = 1;
        setup.ghostAngle = 0;
      });

  bool get ghostMoved => setup.ghostShift != Offset.zero || setup.ghostScale != 1 || setup.ghostAngle != 0;

  /// Jemne doladeni prekryvu tlacitky.
  void tuneGhost({double x = 0, double y = 0, double zoom = 1, double turn = 0}) => edit(() {
        setup.ghostShift += Offset(x, y);
        setup.ghostScale = (setup.ghostScale * zoom).clamp(0.2, 10.0).toDouble();
        setup.ghostAngle += turn;
      });

  Future<void> pickGhost() async {
    final f = await _picker.pickImage(source: ImageSource.gallery);
    if (f == null) return;
    await setGhost(await f.readAsBytes());
    if (setup.tiltOn) _say(tr('Srovnej fotku podle overlay a klepni na Uložit úhel'));
  }

  Future<void> clearGhost() async {
    final old = view.ghost, oldLines = view.ghostLines;
    setState(() => view.ghost = view.ghostLines = null);
    _tick.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old?.dispose();
      oldLines?.dispose();
    });
    try {
      final f = await _file('camera_ghost.jpg');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  // ----- efekty -----

  void setFx(int s, String? id) => edit(() {
        setup.fx[s] = id == null ? null : cameraFx(id);
        slot = s;
      });

  /// Tah prstem do strany: dalsi efekt, jako kolecko na PowerPlay.
  void stepFx(int d) {
    final now = setup.fx[slot]?.id;
    final i = now == null ? -1 : kCameraFx.indexOf(now);
    final n = kCameraFx.length + 1; // posledni misto = bez efektu
    final next = ((i < 0 ? n - 1 : i) + d + n) % n;
    setFx(slot, next == n - 1 ? null : kCameraFx[next]);
    HapticFeedback.selectionClick();
  }

  void setAuto(bool v) {
    setState(() => auto = v);
    _autoTimer?.cancel();
    if (v) {
      _autoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (info != null && !shooting) stepFx(1);
      });
    }
  }

  void mix() {
    final r = Random();
    final ids = [...kCameraFx.where((e) => e != 'date')]..shuffle(r);
    edit(() {
      final n = 1 + r.nextInt(3);
      setup.fx = [for (var i = 0; i < 3; i++) i < n ? cameraFx(ids[i]) : null];
      for (final e in setup.fx) {
        if (e == null) continue;
        final s = styleParam(fxById(e.id));
        if (s != null) e.params[s.key] = r.nextInt(s.max.round() + 1).toDouble();
      }
      slot = 0;
    });
  }

  // ----- foceni -----

  bool _multi = false; // fotka se hned stane dalsim prekryvem

  /// Leva spoust jen fotka, prava fotku rovnou ulozi i jako prekryv pro dalsi zaber.
  void shutter({bool multi = false}) {
    if (info == null || shooting) return;
    if (countdown > 0) {
      _countTimer?.cancel();
      setState(() => countdown = 0);
      return;
    }
    _multi = multi;
    if (setup.timer == 0) {
      shoot(multi: multi);
      return;
    }
    setState(() => countdown = setup.timer);
    _countTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      HapticFeedback.selectionClick();
      setState(() => countdown--);
      if (countdown <= 0) {
        t.cancel();
        shoot(multi: _multi);
      }
    });
  }

  Future<void> shoot({bool multi = false}) async {
    if (shooting) return;
    setState(() {
      shooting = true;
      flashOn = true;
    });
    HapticFeedback.mediumImpact();
    Timer(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => flashOn = false);
    });
    try {
      final path = '${(await tempDir()).path}/MLAB_${DateTime.now().millisecondsSinceEpoch}_o.jpg';
      final p = setup.active ? setup.params() : null;
      final pose = view.pose;
      await LiveCamera.capture(path, flash: setup.flash);
      _anchor(pose);
      final s = CameraShot(path, p, setup.tool, pose);
      shots.add(s);
      // originaly z dlouheho foceni nesmi zaplnit telefon, v galerii uz jsou
      if (shots.length > 40) {
        final old = shots.removeAt(0);
        for (final f in {old.original, old.file}) {
          if (f != null) File(f).delete().ignore();
        }
      }
      _work = _work.then((_) => _finish(s));
      if (multi) await setGhost(await File(path).readAsBytes(), pose: pose, series: setup.tiltOn);
    } catch (e) {
      if (mounted) _say(tr(e.toString()));
    } finally {
      if (mounted) setState(() => shooting = false);
    }
  }

  Future<void> _finish(CameraShot s) async {
    final out = s.params == null ? s.original : s.original.replaceFirst('_o.jpg', '.jpg');
    try {
      try {
        s.thumb = await compute(_develop, _DevelopJob(s.original, out, s.params, 4096));
      } catch (_) {
        // malo pameti na plne rozliseni
        s.thumb = await compute(_develop, _DevelopJob(s.original, out, s.params, 2048));
      }
      await Gal.putImage(out);
      if (setup.original && s.params != null) await Gal.putImage(s.original);
      s.file = out;
    } catch (e) {
      s.error = e.toString();
      if (mounted) _say(tr('Uložení selhalo: {0}', [e]));
    }
    if (mounted) setState(() {});
  }

  Future<void> openShots() async {
    if (shots.isEmpty) return;
    _covered = true;
    stop(keep: true);
    final again = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => ShotsPage(shots, onEdit: widget.onEdit, onGhost: (s) async => setGhost(await File(s.original).readAsBytes(), pose: s.pose))));
    _covered = false;
    if (!mounted) return;
    if (again == true) setState(() => panel = 2);
    SystemChrome.setPreferredOrientations(isMobile ? [DeviceOrientation.portraitUp] : []);
    start();
  }

  // ----- dotyky v hledacku -----

  int _pointAt(Offset o, Size s) {
    var best = -1;
    var d = 34.0;
    for (var i = 0; i < setup.points.length; i++) {
      final k = (Offset(setup.points[i].at.dx * s.width, setup.points[i].at.dy * s.height) - o).distance;
      if (k < d) {
        d = k;
        best = i;
      }
    }
    return best;
  }

  static Offset _clamp(Offset o) => Offset(o.dx.clamp(0.0, 1.0).toDouble(), o.dy.clamp(0.0, 1.0).toDouble());

  // ----- kulicky -----

  final _undo = <List<Dot>>[];

  void _editDots(VoidCallback f) {
    _undo.add([...setup.dots]);
    if (_undo.length > 60) _undo.removeAt(0);
    edit(f);
  }

  void undoDots() {
    if (_undo.isEmpty) return;
    edit(() {
      setup.dots = _undo.removeLast();
      view.dotSel = -1;
    });
  }

  bool get canUndoDots => _undo.isNotEmpty;

  static const maxDots = 200;
  static const maxPoints = 40;

  void addDot(Offset p, {bool snapshot = true}) {
    if (setup.dots.length >= maxDots) {
      _say(tr('Kuliček může být nejvýš {0}', [maxDots]));
      return;
    }
    void add() => setup.dots = [...setup.dots, Dot(p, setup.dotColor, size: setup.dotSize)];
    snapshot ? _editDots(add) : edit(add);
  }

  int _dotAt(Offset o, Size s, double near) {
    var best = -1;
    for (var i = 0; i < setup.dots.length; i++) {
      final a = setup.dots[i].at;
      final k = (Offset(a.dx * s.width, a.dy * s.height) - o).distance;
      if (k < near) {
        near = k;
        best = i;
      }
    }
    return best;
  }

  void _moveDot(int i, Offset p) => setup.dots = [
        for (var k = 0; k < setup.dots.length; k++) k == i ? setup.dots[k].copyWith(at: p) : setup.dots[k],
      ];

  void removeDot([int? i]) => _editDots(() {
        setup.dots = i == null ? [] : ([...setup.dots]..removeAt(i));
        view.dotSel = -1;
      });

  void _tap(Offset o, Size s) {
    final p = _clamp(Offset(o.dx / s.width, o.dy / s.height));
    if (panel != 3) return focusAt(p);
    if (setup.dotMode) {
      final hit = _dotAt(o, s, 13);
      if (hit >= 0) {
        setState(() => view.dotSel = view.dotSel == hit ? -1 : hit);
      } else {
        view.dotSel = -1;
        addDot(p);
      }
      _tick.value++;
      return;
    }
    final hit = _pointAt(o, s);
    if (hit >= 0) {
      setState(() => view.selected = view.selected == hit ? -1 : hit);
    } else if (setup.points.length < maxPoints) {
      edit(() {
        setup.points = [
          ...setup.points,
          Dot(p, setup.pointColor, shape: setup.pointShape, size: setup.pointSize)
        ];
        view.selected = setup.points.length - 1;
      });
    } else {
      _say(tr('Bodů může být nejvýš {0}', [maxPoints]));
    }
    _tick.value++;
  }

  /// Sipky: posune vybrany bod nebo kulicku.
  void nudge(double dx, double dy) {
    if (setup.dotMode) {
      final i = view.dotSel;
      if (i >= 0 && i < setup.dots.length) edit(() => _moveDot(i, _clamp(setup.dots[i].at + Offset(dx, dy))));
      return;
    }
    final i = view.selected;
    if (i < 0 || i >= setup.points.length) return;
    edit(() => setup.points[i] = setup.points[i].copyWith(at: _clamp(setup.points[i].at + Offset(dx, dy))));
  }

  void removePoint([int? i]) => edit(() {
        if (i == null) {
          setup.points = [];
        } else {
          setup.points = [...setup.points]..removeAt(i);
        }
        view.selected = -1;
      });

  Offset? _grip; // posun prstu proti bodu, bod pod prst neposkoci
  int _marker = 0; // tazena znacka: 1 jas, 2 ostrost
  bool _trace = false; // tahem se kladou kulicky
  Offset? _lastDot;
  // stav prekryvu na zacatku tahu
  bool _moving = false;
  Offset _from = Offset.zero, _shiftFrom = Offset.zero;
  double _scaleFrom = 1, _angleFrom = 0;

  void _scaleStart(ScaleStartDetails d, Size s) {
    _zoomFrom = zoom;
    _fingers = d.pointerCount;
    _drag = 0;
    _grip = null;
    _marker = 0;
    _moving = _trace = false;
    final o = d.localFocalPoint;
    Offset px(Offset p) => Offset(p.dx * s.width, p.dy * s.height);
    if (d.pointerCount == 1 && panel == 3) {
      final i = setup.dotMode ? _dotAt(o, s, 24) : _pointAt(o, s);
      if (i >= 0) {
        final p = setup.dotMode ? setup.dots[i].at : setup.points[i].at;
        if (setup.dotMode) {
          _undo.add([...setup.dots]);
          view.dotSel = i;
        } else {
          view.selected = i;
        }
        _grip = px(p) - o;
        view.loupe = p;
        setState(() {});
      } else if (setup.dotMode) {
        _trace = true;
        _lastDot = null;
      }
      return;
    }
    if (d.pointerCount == 1) {
      final e = view.expo, f = view.focus;
      if (e != null && (px(e) - o).distance < 30) {
        _marker = 1;
        _grip = px(e) - o;
        return;
      }
      if (f != null && (px(f) - o).distance < 40) {
        _marker = 2;
        _grip = px(f) - o;
        return;
      }
    }
    if (panel == 2 && setup.ghostMove && view.ghost != null) {
      _moving = true;
      _from = o;
      _shiftFrom = setup.ghostShift;
      _scaleFrom = setup.ghostScale;
      _angleFrom = setup.ghostAngle;
    }
  }

  void _scaleUpdate(ScaleUpdateDetails d, Size s) {
    if (_moving) {
      // jeden prst posouva, dva i zvetsuji a otaceji kolem mista mezi prsty
      final scale = (_scaleFrom * d.scale).clamp(0.2, 10.0).toDouble();
      final k = scale / _scaleFrom;
      const dead = 0.05; // male pootoceni pri zvetsovani se nepocita
      final a = d.rotation.abs() < dead ? 0.0 : d.rotation - dead * d.rotation.sign;
      final c = Offset(s.width * (0.5 + _shiftFrom.dx), s.height * (0.5 + _shiftFrom.dy)) - _from;
      final at = d.localFocalPoint + Offset(c.dx * cos(a) - c.dy * sin(a), c.dx * sin(a) + c.dy * cos(a)) * k;
      edit(() {
        setup.ghostScale = scale;
        setup.ghostAngle = _angleFrom + a;
        setup.ghostShift = Offset(at.dx / s.width - 0.5, at.dy / s.height - 0.5);
      });
      return;
    }
    if (d.pointerCount > 1) {
      _fingers = 2;
      if (view.loupe == null) setZoom(_zoomFrom * d.scale);
      return;
    }
    final o = d.localFocalPoint + (_grip ?? Offset.zero);
    final p = _clamp(Offset(o.dx / s.width, o.dy / s.height));
    if (_marker > 0) return _dragMeter(p);
    if (_trace) {
      // obtazeni tahem: kulicka kazdych par milimetru
      final last = _lastDot;
      view.loupe = p;
      if (last == null || (last - o).distance > 24) {
        if (setup.dots.length < CameraPageState.maxDots) addDot(p, snapshot: last == null);
        _lastDot = o;
      }
      _tick.value++;
      return;
    }
    if (_grip != null) {
      view.loupe = p;
      edit(() {
        if (setup.dotMode && view.dotSel >= 0) _moveDot(view.dotSel, p);
        if (!setup.dotMode && view.selected >= 0) setup.points[view.selected] = setup.points[view.selected].copyWith(at: p);
      });
    } else {
      _drag += d.focalPointDelta.dx;
    }
  }

  void _scaleEnd(ScaleEndDetails d) {
    if (_marker > 0) {
      _dragMeter((_marker == 1 ? view.expo : view.focus) ?? const Offset(0.5, 0.5), end: true);
    } else if (view.loupe != null) {
      setState(() => view.loupe = null);
      _tick.value++;
    } else if (!_moving && _fingers == 1 && panel != 3 && _drag.abs() > 50) {
      stepFx(_drag < 0 ? 1 : -1);
    }
    _marker = 0;
    _moving = _trace = false;
    _grip = null;
  }

  /// Podrzet = zamknout ostrost. Kdo prst nepusti a tahne dal, vybira rovnou misto pro jas.
  void _hold(Offset o, Size s) => lockFocusAt(_clamp(Offset(o.dx / s.width, o.dy / s.height)));

  void _holdMove(Offset o, Offset from, Size s) {
    if (_marker == 0 && from.distance < 18) return;
    _marker = 1;
    _dragMeter(_clamp(Offset(o.dx / s.width, o.dy / s.height)));
  }

  void _holdEnd() {
    if (_marker == 1) _dragMeter(view.expo!, end: true);
    _marker = 0;
  }

  // ----- obrazovka -----

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth > c.maxHeight;
          _ph = wide || c.maxHeight >= 740 ? 172 : 152;
          final controls = [_tabs(), if (panel >= 0) SizedBox(height: _ph, child: _panel())];
          if (wide) {
            return Row(children: [
              Expanded(child: _finder()),
              SizedBox(
                width: min(360, c.maxWidth * 0.5),
                child: Column(children: [
                  _top(),
                  Expanded(child: SingleChildScrollView(child: Column(children: controls))),
                  _bottom(),
                ]),
              ),
            ]);
          }
          return Column(children: [_top(), Expanded(child: _finder()), ...controls, _bottom()]);
        }),
      ),
    );
  }

  Widget _icon(IconData i, String tip, VoidCallback? f, {bool on = false, String? badge}) => IconButton(
        tooltip: tr(tip),
        onPressed: f,
        color: on ? kAccent : Colors.white,
        disabledColor: Colors.white24,
        icon: badge == null
            ? Icon(i, size: 23)
            : Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i, size: 23),
                Text(badge, style: const TextStyle(color: kAccent, fontSize: 11, fontWeight: FontWeight.w800)),
              ]),
      );

  Widget _top() => SizedBox(
        height: 46,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _icon(Icons.close_rounded, 'Zavřít', () => Navigator.of(context).maybePop()),
          _icon(
              const [Icons.flash_off_rounded, Icons.flash_auto_rounded, Icons.flash_on_rounded][setup.flash],
              const ['Blesk vypnutý', 'Blesk automaticky', 'Blesk zapnutý'][setup.flash],
              info?.flash == true ? () => edit(() => setup.flash = (setup.flash + 1) % 3) : null,
              on: setup.flash > 0),
          _icon(Icons.timer_outlined, 'Samospoušť',
              () => edit(() => setup.timer = setup.timer == 0 ? 3 : (setup.timer == 3 ? 10 : 0)),
              on: setup.timer > 0, badge: setup.timer > 0 ? '${setup.timer}' : null),
          _icon(Icons.exposure_rounded, 'Expozice', info == null ? null : () => setState(() => evOpen = !evOpen),
              on: evOpen || ev.abs() > 0.05),
          _icon(locked ? Icons.lock_rounded : Icons.lock_open_rounded, 'Zamknout ostrost, expozici a barvy',
              info == null ? null : toggleLock,
              on: locked),
          _icon(Icons.cameraswitch_outlined, 'Přední nebo zadní fotoaparát', info?.hasFront == true ? flip : null),
        ]),
      );

  Widget _finder() {
    view.low = evOpen;
    final f = fail;
    if (f != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.no_photography_outlined, color: Colors.white38, size: 44),
              const SizedBox(height: 14),
              Text(f.message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15)),
              const SizedBox(height: 14),
              _Box('ZKUSIT ZNOVU', false, () {
                setState(() => fail = null);
                start();
              }),
            ]),
          ),
        ),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: LayoutBuilder(builder: (context, c) {
          final s = c.biggest;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _tap(d.localPosition, s),
            onScaleStart: (d) => _scaleStart(d, s),
            onScaleUpdate: (d) => _scaleUpdate(d, s),
            onScaleEnd: _scaleEnd,
            onLongPressStart: panel == 3 || info == null ? null : (d) => _hold(d.localPosition, s),
            onLongPressMoveUpdate: (d) => _holdMove(d.localPosition, d.localOffsetFromOrigin, s),
            onLongPressEnd: (_) => _holdEnd(),
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: CustomPaint(painter: CameraPainter(view, kAccent, repaint: _tick))),
              if (info == null)
                const Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2, color: kAccent))),
              if (flashOn) const ColoredBox(color: Colors.black87),
              if (countdown > 0)
                Center(
                  child: Text('$countdown',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 120, fontWeight: FontWeight.w900, shadows: [Shadow(blurRadius: 18)])),
                ),
              if (info != null && (afLock || aeLock || _split))
                Positioned(
                  left: 10,
                  right: 10,
                  top: 10,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(children: [
                    _Box('OSTROST', afLock, () => setAfLock(!afLock), icon: afLock ? Icons.lock_rounded : Icons.lock_open_rounded),
                    const SizedBox(width: 6),
                    _Box('JAS', aeLock, () => setAeLock(!aeLock), icon: aeLock ? Icons.lock_rounded : Icons.lock_open_rounded),
                    const SizedBox(width: 6),
                    _Box('AUTO', false, unlock),
                  ])),
                ),
              if (note.isNotEmpty)
                Positioned(
                  left: 10,
                  right: 10,
                  top: 54,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        color: Colors.black.withOpacity(0.72),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Text(note, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3)),
                      ),
                    ),
                  ),
                ),
              Positioned(left: 0, right: 0, bottom: 8, child: evOpen ? _evRow() : _zoomRow()),
              // maly nahled prekryvu vedle zoomu, v uzkem hledacku nad nim
              if (view.ghost != null)
                Positioned(right: 8, bottom: evOpen ? 54 : (s.width >= 340 ? 8 : 48), child: _pip()),
            ]),
          );
        }),
      ),
    );
  }

  double _ph = 152; // vyska panelu

  Widget _pip() {
    final g = view.ghost!;
    final on = setup.ghostPip;
    final eye = GestureDetector(
      key: const ValueKey('pip'),
      behavior: HitTestBehavior.opaque,
      onTap: () => edit(() => setup.ghostPip = !on),
      child: Container(
        width: 30,
        height: 30,
        color: Colors.black54,
        child: Icon(on ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            size: 17, color: on ? kAccent : Colors.white, semanticLabel: tr('Náhled overlay')),
      ),
    );
    if (!on) return eye;
    return Container(
      width: 72,
      height: 96,
      decoration: BoxDecoration(color: Colors.black, border: Border.all(color: Colors.white, width: 1.2)),
      child: Stack(fit: StackFit.expand, children: [
        RotatedBox(quarterTurns: view.ghostTurn, child: RawImage(image: g, fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
        Align(alignment: Alignment.topRight, child: eye),
      ]),
    );
  }

  Widget _zoomRow() {
    final i = info;
    if (i == null) return const SizedBox();
    final steps = <double>[
      if (i.minZoom < 0.95) i.minZoom,
      for (final z in const [1.0, 2.0, 5.0])
        if (z <= i.maxZoom) z,
    ];
    if (steps.length < 2) return const SizedBox();
    String label(double z) => decimals(z == z.roundToDouble() ? z.toStringAsFixed(0) : z.toStringAsFixed(1));
    var near = 0;
    for (var k = 0; k < steps.length; k++) {
      if (zoom >= steps[k] - 0.02) near = k;
    }
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var k = 0; k < steps.length; k++)
        GestureDetector(
          onTap: () => setZoom(steps[k]),
          child: Container(
            width: 38,
            height: 32,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            alignment: Alignment.center,
            color: k == near ? kAccent : Colors.black54,
            child: Text(k == near ? '${label(zoom)}×' : label(steps[k]),
                style: TextStyle(color: k == near ? Colors.black : Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
          ),
        ),
    ]);
  }

  Widget _evRow() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 10),
        padding: const EdgeInsets.only(left: 12, right: 4),
        color: Colors.black54,
        height: 40,
        child: Row(children: [
          SizedBox(
              width: 44,
              child: Text('${ev > 0.04 ? '+' : ''}${decimals(ev.toStringAsFixed(1))}',
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))),
          Expanded(child: _Slide(ev, min(info?.minEv ?? 0, -0.1), max(info?.maxEv ?? 0, 0.1), setEv)),
          IconButton(
              tooltip: tr('Vrátit na nulu'),
              visualDensity: VisualDensity.compact,
              onPressed: () => setEv(0),
              icon: const Icon(Icons.restart_alt_rounded, color: Colors.white, size: 20)),
        ]),
      );

  Widget _shutterButton(String key, String label, bool multi, Widget glyph) => Semantics(
        button: true,
        label: tr(label),
        child: GestureDetector(
          key: ValueKey(key),
          onTap: () => shutter(multi: multi),
          child: AnimatedScale(
            scale: shooting && _multi == multi ? 0.9 : 1,
            duration: const Duration(milliseconds: 90),
            child: Stack(alignment: Alignment.center, children: [ShutterIcon(size: 72, dim: info == null), glyph]),
          ),
        ),
      );

  Widget _bottom() {
    final last = shots.isEmpty ? null : shots.last;
    final waiting = shots.where((s) => s.busy).length;
    return SizedBox(
      height: 88,
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        Semantics(
          button: true,
          label: tr('Vyfocené fotky'),
          child: GestureDetector(
            onTap: openShots,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(border: Border.all(color: last == null ? Colors.white24 : Colors.white, width: 1.2)),
              child: Stack(fit: StackFit.expand, children: [
                if (last?.thumb != null)
                  Image.memory(last!.thumb!, fit: BoxFit.cover, gaplessPlayback: true)
                else
                  const Icon(Icons.photo_outlined, color: Colors.white38),
                if (waiting > 0)
                  Container(
                    color: Colors.black54,
                    alignment: Alignment.center,
                    child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: kAccent)),
                  ),
              ]),
            ),
          ),
        ),
        _shutterButton('shutter', 'Vyfotit', false,
            const Text('1', style: TextStyle(color: Colors.black, fontSize: 25, fontWeight: FontWeight.w900, height: 1))),
        _shutterButton('shutter_multi', 'Vyfotit a použít jako další overlay', true,
            const Icon(Icons.filter_none_rounded, color: Colors.black, size: 23)),
        // pocet fotek z tohoto foceni, u hyperlapse se podle nej pocita delka
        SizedBox(
          width: 54,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${shots.length}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            const FittedBox(child: Text('NAFOCENO', style: TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 1))),
          ]),
        ),
      ]),
    );
  }
}

/// Obrysy fotky: bila s pruhlednosti podle sily hrany, barvu dostane az pri kresleni.
Frame outlineOf(Frame f) {
  final w = f.w, h = f.h;
  final s = boxBlur(f.rgba, w, h, 1);
  final l = Uint8List(w * h);
  for (var i = 0; i < l.length; i++) {
    l[i] = (s[i * 4] * 77 + s[i * 4 + 1] * 150 + s[i * 4 + 2] * 29) >> 8;
  }
  final out = Frame.blank(w, h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final gx = l[i - w + 1] + 2 * l[i + 1] + l[i + w + 1] - l[i - w - 1] - 2 * l[i - 1] - l[i + w - 1];
      final gy = l[i + w - 1] + 2 * l[i + w] + l[i + w + 1] - l[i - w - 1] - 2 * l[i - w] - l[i - w + 1];
      final v = clampInt((gx.abs() + gy.abs() - 60) * 2, 0, 255);
      out.rgba.fillRange(i * 4, i * 4 + 4, v);
    }
  }
  return out;
}

/// Histogram jasu, 64 sloupcu.
List<int> histogramOf(Frame f) {
  final h = List<int>.filled(64, 0);
  final d = f.rgba;
  for (var i = 0; i + 2 < d.length; i += 4 * 23) {
    h[(d[i] * 77 + d[i + 1] * 150 + d[i + 2] * 29) >> 10]++;
  }
  return h;
}

/// Spoust: prstenec z barev ctyr nastroju MLAB.
class ShutterIcon extends StatelessWidget {
  final double size;
  final bool dim;
  const ShutterIcon({super.key, required this.size, this.dim = false});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _ShutterPainter(dim)));
}

class _ShutterPainter extends CustomPainter {
  final bool dim;
  _ShutterPainter(this.dim);

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), w = s.width;
    final ring = Rect.fromCircle(center: o, radius: w * 0.45);
    for (var i = 0; i < 4; i++) {
      c.drawArc(
          ring,
          -pi / 2 + i * pi / 2 + 0.07,
          pi / 2 - 0.14,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.065
            ..color = kTools[i].accent.withOpacity(dim ? 0.35 : 1));
    }
    c.drawCircle(o, w * 0.36, Paint()..color = Colors.white.withOpacity(dim ? 0.35 : 1));
  }

  @override
  bool shouldRepaint(_ShutterPainter old) => old.dim != dim;
}
