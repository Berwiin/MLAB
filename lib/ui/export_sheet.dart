import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../engine/frame.dart';
import '../engine/pipeline.dart';
import '../media/media.dart';
import 'model.dart';
import 'widgets.dart';
import 'style.dart';

enum OutKind { png, jpg, gif, mp4, svg }

class ExportSheet extends StatefulWidget {
  final EditorModel m;
  const ExportSheet(this.m, {super.key});

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  OutKind kind = OutKind.png;
  double quality = 92; // kvalita JPG
  double width = 1080;
  double fps = 15;
  double seconds = 3;
  bool whole = false;
  bool transparent = true;

  bool running = false;
  bool cancel = false;
  double progress = 0;
  String eta = '';
  File? result;
  String? error;
  final Stopwatch _watch = Stopwatch();

  EditorModel get m => widget.m;

  @override
  void initState() {
    super.initState();
    // filmove nastroje: fotka jako JPG v plnem rozliseni, jako ve filmovych aplikacich
    if (widget.m.p.tool != 0) {
      kind = OutKind.jpg;
      width = 2048;
    }
    // video se strihem: rovnou cely strih jako MP4 (na Windows GIF)
    if (widget.m.isVideo) {
      kind = Platform.isWindows ? OutKind.gif : OutKind.mp4;
      width = Platform.isWindows ? 480 : 1080;
      whole = true;
    }
  }

  static const _fpsChoices = [10, 12, 15, 20, 25, 30];

  bool get _isMotion => kind == OutKind.gif || kind == OutKind.mp4;
  bool get _wholeVideo => m.isVideo && whole && kind == OutKind.mp4;

  int get _maxWidth => switch (kind) {
        OutKind.png => 4096,
        OutKind.jpg => 4096,
        OutKind.gif => 640,
        OutKind.mp4 => 1920,
        OutKind.svg => 4096,
      };

  double get _w => width.clamp(240.0, _maxWidth.toDouble()).toDouble();

  double get _maxSeconds {
    var cap = kind == OutKind.gif ? 200 / fps : 600.0;
    final v = m.video;
    if (v != null) {
      final left = (m.seqLengthMs - m.scrubMs) / 1000.0;
      cap = min(cap, max(0.5, left));
    } else {
      cap = min(cap, 10.0);
    }
    return max(0.5, cap);
  }

  double get _secs {
    if (_wholeVideo) return m.seqLengthMs / 1000.0;
    return seconds.clamp(0.5, _maxSeconds).toDouble();
  }

  int get _startMs => _wholeVideo ? 0 : m.scrubMs;

  int get _frames {
    final n = clampInt((_secs * fps.round() + 1e-6).floor(), 2, 100000);
    return kind == OutKind.gif ? clampInt(n, 2, 200) : n;
  }

  /// Skutecna sirka: nasobek velikosti dither pixelu.
  int get _actualWidth {
    final gridW = max(8, (900 / max(0.5, m.p.pixelSize)).round());
    final cell = max(1, (_w / gridW).round());
    return gridW * cell;
  }

  void _progress(double v) {
    if (!mounted) return;
    var e = '';
    if (v > 0.04 && v < 1) {
      final left = (_watch.elapsedMilliseconds * (1 - v) / v / 1000).round();
      e = left >= 60 ? 'Zbývá asi ${left ~/ 60} min ${left % 60} s' : 'Zbývá asi $left s';
    }
    setState(() {
      progress = v;
      eta = e;
    });
  }

