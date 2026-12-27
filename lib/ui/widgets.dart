import 'package:flutter/material.dart' hide Text;

import 'desk.dart';
import 'camera_guides.dart' show GridPainter, kGridNames;
import 'lang.dart';
import '../engine/palettes.dart';
import 'style.dart';

const kAccent = Color(0xFFC6F81F);

class LSlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final int decimals;

  const LSlider(this.label, this.value, this.min, this.max, this.onChanged,
      {super.key, this.divisions, this.decimals = 2});

  @override
  Widget build(BuildContext context) {
    final v = value < min ? min : (value > max ? max : value);
    if (deskUi) {
      // pocitac: nazev a hodnota nad posuvnikem, hodnotu jde i napsat
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
            _ValueBox(v, min, max, decimals, onChanged),
          ]),
          SizedBox(
            height: 26,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackShape: const _FullTrack(),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
              ),
              child: Slider(value: v, min: min, max: max, divisions: divisions, onChanged: onChanged),
            ),
          ),
        ]),
      );
    }
    return Row(
      children: [
        SizedBox(width: 108, child: Text(label, style: const TextStyle(fontSize: 13))),
        Expanded(
          child: Slider(value: v, min: min, max: max, divisions: divisions, onChanged: onChanged),
        ),
        SizedBox(
          width: 40,
          child: Text(v.toStringAsFixed(decimals),
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: 12, color: St.t54)),
        ),
      ],
    );
  }
}

/// Draha posuvniku pres celou sirku, aby licovala s textem nad ni.
class _FullTrack extends RoundedRectSliderTrackShape {
  const _FullTrack();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final h = sliderTheme.trackHeight ?? 3;
    return Rect.fromLTWH(offset.dx + 7, offset.dy + (parentBox.size.height - h) / 2, parentBox.size.width - 14, h);
  }
}

/// Hodnota posuvniku na pocitaci: kliknutim jde prepsat, Enter potvrdi.
class _ValueBox extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final int decimals;
  final ValueChanged<double> onChanged;
  const _ValueBox(this.value, this.min, this.max, this.decimals, this.onChanged);

  @override
  State<_ValueBox> createState() => _ValueBoxState();
}

class _ValueBoxState extends State<_ValueBox> {
  final _c = TextEditingController();
  final _f = FocusNode();
  bool _edit = false;

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus && _edit) _done();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _start() {
    _c.text = widget.value.toStringAsFixed(widget.decimals);
    _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
    setState(() => _edit = true);
    _f.requestFocus();
  }

  void _done() {
    final n = double.tryParse(_c.text.trim().replaceAll(',', '.'));
    setState(() => _edit = false);
    if (n != null) widget.onChanged(n.clamp(widget.min, widget.max).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final st = TextStyle(fontSize: 12, color: _edit ? St.text : St.t70);
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _edit ? null : _start,
        child: Container(
          width: 52,
          height: 22,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: St.card,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: _edit ? (St.light ? St.text : St.accent) : St.t10),
          ),
          child: _edit
              ? TextField(
                  controller: _c,
                  focusNode: _f,
                  style: st,
                  textAlign: TextAlign.end,
                  decoration: const InputDecoration.collapsed(hintText: ''),
                  onSubmitted: (_) => _f.unfocus(),
                )
              : Text(widget.value.toStringAsFixed(widget.decimals), maxLines: 1, style: st),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Text(tr(text).toUpperCase(),
            style: TextStyle(
                fontSize: 11,
                fontFamily: St.font,
                fontWeight: St.light ? FontWeight.w700 : FontWeight.w400,
                letterSpacing: 1.4,
                color: St.light ? St.t70 : St.t38)),
      );
}

void showToast(BuildContext context, String m) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 3)));
}

