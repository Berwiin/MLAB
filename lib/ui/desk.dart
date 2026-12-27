import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import 'lang.dart';
import 'model.dart';
import 'style.dart';

/// Pocitacova verze: jine rozlozeni, nabidky, klavesove zkratky a dialogy misto
/// vysouvacich panelu. Testy si ji prepinaji pres [deskOverride].
bool? deskOverride;
bool get deskUi => deskOverride ?? !isMobile;

/// Text podle ovladani: dotyk na telefonu, mys na pocitaci.
String byInput(String touch, String mouse) => deskUi ? mouse : touch;

// ----- panel s nastavenim vpravo -----

/// Pravy panel editoru na pocitaci. Nastaveni efektu, vrstev a animaci se otevre v nem
/// a obrazek i seznam vlevo zustanou videt a pouzitelne.
class Inspector {
  static GlobalKey<NavigatorState>? key;
  static NavigatorState? get nav => key?.currentState;

  /// Vrstva, jejiz nastaveni je prave otevrene.
  static String? layer;

  static void close() => nav?.popUntil((r) => r.isFirst);

  /// Odepnuta nastaveni: mala okna, ktera jdou posunout kamkoliv nad obrazek.
  static final floats = ValueNotifier<List<FloatPanel>>(const []);

  static void float(SheetBuilder builder) {
    final n = floats.value.length;
    floats.value = [...floats.value, FloatPanel(builder, Offset(24.0 + n * 26, 24.0 + n * 26))];
  }

  static void closeFloat(FloatPanel p) => floats.value = [for (final f in floats.value) if (f != p) f];

  static void raise(FloatPanel p) {
    if (floats.value.isNotEmpty && floats.value.last != p) floats.value = [for (final f in floats.value) if (f != p) f, p];
  }
}

class FloatPanel {
  final SheetBuilder builder;
  Offset at; // od praveho horniho rohu
  Size size = const Size(320, 430);
  bool folded = false;
  final key = GlobalKey();
  FloatPanel(this.builder, this.at);
}

