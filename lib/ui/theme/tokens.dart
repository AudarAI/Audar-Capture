import 'package:flutter/material.dart';

/// Design tokens of the main window.
///
/// Warm neutrals: a stone [chrome] (title bar, sidebar, top bar) around a
/// near-white content sheet ([bg]) holding softly filled cards ([panel]). Ink marks "on", focus and selection ([accent]).
/// Colour only ever means state: [rec] (orange, like macOS's own microphone
/// indicator) for a live microphone, [danger] for destructive or failed,
/// [warn] for needs attention, [ok] for granted or done.
@immutable
class AudarColors extends ThemeExtension<AudarColors> {
  const AudarColors({
    required this.chrome,
    required this.chromeHover,
    required this.chromeSelected,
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
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.shadow,
    required this.rec,
    required this.ok,
    required this.okBg,
    required this.warn,
    required this.warnBg,
    required this.warnBorder,
    required this.danger,
    required this.dangerBg,
    required this.info,
    required this.infoBg,
    required this.toggleOff,
  });

  /// Sidebar and window background behind the content sheet.
  final Color chrome;
  final Color chromeHover;
  final Color chromeSelected;

  /// The content sheet and the base of cards, inputs and menus.
  final Color bg;

  /// Sunken areas on the sheet (key caps, code, tracks).
  final Color bg2;

  /// Card fills, from quietest to strongest.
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

  final Color accent;
  final Color accentSoft;
  final Color onAccent;

  /// Colour of soft elevation shadows (cards, menus, the sheet).
  final Color shadow;

  final Color rec;
  final Color ok;
  final Color okBg;
  final Color warn;
  final Color warnBg;
  final Color warnBorder;
  final Color danger;
  final Color dangerBg;
  final Color info;
  final Color infoBg;
  final Color toggleOff;

  /// Kept for older call sites: the accent.
  Color get brandBlue => accent;
  Color get brandBlueSoft => accentSoft;

  static const light = AudarColors(
    chrome: Color(0xFFF2F1ED),
    chromeHover: Color(0x0A1D1C1A),
    chromeSelected: Color(0xFFE6E4DF),
    bg: Color(0xFFFDFCFA),
    bg2: Color(0xFFF3F2EE),
    panel: Color(0xFFF4F3EF),
    panel2: Color(0xFFEBE9E4),
    panel3: Color(0xFFE1DFD9),
    panelHover: Color(0xFFEFEEE9),
    ink: Color(0xFF1D1C1A),
    ink2: Color(0xFF3A3834),
    muted: Color(0xFF6F6B64),
    muted2: Color(0xFFA39F97),
    hairline: Color(0xFFE9E7E2),
    hairlineStrong: Color(0xFFDAD7D0),
    accent: Color(0xFF1D1C1A),
    accentSoft: Color(0x141D1C1A),
    onAccent: Color(0xFFFFFFFF),
    shadow: Color(0x1A1D1C1A),
    rec: Color(0xFFEF6C0A),
    ok: Color(0xFF2E8B57),
    okBg: Color(0x1A2E8B57),
    warn: Color(0xFFB9730C),
    warnBg: Color(0x1FB9730C),
    warnBorder: Color(0x40B9730C),
    danger: Color(0xFFC93C37),
    dangerBg: Color(0x17C93C37),
    info: Color(0xFF3E64D6),
    infoBg: Color(0x173E64D6),
    toggleOff: Color(0xFFD9D6D0),
  );

