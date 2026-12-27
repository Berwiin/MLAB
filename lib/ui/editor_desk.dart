// ignore_for_file: invalid_use_of_protected_member
part of 'editor_page.dart';

const _railIcons = {
  'BARVY': Icons.palette_outlined,
  'STYL': Icons.grain,
  'ÚPRAVA': Icons.tune,
  'ÚPRAVY': Icons.tune,
  'OŘEZ': Icons.crop_rotate,
  'EFEKTY': Icons.auto_fix_high,
  'GLITCH': Icons.electric_bolt_outlined,
  'VRSTVY': Icons.layers_outlined,
  'TEXT': Icons.title,
  'ANIMACE': Icons.animation,
  'PRESETY': Icons.bookmark_outline,
  'MOJE': Icons.bookmark_outline,
  'EDITS': Icons.auto_awesome_outlined,
  'FILTRY': Icons.movie_filter_outlined,
  'TEXTURY': Icons.texture,
};

/// Pocitacova podoba editoru: vlevo nastroje a jejich seznam, uprostred obrazek,
/// vpravo nastaveni, dole pres celou sirku casova osa.
extension _DeskEditor on _EditorPageState {
  // ----- akce -----

  Future<void> _openFile() async {
    final path = await pickMediaPath();
    if (path != null && mounted) await _openPath(path);
  }

  Future<void> _openPath(String path) async {
    Inspector.close();
    Inspector.floats.value = const [];
    _resetView();
    await openMediaPath(m, path);
  }

  void _resetView() => setState(() {
        _vs = 1;
        _vo = Offset.zero;
      });

  /// Priblizeni kolem stredu platna (tlacitka a klavesy).
  void _zoomBy(double f) {
    final c = _canvasSize.center(Offset.zero);
    final ns = (_vs * f).clamp(1.0, 8.0).toDouble();
    final q = _toContent(c);
    setState(() {
      _vs = ns;
      _vo = ns <= 1.01 ? Offset.zero : c - q * ns;
    });
  }

  void _deleteSelected() {
    if (m.isVideo && m.selClip >= 0) {
      if (m.clips.length > 1) m.deleteClipAt(m.selClip);
      return;
    }
    final i = m.p.scene.indexWhere((l) => l.id == m.selLayer);
    if (i >= 0) {
      m.change((x) => x.scene.removeAt(i), instant: true);
      m.selectLayer(null);
    }
  }

  void _duplicateLayer() {
    final i = m.p.scene.indexWhere((l) => l.id == m.selLayer);
    if (i < 0) return;
    final c = m.p.scene[i].copyWith(id: m.newLayerId());
    c.x = (c.x + 0.05).clamp(0.0, 1.0).toDouble();
    c.y = (c.y + 0.05).clamp(0.0, 1.0).toDouble();
    m.change((x) => x.scene.insert(i + 1, c), instant: true);
    m.selectLayer(c.id);
  }

  int get _clip => m.selClip >= 0 ? m.selClip : m.clipUnderPlayhead;

  void _split() {
    if (!m.splitAtPlayhead()) showToast(context, 'Playhead je moc blízko střihu');
  }

