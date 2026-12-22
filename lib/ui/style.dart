import 'dart:io' show Platform;

import 'package:flutter/material.dart';

/// Pismo pro aktualni system. iOS ma Helvetica, Avenir a dalsi, Android jen sve
/// zakladni rodiny, proto se na Androidu nahradi nejpodobnejsi.
/// Telefon: fotak, video a vyber objektu. Na pocitaci jen fotky ze souboru.
bool get isMobile => Platform.isIOS || Platform.isAndroid;

String? platformFont(String? f) {
  if (f == null || f.isEmpty) return null;
  if (Platform.isWindows) {
    const win = {
      'Helvetica Neue': 'Segoe UI',
      'Avenir Next': 'Segoe UI Light',
      'Avenir Next Condensed': 'Arial Narrow',
      'Futura': 'Century Gothic',
      'DIN Condensed': 'Bahnschrift Condensed',
      'DIN Alternate': 'Bahnschrift',
      'Arial Rounded MT Bold': 'Arial Rounded MT Bold',
      'Gill Sans': 'Gill Sans MT',
      'Optima': 'Candara',
      'Copperplate': 'Copperplate Gothic Light',
      'Didot': 'Bodoni MT',
      'Bodoni 72': 'Bodoni MT',
      'Georgia': 'Georgia',
      'Baskerville': 'Baskerville Old Face',
      'Hoefler Text': 'Constantia',
      'Palatino': 'Palatino Linotype',
      'Rockwell': 'Rockwell',
      'Superclarendon': 'Cambria',
      'American Typewriter': 'Courier New',
      'Courier New': 'Courier New',
      'Menlo': 'Consolas',
      'Marker Felt': 'Segoe Print',
      'Chalkduster': 'Chiller',
      'Noteworthy': 'Segoe Print',
      'Snell Roundhand': 'Segoe Script',
    };
    return win[f] ?? 'Segoe UI';
  }
  if (!Platform.isAndroid) return f;
  const map = {
    'Helvetica Neue': 'sans-serif',
    'Avenir Next': 'sans-serif-light',
    'Avenir Next Condensed': 'sans-serif-condensed',
    'Futura': 'sans-serif-medium',
    'DIN Condensed': 'sans-serif-condensed',
    'DIN Alternate': 'sans-serif-light',
    'Arial Rounded MT Bold': 'sans-serif-medium',
    'Gill Sans': 'sans-serif',
    'Optima': 'sans-serif-light',
    'Copperplate': 'serif',
    'Didot': 'serif',
    'Bodoni 72': 'serif',
    'Georgia': 'serif',
    'Baskerville': 'serif',
    'Hoefler Text': 'serif',
    'Palatino': 'serif',
    'Rockwell': 'serif',
    'Superclarendon': 'serif',
    'American Typewriter': 'serif-monospace',
    'Courier New': 'monospace',
    'Menlo': 'monospace',
    'Marker Felt': 'casual',
    'Chalkduster': 'casual',
    'Noteworthy': 'casual',
    'Snell Roundhand': 'cursive',
  };
  return map[f] ?? 'sans-serif';
}

/// Zvysi se pri zmene nastroje, aplikace pak prestavi tema (i pro dalsi obrazovky a dialogy).
final themeTick = ValueNotifier<int>(0);

/// Ctyri nastroje MLAB. Ovladani je stejne, lisi se vzhled.
class ToolDef {
  final String name;
  final String tagline;
  final Color accent;
  final Color bg;
  const ToolDef(this.name, this.tagline, this.accent, this.bg);
}

const List<ToolDef> kTools = [
  ToolDef('DITHR', 'Dithering, glitch a pixel art', Color(0xFFC6F81F), Color(0xFF0B0B0D)),
  ToolDef('GRAIN', 'Analogový film, rámečky a textury', Color(0xFFD4FF3A), Color(0xFFF3F1EC)),
  ToolDef('INFRA', 'Infračervený film', Color(0xFFFF5C93), Color(0xFF0E0E10)),
  ToolDef('FILM', 'Filmové emulace a úpravy', Color(0xFFF5C84B), Color(0xFF0D0D0D)),
];

