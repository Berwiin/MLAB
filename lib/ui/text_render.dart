import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../engine/pipeline.dart';
import 'style.dart';

/// Vykresli textovou vrstvu na hlavnim isolate (systemova pisma iOS), tesne kolem textu.
Future<SceneBitmap> renderTextBitmap(SceneLayer l) async {
  const fs = 160.0;
  final family = kFonts[l.font.clamp(0, kFonts.length - 1).toInt()][1];
  final style = TextStyle(
    fontFamily: platformFont(family),
    fontSize: fs,
    fontWeight: l.bold ? FontWeight.w900 : FontWeight.w400,
    letterSpacing: l.spacing * fs,
    color: Color(0xFF000000 | l.color),
    height: 1.1,
  );
  final tp = TextPainter(
    text: TextSpan(text: l.text.isEmpty ? ' ' : l.text, style: style),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout();
  final w = max(1, tp.width.ceil() + 16);
  final h = max(1, tp.height.ceil() + 16);
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  tp.paint(canvas, const Offset(8, 8));
  final image = await rec.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  image.dispose();
  return SceneBitmap(data!.buffer.asUint8List(), w, h);
}
