import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import 'camera_guides.dart' show kGridNames;
import 'desk.dart';
import 'lang.dart';
import '../engine/algos.dart';
import '../engine/palettes.dart';
import '../engine/pipeline.dart';
import 'layers_tab.dart';
import 'pixel_ui.dart';
import 'grade_ui.dart';
import 'model.dart';
import 'thumb_picker.dart';
import 'widgets.dart';
import 'style.dart';

class StyleTab extends StatelessWidget {
  final EditorModel m;
  const StyleTab(this.m, {super.key});

  bool _visible(String g) {
    if (!m.favOnly.contains('algo')) return true;
    for (var i = 0; i < kAlgos.length; i++) {
      if (kAlgos[i].group == g && m.isFav('algo:$i')) return true;
    }
    return false;
  }

  /// Prvek zustane na miste, jen se zesedi a vypne, kdyz pro algoritmus neplati.
  Widget _maybe(bool enabled, Widget child) => IgnorePointer(
        ignoring: !enabled,
        child: Opacity(opacity: enabled ? 1 : 0.3, child: child),
      );

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    final algo = kAlgos[p.algo];
    final thumbs = m.algoThumbs;
    return Column(children: [
      // prepinac celkovy styl a masky ma pevnou vysku, takze nic neposkoci
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(children: [
              PixelToggle(label: 'Celkový styl', selected: m.styleView == 0, onTap: () => m.setStyleView(0)),
              const SizedBox(width: 6),
              PixelToggle(
                  label: tr('Masky ({0})', [p.layers.length]),
                  selected: m.styleView == 1,
                  onTap: () => m.setStyleView(1)),
            ]),
          ),
        ),
      ),
      Expanded(child: m.styleView == 1 ? LayersView(m) : _overall(context, p, algo, thumbs)),
    ]);
  }

  Widget _overall(BuildContext context, Params p, Algo algo, List<Uint8List>? thumbs) {
    return ListView(
      key: const PageStorageKey('styl'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: [
        LSlider('Velikost pixelu', p.pixelSize, 1, 16, (v) => m.change((x) => x.pixelSize = v),
            divisions: 30, decimals: 1),
        // pevne rozlozeni: posuvniky jsou vzdy na miste, neplatne jsou jen zesedle,
        // aby se seznam pod nimi pri vyberu neposouval
        LSlider('Intenzita stylu', p.lookAmount, 0, 1, (v) => m.change((x) => x.lookAmount = v)),
        LSlider('Práh jasu', p.threshold, -1, 1, (v) => m.change((x) => x.threshold = v)),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Lineární světlo (gama korektní)', style: TextStyle(fontSize: 13)),
          subtitle: const Text('Přesnější tóny, hlavně ve stínech', style: TextStyle(fontSize: 11)),
          value: p.linear,
          onChanged: (v) => m.change((x) => x.linear = v, instant: true),
        ),
        LSlider(algo.kind == Kind.cmyk ? 'Množství černé' : 'Síla', p.strength, 0,
            algo.kind == Kind.cmyk ? 1 : 1.5, (v) => m.change((x) => x.strength = v)),
        _maybe(
          algo.kind == Kind.pattern || algo.kind == Kind.cmyk,
          LSlider('Perioda rastru', p.patternScale, 2, 24,
              (v) => m.change((x) => x.patternScale = v), decimals: 1),
        ),
        _maybe(
          (algo.kind == Kind.pattern && algo.pat != Pat.rings && algo.pat != Pat.spiral) ||
              algo.kind == Kind.cmyk,
          LSlider('Úhel', p.angle, 0, 180, (v) => m.change((x) => x.angle = v), decimals: 0),
        ),
        _maybe(
          algo.kind == Kind.diffusion,
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Serpentinové skenování', style: TextStyle(fontSize: 13)),
            value: p.serpentine,
            onChanged: (v) => m.change((x) => x.serpentine = v, instant: true),
          ),
        ),
        FavFilter(favOnly: m.favOnly.contains('algo'), onChanged: (v) => m.setFavOnly('algo', v)),
        if (m.favOnly.contains('algo') && !m.favorites.any((k) => k.startsWith('algo:')))
          const _NoFavs(),
        for (final g in algoGroups())
          if (_visible(g)) ...[
          SectionLabel(g),
          for (var i = 0; i < kAlgos.length; i++)
            if (kAlgos[i].group == g && (!m.favOnly.contains('algo') || m.isFav('algo:$i')))
              ThumbRow(
                favorite: m.isFav('algo:$i'),
                onFavorite: () => m.toggleFav('algo:$i'),
                name: kAlgos[i].name,
                thumb: (thumbs != null && i < thumbs.length) ? thumbs[i] : null,
                selected: p.algo == i,
                onTap: () => m.change((x) => x.algo = i, instant: true),
              ),
        ],
      ],
    );
  }
}