  Future<void> _pasteCode() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final err = m.importCode(d?.text ?? '');
    if (mounted) showToast(context, err ?? 'Úprava je vložená');
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: m.exportCode()));
    if (mounted) showToast(context, 'Kód úpravy je ve schránce');
  }

  void _toggleDark() {
    m.setGrainDark(!m.grainDark);
    St.apply(1, dark: m.grainDark);
    themeTick.value++;
    setState(() {});
  }

  List<CmdGroup> _commands() {
    final has = m.hasSource;
    final layer = m.p.scene.any((l) => l.id == m.selLayer);
    final clip = m.isVideo && m.selClip >= 0;
    return [
      CmdGroup('Soubor', [
        Cmd('Otevřít fotku nebo video…', _openFile, keys: const [LogicalKeyboardKey.keyO], mod: true),
        Cmd('Výsledek z jiného nástroje…', _fromHistory),
        Cmd('Dávka více fotek…', has ? _pickBatch : null),
        null,
        Cmd('Exportovat…', has ? _openExport : null,
            keys: const [LogicalKeyboardKey.keyE, LogicalKeyboardKey.keyS], mod: true),
        null,
        Cmd('Zavřít a zpět na MLAB', () => Navigator.of(context).maybePop(),
            keys: const [LogicalKeyboardKey.keyW], mod: true),
      ]),
      CmdGroup('Úpravy', [
        Cmd('Zpět', m.canUndo ? m.undo : null, keys: const [LogicalKeyboardKey.keyZ], mod: true, repeat: true),
        Cmd('Znovu', m.canRedo ? m.redo : null,
            keys: const [LogicalKeyboardKey.keyZ], mod: true, shift: true, repeat: true, ctrlY: true),
        null,
        Cmd('Duplikovat vrstvu', layer && !clip ? _duplicateLayer : null,
            keys: const [LogicalKeyboardKey.keyD], mod: true),
        Cmd('Smazat vybrané', layer || clip ? _deleteSelected : null,
            keys: const [LogicalKeyboardKey.delete, LogicalKeyboardKey.backspace]),
        null,
        Cmd('Kopírovat všechny úpravy', has ? () => copyAllEdits(context, m) : null,
            keys: const [LogicalKeyboardKey.keyC], mod: true),
        Cmd('Vložit zkopírované úpravy', has && m.hasCopied ? () => pasteAllEdits(context, m) : null,
            keys: const [LogicalKeyboardKey.keyV], mod: true),
        Cmd('Kopírovat kód úpravy', has ? _copyCode : null,
            keys: const [LogicalKeyboardKey.keyC], mod: true, shift: true),
        Cmd('Vložit kód úpravy', has ? _pasteCode : null,
            keys: const [LogicalKeyboardKey.keyV], mod: true, shift: true),
        Cmd('Odebrat všechny úpravy', has && m.appliedEdits().isNotEmpty ? m.removeAllEdits : null),
      ]),
      CmdGroup('Zobrazení', [
        Cmd(m.showOriginal ? 'Zobrazit úpravu' : 'Zobrazit původní snímek',
            has ? () => m.setShowOriginal(!m.showOriginal) : null,
            keys: const [LogicalKeyboardKey.keyB]),
        Cmd('Porovnat před a po', has ? m.toggleCompare : null, keys: const [LogicalKeyboardKey.keyC]),
        null,
        Cmd('Přiblížit obrázek', has ? () => _zoomBy(1.25) : null,
            keys: const [LogicalKeyboardKey.add, LogicalKeyboardKey.equal, LogicalKeyboardKey.numpadAdd],
            mod: true,
            repeat: true),
        Cmd('Oddálit obrázek', has ? () => _zoomBy(0.8) : null,
            keys: const [LogicalKeyboardKey.minus, LogicalKeyboardKey.numpadSubtract], mod: true, repeat: true),
        Cmd('Přizpůsobit oknu', has ? _resetView : null,
            keys: const [LogicalKeyboardKey.digit0, LogicalKeyboardKey.numpad0], mod: true),
        null,
        Cmd(_hideUi ? 'Zobrazit panely' : 'Skrýt panely', () => setState(() => _hideUi = !_hideUi),
            keys: const [LogicalKeyboardKey.keyH]),
        if (m.p.tool == 1) Cmd(m.grainDark ? 'Světlý vzhled' : 'Tmavý vzhled', _toggleDark),
      ]),
      CmdGroup('Přehrávání', [
        Cmd('Přehrát nebo zastavit', m.isVideo ? m.toggleVideoPlay : (m.p.animated ? m.togglePlay : null),
            keys: const [LogicalKeyboardKey.space]),
        Cmd('Snímek zpět', m.isVideo ? () => m.stepFrame(-1) : null,
            keys: const [LogicalKeyboardKey.arrowLeft], repeat: true),
        Cmd('Snímek vpřed', m.isVideo ? () => m.stepFrame(1) : null,
            keys: const [LogicalKeyboardKey.arrowRight], repeat: true),
        Cmd('Předchozí střih', m.isVideo ? () => m.jumpEdit(false) : null, keys: const [LogicalKeyboardKey.arrowUp]),
        Cmd('Další střih', m.isVideo ? () => m.jumpEdit(true) : null, keys: const [LogicalKeyboardKey.arrowDown]),
        null,
        Cmd('Rozdělit klip', m.isVideo ? _split : null, keys: const [LogicalKeyboardKey.keyB], mod: true),
        Cmd('Duplikovat klip', m.isVideo && (clip || !layer) ? () => m.duplicateClipAt(_clip) : null,
            keys: const [LogicalKeyboardKey.keyD], mod: true),
        Cmd('Klip pozpátku', m.isVideo ? () => m.reverseClipAt(_clip) : null),
      ]),
      langMenu(),
    ];
  }

  // ----- rozlozeni -----

  /// Panel, ktery se pri prehravani videa nestavi s kazdym snimkem znovu.
  Widget _part(String name, Widget Function() build) => _parts[name] ??= build();

  Widget _deskBuild(BuildContext context) {
    _syncLayer();
    final key = '${m.uiRev}|$_cat|$_hideUi|$lang|${St.tool}|${St.light}|${m.hasSource}|${m.showOriginal}';
    if (key != _partsKey) {
      _partsKey = key;
      _parts.clear();
    }
    return DeskCommands(
      groups: _commands,
      child: Scaffold(
        backgroundColor: St.bg,
        body: FileDrop(
          onFile: _openPath,
          onReject: (t) => showToast(context, t),
          child: LayoutBuilder(builder: (context, c) {
            final panels = m.hasSource && !_hideUi;
            final list = (c.maxWidth * 0.25).clamp(290.0, 380.0).toDouble();
            final side = (c.maxWidth * 0.23).clamp(270.0, 360.0).toDouble();
            return Stack(children: [Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _part('menu', () => DeskMenuBar(_commands(), bg: St.panel, fg: St.text)),
              _deskBar(c.maxWidth),
              LoaderLine(active: m.busy),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (panels) _part('rail', _rail),
                  if (panels) SizedBox(width: list, child: _part('library', _library)),
                  Expanded(child: Padding(padding: const EdgeInsets.all(10), child: _canvas())),
                  // panel zustava ve strome i skryty, aby se neztratilo otevrene nastaveni
                  Offstage(offstage: !panels, child: SizedBox(width: side, child: _part('inspector', _inspector))),
                ]),
              ),
              if (m.isVideo) VideoTimeline(m),
            ]), if (m.hasSource) const Positioned.fill(child: FloatLayer())]);
          }),
        ),
      ),
    );
  }

  Widget _deskBar(double width) {
    final has = m.hasSource;
    final col = IconButton.styleFrom(
      visualDensity: VisualDensity.compact,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    Widget b(IconData i, String tip, VoidCallback? f, {bool on = false}) => IconButton(
          style: col.copyWith(
              backgroundColor: WidgetStateProperty.all(on ? St.accent : Colors.transparent)),
          tooltip: tr(tip),
          onPressed: f,
          icon: Icon(i, size: 20, color: f == null ? St.t24 : (on ? St.onAccent : St.text)),
        );
    Widget line() => Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 8), color: St.t12);
    final cmd = Platform.isMacOS ? '⌘' : 'Ctrl+';
    String key(String t, String k) => '${tr(t)} ($k)';
    return Container(
      height: 46,
      color: St.panel,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [
        b(Icons.home_outlined, 'Zpět na MLAB', () => Navigator.of(context).maybePop()),
        const SizedBox(width: 6),
        Text(St.name, style: St.titleStyle().copyWith(fontSize: 17, color: St.text)),
        line(),
        b(Icons.folder_open_outlined, key('Otevřít fotku nebo video', '${cmd}O'), _openFile),
        b(Icons.undo, key('Zpět', '${cmd}Z'), m.canUndo ? m.undo : null),
        b(Icons.redo, key('Znovu', '$cmd${Platform.isMacOS ? '⇧' : 'Shift+'}Z'), m.canRedo ? m.redo : null),
        line(),
        b(Icons.photo_outlined, key('Zobrazit původní snímek', 'B'),
            has ? () => m.setShowOriginal(!m.showOriginal) : null,
            on: m.showOriginal),
        b(Icons.compare, key('Porovnat před a po', 'C'), has ? m.toggleCompare : null, on: m.compare),
        if (m.p.animated && !m.isVideo)
          b(m.playing ? Icons.pause : Icons.play_arrow, key(m.playing ? 'Pauza' : 'Přehrát', tr('mezerník')),
              m.togglePlay),
        const Spacer(),
        b(Icons.zoom_out, key('Oddálit obrázek', '$cmd-'), has ? () => _zoomBy(0.8) : null),
        SizedBox(
          width: 52,
          child: Text('${(_vs * 100).round()} %',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: St.t70)),
        ),
        b(Icons.zoom_in, key('Přiblížit obrázek', '$cmd+'), has ? () => _zoomBy(1.25) : null),
        b(Icons.fit_screen_outlined, key('Přizpůsobit oknu', '${cmd}0'), has ? _resetView : null),
        line(),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: St.accent,
            foregroundColor: St.onAccent,
            disabledBackgroundColor: St.t12,
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(St.chipRadius > 0 ? 8 : 2),
              side: St.light ? BorderSide(color: St.text) : BorderSide.none,
            ),
          ),
          onPressed: has ? _openExport : null,
          icon: const Icon(Icons.ios_share, size: 17),
          label: const Text('Exportovat'),
        ),
      ]),
    );
  }

  /// Svisly pruh se skupinami nastroju.
  Widget _rail() {
    final tabs = _tabs();
    final cur = _cat.clamp(0, tabs.length - 1).toInt();
    return Container(
      width: 78,
      decoration: BoxDecoration(
        color: St.panel,
        border: Border(right: BorderSide(color: St.t12), top: BorderSide(color: St.t12)),
      ),
      child: SingleChildScrollView(
        child: Column(children: [
          for (var i = 0; i < tabs.length; i++)
            Material(
              key: ValueKey('rail_$i'),
              color: i == cur ? (St.boxedTabs ? St.accent : St.card2) : Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _cat = i),
                child: Container(
                  width: 78,
                  height: 58,
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                          width: 3, color: i == cur ? (St.light ? St.text : St.accent) : Colors.transparent),
                    ),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(_railIcons[tabs[i].$1] ?? Icons.circle_outlined,
                        size: 21,
                        color: i == cur ? (St.boxedTabs ? St.onAccent : St.accent) : St.t70),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(tabs[i].$1,
                          style: TextStyle(
                              fontSize: 10,
                              fontFamily: St.font,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                              color: i == cur ? (St.boxedTabs ? St.onAccent : St.text) : St.t70)),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  /// Obsah vybrane skupiny: efekty, filtry, palety a dalsi.
  Widget _library() {
    final tabs = _tabs();
    final cur = _cat.clamp(0, tabs.length - 1).toInt();
    return Container(
      decoration: BoxDecoration(
        color: St.panel,
        border: Border(right: BorderSide(color: St.t12), top: BorderSide(color: St.t12)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: KeyedSubtree(key: ValueKey('desk_${m.p.tool}_$cur'), child: tabs[cur].$2),
      ),
    );
  }

  Widget _inspector() {
    return Container(
      decoration: BoxDecoration(
        color: St.panel,
        border: Border(left: BorderSide(color: St.t12), top: BorderSide(color: St.t12)),
      ),
      child: HeroControllerScope.none(
        child: Navigator(
          key: _inspectorKey,
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, __, ___) => ValueListenableBuilder<int>(
              valueListenable: themeTick,
              builder: (_, __, ___) => Material(
                color: St.panel,
                child: Padding(padding: const EdgeInsets.only(top: 14), child: EditStack(m)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Vrstva vybrana v obrazku ukaze vpravo sve nastaveni, zruseni vyberu ho zavre.
  void _syncLayer() {
    if (_seenLayer == m.selLayer) return;
    _seenLayer = m.selLayer;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = m.selLayer;
      if (id == null) {
        if (Inspector.layer != null) Inspector.close();
        Inspector.layer = null;
      } else if (id != Inspector.layer) {
        final i = m.p.scene.indexWhere((l) => l.id == id);
        if (i >= 0) showSceneLayerSheet(context, m, i);
      }
    });
  }

  // ----- mys v obrazku -----

  /// Rohy vybrane vrstvy a kolecko na otaceni v souradnicich platna.
  ({Offset center, List<Offset> corners, Offset knob})? _handles() {
    final i = m.p.scene.indexWhere((l) => l.id == m.selLayer && l.visible);
    if (i < 0 || m.showOriginal || m.previewImage == null) return null;
    final l = m.p.scene[i];
    final r = _imgRect;
    final c = Offset(r.left + l.x * r.width, r.top + l.y * r.height);
    final w = l.scale * r.width / 2, h = w * m.layerAspect(l);
    final a = l.rotation * pi / 180;
    Offset at(double x, double y) =>
        (c + Offset(x * cos(a) - y * sin(a), x * sin(a) + y * cos(a))) * _vs + _vo;
    return (
      center: c * _vs + _vo,
      corners: [at(-w, -h), at(w, -h), at(w, h), at(-w, h)],
      knob: at(0, -h - kKnob / _vs),
    );
  }

  /// 0 nic, 1 roh (velikost), 2 kolecko (otoceni).
  int _hitHandle(Offset p) {
    final h = _handles();
    if (h == null) return 0;
    if ((h.knob - p).distance < 14) return 2;
    return h.corners.any((c) => (c - p).distance < 13) ? 1 : 0;
  }

  void _dragHandle(SceneLayer l0, int i, Offset p) {
    final r = _imgRect;
    final c = Offset(r.left + l0.x * r.width, r.top + l0.y * r.height) * _vs + _vo;
    m.change((x) {
      final l = x.scene[i];
      if (_grab == 1) {
        final d0 = max(4.0, (_f0 - c).distance);
        l.scale = (l0.scale * (p - c).distance / d0).clamp(0.03, 4.0).toDouble();
      } else {
        var a = l0.rotation + ((p - c).direction - (_f0 - c).direction) * 180 / pi;
        final snap = (a / 45).round() * 45.0;
        if ((a - snap).abs() < 3 || HardwareKeyboard.instance.isShiftPressed) a = snap;
        l.rotation = ((a + 180) % 360) - 180;
      }
    });
  }

  void _hover(Offset p) {
    MouseCursor c = SystemMouseCursors.basic;
    if (m.pickColor != null) {
      c = SystemMouseCursors.precise;
    } else {
      final g = _hitHandle(p);
      if (g == 1) {
        final h = _handles()!;
        final d = p - h.center;
        c = d.dx * d.dy >= 0 ? SystemMouseCursors.resizeUpLeftDownRight : SystemMouseCursors.resizeUpRightDownLeft;
      } else if (g == 2) {
        c = SystemMouseCursors.click;
      } else if (_hitLayer(p) != null) {
        c = SystemMouseCursors.move;
      } else if (_vs > 1.01) {
        c = SystemMouseCursors.grab;
      }
    }
    if (c != _cursor) setState(() => _cursor = c);
  }

  void _canvasMenu(TapUpDetails d) {
    final i = _hitLayer(d.localPosition);
    if (i != null) m.selectLayer(m.p.scene[i].id);
    void order(int to) => m.change((x) {
          final l = x.scene.removeAt(i!);
          x.scene.insert(to.clamp(0, x.scene.length).toInt(), l);
        }, instant: true);
    showContextMenu(context, d.globalPosition, [
      if (i != null) ...[
        Cmd('Duplikovat vrstvu', _duplicateLayer),
        Cmd('Přenést dopředu', i < m.p.scene.length - 1 ? () => order(m.p.scene.length) : null),
        Cmd('Odsunout dozadu', i > 0 ? () => order(0) : null),
        Cmd('Smazat vrstvu', _deleteSelected),
        null,
      ],
      Cmd(m.showOriginal ? 'Zobrazit úpravu' : 'Zobrazit původní snímek', () => m.setShowOriginal(!m.showOriginal)),
      Cmd('Porovnat před a po', m.toggleCompare),
      Cmd('Přizpůsobit oknu', _resetView),
      null,
      Cmd('Exportovat…', _openExport),
    ]);
  }
}
