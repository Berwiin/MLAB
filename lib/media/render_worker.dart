import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../engine/frame.dart';
import '../engine/pipeline.dart';

/// Trvaly isolate pro hlavni nahled.
///
/// Zdroj se do nej posle jen jednou (ne pri kazde zmene jako u compute) a pamatuje si
/// posledni pozadi. Kdyz se meni jen vrstvy (posun textu, zvetseni, otoceni), slozi se
/// jen vrstvy na ulozene pozadi, coz je radove rychlejsi nez cela pipeline.
/// Vysledek se vraci jako surove RGBA bez PNG, takze odpada i pomale kodovani.
class RenderWorker {
  Isolate? _iso;
  ReceivePort? _rx;
  SendPort? _send;
  Future<void>? _starting;
  final _waiting = <int, Completer<Frame>>{};
  int _next = 0;

  Future<void> _ensure() => _starting ??= _start();

  Future<void> _start() async {
    final rx = ReceivePort();
    _rx = rx;
    final ready = Completer<SendPort>();
    rx.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
        return;
      }
      if (msg is _Res) {
        final c = _waiting.remove(msg.id);
        if (c == null) return;
        if (msg.error != null || msg.data == null) {
          c.completeError(msg.error ?? 'Chyba vykreslení');
        } else {
          c.complete(Frame(msg.w, msg.h, msg.data!.materialize().asUint8List()));
        }
      }
    });
    _iso = await Isolate.spawn(_workerMain, rx.sendPort);
    _send = await ready.future;
  }

  Future<void> setSource(Frame f) async {
    await _ensure();
    _send!.send(_SetSource(f.rgba, f.w, f.h));
  }

  Future<void> setExtras(SceneExtras? e) async {
    await _ensure();
    _send!.send(_SetExtras(e));
  }

  Future<Frame> render(Params p, {int outW = 900, int index = 0, double time = 0, double phase = 0}) async {
    await _ensure();
    final id = ++_next;
    final c = Completer<Frame>();
    _waiting[id] = c;
    _send!.send(_Req(id, p, outW, index, time, phase));
    return c.future;
  }

  void dispose() {
    _iso?.kill(priority: Isolate.immediate);
    _rx?.close();
    for (final c in _waiting.values) {
      c.completeError('Ukončeno');
    }
    _waiting.clear();
  }
}

class _SetSource {
  final Uint8List rgba;
  final int w;
  final int h;
  const _SetSource(this.rgba, this.w, this.h);
}

class _SetExtras {
  final SceneExtras? extras;
  const _SetExtras(this.extras);
}

class _Req {
  final int id;
  final Params p;
  final int outW;
  final int index;
  final double time;
  final double phase;
  const _Req(this.id, this.p, this.outW, this.index, this.time, this.phase);
}

class _Res {
  final int id;
  final TransferableTypedData? data;
  final int w;
  final int h;
  final String? error;
  const _Res(this.id, this.data, this.w, this.h, this.error);
}

void _workerMain(SendPort out) {
  final rx = ReceivePort();
  out.send(rx.sendPort);
  Frame? src;
  SceneExtras? extras;
  String? baseKey;
  BaseOut? base;

  rx.listen((msg) {
    if (msg is _SetSource) {
      src = Frame(msg.w, msg.h, msg.rgba);
      baseKey = null;
      base = null;
      return;
    }
    if (msg is _SetExtras) {
      extras = msg.extras;
      baseKey = null;
      base = null;
      return;
    }
    if (msg is _Req) {
      try {
        final s = src;
        if (s == null) throw StateError('Chybí zdroj');
        final job = RenderJob(s.rgba, s.w, s.h, msg.p, msg.outW,
            index: msg.index, time: msg.time, phase: msg.phase, extras: extras);
        // klic pozadi: vsechno krome vrstev sceny
        final noScene = msg.p.clone()
          ..scene = []
          ..clips = [];
        final key = '${jsonEncode(noScene.toJson())}|${msg.outW}|${msg.index}|${msg.time}|${msg.phase}';
        var b = base;
        if (b == null || key != baseKey) {
          b = renderBase(job);
          base = b;
          baseKey = key;
        }
        final f = b.out.copy();
        composeScene(f, job, b.gw, b.subject);
        out.send(_Res(msg.id, TransferableTypedData.fromList([f.rgba]), f.w, f.h, null));
      } catch (e) {
        out.send(_Res(msg.id, null, 0, 0, e.toString()));
      }
    }
  });
}
