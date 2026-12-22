import 'package:flutter/material.dart' hide Text;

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
