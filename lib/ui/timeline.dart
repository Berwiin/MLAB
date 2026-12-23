import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import 'desk.dart';
import 'lang.dart';
import '../engine/frame.dart' show clampInt;
import '../engine/timeline.dart';
import 'model.dart';

/// Barvy casove osy podle DaVinci Resolve (stejne ve vsech nastrojich).
class _R {
  static const bg = Color(0xFF1B1B1E);
  static const panel = Color(0xFF232327);
  static const ruler = Color(0xFF151517);
  static const track = Color(0xFF28282D);
  static const trackLabel = Color(0xFF303036);
  static const tick = Color(0xFF55555C);
  static const tickText = Color(0xFF8E8E96);
  static const clip = Color(0xFF1F4D6A);
  static const clipHead = Color(0xFF3B7CA6);
  static const clipEdge = Color(0xFF6DADD8);
  static const sel = Color(0xFFF2892B); // vybrany klip, oranzova jako v Resolve
  static const playhead = Color(0xFFE5483B);
  static const text = Color(0xFFE6E6EA);
  static const dim = Color(0xFF8A8A92);
  static const button = Color(0xFF2E2E34);
}

const _mono = TextStyle(fontFeatures: [ui.FontFeature.tabularFigures()]);

/// Priblizna vyska cele casove osy, podle ni se pocita misto pro panel.
const double kTimelineHeight = 196;

/// Casova osa videa: strih, orez, duplikace, presun a rychlost klipu.
class VideoTimeline extends StatefulWidget {
  final EditorModel m;
  const VideoTimeline(this.m, {super.key});

  @override
  State<VideoTimeline> createState() => _VideoTimelineState();
}

class _VideoTimelineState extends State<VideoTimeline> {
  EditorModel get m => widget.m;

  double? _k; // pixelu na milisekundu (priblizeni)
  String? _kFor; // video, pro ktere je priblizeni nastavene
  double _kStart = 0;
  double _w = 300;

  // orez okraje
  int _trimIdx = -1;
  bool _trimLeft = false;
  VClip? _trimOrig;
  double _trimDx = 0;

  // presun klipu dlouhym podrzenim
  int _dragFrom = -1;
  double _dragX = 0;
  int _dropAt = -1;

  static const double _trackH = 58;
  static const double _rulerH = 20;
  static const double _labelW = 30;

  double get k => _k ?? 0.05;

  double _fitK(double w) {
    final len = max(1, m.seqLengthMs);
    return ((w * 0.8) / len).clamp(0.002, 0.6).toDouble();
  }

  void _zoom(double f) {
    setState(() => _k = (k * f).clamp(0.002, 0.6).toDouble());
  }