/// Aktualni vzhled editoru. Nastavi se pri vstupu do nastroje a cte se pri kazdem
/// vykresleni, takze stejne obrazovky vypadaji v kazdem nastroji jinak.
class St {
  static int tool = 0;
  static Color bg = const Color(0xFF0B0B0D);
  static Color panel = const Color(0xFF16161A);
  static Color card = const Color(0xFF1F1F25);
  static Color card2 = const Color(0xFF26262E);
  static Color selBg = const Color(0xFF2A2F14);
  static Color text = Colors.white;
  static Color accent = const Color(0xFFC6F81F);
  static Color onAccent = Colors.black;
  static bool light = false;
  static bool pixel = true; // pixelove ikony a tucne nadpisy (DITHR)
  static String? font; // pismo celeho editoru
  static String? serif; // doplnkove pismo pro podtitulky (GRAIN)
  static double radius = 20; // zaobleni panelu
  static double chipRadius = 0; // zaobleni prepinacu
  static FontWeight tabWeight = FontWeight.w900;
  static double tabSpacing = 2;
  static bool boxedTabs = false; // zalozky jako oramovane krabicky (GRAIN)

  static Color get t70 => text.withOpacity(0.7);
  static Color get t60 => text.withOpacity(0.6);
  static Color get t54 => text.withOpacity(0.54);
  static Color get t38 => text.withOpacity(0.38);
  static Color get t30 => text.withOpacity(0.3);
  static Color get t24 => text.withOpacity(0.24);
  static Color get t12 => text.withOpacity(0.12);
  static Color get t10 => text.withOpacity(0.1);
  static Color get cardA => card.withOpacity(0.94);

  /// Nazev nastroje pro horni listu.
  static String get name => kTools[tool].name;

  /// [dark] prepne GRAIN do tmaveho vzhledu (jako Dark Mode v Labbetu).
  static void apply(int t, {bool dark = false}) {
    _apply(t, dark);
    font = platformFont(font);
    serif = platformFont(serif);
  }

  static void _apply(int t, bool dark) {
    tool = t < 0 ? 0 : (t >= kTools.length ? kTools.length - 1 : t);
    if (tool == 1 && dark) {
      bg = const Color(0xFF101010);
      panel = const Color(0xFF181818);
      card = const Color(0xFF222222);
      card2 = const Color(0xFF2C2C2C);
      selBg = const Color(0xFF2C3313);
      text = const Color(0xFFF2F0EA);
      accent = const Color(0xFFD4FF3A);
      onAccent = const Color(0xFF111111);
      light = false;
      pixel = false;
      font = 'Helvetica Neue';
      serif = 'Georgia';
      radius = 28;
      chipRadius = 0;
      tabWeight = FontWeight.w500;
      tabSpacing = 0.6;
      boxedTabs = true;
      return;
    }
    switch (tool) {
      case 1: // GRAIN: svetly papir, cerny text, limetkove zvyrazneni v cernem ramecku
        bg = const Color(0xFFF3F1EC);
        panel = const Color(0xFFFFFFFF);
        card = const Color(0xFFF1EFEA);
        card2 = const Color(0xFFE6E3DC);
        selBg = const Color(0xFFF4FFC9);
        text = const Color(0xFF111111);
        accent = const Color(0xFFD4FF3A);
        onAccent = const Color(0xFF111111);
        light = true;
        pixel = false;
        font = 'Helvetica Neue';
        serif = 'Georgia';
        radius = 28;
        chipRadius = 0;
        tabWeight = FontWeight.w500;
        tabSpacing = 0.6;
        boxedTabs = true;
      case 2: // INFRA: tmave, tenke pismo, ruzova
        bg = const Color(0xFF0E0E10);
        panel = const Color(0xFF141416);
        card = const Color(0xFF1C1C20);
        card2 = const Color(0xFF26262B);
        selBg = const Color(0xFF3A1626);
        text = const Color(0xFFEDEDED);
        accent = const Color(0xFFFF5C93);
        onAccent = Colors.white;
        light = false;
        pixel = false;
        font = 'Avenir Next';
        serif = null;
        radius = 14;
        chipRadius = 18;
        tabWeight = FontWeight.w400;
        tabSpacing = 1.6;
        boxedTabs = false;
      case 3: // FILM: tmave, tenke pismo, zlute podtrzeni
        bg = const Color(0xFF0D0D0D);
        panel = const Color(0xFF121212);
        card = const Color(0xFF1A1A1A);
        card2 = const Color(0xFF242424);
        selBg = const Color(0xFF2E2810);
        text = const Color(0xFFF0F0F0);
        accent = const Color(0xFFF5C84B);
        onAccent = Colors.black;
        light = false;
        pixel = false;
        font = 'Avenir Next';
        serif = null;
        radius = 14;
        chipRadius = 6;
        tabWeight = FontWeight.w400;
        tabSpacing = 1.2;
        boxedTabs = false;
      default: // DITHR: puvodni pixelovy styl
        bg = const Color(0xFF0B0B0D);
        panel = const Color(0xFF16161A);
        card = const Color(0xFF1F1F25);
        card2 = const Color(0xFF26262E);
        selBg = const Color(0xFF2A2F14);
        text = Colors.white;
        accent = const Color(0xFFC6F81F);
        onAccent = Colors.black;
        light = false;
        pixel = true;
        font = null;
        serif = null;
        radius = 20;
        chipRadius = 0;
        tabWeight = FontWeight.w900;
        tabSpacing = 2;
        boxedTabs = false;
    }
  }