class PaletteTab extends StatefulWidget {
  final EditorModel m;
  const PaletteTab(this.m, {super.key});

  @override
  State<PaletteTab> createState() => _PaletteTabState();
}

class _PaletteTabState extends State<PaletteTab> {
  double _extractCount = 6;
  double _grayCount = 4;
  double _rgbCount = 3;
  double _gradSteps = 5;
  int _g1 = 0x1B1042;
  int _g2 = 0xFFF3B0;

  EditorModel get m => widget.m;

  Future<void> _editColor(int index) async {
    final cols = List<int>.from(m.p.baseColors);
    final res = await showColorDialog(context, cols[index], deletable: cols.length > 2);
    if (res == null) return;
    if (res == -1) {
      cols.removeAt(index);
    } else {
      cols[index] = res;
    }
    m.change((x) {
      x.custom = cols;
      x.colorsOff = [];
    }, instant: true);
  }

  Future<void> _pickGradient(bool first) async {
    final res = await showColorDialog(context, first ? _g1 : _g2);
    if (res == null || res < 0) return;
    setState(() {
      if (first) {
        _g1 = res;
      } else {
        _g2 = res;
      }
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final cols = parseHexPalette(data?.text ?? '');
    if (!mounted) return;
    if (cols.length < 2) {
      showToast(context, 'Ve schránce nejsou alespoň dva hex kódy');
      return;
    }
    m.change((x) => x.custom = cols, instant: true);
    showToast(context, tr('Vloženo {0} barev', [cols.length]));
  }

  Widget _swatch(int c, VoidCallback onTap, {VoidCallback? onLongPress, bool off = false}) => GestureDetector(
        onTap: onTap,
        onLongPress: deskUi ? null : onLongPress,
        onSecondaryTap: onLongPress,
        child: Opacity(
          opacity: off ? 0.25 : 1,
          child: _swatchBox(c, off),
        ),
      );

  Widget _swatchBox(int c, bool off) => Stack(children: [
        _plainSwatch(c),
        if (off) const Positioned.fill(child: Icon(Icons.close, size: 18, color: Colors.white)),
      ]);

  Widget _plainSwatch(int c) => GestureDetector(
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Color(0xFF000000 | c),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: St.t24),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    final cols = p.colors;
    final base = p.baseColors;
    final thumbs = m.paletteThumbs;
    return ListView(
      key: const PageStorageKey('barvy'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        FavFilter(favOnly: m.favOnly.contains('pal'), onChanged: (v) => m.setFavOnly('pal', v)),
        const SectionLabel('Předvolené palety'),
        if (m.favOnly.contains('pal') && !m.favorites.any((k) => k.startsWith('pal:')))
          const _NoFavs(),
        for (var i = 0; i < kPalettes.length; i++)
          if (!m.favOnly.contains('pal') || m.isFav('pal:$i'))
          ThumbRow(
            favorite: m.isFav('pal:$i'),
            onFavorite: () => m.toggleFav('pal:$i'),
            name: kPalettes[i].name,
            thumb: (thumbs != null && i < thumbs.length) ? thumbs[i] : null,
            selected: p.custom == null && p.palette == i,
            onTap: () => m.change((x) {
              x.palette = i;
              x.custom = null;
              x.colorsOff = [];
            }, instant: true),
            extra: SizedBox(
              height: 14,
              width: 120,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Row(children: [
                  for (final c in kPalettes[i].colors)
                    Expanded(child: Container(color: Color(0xFF000000 | c))),
                ]),
              ),
            ),
          ),
        SectionLabel(tr('Vlastní paleta ({0} barev)', [cols.length])),
        Text(
            byInput('Klepnutím barvu vypneš nebo zapneš, podržením ji upravíš.',
                'Kliknutím barvu vypneš nebo zapneš, pravým tlačítkem ji upravíš.'),
            style: TextStyle(fontSize: 11, color: St.t38)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < base.length; i++)
            _swatch(
              base[i],
              () => m.change((x) {
                if (!x.colorsOff.remove(i)) x.colorsOff.add(i);
              }, instant: true),
              onLongPress: () => _editColor(i),
              off: p.colorsOff.contains(i),
            ),
          if (cols.length < 64)
            GestureDetector(
              onTap: () => m.change((x) => x.custom = [...cols, 0x808080], instant: true),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: St.t24),
                ),
                child: const Icon(Icons.add, size: 16),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton(
            onPressed: () => m.change((x) => x.custom = sortByLuma(cols), instant: true),
            child: const Text('Seřadit podle jasu'),
          ),
          OutlinedButton(
            onPressed: () => m.change((x) => x.custom = cols.reversed.toList(), instant: true),
            child: const Text('Obrátit'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: paletteToText(cols)));
              if (context.mounted) showToast(context, 'Paleta zkopírována');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Kopírovat'),
          ),
          OutlinedButton.icon(
            onPressed: _paste,
            icon: const Icon(Icons.paste, size: 16),
            label: const Text('Vložit hex kódy'),
          ),
        ]),
        const SectionLabel('Z fotky'),
        LSlider('Počet barev', _extractCount, 2, 16, (v) => setState(() => _extractCount = v),
            divisions: 14, decimals: 0),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () async {
              final c = await m.extractFromSource(_extractCount.round());
              if (c != null) m.change((x) => x.custom = c, instant: true);
            },
            icon: const Icon(Icons.colorize, size: 18),
            label: const Text('Paleta z fotky'),
          ),
        ),
        const SectionLabel('Generovat'),
        LSlider('Šedé úrovně', _grayCount, 2, 16, (v) => setState(() => _grayCount = v),
            divisions: 14, decimals: 0),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => m.change((x) => x.custom = grayLevels(_grayCount.round()), instant: true),
            child: const Text('Použít šedou'),
          ),
        ),
        LSlider('Úrovně na kanál', _rgbCount, 2, 6, (v) => setState(() => _rgbCount = v),
            divisions: 4, decimals: 0),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => m.change((x) => x.custom = rgbLevels(_rgbCount.round()), instant: true),
            child: Text(tr('Použít RGB ({0} barev)', [_rgbCount.round() * _rgbCount.round() * _rgbCount.round()])),
          ),
        ),
        Row(children: [
          _swatch(_g1, () => _pickGradient(true)),
          const SizedBox(width: 8),
          _swatch(_g2, () => _pickGradient(false)),
          const SizedBox(width: 8),
          Expanded(
            child: Slider(
              value: _gradSteps,
              min: 2,
              max: 12,
              divisions: 10,
              label: _gradSteps.round().toString(),
              onChanged: (v) => setState(() => _gradSteps = v),
            ),
          ),
          OutlinedButton(
            onPressed: () => m.change(
                (x) => x.custom = gradientPalette(_g1, _g2, _gradSteps.round()),
                instant: true),
            child: const Text('Přechod'),
          ),
        ]),
      ],
    );
  }
}

