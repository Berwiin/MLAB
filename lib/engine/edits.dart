import 'fx.dart';
import 'looks.dart';
import 'pipeline.dart';

/// Hotova uprava (jako Edits v Labbetu): filtr, zrno, textury a svetlo na jedno klepnuti.
class EditDef {
  final String name;
  final String cat;
  final List<String> tags;
  final int look;
  final int template;
  const EditDef(this.name, this.cat, this.tags, this.look, this.template);

  /// Nastaveni upravy pro nastroj GRAIN.
  Params build() => _make(look, template);
}

/// Sablony upravy: kazdy filtr je ve ctyrech podobach.
const List<String> kEditTemplates = ['Čistý', 'Zrno', 'Rámeček', 'Světlo'];
const List<List<String>> _templateTags = [
  ['čisté'],
  ['zrno', 'prach'],
  ['rámeček', 'papír'],
  ['světlo', 'únik'],
];

/// Stitky nalady pro hledani a filtrovani.
const List<String> kEditTags = [
  'teplé',
  'studené',
  'vybledlé',
  'kontrastní',
  'jemné',
  'syté',
  'tlumené',
  'ČB',
  'zrno',
  'rámeček',
  'světlo',
];

List<String> lookTags(LookDef d) {
  final t = <String>[];
  if (d.bw) {
    t.add('ČB');
  } else {
    if (d.sat > 1.15) t.add('syté');
    if (d.sat < 0.8) t.add('tlumené');
  }
  if (d.warm > 0.2) t.add('teplé');
  if (d.warm < -0.15) t.add('studené');
  if (d.fade > 0.08) t.add('vybledlé');
  if (d.contrast > 0.2) t.add('kontrastní');
  if (d.contrast < 0) t.add('jemné');
  return t;
}

final List<EditDef> kGrainEdits = [
  for (var i = 0; i < kGrainLooks.length; i++)
    for (var t = 0; t < kEditTemplates.length; t++)
      EditDef('${kGrainLooks[i].name} ${kEditTemplates[t]}', kGrainLooks[i].cat,
          [...lookTags(kGrainLooks[i]), ..._templateTags[t]], i, t),
];

Params _make(int look, int t) {
  final p = Params(tool: 1, pixelSize: 1, look: look);
  switch (t) {
    case 1:
      p.fx = [
        fxWith('fgrain', {'amount': 0.42, 'size': 2.2}),
        fxWith('dust', {'amount': 0.3, 'tone': 0.6, 'variant': (look % 10).toDouble()}),
        fxWith('vignette', {'strength': 0.35, 'softness': 0.7}),
      ];
    case 2:
      const borders = [0, 1, 3, 4, 6, 7, 8, 9];
      p.fx = [
        fxWith('fgrain', {'amount': 0.25, 'size': 1.8}),
        fxWith('paper', {'variant': (look % 5).toDouble(), 'amount': 0.3}),
        fxWith('border', {'variant': borders[look % borders.length].toDouble(), 'size': 0.35}),
      ];
    case 3:
      p.fx = [
        fxWith('fgrain', {'amount': 0.2, 'size': 1.6}),
        fxWith('halation', {'thr': 0.6, 'radius': 14, 'intensity': 0.7}),
        fxWith('bloom', {'intensity': 0.4}),
        fxWith('leak', {'amount': 0.45, 'position': (look * 0.13) % 1, 'hue': (look % 3) * 0.35}),
      ];
    default:
      p.fx = [fxWith('fgrain', {'amount': 0.12, 'size': 1.3})];
  }
  return p;
}
