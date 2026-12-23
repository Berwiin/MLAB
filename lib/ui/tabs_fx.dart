import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import 'desk.dart';
import 'lang.dart';
import '../engine/frame.dart';
import '../engine/fx.dart';
import '../engine/mask.dart';
import '../engine/pipeline.dart';
import '../engine/presets.dart';
import 'about.dart';
import 'mask_editor.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'thumb_picker.dart';
import 'widgets.dart';
import 'style.dart';

class FxTab extends StatelessWidget {
  final EditorModel m;
  final String kind; // 'fx', 'glitch', 'film' nebo 'texture', viz fxInKind
  const FxTab(this.m, {super.key, this.kind = 'fx'});

  List<int> _instances(String id) => [
        for (var i = 0; i < m.p.fx.length; i++)
          if (m.p.fx[i].id == id) i
      ];

  /// Prida efekt na cely obraz a vrati jeho index.
  int _add(String id) {
    m.change((x) => x.fx.add(FxItem(id)), instant: true);
    return m.p.fx.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final items = m.p.fx;
    final thumbs = m.fxThumbs;
    final favOnly = m.favOnly.contains(kind);
    final groups = <String>[];
    for (final d in kFx) {
      if (!groups.contains(d.group) && fxInKind(d, kind)) groups.add(d.group);
    }
    final favKey = kind;
    return Column(children: [
      // pouzite efekty: pevna vyska, takze seznam pod nimi nikdy neposkoci
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: Row(children: [
          PixelToggle(label: 'Náhodný mix', icon: Icons.casino, selected: false, onTap: m.randomMix),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Zamčené efekty mix nezmění.',
                style: TextStyle(fontSize: 11, color: St.t38)),
          ),
        ]),
      ),
      SizedBox(
        height: 48,
        child: items.isEmpty
            ? Center(
                child: Text(byInput('Klepni na efekt níže. Plusko přidá další vrstvu.', 'Klikni na efekt níže. Plusko přidá další vrstvu.'),
                    style: TextStyle(fontSize: 12, color: St.t54)),
              )
            : HList(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                children: [
                  for (var i = 0; i < items.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        avatar: Icon(items[i].on ? Icons.visibility : Icons.visibility_off, size: 16),
                        label: Text(
                            '${i + 1}. ${tr(fxById(items[i].id).name)}${items[i].mask.active ? tr(' (část)') : ''}'),
                        onPressed: () => showFxSheet(context, m, i),
                        onDeleted: () {
                          Inspector.close();
                          m.change((x) => x.fx.removeAt(i), instant: true);
                        },
                      ),
                    ),
                ],
              ),
      ),
      Expanded(
        child: ListView(
          key: PageStorageKey('efekty_$kind'),
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
          children: [
            FavFilter(favOnly: favOnly, onChanged: (v) => m.setFavOnly(favKey, v)),
            if (favOnly && !m.favorites.any((k) => k.startsWith('fx:')))
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Zatím žádné oblíbené. Přidáš je hvězdičkou vlevo od názvu.',
                    style: TextStyle(fontSize: 12, color: St.t54)),
              ),
            for (final g in groups)
              if (!favOnly || kFx.any((d) => d.group == g && m.isFav('fx:${d.id}'))) ...[
                SectionLabel(g),
                for (var i = 0; i < kFx.length; i++)
                  if (kFx[i].group == g && fxInKind(kFx[i], kind) && (!favOnly || m.isFav('fx:${kFx[i].id}')))
                    _row(context, i, thumbs),
              ],
          ],
        ),
      ),
    ]);
  }

  Widget _row(BuildContext context, int defIndex, List<Uint8List>? thumbs) {
    final def = kFx[defIndex];
    final inst = _instances(def.id);
    final on = inst.isNotEmpty && m.p.fx[inst.first].on;
    String? note;
    if (inst.length == 1) note = on ? 'Zapnuto' : 'Vypnuto';
    if (inst.length > 1) note = tr('{0} vrstvy', [inst.length]);
    return ThumbRow(
      favorite: m.isFav('fx:${def.id}'),
      onFavorite: () => m.toggleFav('fx:${def.id}'),
      onLongPress: () => showAbout(context, def.name, fxAbout(def.id)),
      name: def.name,
      note: note,
      thumb: (thumbs != null && defIndex < thumbs.length) ? thumbs[defIndex] : null,
      selected: on,
      onTap: () {
        final i = inst.isEmpty ? _add(def.id) : inst.first;
        showFxSheet(context, m, i);
      },
      action: Row(mainAxisSize: MainAxisSize.min, children: [
        Switch(
          value: on,
          onChanged: (v) {
            if (inst.isEmpty) {
              _add(def.id);
            } else {
              m.change((x) => x.fx[inst.first].on = v, instant: true);
            }
          },
        ),
        IconButton(
          tooltip: tr('Přidat další vrstvu'),
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () => showFxSheet(context, m, _add(def.id)),
        ),
      ]),
    );
  }
}

