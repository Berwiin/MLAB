import 'dart:math';

/// Poloha telefonu v prostoru. Radky matice jsou osy sveta (z = nahoru) v souradnicich telefonu
/// (x = doprava, y = nahoru po obrazovce, z = z obrazovky k ocim), takze m * smer v telefonu = smer ve svete.
class Pose {
  final List<double> m; // 3 x 3 po radcich
  final int run; // natoceni kolem svisle osy se da porovnat jen v ramci jednoho mereni
  final bool gyro; // false = telefon neumi zmerit otoceni kolem svisle osy
  const Pose(this.m, {this.run = 0, this.gyro = true});

  static Pose? read(Object? o, {int run = 0, bool gyro = true}) {
    if (o is! List || o.length != 9) return null;
    final l = [for (final x in o) (x as num).toDouble()];
    return l.any((x) => !x.isFinite) ? null : Pose(l, run: run, gyro: gyro);
  }

  /// Poloha z uhlu ve stupnich: [yaw] doleva kolem svisle osy, [pitch] objektiv nad obzor, [roll] telefon doleva.
  factory Pose.angles(double yaw, double pitch, double roll, {int run = 0, bool gyro = true}) {
    final a = yaw * pi / 180, e = pitch * pi / 180, r = roll * pi / 180;
    // objektiv miri na sever, pak se zvedne a natoci
    final f = [-sin(a) * cos(e), cos(a) * cos(e), sin(e)];
    final u0 = [sin(a) * sin(e), -cos(a) * sin(e), cos(e)];
    final r0 = [cos(a), sin(a), 0.0];
    final x = [for (var i = 0; i < 3; i++) r0[i] * cos(r) + u0[i] * sin(r)];
    final y = [for (var i = 0; i < 3; i++) u0[i] * cos(r) - r0[i] * sin(r)];
    return Pose([for (var i = 0; i < 3; i++) ...[x[i], y[i], -f[i]]], run: run, gyro: gyro);
  }

  double get upX => m[6];
  double get upY => m[7];
  double get upZ => m[8];

  /// Kam miri objektiv ve svete. Predni fotak kouka na druhou stranu.
  List<double> look(bool front) => front ? [m[2], m[5], m[8]] : [-m[2], -m[5], -m[8]];

  /// Objektiv nad obzorem (+) nebo pod nim (-), stupne.
  double pitch(bool front) => _asin(look(front)[2]);

  /// Naklon telefonu doleva od polohy na vysku. Null, kdyz telefon skoro lezi a uhel nejde urcit.
  double? get roll => sqrt(upX * upX + upY * upY) < 0.3 ? null : atan2(upX, upY) * 180 / pi;

  /// Stejna poloha otocena kolem svisle osy.
  Pose turned(double deg, {int? run, bool? gyro}) {
    final c = cos(deg * pi / 180), s = sin(deg * pi / 180);
    return Pose([
      for (var i = 0; i < 3; i++) c * m[i] - s * m[3 + i],
      for (var i = 0; i < 3; i++) s * m[i] + c * m[3 + i],
      m[6], m[7], m[8],
    ], run: run ?? this.run, gyro: gyro ?? this.gyro);
  }
}

double _asin(double x) => asin(x.clamp(-1.0, 1.0).toDouble()) * 180 / pi;

/// Uhel do -180 az 180.
double wrapDeg(double d) => d - 360 * ((d + 180) / 360).floorToDouble();

/// O kolik je telefon otoceny kolem svisle osy proti [ref], doleva kladne.
double yawBetween(Pose now, Pose ref, bool front) {
  final a = now.look(front), b = ref.look(front);
  // skoro kolmo dolu nebo nahoru smer objektivu nic nerika, pocita se s celym telefonem
  if (a[2].abs() > 0.94 || b[2].abs() > 0.94) {
    double dot(int i, int j) => now.m[i * 3] * ref.m[j * 3] + now.m[i * 3 + 1] * ref.m[j * 3 + 1] + now.m[i * 3 + 2] * ref.m[j * 3 + 2];
    return atan2(dot(1, 0) - dot(0, 1), dot(0, 0) + dot(1, 1)) * 180 / pi;
  }
  return wrapDeg((atan2(a[1], a[0]) - atan2(b[1], b[0])) * 180 / pi);
}

/// Vodovaha: odchylka do strany (+ = prava strana je vys) a dopredu (+ = objektiv miri nad rovinu).
/// Pri foceni kolmo dolu nebo nahoru je nula, kdyz telefon lezi rovne.
(double, double) levelOf(Pose p, int turn, bool front) {
  final (rx, ry) = const [(1.0, 0.0), (0.0, -1.0), (-1.0, 0.0), (0.0, 1.0)][turn % 4];
  final el = p.pitch(front), r = p.roll;
  if (el.abs() < 45 && r != null) return (wrapDeg(r - turn * 90), el);
  // smer nahoru v hledacku je smer doprava otoceny o ctvrtku
  return (_asin(p.upX * rx + p.upY * ry), _asin(p.upX * -ry + p.upY * rx));
}

/// Porovnani s ulozenym uhlem.
class TiltGuide {
  final double pitch; // o kolik miri objektiv vys nez minule
  final double? roll; // o kolik je telefon vic doleva, null = kouka kolmo dolu nebo nahoru
  final double aim; // celkova odchylka smeru objektivu, bez otoceni dokola
  final double markX, markY; // kde je v hledacku spravny smer, stupne, y dolu
  final double? turned; // otoceni od posledni fotky, null = neda se zmerit
  final double? toGo; // pri foceni dokola: kolik chybi do kroku, + = jeste dal
  final bool level; // naklon sedi
  final bool stepOk; // pootoceni sedi, nebo se nehlida
  const TiltGuide(this.pitch, this.roll, this.aim, this.markX, this.markY, this.turned, this.toGo, this.level, this.stepOk);

  bool get ready => level && stepOk;

  /// [orbit] = foti se dokola, otoceni kolem svisle osy se nehlida, jen se meri po [step] stupnich (0 = nemeri).
  static TiltGuide of(Pose now, Pose ref, {required bool front, required bool orbit, double step = 0, double tol = 1}) {
    final known = now.gyro && ref.gyro && now.run == ref.run;
    final yaw = yawBetween(now, ref, front);
    // cil: stejny sklon jako minule, u foceni dokola natoceny za telefonem
    final t = (orbit || !known ? ref.turned(yaw) : ref).look(front);
    final l = now.look(front);
    final aim = acos((t[0] * l[0] + t[1] * l[1] + t[2] * l[2]).clamp(-1.0, 1.0).toDouble()) * 180 / pi;
    double dev(int i) => now.m[i] * t[0] + now.m[3 + i] * t[1] + now.m[6 + i] * t[2];
    final z = front ? dev(2) : -dev(2);
    final x = atan2(dev(0), z) * 180 / pi, y = -atan2(dev(1), z) * 180 / pi;
    double? roll;
    final a = now.roll, b = ref.roll;
    if (ref.pitch(front).abs() < 72 && a != null && b != null) {
      roll = wrapDeg(a - b);
    } else if (!orbit && known) {
      roll = yaw * (l[2] < 0 ? 1 : -1);
    }
    final level = aim <= tol && (roll ?? 0).abs() <= tol;
    final go = orbit && step > 0 && known ? step - yaw.abs() : null;
    return TiltGuide(now.pitch(front) - ref.pitch(front), roll, aim, x, y, known ? yaw : null, go, level,
        go == null || go.abs() <= max(tol, step * 0.05));
  }
}
