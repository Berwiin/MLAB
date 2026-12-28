part of 'camera_page.dart';

final _reach0 = (CameraSetup().dotReach, CameraSetup().pointReach); // vychozi dosah

const _tabNames = ['VZHLED', 'EFEKTY', 'OVERLAY', 'BODY', 'MŘÍŽKA', 'NÁKLON'];

/// Prepinac v hranatem ramecku jako na uvodni obrazovce.
class _Box extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final Color color;
  final IconData? icon;
  final double pad;
  final String? tip; // popis tlacitka, ktere ma jen ikonu
  const _Box(this.label, this.on, this.onTap, {this.color = kAccent, this.icon, this.pad = 11, this.tip});

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? Colors.white24 : (on ? Colors.black : Colors.white);
    return Semantics(
      button: true,
      label: tip == null ? null : tr(tip!),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 34,
          padding: EdgeInsets.symmetric(horizontal: pad),
          decoration: BoxDecoration(
            color: on ? color : const Color(0xFF161616),
            border: Border.all(color: on ? color : Colors.white24, width: 1.2),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) Icon(icon, size: 17, color: fg),
              if (icon != null && label.isNotEmpty) const SizedBox(width: 5),
              if (label.isNotEmpty)
                Text(label,
                    maxLines: 1, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.3)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Jedno ze tri mist na efekt. Delsi nazev se rozdeli na dva radky misto zmenseni.
class _Slot extends StatelessWidget {
  final int no;
  final String? name;
  final bool on;
  final VoidCallback onTap;
  const _Slot(this.no, this.name, this.on, this.onTap);

  @override
  Widget build(BuildContext context) {
    final t = name == null ? '$no  +' : '$no  $name';
    final word = t.split(' ').fold(0, (n, w) => max(n, w.length));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: on ? kAccent : const Color(0xFF161616),
          border: Border.all(color: on ? kAccent : Colors.white24, width: 1.2),
        ),
        child: LayoutBuilder(
          builder: (_, c) => Text(t,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: on ? Colors.black : Colors.white,
                  fontSize: t.length * 7.2 <= c.maxWidth ? 12 : min(10.5, c.maxWidth / (word * 0.62)).clamp(7.0, 10.5).toDouble(),
                  height: 1.08,
                  fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

/// Tlacitko s ikonou nad kratkym popiskem, do rady se jich vejde sedm.
class _Cell extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback? onTap;
  const _Cell(this.icon, this.label, this.on, this.onTap);

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? Colors.white24 : (on ? Colors.black : Colors.white);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: on ? kAccent : const Color(0xFF161616),
          border: Border.all(color: on ? kAccent : Colors.white24, width: 1.2),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(height: 2),
          SizedBox(
            height: 13,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Posuvnik bez popisku.
class _Slide extends StatelessWidget {
  final double v, from, to;
  final ValueChanged<double> f;
  const _Slide(this.v, this.from, this.to, this.f);

  @override
  Widget build(BuildContext context) => SliderTheme(
        data: SliderTheme.of(context).copyWith(
            activeTrackColor: kAccent, thumbColor: kAccent, inactiveTrackColor: Colors.white24, trackHeight: 3),
        child: Slider(value: v.clamp(from, to).toDouble(), min: from, max: to, onChanged: f),
      );
}

extension _Panels on CameraPageState {
  Widget _tabs() {
    final marks = [
      setup.tool >= 0,
      setup.fx.any((e) => e != null),
      view.ghost != null,
      setup.points.isNotEmpty || setup.dots.isNotEmpty,
      setup.grid > 0,
      setup.level || setup.tube || setup.bubble || setup.degrees || setup.tiltOn,
    ];
    return SizedBox(
      height: 42,
      child: Row(children: [
        for (var i = 0; i < _tabNames.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => edit(() {
                panel = panel == i ? -1 : i;
                if (panel != 3) view.selected = view.dotSel = -1;
              }),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    child: Text(_tabNames[i],
                        style: TextStyle(
                            color: panel == i ? kAccent : Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1)),
                  ),
                ),
                const SizedBox(height: 5),
                // ctverecek: tahle vec je prave zapnuta
                Container(width: 5, height: 5, color: marks[i] ? kAccent : Colors.transparent),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _panel() => switch (panel) {
        0 => _lookPanel(),
        1 => _fxPanel(),
        2 => _ghostPanel(),
        3 => _pointPanel(),
        4 => _gridPanel(),
        _ => _tiltPanel(),
      };

  bool get _roomy => _ph >= 170;
  double get _rh => _roomy ? 37 : 33; // vyska rady tlacitek
  double get _mh => _roomy ? 41 : 36; // vyska maleho posuvniku

  /// Rada pres celou sirku. Vsechna tlacitka jsou videt, o misto se deli podle vah.
  Widget _bar(List<Widget> items, {List<int>? flex, double? height}) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
        child: SizedBox(
          height: height ?? _rh - 4,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(flex: flex == null ? 1 : flex[i], child: items[i]),
            ],
          ]),
        ),
      );

  /// Maly posuvnik s popiskem nahore, aby byly dva vedle sebe a vsechny naraz.
  /// Kdyz neni na vychozi hodnote, klepnuti na popisek ho vrati.
  Widget _mini(String label, double v, double a, double b, double def, void Function(double) set, {String? value}) {
    final moved = (v - def).abs() > 0.004;
    return SizedBox(
      height: _mh,
      child: Column(children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: moved ? () => edit(() => set(def)) : null,
          child: SizedBox(
            height: 15,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(children: [
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.1)),
                ),
                if (moved) const Icon(Icons.restart_alt_rounded, size: 13, color: Colors.white54),
                const SizedBox(width: 3),
                Text(value ?? '${(v * 100).round()} %',
                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800, height: 1.1)),
              ]),
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
                activeTrackColor: kAccent,
                thumbColor: kAccent,
                inactiveTrackColor: Colors.white24,
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 11)),
            child: Slider(value: v.clamp(a, b).toDouble(), min: a, max: b, onChanged: (x) => edit(() => set(x))),
          ),
        ),
      ]),
    );
  }

  Widget _pair(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(children: [Expanded(child: a), const SizedBox(width: 6), Expanded(child: b)]));

  Widget _slider(String label, double v, double a, double b, void Function(double) set, {String? value}) => SizedBox(
        height: 42,
        child: Row(children: [
          const SizedBox(width: 14),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          Expanded(child: _Slide(v, a, b, (x) => edit(() => set(x)))),
          SizedBox(
              width: 48,
              child: Text(value ?? '${(v * 100).round()} %',
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))),
        ]),
      );

  /// Vyber s nahledem: kazda dlazdice ukazuje, jak vzhled nebo efekt dopadne na stejnem aute.
  Widget _tiles(String key, int tool, List<(String, bool, VoidCallback)> items, Color accent) {
    final h = _ph - _rh - 48;
    final pic = h - 17;
    final w = pic * 1.25;
    final thumbs = _CameraThumbs.of(tool, () {
      if (mounted) edit(() {});
    });
    final strip = ListView.separated(
        key: ValueKey(key),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(6, 2, 12, 2),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final (name, on, tap) = items[i];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: tap,
            child: SizedBox(
              width: w,
              child: Column(children: [
                Container(
                  width: w,
                  height: pic,
                  foregroundDecoration:
                      BoxDecoration(border: Border.all(color: on ? accent : Colors.white24, width: on ? 2.5 : 1)),
                  child: thumbs == null || i >= thumbs.length
                      ? const ColoredBox(color: Color(0xFF161616))
                      : Image.memory(thumbs[i], fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 13,
                  child: FittedBox(
                    child: Text(name,
                        maxLines: 1,
                        style: TextStyle(color: on ? accent : Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
            ),
          );
        },
      );
    return SizedBox(
      height: h + 4,
      child: Row(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 0, 17),
          child: SizedBox(
            key: ValueKey('all_$key'),
            width: 46,
            child: _Cell(Icons.grid_view_rounded, 'Vše', false, () => _showAll(tool, items, accent)),
          ),
        ),
        Expanded(child: strip),
      ]),
    );
  }

  /// Vsechny vzhledy nebo efekty najednou v mrizce.
  Future<void> _showAll(int tool, List<(String, bool, VoidCallback)> items, Color accent) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF0C0C0C),
        shape: const RoundedRectangleBorder(),
        builder: (ctx) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: GridView.builder(
              key: const ValueKey('all_grid'),
              padding: const EdgeInsets.all(10),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 104, mainAxisExtent: 86, crossAxisSpacing: 6, mainAxisSpacing: 6),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final (name, on, tap) = items[i];
                final thumbs = _CameraThumbs.of(tool, () {});
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    tap();
                  },
                  child: Column(children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        foregroundDecoration:
                            BoxDecoration(border: Border.all(color: on ? accent : Colors.white24, width: on ? 2.5 : 1)),
                        child: thumbs == null || i >= thumbs.length
                            ? const ColoredBox(color: Color(0xFF161616))
                            : Image.memory(thumbs[i], fit: BoxFit.cover, gaplessPlayback: true),
                      ),
                    ),
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 15,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(name,
                            maxLines: 1,
                            style: TextStyle(color: on ? accent : Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ]),
                );
              },
            ),
          ),
        ),
      );

  Widget _hint(String t) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.3)),
      );

  Widget _lookPanel() {
    final t = setup.tool;
    final names = t < 0
        ? const <String>[]
        : t == 0
            ? [for (final p in kPalettes) p.name]
            : [for (final l in looksFor(t)) l.name];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _bar([
        _Box('BEZ', t < 0, () => edit(() => setup.tool = -1), color: Colors.white, pad: 3),
        for (var i = 0; i < kTools.length; i++)
          _Box(kTools[i].name, t == i, () => edit(() {
                if (setup.tool != i) setup.look = i == 0 ? 3 : 0;
                setup.tool = i;
              }), color: kTools[i].accent, pad: 3),
        // bez vzhledu je original i vysledek to same
        _Box('Originál', t >= 0 && setup.original, t < 0 ? null : () => edit(() => setup.original = !setup.original),
            icon: Icons.file_copy_outlined, pad: 3, tip: 'Uložit i originál'),
      ], flex: const [4, 4, 4, 4, 4, 6]),
      if (names.isEmpty)
        _hint('Vyber laboratoř a filtr. Uvidíš ho rovnou v obraze a fotka se s ním uloží v plném rozlišení.')
      else
        _tiles('looks_$t', t, [
          for (var i = 0; i < names.length; i++)
            (names[i], setup.look == i, () => edit(() => setup.look = i)),
        ], kTools[t].accent),
      if (t >= 0)
        _slider('Intenzita', setup.lookAmount, 0, 1, (v) => setup.lookAmount = v),
    ]);
  }

  Widget _fxPanel() {
    final it = setup.fx[slot];
    final d = it == null ? null : fxById(it.id);
    final style = d == null ? null : styleParam(d);
    final force = d == null ? null : mainParam(d);
    return Column(children: [
      _bar([
        for (var i = 0; i < 3; i++)
          _Slot(i + 1, setup.fx[i] == null ? null : tr(fxById(setup.fx[i]!.id).name), slot == i, () => edit(() => slot = i)),
        _Box('MIX', false, mix, icon: Icons.casino_outlined, pad: 3),
        _Box('AUTO', auto, () => setAuto(!auto), icon: Icons.autorenew_rounded, pad: 3),
        _Box('', false, setup.fx.every((e) => e == null)
            ? null
            : () => edit(() {
                  setAuto(false);
                  setup.fx = [null, null, null];
                }), icon: Icons.power_settings_new_rounded, pad: 3, tip: 'VYPNOUT VŠE'),
      ], flex: const [6, 6, 6, 5, 5, 3]),
      _tiles('fxlist', -1, [
        ('BEZ', it == null, () => setFx(slot, null)),
        for (final id in kCameraFx) (fxById(id).name, it?.id == id, () => setFx(slot, id)),
      ], kAccent),
      if (it == null || d == null)
        _hint('Až tři efekty přes sebe. Tahem do strany v obraze je měníš jako kolečkem na PowerPlay.')
      else
        SizedBox(
          height: 44,
          child: Row(children: [
            const SizedBox(width: 12),
            if (style != null) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: _Box(paramNames(d.id, style.key)![(it.params[style.key] ?? style.def).round()], false, () => edit(() {
                      final v = (it.params[style.key] ?? style.def).round() + 1;
                      it.params[style.key] = v > style.max ? style.min : v.toDouble();
                    }), icon: Icons.style_outlined),
              ),
            ] else
              const Text('Síla', style: TextStyle(color: Colors.white70, fontSize: 13)),
            Expanded(
              child: force == null
                  ? _Slide(it.opacity, 0.1, 1, (v) => edit(() => it.opacity = v))
                  : _Slide(it.params[force.key] ?? force.def, force.min, force.max,
                      (v) => edit(() => it.params[force.key] = force.divisions == null ? v : v.roundToDouble())),
            ),
            SizedBox(
              width: 30,
              child: Text(
                  '${(1 + 9 * (force == null ? it.opacity : ((it.params[force.key] ?? force.def) - force.min) / (force.max - force.min))).round()}',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
    ]);
  }

  Widget _ghostPanel() {
    final VoidCallback? last = shots.isEmpty ? null : () async =>
        setGhost(await File(shots.last.original).readAsBytes(), pose: shots.last.pose, series: setup.tiltOn && setup.tiltRef != null);
    if (view.ghost == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _bar([
          _Box('Z galerie', false, pickGhost, icon: Icons.photo_library_outlined),
          _Box('Poslední fotka', false, last, icon: Icons.history_rounded),
        ]),
        _hint('Vyber fotku, třeba roh střechy. Zůstane průhledně v obraze a další fotku podle ní přesně srovnáš.'),
      ]);
    }
    String signed(double v) => '${v > 0.004 ? '+' : ''}${(v * 100).round()}';
    Widget fine(IconData i, String tip, VoidCallback f) => _Box('', false, f, icon: i, pad: 2, tip: tip);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _bar([
        _Cell(Icons.photo_library_outlined, 'Galerie', false, pickGhost),
        _Cell(Icons.history_rounded, 'Poslední', false, last),
        _Cell(Icons.open_with_rounded, 'Hýbat', setup.ghostMove, () => edit(() => setup.ghostMove = !setup.ghostMove)),
        _Cell(Icons.filter_center_focus_rounded, 'Vrátit', false, ghostMoved ? resetGhost : null),
        _Cell(Icons.rotate_90_degrees_cw_outlined, 'Otočit', false, () => edit(() => setup.ghostRot = (setup.ghostRot + 1) % 4)),
        _Cell(Icons.contrast_rounded, 'Rozdíl', setup.ghostDiff, () => edit(() => setup.ghostDiff = !setup.ghostDiff)),
        _Cell(Icons.screen_rotation_rounded, 'Úhel', setup.tiltOn, () => setTilt(!setup.tiltOn)),
        _Cell(Icons.close_rounded, 'Odebrat', false, clearGhost),
      ], height: _roomy ? 42 : 38),
      _pair(
        _mini('Průhlednost', setup.ghostOpacity, 0, 1, 0.5, (v) => setup.ghostOpacity = v),
        _mini('Kontrast', setup.ghostContrast, -1, 1, 0, (v) => setup.ghostContrast = v, value: signed(setup.ghostContrast)),
      ),
      _pair(
        _mini('Jas', setup.ghostLight, -1, 1, 0, (v) => setup.ghostLight = v, value: signed(setup.ghostLight)),
        _mini('Hrany', setup.ghostEdges, 0, 1, 0, (v) => setup.ghostEdges = v),
      ),
      if (setup.ghostMove)
        _bar([
          fine(Icons.arrow_back_rounded, 'Doleva', () => tuneGhost(x: -0.002)),
          fine(Icons.arrow_upward_rounded, 'Nahoru', () => tuneGhost(y: -0.0015)),
          fine(Icons.arrow_downward_rounded, 'Dolů', () => tuneGhost(y: 0.0015)),
          fine(Icons.arrow_forward_rounded, 'Doprava', () => tuneGhost(x: 0.002)),
          fine(Icons.remove_rounded, 'Zmenšit', () => tuneGhost(zoom: 1 / 1.01)),
          fine(Icons.add_rounded, 'Zvětšit', () => tuneGhost(zoom: 1.01)),
          fine(Icons.rotate_left_rounded, 'Otočit doleva', () => tuneGhost(turn: -pi / 720)),
          fine(Icons.rotate_right_rounded, 'Otočit doprava', () => tuneGhost(turn: pi / 720)),
        ], height: _roomy ? 34 : 30),
    ]);
  }

  Widget _pointPanel() {
    final dots = setup.dotMode;
    final sel = dots ? view.dotSel : view.selected;
    final list = dots ? setup.dots : setup.points;
    final cur = sel >= 0 && sel < list.length ? list[sel] : null;
    final color = cur?.color ?? (dots ? setup.dotColor : setup.pointColor);
    final size = cur?.size ?? (dots ? setup.dotSize : setup.pointSize);
    final shape = cur?.shape ?? setup.pointShape;
    final link = dots ? setup.dotLink : setup.pointLink;

    // zmena plati pro vybrany bod, jinak pro dalsi pridane
    void change(Dot Function(Dot d) f, VoidCallback next) => edit(() {
          next();
          if (cur == null) return;
          final out = [for (var k = 0; k < list.length; k++) k == sel ? f(list[k]) : list[k]];
          dots ? setup.dots = out : setup.points = out;
        });

    Widget arrow(IconData i, String tip, double x, double y) =>
        _Box('', false, sel < 0 ? null : () => nudge(x, y), icon: i, pad: 2, tip: tip);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _bar([
        _Box('Body', !dots, () => edit(() => setup.dotMode = false), icon: Icons.add_circle_outline_rounded, pad: 3),
        _Box('Kuličky', dots, () => edit(() => setup.dotMode = true), icon: Icons.scatter_plot_outlined, pad: 3),
        for (var i = 0; i < kDotColors.length; i++)
          Semantics(
            button: true,
            selected: color == i,
            label: tr('Barva {0}', [i + 1]),
            child: GestureDetector(
              key: ValueKey('dot_$i'),
              behavior: HitTestBehavior.opaque,
              onTap: () => change((d) => d.copyWith(color: i), () => dots ? setup.dotColor = i : setup.pointColor = i),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    border: Border.all(color: color == i ? Colors.white : Colors.white24, width: color == i ? 2 : 1.2)),
                child: CircleAvatar(radius: 6, backgroundColor: kDotColors[i]),
              ),
            ),
          ),
      ], flex: [5, 5, for (final _ in kDotColors) 2]),
      _bar([
        _Box('Spojovat', link, () => edit(() => dots ? setup.dotLink = !link : setup.pointLink = !link),
            icon: Icons.timeline_rounded, pad: 3),
        if (!dots)
          for (var i = 0; i < kPointShapes.length; i++)
            Semantics(
              button: true,
              selected: shape == i,
              label: tr(kPointShapes[i]),
              child: GestureDetector(
                key: ValueKey('shape_$i'),
                behavior: HitTestBehavior.opaque,
                onTap: () => change((d) => d.copyWith(shape: i), () => setup.pointShape = i),
                child: Container(
                  decoration: BoxDecoration(
                      color: shape == i ? kAccent : const Color(0xFF161616),
                      border: Border.all(color: shape == i ? kAccent : Colors.white24, width: 1.2)),
                  child: CustomPaint(painter: _ShapePainter(i, shape == i ? Colors.black : Colors.white)),
                ),
              ),
            ),
        if (dots) _Box('Zpět', false, canUndoDots ? undoDots : null, icon: Icons.undo_rounded, pad: 3),
      ], flex: dots ? const [1, 1] : [6, for (final _ in kPointShapes) 2]),
      if (list.isEmpty)
        _hint(dots
            ? 'Klepáním přidáváš kuličky, tahem prstu obtáhneš celý tvar. Každá barva je vlastní obrys.'
            : 'Klepnutím do obrazu přidáš bod, tahem ho posuneš. Body zůstanou i pro další fotku.')
      else ...[
        _bar([
          _Box(dots ? 'Smazat kuličku' : 'Smazat bod', false, sel < 0 ? null : () => dots ? removeDot(sel) : removePoint(sel), pad: 3),
          _Box('Smazat všechny', false, () => dots ? removeDot() : removePoint(), pad: 3),
          arrow(Icons.arrow_back_rounded, 'Doleva', -0.0015, 0),
          arrow(Icons.arrow_upward_rounded, 'Nahoru', 0, -0.0011),
          arrow(Icons.arrow_downward_rounded, 'Dolů', 0, 0.0011),
          arrow(Icons.arrow_forward_rounded, 'Doprava', 0.0015, 0),
        ], flex: const [5, 6, 2, 2, 2, 2]),
        _pair(
          _mini('Velikost', size, 0.5, 3, 1,
              (v) => change((d) => d.copyWith(size: v), () => dots ? setup.dotSize = v : setup.pointSize = v)),
          link
              ? _mini('Dosah', dots ? setup.dotReach : setup.pointReach, 0.04, dots ? 0.9 : 1.4, dots ? _reach0.$1 : _reach0.$2,
                  (v) => dots ? setup.dotReach = v : setup.pointReach = v)
              : const SizedBox(),
        ),
      ],
    ]);
  }

  Widget _gridPanel() => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
          child: GridPicker(
            selected: setup.grid,
            turn: setup.gridTurn,
            picture: (_ph - _rh - 4) / 2 - 15.5,
            accent: kAccent,
            text: Colors.white70,
            onPick: (i) => edit(() => setup.grid = i),
          ),
        ),
        _bar([
          _Box('Histogram', setup.histogram, () => edit(() => setup.histogram = !setup.histogram),
              icon: Icons.equalizer_rounded, pad: 3),
          _Box('Otočit mřížku', false,
              gridTurns(setup.grid) ? () => edit(() => setup.gridTurn = (setup.gridTurn + 1) % 4) : null,
              icon: Icons.rotate_90_degrees_cw_outlined, pad: 3),
        ]),
      ]);
}