/// Menu s nastavenim jedne vrstvy efektu. Nahled nad nim zustava videt.
Future<void> showFxSheet(BuildContext context, EditorModel m, int index) {
  final id = m.p.fx[index].id;
  return showSheet<void>(
    context,
    initial: 0.45, min: 0.2, max: 0.9, dock: true,barrier: Colors.black26,
    builder: (ctx, controller) => ListenableBuilder(
      listenable: m,
      builder: (ctx, _) {
        if (index >= m.p.fx.length || m.p.fx[index].id != id) return sheetGone(ctx);
        final it = m.p.fx[index];
        final def = fxById(it.id);
        return SafeArea(
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                if (deskUi)
                  Text('${index + 1}. ${tr(def.name)}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Row(children: [
                  Expanded(
                    child: deskUi
                        ? const SizedBox()
                        : Text('${index + 1}. ${tr(def.name)}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  Switch(
                    value: it.on,
                    onChanged: (v) => m.change((x) => x.fx[index].on = v, instant: true),
                  ),
                  IconButton(
                    tooltip: tr('Co to dělá'),
                    icon: Icon(Icons.info_outline, color: St.t54),
                    onPressed: () => showAbout(ctx, def.name, fxAbout(def.id)),
                  ),
                  IconButton(
                    tooltip: tr(it.locked ? 'Odemknout' : 'Zamknout pro náhodný mix'),
                    icon: Icon(it.locked ? Icons.lock : Icons.lock_open,
                        color: it.locked ? St.accent : St.t54),
                    onPressed: () => m.change((x) => x.fx[index].locked = !x.fx[index].locked),
                  ),
                  IconButton(
                    tooltip: tr('Výš ve stacku'),
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: index == 0
                        ? null
                        : () {
                            m.change((x) {
                              final t = x.fx.removeAt(index);
                              x.fx.insert(index - 1, t);
                            }, instant: true);
                            Navigator.pop(ctx);
                          },
                  ),
                  IconButton(
                    tooltip: tr('Smazat'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      m.change((x) => x.fx.removeAt(index), instant: true);
                      Navigator.pop(ctx);
                    },
                  ),
                ]),
                const SectionLabel('Kde použít'),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.crop_free), label: Text('Celý obraz')),
                    ButtonSegment(value: true, icon: Icon(Icons.brush), label: Text('Jen část')),
                  ],
                  selected: {it.mask.active},
                  onSelectionChanged: (v) {
                    if (v.first) {
                      editMask(ctx, m, fxIndex: index);
                    } else {
                      m.change((x) => x.fx[index].mask = Mask(), instant: true);
                    }
                  },
                ),
                if (it.mask.active)
                  Row(children: [
                    Expanded(
                      child: Text(tr('Maska: {0}', [it.mask.summary]),
                          style: TextStyle(fontSize: 12, color: St.t54)),
                    ),
                    TextButton(
                      onPressed: () => editMask(ctx, m, fxIndex: index),
                      child: const Text('Upravit masku'),
                    ),
                  ]),
                const SectionLabel('Viditelnost'),
                LSlider('Viditelnost', it.opacity, 0, 1, (v) => m.change((x) => x.fx[index].opacity = v)),
                if (it.id == 'date') ...[
                  const SectionLabel('Datum'),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.today, size: 18),
                      label: const Text('Dnes'),
                      onPressed: () {
                        final d = DateTime.now();
                        m.change((x) => x.fx[index].params
                          ..['day'] = d.day.toDouble()
                          ..['month'] = d.month.toDouble()
                          ..['year'] = d.year.toDouble(), instant: true);
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Datum pořízení'),
                      onPressed: m.captureDate == null
                          ? null
                          : () {
                              final d = m.captureDate!;
                              m.change((x) => x.fx[index].params
                                ..['day'] = d.day.toDouble()
                                ..['month'] = d.month.toDouble()
                                ..['year'] = d.year.toDouble(), instant: true);
                            },
                    ),
                  ]),
                ],
                if (it.id == 'dust' || it.id == 'leak' || it.id == 'border')
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.casino_outlined, size: 18),
                      label: const Text('Náhodně'),
                      onPressed: () {
                        final r = DateTime.now().microsecondsSinceEpoch;
                        m.change((x) {
                          final pp = x.fx[index].params;
                          if (x.fx[index].id == 'dust') pp['variant'] = (r % 10).toDouble();
                          if (x.fx[index].id == 'leak') pp['position'] = (r % 1000) / 1000;
                          if (x.fx[index].id == 'border') pp['shape'] = (r % 100) / 100;
                        }, instant: true);
                      },
                    ),
                  ),
                const SectionLabel('Pohyb'),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.photo_outlined), label: Text('Stojí (fotka)')),
                    ButtonSegment(value: true, icon: Icon(Icons.motion_photos_on_outlined), label: Text('Hýbe se')),
                  ],
                  selected: {it.moves(m.isVideo)},
                  onSelectionChanged: (v) => m.change((x) => x.fx[index]
                    ..move = v.first
                    ..moveSet = true, instant: true),
                ),
                Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(m.isVideo
                          ? 'U videa se efekty hýbou samy. Stojící efekt vypadá v každém snímku stejně.'
                          : 'Stojící efekt vypadá v GIFu i videu pořád stejně, jako na fotce. Pohyblivý se mění snímek po snímku.',
                      style: TextStyle(fontSize: 11, color: St.t38)),
                ),
                const SectionLabel('Nastavení'),
                Text('Vlnka u parametru zapne modulátor: hodnota se v animaci sama mění.',
                    style: TextStyle(fontSize: 11, color: St.t38)),
                for (final s in def.params)
                  if (s.key != 'dir') _ParamRow(m: m, index: index, spec: s),
                for (final s in def.params)
                  if (s.key == 'dir') ...[
                    const SectionLabel('Otočení efektu'),
                    _DirRow(m: m, index: index),
                    _ParamRow(m: m, index: index, spec: s),
                  ],
              ],
            ),
        );
      },
    ),
  );
}