  static const dark = AudarColors(
    chrome: Color(0xFF161615),
    chromeHover: Color(0x0DFFFFFF),
    chromeSelected: Color(0x1AFFFFFF),
    bg: Color(0xFF1E1E1D),
    bg2: Color(0xFF181817),
    panel: Color(0xFF262625),
    panel2: Color(0xFF30302E),
    panel3: Color(0xFF3B3B39),
    panelHover: Color(0x0AFFFFFF),
    ink: Color(0xFFEFEEEB),
    ink2: Color(0xFFD6D4CF),
    muted: Color(0xFF9C9A94),
    muted2: Color(0xFF6E6C67),
    hairline: Color(0x17FFFFFF),
    hairlineStrong: Color(0x29FFFFFF),
    accent: Color(0xFFEFEEEB),
    accentSoft: Color(0x1FEFEEEB),
    onAccent: Color(0xFF1E1E1D),
    shadow: Color(0x73000000),
    rec: Color(0xFFFF8A2B),
    ok: Color(0xFF4CC38A),
    okBg: Color(0x244CC38A),
    warn: Color(0xFFE8A33D),
    warnBg: Color(0x24E8A33D),
    warnBorder: Color(0x47E8A33D),
    danger: Color(0xFFF25A5A),
    dangerBg: Color(0x24F25A5A),
    info: Color(0xFF7C95EE),
    infoBg: Color(0x297C95EE),
    toggleOff: Color(0xFF454441),
  );

  static AudarColors of(BuildContext context) =>
      Theme.of(context).extension<AudarColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  AudarColors copyWith() => this;

  @override
  AudarColors lerp(AudarColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AudarColors(
      chrome: c(chrome, other.chrome),
      chromeHover: c(chromeHover, other.chromeHover),
      chromeSelected: c(chromeSelected, other.chromeSelected),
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
      accent: c(accent, other.accent),
      accentSoft: c(accentSoft, other.accentSoft),
      onAccent: c(onAccent, other.onAccent),
      shadow: c(shadow, other.shadow),
      rec: c(rec, other.rec),
      ok: c(ok, other.ok),
      okBg: c(okBg, other.okBg),
      warn: c(warn, other.warn),
      warnBg: c(warnBg, other.warnBg),
      warnBorder: c(warnBorder, other.warnBorder),
      danger: c(danger, other.danger),
      dangerBg: c(dangerBg, other.dangerBg),
      info: c(info, other.info),
      infoBg: c(infoBg, other.infoBg),
      toggleOff: c(toggleOff, other.toggleOff),
    );
  }
}

/// Radii, type scale, spacing, sizes and motion shared by every surface.
///
/// Spacing follows a 4 px grid ([s1] … [s10]); every compact control (button,
/// input, dropdown) is [control] tall so they line up in a row.
abstract final class AudarTokens {
  static const radiusChip = 8.0;
  static const radiusButton = 10.0;
  static const radiusCard = 16.0;
  static const radiusSheet = 16.0;

  static const fsXs = 11.5;
  static const fsSm = 12.5;
  static const fsBase = 14.0;
  static const fsMd = 15.0;
  static const fsLg = 16.0;
  static const fsXl = 20.0;
  static const fsDisplayLg = 34.0;
  static const fsDisplayMd = 40.0;

  /// Face for headings and figures (Figtree, OFL); body text stays the system font.
  static const display = 'Figtree';

  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const s8 = 32.0;
  static const s10 = 40.0;

  /// Height of buttons, inputs and dropdowns.
  static const control = 36.0;

  static const mono = 'JetBrains Mono';
  static const monoFallback = ['SF Mono', 'Menlo', 'Consolas', 'monospace'];

  static const sidebarWidth = 248.0;
  static const contentMaxWidth = 880.0;

  /// Gap between the window edge and the content sheet.
  static const sheetInset = 8.0;

  static const fast = Duration(milliseconds: 120);
  static const state = Duration(milliseconds: 160);
  static const slow = Duration(milliseconds: 240);
  static const ease = Curves.easeOutCubic;

  /// FloatBar capsule (`recording-tip` CSS): always dark, in both themes.
  static const hudBg = Color(0xFF1A1A1A);
  static const hudBorder = Color(0xFF606366);
  static const hudInk = Color(0xFFFFFFFF);
  static const hudMuted = Color(0x99FFFFFF);

  /// Soft elevation for cards that float (menus, the setup card).
  static List<BoxShadow> raised(AudarColors c) => [
    BoxShadow(
      color: c.shadow,
      blurRadius: 24,
      offset: const Offset(0, 8),
      spreadRadius: -6,
    ),
    BoxShadow(color: c.shadow, blurRadius: 2, offset: const Offset(0, 1)),
  ];
}
