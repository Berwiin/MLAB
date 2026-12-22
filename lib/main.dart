import 'dart:ui';

import 'package:flutter/material.dart';

import 'ui/desk.dart';
import 'ui/home_page.dart';
import 'ui/lang.dart';
import 'ui/style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Lang.load();
  runApp(LangScope(child: const MLABApp()));
}

/// MLAB: ctyri nastroje (DITHR, GRAIN, INFRA, FILM) v jedne aplikaci.
class MLABApp extends StatelessWidget {
  const MLABApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: themeTick,
      builder: (context, _, __) => MaterialApp(
        title: 'MLAB',
        debugShowCheckedModeBanner: false,
        theme: St.theme(),
        scrollBehavior: const MLABScroll(),
        home: const HomePage(),
      ),
    );
  }
}

/// Telefon a tablet: seznamy jdou tahnout i pripojenou mysi. Pocitac se posouva
/// koleckem a posuvnikem jako kazdy jiny program.
class MLABScroll extends MaterialScrollBehavior {
  const MLABScroll();

  @override
  Set<PointerDeviceKind> get dragDevices =>
      deskUi ? super.dragDevices : PointerDeviceKind.values.toSet();
}