class AnimTab extends StatelessWidget {
  final EditorModel m;
  const AnimTab(this.m, {super.key});

  static const _notes = [
    'Statický obraz',
    'Šum ditheru se mění, filmový vzhled',
    'Jas rytmicky pulzuje',
    'Matice ditheru plave',
    'Barvy projdou celým kruhem',
    'Barvy se posouvají po paletě',
    'Hladina se vlní a láme světlo',
    'Dopadající kapky dělají kruhy',
    'Obraz teče jako proud vody',
    'Pixely pomalu stékají podle obsahu fotky',
  ];

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => m.ensureAnimThumbs());
    final p = m.p;
    final frames = m.animThumbs;
    final favOnly = m.favOnly.contains('anim');
    return ListView(
      key: const PageStorageKey('animace'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: [
        Text(
            byInput('Klepnutím vybereš a otevřeš nastavení. Přehrát a pauza je vpravo dole v obrázku.',
                'Kliknutím vybereš a vpravo otevřeš nastavení. Přehrát a pauza je mezerník.'),
            style: TextStyle(fontSize: 12, color: St.t54)),
        FavFilter(favOnly: favOnly, onChanged: (v) => m.setFavOnly('anim', v)),
        const SectionLabel('Animace'),
        for (var i = 0; i < kAnimModes.length; i++)
          if (!favOnly || m.isFav('anim:$i'))
            ThumbRow(
              favorite: m.isFav('anim:$i'),
              onFavorite: () => m.toggleFav('anim:$i'),
              name: kAnimModes[i],
              note: i < _notes.length ? _notes[i] : null,
              thumb: null,
              preview: AnimatedThumb(frames != null && i < frames.length ? frames[i] : null),
              selected: p.anim == i,
              onTap: () {
                if (p.anim != i) m.change((x) => x.anim = i, instant: true);
                if (i != 0) showAnimSheet(context, m);
              },
            ),
      ],
    );
  }
}

