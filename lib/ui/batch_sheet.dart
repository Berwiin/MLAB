import 'package:flutter/material.dart' hide Text;
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'lang.dart';
import '../media/media.dart';
import 'model.dart';
import 'widgets.dart';
import 'style.dart';

/// Davkove zpracovani: vsechny vybrane fotky s aktualnim nastavenim rovnou do Fotek.
class BatchSheet extends StatefulWidget {
  final EditorModel m;
  final List<XFile> files;
  const BatchSheet(this.m, this.files, {super.key});

  @override
  State<BatchSheet> createState() => _BatchSheetState();
}

class _BatchSheetState extends State<BatchSheet> {
  double width = 2048;
  bool running = false;
  bool cancel = false;
  bool finished = false;
  int done = 0;
  int failed = 0;
  String? lastError;

  Future<void> _run() async {
    setState(() {
      running = true;
      cancel = false;
      finished = false;
      done = 0;
      failed = 0;
      lastError = null;
    });
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    final params = widget.m.p.clone();
    final outW = width.round();
    try {
      for (var i = 0; i < widget.files.length; i++) {
        if (cancel) break;
        try {
          final bytes = await widget.files[i].readAsBytes();
          final f = await renderStillToFile(bytes: bytes, params: params, outW: outW);
          await Gal.putImage(f.path);
          try {
            await f.delete();
          } catch (_) {}
        } catch (e) {
          failed++;
          lastError = e.toString();
        }
        if (mounted) setState(() => done = i + 1);
      }
    } finally {
      try {
        await WakelockPlus.disable();
      } catch (_) {}
      if (mounted) {
        setState(() {
          running = false;
          finished = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.files.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Dávka: {0} fotek', [total]),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              'Každá fotka se zpracuje s aktuálním nastavením a uloží jako PNG do Fotek.',
              style: TextStyle(fontSize: 12, color: St.t54),
            ),
            const SizedBox(height: 8),
            LSlider('Šířka (px)', width, 720, 4096, (v) => setState(() => width = v), decimals: 0),
            const SizedBox(height: 8),
            if (running) ...[
              LinearProgressIndicator(value: total == 0 ? null : done / total),
              const SizedBox(height: 6),
              Text(tr('{0} z {1}', [done, total]), style: TextStyle(fontSize: 12, color: St.t54)),
              const SizedBox(height: 6),
              OutlinedButton(
                  onPressed: () => setState(() => cancel = true), child: const Text('Zastavit')),
            ] else if (finished) ...[
              Text(
                tr('Hotovo: uloženo {0}, chyb {1}.', [done - failed, failed]),
                style: const TextStyle(fontSize: 14),
              ),
              if (lastError != null)
                Text(lastError!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Zavřít')),
            ] else
              FilledButton(onPressed: total == 0 ? null : _run, child: const Text('Spustit')),
          ],
        ),
      ),
    );
  }
}