/// Dialog s vyberem barvy. Vrati barvu, -1 pri smazani, nebo null pri zruseni.
Future<int?> showColorDialog(BuildContext context, int initial, {bool deletable = false}) {
  var c = initial;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        int ch(int s) => (c >> s) & 255;
        Widget slider(String n, int s) => Row(children: [
              SizedBox(width: 18, child: Text(n)),
              Expanded(
                child: Slider(
                  value: ch(s).toDouble(),
                  min: 0,
                  max: 255,
                  onChanged: (v) => setS(() => c = (c & ~(255 << s)) | (v.round() << s)),
                ),
              ),
            ]);
        return AlertDialog(
          title: const Text('Barva'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(height: 48, color: Color(0xFF000000 | c)),
            slider('R', 16),
            slider('G', 8),
            slider('B', 0),
            // hex kod barvy, treba z jine aplikace
            TextField(
              controller: TextEditingController(text: hexOf(c)),
              decoration: const InputDecoration(labelText: 'Hex', isDense: true),
              onSubmitted: (v) {
                final n = int.tryParse(v.replaceAll('#', '').trim(), radix: 16);
                if (n != null) setS(() => c = n & 0xFFFFFF);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Zrušit')),
            if (deletable)
              TextButton(onPressed: () => Navigator.pop(ctx, -1), child: const Text('Smazat')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c), child: const Text('OK')),
          ],
        );
      },
    ),
  );
}

/// Ikona jazyku a zkratka zvoleneho. Kliknutim nabidka osmi jazyku.
class LangButton extends StatelessWidget {
  const LangButton({super.key});

  Future<void> _open(BuildContext context) async {
    if (deskUi) {
      final box = context.findRenderObject()! as RenderBox;
      return showContextMenu(context, box.localToGlobal(Offset(0, box.size.height)), [
        for (final l in kLangs) Cmd('${lang == l.$1 ? '✓ ' : ''}${l.$3}', () => Lang.set(l.$1)),
      ]);
    }
    final c = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF161616),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final l in kLangs)
              ListTile(
                key: ValueKey('lang_${l.$1}'),
                dense: true,
                leading: SizedBox(
                  width: 28,
                  child: Text(l.$2,
                      style: TextStyle(color: lang == l.$1 ? kAccent : Colors.white54, fontSize: 14, fontWeight: FontWeight.w900)),
                ),
                title: Text(l.$3, style: const TextStyle(color: Colors.white, fontSize: 16)),
                trailing: lang == l.$1 ? const Icon(Icons.check_rounded, color: kAccent) : null,
                onTap: () => Navigator.pop(ctx, l.$1),
              ),
          ]),
        ),
      ),
    );
    if (c != null) await Lang.set(c);
  }

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    return Semantics(
      button: true,
      label: tr('Jazyk'),
      child: GestureDetector(
        key: const ValueKey('lang'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(border: Border.all(color: Colors.white24, width: 1.2)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.translate_rounded, color: Colors.white, size: 17),
            const SizedBox(width: 7),
            Text(kLangs.firstWhere((l) => l.$1 == lang).$2,
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1)),
          ]),
        ),
      ),
    );
  }
}

/// Rada tlacitek, ktera se vzdy vejde cela: kdyz je moc siroka, trochu se zmensi. Nic neutika do strany.
class FitRow extends StatelessWidget {
  final double height;
  final List<Widget> children;
  const FitRow({super.key, required this.height, required this.children});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(
            height: height,
            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      );
}

/// Vsechny mrizky najednou s nahledem, sedm v rade.
class GridPicker extends StatelessWidget {
  final int selected, turn;
  final double picture; // vyska nahledu
  final Color accent, text;
  final ValueChanged<int> onPick;
  const GridPicker(
      {super.key,
      required this.selected,
      this.turn = 0,
      this.picture = 42,
      required this.accent,
      required this.text,
      required this.onPick});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var r = 0; r < kGridNames.length; r += 7)
          Row(children: [
            for (var i = r; i < r + 7; i++)
              Expanded(
                child: i >= kGridNames.length
                    ? const SizedBox()
                    : GestureDetector(
                        key: ValueKey('grid_$i'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onPick(i),
                        child: Column(children: [
                          Container(
                            width: picture * 0.75,
                            height: picture,
                            decoration: BoxDecoration(
                                color: const Color(0xFF161616),
                                border: Border.all(color: selected == i ? accent : Colors.white24, width: selected == i ? 2 : 1)),
                            child: CustomPaint(painter: GridPainter(i, turn, accent)),
                          ),
                          Container(
                            height: 15,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(kGridNames[i],
                                  maxLines: 1,
                                  style: TextStyle(color: selected == i ? accent : text, fontSize: 10, fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ]),
                      ),
              ),
          ]),
      ]);
}