/// Nastaveni animace, zavira se tazenim dolu. U Stekani jdou nastavit jednotlive plochy.
Future<void> showAnimSheet(BuildContext context, EditorModel m) {
  return showSheet<void>(
    context,
    initial: 0.4, min: 0.2, max: 0.8, dock: true,barrier: Colors.black12,
    builder: (ctx, controller) => ListenableBuilder(
        listenable: m,
        builder: (ctx, _) {
          final p = m.p;
          return ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(kAnimModes[p.anim], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              LSlider('Množství', p.animAmount, 0, 1, (v) => m.change((x) => x.animAmount = v)),
              if (p.anim == 9) ...[
                const SectionLabel('Jak teče která část'),
                Text(
                  'Aplikace pozná hladké teplé plochy (pleť), tmavé a detailní plochy (vlasy) '
                  'a zbytek (třeba oblečení). Každé nastavíš zvlášť.',
                  style: TextStyle(fontSize: 12, color: St.t54),
                ),
                LSlider('Pleť, rychlost', p.meltSlow, 0, 1, (v) => m.change((x) => x.meltSlow = v)),
                LSlider('Vlasy, rychlost', p.meltFast, 0, 1, (v) => m.change((x) => x.meltFast = v)),
                LSlider('Vlasy, vlnění', p.meltWave, 0, 1, (v) => m.change((x) => x.meltWave = v)),
                LSlider('Ostatní, bzučení', p.meltBuzz, 0, 1, (v) => m.change((x) => x.meltBuzz = v)),
              ],
            ],
          );
        },
      ),
  );
}

class PresetTab extends StatelessWidget {
  final EditorModel m;
  const PresetTab(this.m, {super.key});

  Future<void> _save(BuildContext context) async {
    final ctl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Uložit preset'),
        content: TextField(
            controller: ctl, autofocus: true, decoration: InputDecoration(hintText: tr('Název'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Zrušit')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('Uložit')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) await m.savePreset(name);
  }

  Params _keepGeometry(Params n) {
    // preset mění vzhled, ne výřez ani otočení
    n.rot = m.p.rot;
    n.flipH = m.p.flipH;
    n.flipV = m.p.flipV;
    n.aspect = m.p.aspect;
    n.zoom = m.p.zoom;
    n.panX = m.p.panX;
    n.panY = m.p.panY;
    if (n.anim == 0) {
      n.anim = m.p.anim;
      n.animAmount = m.p.animAmount;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
      children: [
        if (m.p.tool == 0) ...[
          const SectionLabel('Vestavěné'),
          Wrap(spacing: 8, runSpacing: 0, children: [
            for (final pr in kPresets)
              ActionChip(label: Text(pr.name), onPressed: () => m.setParams(_keepGeometry(pr.build()))),
          ]),
        ],
        SectionLabel(m.p.tool == 0 ? 'Moje' : 'Moje úpravy'),
        if (!m.userPresets.any((u) => u.params.tool == m.p.tool))
          Text(
              byInput('Zatím nic. Ulož si aktuální úpravu a použiješ ji jedním klepnutím na další fotku.',
                  'Zatím nic. Ulož si aktuální úpravu a použiješ ji jedním kliknutím na další fotku.'),
              style: TextStyle(fontSize: 12, color: St.t54)),
        Wrap(spacing: 8, runSpacing: 0, children: [
          for (final u in m.userPresets)
            if (u.params.tool == m.p.tool)
              InputChip(
                label: Text(u.name),
                onPressed: () => m.setParams(_keepGeometry(u.params.clone()..scene = m.p.scene)),
                onDeleted: () => m.deletePreset(u),
              ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton.icon(
            onPressed: () => _save(context),
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: const Text('Uložit aktuální'),
          ),
          OutlinedButton.icon(
            onPressed: m.hasLastEdit ? m.useLastEdit : null,
            icon: const Icon(Icons.history, size: 18),
            label: const Text('Použít poslední úpravu'),
          ),
        ]),
        const SectionLabel('Sdílení úpravy'),
        Text('Kód úpravy pošli komukoliv. Kdo ho vloží, dostane stejné nastavení na svou fotku.',
            style: TextStyle(fontSize: 12, color: St.t54)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: m.exportCode()));
              if (context.mounted) showToast(context, 'Kód úpravy je ve schránce');
            },
            icon: const Icon(Icons.link, size: 18),
            label: const Text('Kopírovat kód'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await Clipboard.getData(Clipboard.kTextPlain);
              final err = m.importCode(d?.text ?? '');
              if (context.mounted) showToast(context, err ?? 'Úprava je vložená');
            },
            icon: const Icon(Icons.content_paste, size: 18),
            label: const Text('Vložit kód'),
          ),
        ]),
      ],
    );
  }
}

