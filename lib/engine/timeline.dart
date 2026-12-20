import 'dart:math';

/// Jeden klip na casove ose: usek zdrojoveho videa (jako v DaVinci Resolve).
class VClip {
  String id;
  int inMs; // zacatek ve zdrojovem videu
  int outMs; // konec ve zdrojovem videu
  double speed; // 0.25 az 4
  bool reverse; // prehrat pozpatku

  VClip({required this.id, required this.inMs, required this.outMs, this.speed = 1, this.reverse = false});

  /// Delka useku ve zdroji.
  int get srcLen => max(1, outMs - inMs);

  /// Delka klipu na casove ose (po zmene rychlosti).
  int get len => max(1, (srcLen / speed).round());

  VClip copy({String? id}) =>
      VClip(id: id ?? this.id, inMs: inMs, outMs: outMs, speed: speed, reverse: reverse);

  Map<String, dynamic> toJson() => {'id': id, 'in': inMs, 'out': outMs, 'speed': speed, 'rev': reverse};

  static VClip fromJson(Map<String, dynamic> j) => VClip(
        id: (j['id'] as String?) ?? newClipId(),
        inMs: ((j['in'] as num?) ?? 0).toInt(),
        outMs: ((j['out'] as num?) ?? 1).toInt(),
        speed: ((j['speed'] as num?) ?? 1).toDouble().clamp(0.25, 4.0).toDouble(),
        reverse: (j['rev'] as bool?) ?? false,
      );
}

int _ci(int v, int a, int b) => v < a ? a : (v > b ? b : v);

int _idSeq = 0;
String newClipId() => 'c${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}';

/// Nejkratsi klip, ktery jde vytvorit strihem nebo orezem.
const int kMinClipMs = 100;

/// Rychlosti nabizene v editoru.
const List<double> kClipSpeeds = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4];

/// Cele video jako jeden klip.
List<VClip> wholeClip(int durationMs) => [VClip(id: newClipId(), inMs: 0, outMs: max(1, durationMs))];

/// Opravi klipy po nacteni: vsechny musi lezet uvnitr videa a mit nejakou delku.
List<VClip> sanitizeClips(List<VClip> clips, int durationMs) {
  final d = max(1, durationMs);
  final out = <VClip>[];
  for (final c in clips) {
    final a = _ci(c.inMs, 0, d - 1);
    final b = _ci(c.outMs, a + 1, d);
    out.add(c.copy()
      ..inMs = a
      ..outMs = b);
  }
  return out.isEmpty ? wholeClip(d) : out;
}

/// Delka celeho strihu.
int seqLength(List<VClip> clips) {
  var t = 0;
  for (final c in clips) {
    t += c.len;
  }
  return t;
}

/// Zacatek klipu [i] na casove ose.
int clipStart(List<VClip> clips, int i) {
  var t = 0;
  for (var k = 0; k < i && k < clips.length; k++) {
    t += clips[k].len;
  }
  return t;
}

/// Klip pod casem [seqMs] a posun od jeho zacatku.
({int index, int offset}) clipAt(List<VClip> clips, int seqMs) {
  if (clips.isEmpty) return (index: -1, offset: 0);
  var t = 0;
  for (var i = 0; i < clips.length; i++) {
    final l = clips[i].len;
    if (seqMs < t + l) return (index: i, offset: max(0, seqMs - t));
    t += l;
  }
  final last = clips.length - 1;
  return (index: last, offset: clips[last].len - 1);
}

/// Cas ve zdrojovem videu pro cas [seqMs] na casove ose.
int sourceMsAt(List<VClip> clips, int seqMs) {
  final at = clipAt(clips, seqMs);
  if (at.index < 0) return max(0, seqMs);
  final c = clips[at.index];
  final s = _ci((at.offset * c.speed).round(), 0, c.srcLen - 1);
  return c.reverse ? c.outMs - 1 - s : c.inMs + s;
}

/// Strih (Blade) v case [seqMs]. Kdyz by vznikl prilis kratky kus, nic se nestane.
List<VClip> splitAt(List<VClip> clips, int seqMs) {
  final at = clipAt(clips, seqMs);
  if (at.index < 0) return clips;
  final c = clips[at.index];
  if (at.offset < kMinClipMs || c.len - at.offset < kMinClipMs) return clips;
  final s = (at.offset * c.speed).round();
  final a = c.copy(id: newClipId());
  final b = c.copy(id: newClipId());
  if (c.reverse) {
    // pozpatku: prvni kus je konec zdroje
    a.inMs = c.outMs - s;
    b.outMs = c.outMs - s;
  } else {
    a.outMs = c.inMs + s;
    b.inMs = c.inMs + s;
  }
  return [...clips.sublist(0, at.index), a, b, ...clips.sublist(at.index + 1)];
}

/// Kopie klipu hned za nim.
List<VClip> duplicateClip(List<VClip> clips, int i) {
  if (i < 0 || i >= clips.length) return clips;
  return [...clips.sublist(0, i + 1), clips[i].copy(id: newClipId()), ...clips.sublist(i + 1)];
}

/// Smaze klip a mezeru zavre (Ripple delete). Posledni klip zustane.
List<VClip> deleteClip(List<VClip> clips, int i) {
  if (clips.length <= 1 || i < 0 || i >= clips.length) return clips;
  return [...clips.sublist(0, i), ...clips.sublist(i + 1)];
}

/// Presune klip z [from] na pozici [to] (index v novem poradi).
List<VClip> moveClip(List<VClip> clips, int from, int to) {
  if (from < 0 || from >= clips.length) return clips;
  final list = [...clips];
  final c = list.removeAt(from);
  list.insert(_ci(to, 0, list.length), c);
  return list;
}

/// Orez zacatku nebo konce klipu ve zdroji. Hodnoty se drzi uvnitr videa.
List<VClip> trimClip(List<VClip> clips, int i, int durationMs, {int? inMs, int? outMs}) {
  if (i < 0 || i >= clips.length) return clips;
  final c = clips[i].copy();
  final d = max(kMinClipMs + 1, durationMs);
  if (inMs != null) c.inMs = _ci(inMs, 0, c.outMs - kMinClipMs);
  if (outMs != null) c.outMs = _ci(outMs, c.inMs + kMinClipMs, d);
  return [...clips.sublist(0, i), c, ...clips.sublist(i + 1)];
}

/// Zmena rychlosti klipu.
List<VClip> setClipSpeed(List<VClip> clips, int i, double speed) {
  if (i < 0 || i >= clips.length) return clips;
  final c = clips[i].copy()..speed = speed.clamp(0.25, 4.0).toDouble();
  return [...clips.sublist(0, i), c, ...clips.sublist(i + 1)];
}

/// Prehrat klip pozpatku nebo zase dopredu.
List<VClip> reverseClip(List<VClip> clips, int i) {
  if (i < 0 || i >= clips.length) return clips;
  final c = clips[i].copy()..reverse = !clips[i].reverse;
  return [...clips.sublist(0, i), c, ...clips.sublist(i + 1)];
}

/// Casovy kod HH:MM:SS:FF jako v DaVinci Resolve.
String timecode(int ms, {int fps = 30}) {
  final m = max(0, ms);
  final f = ((m % 1000) * fps / 1000).floor();
  final s = m ~/ 1000;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two((s ~/ 60) % 60)}:${two(s % 60)}:${two(f)}';
}

/// Kratky popis delky, napr. 3,4 s nebo 1:05.
String shortDuration(int ms) {
  final s = ms / 1000;
  if (s < 60) return '${s.toStringAsFixed(1).replaceAll('.', ',')} s';
  final t = s.round();
  return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
}
