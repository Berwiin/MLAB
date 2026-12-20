import 'package:flutter/material.dart';

import 'media/media.dart';
import 'ui/home_page.dart';
import 'ui/style.dart';

void main() {
  initDesktopVideo(); // video na Macu a Windows
  runApp(const MLABApp());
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
        home: const HomePage(),
      ),
    );
  }
}
