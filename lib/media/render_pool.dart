import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../engine/frame.dart';
import '../engine/pipeline.dart';

/// Nekolik trvalych isolate pro video: kazdy snimek pocita jine jadro procesoru.
/// Pouziva ho prehravani, export i zive efekty ve fotaku.
class RenderPool {
  final int size;
  final _crew = <_Hand>[];
  bool _closed = false;

  RenderPool(this.size);

  /// Kolik snimku pocitat najednou. Jedno jadro zustane pro aplikaci.
  static int lanes({int most = 6}) => clampInt(Platform.numberOfProcessors - 1, 1, Platform.isAndroid || Platform.isIOS ? most : 8);

  Future<void> start() async {
    _crew.addAll(await Future.wait([for (var i = 0; i < size; i++) _Hand.start()]));
    if (_closed) close();
  }

  /// Nastaveni pro dalsi snimky. [even] orizne vysledek na sude rozmery (H.264).
  void setup(Params p, SceneExtras? extras, {bool even = false}) {
    for (final h in _crew) {
      h.send.send(_Setup(p, extras, even));
    }
  }

  Future<Frame> render(Frame src, {required int outW, required int index, required double time, required double phase}) {
    if (_closed || _crew.isEmpty) return Future.error('Ukončeno');
    final h = _crew.reduce((a, b) => b.waiting.length < a.waiting.length ? b : a);
    return h.render(src, outW, index, time, phase);
  }

  void close() {
    _closed = true;
    for (final h in _crew) {
      h.close();
    }
    _crew.clear();
  }
}

class _Hand {
  final Isolate iso;
  final ReceivePort rx;
  final SendPort send;
  final waiting = <int, Completer<Frame>>{};
  int _next = 0;
  _Hand(this.iso, this.rx, this.send);

  static Future<_Hand> start() async {
    final rx = ReceivePort();
    final ready = Completer<SendPort>();
    late _Hand hand;
    rx.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
      } else if (msg is _Done) {
        final c = hand.waiting.remove(msg.id);
        final d = msg.data;
        if (c == null) return;
        if (d == null) {
          c.completeError(msg.error ?? 'Chyba vykreslení');
        } else {
          c.complete(Frame(msg.w, msg.h, d.materialize().asUint8List()));
        }
      }
    });
    final iso = await Isolate.spawn(_poolMain, rx.sendPort);
    return hand = _Hand(iso, rx, await ready.future);
  }

  Future<Frame> render(Frame f, int outW, int index, double time, double phase) {
    final id = _next++;
    final c = waiting[id] = Completer<Frame>();
    send.send(_Task(id, TransferableTypedData.fromList([f.rgba]), f.w, f.h, outW, index, time, phase));
    return c.future;
  }

  void close() {
    iso.kill(priority: Isolate.immediate);
    rx.close();
    for (final c in waiting.values) {
      c.completeError('Ukončeno');
    }
    waiting.clear();
  }
}

class _Setup {
  final Params p;
  final SceneExtras? extras;
  final bool even;
  const _Setup(this.p, this.extras, this.even);
}

class _Task {
  final int id;
  final TransferableTypedData data;
  final int w, h, outW, index;
  final double time, phase;
  const _Task(this.id, this.data, this.w, this.h, this.outW, this.index, this.time, this.phase);
}

class _Done {
  final int id;
  final TransferableTypedData? data;
  final int w, h;
  final String? error;
  const _Done(this.id, this.data, this.w, this.h, [this.error]);
}

void _poolMain(SendPort out) {
  final rx = ReceivePort();
  out.send(rx.sendPort);
  _Setup? cfg;
  rx.listen((msg) {
    if (msg is _Setup) {
      cfg = msg;
    } else if (msg is _Task) {
      try {
        final c = cfg!;
        var f = renderFrame(RenderJob(msg.data.materialize().asUint8List(), msg.w, msg.h, c.p, msg.outW,
            index: msg.index, time: msg.time, phase: msg.phase, extras: c.extras, video: true));
        if (c.even) f = evenFrame(f);
        out.send(_Done(msg.id, TransferableTypedData.fromList([f.rgba]), f.w, f.h));
      } catch (e) {
        out.send(_Done(msg.id, null, 0, 0, e.toString()));
      }
    }
  });
}

/// H.264 vyzaduje sude rozmery.
Frame evenFrame(Frame f) {
  final w = f.w & ~1, h = f.h & ~1;
  if (w == f.w && h == f.h) return f;
  final out = Frame.blank(w, h);
  for (var y = 0; y < h; y++) {
    out.rgba.setRange(y * w * 4, (y + 1) * w * 4, f.rgba, y * f.w * 4);
  }
  return out;
}
