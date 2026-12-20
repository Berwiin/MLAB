import 'dart:math';

import 'frame.dart';

/// Barevny vzhled filmu (bez ditheru). Vsechny hodnoty jsou nase vlastni,
/// nazvy nepouzivaji znacky filmu.
class LookDef {
  final String name;
  final String cat;
  final List<double> mix; // 3x3 michani kanalu, po radcich
  final double sat;
  final double warm;
  final double tint;
  final double contrast; // -1..1
  final double fade; // zvednuti cerne
  final double gamma;
  final List<double> lift; // posun stinu pro R, G, B
  final List<double> gain; // zisk svetel pro R, G, B
  final int sh; // barva stinu
  final double sha;
  final int hi; // barva svetel
  final double hia;
  final bool bw;
  final List<double> bwMix;
  final double infra; // sila infra efektu na zelen
  final int icol; // barva listi v infra
  final double sky; // prohloubeni oblohy v infra

  const LookDef(
    this.name,
    this.cat, {
    this.mix = const [1, 0, 0, 0, 1, 0, 0, 0, 1],
    this.sat = 1,
    this.warm = 0,
    this.tint = 0,
    this.contrast = 0,
    this.fade = 0,
    this.gamma = 1,
    this.lift = const [0, 0, 0],
    this.gain = const [1, 1, 1],
    this.sh = 0x808080,
    this.sha = 0,
    this.hi = 0x808080,
    this.hia = 0,
    this.bw = false,
    this.bwMix = const [0.3, 0.59, 0.11],
    this.infra = 0,
    this.icol = 0xD2283C,
    this.sky = 0,
  });

  LookDef copy({
    double? sat,
    double? warm,
    double? contrast,
    double? fade,
    int? sh,
    double? sha,
    int? hi,
    double? hia,
  }) =>
      LookDef(name, cat,
          mix: mix,
          sat: sat ?? this.sat,
          warm: warm ?? this.warm,
          tint: tint,
          contrast: contrast ?? this.contrast,
          fade: fade ?? this.fade,
          gamma: gamma,
          lift: lift,
          gain: gain,
          sh: sh ?? this.sh,
          sha: sha ?? this.sha,
          hi: hi ?? this.hi,
          hia: hia ?? this.hia,
          bw: bw,
          bwMix: bwMix,
          infra: infra,
          icol: icol,
          sky: sky);
}

/// Varianty kazdeho filtru jako u filmovych aplikaci: vybledly, teply, v2.
const List<String> kLookVariants = ['Základ', 'Vybledlý', 'Teplý', 'V2'];

LookDef lookVariant(LookDef d, int v) {
  switch (v) {
    case 1:
      return d.copy(fade: d.fade + 0.12, contrast: d.contrast - 0.12, sat: d.sat * 0.85);
    case 2:
      return d.copy(warm: d.warm + 0.3, hi: 0xFFD8A0, hia: max(d.hia, 0.2));
    case 3:
      return d.copy(
          contrast: d.contrast + 0.15,
          sat: d.sat * 1.1,
          sh: d.sha > 0 ? d.sh : 0x2E5A6A,
          sha: d.sha > 0 ? d.sha + 0.1 : 0.2);
    default:
      return d;
  }
}

