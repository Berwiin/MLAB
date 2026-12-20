import 'dart:math';
import 'dart:typed_data';

import 'algos.dart';

const double _tau = 2 * pi;

/// Trojuhelnikova vlna 0..1, rovnomerne rozlozena.
double tri(double x) {
  final f = x - x.floorToDouble();
  return 1 - (2 * f - 1).abs();
}

typedef ScreenFn = double Function(double u, double v);

double _fDot(double u, double v) => 0.5 + 0.25 * (cos(_tau * u) + cos(_tau * v));

double _fHex(double u, double v) {
  const s = 0.8660254037844386;
  final u2 = -0.5 * u + s * v;
  final u3 = -0.5 * u - s * v;
  return (cos(_tau * u) + cos(_tau * u2) + cos(_tau * u3) + 1.5) / 4.5;
}

double _fLine(double u, double v) => tri(v);

double _fCross(double u, double v) => min(tri(u), tri(v));

double _fCheck(double u, double v) => (tri(u) - tri(v)).abs();

double _fWave(double u, double v) => 0.5 + 0.5 * cos(_tau * (v + 0.5 * sin(_tau * u / 4)));

/// Funkce vzoru v jednotkove periode, nebo null u vzoru, ktere jsou uz rovnomerne.
ScreenFn? screenFor(Pat p) => switch (p) {
      Pat.dot => _fDot,
      Pat.hex => _fHex,
      Pat.line || Pat.diagLine => _fLine,
      Pat.cross => _fCross,
      Pat.wave => _fWave,
      Pat.checker => _fCheck,
      Pat.rings || Pat.spiral => null,
    };

const int _bins = 1024;
final Map<Pat, Float32List> _cdfs = {};

/// Empiricka distribucni funkce vzoru. Diky ni je pokryti presne umerne sede,
/// bez ni by napriklad krizovy vzor mel tonalni chybu kolem 17 procent.
Float32List _cdfFor(Pat p, ScreenFn f) {
  final cached = _cdfs[p];
  if (cached != null) return cached;
  const n = 160;
  final vals = Float64List(n * n);
  var k = 0;
  for (var j = 0; j < n; j++) {
    final v = (j + 0.5) / n * 4;
    for (var i = 0; i < n; i++) {
      vals[k++] = f((i + 0.5) / n * 4, v);
    }
  }
  vals.sort();
  final t = Float32List(_bins);
  var idx = 0;
  for (var b = 0; b < _bins; b++) {
    final x = b / (_bins - 1);
    while (idx < vals.length && vals[idx] <= x) {
      idx++;
    }
    t[b] = idx / vals.length;
  }
  _cdfs[p] = t;
  return t;
}

class Screen {
  final ScreenFn f;
  final Float32List cdf;
  const Screen(this.f, this.cdf);

  factory Screen.of(Pat p) {
    final f = screenFor(p)!;
    return Screen(f, _cdfFor(p, f));
  }

  /// Rovnomerne rozlozena hodnota 0..1 v bode (u, v).
  double at(double u, double v) {
    final i = (f(u, v) * (_bins - 1)).round();
    return cdf[i < 0 ? 0 : (i >= _bins ? _bins - 1 : i)];
  }
}

/// Vrati funkci prahu pro pixel (x, y). Vsechny vzory davaji rovnomerne 0..1.
double Function(int, int) patternFn(Pat p, int w, int h, double scale, double angDeg) {
  final sc = max(2.0, scale);
  if (p == Pat.rings) {
    final cx = w / 2, cy = h / 2;
    return (x, y) => tri(sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) / sc);
  }
  if (p == Pat.spiral) {
    final cx = w / 2, cy = h / 2;
    return (x, y) {
      final dx = x - cx, dy = y - cy;
      return tri(atan2(dy, dx) / _tau + sqrt(dx * dx + dy * dy) / sc);
    };
  }
  final a = (angDeg + (p == Pat.diagLine ? 45 : 0)) * pi / 180;
  final ca = cos(a), sa = sin(a);
  final scr = Screen.of(p);
  return (x, y) => scr.at((x * ca + y * sa) / sc, (-x * sa + y * ca) / sc);
}