  /// Index klipu pro akce: vybrany, jinak klip pod playheadem.
  int get _target => m.selClip >= 0 ? m.selClip : m.clipUnderPlayhead;

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t), duration: const Duration(milliseconds: 1400)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([m, m.frameTick]),
      builder: (context, _) {
        if (m.video == null) return const SizedBox.shrink();
        if (deskUi) {
          return Container(
            color: _R.bg,
            padding: const EdgeInsets.only(top: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _deskTools(),
              const SizedBox(height: 4),
              _overview(),
              const SizedBox(height: 4),
              _deskTimeline(),
            ]),
          );
        }
        return Container(
          color: _R.bg,
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _transport(),
            const SizedBox(height: 4),
            _overview(),
            const SizedBox(height: 4),
            _timeline(),
            _tools(),
          ]),
        );
      },
    );
  }

  // ----- horni radek: casovy kod a ovladani prehravani -----

  Widget _transport() {
    Widget b(IconData i, String tip, VoidCallback f, {double size = 20}) => SizedBox(
          width: 32,
          height: 32,
          child: IconButton(
            tooltip: tr(tip),
            onPressed: f,
            padding: EdgeInsets.zero,
            icon: Icon(i, size: size, color: _R.text),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        // aktualni cas velky, delka strihu pod nim
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(timecode(m.scrubMs, fps: EditorModel.timelineFps),
                  style: _mono.copyWith(color: _R.sel, fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            Text(timecode(m.seqLengthMs, fps: EditorModel.timelineFps),
                maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                style: _mono.copyWith(color: _R.dim, fontSize: 10)),
          ]),
        ),
        b(Icons.skip_previous_rounded, 'Předchozí střih', () => m.jumpEdit(false)),
        b(Icons.chevron_left_rounded, 'Snímek zpět', () => m.stepFrame(-1)),
        Container(
          width: 38,
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: _R.button, borderRadius: BorderRadius.circular(6)),
          child: IconButton(
            tooltip: tr(m.videoPlaying ? 'Pauza' : 'Přehrát'),
            padding: EdgeInsets.zero,
            onPressed: m.toggleVideoPlay,
            icon: Icon(m.videoPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: _R.text, size: 24),
          ),
        ),
        b(Icons.chevron_right_rounded, 'Snímek vpřed', () => m.stepFrame(1)),
        b(Icons.skip_next_rounded, 'Další střih', () => m.jumpEdit(true)),
        // stejna sirka jako cas vlevo, aby tlacitka byla uprostred
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(clipCount(m.clips.length),
                    maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                    style: const TextStyle(color: _R.dim, fontSize: 11)),
              ),
              const SizedBox(width: 6),
              _ProxyChip(m),
            ]),
          ),
        ),
      ]),
    );
  }

  // ----- prehled celeho strihu (horni osa v Resolve Cut) -----

  Widget _overview() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        void go(double x) => m.scrubTo(((x / w).clamp(0.0, 1.0) * m.seqLengthMs).round(), delayMs: 60);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => go(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => go(d.localPosition.dx),
          child: CustomPaint(
            size: Size(w, 14),
            painter: _OverviewPainter(m.clips, m.scrubMs, m.seqLengthMs, m.selClip),
          ),
        );
      }),
    );
  }

  // ----- hlavni casova osa -----

  /// Telefon: ukazatel stoji uprostred a osa jede pod nim. Pocitac: osa stoji a jede ukazatel.
  double _xOf(int seqMs) => deskUi
      ? _labelW + 10 + (seqMs - _view) * k
      : _labelW + (_w - _labelW) / 2 + (seqMs - m.scrubMs) * k;

  // ----- ovladani mysi (pocitac) -----

  double _view = 0; // cas na levem okraji osy
  bool _wasPlaying = false;
  int _lastScrub = 0;
  int _mode = 0; // co dela tazeni: 1 ukazatel, 2 klip, 3 posun osy
  Offset _down = Offset.zero;

  double get _span => max(1.0, (_w - _labelW - 20) / k); // kolik ms se vejde

  void _setView(double v) => _view = v.clamp(0.0, max(0.0, m.seqLengthMs - _span * 0.6)).toDouble();

  int _msAt(double x) => clampInt((_view + (x - _labelW - 10) / k).round(), 0, max(0, m.seqLengthMs - 1));

  /// Priblizeni, pri kterem zustane na miste cas pod kurzorem.
  void _zoomAt(double f, double x) {
    final t = _view + (x - _labelW - 10) / k;
    setState(() {
      _k = (k * f).clamp(0.002, 0.6).toDouble();
      _setView(t - (x - _labelW - 10) / k);
    });
  }

  void _clipMenu(TapUpDetails d) {
    final i = _clipAtX(d.localPosition.dx);
    if (i < 0 || d.localPosition.dy < _rulerH) return;
    if (m.selClip != i) m.selectClip(i);
    showContextMenu(context, d.globalPosition, [
      Cmd('Rozdělit tady', () {
        m.scrubTo(_msAt(d.localPosition.dx), delayMs: 10);
        _split();
      }),
      Cmd('Duplikovat klip', () => m.duplicateClipAt(i)),
      Cmd('Smazat klip', m.clips.length > 1 ? () => m.deleteClipAt(i) : null),
      null,
      Cmd('Rychlost klipu…', () => _speedSheet(i)),
      Cmd('Klip pozpátku', () => m.reverseClipAt(i)),
    ]);
  }

  void _split() {
    if (!m.splitAtPlayhead()) _toast('Playhead je moc blízko střihu');
  }

  Widget _deskTimeline() {
    return LayoutBuilder(builder: (context, c) {
      _w = c.maxWidth;
      if (_kFor != m.video?.path) {
        _kFor = m.video?.path;
        _k = null;
        _view = 0;
      }
      _k ??= ((_w - _labelW - 40) / max(1, m.seqLengthMs)).clamp(0.002, 0.6).toDouble();
      // pri prehravani a skocich zustane ukazatel videt
      if (m.scrubMs != _lastScrub || m.videoPlaying != _wasPlaying) {
        if (_mode == 0 && (m.scrubMs < _view || m.scrubMs > _view + _span)) {
          _setView(m.scrubMs - _span * 0.1);
        }
        _lastScrub = m.scrubMs;
        _wasPlaying = m.videoPlaying;
      }
      final sel = m.selClip;
      final handles = <Widget>[];
      if (sel >= 0 && sel < m.clips.length && _dragFrom < 0) {
        final r = _clipX(sel);
        handles
          ..add(_handle(sel, true, r.x0))
          ..add(_handle(sel, false, r.x1));
      }
      return Listener(
        // kolecko posouva osu, s Ctrl nebo Command priblizuje
        onPointerSignal: (e) {
          if (e is! PointerScrollEvent) return;
          final keys = HardwareKeyboard.instance;
          if (keys.isControlPressed || keys.isMetaPressed) {
            _zoomAt(e.scrollDelta.dy > 0 ? 0.85 : 1.18, e.localPosition.dx);
          } else {
            final d = e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs() ? e.scrollDelta.dx : e.scrollDelta.dy;
            setState(() => _setView(_view + d / k));
          }
        },
        onPointerDown: (e) => _down = e.localPosition,
        child: SizedBox(
          height: _rulerH + _trackH + 8,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned.fill(
              child: MouseRegion(
                cursor: _dragFrom >= 0 ? SystemMouseCursors.grabbing : SystemMouseCursors.basic,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    if (d.localPosition.dy < _rulerH) {
                      m.scrubTo(_msAt(d.localPosition.dx), delayMs: 20);
                      return;
                    }
                    final i = _clipAtX(d.localPosition.dx);
                    if (i >= 0) {
                      if (m.selClip != i) m.selectClip(i);
                    } else {
                      if (m.selClip >= 0) m.selectClip(m.selClip); // klik mimo zrusi vyber
                      m.scrubTo(_msAt(d.localPosition.dx), delayMs: 20);
                    }
                  },
                  onSecondaryTapUp: _clipMenu,
                  onScaleStart: (d) {
                    _kStart = k;
                    // misto stisku, ne misto, kde uz mys ujela
                    final p = d.pointerCount >= 2 ? d.localFocalPoint : _down;
                    final i = p.dy < _rulerH ? -1 : _clipAtX(p.dx);
                    final nearHead = (p.dx - _xOf(m.scrubMs)).abs() < 6;
                    if (d.pointerCount >= 2) {
                      _mode = 3;
                    } else if (i >= 0 && !nearHead && m.clips.length > 1) {
                      _mode = 2;
                      m.stopVideo(regrab: false);
                      setState(() {
                        _dragFrom = i;
                        _dragX = d.localFocalPoint.dx;
                        _dropAt = _dropIndex(_dragX);
                      });
                    } else {
                      _mode = 1;
                      m.scrubTo(_msAt(d.localFocalPoint.dx), delayMs: 30);
                    }
                  },
                  onScaleUpdate: (d) {
                    switch (_mode) {
                      case 1:
                        m.scrubTo(_msAt(d.localFocalPoint.dx), delayMs: 40);
                      case 2:
                        setState(() {
                          _dragX = d.localFocalPoint.dx;
                          _dropAt = _dropIndex(_dragX);
                        });
                      case 3:
                        // trackpad: dva prsty posouvaji, roztazeni priblizuje
                        final x = d.localFocalPoint.dx;
                        final t = _view + (x - _labelW - 10) / k;
                        setState(() {
                          _k = (_kStart * d.scale).clamp(0.002, 0.6).toDouble();
                          _setView(t - (x - _labelW - 10) / k - d.focalPointDelta.dx / k);
                        });
                    }
                  },
                  onScaleEnd: (_) {
                    final from = _dragFrom, to = _dropAt;
                    setState(() {
                      _mode = 0;
                      _dragFrom = -1;
                      _dropAt = -1;
                    });
                    if (from >= 0 && to >= 0 && to != from) m.moveClipTo(from, to);
                  },
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _TrackPainter(
                        m: m,
                        k: k,
                        labelW: _labelW,
                        rulerH: _rulerH,
                        trackH: _trackH,
                        xOf: _xOf,
                        clipX: _clipX,
                        dragFrom: _dragFrom,
                        dragX: _dragX,
                        dropAt: _dropAt,
                        trimIdx: _trimIdx,
                        view: _view,
                        repaint: m.filmTick,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ...handles,
          ]),
        ),
      );
    });
  }

  /// Jedna lista: vlevo cas a strih, uprostred prehravani, vpravo priblizeni osy.
  Widget _deskTools() {
    final has = _target >= 0 && _target < m.clips.length;
    final c = has ? m.clips[_target] : null;
    final cmd = Theme.of(context).platform == TargetPlatform.macOS ? '⌘' : 'Ctrl+';
    Widget b(IconData i, String tip, VoidCallback? f, {String? key, bool on = false, double size = 18}) => SizedBox(
          width: 32,
          height: 30,
          child: IconButton(
            tooltip: key == null ? tr(tip) : '${tr(tip)} ($key)',
            onPressed: f,
            padding: EdgeInsets.zero,
            icon: Icon(i, size: size, color: f == null ? _R.dim.withOpacity(0.4) : (on ? _R.sel : _R.text)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        Expanded(
          child: Row(children: [
            Flexible(
              child: Text(timecode(m.scrubMs, fps: EditorModel.timelineFps),
                  maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                  style: _mono.copyWith(color: _R.sel, fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            Flexible(
              child: Text('  / ${timecode(m.seqLengthMs, fps: EditorModel.timelineFps)}',
                  maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                  style: _mono.copyWith(color: _R.dim, fontSize: 12)),
            ),
            const SizedBox(width: 12),
            b(Icons.content_cut_rounded, 'Rozdělit', _split, key: '${cmd}B'),
            b(Icons.library_add_outlined, 'Duplikovat', has ? () => m.duplicateClipAt(_target) : null, key: '${cmd}D'),
            b(Icons.delete_outline_rounded, 'Smazat',
                has && m.clips.length > 1 ? () => m.deleteClipAt(_target) : null),
            b(Icons.speed_rounded, 'Rychlost', has ? () => _speedSheet(_target) : null, on: c != null && c.speed != 1),
            b(Icons.swap_horiz_rounded, 'Pozpátku', has ? () => m.reverseClipAt(_target) : null,
                on: c != null && c.reverse),
          ]),
        ),
        b(Icons.skip_previous_rounded, 'Předchozí střih', () => m.jumpEdit(false), key: '↑', size: 20),
        b(Icons.chevron_left_rounded, 'Snímek zpět', () => m.stepFrame(-1), key: '←', size: 20),
        Container(
          width: 40,
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: _R.button, borderRadius: BorderRadius.circular(6)),
          child: IconButton(
            tooltip: '${tr(m.videoPlaying ? 'Pauza' : 'Přehrát')} (${tr('mezerník')})',
            padding: EdgeInsets.zero,
            onPressed: m.toggleVideoPlay,
            icon: Icon(m.videoPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: _R.text, size: 22),
          ),
        ),
        b(Icons.chevron_right_rounded, 'Snímek vpřed', () => m.stepFrame(1), key: '→', size: 20),
        b(Icons.skip_next_rounded, 'Další střih', () => m.jumpEdit(true), key: '↓', size: 20),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text(clipCount(m.clips.length), style: const TextStyle(color: _R.dim, fontSize: 11)),
            const SizedBox(width: 8),
            _ProxyChip(m),
            const SizedBox(width: 10),
            b(Icons.zoom_out_rounded, 'Oddálit', () => _zoomAt(0.7, _xOf(m.scrubMs))),
            b(Icons.zoom_in_rounded, 'Přiblížit', () => _zoomAt(1.45, _xOf(m.scrubMs))),
            b(Icons.fit_screen_outlined, 'Celý střih na šířku', () => setState(() {
                  _k = null;
                  _view = 0;
                })),
          ]),
        ),
      ]),
    );
  }

  /// Vizualni posun klipu od [_trimIdx] dal pri orezu leveho okraje, aby okraj jel s prstem.
  int get _shiftMs {
    final o = _trimOrig;
    if (_trimIdx < 0 || !_trimLeft || o == null || _trimIdx >= m.clips.length) return 0;
    return o.len - m.clips[_trimIdx].len;
  }

  ({double x0, double x1}) _clipX(int i) {
    final start = clipStart(m.clips, i);
    final sh = (i >= _trimIdx && _trimIdx >= 0) ? _shiftMs : 0;
    final x0 = _xOf(start + sh);
    return (x0: x0, x1: x0 + m.clips[i].len * k);
  }

  int _clipAtX(double x) {
    for (var i = 0; i < m.clips.length; i++) {
      final r = _clipX(i);
      if (x >= r.x0 && x <= r.x1) return i;
    }
    return -1;
  }

  int _dropIndex(double x) {
    var n = 0;
    for (var i = 0; i < m.clips.length; i++) {
      if (i == _dragFrom) continue;
      final r = _clipX(i);
      if ((r.x0 + r.x1) / 2 < x) n++;
    }
    return n;
  }

  Widget _timeline() {
    return LayoutBuilder(builder: (context, c) {
      _w = c.maxWidth;
      if (_kFor != m.video?.path) {
        _kFor = m.video?.path;
        _k = null;
      }
      _k ??= _fitK(_w - _labelW);
      final sel = m.selClip;
      final handles = <Widget>[];
      if (sel >= 0 && sel < m.clips.length && _dragFrom < 0) {
        final r = _clipX(sel);
        handles
          ..add(_handle(sel, true, r.x0))
          ..add(_handle(sel, false, r.x1));
      }
      return Listener(
        // kolecko mysi: posun po ose, s Ctrl nebo Cmd priblizeni
        onPointerSignal: (e) {
          if (e is PointerScrollEvent) {
            final keys = HardwareKeyboard.instance;
            if (keys.isControlPressed || keys.isMetaPressed) {
              _zoom(e.scrollDelta.dy > 0 ? 0.85 : 1.18);
            } else {
              final d = e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs() ? e.scrollDelta.dx : e.scrollDelta.dy;
              m.scrubTo(m.scrubMs + (d / k).round(), delayMs: 80);
            }
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _kStart = k,
          onScaleUpdate: (d) {
            if (_dragFrom >= 0 || _trimIdx >= 0) return;
            if (d.pointerCount >= 2) {
              setState(() => _k = (_kStart * d.horizontalScale).clamp(0.002, 0.6).toDouble());
            } else {
              m.scrubTo(m.scrubMs - (d.focalPointDelta.dx / k).round());
            }
          },
          child: SizedBox(
            height: _rulerH + _trackH + 6,
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: (d) {
                    if (d.localPosition.dy < _rulerH) {
                      // klepnuti do pravitka: skok na cas
                      final t = m.scrubMs + ((d.localPosition.dx - _xOf(m.scrubMs)) / k).round();
                      m.scrubTo(t, delayMs: 40);
                      return;
                    }
                    final i = _clipAtX(d.localPosition.dx);
                    if (i >= 0) {
                      m.selectClip(i);
                    } else if (m.selClip >= 0) {
                      m.selectClip(m.selClip); // klepnuti mimo zrusi vyber
                    }
                  },
                  onLongPressStart: (d) {
                    final i = _clipAtX(d.localPosition.dx);
                    if (i < 0 || m.clips.length < 2) return;
                    m.stopVideo(regrab: false);
                    setState(() {
                      _dragFrom = i;
                      _dragX = d.localPosition.dx;
                      _dropAt = _dropIndex(_dragX);
                    });
                  },
                  onLongPressMoveUpdate: (d) {
                    if (_dragFrom < 0) return;
                    setState(() {
                      _dragX = d.localPosition.dx;
                      _dropAt = _dropIndex(_dragX);
                    });
                  },
                  onLongPressEnd: (_) {
                    if (_dragFrom < 0) return;
                    final from = _dragFrom, to = _dropAt;
                    setState(() {
                      _dragFrom = -1;
                      _dropAt = -1;
                    });
                    if (to >= 0 && to != from) m.moveClipTo(from, to);
                  },
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _TrackPainter(
                        m: m,
                        k: k,
                        labelW: _labelW,
                        rulerH: _rulerH,
                        trackH: _trackH,
                        xOf: _xOf,
                        clipX: _clipX,
                        dragFrom: _dragFrom,
                        dragX: _dragX,
                        dropAt: _dropAt,
                        trimIdx: _trimIdx,
                        repaint: m.filmTick,
                      ),
                    ),
                  ),
                ),
              ),
              ...handles,
            ]),
          ),
        ),
      );
    });
  }

  /// Uchyt pro orez zacatku nebo konce vybraneho klipu.
  Widget _handle(int i, bool left, double x) {
    const hw = 26.0;
    return Positioned(
      left: left ? x - 4 : x - hw + 4,
      width: hw,
      top: _rulerH,
      height: _trackH,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          m.beginTrim();
          setState(() {
            _trimIdx = i;
            _trimLeft = left;
            _trimOrig = m.clips[i].copy();
            _trimDx = 0;
          });
        },
        onHorizontalDragUpdate: (d) {
          final o = _trimOrig;
          if (o == null) return;
          _trimDx += d.delta.dx;
          m.trimEdge(i, o, left, (_trimDx / k).round());
          setState(() {});
        },
        onHorizontalDragEnd: (_) => _endTrim(),
        onHorizontalDragCancel: _endTrim,
        child: MouseRegion(cursor: SystemMouseCursors.resizeLeftRight, child: Container(color: Colors.transparent)),
      ),
    );
  }

  void _endTrim() {
    if (_trimIdx < 0) return;
    setState(() {
      _trimIdx = -1;
      _trimOrig = null;
      _trimDx = 0;
    });
    m.endTrim();
  }

  // ----- nastroje strihu -----

  Widget _tools() {
    final hasClip = _target >= 0;
    final c = hasClip && _target < m.clips.length ? m.clips[_target] : null;
    Widget t(IconData i, String label, VoidCallback? f, {bool on = false}) {
      final col = f == null ? _R.dim.withOpacity(0.4) : (on ? _R.sel : _R.text);
      return Expanded(
        child: InkWell(
          onTap: f,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(i, size: 19, color: col),
              const SizedBox(height: 2),
              Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                  style: TextStyle(fontSize: 9.5, color: col, letterSpacing: 0.2)),
            ]),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
      child: Row(children: [
        t(Icons.content_cut_rounded, 'Rozdělit', () {
          if (!m.splitAtPlayhead()) _toast('Playhead je moc blízko střihu');
        }),
        t(Icons.library_add_outlined, 'Duplikovat', hasClip ? () => m.duplicateClipAt(_target) : null),
        t(Icons.delete_outline_rounded, 'Smazat', hasClip && m.clips.length > 1 ? () => m.deleteClipAt(_target) : null),
        t(Icons.speed_rounded, c == null || c.speed == 1 ? 'Rychlost' : '${_speedText(c.speed)}×',
            hasClip ? () => _speedSheet(_target) : null,
            on: c != null && c.speed != 1),
        t(Icons.swap_horiz_rounded, 'Pozpátku', hasClip ? () => m.reverseClipAt(_target) : null,
            on: c != null && c.reverse),
        t(Icons.zoom_out_rounded, 'Oddálit', () => _zoom(0.7)),
        t(Icons.zoom_in_rounded, 'Přiblížit', () => _zoom(1.45)),
      ]),
    );
  }

  static String _speedText(double s) =>
      s == s.roundToDouble() ? s.toStringAsFixed(0) : decimals(s.toString());

  void _speedSheet(int i) {
    showSheet<void>(
      context,
      color: _R.panel,
      handle: false,
      deskWidth: 420,
      builder: (ctx, _) {
        final cur = m.clips[i].speed;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Rychlost klipu {0}', [i + 1]),
                  style: const TextStyle(color: _R.text, fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('Pomalejší klip se na ose prodlouží, rychlejší zkrátí.',
                  style: TextStyle(color: _R.dim, fontSize: 12)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in kClipSpeeds)
                  ChoiceChip(
                    label: Text('${_speedText(s)}×'),
                    selected: s == cur,
                    selectedColor: _R.sel,
                    backgroundColor: _R.button,
                    labelStyle: TextStyle(color: s == cur ? Colors.black : _R.text, fontWeight: FontWeight.w600),
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      m.setClipSpeedAt(i, s);
                    },
                  ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

// ----- kresleni -----

class _OverviewPainter extends CustomPainter {
  final List<VClip> clips;
  final int play;
  final int len;
  final int sel;
  _OverviewPainter(this.clips, this.play, this.len, this.sel);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3));
    canvas.drawRRect(r, Paint()..color = _R.ruler);
    if (len <= 0) return;
    final s = size.width / len;
    var t = 0;
    for (var i = 0; i < clips.length; i++) {
      final w = clips[i].len * s;
      final rect = Rect.fromLTWH(t * s + 0.5, 2, max(1.0, w - 1), size.height - 4);
      canvas.drawRect(rect, Paint()..color = i == sel ? _R.sel : (i.isEven ? _R.clipHead : _R.clip));
      t += clips[i].len;
    }
    final x = play * s;
    canvas.drawRect(Rect.fromLTWH(x - 1, 0, 2, size.height), Paint()..color = _R.playhead);
  }

  @override
  bool shouldRepaint(_OverviewPainter o) => true;
}

class _TrackPainter extends CustomPainter {
  final EditorModel m;
  final double k;
  final double labelW;
  final double rulerH;
  final double trackH;
  final double Function(int) xOf;
  final ({double x0, double x1}) Function(int) clipX;
  final int dragFrom;
  final double dragX;
  final int dropAt;
  final int trimIdx;
  final double? view; // cas vlevo na pocitaci, na telefonu je ukazatel uprostred

  _TrackPainter({
    required this.m,
    required this.k,
    required this.labelW,
    required this.rulerH,
    required this.trackH,
    required this.xOf,
    required this.clipX,
    required this.dragFrom,
    required this.dragX,
    required this.dropAt,
    required this.trimIdx,
    this.view,
    super.repaint,
  });

  static final _tp = TextPainter(textDirection: TextDirection.ltr);

  void _text(Canvas c, String s, Offset o, TextStyle st, {double? maxW}) {
    _tp.text = TextSpan(text: s, style: st);
    _tp.layout(maxWidth: maxW ?? double.infinity);
    _tp.paint(c, o);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final top = rulerH + 2;
    // pozadi pravitka a stopy
    canvas.drawRect(Rect.fromLTWH(0, 0, w, rulerH), Paint()..color = _R.ruler);
    canvas.drawRect(Rect.fromLTWH(0, top, w, trackH), Paint()..color = _R.track);

    _ruler(canvas, w);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(labelW, 0, w - labelW, size.height));
    final clips = m.clips;
    for (var i = 0; i < clips.length; i++) {
      if (i == dragFrom) continue;
      final r = clipX(i);
      if (r.x1 < labelW || r.x0 > w) continue;
      _clip(canvas, Rect.fromLTRB(r.x0, top + 3, r.x1, top + trackH - 3), i, clips[i], i == m.selClip);
    }
    // presouvany klip a misto vlozeni
    if (dragFrom >= 0 && dragFrom < clips.length) {
      final others = [for (var i = 0; i < clips.length; i++) if (i != dragFrom) i];
      double mx;
      if (others.isEmpty) {
        mx = dragX;
      } else if (dropAt < others.length) {
        mx = clipX(others[dropAt]).x0;
      } else {
        mx = clipX(others.last).x1;
      }
      canvas.drawRect(Rect.fromLTWH(mx - 1.5, top, 3, trackH), Paint()..color = Colors.white);
      final c = clips[dragFrom];
      final cw = min(c.len * k, 160.0).clamp(40.0, 160.0).toDouble();
      final rect = Rect.fromLTWH(dragX - cw / 2, top - 2, cw, trackH - 2);
      canvas.saveLayer(rect.inflate(8), Paint()..color = const Color(0xD0FFFFFF));
      canvas.drawShadow(Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4))), Colors.black, 6, false);
      _clip(canvas, rect, dragFrom, c, true, lifted: true);
      canvas.restore();
    }
    canvas.restore();

    // stitek stopy V1 vlevo
    canvas.drawRect(Rect.fromLTWH(0, top, labelW - 2, trackH), Paint()..color = _R.trackLabel);
    _text(canvas, 'V1', Offset(7, top + trackH / 2 - 7),
        const TextStyle(color: _R.text, fontSize: 11, fontWeight: FontWeight.w700));

    // playhead
    final px = xOf(m.scrubMs);
    if (px < labelW - 2 || px > w + 6) return;
    final ph = Paint()..color = _R.playhead;
    canvas.drawRect(Rect.fromLTWH(px - 0.75, 4, 1.5, size.height - 4), ph);
    final cap = Path()
      ..moveTo(px - 6, 0)
      ..lineTo(px + 6, 0)
      ..lineTo(px + 6, 6)
      ..lineTo(px, 11)
      ..lineTo(px - 6, 6)
      ..close();
    canvas.drawPath(cap, ph);
  }

  void _ruler(Canvas canvas, double w) {
    // hlavni dilek aspon 70 px od sebe
    const steps = [100, 200, 500, 1000, 2000, 5000, 10000, 15000, 30000, 60000, 120000, 300000, 600000];
    var major = steps.last;
    for (final s in steps) {
      if (s * k >= 70) {
        major = s;
        break;
      }
    }
    final minor = major ~/ 5;
    final v = view;
    final t0 = v ?? m.scrubMs - ((w - labelW) / 2 + 4) / k;
    final t1 = v != null ? v + (w - labelW) / k : m.scrubMs + ((w - labelW) / 2 + 4) / k;
    final len = m.seqLengthMs;
    final p = Paint()..color = _R.tick;
    final first = (max(0, t0) / minor).floor() * minor;
    for (var t = first; t <= min(t1, len.toDouble()); t += minor) {
      final x = xOf(t);
      if (x < labelW) continue;
      final isMajor = t % major == 0;
      canvas.drawRect(Rect.fromLTWH(x, isMajor ? rulerH - 9 : rulerH - 4, 1, isMajor ? 9 : 4), p);
      if (isMajor) {
        _text(canvas, _label(t, major), Offset(x + 3, 2), _mono.copyWith(color: _R.tickText, fontSize: 9));
      }
    }
  }

  static String _label(int ms, int major) {
    final s = ms ~/ 1000;
    String two(int v) => v.toString().padLeft(2, '0');
    final base = '${two(s ~/ 60)}:${two(s % 60)}';
    if (major >= 1000) return base;
    return '$base:${two(((ms % 1000) * EditorModel.timelineFps / 1000).floor())}';
  }

  void _clip(Canvas canvas, Rect r, int i, VClip c, bool sel, {bool lifted = false}) {
    if (r.width < 1) return;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(3));
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(r, Paint()..color = _R.clip);

    // filmstrip: nahledy zdroje po dlazdicich
    const headH = 14.0;
    final body = Rect.fromLTRB(r.left, r.top + headH, r.right, r.bottom);
    final v = m.video;
    final aspect = (v != null && v.h > 0) ? (v.w / v.h).clamp(0.5, 2.4).toDouble() : 16 / 9;
    final tw = max(16.0, body.height * aspect);
    final clipLen = c.len;
    for (var tx = r.left; tx < r.right; tx += tw) {
      if (tx + tw < labelW - 2) continue;
      if (lifted && tx > r.left + tw * 2) break;
      final mid = ((tx + tw / 2 - r.left) / k).clamp(0, clipLen - 1).toDouble();
      final off = (mid * c.speed).round();
      final src = c.reverse ? c.outMs - 1 - off : c.inMs + off;
      final im = m.filmAt(src.clamp(0, max(0, (v?.durationMs ?? 1) - 1)).toInt());
      final dst = Rect.fromLTWH(tx, body.top, tw, body.height);
      if (im != null) {
        final iw = im.width.toDouble(), ih = im.height.toDouble();
        final sa = iw / ih;
        Rect srcR;
        if (sa > aspect) {
          final cw = ih * aspect;
          srcR = Rect.fromLTWH((iw - cw) / 2, 0, cw, ih);
        } else {
          final ch = iw / aspect;
          srcR = Rect.fromLTWH(0, (ih - ch) / 2, iw, ch);
        }
        canvas.drawImageRect(im, srcR, dst, Paint()..filterQuality = FilterQuality.low);
      }
      canvas.drawRect(Rect.fromLTWH(tx + tw - 0.5, body.top, 0.5, body.height), Paint()..color = const Color(0x55000000));
    }

    // hlavicka s nazvem
    canvas.drawRect(Rect.fromLTRB(r.left, r.top, r.right, r.top + headH), Paint()..color = _R.clipHead);
    final badges = [
      if (c.speed != 1) '${c.speed == c.speed.roundToDouble() ? c.speed.toStringAsFixed(0) : c.speed}×',
      if (c.reverse) '«',
    ].join('  ');
    final name = '${tr('Klip {0}', [i + 1])}${badges.isEmpty ? '' : '  $badges'}';
    if (r.width > 26) {
      _text(canvas, name, Offset(max(r.left, labelW) + 4, r.top + 1.5),
          const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
          maxW: max(0, r.right - max(r.left, labelW) - 8));
    }
    canvas.restore();

    // okraj, vybrany klip oranzove s uchyty pro orez
    canvas.drawRRect(
        rr.deflate(sel ? 1 : 0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sel ? 2 : 1
          ..color = sel ? _R.sel : _R.clipEdge.withOpacity(0.7));
    if (sel && !lifted) {
      final hp = Paint()..color = _R.sel;
      // zavorky [ ] na okrajich jako trim v Resolve
      for (final left in [true, false]) {
        final x = left ? r.left : r.right - 7;
        final hr = RRect.fromRectAndRadius(Rect.fromLTWH(x, r.top, 7, r.height), const Radius.circular(2));
        canvas.drawRRect(hr, hp);
        final g = Paint()..color = Colors.black.withOpacity(0.55);
        for (var k2 = -1; k2 <= 1; k2++) {
          canvas.drawRect(Rect.fromLTWH(x + 3, r.center.dy + k2 * 5 - 1, 1.2, 2.5), g);
        }
      }
    }
    // trim: zvyraznena hrana, ktera se prave tahne
    if (trimIdx == i) {
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white.withOpacity(0.8));
    }
  }

  @override
  bool shouldRepaint(_TrackPainter o) => true;
}

/// Prepinac proxy: zapnuto = plynule prehravani, vypnuto = plna kvalita nahledu. Export je vzdy v plne kvalite.
class _ProxyChip extends StatelessWidget {
  final EditorModel m;
  const _ProxyChip(this.m);

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tr(m.proxy ? 'Proxy zapnuté: plynulé přehrávání' : 'Proxy vypnuté: plná kvalita náhledu'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          m.setProxy(!m.proxy);
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
                content: Text(m.proxy ? 'Proxy zapnuté: plynulé přehrávání' : 'Proxy vypnuté: plná kvalita náhledu'),
                duration: const Duration(milliseconds: 1600)));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: m.proxy ? _R.sel : Colors.transparent,
            border: Border.all(color: m.proxy ? _R.sel : _R.tick),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text('PROXY',
              style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: m.proxy ? Colors.black : _R.dim)),
        ),
      ),
    );
  }
}
