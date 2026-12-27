// ignore_for_file: invalid_use_of_protected_member
part of 'home_page.dart';

const _toolText = [
  'Dithering jako ze starých počítačů a her, vlastní palety, glitch efekty, animace a vrstvy.',
  'Analogové filmy, rámečky, papír, prach a světelné úniky. Hotové úpravy na jedno kliknutí.',
  'Vzhled infračerveného filmu: růžové stromy, tmavá obloha, falešné barvy.',
  'Emulace filmů, tónové křivky, HSL a jemné filmové zrno.',
];

/// Domovska obrazovka na pocitaci: vlevo nastroje, vpravo otevreni souboru a historie.
extension _DeskHome on _HomePageState {
  Future<void> _deskOpen() async {
    final path = await pickMediaPath();
    if (path != null && mounted) await _openEditor(_sel, () => openMediaPath(m, path));
  }

  Future<void> _deskHistory() async {
    final it = await showHistoryPicker(context, m);
    if (it != null && mounted) await _openEditor(_sel, () => m.openResultAsNew(it));
  }

  List<CmdGroup> _commands() => [
        CmdGroup('Soubor', [
          Cmd('Otevřít fotku nebo video…', _deskOpen, keys: const [LogicalKeyboardKey.keyO], mod: true),
          Cmd('Výsledek z jiného nástroje…', m.history.isEmpty ? null : _deskHistory),
        ]),
        CmdGroup('Nástroj', [
          for (var t = 0; t < kTools.length; t++)
            Cmd(kTools[t].name, () => setState(() => _sel = t),
                keys: [
                  const [
                    LogicalKeyboardKey.digit1,
                    LogicalKeyboardKey.digit2,
                    LogicalKeyboardKey.digit3,
                    LogicalKeyboardKey.digit4
                  ][t]
                ],
                mod: true),
        ]),
        langMenu(),
      ];

  Widget _deskBuild(BuildContext context) {
    LangScope.watch(context);
    final d = kTools[_sel];
    final items = [for (final h in m.history) if (_filter < 0 || h.tool == _filter) h];
    return DeskCommands(
      groups: _commands,
      child: Scaffold(
        backgroundColor: _bg,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DeskMenuBar(_commands(), bg: const Color(0xFF121212), fg: Colors.white),
          Expanded(
            child: FileDrop(
              onFile: (p) => _openEditor(_sel, () => openMediaPath(m, p)),
              onReject: (t) => showToast(context, t),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  width: 270,
                  color: const Color(0xFF121212),
                  padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('MLAB',
                          style: TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w900, fontSize: 32, letterSpacing: 6)),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 2, 8, 20),
                      child: Text('Čtyři laboratoře pro tvoje fotky a videa',
                          style: TextStyle(color: Colors.white54, fontSize: 12)),
                    ),
                    Expanded(
                      child: ListView(children: [
                        for (var t = 0; t < kTools.length; t++) _DeskTool(t, _sel == t, () => setState(() => _sel = t)),
                      ]),
                    ),
                    SizedBox(
                      height: 28,
                      child: const Align(alignment: Alignment.centerLeft, child: LangButton()),
                    ),
                  ]),
                ),
                Expanded(
                  child: Column(children: [
                    Expanded(child: CustomScrollView(slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(28, 26, 28, 0),
                      sliver: SliverToBoxAdapter(child: _openCard(d)),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(28, 28, 28, 12),
                      sliver: SliverToBoxAdapter(
                        child: Row(children: [
                          const Text('HISTORIE',
                              style: TextStyle(color: Colors.white54, fontSize: 12, letterSpacing: 1.6)),
                          const SizedBox(width: 18),
                          Expanded(
                            child: SizedBox(
                              height: 28,
                              child: _filters(),
                            ),
                          ),
                          if (m.history.isNotEmpty)
                            TextButton(
                              onPressed: () => _setPicking(!_picking),
                              child: Text(_picking ? 'Hotovo' : 'Vybrat',
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                            ),
                        ]),
                      ),
                    ),
                    if (items.isEmpty)
                      const SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                        sliver: SliverToBoxAdapter(
                          child: Text('Zatím tu nic není. Otevři fotku nebo video a práce se tu sama uloží.',
                              style: TextStyle(color: Colors.white38, fontSize: 13)),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                        sliver: SliverGrid.builder(
                          itemCount: items.length,
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 190, mainAxisSpacing: 12, crossAxisSpacing: 12),
                          itemBuilder: (context, i) {
                            final it = items[i];
                            void open() => _openEditor(it.tool, () => m.openHistory(it));
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: _tile(
                                it,
                                onSecondary: (at) => showContextMenu(context, at, [
                                  Cmd('Otevřít', open),
                                  if (!it.isVideo)
                                    Cmd(tr('Otevřít výsledek v {0}', [d.name]),
                                        () => _openEditor(_sel, () => m.openResultAsNew(it))),
                                  null,
                                  Cmd(m.isPinned(it) ? 'Odepnout' : 'Připnout nahoru', () => _pin([it], !m.isPinned(it))),
                                  Cmd('Vybrat více', () => _setPicking(true, it)),
                                  Cmd('Smazat…', () => _confirmDelete([it])),
                                ]),
                              ),
                            );
                          },
                        ),
                      ),
                  ])),
                    if (_picking)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: _pickBar()),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  /// Vybrany nastroj a velke tlacitko na otevreni souboru, soubor jde i pretahnout.
  Widget _openCard(ToolDef d) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: d.accent.withOpacity(0.45)),
      ),
      child: Row(children: [
        ToolIcon(_sel, size: 92),
        const SizedBox(width: 26),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.name,
                style: TextStyle(color: d.accent, fontWeight: FontWeight.w900, fontSize: 24, letterSpacing: 3)),
            const SizedBox(height: 4),
            Text(_toolText[_sel], style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4)),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: d.accent,
                  foregroundColor: Colors.black,
                  minimumSize: const Size(0, 42),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                onPressed: _deskOpen,
                icon: const Icon(Icons.folder_open, size: 20),
                label: const Text('Otevřít fotku nebo video'),
              ),
              if (m.history.isNotEmpty)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  onPressed: _deskHistory,
                  child: const Text('Výsledek z jiného nástroje'),
                ),
              const Text('nebo sem soubor přetáhni', style: TextStyle(color: Colors.white38, fontSize: 13)),
            ]),
            if (m.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(m.error!, style: const TextStyle(color: Colors.redAccent)),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _DeskTool extends StatelessWidget {
  final int tool;
  final bool on;
  final VoidCallback onTap;
  const _DeskTool(this.tool, this.on, this.onTap);

  @override
  Widget build(BuildContext context) {
    final d = kTools[tool];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: on ? const Color(0xFF222222) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              ToolIcon(tool, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name,
                      style: TextStyle(
                          color: on ? d.accent : Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          letterSpacing: 1.6)),
                  Text(d.tagline, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
