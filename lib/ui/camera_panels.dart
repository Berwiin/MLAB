part of 'camera_page.dart';

const _tabNames = ['VZHLED', 'EFEKTY', 'OVERLAY', 'BODY', 'MŘÍŽKA'];

/// Prepinac v hranatem ramecku jako na uvodni obrazovce.
class _Box extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final Color color;
  final IconData? icon;
  const _Box(this.label, this.on, this.onTap, {this.color = kAccent, this.icon});

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null ? Colors.white24 : (on ? Colors.black : Colors.white);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: on ? color : const Color(0xFF161616),
          border: Border.all(color: on ? color : Colors.white24, width: 1.2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) Icon(icon, size: 17, color: fg),
          if (icon != null && label.isNotEmpty) const SizedBox(width: 6),
          if (label.isNotEmpty)
            Text(label, maxLines: 1, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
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
        _ => _gridPanel(),
      };

  Widget _row(List<Widget> items, {Key? key}) => SizedBox(
        height: 42,
        child: ListView.separated(
          key: key,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) => items[i],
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
      _row([
        _Box('BEZ', t < 0, () => edit(() => setup.tool = -1), color: Colors.white),
        for (var i = 0; i < kTools.length; i++)
          _Box(kTools[i].name, t == i, () => edit(() {
                if (setup.tool != i) setup.look = i == 0 ? 3 : 0;
                setup.tool = i;
              }), color: kTools[i].accent),
      ]),
      if (names.isEmpty)
        _hint('Vyber laboratoř a filtr. Uvidíš ho rovnou v obraze a fotka se s ním uloží v plném rozlišení.')
      else
        _row(key: ValueKey('looks_$t'), [
          for (var i = 0; i < names.length; i++)
            _Box(names[i], setup.look == i, () => edit(() => setup.look = i), color: kTools[t].accent),
        ]),
      if (t >= 0)
        _row([
          _Box('Uložit i originál', setup.original, () => edit(() => setup.original = !setup.original), icon: Icons.file_copy_outlined),
        ]),
    ]);
  }

  Widget _fxPanel() {
    final it = setup.fx[slot];
    final d = it == null ? null : fxById(it.id);
    final style = d == null ? null : styleParam(d);
    final force = d == null ? null : mainParam(d);
    return Column(children: [
      _row([
        for (var i = 0; i < 3; i++)
          _Box(setup.fx[i] == null ? '${i + 1}  +' : '${i + 1}  ${tr(fxById(setup.fx[i]!.id).name)}', slot == i,
              () => edit(() => slot = i)),
        _Box('MIX', false, mix, icon: Icons.casino_outlined),
        _Box('AUTO', auto, () => setAuto(!auto), icon: Icons.autorenew_rounded),
        if (setup.fx.any((e) => e != null))
          _Box('VYPNOUT VŠE', false, () => edit(() {
                setAuto(false);
                setup.fx = [null, null, null];
              })),
      ]),
      _row(key: const ValueKey('fxlist'), [
        _Box('BEZ', it == null, () => setFx(slot, null), color: Colors.white),
        for (final id in kCameraFx) _Box(fxById(id).name, it?.id == id, () => setFx(slot, id)),
      ]),
      if (it == null || d == null)
        _hint('Až tři efekty přes sebe. Tahem do strany v obraze je měníš jako kolečkem na PowerPlay.')
      else
        SizedBox(
          height: 44,
          child: Row(children: [
            const SizedBox(width: 12),
            if (style != null) ...[
              _Box(paramNames(d.id, style.key)![(it.params[style.key] ?? style.def).round()], false, () => edit(() {
                    final v = (it.params[style.key] ?? style.def).round() + 1;
                    it.params[style.key] = v > style.max ? style.min : v.toDouble();
                  }), icon: Icons.style_outlined),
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
    final has = view.ghost != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _row([
        _Box('Z galerie', false, pickGhost, icon: Icons.photo_library_outlined),
        _Box('Poslední fotka', false,
            shots.isEmpty ? null : () async => setGhost(await File(shots.last.original).readAsBytes()),
            icon: Icons.history_rounded),
        if (has) ...[
          _Box('Otočit', false, () => edit(() => setup.ghostRot = (setup.ghostRot + 1) % 4), icon: Icons.rotate_90_degrees_cw_outlined),
          _Box('Odebrat', false, clearGhost, icon: Icons.close_rounded),
        ],
      ]),
      if (has)
        SizedBox(
          height: 42,
          child: Row(children: [
            const SizedBox(width: 14),
            const Text('Průhlednost', style: TextStyle(color: Colors.white70, fontSize: 13)),
            Expanded(child: _Slide(setup.ghostOpacity, 0, 1, (v) => edit(() => setup.ghostOpacity = v))),
            SizedBox(
                width: 46,
                child: Text('${(setup.ghostOpacity * 100).round()} %',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))),
          ]),
        )
      else
        _hint('Vyber fotku, třeba roh střechy. Zůstane průhledně v obraze a další fotku podle ní přesně srovnáš.'),
      _row([
        if (has) ...[
          _Box('Hýbat fotkou', setup.ghostMove, () => edit(() => setup.ghostMove = !setup.ghostMove), icon: Icons.open_with_rounded),
          if (ghostMoved) _Box('Vrátit na místo', false, resetGhost, icon: Icons.filter_center_focus_rounded),
        ],
        _Box('Rozdíl', setup.ghostDiff, has ? () => edit(() => setup.ghostDiff = !setup.ghostDiff) : null, icon: Icons.contrast_rounded),
        _Box('Vždy poslední fotka', setup.ghostFollow, () => edit(() => setup.ghostFollow = !setup.ghostFollow),
            icon: Icons.burst_mode_outlined),
        if (has && setup.ghostMove) ...[
          _Box('', false, () => tuneGhost(x: -0.002), icon: Icons.arrow_back_rounded),
          _Box('', false, () => tuneGhost(y: -0.0015), icon: Icons.arrow_upward_rounded),
          _Box('', false, () => tuneGhost(y: 0.0015), icon: Icons.arrow_downward_rounded),
          _Box('', false, () => tuneGhost(x: 0.002), icon: Icons.arrow_forward_rounded),
          _Box('', false, () => tuneGhost(zoom: 1 / 1.01), icon: Icons.remove_rounded),
          _Box('', false, () => tuneGhost(zoom: 1.01), icon: Icons.add_rounded),
          _Box('', false, () => tuneGhost(turn: -pi / 720), icon: Icons.rotate_left_rounded),
          _Box('', false, () => tuneGhost(turn: pi / 720), icon: Icons.rotate_right_rounded),
        ],
      ]),
    ]);
  }

  Widget _pointPanel() {
    final dots = setup.dotMode;
    final sel = dots ? view.dotSel : view.selected;
    Widget arrow(IconData i, double x, double y) => _Box('', false, sel < 0 ? null : () => nudge(x, y), icon: i);
    final arrows = [
      arrow(Icons.arrow_back_rounded, -0.0015, 0),
      arrow(Icons.arrow_upward_rounded, 0, -0.0011),
      arrow(Icons.arrow_downward_rounded, 0, 0.0011),
      arrow(Icons.arrow_forward_rounded, 0.0015, 0),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _row([
        _Box('Kříže', !dots, () => edit(() => setup.dotMode = false), icon: Icons.add_circle_outline_rounded),
        _Box('Kuličky', dots, () => edit(() => setup.dotMode = true), icon: Icons.scatter_plot_outlined),
        if (dots)
          for (var i = 0; i < kDotColors.length; i++)
            Semantics(
              button: true,
              selected: setup.dotColor == i,
              label: tr('Barva {0}', [i + 1]),
              child: GestureDetector(
                key: ValueKey('dot_$i'),
                behavior: HitTestBehavior.opaque,
                // s vybranou kulickou prebarvi ji, jinak plati pro dalsi
                onTap: () => edit(() {
                  setup.dotColor = i;
                  if (sel >= 0) {
                    setup.dots = [
                      for (var k = 0; k < setup.dots.length; k++) k == sel ? Dot(setup.dots[k].at, i) : setup.dots[k],
                    ];
                  }
                }),
                child: Container(
                  width: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      border: Border.all(color: setup.dotColor == i ? Colors.white : Colors.white24, width: setup.dotColor == i ? 2 : 1.2)),
                  child: CircleAvatar(radius: 6, backgroundColor: kDotColors[i]),
                ),
              ),
            ),
      ]),
      if (dots)
        _row([
          _Box('Spojovat', setup.dotLink, () => edit(() => setup.dotLink = !setup.dotLink), icon: Icons.timeline_rounded),
          _Box('Zpět', false, canUndoDots ? undoDots : null, icon: Icons.undo_rounded),
          _Box('Smazat kuličku', false, sel < 0 ? null : () => removeDot(sel)),
          _Box('Smazat všechny', false, setup.dots.isEmpty ? null : () => removeDot()),
          ...arrows,
        ])
      else
        _row([
          ...arrows,
          _Box('Smazat bod', false, sel < 0 ? null : () => removePoint(sel)),
          _Box('Smazat všechny', false, setup.points.isEmpty ? null : () => removePoint()),
        ]),
      if (!dots)
        _hint('Klepnutím do obrazu přidáš bod, tahem ho posuneš. Body zůstanou i pro další fotku.')
      else if (!setup.dotLink)
        _hint('Klepáním přidáváš kuličky, tahem prstu obtáhneš celý tvar. Každá barva je vlastní obrys.')
      else
        SizedBox(
          height: 42,
          child: Row(children: [
            const SizedBox(width: 14),
            const Text('Dosah spojení', style: TextStyle(color: Colors.white70, fontSize: 13)),
            Expanded(child: _Slide(setup.dotReach, 0.04, 0.9, (v) => edit(() => setup.dotReach = v))),
            SizedBox(
                width: 46,
                child: Text('${(setup.dotReach * 100).round()} %',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))),
          ]),
        ),
    ]);
  }

  Widget _gridPanel() => Column(children: [
        SizedBox(
          height: 86,
          child: ListView.separated(
            key: const ValueKey('grids'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: kGridNames.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => edit(() => setup.grid = i),
              child: SizedBox(
                width: 62,
                child: Column(children: [
                  Container(
                    width: 48,
                    height: 64,
                    decoration: BoxDecoration(border: Border.all(color: setup.grid == i ? kAccent : Colors.white24, width: setup.grid == i ? 2 : 1)),
                    child: CustomPaint(
                        painter: CameraPainter(
                            CameraView()
                              ..grid = i
                              ..gridTurn = setup.gridTurn,
                            kAccent)),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 14,
                    child: FittedBox(
                      child: Text(kGridNames[i],
                          style: TextStyle(color: setup.grid == i ? kAccent : Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
        _row([
          _Box('Vodováha', setup.level, () => edit(() => setup.level = !setup.level), icon: Icons.straighten_rounded),
          _Box('Histogram', setup.histogram, () => edit(() => setup.histogram = !setup.histogram), icon: Icons.equalizer_rounded),
          _Box('Otočit mřížku', false,
              gridTurns(setup.grid) ? () => edit(() => setup.gridTurn = (setup.gridTurn + 1) % 4) : null,
              icon: Icons.rotate_90_degrees_cw_outlined),
        ]),
      ]);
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