/// Parametr efektu s volitelnym modulatorem (inspirace: modulatory v MOSH).
class _ParamRow extends StatelessWidget {
  final EditorModel m;
  final int index;
  final ParamSpec spec;
  const _ParamRow({required this.m, required this.index, required this.spec});

  @override
  Widget build(BuildContext context) {
    final it = m.p.fx[index];
    final mod = it.mods[spec.key];
    final s = spec;
    final span = s.max - s.min;
    final value = it.params[s.key] ?? s.def;
    // volba ano/ne je prepinac, vyber z pojmenovanych moznosti jsou tlacitka
    if (mod == null && s.isToggle) {
      void flip() => m.change((x) => x.fx[index].params[s.key] = value >= 0.5 ? 0 : 1, instant: true);
      return InkWell(
        onTap: flip,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(s.label, style: const TextStyle(fontSize: 13))),
            Switch(value: value >= 0.5, onChanged: (_) => flip()),
          ]),
        ),
      );
    }
    final names = paramNames(it.id, s.key);
    if (mod == null && names != null) {
      final cur = clampInt(value.round(), 0, names.length - 1);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.label, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var i = 0; i < names.length; i++)
              PixelToggle(
                label: names[i],
                selected: i == cur,
                onTap: () => m.change((x) => x.fx[index].params[s.key] = i.toDouble(), instant: true),
              ),
          ]),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Opacity(
            opacity: mod == null ? 1 : 0.4,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LSlider(s.label, it.params[s.key] ?? s.def, s.min, s.max,
                  (v) => m.change((x) => x.fx[index].params[s.key] = v),
                  divisions: s.divisions, decimals: span > 20 ? 0 : 2),
            ]),
          ),
        ),
        IconButton(
          tooltip: tr(mod == null ? 'Zapnout modulátor' : 'Vypnout modulátor'),
          icon: Icon(Icons.waves, color: mod == null ? St.t38 : St.accent),
          onPressed: () => m.change((x) {
            final f = x.fx[index];
            if (f.mods.remove(s.key) == null) {
              f.mods[s.key] = Mod(min: s.min + span * 0.1, max: s.min + span * 0.7);
            }
          }, instant: true),
        ),
      ]),
      if (mod != null)
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var t = 0; t < kModTypes.length; t++)
                PixelToggle(
                  label: kModTypes[t],
                  selected: mod.type == t,
                  onTap: () => m.change((x) => x.fx[index].mods[s.key]!.type = t, instant: true),
                ),
            ]),
            RangeSlider(
              values: RangeValues(
                mod.min.clamp(s.min, s.max).toDouble(),
                mod.max.clamp(mod.min.clamp(s.min, s.max).toDouble(), s.max).toDouble(),
              ),
              min: s.min,
              max: s.max,
              onChanged: (v) => m.change((x) {
                x.fx[index].mods[s.key]!
                  ..min = v.start
                  ..max = v.end;
              }),
            ),
            Row(children: [
              Text('Rychlost', style: TextStyle(fontSize: 12, color: St.t54)),
              const SizedBox(width: 8),
              for (final sp in [1, 2, 3, 4]) ...[
                PixelToggle(
                  label: '$sp×',
                  selected: mod.speed == sp,
                  onTap: () => m.change((x) => x.fx[index].mods[s.key]!.speed = sp, instant: true),
                ),
                const SizedBox(width: 4),
              ],
            ]),
          ]),
        ),
    ]);
  }
}

