enum Kind {
  diffusion,
  riemersma,
  bayer,
  clustered,
  pattern,
  cmyk,
  whiteNoise,
  ign,
  r2,
  knoll,
  threshold,
  blueNoise,
  dotDiffusion
}

enum Pat { dot, hex, line, diagLine, rings, spiral, cross, wave, checker }

class Algo {
  final String name;
  final String group;
  final Kind kind;
  final List<List<int>>? kernel; // dx, dy, vaha
  final int divisor;
  final int size; // velikost Bayerovy matice
  final Pat? pat;
  const Algo(this.name, this.group, this.kind,
      {this.kernel, this.divisor = 1, this.size = 0, this.pat});
}

const List<Algo> kAlgos = [
  // Difuze chyby
  Algo('Floyd Steinberg', 'Difuze', Kind.diffusion, divisor: 16, kernel: [
    [1, 0, 7], [-1, 1, 3], [0, 1, 5], [1, 1, 1]]),
  Algo('False Floyd Steinberg', 'Difuze', Kind.diffusion, divisor: 8, kernel: [
    [1, 0, 3], [0, 1, 3], [1, 1, 2]]),
  Algo('Atkinson', 'Difuze', Kind.diffusion, divisor: 8, kernel: [
    [1, 0, 1], [2, 0, 1], [-1, 1, 1], [0, 1, 1], [1, 1, 1], [0, 2, 1]]),
  Algo('Burkes', 'Difuze', Kind.diffusion, divisor: 32, kernel: [
    [1, 0, 8], [2, 0, 4], [-2, 1, 2], [-1, 1, 4], [0, 1, 8], [1, 1, 4], [2, 1, 2]]),
  Algo('Sierra', 'Difuze', Kind.diffusion, divisor: 32, kernel: [
    [1, 0, 5], [2, 0, 3], [-2, 1, 2], [-1, 1, 4], [0, 1, 5], [1, 1, 4], [2, 1, 2],
    [-1, 2, 2], [0, 2, 3], [1, 2, 2]]),
  Algo('Sierra Two Row', 'Difuze', Kind.diffusion, divisor: 16, kernel: [
    [1, 0, 4], [2, 0, 3], [-2, 1, 1], [-1, 1, 2], [0, 1, 3], [1, 1, 2], [2, 1, 1]]),
  Algo('Sierra Lite', 'Difuze', Kind.diffusion, divisor: 4, kernel: [
    [1, 0, 2], [-1, 1, 1], [0, 1, 1]]),
  Algo('Stucki', 'Difuze', Kind.diffusion, divisor: 42, kernel: [
    [1, 0, 8], [2, 0, 4], [-2, 1, 2], [-1, 1, 4], [0, 1, 8], [1, 1, 4], [2, 1, 2],
    [-2, 2, 1], [-1, 2, 2], [0, 2, 4], [1, 2, 2], [2, 2, 1]]),
  Algo('Jarvis Judice Ninke', 'Difuze', Kind.diffusion, divisor: 48, kernel: [
    [1, 0, 7], [2, 0, 5], [-2, 1, 3], [-1, 1, 5], [0, 1, 7], [1, 1, 5], [2, 1, 3],
    [-2, 2, 1], [-1, 2, 3], [0, 2, 5], [1, 2, 3], [2, 2, 1]]),
  Algo('Fan', 'Difuze', Kind.diffusion, divisor: 16, kernel: [
    [1, 0, 7], [-3, 1, 1], [-2, 1, 3], [-1, 1, 5]]),
  Algo('Shiau Fan', 'Difuze', Kind.diffusion, divisor: 8, kernel: [
    [1, 0, 4], [-2, 1, 1], [-1, 1, 1], [0, 1, 2]]),
  Algo('Shiau Fan 2', 'Difuze', Kind.diffusion, divisor: 16, kernel: [
    [1, 0, 8], [-3, 1, 1], [-2, 1, 1], [-1, 1, 2], [0, 1, 4]]),
  Algo('Riemersma', 'Difuze', Kind.riemersma),

  // Maticové
  Algo('Bayer 2x2', 'Maticové', Kind.bayer, size: 2),
  Algo('Bayer 4x4', 'Maticové', Kind.bayer, size: 4),
  Algo('Bayer 8x8', 'Maticové', Kind.bayer, size: 8),
  Algo('Bayer 16x16', 'Maticové', Kind.bayer, size: 16),
  Algo('Clustered dot', 'Maticové', Kind.clustered),
  Algo('Knoll Bayer', 'Maticové', Kind.knoll, size: 8),
  Algo('Knoll IGN', 'Maticové', Kind.knoll, size: 0),

  // Šum a sekvence
  Algo('White noise', 'Šum', Kind.whiteNoise),
  Algo('Gradient noise', 'Šum', Kind.ign),
  Algo('R2 sequence', 'Šum', Kind.r2),

  // Rastry a modulace
  Algo('CMYK halftone', 'Rastry', Kind.cmyk),
  Algo('Halftone dot', 'Rastry', Kind.pattern, pat: Pat.dot),
  Algo('Hex dots', 'Rastry', Kind.pattern, pat: Pat.hex),
  Algo('Line screen', 'Rastry', Kind.pattern, pat: Pat.line),
  Algo('Diagonal lines', 'Rastry', Kind.pattern, pat: Pat.diagLine),
  Algo('Concentric rings', 'Rastry', Kind.pattern, pat: Pat.rings),
  Algo('Spiral', 'Rastry', Kind.pattern, pat: Pat.spiral),
  Algo('Crosshatch', 'Rastry', Kind.pattern, pat: Pat.cross),
  Algo('Wave modulation', 'Rastry', Kind.pattern, pat: Pat.wave),
  Algo('Checker', 'Rastry', Kind.pattern, pat: Pat.checker),

  // Bez difuze
  Algo('Threshold', 'Základ', Kind.threshold),

  // Pridano pozdeji na konec, aby ulozena nastaveni nezmenila indexy
  Algo('Blue noise', 'Šum', Kind.blueNoise),
  Algo('Dot diffusion (Knuth)', 'Difuze', Kind.dotDiffusion),
];

List<String> algoGroups() {
  final out = <String>[];
  for (final a in kAlgos) {
    if (!out.contains(a.group)) out.add(a.group);
  }
  return out;
}

int algoIndex(String name) => kAlgos.indexWhere((a) => a.name == name);
