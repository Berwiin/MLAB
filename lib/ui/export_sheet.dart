import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'desk.dart';
import 'lang.dart';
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
  double width = 1080; // vlastni sirka
  int? preset = 1080; // kratsi strana (u GIFu sirka), null = vlastni
  int photoShort = 0; // kratsi strana puvodni fotky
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
    // filmove nastroje: fotka jako JPG ve vysokem rozliseni, jako ve filmovych aplikacich
    if (m.p.tool != 0) kind = OutKind.jpg;
    // video se strihem: rovnou cely strih jako MP4
    if (m.isVideo) {
      kind = OutKind.mp4;
      whole = true;
    }
    _defaults();
    if (!m.isVideo) _measurePhoto();
  }

  Future<void> _measurePhoto() async {
    final bytes = m.stillBytes;
    if (bytes == null) return;
    try {
      final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(bytes));
      final n = min(d.width, d.height);
      d.dispose();
      if (mounted) {
        setState(() {
          photoShort = n;
          if (preset != null) _defaults();
        });
      }
    } catch (_) {}
  }

  // ----- rozliseni -----

  /// Pomer stran vysledku.
  double get _aspect => m.previewW > 0 && m.previewH > 0 ? m.previewW / m.previewH : 1;

  int get _srcShort {
    final v = m.video;
    return v != null ? min(v.w, v.h) : photoShort;
  }

  int _widthFor(int short) => _aspect >= 1 && kind != OutKind.gif ? (short * _aspect / 2).round() * 2 : short;

  static const _names = {480: '480p', 720: '720p', 1080: '1080p', 1440: '1440p', 2160: '4K'};

  /// Predvolby, ktere davaji pro tenhle zdroj smysl: nic se zbytecne nezvetsuje.
  List<(int, String)> get _presets {
    if (kind == OutKind.svg) return const [];
    if (kind == OutKind.gif) return const [(320, '320 px'), (480, '480 px'), (640, '640 px')];
    final src = _srcShort;
    // dither a animace z fotky jsou ostre i zvetsene
    final least = m.p.tool == 0 || src == 0 ? 1080 : 0;
    final out = <(int, String)>[
      for (final e in _names.entries)
        if (e.key <= max(src, least) && _widthFor(e.key) <= _maxWidth && (kind == OutKind.mp4 || e.key >= 720))
          (e.key, kind == OutKind.mp4 ? e.value : '${e.key} px'),
    ];
    if (src > 0 && !_names.containsKey(src) && _widthFor(src) <= _maxWidth) {
      out
        ..add((src, 'Původní'))
        ..sort((a, b) => a.$1.compareTo(b.$1));
    }
    return out;
  }

  /// Vychozi hodnoty: rozliseni i FPS podle zdroje.
  void _defaults() {
    final want = switch (kind) { OutKind.gif => 480, OutKind.jpg => 2160, _ => 1080 };
    final list = _presets;
    preset = null;
    for (final p in list) {
      if (p.$1 <= want) preset = p.$1;
    }
    if (preset == null && list.isNotEmpty) preset = list.first.$1;
    width = preset == null ? 1080 : _widthFor(preset!).toDouble();
    fps = kind == OutKind.mp4 && m.isVideo ? _srcFps.toDouble() : 15;
  }

  // ----- snimky za sekundu -----

  /// FPS videa zaokrouhlene (29,97 je 30), nejvys 60.
  int get _srcFps {
    final f = m.video?.fps ?? 0;
    return f < 1 ? 30 : clampInt(f.round(), 5, 60);
  }

  List<int> get _fpsChoices {
    if (kind == OutKind.gif) return const [10, 12, 15, 20];
    if (!m.isVideo) return const [10, 12, 15, 20, 25, 30];
    return ({
      for (final c in const [12, 15, 24, 25, 30, 50, 60])
        if (c < _srcFps) c,
      _srcFps,
    }.toList()
      ..sort());
  }

  bool get _isMotion => kind == OutKind.gif || kind == OutKind.mp4;
  bool get _wholeVideo => m.isVideo && whole && _isMotion;

  static const _gifMax = 200; // nejvic snimku v GIFu

  int get _maxWidth => switch (kind) {
        OutKind.png => 4096,
        OutKind.jpg => 4096,
        OutKind.gif => 640,
        OutKind.mp4 => 3840,
        OutKind.svg => 4096,
      };

  double get _w =>
      (preset != null ? _widthFor(preset!).toDouble() : width).clamp(240.0, _maxWidth.toDouble()).toDouble();

  double get _maxSeconds {
    var cap = kind == OutKind.gif ? _gifMax / fps : 600.0;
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
    if (_wholeVideo) {
      final all = m.seqLengthMs / 1000.0;
      return kind == OutKind.gif ? min(all, _gifMax / fps) : all;
    }
    return seconds.clamp(0.5, _maxSeconds).toDouble();
  }

  int get _startMs => _wholeVideo ? 0 : m.scrubMs;

  int get _frames {
    final n = clampInt((_secs * fps.round() + 1e-6).floor(), 2, 100000);
    return kind == OutKind.gif ? clampInt(n, 2, _gifMax) : n;
  }

  /// Skutecna sirka: nasobek velikosti dither pixelu.
  int get _actualWidth {
    final gridW = max(8, (900 / max(0.5, m.p.pixelSize)).round());
    final cell = max(1, (_w / gridW).round());
    return gridW * cell;
  }

  /// Rozmery vysledku pro popisek.
  String get _sizeText {
    final w = m.p.tool == 0 ? _actualWidth : _w.round();
    final h = (w / _aspect).round();
    final s = [w, _isMotion ? h ~/ 2 * 2 : h];
    return m.p.tool == 0
        ? tr('Výsledek {0} × {1} px, drží se celých násobků dither pixelu.', s)
        : tr('Výsledek {0} × {1} px', s);
  }

  void _progress(double v) {
    if (!mounted) return;
    var e = '';
    if (v > 0.04 && v < 1) {
      final left = (_watch.elapsedMilliseconds * (1 - v) / v / 1000).round();
      e = left >= 60
          ? tr('Zbývá asi {0} min {1} s', [left ~/ 60, left % 60])
          : tr('Zbývá asi {0} s', [left]);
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
      if (mounted) showToast(context, _savedText);
    } catch (e) {
      if (mounted) showToast(context, tr('Uložení selhalo: {0}', [e]));
    }
  }

  /// Kam se uklada: Fotky (Apple), galerie (Android), slozka Obrazky (Windows).
  static String get _galleryLabel =>
      Platform.isAndroid ? 'Do galerie' : (Platform.isWindows ? 'Do Obrázků' : 'Do Fotek');
  static String get _savedText =>
      Platform.isAndroid ? 'Uloženo do galerie' : (Platform.isWindows ? 'Uloženo do Obrázků' : 'Uloženo do Fotek');

  /// Pocitac: vyber slozky a jmena souboru.
  Future<void> _saveAs() async {
    final f = result;
    if (f == null) return;
    try {
      final ext = kind.name;
      final loc = await fs.getSaveLocation(
        suggestedName: f.uri.pathSegments.last,
        acceptedTypeGroups: [fs.XTypeGroup(label: ext.toUpperCase(), extensions: [ext])],
      );
      if (loc == null) return;
      var path = loc.path;
      if (!path.toLowerCase().endsWith('.$ext')) path = '$path.$ext';
      await f.copy(path);
      if (mounted) showToast(context, 'Uloženo');
    } catch (e) {
      if (mounted) showToast(context, tr('Uložení selhalo: {0}', [e]));
    }
  }

  Future<void> _share() async {
    final f = result;
    if (f == null) return;
    final mime = kind == OutKind.svg ? 'image/svg+xml' : null;
    // iPad a Mac potrebuji vedet, odkud se ma nabidka otevrit
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset(box.size.width / 2 - 1, max(0.0, box.size.height - 60))) & const Size(2, 2);
    try {
      await Share.shareXFiles([XFile(f.path, mimeType: mime)], sharePositionOrigin: origin);
    } catch (e) {
      if (mounted) showToast(context, tr('Uložení selhalo: {0}', [e]));
    }
  }

  void _setKind(OutKind k) {
    setState(() {
      kind = k;
      result = null;
      error = null;
      _defaults();
    });
  }

  Widget _choices(String label, List<Widget> chips) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: isDesktop ? 6 : 0, children: chips),
        ]),
      );

  Widget _chip(String label, bool on, VoidCallback f) => ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => setState(f),
      );

  @override
  Widget build(BuildContext context) {
    final secs = _secs;
    final presets = _presets;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (deskUi)
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Text('Exportovat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            IgnorePointer(
              ignoring: running,
              child: Opacity(
                opacity: running ? 0.45 : 1,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SegmentedButton<OutKind>(
                    segments: [
                      const ButtonSegment(value: OutKind.png, label: Text('PNG')),
                      const ButtonSegment(value: OutKind.jpg, label: Text('JPG')),
                      const ButtonSegment(value: OutKind.gif, label: Text('GIF')),
                      const ButtonSegment(value: OutKind.mp4, label: Text('MP4')),
                      // vektor dava smysl jen u ditheru
                      if (m.p.tool == 0) const ButtonSegment(value: OutKind.svg, label: Text('SVG')),
                    ],
                    selected: {kind},
                    showSelectedIcon: false,
                    onSelectionChanged: running ? null : (s) => _setKind(s.first),
                  ),
                  const SizedBox(height: 8),
                  if (presets.isNotEmpty)
                    _choices('Rozlišení', [
                      for (final p in presets) _chip(p.$2, preset == p.$1, () => preset = p.$1),
                      _chip('Vlastní', preset == null, () {
                        width = _w;
                        preset = null;
                      }),
                    ]),
                  if (preset == null)
                    LSlider('Šířka (px)', _w, 240, _maxWidth.toDouble(), (v) => setState(() => width = v), decimals: 0),
                  if (kind == OutKind.jpg)
                    LSlider('Kvalita', quality, 60, 100, (v) => setState(() => quality = v), decimals: 0),
                  if (kind != OutKind.svg)
                    Text(_sizeText, style: TextStyle(fontSize: 12, color: St.t54)),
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
                      isDesktop
                          ? 'Vektor obsahuje jen dithrovanou mřížku bez efektů.'
                          : 'Vektor obsahuje jen dithrovanou mřížku bez efektů. Uložíš ho přes Sdílet do Souborů.',
                      style: TextStyle(fontSize: 12, color: St.t54),
                    ),
                  ],
                  if (_isMotion) ...[
                    _choices('FPS', [
                      for (final c in _fpsChoices) _chip('$c', fps.round() == c, () => fps = c.toDouble()),
                    ]),
                    if (kind == OutKind.mp4 && (m.video?.fps ?? 0) >= 1 && fps.round() == _srcFps)
                      Text(tr('Video má {0} FPS, export je zachová.', [_srcFps]),
                          style: TextStyle(fontSize: 12, color: St.t54)),
                    if (m.isVideo)
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Celý střih', style: TextStyle(fontSize: 13)),
                        subtitle: Text(tr('{0}, délka {1} s', [clipCount(m.clips.length), decimals((m.seqLengthMs / 1000).toStringAsFixed(1))]),
                            style: const TextStyle(fontSize: 12)),
                        value: whole,
                        onChanged: (v) => setState(() => whole = v),
                      ),
                    if (_wholeVideo && kind == OutKind.gif && m.seqLengthMs / 1000.0 > _gifMax / fps)
                      Text(tr('GIF má nejvýš {0} snímků, delší střih se zkrátí.', [_gifMax]),
                          style: TextStyle(fontSize: 12, color: St.t54)),
                    if (!_wholeVideo)
                      LSlider('Délka (s)', secs, 0.5, _maxSeconds, (v) => setState(() => seconds = v),
                          decimals: 1),
                    Text(
                      m.isVideo
                          ? tr('Začíná na {0} s ve střihu, {1} snímků. Zvuk se nekopíruje.',
                              [decimals((_startMs / 1000).toStringAsFixed(1)), _frames])
                          : tr('Z fotky vznikne animace podle záložky Animace, {0} snímků.', [_frames]),
                      style: TextStyle(fontSize: 12, color: St.t54),
                    ),
                    if (m.isVideo && kind == OutKind.mp4)
                      Text(
                        'Dlouhé video chvíli trvá. Nech aplikaci otevřenou, displej zůstane zapnutý.',
                        style: TextStyle(fontSize: 12, color: St.t54),
                      ),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 12),
            if (running) ...[
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 6),
              Text(eta.isEmpty ? 'Připravuji export' : eta,
                  style: TextStyle(fontSize: 12, color: St.t54)),
              const SizedBox(height: 6),
              if (_isMotion)
                OutlinedButton(
                    onPressed: () => setState(() => cancel = true), child: const Text('Zrušit')),
            ] else if (result != null) ...[
              if (isDesktop) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saveAs,
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Uložit jako'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(children: [
                if (kind != OutKind.svg)
                  Expanded(
                    child: isDesktop
                        ? OutlinedButton.icon(
                            onPressed: _saveToPhotos,
                            icon: const Icon(Icons.download),
                            label: Text(_galleryLabel),
                          )
                        : FilledButton.icon(
                            onPressed: _saveToPhotos,
                            icon: const Icon(Icons.download),
                            label: Text(_galleryLabel),
                          ),
                  ),
                if (kind != OutKind.svg) const SizedBox(width: 8),
                Expanded(
                  child: kind == OutKind.svg && !isDesktop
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
              FilledButton(onPressed: _run, child: Text(tr('Vytvořit {0}', [kind.name.toUpperCase()]))),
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
