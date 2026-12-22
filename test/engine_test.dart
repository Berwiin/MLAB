import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:dithr/engine/algos.dart';
import 'package:dithr/engine/blue_noise.dart';
import 'package:dithr/engine/dither.dart';
import 'package:dithr/engine/dither_core.dart';
import 'package:dithr/engine/frame.dart';
import 'package:dithr/engine/edits.dart';
import 'package:dithr/engine/fx.dart';
import 'package:dithr/engine/fx_util.dart';
import 'package:dithr/engine/fx_turn.dart';
import 'package:dithr/engine/fx_film.dart';
import 'package:dithr/engine/grade.dart';
import 'package:dithr/engine/looks.dart';
import 'package:dithr/engine/mask.dart';
import 'package:dithr/engine/palettes.dart';
import 'package:dithr/engine/pipeline.dart';
import 'package:dithr/engine/screens.dart';
import 'package:dithr/engine/stickers.dart';
import 'package:dithr/engine/svg.dart';
import 'package:dithr/engine/timeline.dart';

/// Vodorovny barevny prechod pro testy.
Frame gradient(int w, int h) {
  final f = Frame.blank(w, h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      f.rgba[i] = (255 * x / (w - 1)).round();
      f.rgba[i + 1] = (255 * y / (h - 1)).round();
      f.rgba[i + 2] = 128;
      f.rgba[i + 3] = 255;
    }
  }
  return f;
}

Set<int> colorsOf(Frame f) {
  final out = <int>{};
  for (var i = 0; i < f.rgba.length; i += 4) {
    out.add((f.rgba[i] << 16) | (f.rgba[i + 1] << 8) | f.rgba[i + 2]);
  }
  return out;
}