  Future<void> _run() async {
    setState(() {
      running = true;
      cancel = false;
      progress = 0;
      eta = '';
      result = null;
      error = null;
    });
    _watch
      ..reset()
      ..start();
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    try {
      final outW = clampInt(_w.round(), 240, _maxWidth);
      final srcW = kind == OutKind.svg ? max(outW, 1200) : outW;
      final src = m.exportSource(srcW, startMs: _startMs);
      final params = m.p.clone();
      File f;
      switch (kind) {
        case OutKind.png:
          final fr = await src(0, 0);
          final bytes = await compute(
              renderPng, RenderJob(fr.rgba, fr.w, fr.h, params, outW, index: m.animIndex, extras: m.extras));
          f = await exportPng(bytes);
          _progress(1);
          break;
        case OutKind.jpg:
          final fj = await src(0, 0);
          final jb = await compute(
              renderJpg,
              JpgJob(RenderJob(fj.rgba, fj.w, fj.h, params, outW, index: m.animIndex, extras: m.extras),
                  quality.round()));
          f = await exportJpg(jb);
          _progress(1);
          break;
        case OutKind.svg:
          final fr = await src(0, 0);
          final svg = await compute(
              renderSvg,
              SvgJob(RenderJob(fr.rgba, fr.w, fr.h, params, outW, index: m.animIndex, extras: m.extras),
                  transparent));
          f = await exportSvg(svg);
          _progress(1);
          break;
        case OutKind.gif:
          f = await exportGif(
            source: src,
            params: params,
            frames: _frames,
            fps: fps.round(),
            outW: outW,
            onProgress: _progress,
            cancelled: () => cancel,
            extras: m.extras,
          );
          break;
        case OutKind.mp4:
          f = await exportMp4(
            source: src,
            params: params,
            frames: _frames,
            fps: fps.round(),
            outW: outW,
            onProgress: _progress,
            cancelled: () => cancel,
            extras: m.extras,
          );
          break;
      }
      if (mounted) setState(() => result = f);
    } on ExportCancelled {
      if (mounted) setState(() => error = 'Zrušeno');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      _watch.stop();
      try {
        await WakelockPlus.disable();
      } catch (_) {}
      if (mounted) setState(() => running = false);
    }
  }

  Future<void> _saveToPhotos() async {
    final f = result;
    if (f == null) return;
    try {
      if (kind == OutKind.mp4) {
        await Gal.putVideo(f.path);
      } else {
        await Gal.putImage(f.path);
      }
      if (mounted) showToast(context, 'Uloženo do Fotek');
    } catch (e) {
      if (mounted) showToast(context, 'Uložení selhalo: $e');
    }
  }

  Future<void> _share() async {
    final f = result;
    if (f == null) return;
    final mime = kind == OutKind.svg ? 'image/svg+xml' : null;
    await Share.shareXFiles([XFile(f.path, mimeType: mime)]);
  }

  void _setKind(OutKind k) {
    setState(() {
      kind = k;
      result = null;
      error = null;
      width = switch (k) {
        OutKind.png => 1080.0,
        OutKind.jpg => 2048.0,
        OutKind.gif => 480.0,
        OutKind.mp4 => 720.0,
        OutKind.svg => 1080.0,
      };
      if (k == OutKind.gif && fps > 20) fps = 15;
    });
  }

