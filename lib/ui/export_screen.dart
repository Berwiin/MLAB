import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../engine/frame.dart';
import '../media/media.dart';
import 'lang.dart';
import 'style.dart';

/// Bezici export: hlasi prubeh a hotove snimky, obrazovka ho muze zrusit.
class ExportJob {
  bool cancelled = false;
  void Function(double v)? onProgress;
  void Function(Frame f)? onFrame;

  void progress(double v) => onProgress?.call(v);
  void frame(Frame f) => onFrame?.call(f);
}

class ExportResult {
  final File? file;
  final String? error;
  const ExportResult(this.file, this.error);
}

/// Obrazovka exportu: procenta, prave hotovy snimek a kolem nej rámeček, ktery se
/// po dilcich zaplnuje barvou nastroje.
class ExportScreen extends StatefulWidget {
  final double aspect; // sirka / vyska vysledku
  final bool isVideo;
  final ui.Image? start; // co ukazat, nez je hotovy prvni snimek
  final Future<File> Function(ExportJob job) make;
  final Widget Function(BuildContext context, File file) actions;
  const ExportScreen(
      {super.key, required this.aspect, required this.isVideo, this.start, required this.make, required this.actions});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> with SingleTickerProviderStateMixin {
  final job = ExportJob();
  final _watch = Stopwatch()..start();
  late final AnimationController _blink =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  ui.Image? _img;
  bool _decoding = false;
  int _shownAt = -1000;
  double _v = 0;
  String _eta = '';
  File? _file;
  String? _error;

  @override
  void initState() {
    super.initState();
    _img = widget.start;
    job
      ..onProgress = _progress
      ..onFrame = _frame;
    _run();
  }

  Future<void> _run() async {
    try {
      final f = await widget.make(job);
      if (!mounted) return;
      _blink.stop();
      setState(() {
        _v = 1;
        _file = f;
      });
    } on ExportCancelled {
      if (mounted) Navigator.of(context).pop(const ExportResult(null, null));
    } catch (e) {
      if (!mounted) return;
      _blink.stop();
      setState(() => _error = e.toString());
    }
  }

  void _progress(double v) {
    if (!mounted) return;
    var e = '';
    final ms = _watch.elapsedMilliseconds;
    if (v > 0.02 && v < 1 && ms > 1200) {
      final left = (ms * (1 - v) / v / 1000).ceil();
      e = left >= 60 ? tr('Zbývá asi {0} min {1} s', [left ~/ 60, left % 60]) : tr('Zbývá asi {0} s', [left]);
    }
    setState(() {
      _v = v;
      _eta = e;
    });
  }

  /// Nahled staci nekolikrat za sekundu, export nesmi zdrzovat.
  void _frame(Frame f) {
    final now = _watch.elapsedMilliseconds;
    if (_decoding || !mounted || now - _shownAt < 90) return;
    _decoding = true;
    _shownAt = now;
    ui.decodeImageFromPixels(f.rgba, f.w, f.h, ui.PixelFormat.rgba8888, (im) {
      _decoding = false;
      if (!mounted) {
        im.dispose();
        return;
      }
      final old = _img;
      setState(() => _img = im);
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }, targetWidth: min(f.w, 600));
  }

  void _close() {
    if (_file != null || _error != null) {
      Navigator.of(context).pop(ExportResult(_file, _error));
    } else {
      setState(() => job.cancelled = true); // obrazovka se zavre, az vypocet opravdu skonci
    }
  }

  @override
  void dispose() {
    job
      ..cancelled = true
      ..onProgress = null
      ..onFrame = null;
    _blink.dispose();
    _img?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _file != null;
    final bad = _error != null;
    final title = done
        ? 'Hotovo'
        : bad
            ? 'Export se nepovedl'
            : '${decimals((_v * 100).toStringAsFixed(1))} %';
    final text = done
        ? (widget.isVideo ? 'Video je připravené.' : 'GIF je připravený.')
        : bad
            ? _error!
            : job.cancelled
                ? 'Ruším export'
                : isMobile
                    ? 'Nezavírej aplikaci a nech telefon odemčený.'
                    : 'Nech aplikaci otevřenou, dokud export neskončí.';
    final sub = done || bad || job.cancelled ? '' : (_eta.isEmpty ? 'Připravuji export' : _eta);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        backgroundColor: St.bg,
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: IconButton(
                  tooltip: tr(done || bad ? 'Zavřít' : 'Zrušit'),
                  onPressed: job.cancelled && !done && !bad ? null : _close,
                  icon: Icon(Icons.close_rounded, size: 28, color: St.text),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(title,
                style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    fontFamily: St.font,
                    color: St.text,
                    fontFeatures: const [ui.FontFeature.tabularFigures()])),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(text,
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, height: 1.35, color: bad ? Colors.redAccent : St.t70)),
            ),
            SizedBox(
              height: 26,
              child: Center(
                child: Text(sub,
                    style: TextStyle(
                        fontSize: 13, color: St.t54, fontFeatures: const [ui.FontFeature.tabularFigures()])),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 10, 28, 20),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: widget.aspect.clamp(0.4, 2.6).toDouble(),
                    child: AnimatedBuilder(
                      animation: _blink,
                      builder: (context, child) => CustomPaint(
                        painter: _FramePainter(_v, done ? 1 : _blink.value, St.accent, St.t12, St.pixel ? 0 : St.radius + 8,
                            outline: St.light),
                        child: child,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(_FramePainter.inset),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(St.pixel ? 0 : St.radius - 4),
                          child: ColoredBox(
                            color: Colors.black,
                            child: _img == null
                                ? const SizedBox.expand()
                                : RawImage(
                                    image: _img,
                                    fit: BoxFit.contain,
                                    width: double.infinity,
                                    height: double.infinity,
                                    filterQuality: St.pixel ? FilterQuality.none : FilterQuality.medium),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (done)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460), child: widget.actions(context, _file!)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Ramecek z dilku kolem nahledu. Zaplnuje se od horniho stredu po smeru hodin.
class _FramePainter extends CustomPainter {
  static const double inset = 18;
  static const double _thick = 8;

  final double v;
  final double blink;
  final Color on;
  final Color off;
  final double radius;
  final bool outline; // svetly vzhled: limetka potrebuje tmavy obrys
  const _FramePainter(this.v, this.blink, this.on, this.off, this.radius, {this.outline = false});

  @override
  void paint(Canvas c, Size s) {
    final r = (Offset.zero & s).deflate(_thick / 2);
    final q = min(radius, min(r.width, r.height) / 2);
    // cesta zacina uprostred nahore
    final path = Path()
      ..moveTo(r.center.dx, r.top)
      ..lineTo(r.right - q, r.top)
      ..arcToPoint(Offset(r.right, r.top + q), radius: Radius.circular(q))
      ..lineTo(r.right, r.bottom - q)
      ..arcToPoint(Offset(r.right - q, r.bottom), radius: Radius.circular(q))
      ..lineTo(r.left + q, r.bottom)
      ..arcToPoint(Offset(r.left, r.bottom - q), radius: Radius.circular(q))
      ..lineTo(r.left, r.top + q)
      ..arcToPoint(Offset(r.left + q, r.top), radius: Radius.circular(q))
      ..close();
    final pm = path.computeMetrics().first;
    final n = max(24, (pm.length / 13).round());
    final step = pm.length / n;
    final lit = v * n;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _thick
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < n; i++) {
      final seg = pm.extractPath(i * step + step * 0.12, (i + 1) * step - step * 0.12);
      final full = i + 1 <= lit;
      final head = !full && i <= lit && v < 1;
      if (outline && (full || head)) {
        c.drawPath(
            seg,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = _thick + 2
              ..color = Colors.black);
      }
      p.color = full ? on : (head ? Color.lerp(off, on, 0.3 + 0.7 * blink)! : off);
      c.drawPath(seg, p);
    }
  }

  @override
  bool shouldRepaint(_FramePainter o) => o.v != v || o.blink != blink || o.on != on || o.radius != radius;
}