void main() {
  test('kazdy algoritmus vraci jen barvy palety', () {
    final src = gradient(64, 48);
    final pal = kPalettes.firstWhere((p) => p.name == 'Game Boy').colors;
    for (var a = 0; a < kAlgos.length; a++) {
      if (kAlgos[a].kind == Kind.cmyk) continue;
      final out = ditherFrame(src, DitherCfg(algo: a, palette: pal));
      expect(out.w, 64);
      expect(colorsOf(out).difference(pal.toSet()), isEmpty, reason: kAlgos[a].name);
    }
  });

  test('vahy difuznich jader sedi s delitelem', () {
    for (final a in kAlgos.where((a) => a.kind == Kind.diffusion)) {
      final sum = a.kernel!.fold<int>(0, (s, k) => s + k[2]);
      if (a.name == 'Atkinson') {
        expect(sum, 6);
      } else {
        expect(sum, a.divisor, reason: a.name);
      }
    }
  });

  test('rastry drzi ton sede', () {
    for (final p in [Pat.dot, Pat.hex, Pat.cross, Pat.checker, Pat.wave, Pat.line]) {
      final fn = patternFn(p, 200, 200, 7, 30);
      var white = 0;
      for (var y = 0; y < 200; y++) {
        for (var x = 0; x < 200; x++) {
          if (0.3 + fn(x, y) - 0.5 >= 0.5) white++;
        }
      }
      expect(white / 40000, closeTo(0.3, 0.04), reason: p.name);
    }
  });

  test('CMYK halftone pouziva nejvys 16 kombinaci inkoustu', () {
    final out = ditherFrame(gradient(80, 60), DitherCfg(algo: algoIndex('CMYK halftone')));
    expect(colorsOf(out).length, lessThanOrEqualTo(16));
  });

  test('rotace a preklopeni', () {
    final f = gradient(30, 20);
    final r1 = rotateFlip(f, 1, false, false);
    expect([r1.w, r1.h], [20, 30]);
    final back = rotateFlip(rotateFlip(r1, 3, false, false), 0, false, false);
    expect(back.rgba, f.rgba);
    final twice = rotateFlip(rotateFlip(f, 0, true, false), 0, true, false);
    expect(twice.rgba, f.rgba);
  });

  test('pomer stran a vyrez', () {
    final p = Params(aspect: kAspects.indexWhere((a) => a.label == '1:1'), zoom: 2, panX: 1);
    final r = cropRect(400, 200, p);
    expect(r[2], closeTo(100, 0.01));
    expect(r[3], closeTo(100, 0.01));
    expect(r[0] + r[2], closeTo(400, 0.01));
  });

  test('parametry projdou JSONem beze ztraty', () {
    final p = Params(algo: 5, hue: 33, rot: 3, aspect: 2, custom: [0, 0xFFFFFF], fx: [FxItem('glow')]);
    final q = Params.fromJson(p.toJson());
    expect(q.toJson().toString(), p.toJson().toString());
  });

  test('hex paleta ze schranky', () {
    expect(parseHexPalette('#FF0000 00ff00\n0000FF deadbeefcafe'), [0xFF0000, 0x00FF00, 0x0000FF]);
    expect(paletteToText([0x000000, 0xABCDEF]), '#000000 #ABCDEF');
    expect(gradientPalette(0x000000, 0xFFFFFF, 3), [0x000000, 0x808080, 0xFFFFFF]);
  });

  test('SVG obsahuje cesty a rozmery', () {
    final grid = ditherFrame(gradient(20, 10), const DitherCfg(algo: 0));
    final svg = gridToSvg(grid, cell: 4);
    expect(svg, startsWith('<svg'));
    expect(svg, contains('width="80"'));
    expect(svg, contains('<path'));
  });

  test('cela pipeline vcetne efektu probehne', () {
    final src = gradient(120, 90);
    for (final d in kFx) {
      final p = Params(fx: [FxItem(d.id)], anim: 5);
      final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 120, 90, p, 240, phase: 0.5));
      expect(out.w, greaterThan(0), reason: d.id);
    }
  });

  test('maska: JSON, malovani a vyber barvy', () {
    final m = Mask(paint: Uint8List(kMaskRes * kMaskRes));
    paintMask(m.paint!, 0.5, 0.5, 10);
    expect(m.paint![64 * kMaskRes + 64], 255);
    expect(m.paint![0], 0);
    final back = Mask.fromJson(m.toJson());
    expect(back.paint, m.paint);

    final f = Frame.blank(2, 1);
    f.rgba.setAll(0, [224, 32, 30, 255, 20, 40, 230, 255]);
    final a = maskAlpha(Mask(useColor: true, color: 0xE0201E), f);
    expect(a[0], closeTo(1, 0.01));
    expect(a[1], closeTo(0, 0.01));
  });

  test('obracena maska ditheru necha puvodni fotku', () {
    final src = gradient(90, 90);
    final p = Params(ditherMask: Mask(invert: true));
    final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 90, 90, p, 90));
    expect(out.rgba[(45 * 90 + 45) * 4], closeTo(src.rgba[(45 * 90 + 45) * 4], 3));
  });

  test('efekt s maskou zmeni jen vybranou oblast', () {
    final src = gradient(64, 64);
    final paint = Uint8List(kMaskRes * kMaskRes);
    for (var y = 0; y < kMaskRes; y++) {
      for (var x = 0; x < kMaskRes ~/ 2; x++) {
        paint[y * kMaskRes + x] = 255;
      }
    }
    final it = FxItem('desat', mask: Mask(paint: paint));
    final p = Params(palette: kPalettes.indexWhere((e) => e.name == 'Pico 8'), fx: [it]);
    final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 64, 64, p, 64));
    bool gray(int x, int y) {
      final i = (y * out.w + x) * 4;
      return out.rgba[i] == out.rgba[i + 1] && out.rgba[i + 1] == out.rgba[i + 2];
    }
    var leftGray = 0, rightGray = 0;
    for (var y = 0; y < out.h; y++) {
      for (var x = 2; x < out.w ~/ 2 - 2; x++) {
        if (gray(x, y)) leftGray++;
      }
      for (var x = out.w ~/ 2 + 2; x < out.w - 2; x++) {
        if (gray(x, y)) rightGray++;
      }
    }
    expect(leftGray, greaterThan(rightGray));
  });

  test('blue noise maska je rovnomerna', () {
    final bn = blueNoise64();
    expect(bn.length, 4096);
    final hist = List<int>.filled(256, 0);
    for (final v in bn) {
      hist[v]++;
    }
    expect(hist.every((c) => c == 16), isTrue);
  });

  test('linearni svetlo vraci jen barvy palety', () {
    final src = gradient(60, 40);
    final pal = kPalettes.firstWhere((e) => e.name == 'Game Boy').colors;
    final p = Params(palette: kPalettes.indexWhere((e) => e.name == 'Game Boy'), linear: true);
    final g = renderGrid(RenderJob(Uint8List.fromList(src.rgba), 60, 40, p, 60));
    expect(colorsOf(g).difference(pal.toSet()), isEmpty);
  });

  test('vypnute barvy se nepouziji', () {
    final p = Params(palette: kPalettes.indexWhere((e) => e.name == 'Gray 4'), colorsOff: [1, 2]);
    expect(p.colors, [0x000000, 0xFFFFFF]);
    final q = Params(palette: 0, colorsOff: [0]);
    expect(q.colors.length, 2); // vzdy aspon dve barvy
  });

  test('modulator a zamek projdou JSONem', () {
    final it = FxItem('glow', locked: true, mods: {'radius': Mod(type: 2, min: 2, max: 30, speed: 3)});
    final back = FxItem.fromJson(it.toJson())!;
    expect(back.locked, isTrue);
    expect(back.mods['radius']!.speed, 3);
    expect(back.paramsAt(0.0)['radius'], closeTo(2, 0.01));
    expect(Params(fx: [it]).animated, isTrue);
  });

  test('vrstvy: ikona a vyrizly objekt prekryvaji pozadi', () {
    final src = gradient(80, 60);
    // objekt = leva polovina
    final subj = Uint8List(40 * 30);
    for (var y = 0; y < 30; y++) {
      for (var x = 0; x < 20; x++) {
        subj[y * 40 + x] = 255;
      }
    }
    final p = Params(
      palette: kPalettes.indexWhere((e) => e.name == 'Mono'),
      scene: [
        SceneLayer(id: 'a', type: 3, sticker: 'heart', scale: 2, x: 0.5, y: 0.5),
        SceneLayer(id: 'b', type: 0),
      ],
    );
    final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 80, 60, p, 80,
        extras: SceneExtras(subject: subj, sw: 40, sh: 30)));
    final plain = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 80, 60,
        Params(palette: kPalettes.indexWhere((e) => e.name == 'Mono')), 80));
    // vlevo je objekt nad ikonou, takze stejne jako bez vrstev
    final l = (30 * out.w + 5) * 4;
    expect(out.rgba[l], plain.rgba[l]);
    // vpravo prekryva ikona, objevi se barvy mimo cernobilou paletu
    expect(colorsOf(out).length, greaterThan(2));
  });

  test('vrstva projde JSONem', () {
    final l = SceneLayer(id: 'x', type: 1, text: 'Ahoj', font: 3, rotation: 15, pixel: true);
    final b = SceneLayer.fromJson(l.toJson());
    expect(b.text, 'Ahoj');
    expect(b.font, 3);
    expect(b.pixel, isTrue);
    final p = Params(scene: [l]);
    expect(Params.fromJson(p.toJson()).scene.single.rotation, 15);
  });

  test('vsechny nalepky jdou dekodovat', () {
    for (final st in kStickers) {
      final f = stickerFrame(st.id);
      expect(f, isNotNull, reason: st.id);
      expect(f!.w, 64);
    }
  });

  test('filmove nastroje: bez ditheru, vsechny vzhledy a filmove efekty probehnou', () {
    final src = Frame.blank(120, 90);
    for (var i = 0; i < src.rgba.length; i += 4) {
      final x = (i ~/ 4) % 120, y = (i ~/ 4) ~/ 120;
      src.rgba[i] = x * 2;
      src.rgba[i + 1] = 60 + y;
      src.rgba[i + 2] = 200 - x;
      src.rgba[i + 3] = 255;
    }
    for (var tool = 1; tool <= 3; tool++) {
      for (var l = -1; l < looksFor(tool).length; l++) {
        final p = Params(tool: tool, look: l, pixelSize: 1);
        final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 120, 90, p, 240));
        expect(out.w, 240, reason: 'tool $tool look $l');
      }
    }
    for (final d in kFx.where((d) => fxInKind(d, 'film') || fxInKind(d, 'texture'))) {
      final p = Params(tool: 1, look: 0, fx: [FxItem(d.id, move: true)]);
      final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 120, 90, p, 240, index: 3));
      expect(out.h, greaterThan(0), reason: d.id);
    }
  });

  test('stojici efekt vypada v kazdem snimku stejne', () {
    final src = Frame.blank(60, 40);
    for (var i = 0; i < src.rgba.length; i++) {
      src.rgba[i] = 128;
    }
    final p = Params(tool: 1, fx: [FxItem('fgrain')]);
    final a = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 60, 40, p, 60, index: 1));
    final b = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 60, 40, p, 60, index: 7));
    expect(a.rgba, b.rgba);
    expect(p.animated, isFalse);
    p.fx.first.move = true;
    expect(p.animated, isTrue);
  });

  test('krivky, urovne a HSL ve vychozim stavu nic nemeni', () {
    final f = Frame.blank(32, 8);
    for (var i = 0; i < f.rgba.length; i++) {
      f.rgba[i] = (i * 37) % 256;
    }
    final before = Uint8List.fromList(f.rgba);
    applyCurves(f, identityCurves());
    applyLevels(f, 0, 1, 1);
    applyHsl(f, identityHsl());
    for (var i = 0; i < f.rgba.length; i++) {
      if (i % 4 == 3) continue;
      expect((f.rgba[i] - before[i]).abs(), lessThanOrEqualTo(1), reason: 'pixel $i');
    }
    final lut = curveLut([0, 0.3, 0.6, 0.85, 1]);
    for (var k = 1; k < 256; k++) {
      expect(lut[k], greaterThanOrEqualTo(lut[k - 1]), reason: 'krivka musi byt rostouci');
    }
  });

  test('narovnani zachova rozmery a hotove upravy jdou postavit', () {
    final f = Frame.blank(40, 30);
    final g = straightenFrame(f, 12);
    expect(g.w, 40);
    expect(g.h, 30);
    expect(kGrainEdits.length, greaterThanOrEqualTo(100));
    final src = Frame.blank(60, 40);
    for (final e in kGrainEdits.take(8)) {
      final out = renderFrame(RenderJob(Uint8List.fromList(src.rgba), 60, 40, e.build(), 60));
      expect(out.w, 60, reason: e.name);
    }
  });

  test('datum ve vsech formatech', () {
    expect(dateText(28, 4, 1998, 0), "28 4 '98");
    expect(dateText(28, 4, 1998, 1), "'98 4 28");
    expect(dateText(28, 4, 1998, 2), '28.04.1998');
    expect(dateText(28, 4, 1998, 3), '1998 04 28');
  });

  test('viditelnost efektu a novy parametr projdou JSONem', () {
    final p = Params(tool: 3, look: 2, lookVar: 2, straighten: 4, fx: [FxItem('border', opacity: 0.5)]);
    p.curves[2] = 0.6;
    p.hsl[9] = 0.3;
    final q = Params.fromJson(p.toJson());
    expect(q.fx.first.opacity, 0.5);
    expect(q.lookVar, 2);
    expect(q.curves[2], 0.6);
    expect(q.hsl[9], 0.3);
    expect(q.straighten, 4);
  });

  test('strih videa: rozdeleni, duplikace, smazani, orez, rychlost', () {
    var c = wholeClip(10000);
    expect(seqLength(c), 10000);
    c = splitAt(c, 4000);
    expect(c.length, 2);
    expect(c[0].outMs, 4000);
    expect(c[1].inMs, 4000);
    expect(seqLength(c), 10000);
    expect(sourceMsAt(c, 4500), 4500);
    // prilis blizko okraje se nestrihne
    expect(splitAt(c, 4050).length, 2);
    c = duplicateClip(c, 0);
    expect(c.length, 3);
    expect(seqLength(c), 14000);
    expect(c[1].id == c[0].id, false);
    expect(sourceMsAt(c, 5000), 1000); // druha kopie prvniho klipu
    c = deleteClip(c, 1);
    expect(seqLength(c), 10000);
    c = moveClip(c, 1, 0);
    expect(c[0].inMs, 4000);
    expect(sourceMsAt(c, 0), 4000);
    c = trimClip(c, 0, 10000, inMs: 5000, outMs: 8000);
    expect(c[0].len, 3000);
    c = trimClip(c, 0, 10000, outMs: 20000);
    expect(c[0].outMs, 10000);
    c = setClipSpeed(c, 0, 2);
    expect(c[0].len, 2500);
    expect(sourceMsAt(c, 1000), 7000);
    c = reverseClip(c, 0);
    expect(sourceMsAt(c, 0), 9999);
    final r = splitAt([VClip(id: 'a', inMs: 0, outMs: 1000, reverse: true)], 300);
    expect(r[0].inMs, 700);
    expect(r[1].outMs, 700);
    expect(sourceMsAt(r, 0), 999);
    expect(sourceMsAt(r, 300), 699);
    final p = Params(clips: c);
    final q = Params.fromJson(p.toJson());
    expect(q.clips.length, c.length);
    expect(q.clips[0].reverse, true);
    expect(sanitizeClips([VClip(id: 'x', inMs: 9000, outMs: 99999)], 5000).first.outMs, 5000);
    expect(timecode(65500), '00:01:05:15');
  });

  test('otoceni efektu: 90 stupnu je presne, nezmenene pixely zustanou, vsechny smery probehnou', () {
    Frame pic() {
      final f = Frame.blank(37, 23);
      for (var i = 0; i < 37 * 23; i++) {
        f.rgba[i * 4] = (i * 7) & 255;
        f.rgba[i * 4 + 1] = (i * 13) & 255;
        f.rgba[i * 4 + 2] = (i * 29) & 255;
        f.rgba[i * 4 + 3] = 255;
      }
      return f;
    }

    // efekt, ktery nic nedela, nesmi zmenit ani pixel v zadnem uhlu
    for (final a in [30.0, 45.0, 90.0, 180.0, 213.0, 270.0]) {
      final f = pic();
      turned(f, a, (_) {});
      expect(f.rgba, pic().rgba);
    }
    // posun o 3 pixely doprava otoceny o 90 stupnu je posun o 3 pixely dolu
    void shift(Frame g) {
      final s = Uint8List.fromList(g.rgba);
      for (var y = 0; y < g.h; y++) {
        for (var x = 3; x < g.w; x++) {
          for (var k = 0; k < 4; k++) {
            g.rgba[(y * g.w + x) * 4 + k] = s[(y * g.w + x - 3) * 4 + k];
          }
        }
      }
    }

    final f = pic(), o = pic();
    turned(f, 90, shift);
    for (var y = 3; y < 23; y++) {
      for (var x = 0; x < 37; x++) {
        expect(f.rgba[(y * 37 + x) * 4], o.rgba[((y - 3) * 37 + x) * 4]);
      }
    }
    for (final d in kFx.where((d) => d.params.any((p) => p.key == 'dir'))) {
      for (final a in [45.0, 90.0, 200.0]) {
        final g = pic();
        applyFx(d, g, const FxCtx(), fxWith(d.id, {'dir': a}).params);
        expect(g.w, 37);
      }
    }
  });
}