class AdjustTab extends StatelessWidget {
  final EditorModel m;
  const AdjustTab(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      children: [
        LSlider('Expozice', p.exposure, -2, 2, (v) => m.change((x) => x.exposure = v)),
        LSlider('Jas', p.brightness, -1, 1, (v) => m.change((x) => x.brightness = v)),
        LSlider('Stíny', p.shadows, -1, 1, (v) => m.change((x) => x.shadows = v)),
        LSlider('Světla', p.highlights, -1, 1, (v) => m.change((x) => x.highlights = v)),
        LSlider('Vibrance', p.vibrance, -1, 1, (v) => m.change((x) => x.vibrance = v)),
        LSlider('Kontrast', p.contrast, -1, 1, (v) => m.change((x) => x.contrast = v)),
        LSlider('Gama', p.gamma, 0.3, 3, (v) => m.change((x) => x.gamma = v)),
        LSlider('Sytost', p.saturation, 0, 2, (v) => m.change((x) => x.saturation = v)),
        LSlider('Odstín', p.hue, -180, 180, (v) => m.change((x) => x.hue = v), decimals: 0),
        LSlider('Rozmazání', p.blur, 0, 1, (v) => m.change((x) => x.blur = v)),
        LSlider('Ostrost', p.sharpen, 0, 1, (v) => m.change((x) => x.sharpen = v)),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Invertovat', style: TextStyle(fontSize: 13)),
          value: p.invert,
          onChanged: (v) => m.change((x) => x.invert = v, instant: true),
        ),
        GradeSection(m),
      ],
    );
  }
}