/// Vrstva s plovoucimi okny nad celym editorem.
class FloatLayer extends StatelessWidget {
  const FloatLayer({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<FloatPanel>>(
        valueListenable: Inspector.floats,
        builder: (_, list, __) => LayoutBuilder(
          builder: (_, c) => Stack(children: [for (final p in list) _FloatWindow(p, c.biggest, key: p.key)]),
        ),
      );
}

class _FloatWindow extends StatefulWidget {
  final FloatPanel p;
  final Size area;
  const _FloatWindow(this.p, this.area, {super.key});

  @override
  State<_FloatWindow> createState() => _FloatWindowState();
}

class _PopWatch extends NavigatorObserver {
  final VoidCallback done;
  _PopWatch(this.done);
  @override
  void didPop(Route route, Route? previousRoute) {
    if (previousRoute?.isFirst ?? true) done();
  }
}

class _FloatWindowState extends State<_FloatWindow> {
  FloatPanel get p => widget.p;
  // smazani efektu zavira stranku, s ni zmizi i okno
  late final _watch = _PopWatch(
      () => WidgetsBinding.instance.addPostFrameCallback((_) => Inspector.closeFloat(p)));

  void _dock() {
    final b = p.builder;
    final nav = Inspector.nav;
    Inspector.closeFloat(p);
    if (nav != null) showSheet<void>(nav.context, builder: b, dock: true);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.area;
    final w = p.size.width.clamp(250.0, a.width).toDouble();
    final h = p.folded ? 34.0 : p.size.height.clamp(160.0, a.height).toDouble();
    // okno nejde odtahnout mimo, aby slo vzdy chytit
    final right = p.at.dx.clamp(0.0, (a.width - w).clamp(0.0, double.infinity)).toDouble();
    final top = p.at.dy.clamp(0.0, (a.height - 34).clamp(0.0, double.infinity)).toDouble();
    Widget b(IconData i, String tip, VoidCallback f) => IconButton(
        visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, iconSize: 17, tooltip: tr(tip), onPressed: f, icon: Icon(i, color: St.t70));
    return Positioned(
      right: right,
      top: top,
      width: w,
      height: h,
      child: Listener(
        onPointerDown: (_) => Inspector.raise(p),
        child: Material(
          elevation: 14,
          color: St.panel,
          shape: RoundedRectangleBorder(side: BorderSide(color: St.accent, width: 1.4), borderRadius: BorderRadius.circular(6)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            MouseRegion(
              cursor: SystemMouseCursors.move,
              child: GestureDetector(
                key: const ValueKey('float_bar'),
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) => setState(() => p.at = Offset(right - d.delta.dx, top + d.delta.dy)),
                child: Container(
                  height: 32,
                  color: St.card2,
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(children: [
                    // dvojklik jen mimo tlacitka, jinak by na nej kazde tlacitko cekalo
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: () => setState(() => p.folded = !p.folded),
                        child: Align(
                            alignment: Alignment.centerLeft, child: Icon(Icons.drag_indicator, size: 16, color: St.t54)),
                      ),
                    ),
                    b(p.folded ? Icons.unfold_more : Icons.unfold_less, p.folded ? 'Rozbalit' : 'Sbalit',
                        () => setState(() => p.folded = !p.folded)),
                    b(Icons.vertical_split_outlined, 'Připnout zpátky doprava', _dock),
                    b(Icons.close, 'Zavřít nastavení', () => Inspector.closeFloat(p)),
                  ]),
                ),
              ),
            ),
            Expanded(
              child: Offstage(
                offstage: p.folded,
                child: Stack(children: [
                  HeroControllerScope.none(
                    child: Navigator(
                      observers: [_watch],
                      onGenerateInitialRoutes: (_, __) => [
                        PageRouteBuilder<void>(pageBuilder: (_, __, ___) => const SizedBox()),
                        PageRouteBuilder<void>(
                          transitionDuration: Duration.zero,
                          reverseTransitionDuration: Duration.zero,
                          pageBuilder: (ctx, _, __) => ValueListenableBuilder<int>(
                            valueListenable: themeTick,
                            builder: (ctx, _, __) => Material(
                                color: St.panel,
                                child: Padding(padding: const EdgeInsets.only(top: 10), child: p.builder(ctx, null))),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    bottom: 0,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeUpRightDownLeft,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) => setState(() => p.size = Size(w - d.delta.dx, h + d.delta.dy)),
                        child: SizedBox(width: 18, height: 18, child: Icon(Icons.south_west, size: 13, color: St.t54)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

typedef SheetBuilder = Widget Function(BuildContext context, ScrollController? scroll);

/// Nabidka nebo nastaveni. Telefon: vysouvaci panel dole. Pocitac: s [dock] pravy
/// panel editoru, jinak dialog uprostred okna.
Future<T?> showSheet<T>(
  BuildContext context, {
  required SheetBuilder builder,
  double? initial, // vyska pri otevreni, null = podle obsahu
  double min = 0.2,
  double max = 0.9,
  bool dock = false,
  bool handle = true,
  bool dismissible = true,
  Color? color,
  Color? barrier,
  double deskWidth = 520,
}) {
  if (deskUi) {
    final nav = Inspector.nav;
    if (dock && nav != null) {
      Inspector.close();
      Inspector.layer = null;
      return nav.push<T>(PageRouteBuilder<T>(
        transitionDuration: const Duration(milliseconds: 120),
        reverseTransitionDuration: const Duration(milliseconds: 90),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
        pageBuilder: (ctx, _, __) => ValueListenableBuilder<int>(
          valueListenable: themeTick,
          builder: (ctx, _, __) => Material(
            color: St.panel,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                IconButton(
                  key: const ValueKey('undock'),
                  tooltip: tr('Odepnout do okna, které jde posouvat'),
                  icon: Icon(Icons.open_in_new, size: 18, color: St.t54),
                  onPressed: () {
                    Navigator.pop(ctx);
                    Inspector.float(builder);
                  },
                ),
                IconButton(
                  tooltip: tr('Zavřít nastavení'),
                  icon: Icon(Icons.close, size: 18, color: St.t54),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ]),
              Expanded(child: builder(ctx, null)),
            ]),
          ),
        ),
      ));
    }
    return showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      builder: (ctx) => Dialog(
        backgroundColor: color ?? St.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: deskWidth, maxHeight: MediaQuery.of(ctx).size.height * 0.86),
          child: Padding(padding: const EdgeInsets.only(top: 14), child: builder(ctx, null)),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: dismissible,
    showDragHandle: handle,
    barrierColor: barrier,
    backgroundColor: color ?? St.panel,
    builder: (ctx) => initial == null
        ? builder(ctx, null)
        : DraggableScrollableSheet(
            expand: false,
            initialChildSize: initial,
            minChildSize: min,
            maxChildSize: max,
            builder: builder,
          ),
  );
}

/// Nastavovana vec mezitim zmizela (smazani, krok zpet): panel na pocitaci se zavre sam.
Widget sheetGone(BuildContext ctx) {
  if (deskUi) {
    final r = ModalRoute.of(ctx);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (r != null && r.isCurrent && ctx.mounted) Navigator.pop(ctx);
    });
  }
  return const SizedBox(height: 80);
}

// ----- vodorovny seznam -----

/// Vodorovna rada. Na pocitaci jede koleckem i tazenim mysi.
class HList extends StatefulWidget {
  final List<Widget> children;
  final EdgeInsets? padding;
  const HList({super.key, required this.children, this.padding});

  @override
  State<HList> createState() => _HListState();
}

class _HListState extends State<HList> {
  final _c = ScrollController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = ListView(
        controller: _c, scrollDirection: Axis.horizontal, padding: widget.padding, children: widget.children);
    if (!deskUi) return list;
    return Listener(
      onPointerSignal: (e) {
        if (e is! PointerScrollEvent || !_c.hasClients || _c.position.maxScrollExtent <= 0) return;
        GestureBinding.instance.pointerSignalResolver.register(e, (_) {
          final d = e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs() ? e.scrollDelta.dx : e.scrollDelta.dy;
          _c.jumpTo((_c.offset + d).clamp(0.0, _c.position.maxScrollExtent).toDouble());
        });
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context)
            .copyWith(dragDevices: PointerDeviceKind.values.toSet(), scrollbars: false),
        child: list,
      ),
    );
  }
}

// ----- nabidky a klavesove zkratky -----

class Cmd {
  final String label;
  final VoidCallback? run; // null = nejde pouzit
  final List<LogicalKeyboardKey> keys; // prvni se ukaze v nabidce
  final bool mod; // Ctrl, na Macu Command
  final bool shift;
  final bool repeat;
  final bool ctrlY; // Znovu ma na Windows i Ctrl+Y
  const Cmd(this.label, this.run,
      {this.keys = const [], this.mod = false, this.shift = false, this.repeat = false, this.ctrlY = false});

  SingleActivator _act(LogicalKeyboardKey k) => SingleActivator(k,
      control: mod && !Platform.isMacOS, meta: mod && Platform.isMacOS, shift: shift, includeRepeats: repeat);

  MenuSerializableShortcut? get shortcut => keys.isEmpty ? null : _act(keys.first);
  bool accepts(KeyEvent e) =>
      keys.any((k) => _act(k).accepts(e, HardwareKeyboard.instance)) ||
      (ctrlY &&
          !Platform.isMacOS &&
          const SingleActivator(LogicalKeyboardKey.keyY, control: true).accepts(e, HardwareKeyboard.instance));
}

class CmdGroup {
  final String label;
  final List<Cmd?> items; // null = oddelovac
  const CmdGroup(this.label, this.items);
}

/// Spolecna nabidka jazyka.
CmdGroup langMenu() => CmdGroup('Jazyk', [
      for (final l in kLangs) Cmd(l.$3, lang == l.$1 ? null : () => Lang.set(l.$1)),
    ]);

/// Klavesove zkratky a na Macu systemova nabidka nahore. Plati jen pro obrazovku,
/// ktera je prave navrchu, a nikdy pri psani do textoveho pole.
class DeskCommands extends StatefulWidget {
  final List<CmdGroup> Function() groups;
  final Widget child;
  const DeskCommands({super.key, required this.groups, required this.child});

  @override
  State<DeskCommands> createState() => _DeskCommandsState();
}

class _DeskCommandsState extends State<DeskCommands> {
  static String _shown = '';
  bool _top = true;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_key);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
    super.dispose();
  }

  KeyEventResult _key(KeyEvent e) {
    if (!mounted || !_top || e is KeyUpEvent) return KeyEventResult.ignored;
    final f = FocusManager.instance.primaryFocus?.context;
    if (f != null && (f.widget is EditableText || f.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    for (final g in widget.groups()) {
      for (final c in g.items) {
        if (c != null && c.run != null && c.accepts(e)) {
          c.run!();
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  void _native() {
    if (!Platform.isMacOS || !mounted || !_top) return;
    final groups = widget.groups();
    final sig = [
      lang,
      for (final g in groups) ...[g.label, for (final c in g.items) '${c?.label}${c?.run != null}']
    ].join('|');
    if (sig == _shown) return;
    _shown = sig;
    PlatformMenuItem sys(PlatformProvidedMenuItemType t) => PlatformProvidedMenuItem(type: t);
    // akce se hledaji az pri kliknuti, aby platil aktualni stav
    void run(int gi, int ci) {
      if (!mounted) return;
      final g = widget.groups();
      if (gi < g.length && ci < g[gi].items.length) g[gi].items[ci]?.run?.call();
    }

    List<PlatformMenuItem> build(int gi) {
      final out = <PlatformMenuItem>[];
      var part = <PlatformMenuItem>[];
      void flush() {
        if (part.isNotEmpty) out.add(PlatformMenuItemGroup(members: part));
        part = [];
      }

      for (var ci = 0; ci < groups[gi].items.length; ci++) {
        final c = groups[gi].items[ci];
        if (c == null) {
          flush();
        } else {
          part.add(PlatformMenuItem(
            label: tr(c.label),
            shortcut: c.mod ? c.shortcut : null,
            onSelected: c.run == null ? null : () => run(gi, ci),
          ));
        }
      }
      flush();
      return out;
    }

    WidgetsBinding.instance.platformMenuDelegate.setMenus([
      PlatformMenu(label: 'MLAB', menus: [
        PlatformMenuItemGroup(members: [sys(PlatformProvidedMenuItemType.about)]),
        PlatformMenuItemGroup(members: [
          sys(PlatformProvidedMenuItemType.hide),
          sys(PlatformProvidedMenuItemType.hideOtherApplications),
          sys(PlatformProvidedMenuItemType.showAllApplications),
        ]),
        PlatformMenuItemGroup(members: [sys(PlatformProvidedMenuItemType.quit)]),
      ]),
      for (var i = 0; i < groups.length; i++) PlatformMenu(label: tr(groups[i].label), menus: build(i)),
      PlatformMenu(label: tr('Okno'), menus: [
        PlatformMenuItemGroup(members: [
          sys(PlatformProvidedMenuItemType.minimizeWindow),
          sys(PlatformProvidedMenuItemType.zoomWindow),
          sys(PlatformProvidedMenuItemType.toggleFullScreen),
        ]),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    _top = ModalRoute.of(context)?.isCurrent ?? true;
    if (Platform.isMacOS) WidgetsBinding.instance.addPostFrameCallback((_) => _native());
    return widget.child;
  }
}

/// Nabidka v okne (Windows). Na Macu je nabidka nahore na obrazovce.
class DeskMenuBar extends StatelessWidget {
  final List<CmdGroup> groups;
  final Color bg;
  final Color fg;
  const DeskMenuBar(this.groups, {super.key, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    if (Platform.isMacOS) return const SizedBox.shrink();
    LangScope.watch(context);
    final style = ButtonStyle(
      visualDensity: VisualDensity.compact,
      foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? fg.withOpacity(0.35) : fg),
      textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 13)),
      padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 12)),
      minimumSize: WidgetStateProperty.all(const Size(0, 30)),
    );
    final menu = MenuStyle(
      backgroundColor: WidgetStateProperty.all(Color.alphaBlend(fg.withOpacity(0.06), bg)),
      surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
      padding: WidgetStateProperty.all(const EdgeInsets.symmetric(vertical: 4)),
    );
    return Container(
      height: 30,
      color: bg,
      alignment: Alignment.centerLeft,
      child: MenuBar(
        style: MenuStyle(
          backgroundColor: WidgetStateProperty.all(Colors.transparent),
          elevation: WidgetStateProperty.all(0),
          padding: WidgetStateProperty.all(EdgeInsets.zero),
          shape: WidgetStateProperty.all(const RoundedRectangleBorder()),
        ),
        children: [
          for (final g in groups)
            SubmenuButton(
              style: style,
              menuStyle: menu,
              menuChildren: [
                for (final c in g.items)
                  if (c == null)
                    Divider(height: 9, color: fg.withOpacity(0.15))
                  else
                    MenuItemButton(style: style, shortcut: c.shortcut, onPressed: c.run, child: Text(c.label)),
              ],
              child: Text(g.label),
            ),
        ],
      ),
    );
  }
}

/// Nabidka pod pravym tlacitkem mysi.
Future<void> showContextMenu(BuildContext context, Offset at, List<Cmd?> items) async {
  final box = Overlay.of(context, rootOverlay: true).context.findRenderObject()! as RenderBox;
  final c = await showMenu<Cmd>(
    context: context,
    useRootNavigator: true,
    color: St.card2,
    position: RelativeRect.fromRect(at & Size.zero, Offset.zero & box.size),
    items: [
      for (final it in items)
        if (it == null)
          const PopupMenuDivider(height: 8)
        else
          PopupMenuItem<Cmd>(
            value: it,
            enabled: it.run != null,
            height: 34,
            child: Text(it.label, style: TextStyle(fontSize: 13, color: it.run == null ? St.t38 : St.text)),
          ),
    ],
  );
  c?.run?.call();
}

// ----- soubory -----

const _photoExt = ['jpg', 'jpeg', 'png', 'heic', 'heif', 'webp', 'gif', 'bmp', 'tif', 'tiff'];
const _videoExt = ['mp4', 'mov', 'm4v', 'avi', 'mkv', 'webm', 'wmv'];

String _ext(String path) => path.contains('.') ? path.split('.').last.toLowerCase() : '';
bool isMediaPath(String path) => _photoExt.contains(_ext(path)) || _videoExt.contains(_ext(path));

/// Vyber jedne fotky nebo videa ze souboru.
Future<String?> pickMediaPath() async {
  final f = await fs.openFile(acceptedTypeGroups: [
    fs.XTypeGroup(label: tr('Fotky a videa'), extensions: const [..._photoExt, ..._videoExt]),
    fs.XTypeGroup(label: tr('Fotky'), extensions: _photoExt),
    fs.XTypeGroup(label: tr('Videa'), extensions: _videoExt),
  ]);
  return f?.path;
}

/// Otevre soubor z disku jako fotku nebo video podle pripony.
Future<void> openMediaPath(EditorModel m, String path) async {
  if (_videoExt.contains(_ext(path))) {
    await m.loadVideo(path);
  } else {
    await m.loadImage(await File(path).readAsBytes());
  }
}

/// Soubor jde pretahnout z Pruzkumnika nebo Finderu.
class FileDrop extends StatefulWidget {
  final Widget child;
  final void Function(String path) onFile;
  final void Function(String message) onReject;
  const FileDrop({super.key, required this.child, required this.onFile, required this.onReject});

  @override
  State<FileDrop> createState() => _FileDropState();
}

class _FileDropState extends State<FileDrop> {
  bool _over = false;

  bool get _top => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  void _set(bool v) {
    if (mounted && v != _over) setState(() => _over = v);
  }

  @override
  Widget build(BuildContext context) {
    return DropTarget(
      onDragEntered: (_) => _set(_top),
      onDragExited: (_) => _set(false),
      onDragDone: (d) {
        _set(false);
        if (!_top || d.files.isEmpty) return;
        for (final f in d.files) {
          if (isMediaPath(f.path)) {
            widget.onFile(f.path);
            return;
          }
        }
        widget.onReject('Tenhle soubor MLAB neotevře. Přetáhni fotku nebo video.');
      },
      child: Stack(fit: StackFit.expand, children: [
        widget.child,
        if (_over)
          IgnorePointer(
            child: Container(
              margin: const EdgeInsets.all(10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                border: Border.all(color: St.accent, width: 2),
              ),
              child: const Text('Pusť soubor a otevře se',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            ),
          ),
      ]),
    );
  }
}