/// Filmove vzhledy pro nastroje GRAIN a FILM.
const List<LookDef> kFilmLooks = [
  LookDef('Teplý negativ 160', 'Negativ',
      sat: 0.9, warm: 0.35, contrast: 0.08, fade: 0.04, lift: [0.02, 0.01, 0], gain: [1, 0.98, 0.93],
      sh: 0x5A6B80, sha: 0.15, hi: 0xFFD8A8, hia: 0.2),
  LookDef('Negativ 400', 'Negativ',
      sat: 1.05, warm: 0.15, contrast: 0.15, fade: 0.03, lift: [0, 0.02, 0.03], gain: [1, 1, 0.95]),
  LookDef('Negativ 800 noc', 'Negativ',
      sat: 1.1, warm: -0.1, contrast: 0.2, fade: 0.05, lift: [0, 0.03, 0.05],
      sh: 0x3A7F78, sha: 0.25, hi: 0xFFC890, hia: 0.15),
  LookDef('Zelený negativ', 'Negativ',
      sat: 0.85, warm: 0.05, tint: 0.6, contrast: 0.1, fade: 0.06, lift: [0, 0.03, 0.02], gain: [0.96, 1, 0.94]),
  LookDef('Bledý negativ', 'Negativ', sat: 0.7, warm: 0.1, contrast: -0.15, fade: 0.12, gamma: 1.1),
  LookDef('Expirovaný', 'Negativ',
      sat: 0.8, warm: 0.5, tint: -0.3, contrast: 0.1, fade: 0.1, lift: [0.06, 0.02, 0.05], gain: [1, 0.92, 0.85],
      hi: 0xFFB0A0, hia: 0.25),
  LookDef('Portrétní 160', 'Negativ',
      sat: 0.85, warm: 0.2, contrast: 0.05, fade: 0.05, lift: [0.02, 0.02, 0.03], gain: [1, 0.97, 0.94],
      hi: 0xFFE2C8, hia: 0.15),
  LookDef('Portrétní 400', 'Negativ',
      sat: 0.92, warm: 0.25, contrast: 0.1, fade: 0.04, lift: [0.02, 0.02, 0.02], gain: [1, 0.97, 0.92],
      sh: 0x4A6070, sha: 0.12, hi: 0xFFD8B0, hia: 0.18),
  LookDef('Portrétní 800', 'Negativ',
      sat: 1.0, warm: 0.3, contrast: 0.16, fade: 0.05, lift: [0.02, 0.03, 0.03], gain: [1, 0.96, 0.9],
      sh: 0x3F6A6E, sha: 0.18),
  LookDef('Zlatý 200', 'Negativ',
      sat: 1.1, warm: 0.45, contrast: 0.15, fade: 0.03, gain: [1, 0.96, 0.82], hi: 0xFFD070, hia: 0.25),
  LookDef('Ultra 400', 'Negativ', sat: 1.3, warm: 0.2, contrast: 0.25, fade: 0.02, gain: [1, 0.98, 0.9]),
  LookDef('Super 200', 'Negativ',
      sat: 1.05, warm: -0.05, tint: 0.35, contrast: 0.12, fade: 0.04, lift: [0, 0.03, 0.02], sh: 0x3A6A5A, sha: 0.15),
  LookDef('Studený pro 160', 'Negativ',
      sat: 0.85, warm: -0.2, tint: 0.1, contrast: 0.06, fade: 0.05, lift: [0, 0.02, 0.04]),
  LookDef('Denní 50D', 'Negativ',
      sat: 0.95, warm: 0.1, contrast: 0.12, fade: 0.06, gamma: 1.05, sh: 0x305868, sha: 0.15, hi: 0xFFE0C0, hia: 0.12),
  LookDef('Denní 250D', 'Negativ',
      sat: 0.9, warm: 0.05, contrast: 0.08, fade: 0.08, gamma: 1.08, lift: [0, 0.02, 0.04]),
  LookDef('Žárovkový 500T', 'Negativ',
      sat: 0.9, warm: -0.55, tint: 0.1, contrast: 0.18, fade: 0.05, sh: 0x205A6A, sha: 0.3, hi: 0xFFB880, hia: 0.25),
  LookDef('Lomo 100', 'Negativ',
      sat: 1.35, warm: 0.15, contrast: 0.35, lift: [0.02, 0, 0.04], gain: [1, 0.95, 0.85], sh: 0x203860, sha: 0.25),
  LookDef('Diák 100 živý', 'Diapozitiv', sat: 1.35, contrast: 0.3, warm: 0.05, lift: [0, 0, 0.02]),
  LookDef('Diák 64 klasik', 'Diapozitiv',
      sat: 1.2, warm: 0.25, contrast: 0.35, gain: [1, 0.97, 0.9], sh: 0x2A3A5A, sha: 0.2),
  LookDef('Diák 200 jemný', 'Diapozitiv', sat: 1.1, warm: -0.05, contrast: 0.2, fade: 0.02, sh: 0x30506A, sha: 0.15),
  LookDef('Cross proces', 'Diapozitiv',
      sat: 1.25, contrast: 0.3, lift: [0, 0.04, 0.12], gain: [1, 1, 0.75], tint: 0.3, hi: 0xFFF080, hia: 0.3),
  LookDef('Diák 50 sytý', 'Diapozitiv', sat: 1.5, contrast: 0.35, warm: 0.1, tint: 0.15, gain: [1, 1, 0.95]),
  LookDef('Diák 100 neutrální', 'Diapozitiv', sat: 1.15, contrast: 0.22, fade: 0.01),
  LookDef('Diák 400 zrnitý', 'Diapozitiv',
      sat: 1.05, contrast: 0.28, fade: 0.04, lift: [0.02, 0.02, 0.05], sh: 0x283C60, sha: 0.2),
  LookDef('Diák chrom', 'Diapozitiv',
      sat: 1.2, warm: 0.15, contrast: 0.32, gain: [1, 0.96, 0.88], hi: 0xFFE8B0, hia: 0.2, sh: 0x302848, sha: 0.15),
  LookDef('Diák modrý', 'Diapozitiv', sat: 1.15, warm: -0.35, contrast: 0.28, lift: [0, 0.02, 0.06]),
  LookDef('Diák teplý', 'Diapozitiv', sat: 1.2, warm: 0.4, contrast: 0.26, gain: [1, 0.95, 0.85]),
  LookDef('Cross proces 2', 'Diapozitiv',
      sat: 1.3, contrast: 0.35, lift: [0.05, 0, 0.1], gain: [0.95, 1, 0.8], tint: -0.2, hi: 0xFFE070, hia: 0.25,
      sh: 0x203A70, sha: 0.3),
  LookDef('Padesátky', 'Vintage',
      sat: 0.95, warm: 0.3, contrast: 0.25, fade: 0.05, lift: [0.03, 0.02, 0.04], gain: [1, 0.95, 0.86],
      hi: 0xFFE0B0, hia: 0.2),
  LookDef('Padesátky tlumené', 'Vintage',
      sat: 0.6, warm: 0.35, contrast: 0.1, fade: 0.1, lift: [0.04, 0.03, 0.03], gain: [0.98, 0.94, 0.86]),
  LookDef('Šedesátky', 'Vintage',
      sat: 0.85, warm: 0.2, tint: 0.2, contrast: 0.05, fade: 0.08, sh: 0x406060, sha: 0.2, hi: 0xFFD090, hia: 0.25),
  LookDef('Sedmdesátky', 'Vintage',
      sat: 0.9, warm: 0.6, contrast: 0.12, fade: 0.08, lift: [0.04, 0.02, 0], gain: [1, 0.9, 0.75]),
  LookDef('Tříbarevný film', 'Vintage',
      sat: 1.45, contrast: 0.3, warm: 0.1, mix: [1.15, -0.1, -0.05, -0.08, 1.12, -0.04, -0.05, -0.12, 1.17]),
  LookDef('Sépie', 'Vintage',
      bw: true, contrast: 0.1, fade: 0.06, sh: 0x6A4020, sha: 0.7, hi: 0xFFD8A0, hia: 0.7),
  LookDef('Tříbarevný 2', 'Vintage',
      sat: 1.3, contrast: 0.25, fade: 0.05, warm: 0.2, mix: [1.1, -0.06, -0.04, -0.05, 1.08, -0.03, -0.04, -0.1, 1.14]),
  LookDef('Osmdesátky', 'Vintage',
      sat: 1.15, warm: 0.15, tint: -0.25, contrast: 0.2, fade: 0.06, hi: 0xFFC0D0, hia: 0.2, sh: 0x302060, sha: 0.2),
  LookDef('Dvoubarevný film', 'Vintage',
      sat: 0.9, contrast: 0.2, fade: 0.05, mix: [0.85, 0.15, 0, 0.1, 0.7, 0.2, 0.05, 0.45, 0.5]),
  LookDef('Domácí kino 8 mm', 'Vintage',
      sat: 1.1, warm: 0.45, contrast: 0.3, fade: 0.08, gain: [1, 0.92, 0.78], hi: 0xFFD090, hia: 0.3),
  LookDef('Vybledlá pohlednice', 'Vintage',
      sat: 0.6, warm: 0.25, tint: -0.15, contrast: -0.1, fade: 0.2, lift: [0.05, 0.03, 0.06]),
  LookDef('Kyanotypie', 'Vintage', bw: true, contrast: 0.15, fade: 0.05, sh: 0x0A3A7A, sha: 0.9, hi: 0xE8F4FF, hia: 0.5),
  LookDef('Instant teplý', 'Instantní',
      sat: 0.85, warm: 0.45, contrast: -0.05, fade: 0.14, gain: [1, 0.96, 0.86], hi: 0xFFF0C0, hia: 0.2),
  LookDef('Instant studený', 'Instantní',
      sat: 0.8, warm: -0.3, tint: 0.2, contrast: -0.05, fade: 0.15, lift: [0.02, 0.05, 0.07]),
  LookDef('Instant vybledlý', 'Instantní', sat: 0.55, warm: 0.2, contrast: -0.2, fade: 0.2, gamma: 1.15),
  LookDef('Instant pastel', 'Instantní',
      sat: 0.7, warm: 0.1, tint: -0.2, contrast: -0.1, fade: 0.18, hi: 0xFFE0F0, hia: 0.2, sh: 0x5070A0, sha: 0.2),
  LookDef('Instant noc', 'Instantní',
      sat: 0.85, warm: -0.2, tint: 0.3, contrast: 0.1, fade: 0.12, sh: 0x205050, sha: 0.35),
  LookDef('ČB 400 klasik', 'Černobílé', bw: true, contrast: 0.2, fade: 0.02),
  LookDef('ČB 3200 tvrdý', 'Černobílé', bw: true, contrast: 0.5, gamma: 0.95),
  LookDef('ČB jemný', 'Černobílé', bw: true, contrast: -0.05, fade: 0.08, gamma: 1.08),
  LookDef('ČB červený filtr', 'Černobílé', bw: true, bwMix: [0.9, 0.3, -0.2], contrast: 0.3),
  LookDef('ČB stříbro', 'Černobílé',
      bw: true, contrast: 0.15, fade: 0.04, sh: 0x404858, sha: 0.15, hi: 0xF0F0FF, hia: 0.1),
  LookDef('ČB 100 jemné zrno', 'Černobílé', bw: true, contrast: 0.12, gamma: 1.02),
  LookDef('ČB infračervený', 'Černobílé', bw: true, bwMix: [0.25, 1.0, -0.25], contrast: 0.4, gamma: 1.1),
  LookDef('ČB selénový tón', 'Černobílé', bw: true, contrast: 0.25, sh: 0x5A3050, sha: 0.35, fade: 0.02),
  LookDef('Teal a oranž', 'Kino', sat: 1.1, contrast: 0.2, sh: 0x2A6A78, sha: 0.45, hi: 0xFFB070, hia: 0.35),
  LookDef('Bleach bypass', 'Kino', sat: 0.45, contrast: 0.45, fade: 0.02, gamma: 0.95),
  LookDef('Kino noc', 'Kino',
      sat: 0.8, warm: -0.5, contrast: 0.25, fade: 0.04, lift: [0, 0.02, 0.06], gain: [0.9, 0.97, 1]),
  LookDef('Zlatá hodinka', 'Kino',
      sat: 1.1, warm: 0.55, contrast: 0.15, hi: 0xFFC870, hia: 0.3, sh: 0x50406A, sha: 0.15),
];

