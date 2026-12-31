import 'package:flutter/material.dart';

import 'tokens.dart';

/// Material theme built from the app's tokens: system font, ink primary
/// buttons, hairline outlines, one [AudarTokens.control]-tall row of controls,
/// soft elevated menus and dark tooltips/snackbars.
ThemeData audarTheme(Brightness brightness) {
  final c = brightness == Brightness.dark
      ? AudarColors.dark
      : AudarColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.ink,
    onPrimary: c.bg,
    secondary: c.accent,
    onSecondary: c.onAccent,
    tertiary: c.accent,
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
    shadow: c.shadow,
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
  final radius = BorderRadius.circular(AudarTokens.radiusButton);
  final buttonShape = RoundedRectangleBorder(borderRadius: radius);
  // Derived from the theme typography so the platform font family carries over.
  final buttonText = base.textTheme.labelLarge!.copyWith(
    fontSize: AudarTokens.fsBase,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.05,
  );
  const buttonPadding = EdgeInsets.symmetric(horizontal: 16);
  const buttonSize = Size(0, AudarTokens.control);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AudarTokens.radiusButton + 2),
    side: BorderSide(color: c.hairlineStrong),
  );
  final text = base.textTheme.apply(bodyColor: c.ink, displayColor: c.ink);

  return base.copyWith(
    scaffoldBackgroundColor: c.chrome,
    canvasColor: c.bg,
    cardColor: c.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: c.panelHover,
    focusColor: c.accentSoft,
    dividerColor: c.hairline,
    extensions: [c],
    textTheme: text.copyWith(
      bodyMedium: text.bodyMedium!.copyWith(
        fontSize: AudarTokens.fsBase,
        height: 1.45,
      ),
      bodySmall: text.bodySmall!.copyWith(
        fontSize: AudarTokens.fsSm,
        color: c.muted,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accentSoft,
      selectionHandleColor: c.accent,
    ),
    dividerTheme: DividerThemeData(color: c.hairline, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.muted, size: 18),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            backgroundColor: c.ink,
            foregroundColor: c.bg,
            disabledBackgroundColor: c.panel2,
            disabledForegroundColor: c.muted2,
            minimumSize: buttonSize,
            shape: buttonShape,
            padding: buttonPadding,
            textStyle: buttonText,
            elevation: 0,
          ).copyWith(
            overlayColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.hovered)
                  ? c.bg.withValues(alpha: 0.10)
                  : null,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      // Secondary actions are tonal: a soft fill, no outline.
      style:
          OutlinedButton.styleFrom(
            foregroundColor: c.ink,
            backgroundColor: c.panel2,
            disabledForegroundColor: c.muted2,
            disabledBackgroundColor: c.panel,
            minimumSize: buttonSize,
            side: BorderSide.none,
            shape: buttonShape,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            textStyle: buttonText,
          ).copyWith(
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled)
                  ? c.panel
                  : (s.contains(WidgetState.hovered) ||
                            s.contains(WidgetState.pressed)
                        ? c.panel3
                        : c.panel2),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          TextButton.styleFrom(
            foregroundColor: c.ink2,
            disabledForegroundColor: c.muted2,
            minimumSize: buttonSize,
            shape: buttonShape,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: buttonText.copyWith(fontWeight: FontWeight.w500),
          ).copyWith(
            overlayColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.hovered) ? c.panel2 : null,
            ),
          ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.muted,
        hoverColor: c.panel2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AudarTokens.radiusChip + 1),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.bg,
      hoverColor: Colors.transparent,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: TextStyle(color: c.muted2, fontSize: AudarTokens.fsBase),
      labelStyle: TextStyle(color: c.muted, fontSize: AudarTokens.fsBase),
      floatingLabelStyle: TextStyle(color: c.muted, fontSize: AudarTokens.fsSm),
      helperStyle: TextStyle(color: c.muted, fontSize: AudarTokens.fsSm),
      prefixIconColor: c.muted,
      suffixIconColor: c.muted,
      border: border(c.hairlineStrong),
      enabledBorder: border(c.hairlineStrong),
      disabledBorder: border(c.hairline),
      focusedBorder: border(c.accent, 1.5),
      errorBorder: border(c.danger),
      focusedErrorBorder: border(c.danger, 1.5),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.bg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shadowColor: WidgetStatePropertyAll(c.shadow),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.bg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shadowColor: WidgetStatePropertyAll(c.shadow),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: c.shadow,
      menuPadding: const EdgeInsets.all(4),
      shape: menuShape,
      textStyle: TextStyle(fontSize: AudarTokens.fsBase, color: c.ink),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: AudarTokens.fsBase, color: c.ink),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: c.shadow,
      barrierColor: Colors.black.withValues(
        alpha: brightness == Brightness.dark ? 0.55 : 0.28,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard + 2),
        side: BorderSide(color: c.hairline),
      ),
      titleTextStyle: TextStyle(
        fontSize: AudarTokens.fsLg + 1,
        fontWeight: FontWeight.w600,
        color: c.ink,
        letterSpacing: -0.2,
      ),
      contentTextStyle: TextStyle(
        fontSize: AudarTokens.fsBase,
        color: c.ink2,
        height: 1.5,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: const Color(0xF2181818),
        borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      textStyle: const TextStyle(
        color: Colors.white,
        fontSize: AudarTokens.fsSm,
      ),
      waitDuration: const Duration(milliseconds: 450),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1F1F22),
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: AudarTokens.fsBase,
      ),
      actionTextColor: c.accent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton + 2),
      ),
      elevation: 6,
      width: 420,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(6),
      thumbColor: WidgetStatePropertyAll(c.muted2.withValues(alpha: 0.45)),
      crossAxisMargin: 3,
      mainAxisMargin: 4,
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      side: BorderSide(color: c.hairlineStrong, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(c.onAccent),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : c.hairlineStrong,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: c.accent,
      inactiveTrackColor: c.panel3,
      thumbColor: c.bg,
      overlayColor: c.accentSoft,
      trackHeight: 4,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.muted,
      linearTrackColor: c.panel2,
    ),
    listTileTheme: ListTileThemeData(
      dense: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusChip + 1),
      ),
      titleTextStyle: TextStyle(fontSize: AudarTokens.fsBase, color: c.ink),
      subtitleTextStyle: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
