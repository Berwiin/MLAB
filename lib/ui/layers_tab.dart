import 'package:flutter/material.dart' hide Text;

import 'lang.dart';
import '../engine/algos.dart';
import '../engine/palettes.dart';
import 'mask_editor.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'widgets.dart';
import 'style.dart';

/// Vice stylu pres masky: kazda maska ma vlastni algoritmus, paletu a pixel, nebo puvodni fotku.
class LayersView extends StatelessWidget {
  final EditorModel m;
  const LayersView(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final layers = m.p.layers;
    return ListView(
      key: const PageStorageKey('masky'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      children: [
        Text(
          'Celkový styl platí pro celý obraz. Každá maska přes něj položí jiný styl, '
          'třeba jiný dither na obličej a jiný na pozadí, nebo nechá kus původní fotky.',
          style: TextStyle(fontSize: 12, color: St.t54),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () {
              final i = m.addLayer();
              showLayerSheet(context, m, i);
            },
            icon: const Icon(Icons.add),
            label: const Text('Přidat masku'),
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < layers.length; i++)
          Card(
            color: St.card,
            margin: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => showLayerSheet(context, m, i),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${i + 1}. ${tr(layers[i].name)}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text(
                        layers[i].original
                            ? 'Původní fotka'
                            : '${tr(kAlgos[layers[i].algo].name)}, '
                                '${tr(layers[i].custom == null ? kPalettes[layers[i].palette].name : 'vlastní paleta')}, '
                                'pixel ${layers[i].pixelSize.toStringAsFixed(1)}',
                        style: TextStyle(fontSize: 12, color: St.t54),
                      ),
                      Text(tr('Kde: {0}', [layers[i].mask.summary]),
                          style: TextStyle(fontSize: 12, color: St.t54)),
                    ]),
                  ),
                  Switch(
                    value: layers[i].on,
                    onChanged: (v) => m.change((x) => x.layers[i].on = v, instant: true),
                  ),
                  IconButton(
                    tooltip: tr('Kde použít'),
                    icon: const Icon(Icons.brush_outlined),
                    onPressed: () => editMask(context, m, layerIndex: i),
                  ),
                ]),
              ),
            ),
          ),
        if (layers.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Zatím žádné masky.', style: TextStyle(color: St.t38)),
          ),
      ],
    );
  }
}

/// Nastaveni jedne masky stylu. Zavira se tazenim dolu.
Future<void> showLayerSheet(BuildContext context, EditorModel m, int index) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    barrierColor: Colors.black26,
    backgroundColor: St.panel,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.2,
      maxChildSize: 0.92,
      builder: (ctx, controller) => ListenableBuilder(
        listenable: m,
        builder: (ctx, _) {
          if (index >= m.p.layers.length) return const SizedBox(height: 80);
          final l = m.p.layers[index];
          return ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Row(children: [
                Expanded(
                  child: Text('${index + 1}. ${tr(l.name)}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                Switch(value: l.on, onChanged: (v) => m.change((x) => x.layers[index].on = v, instant: true)),
                IconButton(
                  tooltip: tr('Smazat masku'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    m.change((x) => x.layers.removeAt(index), instant: true);
                    Navigator.pop(ctx);
                  },
                ),
              ]),
              const SectionLabel('Kde použít'),
              Row(children: [
                Expanded(
                  child: Text(l.mask.summary, style: TextStyle(fontSize: 13, color: St.t70)),
                ),
                OutlinedButton.icon(
                  onPressed: () => editMask(ctx, m, layerIndex: index),
                  icon: const Icon(Icons.brush_outlined, size: 18),
                  label: const Text('Vybrat oblast'),
                ),
              ]),
              const SectionLabel('Co v masce bude'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                PixelToggle(
                  label: 'Jiný dither',
                  selected: !l.original,
                  onTap: () => m.change((x) => x.layers[index].original = false, instant: true),
                ),
                PixelToggle(
                  label: 'Původní fotka',
                  selected: l.original,
                  onTap: () => m.change((x) => x.layers[index].original = true, instant: true),
                ),
              ]),
              if (!l.original) ...[
                const SizedBox(height: 8),
                LSlider('Velikost pixelu', l.pixelSize, 1, 16,
                    (v) => m.change((x) => x.layers[index].pixelSize = v),
                    divisions: 30, decimals: 1),
                LSlider('Síla', l.strength, 0, 1.5, (v) => m.change((x) => x.layers[index].strength = v)),
                const SectionLabel('Paleta'),
                SizedBox(
                  height: 54,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < kPalettes.length; i++)
                      GestureDetector(
                        onTap: () => m.change((x) {
                          x.layers[index].palette = i;
                          x.layers[index].custom = null;
                        }, instant: true),
                        child: Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: (l.custom == null && l.palette == i) ? St.accent : St.t12,
                                width: 1.5),
                          ),
                          child: Column(children: [
                            SizedBox(
                              width: 70,
                              height: 16,
                              child: Row(children: [
                                for (final c in kPalettes[i].colors)
                                  Expanded(child: Container(color: Color(0xFF000000 | c))),
                              ]),
                            ),
                            const SizedBox(height: 3),
                            Text(kPalettes[i].name, style: const TextStyle(fontSize: 10)),
                          ]),
                        ),
                      ),
                  ]),
                ),
                const SectionLabel('Algoritmus'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (var i = 0; i < kAlgos.length; i++)
                    PixelToggle(
                      label: kAlgos[i].name,
                      selected: l.algo == i,
                      onTap: () => m.change((x) => x.layers[index].algo = i, instant: true),
                    ),
                ]),
              ],
            ],
          );
        },
      ),
    ),
  );
}
