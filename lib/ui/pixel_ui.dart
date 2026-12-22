import 'package:flutter/material.dart' hide Text;
import 'lang.dart';
import 'style.dart';

const kAccentPx = Color(0xFFC6F81F);

/// Ikony kreslene po pixelech, ve stejnem stylu jako nadpis DITHR.
class PixelIcons {
  static const back = [
    '...#....',
    '..##....',
    '.#######',
    '########',
    '.#######',
    '..##....',
    '...#....',
    '........',
  ];
  static const undo = [
    '..#.....',
    '.##.....',
    '######..',
    '.##...#.',
    '..#....#',
    '.......#',
    '......#.',
    '..####..',
  ];
  static const redo = [
    '.....#..',
    '.....##.',
    '..######',
    '.#...##.',
    '#....#..',
    '#.......',
    '.#......',
    '..####..',
  ];
  static const add = [
    '...##...',
    '...##...',
    '...##...',
    '########',
    '########',
    '...##...',
    '...##...',
    '...##...',
  ];
  static const share = [
    '...##...',
    '..####..',
    '.#.##.#.',
    '...##...',
    '#..##..#',
    '#......#',
    '#......#',
    '########',
  ];
  static const play = [
    '.#......',
    '.##.....',
    '.###....',
    '.####...',
    '.####...',
    '.###....',
    '.##.....',
    '.#......',
  ];
  static const pause = [
    '.##..##.',
    '.##..##.',
    '.##..##.',
    '.##..##.',
    '.##..##.',
    '.##..##.',
    '.##..##.',
    '.##..##.',
  ];
}

class PixelIcon extends StatelessWidget {
  final List<String> pattern;
  final double size;
  final Color color;
  const PixelIcon(this.pattern, {super.key, this.size = 20, this.color = Colors.white});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _PixelIconPainter(pattern, color)));
}

class _PixelIconPainter extends CustomPainter {
  final List<String> pattern;
  final Color color;
  _PixelIconPainter(this.pattern, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rows = pattern.length;
    final cols = pattern.first.length;
    final cw = size.width / cols, ch = size.height / rows;
    final paint = Paint()..color = color;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if (pattern[y][x] == '#') {
          canvas.drawRect(Rect.fromLTWH(x * cw, y * ch, cw + 0.3, ch + 0.3), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PixelIconPainter old) => old.color != color || old.pattern != pattern;
}

/// Tlacitko s pixelovou ikonou v horni liste.
class PixelButton extends StatelessWidget {
  final List<String> icon;
  final VoidCallback? onPressed;
  final String tooltip;
  const PixelButton(this.icon, {super.key, required this.onPressed, required this.tooltip});

  /// Tenke ikony pro nastroje, ktere nejsou pixelove.
  static IconData? _material(List<String> p) {
    if (identical(p, PixelIcons.back)) return Icons.arrow_back;
    if (identical(p, PixelIcons.undo)) return Icons.undo;
    if (identical(p, PixelIcons.redo)) return Icons.redo;
    if (identical(p, PixelIcons.add)) return Icons.add;
    if (identical(p, PixelIcons.share)) return Icons.ios_share;
    if (identical(p, PixelIcons.play)) return Icons.play_arrow;
    if (identical(p, PixelIcons.pause)) return Icons.pause;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final col = onPressed == null ? St.t24 : St.text;
    final mat = St.pixel ? null : _material(icon);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: mat != null ? Icon(mat, size: 22, color: col) : PixelIcon(icon, size: 18, color: col),
    );
  }
}

/// Oddelovaci cara pod horni listou. V klidu tlumena zelena, pri nacitani po ni
/// jezdi svetly usek tam a zpet: rozjede se, na konci zpomali a ma slabnouci okraje.
class LoaderLine extends StatefulWidget implements PreferredSizeWidget {
  final bool active;
  const LoaderLine({super.key, required this.active});

  @override
  Size get preferredSize => const Size.fromHeight(3);

  @override
  State<LoaderLine> createState() => _LoaderLineState();
}

class _LoaderLineState extends State<LoaderLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(LoaderLine old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.active && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 3,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(painter: _LinePainter(widget.active, _c.value)),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  final bool active;
  final double t;
  _LinePainter(this.active, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = St.accent.withOpacity(active ? 0.25 : 0.45));
    if (!active) return;
    final segW = size.width * 0.28;
    final x = Curves.easeInOutCubic.transform(t) * (size.width - segW);
    final rect = Rect.fromLTWH(x, 0, segW, size.height);
    final shader = LinearGradient(colors: [
      St.accent.withOpacity(0),
      St.accent,
      St.accent,
      St.accent.withOpacity(0),
    ], stops: const [0, 0.35, 0.65, 1]).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.t != t || old.active != active;
}

/// Hranaty prepinac ve stylu horni listy.
class PixelToggle extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  const PixelToggle({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: St.chipRadius > 10 ? 14 : 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? St.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(St.chipRadius),
          // GRAIN: cerny ramecek i kolem vybraneho, jako tistene stitky
          border: Border.all(
              color: St.light ? St.text : (selected ? St.accent : St.t24), width: St.light ? 1 : 1.5),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: selected ? St.onAccent : const Color(0xFFFFB300)),
            const SizedBox(width: 4),
          ],
          Text(tr(label).toUpperCase(),
              style: TextStyle(
                  fontSize: 11,
                  fontFamily: St.font,
                  fontWeight: St.pixel ? FontWeight.w900 : FontWeight.w500,
                  letterSpacing: St.pixel ? 1.6 : 1.0,
                  color: selected ? St.onAccent : St.t70)),
        ]),
      ),
    );
  }
}

/// Hranate zelene tlacitko prehrat a pauza ve stylu horni listy.
class PixelPlayButton extends StatelessWidget {
  final bool playing;
  final bool loading; // smycka se jeste pocita
  final VoidCallback? onTap;
  final double size;
  const PixelPlayButton({super.key, required this.playing, this.loading = false, this.onTap, this.size = 46});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: playing ? 'Pauza' : 'Přehrát',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: onTap == null ? St.t12 : St.accent,
            borderRadius: BorderRadius.circular(St.pixel ? 0 : (St.chipRadius > 12 ? 12 : St.chipRadius)),
            border: Border.all(color: St.pixel || St.light ? Colors.black : Colors.transparent, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black54, offset: Offset(3, 3))],
          ),
          alignment: Alignment.center,
          child: loading
              ? const _PixelDots()
              : (St.pixel
                  ? PixelIcon(playing ? PixelIcons.pause : PixelIcons.play, size: size * 0.42, color: St.onAccent)
                  : Icon(playing ? Icons.pause : Icons.play_arrow, size: size * 0.55, color: St.onAccent)),
        ),
      ),
    );
  }
}

/// Tri pixely, ktere postupne blikaji (smycka se pocita).
class _PixelDots extends StatefulWidget {
  const _PixelDots();

  @override
  State<_PixelDots> createState() => _PixelDotsState();
}

class _PixelDotsState extends State<_PixelDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final k = (_c.value * 3).floor();
        return Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              color: St.onAccent.withOpacity(i == k ? 1 : 0.3),
            ),
        ]);
      },
    );
  }
}