extension _TiltPanel on CameraPageState {
  Widget _tiltPanel() {
    final on = setup.tiltOn, orbit = setup.tiltOrbit, step = setup.tiltStep.round();
    // 360 stupnu deleno krokem = kolik fotek vyjde na cele kolecko
    final steps = step == 0 ? tr('nehlídat') : '$step° = ${(360 / step).round()}×';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _bar([
        _Cell(Icons.horizontal_rule_rounded, 'Horizont', setup.level, () => edit(() => setup.level = !setup.level)),
        _Cell(Icons.straighten_rounded, 'Vodováha', setup.tube, () => edit(() => setup.tube = !setup.tube)),
        _Cell(Icons.adjust_rounded, 'Bublina', setup.bubble, () => edit(() => setup.bubble = !setup.bubble)),
        _Cell(Icons.pin_outlined, 'Stupně', setup.degrees, () => edit(() => setup.degrees = !setup.degrees)),
        _Cell(Icons.screen_rotation_rounded, 'Hlídat úhel', on, () => setTilt(!on)),
      ], height: _roomy ? 42 : 38),
      if (!on)
        _hint('Hlídat úhel: první fotka určí náklon a u dalších ti terč ukáže, jak telefon natočit, aby byl úhel pořád stejný.')
      else ...[
        _bar([
          _Box('Dokola', orbit, () => edit(() => setup.tiltOrbit = true), icon: Icons.threesixty_rounded, pad: 3),
          _Box('Z místa', !orbit, () => edit(() => setup.tiltOrbit = false), icon: Icons.push_pin_outlined, pad: 3),
          _Box('Fotit samo', orbit && step > 0 && setup.tiltAuto,
              orbit && step > 0 ? () => edit(() => setup.tiltAuto = !setup.tiltAuto) : null,
              icon: Icons.motion_photos_auto_outlined, pad: 3),
        ]),
        _pair(
          _mini('Přesnost', setup.tiltTol, 0.3, 3, 1, (v) => setup.tiltTol = v,
              value: '±${decimals(setup.tiltTol.toStringAsFixed(1))}°'),
          orbit
              ? _mini('Krok', setup.tiltStep, 0, 45, 10, (v) => setup.tiltStep = v.roundToDouble(), value: steps)
              : const SizedBox(),
        ),
        _bar([
          _Box(setup.tiltRef == null ? 'Uložit úhel' : 'Uložit úhel znovu', false, view.pose == null ? null : holdAngle,
              icon: Icons.gps_fixed_rounded, pad: 3),
          _Box('Zapomenout', false, setup.tiltRef == null ? null : () => edit(() => setup.tiltRef = null),
              icon: Icons.restart_alt_rounded, pad: 3),
        ], flex: const [3, 2]),
      ],
    ]);
  }
}

