import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

/// Rozmery (po otoceni), delka a snimky za sekundu (0 = nezname).
class VideoMeta {
  final int w;
  final int h;
  final int ms;
  final double fps;
  const VideoMeta(this.w, this.h, this.ms, [this.fps = 0]);
}

/// Snimek jako RGBA.
class VideoPicture {
  final int w;
  final int h;
  final Uint8List rgba;
  const VideoPicture(this.w, this.h, this.rgba);
}

class VideoFramesException implements Exception {
  final String message;
  const VideoFramesException(this.message);
  @override
  String toString() => 'Exception: $message';
}

/// Snimky z videa. iOS, macOS a Android pres MethodChannel, Windows pres dart:ffi na pozadi.
class VideoFrames {
  static const _channel = MethodChannel('cz.m.video_frames');

  static Future<VideoMeta> open(String path) async {
    if (Platform.isWindows) return Isolate.run(() => _winOpen(path));
    try {
      final r = await _channel.invokeMethod<Map>('open', {'path': path});
      return VideoMeta(r!['w'] as int, r['h'] as int, r['ms'] as int, (r['fps'] as num? ?? 0).toDouble());
    } on PlatformException catch (e) {
      throw VideoFramesException(e.message ?? 'Video se nepodařilo otevřít');
    }
  }

  static Future<VideoPicture> frame(String path, int ms, int maxW, {bool seq = false}) async {
    if (Platform.isWindows) return Isolate.run(() => _winFrame(path, ms, maxW));
    try {
      final r = await _channel.invokeMethod<Map>('frame', {'path': path, 'ms': ms, 'maxW': maxW, 'seq': seq});
      return VideoPicture(r!['w'] as int, r['h'] as int, r['rgba'] as Uint8List);
    } on PlatformException catch (e) {
      throw VideoFramesException(e.message ?? 'Snímek z videa se nepodařilo načíst');
    }
  }

  static Future<void> close() async {
    if (Platform.isWindows) return Isolate.run(() => _Win().close());
    await _channel.invokeMethod<void>('close');
  }
}

/// Ukladani MP4 pres enkoder systemu (MediaCodec, AVAssetWriter, Media Foundation).
class SystemMp4 {
  static Future<void> start(
      {required String path, required int width, required int height, required int fps, required int bitrate}) async {
    if (!Platform.isWindows) {
      return _native('encStart', {'path': path, 'w': width, 'h': height, 'fps': fps, 'bitrate': bitrate});
    }
    final err = await Isolate.run(() => _winEncStart(path, width, height, fps, bitrate));
    if (err != null) throw VideoFramesException(err);
  }

  static Future<void> addFrame(Uint8List rgba) async {
    if (!Platform.isWindows) return _native('encFrame', {'rgba': rgba});
    final data = TransferableTypedData.fromList([rgba]);
    final err = await Isolate.run(() => _winEncFrame(data));
    if (err != null) throw VideoFramesException(err);
  }

  static Future<void> finish() async {
    if (!Platform.isWindows) return _native('encFinish', null);
    final err = await Isolate.run(() {
      final w = _Win();
      return w.encFinish() == 1 ? null : 'MP4 se nepodařilo uložit (${w.code})';
    });
    if (err != null) throw VideoFramesException(err);
  }

  static Future<void> _native(String method, Object? args) async {
    try {
      await VideoFrames._channel.invokeMethod<void>(method, args);
    } on PlatformException catch (e) {
      throw VideoFramesException(e.message ?? 'MP4 se nepodařilo uložit');
    }
  }
}

class _Win {
  static final _lib = DynamicLibrary.open('video_frames.dll');
  final error = _lib.lookupFunction<Int32 Function(), int Function()>('vf_error');
  final open = _lib.lookupFunction<Int32 Function(Pointer<Utf16>, Pointer<Int32>),
      int Function(Pointer<Utf16>, Pointer<Int32>)>('vf_open');
  final frame = _lib.lookupFunction<Pointer<Uint8> Function(Pointer<Utf16>, Int64, Int32, Pointer<Int32>),
      Pointer<Uint8> Function(Pointer<Utf16>, int, int, Pointer<Int32>)>('vf_frame');
  final free = _lib.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>('vf_free');
  final close = _lib.lookupFunction<Void Function(), void Function()>('vf_close');
  final encStart = _lib.lookupFunction<Int32 Function(Pointer<Utf16>, Int32, Int32, Int32, Int32),
      int Function(Pointer<Utf16>, int, int, int, int)>('vf_enc_start');
  final encFrame =
      _lib.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('vf_enc_frame');
  final encFinish = _lib.lookupFunction<Int32 Function(), int Function()>('vf_enc_finish');

  /// Kod chyby Windows, napr. 0xC00D5212 (chybi kodek).
  String get code => '0x${(error() & 0xFFFFFFFF).toRadixString(16).toUpperCase().padLeft(8, '0')}';

  VideoFramesException openError() {
    final c = error() & 0xFFFFFFFF;
    // chybejici dekoder: nejcasteji HEVC z iPhonu
    if (c == 0xC00D5212 || c == 0xC00D36B4 || c == 0xC00D36C4) {
      return const VideoFramesException(
          'Windows nemá kodek pro tohle video. U videí z iPhonu nainstaluj z Microsoft Store „Rozšíření pro video HEVC“.');
    }
    return VideoFramesException('Video se nepodařilo otevřít ($code)');
  }
}

VideoMeta _winOpen(String path) {
  final w = _Win();
  return using((a) {
    final info = a<Int32>(4);
    if (w.open(path.toNativeUtf16(allocator: a), info) != 1) throw w.openError();
    return VideoMeta(info[0], info[1], info[2], info[3] / 1000);
  });
}

VideoPicture _winFrame(String path, int ms, int maxW) {
  final w = _Win();
  return using((a) {
    final info = a<Int32>(2);
    final p = w.frame(path.toNativeUtf16(allocator: a), ms, maxW, info);
    if (p == nullptr) throw VideoFramesException('Snímek z videa se nepodařilo načíst (${w.code})');
    try {
      return VideoPicture(info[0], info[1], Uint8List.fromList(p.asTypedList(info[0] * info[1] * 4)));
    } finally {
      w.free(p);
    }
  });
}

String? _winEncStart(String path, int width, int height, int fps, int bitrate) {
  final w = _Win();
  return using((a) {
    final ok = w.encStart(path.toNativeUtf16(allocator: a), width, height, fps, bitrate) == 1;
    return ok ? null : 'MP4 se nepodařilo vytvořit (${w.code})';
  });
}

String? _winEncFrame(TransferableTypedData data) {
  final w = _Win();
  final bytes = data.materialize().asUint8List();
  final p = malloc<Uint8>(bytes.length);
  try {
    p.asTypedList(bytes.length).setAll(0, bytes);
    return w.encFrame(p) == 1 ? null : 'Snímek se nepodařilo uložit do MP4 (${w.code})';
  } finally {
    malloc.free(p);
  }
}
