import 'package:flutter/material.dart';

/// Design tokens of the original main window (`renderer/assets/tokens-*.css`):
/// a quiet monochrome palette with hairline borders, ink-coloured primary
/// actions and a single green "on" colour for switches.
@immutable
class SpeaklyColors extends ThemeExtension<SpeaklyColors> {
  const SpeaklyColors({
    required this.bg,
    required this.bg2,
    required this.panel,
    required this.panel2,
    required this.panel3,
    required this.panelHover,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.muted2,
    required this.hairline,
    required this.hairlineStrong,
    required this.brandBlue,
    required this.brandBlueSoft,
    required this.rec,
    required this.ok,
    required this.okBg,
    required this.warn,
    required this.warnBg,
    required this.warnBorder,
    required this.danger,
    required this.dangerBg,
    required this.toggleOff,
  });

  final Color bg;
  final Color bg2;
  final Color panel;
  final Color panel2;
  final Color panel3;
  final Color panelHover;
  final Color ink;
  final Color ink2;
  final Color muted;
  final Color muted2;
  final Color hairline;
  final Color hairlineStrong;
  final Color brandBlue;
  final Color brandBlueSoft;
  final Color rec;
  final Color ok;
  final Color okBg;
  final Color warn;
  final Color warnBg;
  final Color warnBorder;
  final Color danger;
  final Color dangerBg;
  final Color toggleOff;

  static const light = SpeaklyColors(
    bg: Color(0xFFFFFFFF),
    bg2: Color(0xFFF4F5F7),
    panel: Color(0xFFFAFAFB),
    panel2: Color(0xFFF2F2F2),
    panel3: Color(0xFFEAEAEA),
    panelHover: Color(0xFFF7F7F7),
    ink: Color(0xFF1A1A1A),
    ink2: Color(0xFF1F1F23),
    muted: Color(0xFF6B6F76),
    muted2: Color(0xFFA8ACB3),
    hairline: Color(0xFFECECF0),
    hairlineStrong: Color(0xFFE0E0E5),
    brandBlue: Color(0xFF0F7FFF),
    brandBlueSoft: Color(0x140F7FFF),
    rec: Color(0xFFE5484D),
    ok: Color(0xFF22C55E),
    okBg: Color(0xFFF0F9F2),
    warn: Color(0xFFB45309),
    warnBg: Color(0x14B45309),
    warnBorder: Color(0x59B45309),
    danger: Color(0xFFDC2626),
    dangerBg: Color(0xFFFEF2F2),
    toggleOff: Color(0xFFD1D1D6),
  );

  static const dark = SpeaklyColors(
    bg: Color(0xFF1E1E1E),
    bg2: Color(0xFF121212),
    panel: Color(0xFF232326),
    panel2: Color(0xFF2E2E31),
    panel3: Color(0xFF3A3A3E),
    panelHover: Color(0x0BFFFFFF),
    ink: Color(0xFFFFFFFF),
    ink2: Color(0xDEFFFFFF),
    muted: Color(0x99FFFFFF),
    muted2: Color(0x61FFFFFF),
    hairline: Color(0x17FFFFFF),
    hairlineStrong: Color(0x24FFFFFF),
    brandBlue: Color(0xFF0F7FFF),
    brandBlueSoft: Color(0x290F7FFF),
    rec: Color(0xFFE5484D),
    ok: Color(0xFF22C55E),
    okBg: Color(0x1F22C55E),
    warn: Color(0xFFFBBF24),
    warnBg: Color(0x1AFBBF24),
    warnBorder: Color(0x59FBBF24),
    danger: Color(0xFFEF4444),
    dangerBg: Color(0x24EF4444),
    toggleOff: Color(0xFF48484D),
  );

  static SpeaklyColors of(BuildContext context) =>
      Theme.of(context).extension<SpeaklyColors>() ?? (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  SpeaklyColors copyWith() => this;

  @override
  SpeaklyColors lerp(SpeaklyColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return SpeaklyColors(
      bg: c(bg, other.bg),
      bg2: c(bg2, other.bg2),
      panel: c(panel, other.panel),
      panel2: c(panel2, other.panel2),
      panel3: c(panel3, other.panel3),
      panelHover: c(panelHover, other.panelHover),
      ink: c(ink, other.ink),
      ink2: c(ink2, other.ink2),
      muted: c(muted, other.muted),
      muted2: c(muted2, other.muted2),
      hairline: c(hairline, other.hairline),
      hairlineStrong: c(hairlineStrong, other.hairlineStrong),
      brandBlue: c(brandBlue, other.brandBlue),
      brandBlueSoft: c(brandBlueSoft, other.brandBlueSoft),
      rec: c(rec, other.rec),
      ok: c(ok, other.ok),
      okBg: c(okBg, other.okBg),
      warn: c(warn, other.warn),
      warnBg: c(warnBg, other.warnBg),
      warnBorder: c(warnBorder, other.warnBorder),
      danger: c(danger, other.danger),
      dangerBg: c(dangerBg, other.dangerBg),
      toggleOff: c(toggleOff, other.toggleOff),
    );
  }
}

/// Radii, type scale and the HUD palette shared by every surface.
abstract final class SpeaklyTokens {
  static const radiusChip = 8.0;
  static const radiusButton = 12.0;
  static const radiusCard = 16.0;

  static const fsXs = 11.0;
  static const fsSm = 12.0;
  static const fsBase = 13.0;
  static const fsMd = 14.0;
  static const fsLg = 16.0;
  static const fsXl = 22.0;
  static const fsDisplayLg = 28.0;
  static const fsDisplayMd = 40.0;

  static const mono = 'JetBrains Mono';
  static const monoFallback = ['SF Mono', 'Menlo', 'Consolas', 'monospace'];

  static const sidebarWidth = 240.0;
  static const contentMaxWidth = 1040.0;

  static const state = Duration(milliseconds: 150);

  /// FloatBar capsule (`recording-tip` CSS): always dark, in both themes.
  static const hudBg = Color(0xFF1A1A1A);
  static const hudBorder = Color(0xFF606366);
  static const hudInk = Color(0xFFFFFFFF);
  static const hudMuted = Color(0x99FFFFFF);
}
