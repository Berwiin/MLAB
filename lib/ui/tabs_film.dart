import 'package:flutter/material.dart' hide Text;

import 'desk.dart';
import 'lang.dart';
import '../engine/edits.dart';
import '../engine/looks.dart';
import 'grade_ui.dart';
import 'model.dart';
import 'pixel_ui.dart';
import 'style.dart';
import 'thumb_picker.dart';
import 'widgets.dart';

/// Filtry: filmove vzhledy (GRAIN a FILM) nebo infracervene (INFRA).
/// Vlevo nazev, vpravo nahled na vlastni fotce, stejne jako u efektu.
class LookTab extends StatelessWidget {
  final EditorModel m;
  const LookTab(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    final looks = looksFor(p.tool);
    final thumbs = m.lookThumbs;
    final favOnly = m.favOnly.contains('look');
    final cats = <String>[];
    for (final l in looks) {
      if (!cats.contains(l.cat)) cats.add(l.cat);
    }
    String key(int i) => 'look:${p.tool}:$i';
    return Column(children: [
      // sila filtru: pevne nahore, seznam pod ni neposkakuje
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: LSlider('Síla filtru', p.lookAmount, 0, 1,
            p.look < 0 ? (_) {} : (v) => m.change((x) => x.lookAmount = v)),
      ),
      // varianty filtru jako ve filmovych aplikacich: vybledly, teply, v2
      SizedBox(
        height: 36,
        child: HList(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            for (var v = 0; v < kLookVariants.length; v++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PixelToggle(
                  label: kLookVariants[v],
                  selected: p.lookVar == v,
                  onTap: () => m.change((x) => x.lookVar = v, instant: true),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          key: PageStorageKey('filtry_${p.tool}'),
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
          children: [
            FavFilter(favOnly: favOnly, onChanged: (v) => m.setFavOnly('look', v)),
            if (!favOnly)
              ThumbRow(
                name: 'Bez filtru',
                note: 'Původní barvy fotky',
                thumb: null,
                preview: Container(
                  color: St.card2,
                  alignment: Alignment.center,
                  child: Icon(Icons.block, color: St.t38),
                ),
                selected: p.look < 0,
                onTap: () => m.change((x) => x.look = -1, instant: true),
              ),
            if (favOnly && !List.generate(looks.length, key).any(m.isFav))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text('Zatím žádné oblíbené. Přidáš je hvězdičkou vlevo od názvu.',
                    style: TextStyle(fontSize: 12, color: St.t54)),
              ),
            for (final c in cats)
              if (!favOnly || List.generate(looks.length, (i) => i).any((i) => looks[i].cat == c && m.isFav(key(i)))) ...[
                SectionLabel(c),
                for (var i = 0; i < looks.length; i++)
                  if (looks[i].cat == c && (!favOnly || m.isFav(key(i))))
                    ThumbRow(
                      favorite: m.isFav(key(i)),
                      onFavorite: () => m.toggleFav(key(i)),
                      name: looks[i].name,
                      thumb: (thumbs != null && i < thumbs.length) ? thumbs[i] : null,
                      selected: p.look == i,
                      onTap: () => m.change((x) {
                        x.look = i;
                        if (x.lookAmount < 0.05) x.lookAmount = 1;
                      }, instant: true),
                    ),
              ],
          ],
        ),
      ),
    ]);
  }
}

/// Upravy pro filmove nastroje: svetlo, barva a vybledle cerne.
class FilmAdjustTab extends StatelessWidget {
  final EditorModel m;
  const FilmAdjustTab(this.m, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = m.p;
    return ListView(
      key: const PageStorageKey('upravy_film'),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      children: [
        const SectionLabel('Světlo'),
        LSlider('Expozice', p.exposure, -2, 2, (v) => m.change((x) => x.exposure = v)),
        LSlider('Kontrast', p.contrast, -1, 1, (v) => m.change((x) => x.contrast = v)),
        LSlider('Jas', p.brightness, -1, 1, (v) => m.change((x) => x.brightness = v)),
        LSlider('Stíny', p.shadows, -1, 1, (v) => m.change((x) => x.shadows = v)),
        LSlider('Světla', p.highlights, -1, 1, (v) => m.change((x) => x.highlights = v)),
        LSlider('Vybledlé', p.fade, 0, 1, (v) => m.change((x) => x.fade = v)),
        const SectionLabel('Barva'),
        LSlider('Teplota', p.temp, -1, 1, (v) => m.change((x) => x.temp = v)),
        LSlider('Odstín', p.tint, -1, 1, (v) => m.change((x) => x.tint = v)),
        LSlider('Sytost', p.saturation, 0, 2, (v) => m.change((x) => x.saturation = v)),
        LSlider('Živost', p.vibrance, -1, 1, (v) => m.change((x) => x.vibrance = v)),
        const SectionLabel('Detail'),
        LSlider('Ostrost', p.sharpen, 0, 1, (v) => m.change((x) => x.sharpen = v)),
        LSlider('Rozmazání', p.blur, 0, 1, (v) => m.change((x) => x.blur = v)),
        GradeSection(m),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Zrno, bloom, halace, vinětace, čistota a další najdeš v Efektech.',
              style: TextStyle(fontSize: 12, color: St.t54)),
        ),
      ],
    );
  }
}