/// Otoceni celeho efektu: kolecko na libovolny uhel a sipky na osm smeru.
class _DirRow extends StatelessWidget {
  final EditorModel m;
  final int index;
  const _DirRow({required this.m, required this.index});

  static const _icons = [
    Icons.arrow_forward, Icons.south_east, Icons.arrow_downward, Icons.south_west, //
    Icons.arrow_back, Icons.north_west, Icons.arrow_upward, Icons.north_east,
  ];
  static const _names = [
    'Zleva doprava', 'Šikmo dolů doprava', 'Shora dolů', 'Šikmo dolů doleva', //
    'Zprava doleva', 'Šikmo nahoru doleva', 'Zdola nahoru', 'Šikmo nahoru doprava',
  ];

  void _set(double v, {bool instant = false}) => m.change((x) {
        final f = x.fx[index];
        f.params['dir'] = v;
        f.mods.remove('dir');
      }, instant: instant);

  @override
  Widget build(BuildContext context) {
    final v = (m.p.fx[index].params['dir'] ?? 0) % 360;
    void turn(Offset p) {
      final d = p - const Offset(36, 36);
      if (d.distance < 4) return;
      var a = (atan2(d.dy, d.dx) * 180 / pi + 360) % 360;
      final near = (a / 45).round() * 45.0;
      if ((a - near).abs() < 4) a = near % 360; // prichyceni k osmi smerum
      _set(a.roundToDouble());
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Semantics(
          label: tr('Otočení efektu'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // chytne hned pri dotyku, aby seznam pod prstem neujel
            onPanDown: (d) => turn(d.localPosition),
            onPanUpdate: (d) => turn(d.localPosition),
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: CustomPaint(size: const Size(72, 72), painter: _DirPainter(v)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 4 * 36 + 3 * 4,
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < 8; i++)
              Tooltip(
                message: tr(_names[i]),
                child: InkWell(
                  onTap: () => _set(i * 45.0, instant: true),
                  child: Container(
                    width: 36,
                    height: 34,
                    decoration: BoxDecoration(
                      color: (v - i * 45).abs() < 0.5 ? St.accent : St.card,
                      borderRadius: BorderRadius.circular(St.chipRadius > 0 ? 8 : 0),
                      border: Border.all(color: (v - i * 45).abs() < 0.5 ? St.accent : St.t24),
                    ),
                    child: Icon(_icons[i], size: 18, color: (v - i * 45).abs() < 0.5 ? St.onAccent : St.text),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _DirPainter extends CustomPainter {
  final double deg;
  _DirPainter(this.deg);

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final r = s.width / 2 - 3;
    c.drawCircle(o, r, Paint()..color = St.card);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = St.t24;
    c.drawCircle(o, r, line);
    for (var i = 0; i < 8; i++) {
      final a = i * pi / 4;
      c.drawLine(o + Offset(cos(a), sin(a)) * (r - 5), o + Offset(cos(a), sin(a)) * r, line);
    }
    final a = deg * pi / 180;
    final tip = o + Offset(cos(a), sin(a)) * (r - 9);
    final p = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = St.light ? St.text : St.accent;
    c.drawLine(o - Offset(cos(a), sin(a)) * (r - 14), tip, p);
    for (final b in [a + 2.5, a - 2.5]) {
      c.drawLine(tip, tip + Offset(cos(b), sin(b)) * 10, p);
    }
  }

  @override
  bool shouldRepaint(_DirPainter o) => true;
}