  @override
  Widget build(BuildContext context) {
    final secs = _secs;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<OutKind>(
              segments: [
                const ButtonSegment(value: OutKind.png, label: Text('PNG')),
                const ButtonSegment(value: OutKind.jpg, label: Text('JPG')),
                const ButtonSegment(value: OutKind.gif, label: Text('GIF')),
                // MP4 enkoder na Windows neni
                if (!Platform.isWindows) const ButtonSegment(value: OutKind.mp4, label: Text('MP4')),
                // vektor dava smysl jen u ditheru
                if (m.p.tool == 0) const ButtonSegment(value: OutKind.svg, label: Text('SVG')),
              ],
              selected: {kind},
              onSelectionChanged: running ? null : (s) => _setKind(s.first),
            ),
            const SizedBox(height: 8),
            LSlider('Šířka (px)', _w, 240, _maxWidth.toDouble(), (v) => setState(() => width = v),
                decimals: 0),
            if (kind == OutKind.jpg)
              LSlider('Kvalita', quality, 60, 100, (v) => setState(() => quality = v), decimals: 0),
            if (kind != OutKind.svg && m.p.tool == 0)
              Text(
                'Výsledek bude široký $_actualWidth px, protože se drží celých násobků dither pixelu.',
                style: TextStyle(fontSize: 12, color: St.t54),
              ),
            if (kind == OutKind.svg) ...[
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Průhledné pozadí', style: TextStyle(fontSize: 13)),
                subtitle: const Text('Nejsvětlejší barva se nekreslí, hodí se pro tisk a výšivku',
                    style: TextStyle(fontSize: 12)),
                value: transparent,
                onChanged: (v) => setState(() => transparent = v),
              ),
              Text(
                'Vektor obsahuje jen dithrovanou mřížku bez efektů. Uložíš ho přes Sdílet do Souborů.',
                style: TextStyle(fontSize: 12, color: St.t54),
              ),
            ],
            if (_isMotion) ...[
              Row(children: [
                const SizedBox(width: 108, child: Text('FPS', style: TextStyle(fontSize: 13))),
                Expanded(
                  child: Wrap(spacing: 6, children: [
                    for (final c in _fpsChoices)
                      if (!(kind == OutKind.gif && c > 20))
                        ChoiceChip(
                          label: Text('$c'),
                          selected: fps.round() == c,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => fps = c.toDouble()),
                        ),
                  ]),
                ),
              ]),
              if (m.isVideo && kind == OutKind.mp4)
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Celý střih', style: TextStyle(fontSize: 13)),
                  subtitle: Text('${m.clips.length} ${m.clips.length == 1 ? 'klip' : (m.clips.length < 5 ? 'klipy' : 'klipů')}, délka ${(m.seqLengthMs / 1000).toStringAsFixed(1)} s',
                      style: const TextStyle(fontSize: 12)),
                  value: whole,
                  onChanged: (v) => setState(() => whole = v),
                ),
              if (!_wholeVideo)
                LSlider('Délka (s)', secs, 0.5, _maxSeconds, (v) => setState(() => seconds = v),
                    decimals: 1),
              Text(
                m.isVideo
                    ? 'Začíná na ${(_startMs / 1000).toStringAsFixed(1)} s ve střihu, $_frames snímků. Zvuk se nekopíruje.'
                    : 'Z fotky vznikne animace podle záložky Animace, $_frames snímků.',
                style: TextStyle(fontSize: 12, color: St.t54),
              ),
              if (m.isVideo && kind == OutKind.mp4)
                Text(
                  'Dlouhé video chvíli trvá. Nech aplikaci otevřenou, displej zůstane zapnutý.',
                  style: TextStyle(fontSize: 12, color: St.t54),
                ),
            ],
            const SizedBox(height: 12),
            if (running) ...[
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 6),
              Text(eta.isEmpty ? 'Počítám' : eta,
                  style: TextStyle(fontSize: 12, color: St.t54)),
              const SizedBox(height: 6),
              if (_isMotion)
                OutlinedButton(
                    onPressed: () => setState(() => cancel = true), child: const Text('Zrušit')),
            ] else if (result != null) ...[
              Row(children: [
                if (kind != OutKind.svg)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saveToPhotos,
                      icon: const Icon(Icons.download),
                      label: const Text('Do Fotek'),
                    ),
                  ),
                if (kind != OutKind.svg) const SizedBox(width: 8),
                Expanded(
                  child: kind == OutKind.svg
                      ? FilledButton.icon(
                          onPressed: _share,
                          icon: const Icon(Icons.ios_share),
                          label: const Text('Sdílet nebo uložit do Souborů'),
                        )
                      : OutlinedButton.icon(
                          onPressed: _share,
                          icon: const Icon(Icons.ios_share),
                          label: const Text('Sdílet'),
                        ),
                ),
              ]),
              const SizedBox(height: 8),
              TextButton(onPressed: _run, child: const Text('Vytvořit znovu')),
            ] else
              FilledButton(onPressed: _run, child: Text('Vytvořit ${kind.name.toUpperCase()}')),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}
