import 'package:flutter/material.dart';

import 'tokens.dart';

/// Material theme dressed in the original's tokens: system font, ink primary
/// buttons, hairline outlines and the dark #171717 tooltips/snackbars.
ThemeData speaklyTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? SpeaklyColors.dark : SpeaklyColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.ink,
    onPrimary: c.bg,
    secondary: c.ink2,
    onSecondary: c.bg,
    error: c.danger,
    onError: Colors.white,
    surface: c.bg,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    outline: c.hairlineStrong,
    outlineVariant: c.hairline,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.panel,
    surfaceContainer: c.panel,
    surfaceContainerHigh: c.panel2,
    surfaceContainerHighest: c.panel2,
    primaryContainer: c.panel2,
    onPrimaryContainer: c.ink,
    errorContainer: c.dangerBg,
    onErrorContainer: c.danger,
  );
  final base = ThemeData(useMaterial3: true, brightness: brightness, colorScheme: scheme);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton));
  // Derived from the theme typography so the platform font family carries over.
  final buttonText = base.textTheme.labelLarge!.copyWith(
    fontSize: SpeaklyTokens.fsBase,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.07,
  );
  const buttonPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
  final hairlineBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton),
    borderSide: BorderSide(color: c.hairlineStrong),
  );

  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: c.panelHover,
    dividerColor: c.hairline,
    extensions: [c],
    textTheme: base.textTheme.apply(bodyColor: c.ink, displayColor: c.ink),
    dividerTheme: DividerThemeData(color: c.hairline, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.muted, size: 18),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.ink,
        foregroundColor: c.bg,
        disabledBackgroundColor: c.panel3,
        disabledForegroundColor: c.muted2,
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        backgroundColor: c.bg,
        disabledForegroundColor: c.muted2,
        side: BorderSide(color: c.hairlineStrong),
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.muted,
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.muted,
        hoverColor: c.panel2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      labelStyle: TextStyle(color: c.muted, fontSize: SpeaklyTokens.fsBase),
      floatingLabelStyle: TextStyle(color: c.ink, fontSize: SpeaklyTokens.fsBase),
      border: hairlineBorder,
      enabledBorder: hairlineBorder,
      focusedBorder: hairlineBorder.copyWith(borderSide: BorderSide(color: c.ink, width: 1.2)),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.bg),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton),
            side: BorderSide(color: c.hairline),
          ),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.bg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton),
        side: BorderSide(color: c.hairline),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard)),
      titleTextStyle: TextStyle(
        fontSize: SpeaklyTokens.fsLg,
        fontWeight: FontWeight.w600,
        color: c.ink,
        letterSpacing: -0.16,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 22, offset: Offset(0, 8))],
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: SpeaklyTokens.fsSm),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF171717),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: SpeaklyTokens.fsBase),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton)),
      elevation: 0,
      width: 420,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.ink, linearTrackColor: c.panel3),
  );
}