/// Infracervene vzhledy pro nastroj INFRA: zelen se zbarvi, obloha ztmavne.
const List<LookDef> kInfraLooks = [
  LookDef('Infra 01 Karmín', 'Infra', infra: 1, icol: 0xD2283C, sky: 0.6, contrast: 0.15, sat: 1.05),
  LookDef('Infra 02 Korál', 'Infra', infra: 1, icol: 0xF0645A, sky: 0.5, contrast: 0.1, warm: 0.05),
  LookDef('Infra 03 Růžová', 'Infra', infra: 1, icol: 0xE8508C, sky: 0.5, contrast: 0.1),
  LookDef('Infra 04 Purpur', 'Infra', infra: 1, icol: 0xB02A78, sky: 0.7, contrast: 0.2),
  LookDef('Infra 05 Bílé listí', 'Infra',
      infra: 1, icol: 0xF4F4F0, sky: 0.9, bw: true, bwMix: [0.2, 0.5, 0.3], contrast: 0.35),
  LookDef('Infra 06 Zlatá', 'Infra', infra: 1, icol: 0xF0B030, sky: 0.6, contrast: 0.1),
  LookDef('Infra 07 Fialová', 'Infra', infra: 1, icol: 0x9A5AE0, sky: 0.4, contrast: 0.1),
  LookDef('Infra 08 Sníh', 'Infra', infra: 1, icol: 0xFFF0F4, sky: 0.8, contrast: 0.2, sat: 0.9),
  LookDef('Infra 09 Vínová', 'Infra', infra: 1, icol: 0x8C1E32, sky: 0.6, contrast: 0.25, fade: 0.04),
  LookDef('Infra 10 Pastel', 'Infra', infra: 0.85, icol: 0xF4A0B8, sky: 0.4, contrast: -0.05, fade: 0.08, sat: 0.9),
  LookDef('Infra 11 Malina', 'Infra', infra: 1, icol: 0xC8285A, sky: 0.65, contrast: 0.18, sat: 1.1),
  LookDef('Infra 12 Mandarinka', 'Infra', infra: 1, icol: 0xF07830, sky: 0.55, contrast: 0.12, warm: 0.1),
  LookDef('Infra 13 Levandule', 'Infra', infra: 0.9, icol: 0xB898E8, sky: 0.45, contrast: 0.05, fade: 0.05),
  LookDef('Infra 14 Korálový útes', 'Infra', infra: 1, icol: 0xFF7F7F, sky: 0.8, contrast: 0.15, tint: -0.1),
  LookDef('Infra 15 Oranžová', 'Infra', infra: 1, icol: 0xE85A1A, sky: 0.7, contrast: 0.2),
  LookDef('Infra 16 Fuchsie', 'Infra', infra: 1, icol: 0xE0309A, sky: 0.6, contrast: 0.15, sat: 1.1),
  LookDef('Infra 17 Měď', 'Infra', infra: 1, icol: 0xB86030, sky: 0.5, contrast: 0.2, fade: 0.03),
  LookDef('Infra 18 Červený mráz', 'Infra', infra: 1, icol: 0xE03040, sky: 0.9, contrast: 0.25, sat: 0.95, warm: -0.15),
];

