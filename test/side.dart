import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rady, ktere utikaji za pravy okraj. Jezdit do strany smi jen pas s nahledy (ma vedle sebe tlacitko Vše).
List<String> sideways(WidgetTester t) {
  final bad = <String>[];
  for (final e in find.byType(Scrollable).evaluate()) {
    final s = (e as StatefulElement).state as ScrollableState;
    if (s.axisDirection != AxisDirection.right || !s.position.hasContentDimensions) continue;
    if (s.position.maxScrollExtent <= 1) continue;
    var ok = false;
    final where = <String>[];
    e.visitAncestorElements((a) {
      final k = a.widget.key;
      if (k is ValueKey<String>) where.add(k.value);
      if (a.widget is TabBarView || a.widget is PageView || a.widget is EditableText) ok = true;
      return a.widget is! Scaffold;
    });
    if (where.any((k) => k == 'fxlist' || k.startsWith('looks_'))) ok = true;
    if (!ok) bad.add('${s.position.maxScrollExtent.round()} px ${where.take(3).join(' < ')}');
  }
  return bad;
}

/// Nejmensi pismo na obrazovce po zmenseni, at se rady nesrazi do necitelna.
(double, String) smallestText(WidgetTester t) {
  var best = (99.0, '');
  for (final e in find.byType(RichText).hitTestable().evaluate()) {
    final w = e.widget as RichText;
    final s = w.text.toPlainText();
    final size = w.text.style?.fontSize;
    if (size == null || s.trim().length < 2 || w.text.style?.fontFamily == 'MaterialIcons') continue;
    final b = e.renderObject! as RenderBox;
    final k = b.getTransformTo(null).getMaxScaleOnAxis();
    if (size * k < best.$1) best = (size * k, s);
  }
  return best;
}

/// Zalozky editoru v telefonu.
int tabCount(WidgetTester t) => DefaultTabController.of(t.element(find.byType(TabBarView))).length;