class CropTab extends StatefulWidget {
  final EditorModel m;
  const CropTab(this.m, {super.key});

  @override
  State<CropTab> createState() => _CropTabState();
}

class _CropTabState extends State<CropTab> {
  EditorModel get m => widget.m;

  // dokud je zalozka otevrena, je v obrazku vyrovnavaci mrizka
  static int _open = 0;

  void _tell(int d) {
    _open += d;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        m.cropOpen.value = _open > 0;
      } catch (_) {} // model uz je zavreny
    });
  }

  @override
  void initState() {
    super.initState();
    _tell(1);
  }

  @override
  void dispose() {
    _tell(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      children: [
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton.icon(
            onPressed: () => m.change((x) => x.rot = (x.rot + 3) % 4, instant: true),
            icon: const Icon(Icons.rotate_left, size: 18),
            label: const Text('Doleva'),
          ),
          OutlinedButton.icon(
            onPressed: () => m.change((x) => x.rot = (x.rot + 1) % 4, instant: true),
            icon: const Icon(Icons.rotate_right, size: 18),
            label: const Text('Doprava'),
          ),
          FilterChip(
            label: const Text('Zrcadlit vodorovně'),
            selected: p.flipH,
            onSelected: (v) => m.change((x) => x.flipH = v, instant: true),
          ),
          FilterChip(
            label: const Text('Zrcadlit svisle'),
            selected: p.flipV,
            onSelected: (v) => m.change((x) => x.flipV = v, instant: true),
          ),
        ]),
        const SectionLabel('Narovnání'),
        Row(children: [
          Expanded(
              child: LSlider('Úhel', p.straighten, -45, 45, (v) => m.change((x) => x.straighten = v), decimals: 1)),
          IconButton(
            key: const ValueKey('angle_reset'),
            tooltip: tr('Vrátit úhel na nulu'),
            icon: const Icon(Icons.restart_alt),
            onPressed: p.straighten == 0 ? null : () => m.change((x) => x.straighten = 0, instant: true),
          ),
        ]),
        const SectionLabel('Vyrovnávací mřížka'),
        ValueListenableBuilder<int>(
          valueListenable: m.cropGrid,
          builder: (_, g, __) => SizedBox(
            height: 34,
            child: HList(children: [
              for (var i = 0; i < kGridNames.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Center(
                      child: PixelToggle(label: kGridNames[i], selected: g == i, onTap: () => m.cropGrid.value = i)),
                ),
            ]),
          ),
        ),
        const SectionLabel('Poměr stran'),
        Wrap(spacing: 6, children: [
          for (var i = 0; i < kAspects.length; i++)
            ChoiceChip(
              label: Text(kAspects[i].label, style: const TextStyle(fontSize: 12)),
              selected: p.aspect == i,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => m.change((x) => x.aspect = i, instant: true),
            ),
        ]),
        const SectionLabel('Výřez'),
        LSlider('Přiblížení', p.zoom, 1, 4, (v) => m.change((x) => x.zoom = v)),
        LSlider('Posun vodorovně', p.panX, -1, 1, (v) => m.change((x) => x.panX = v)),
        LSlider('Posun svisle', p.panY, -1, 1, (v) => m.change((x) => x.panY = v)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => m.change((x) {
              x.rot = 0;
              x.straighten = 0;
              x.flipH = false;
              x.flipV = false;
              x.aspect = 0;
              x.zoom = 1;
              x.panX = 0;
              x.panY = 0;
            }, instant: true),
            child: const Text('Obnovit výřez'),
          ),
        ),
      ],
    );
  }
}

class _NoFavs extends StatelessWidget {
  const _NoFavs();

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('Zatím žádné oblíbené. Přidáš je hvězdičkou vlevo od názvu.',
            style: TextStyle(fontSize: 12, color: St.t54)),
      );
}