/// Filtry nastroje GRAIN: kratke kody po ctyrech kategoriich.
const List<LookDef> kGrainLooks = [
  LookDef('TRND 01', 'Trendy', sat: 0.85, warm: 0.2, contrast: 0.05, fade: 0.1, hi: 0xFFE6CC, hia: 0.2),
  LookDef('TRND 02', 'Trendy', sat: 0.75, warm: -0.1, tint: 0.15, contrast: 0.08, fade: 0.12, sh: 0x3A5A5A, sha: 0.2),
  LookDef('TRND 03', 'Trendy', sat: 1.1, warm: 0.35, contrast: 0.18, fade: 0.04, sh: 0x40305A, sha: 0.15),
  LookDef('TRND 04', 'Trendy', sat: 0.65, warm: 0.15, contrast: -0.08, fade: 0.16, gamma: 1.1),
  LookDef('TRND 05', 'Trendy', sat: 0.9, warm: -0.25, contrast: 0.2, fade: 0.05, sh: 0x1E4A5A, sha: 0.3),
  LookDef('TRND 06', 'Trendy', sat: 1.0, warm: 0.1, tint: -0.25, contrast: 0.1, fade: 0.08, hi: 0xFFD0E0, hia: 0.25),
  LookDef('TRND 07', 'Trendy', sat: 0.8, warm: 0.4, contrast: 0.12, fade: 0.1, gain: [1, 0.95, 0.85]),
  LookDef('TRND 08', 'Trendy', sat: 0.7, contrast: 0.3, fade: 0.03, sh: 0x2A3A4A, sha: 0.2),
  LookDef('FLM 01', 'Analogový film', sat: 0.9, warm: 0.25, contrast: 0.08, fade: 0.06, gain: [1, 0.97, 0.92]),
  LookDef('FLM 02', 'Analogový film', sat: 0.95, warm: 0.1, tint: 0.2, contrast: 0.1, fade: 0.05, lift: [0, 0.03, 0.02]),
  LookDef('FLM 03', 'Analogový film', sat: 1.15, warm: 0.3, contrast: 0.2, gain: [1, 0.96, 0.85]),
  LookDef('FLM 04', 'Analogový film', sat: 1.05, warm: -0.05, tint: 0.3, contrast: 0.12, sh: 0x3A6A5A, sha: 0.15),
  LookDef('FLM 05', 'Analogový film', sat: 0.85, warm: 0.2, contrast: 0.04, fade: 0.08, hi: 0xFFE0C8, hia: 0.15),
  LookDef('FLM 06', 'Analogový film', sat: 1.0, warm: -0.4, contrast: 0.18, fade: 0.05, sh: 0x205A6A, sha: 0.25),
  LookDef('FLM 07', 'Analogový film', sat: 1.2, warm: 0.15, contrast: 0.26, lift: [0.01, 0.01, 0.04]),
  LookDef('FLM 08', 'Analogový film', sat: 0.8, warm: 0.3, contrast: 0.0, fade: 0.12, gamma: 1.06),
  LookDef('MONO 01', 'Černobílé', bw: true, contrast: 0.2, fade: 0.03),
  LookDef('MONO 02', 'Černobílé', bw: true, contrast: 0.45, gamma: 0.95),
  LookDef('MONO 03', 'Černobílé', bw: true, contrast: -0.05, fade: 0.1, gamma: 1.08),
  LookDef('MONO 04', 'Černobílé', bw: true, bwMix: [0.9, 0.3, -0.2], contrast: 0.3),
  LookDef('MONO 05', 'Černobílé', bw: true, contrast: 0.15, sh: 0x3A3028, sha: 0.25, hi: 0xFFF0DC, hia: 0.2),
  LookDef('MONO 06', 'Černobílé', bw: true, contrast: 0.35, fade: 0.08),
  LookDef('MONO 07', 'Černobílé', bw: true, bwMix: [0.1, 0.4, 0.5], contrast: 0.25),
  LookDef('MONO 08', 'Černobílé', bw: true, contrast: 0.1, sh: 0x283848, sha: 0.2, fade: 0.05),
  LookDef('VNTG 01', 'Vintage', sat: 0.8, warm: 0.4, contrast: 0.15, fade: 0.08, gain: [1, 0.93, 0.8]),
  LookDef('VNTG 02', 'Vintage', sat: 0.6, warm: 0.3, contrast: 0.08, fade: 0.14, lift: [0.04, 0.03, 0.03]),
  LookDef('VNTG 03', 'Vintage', sat: 1.3, contrast: 0.28, warm: 0.1, mix: [1.12, -0.08, -0.04, -0.06, 1.1, -0.04, -0.05, -0.1, 1.15]),
  LookDef('VNTG 04', 'Vintage', sat: 0.85, warm: 0.2, tint: 0.2, fade: 0.1, sh: 0x406060, sha: 0.2, hi: 0xFFD090, hia: 0.2),
  LookDef('VNTG 05', 'Vintage', bw: true, contrast: 0.1, fade: 0.06, sh: 0x6A4020, sha: 0.7, hi: 0xFFD8A0, hia: 0.7),
  LookDef('VNTG 06', 'Vintage', sat: 0.7, warm: 0.5, contrast: 0.1, fade: 0.12, gain: [1, 0.9, 0.72]),
  LookDef('VNTG 07', 'Vintage', sat: 1.1, warm: 0.15, tint: -0.25, contrast: 0.2, hi: 0xFFC0D0, hia: 0.2),
  LookDef('VNTG 08', 'Vintage', sat: 0.55, warm: 0.25, contrast: -0.1, fade: 0.2, gamma: 1.12),
];

