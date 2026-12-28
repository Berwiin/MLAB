import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Co umi otevreny fotak. Zoom je vuci hlavnimu objektivu (0,5 = sirokouhly).
class CameraInfo {
  final double minZoom;
  final double maxZoom;
  final bool flash;
  final double minEv;
  final double maxEv;
  final bool hasFront;
  const CameraInfo(this.minZoom, this.maxZoom, this.flash, this.minEv, this.maxEv, this.hasFront);
}

/// Snimek zivého obrazu, vzdy na vysku tak, jak telefon stoji. RGBA.
class CameraPicture {
  final int w;
  final int h;
  final Uint8List rgba;
  final int turn; // jak je telefon otoceny: 0 na vysku, 1 a 3 na sirku
  final double? roll; // naklon ve stupnich doleva, null = telefon lezi
  final List<double>? pose; // 3 x 3 po radcich, z os telefonu do sveta, kde z miri nahoru
  final int poseRun; // zmeni se, kdyz mereni polohy zacalo znovu
  final bool gyro; // umi i otoceni kolem svisle osy
  const CameraPicture(this.w, this.h, this.rgba, this.turn, [this.roll, this.pose, this.poseRun = 0, this.gyro = false]);
}

class CameraFail implements Exception {
  final String code; // denied, none, busy
  final String message;
  const CameraFail(this.code, this.message);
  @override
  String toString() => message;
}

/// Fotak pres AVFoundation (iOS) a CameraX (Android).
class LiveCamera {
  static const _ch = MethodChannel('cz.m.live_camera');

  static Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw CameraFail(e.code, e.message ?? 'Fotoaparát se nepodařilo spustit');
    } on MissingPluginException {
      throw const CameraFail('none', 'Tohle zařízení nemá fotoaparát');
    }
  }

  static Future<CameraInfo> open({bool front = false}) async {
    final r = (await _call<Map>('open', {'front': front}))!;
    double d(String k) => (r[k] as num).toDouble();
    return CameraInfo(d('minZoom'), d('maxZoom'), r['flash'] == true, d('minEv'), d('maxEv'), r['hasFront'] == true);
  }

  /// Nejnovejsi snimek o sirce nejvys [width]. Null = od minule zadny novy neprisel.
  static Future<CameraPicture?> grab(int width) async {
    final r = await _call<Map>('grab', {'width': width});
    if (r == null) return null;
    return CameraPicture(r['w'] as int, r['h'] as int, r['rgba'] as Uint8List, (r['turn'] as int?) ?? 0,
        (r['roll'] as num?)?.toDouble(),
        (r['pose'] as List?)?.map((x) => (x as num).toDouble()).toList(),
        (r['poseRun'] as int?) ?? 0,
        r['gyro'] == true);
  }

  /// Vyfoti v plnem rozliseni do JPG. [flash]: 0 vypnuty, 1 automaticky, 2 zapnuty.
  static Future<void> capture(String path, {int flash = 0}) => _call<void>('capture', {'path': path, 'flash': flash});

  static Future<void> zoom(double z) => _call<void>('zoom', {'z': z});
  static Future<void> ev(double v) => _call<void>('ev', {'v': v});

  /// Kam se ostri ([fx], [fy]) a odkud se meri jas ([ex], [ey]), body obrazu 0..1, null = automaticky.
  /// [refocus] zaostri znovu, [remeter] zmeri znovu jas. Zamcene hodnoty uz fotak sam nemeni.
  static Future<void> meter(
          {double? fx,
          double? fy,
          double? ex,
          double? ey,
          bool refocus = true,
          bool remeter = true,
          bool afLock = false,
          bool aeLock = false,
          bool wbLock = false}) =>
      _call<void>('meter', {
        'fx': fx,
        'fy': fy,
        'ex': ex,
        'ey': ey,
        'refocus': refocus,
        'remeter': remeter,
        'afLock': afLock,
        'aeLock': aeLock,
        'wbLock': wbLock,
      });

  /// [keep]: fotak se hned zase otevre, poloha telefonu se meri dal.
  static Future<void> close({bool keep = false}) => _call<void>('close', {'keep': keep});
}