/// Hotove upravy pro GRAIN (jako Edits v Labbetu): hledani podle nazvu a nalady, kategorie a oblibene.
class EditsTab extends StatefulWidget {
  final EditorModel m;
  const EditsTab(this.m, {super.key});

  @override
  State<EditsTab> createState() => _EditsTabState();
}

class _EditsTabState extends State<EditsTab> {
  String q = '';
  String cat = '';
  String tag = '';
  int? applied;

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    WidgetsBinding.instance.addPostFrameCallback((_) => m.ensureEditThumbs());
    final thumbs = m.editThumbs;
    final favOnly = m.favOnly.contains('edit');
    final cats = <String>[];
    for (final e in kGrainEdits) {
      if (!cats.contains(e.cat)) cats.add(e.cat);
    }
    final ql = q.trim().toLowerCase();
    final list = <int>[
      for (var i = 0; i < kGrainEdits.length; i++)
        if ((cat.isEmpty || kGrainEdits[i].cat == cat) &&
            (tag.isEmpty || kGrainEdits[i].tags.contains(tag)) &&
            (!favOnly || m.isFav('edit:$i')) &&
            (ql.isEmpty ||
                _editName(i).toLowerCase().contains(ql) ||
                kGrainEdits[i].tags.any((t) => tr(t).toLowerCase().contains(ql))))
          i
    ];
    Widget chip(String label, bool on, VoidCallback tap) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: PixelToggle(label: label, selected: on, onTap: tap),
        );
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          onChanged: (v) => setState(() => q = v),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            hintText: tr('Hledat podle názvu nebo nálady (teplé, zrno, ČB...)'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(St.chipRadius)),
          ),
        ),
      ),
      SizedBox(
        height: 34,
        child: HList(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          chip('Vše', cat.isEmpty, () => setState(() => cat = '')),
          for (final c in cats) chip(c, cat == c, () => setState(() => cat = cat == c ? '' : c)),
        ]),
      ),
      const SizedBox(height: 6),
      SizedBox(
        height: 34,
        child: HList(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          for (final t in kEditTags) chip(t, tag == t, () => setState(() => tag = tag == t ? '' : t)),
        ]),
      ),
      Expanded(
        child: ListView(
          key: const PageStorageKey('edits_grain'),
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 16),
          children: [
            FavFilter(favOnly: favOnly, onChanged: (v) => m.setFavOnly('edit', v)),
            Text(
                tr(byInput('{0} úprav. Klepnutím použiješ, a pak můžeš cokoliv doladit.',
                    '{0} úprav. Kliknutím použiješ, a pak můžeš cokoliv doladit.'), [list.length]),
                style: TextStyle(fontSize: 12, color: St.t54)),
            const SizedBox(height: 6),
            for (final i in list)
              ThumbRow(
                favorite: m.isFav('edit:$i'),
                onFavorite: () => m.toggleFav('edit:$i'),
                name: _editName(i),
                note: kGrainEdits[i].tags.join(' · '),
                thumb: (thumbs != null && i < thumbs.length) ? thumbs[i] : null,
                selected: applied == i,
                onTap: () {
                  setState(() => applied = i);
                  m.applyEdit(kGrainEdits[i]);
                },
              ),
          ],
        ),
      ),
    ]);
  }
}

/// Jmeno hotove upravy v jazyku aplikace, napr. TRND 01 Frame.
String _editName(int i) => '${kGrainLooks[i ~/ kEditTemplates.length].name} ${tr(kEditTemplates[i % kEditTemplates.length])}';
