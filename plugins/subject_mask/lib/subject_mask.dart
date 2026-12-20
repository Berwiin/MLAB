import 'package:flutter/services.dart';

class SubjectMaskResult {
  final Uint8List mask; // sedotonova maska, 255 = objekt
  final int width;
  final int height;
  final String method; // objekt (iOS 17+) nebo osoba (iOS 15 a 16)
  const SubjectMaskResult(this.mask, this.width, this.height, this.method);
}

class SubjectMask {
  static const _channel = MethodChannel('subject_mask');

  /// Najde hlavni objekt v obrazku (PNG nebo JPEG) a vrati masku zmensenou na [maxSide].
  static Future<SubjectMaskResult> detect(Uint8List image, {int maxSide = 512}) async {
    final r = await _channel.invokeMethod<Map>('detect', {'image': image, 'maxSide': maxSide});
    if (r == null) throw PlatformException(code: 'empty', message: 'Bez výsledku');
    return SubjectMaskResult(
      r['mask'] as Uint8List,
      r['width'] as int,
      r['height'] as int,
      r['method'] as String,
    );
  }
}
