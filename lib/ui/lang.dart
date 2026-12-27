import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart' as mat;
import 'package:flutter/widgets.dart' hide Text;

import '../l10n.dart';
import 'model.dart';

export '../l10n.dart';

/// Prepinani jazyka. Vychozi je podle systemu, kdyz ho MLAB umi, jinak anglictina.
class Lang {
  static final tick = ValueNotifier<int>(0);

  static Future<File> _file() async => File('${(await EditorModel.dataDir()).path}/mlab_lang.txt');

  static bool knows(String code) => kLangs.any((l) => l.$1 == code);

  static Future<void> load() async {
    final sys = PlatformDispatcher.instance.locale.languageCode;
    lang = knows(sys) ? sys : 'en';
    try {
      final f = await _file();
      if (await f.exists()) {
        final saved = (await f.readAsString()).trim();
        if (knows(saved)) lang = saved;
      }
    } catch (_) {}
  }

  static Future<void> set(String code) async {
    if (lang == code || !knows(code)) return;
    lang = code;
    tick.value++;
    try {
      await (await _file()).writeAsString(code);
    } catch (_) {}
  }
}

/// Kdo zavola [LangScope.watch], prekresli se pri zmene jazyka (i kdyz je const).
class LangScope extends InheritedNotifier<ValueNotifier<int>> {
  LangScope({super.key, required super.child}) : super(notifier: Lang.tick);

  static void watch(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LangScope>();
}

/// Text, ktery se sam prelozi. V lib/ui nahrazuje Text z Flutteru.
class Text extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  const Text(this.data, {super.key, this.style, this.textAlign, this.maxLines, this.overflow, this.softWrap});

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    return mat.Text(tr(data),
        style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow, softWrap: softWrap);
  }
}