/// Fotky z tohoto foceni: prohlednout, upravit, sdilet, pouzit jako prekryv.
class ShotsPage extends StatefulWidget {
  final List<CameraShot> shots;
  final EditShot? onEdit;
  final Future<void> Function(CameraShot s) onGhost;
  const ShotsPage(this.shots, {super.key, this.onEdit, required this.onGhost});

  @override
  State<ShotsPage> createState() => _ShotsPageState();
}

class _ShotsPageState extends State<ShotsPage> {
  late int at = widget.shots.length - 1;
  late final _pages = PageController(initialPage: at);
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // fotky se jeste muzou vyvolavat
    _poll = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (!widget.shots.any((s) => s.busy)) t.cancel();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.shots[at];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 46,
            child: Row(children: [
              IconButton(
                  tooltip: tr('Zpět do foťáku'),
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white)),
              Expanded(
                child: Text('${at + 1} / ${widget.shots.length}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 48),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: widget.shots.length,
              onPageChanged: (i) => setState(() => at = i),
              itemBuilder: (_, i) {
                final x = widget.shots[i];
                if (x.error != null) {
                  return Center(child: Text(x.error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)));
                }
                if (x.file == null) return const Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAccent));
                return InteractiveViewer(maxScale: 8, child: Image.file(File(x.file!), fit: BoxFit.contain));
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(children: [
              Text(s.busy ? 'Fotka se vyvolává' : 'Uloženo v galerii telefonu',
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                if (widget.onEdit != null)
                  _Box('Upravit v MLAB', true, () async {
                    final bytes = await File(s.original).readAsBytes();
                    await widget.onEdit!(s.tool < 0 ? 3 : s.tool, bytes, s.params);
                  }, icon: Icons.tune_rounded),
                _Box('Použít jako overlay', false, () async {
                  final nav = Navigator.of(context);
                  await widget.onGhost(s);
                  nav.pop(true);
                }, icon: Icons.layers_outlined),
                _Box('Sdílet', false, s.file == null ? null : () async {
                  final size = MediaQuery.of(context).size;
                  await Share.shareXFiles([XFile(s.file!, mimeType: 'image/jpeg')],
                      sharePositionOrigin: Rect.fromLTWH(size.width / 2 - 1, size.height - 80, 2, 2));
                }, icon: Icons.ios_share_rounded),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ShapePainter extends CustomPainter {
  final int shape;
  final Color color;
  _ShapePainter(this.shape, this.color);

  @override
  void paint(Canvas c, Size s) => c.drawPath(
      pointShape(shape, s.center(Offset.zero), shape == 0 ? 7 : 9),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = color);

  @override
  bool shouldRepaint(_ShapePainter old) => old.shape != shape || old.color != color;
}

class _ThumbsJob {
  final Uint8List photo;
  final int tool; // -1 = efekty
  const _ThumbsJob(this.photo, this.tool);
}

List<Uint8List> _renderThumbs(_ThumbsJob j) {
  final f = decodeToFrame(DecodeJob(j.photo, 0));
  Uint8List one(Params p) => encodeJpgFrame(renderFrame(RenderJob(f.rgba, f.w, f.h, p, f.w)), 88);
  if (j.tool < 0) {
    return [
      one(Params(tool: 3, pixelSize: 1)),
      for (final id in kCameraFx) one(Params(tool: 3, pixelSize: 1)..fx = [cameraFx(id)]),
    ];
  }
  // dither s vetsim bodem, aby byl videt i v malem nahledu
  if (j.tool == 0) {
    return [for (var i = 0; i < kPalettes.length; i++) one(Params(tool: 0, pixelSize: 900 / 130)..palette = i)];
  }
  return [for (var i = 0; i < looksFor(j.tool).length; i++) one(Params(tool: j.tool, pixelSize: 1)..look = i)];
}

/// Nahledy vzhledu a efektu na snimku driftujiciho auta. Spocitaji se jednou a zustanou.
class _CameraThumbs {
  static final _done = <int, List<Uint8List>>{};
  static final _busy = <int>{};

  static List<Uint8List>? of(int tool, VoidCallback ready) {
    if (_done[tool] == null && _busy.add(tool)) {
      () async {
        try {
          final b = await rootBundle.load('assets/preview/car.jpg');
          _done[tool] = await compute(_renderThumbs, _ThumbsJob(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes), tool));
        } catch (_) {
        } finally {
          _busy.remove(tool);
        }
        if (_done[tool] != null) ready();
      }();
    }
    return _done[tool];
  }
}
