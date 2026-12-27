import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;

import 'desk.dart';
import 'lang.dart';
import 'pixel_ui.dart';
import 'style.dart';

/// Seznam voleb: nazev vlevo, miniatura nahledu vpravo. Vrati index vybrane polozky.
Future<int?> showThumbPicker(
  BuildContext context, {
  required String title,
  required List<String> names,
  required List<String> groups,
  required Future<List<Uint8List>?> thumbs,
  int? selected,
}) {
  return showSheet<int>(
    context,
    handle: false,
    builder: (ctx, _) => FractionallySizedBox(
      heightFactor: deskUi ? 1 : 0.88,
      child: _ThumbList(
        title: title,
        names: names,
        groups: groups,
        thumbs: thumbs,
        selected: selected,
      ),
    ),
  );
}

class _ThumbList extends StatelessWidget {
  final String title;
  final List<String> names;
  final List<String> groups;
  final Future<List<Uint8List>?> thumbs;
  final int? selected;

  const _ThumbList({
    required this.title,
    required this.names,
    required this.groups,
    required this.thumbs,
    this.selected,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: Row(children: [
            Expanded(
              child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
          ]),
        ),
        Expanded(
          child: FutureBuilder<List<Uint8List>?>(
            future: thumbs,
            builder: (context, snap) {
              final list = snap.data;
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: names.length,
                itemBuilder: (context, i) {
                  final showHeader = i == 0 || groups[i] != groups[i - 1];
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (showHeader)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                        child: Text(tr(groups[i]).toUpperCase(),
                            style: TextStyle(
                                fontSize: 11, letterSpacing: 1.4, color: St.t38)),
                      ),
                    Material(
                      color: i == selected ? St.selBg : St.card,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => Navigator.pop(context, i),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(children: [
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(names[i],
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500)),
                            ),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 120,
                                height: 80,
                                child: (list != null && i < list.length)
                                    ? Image.memory(list[i],
                                        fit: BoxFit.cover,
                                        filterQuality: FilterQuality.none,
                                        gaplessPlayback: true)
                                    : Container(
                                        color: Colors.black26,
                                        alignment: Alignment.center,
                                        child: snap.hasError
                                            ? const Icon(Icons.error_outline, size: 18)
                                            : const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child: CircularProgressIndicator(strokeWidth: 2)),
                                      ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ]);
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Radek seznamu: nazev vlevo, nahled vpravo.
class ThumbRow extends StatelessWidget {
  final String name;
  final String? note;
  final Uint8List? thumb;
  final bool selected;
  final VoidCallback onTap;
  final Widget? extra; // pod nazvem, treba vzornik barev
  final Widget? action; // mezi nazvem a nahledem, treba plusko
  final bool? favorite; // null = bez hvezdicky
  final VoidCallback? onFavorite;
  final Widget? preview; // vlastni nahled misto obrazku, treba animace
  final VoidCallback? onLongPress; // podrzenim popis nastroje
  final IconData? icon; // co efekt dela, v rohu nahledu

  const ThumbRow({
    super.key,
    required this.name,
    this.note,
    required this.thumb,
    this.selected = false,
    required this.onTap,
    this.extra,
    this.action,
    this.favorite,
    this.onFavorite,
    this.preview,
    this.onLongPress,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final t = thumb;
    final rad = St.light ? 0.0 : (St.pixel ? 12.0 : St.radius * 0.7);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? St.selBg : St.card,
        borderRadius: BorderRadius.circular(rad),
        child: InkWell(
          borderRadius: BorderRadius.circular(rad),
          onTap: onTap,
          onLongPress: deskUi ? null : onLongPress,
          onSecondaryTap: onLongPress,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(rad),
              border: Border.all(
                  color: selected ? (St.light ? St.text : St.accent) : (St.light ? St.t24 : Colors.transparent),
                  width: selected || !St.light ? 1.5 : 1),
            ),
            child: Row(children: [
              if (favorite != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: deskUi ? EdgeInsets.zero : const EdgeInsets.all(8),
                  constraints: deskUi ? const BoxConstraints.tightFor(width: 34, height: 40) : null,
                  tooltip: tr(favorite! ? 'Odebrat z oblíbených' : 'Přidat do oblíbených'),
                  icon: Icon(favorite! ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: favorite! ? const Color(0xFFFFD54F) : St.t38),
                  onPressed: onFavorite,
                )
              else
                const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name,
                      style: TextStyle(
                          fontSize: deskUi ? 13.5 : 15,
                          fontFamily: St.font,
                          color: St.text,
                          fontWeight: selected
                              ? FontWeight.w700
                              : (St.pixel || St.light ? FontWeight.w500 : FontWeight.w400))),
                  if (note != null)
                    Text(note!,
                        style: TextStyle(
                            fontSize: St.serif != null ? 13 : 11,
                            fontFamily: St.serif ?? St.font,
                            fontStyle: St.serif != null ? FontStyle.italic : FontStyle.normal,
                            color: St.t54)),
                  if (extra != null) ...[const SizedBox(height: 6), extra!],
                ]),
              ),
              if (action != null) action!,
              ClipRRect(
                borderRadius: BorderRadius.circular(St.light ? 0 : 8),
                child: SizedBox(
                  width: deskUi ? 84 : 128,
                  height: deskUi ? 60 : 84,
                  child: Stack(fit: StackFit.expand, children: [
                    preview ?? (t != null
                        ? Image.memory(t,
                            fit: BoxFit.cover, filterQuality: FilterQuality.none, gaplessPlayback: true)
                        : Container(
                            color: Colors.black26,
                            alignment: Alignment.center,
                            child: const PixelLoader(width: 40),
                          )),
                    if (icon != null)
                      Align(
                        alignment: Alignment.topLeft,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          color: Colors.black.withOpacity(0.62),
                          child: Icon(icon, size: 16, color: Colors.white),
                        ),
                      ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


/// Pohyblivy nahled: dokola prehrava snimky.
class AnimatedThumb extends StatefulWidget {
  final List<Uint8List>? frames;
  const AnimatedThumb(this.frames, {super.key});

  @override
  State<AnimatedThumb> createState() => _AnimatedThumbState();
}

class _AnimatedThumbState extends State<AnimatedThumb> {
  Timer? _t;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 140), (_) {
      final f = widget.frames;
      if (f != null && f.length > 1 && mounted) setState(() => _i = (_i + 1) % f.length);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.frames;
    if (f == null || f.isEmpty) {
      return Container(color: Colors.black26, alignment: Alignment.center, child: const PixelLoader(width: 40));
    }
    return Image.memory(f[_i % f.length],
        fit: BoxFit.cover, filterQuality: FilterQuality.none, gaplessPlayback: true);
  }
}

/// Pevny prepinac Vse a Oblibene nad seznamem, neposouva obsah.
class FavFilter extends StatelessWidget {
  final bool favOnly;
  final ValueChanged<bool> onChanged;
  const FavFilter({super.key, required this.favOnly, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 2),
      child: Row(children: [
        PixelToggle(label: 'Vše', selected: !favOnly, onTap: () => onChanged(false)),
        const SizedBox(width: 6),
        PixelToggle(
            label: 'Oblíbené', icon: Icons.star_rounded, selected: favOnly, onTap: () => onChanged(true)),
      ]),
    );
  }
}

/// Nacitani: pixel jezdi tam a zpet, rozjede se, na konci zpomali, za sebou nechava slabnouci stopu.
class PixelLoader extends StatefulWidget {
  final double width;
  final double size;
  final Color color;
  const PixelLoader({super.key, this.width = 64, this.size = 5, this.color = const Color(0xFFC6F81F)});

  @override
  State<PixelLoader> createState() => _PixelLoaderState();
}

class _PixelLoaderState extends State<PixelLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          painter: _PixelPainter(
              _c.value, widget.size, widget.color, _c.status == AnimationStatus.reverse ? -1 : 1),
        ),
      ),
    );
  }
}

class _PixelPainter extends CustomPainter {
  final double t;
  final double px;
  final Color color;
  final int dir;
  _PixelPainter(this.t, this.px, this.color, this.dir);

  @override
  void paint(Canvas canvas, Size size) {
    final travel = size.width - px;
    double at(double v) => Curves.easeInOutCubic.transform(v.clamp(0.0, 1.0).toDouble()) * travel;
    // stopa: predchozi polohy s ubyvajici pruhlednosti
    for (var k = 4; k >= 0; k--) {
      final v = t - dir * k * 0.035;
      final paint = Paint()..color = color.withOpacity(k == 0 ? 1 : 0.5 / (k + 0.5));
      canvas.drawRect(Rect.fromLTWH(at(v), 0, px, px), paint);
    }
  }

  @override
  bool shouldRepaint(_PixelPainter old) => old.t != t || old.dir != dir;
}