  /// Material tema odvozene z aktualniho vzhledu (posuvniky, prepinace, dialogy).
  static ThemeData theme() {
    final scheme = light
        ? ColorScheme.light(
            primary: text,
            onPrimary: panel,
            secondary: accent,
            onSecondary: onAccent,
            surface: panel,
            onSurface: text,
            secondaryContainer: accent,
            onSecondaryContainer: onAccent,
          )
        : ColorScheme.dark(
            primary: accent,
            onPrimary: onAccent,
            secondary: accent,
            onSecondary: onAccent,
            surface: panel,
            onSurface: text,
            secondaryContainer: selBg,
            onSecondaryContainer: text,
          );
    return ThemeData(
      useMaterial3: true,
      // na pocitaci hustsi ovladani a popisky az po chvilce, na telefonu velke plochy pro prst
      visualDensity: isMobile ? VisualDensity.standard : VisualDensity.compact,
      materialTapTargetSize: isMobile ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
      tooltipTheme: isMobile ? null : const TooltipThemeData(waitDuration: Duration(milliseconds: 450)),
      brightness: light ? Brightness.light : Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      fontFamily: font,
      dividerColor: t12,
      sliderTheme: SliderThemeData(
        activeTrackColor: light ? text : accent,
        inactiveTrackColor: t24,
        thumbColor: light ? text : accent,
        trackHeight: light ? 1.5 : 3,
        overlayColor: accent.withOpacity(0.15),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? onAccent : t54),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : t12),
        trackOutlineColor: WidgetStateProperty.all(light ? text : Colors.transparent),
      ),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: panel, dragHandleColor: t30),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        labelStyle: TextStyle(color: text, fontFamily: font),
        side: BorderSide(color: light ? text : t12),
      ),
    );
  }

  /// Nadpis nastroje v horni liste.
  static TextStyle titleStyle() {
    switch (tool) {
      case 1:
        return TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 22, letterSpacing: -0.5, color: text);
      case 2:
      case 3:
        return TextStyle(fontFamily: font, fontWeight: FontWeight.w300, fontSize: 20, letterSpacing: 5, color: text);
      default:
        return const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 3, fontSize: 20, color: Colors.white);
    }
  }
}