/// Vzhledy podle nastroje: 1 GRAIN, 2 INFRA, 3 FILM.
List<LookDef> looksFor(int tool) => tool == 1 ? kGrainLooks : (tool == 2 ? kInfraLooks : kFilmLooks);

double _ss(double a, double b, double x) {
  var t = (x - a) / (b - a);
  t = t < 0 ? 0 : (t > 1 ? 1 : t);
  return t * t * (3 - 2 * t);
}

/// Aplikuje vzhled na snimek. amount 0..1 mixuje s puvodnim obrazem.
void applyLook(Frame f, LookDef d, double amount) {
  if (amount <= 0.001) return;
  // tonova krivka pro kazdy kanal predem do tabulky
  final luts = List.generate(3, (ch) {
    final t = List<double>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      var y = pow(i / 255.0, 1 / max(0.05, d.gamma)).toDouble();
      final s = y * y * (3 - 2 * y);
      y = d.contrast >= 0 ? y + (s - y) * d.contrast * 2 : y + (y - s) * (-d.contrast);
      y = y < 0 ? 0 : (y > 1 ? 1 : y);
      y = d.lift[ch] + y * (d.gain[ch] - d.lift[ch]);
      y = d.fade + y * (1 - d.fade * 1.1);
      t[i] = y < 0 ? 0 : (y > 1 ? 1 : y);
    }
    return t;
  });
  final m = d.mix;
  final ir = ((d.icol >> 16) & 255) / 255, ig = ((d.icol >> 8) & 255) / 255, ib = (d.icol & 255) / 255;
  final shr = ((d.sh >> 16) & 255) / 255 - 0.5, shg = ((d.sh >> 8) & 255) / 255 - 0.5, shb = (d.sh & 255) / 255 - 0.5;
  final hir = ((d.hi >> 16) & 255) / 255 - 0.5, hig = ((d.hi >> 8) & 255) / 255 - 0.5, hib = (d.hi & 255) / 255 - 0.5;
  var bw0 = d.bwMix[0], bw1 = d.bwMix[1], bw2 = d.bwMix[2];
  final bws = bw0 + bw1 + bw2;
  if (bws.abs() > 0.001) {
    bw0 /= bws;
    bw1 /= bws;
    bw2 /= bws;
  }
  final px = f.rgba;
  for (var i = 0; i < px.length; i += 4) {
    final r0 = px[i] / 255, g0 = px[i + 1] / 255, b0 = px[i + 2] / 255;
    var r = m[0] * r0 + m[1] * g0 + m[2] * b0;
    var g = m[3] * r0 + m[4] * g0 + m[5] * b0;
    var b = m[6] * r0 + m[7] * g0 + m[8] * b0;
    if (d.infra > 0) {
      // zelen a zlutozelena odrazi infracervene svetlo: zmeni barvu a zesvetli
      var fol = _ss(-0.03, 0.10, g0 - max(r0, b0)) +
          0.7 * _ss(0.0, 0.2, min(r0, g0) - b0) * _ss(-0.05, 0.1, g0 - 0.8 * r0);
      fol = (fol > 1 ? 1.0 : fol) * d.infra;
      if (fol > 0) {
        final lum = 0.299 * r0 + 0.587 * g0 + 0.114 * b0;
        final k = min(1.3, 0.5 + 1.4 * lum);
        final add = lum * lum * 0.35;
        final nr = min(1.0, ir * k + add), ng = min(1.0, ig * k + add), nb = min(1.0, ib * k + add);
        r = r * (1 - fol) + nr * fol;
        g = g * (1 - fol) + ng * fol;
        b = b * (1 - fol) + nb * fol;
      }
      final s = _ss(0.02, 0.2, b0 - max(r0, g0)) * d.sky;
      if (s > 0) {
        r = r * (1 - s) + r * 0.55 * s;
        g = g * (1 - s) + g * 1.02 * s;
        b = b * (1 - s) + min(1.0, b * 1.12) * s;
      }
    }
    var l = 0.299 * r + 0.587 * g + 0.114 * b;
    if (d.bw) {
      final v = r * bw0 + g * bw1 + b * bw2;
      r = v;
      g = v;
      b = v;
      l = v;
    }
    r = l + (r - l) * d.sat;
    g = l + (g - l) * d.sat;
    b = l + (b - l) * d.sat;
    r *= 1 + d.warm * 0.12;
    b *= 1 - d.warm * 0.12;
    g *= 1 + d.tint * 0.08;
    final ri = (r < 0 ? 0 : (r > 1 ? 1 : r)) * 255;
    final gi = (g < 0 ? 0 : (g > 1 ? 1 : g)) * 255;
    final bi = (b < 0 ? 0 : (b > 1 ? 1 : b)) * 255;
    r = luts[0][ri.toInt()];
    g = luts[1][gi.toInt()];
    b = luts[2][bi.toInt()];
    l = 0.299 * r + 0.587 * g + 0.114 * b;
    if (d.sha > 0) {
      final w = (1 - l) * (1 - l) * d.sha;
      r += shr * w;
      g += shg * w;
      b += shb * w;
    }
    if (d.hia > 0) {
      final w = l * l * d.hia;
      r += hir * w;
      g += hig * w;
      b += hib * w;
    }
    px[i] = clamp255((r0 + (r - r0) * amount) * 255);
    px[i + 1] = clamp255((g0 + (g - g0) * amount) * 255);
    px[i + 2] = clamp255((b0 + (b - b0) * amount) * 255);
  }
}
