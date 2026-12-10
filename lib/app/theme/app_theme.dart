import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Trackie's visual language: warm paper / near-black surfaces, one
/// tangerine accent, Manrope type with heavy headings, soft 20 px cards and
/// tinted category tiles. Every screen takes its look from here.
abstract final class AppTheme {
  static const fontFamily = 'Manrope';

  static ThemeData light() => _build(_lightScheme);
  static ThemeData dark() => _build(_darkScheme);

  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFFEA6A3A),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFFFE6DA),
    onPrimaryContainer: Color(0xFF5A1F08),
    secondary: Color(0xFF2E9E6C),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFDDF3E7),
    onSecondaryContainer: Color(0xFF0D3A25),
    tertiary: Color(0xFF4C7DF0),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFE1EAFF),
    onTertiaryContainer: Color(0xFF0E2A66),
    error: Color(0xFFD9443F),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFCE3E1),
    onErrorContainer: Color(0xFF5E1210),
    surface: Color(0xFFF6F4F0),
    onSurface: Color(0xFF1B1B1D),
    onSurfaceVariant: Color(0xFF6E6C68),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFEFECE7),
    surfaceContainerHigh: Color(0xFFE8E5DF),
    surfaceContainerHighest: Color(0xFFE1DED7),
    outline: Color(0xFFB2AFA8),
    outlineVariant: Color(0xFFE6E2DB),
    inverseSurface: Color(0xFF1F1F22),
    onInverseSurface: Color(0xFFF4F2EE),
    inversePrimary: Color(0xFFFF9A72),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    surfaceTint: Colors.transparent,
  );

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFFF7C4C),
    onPrimary: Color(0xFF1E0B03),
    primaryContainer: Color(0xFF3F2014),
    onPrimaryContainer: Color(0xFFFFCDB8),
    secondary: Color(0xFF4CC48F),
    onSecondary: Color(0xFF04180E),
    secondaryContainer: Color(0xFF173528),
    onSecondaryContainer: Color(0xFFBDEFD6),
    tertiary: Color(0xFF7FA3FF),
    onTertiary: Color(0xFF061536),
    tertiaryContainer: Color(0xFF1A2849),
    onTertiaryContainer: Color(0xFFD7E2FF),
    error: Color(0xFFFF6F69),
    onError: Color(0xFF2A0302),
    errorContainer: Color(0xFF3D1716),
    onErrorContainer: Color(0xFFFFD6D3),
    surface: Color(0xFF0F1012),
    onSurface: Color(0xFFF3F2EF),
    onSurfaceVariant: Color(0xFFA2A19D),
    surfaceContainerLowest: Color(0xFF0B0C0D),
    surfaceContainerLow: Color(0xFF18191C),
    surfaceContainer: Color(0xFF202125),
    surfaceContainerHigh: Color(0xFF292A2F),
    surfaceContainerHighest: Color(0xFF323339),
    outline: Color(0xFF5C5C63),
    outlineVariant: Color(0xFF2B2C31),
    inverseSurface: Color(0xFFF3F2EF),
    onInverseSurface: Color(0xFF1B1B1D),
    inversePrimary: Color(0xFFB8471F),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    surfaceTint: Colors.transparent,
  );

  static TextTheme _text(ColorScheme s) {
    final base = Typography.material2021(platform: TargetPlatform.android)
        .black
        .apply(fontFamily: fontFamily);
    TextStyle? t(TextStyle? x, double size, FontWeight w,
            {double spacing = 0, double? height}) =>
        x?.copyWith(
          fontSize: size,
          fontWeight: w,
          letterSpacing: spacing,
          height: height,
          color: s.onSurface,
        );
    return base.copyWith(
      displaySmall: t(base.displaySmall, 40, FontWeight.w800, spacing: -1.2, height: 1.05),
      headlineLarge: t(base.headlineLarge, 32, FontWeight.w800, spacing: -1, height: 1.1),
      headlineMedium: t(base.headlineMedium, 28, FontWeight.w800, spacing: -0.8, height: 1.12),
      headlineSmall: t(base.headlineSmall, 22, FontWeight.w800, spacing: -0.5, height: 1.2),
      titleLarge: t(base.titleLarge, 19, FontWeight.w700, spacing: -0.3),
      titleMedium: t(base.titleMedium, 16, FontWeight.w700, spacing: -0.15),
      titleSmall: t(base.titleSmall, 14, FontWeight.w700),
      bodyLarge: t(base.bodyLarge, 16, FontWeight.w500, height: 1.4),
      bodyMedium: t(base.bodyMedium, 14, FontWeight.w500, height: 1.4),
      bodySmall: t(base.bodySmall, 12.5, FontWeight.w500, height: 1.35)
          ?.copyWith(color: s.onSurfaceVariant),
      labelLarge: t(base.labelLarge, 14, FontWeight.w700),
      labelMedium: t(base.labelMedium, 12.5, FontWeight.w700),
      labelSmall: t(base.labelSmall, 11, FontWeight.w700, spacing: 0.2),
    );
  }

  static ThemeData _build(ColorScheme s) {
    final text = _text(s);
    final dark = s.brightness == Brightness.dark;
    final radius12 = BorderRadius.circular(12);
    final radius16 = BorderRadius.circular(16);

    return ThemeData(
      useMaterial3: true,
      colorScheme: s,
      fontFamily: fontFamily,
      textTheme: text,
      scaffoldBackgroundColor: s.surface,
      canvasColor: s.surface,
      splashFactory: InkSparkle.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      dividerTheme: DividerThemeData(color: s.outlineVariant, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        foregroundColor: s.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
            : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      ),
      cardTheme: CardThemeData(
        color: s.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: dark ? BorderSide.none : BorderSide(color: s.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        elevation: 0,
        backgroundColor: s.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: s.primaryContainer,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 24,
              color: states.contains(WidgetState.selected)
                  ? s.onPrimaryContainer
                  : s.onSurfaceVariant,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            text.labelSmall!.copyWith(
              fontSize: 11.5,
              color: states.contains(WidgetState.selected)
                  ? s.onSurface
                  : s.onSurfaceVariant,
            )),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: s.primary,
        foregroundColor: s.onPrimary,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        highlightElevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        extendedTextStyle: text.labelLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: radius16),
          textStyle: text.labelLarge!.copyWith(fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          foregroundColor: s.onSurface,
          side: BorderSide(color: s.outlineVariant, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: radius16),
          textStyle: text.labelLarge!.copyWith(fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: s.primary,
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(borderRadius: radius12),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: s.onSurface),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: s.surfaceContainer,
        selectedColor: s.onSurface,
        disabledColor: s.surfaceContainer,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: radius12),
        labelStyle: text.labelMedium!.copyWith(color: s.onSurface),
        secondaryLabelStyle: text.labelMedium!.copyWith(color: s.surface),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        checkmarkColor: s.surface,
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: s.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: radius16, borderSide: BorderSide.none),
        enabledBorder:
            OutlineInputBorder(borderRadius: radius16, borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: radius16, borderSide: BorderSide(color: s.primary, width: 1.5)),
        errorBorder: OutlineInputBorder(
            borderRadius: radius16, borderSide: BorderSide(color: s.error, width: 1.5)),
        hintStyle: text.bodyLarge!.copyWith(color: s.onSurfaceVariant),
        labelStyle: text.bodyMedium!.copyWith(color: s.onSurfaceVariant),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: s.outline,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: s.inverseSurface,
        contentTextStyle: text.bodyMedium!.copyWith(color: s.onInverseSurface),
        actionTextColor: s.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: radius16),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
        iconColor: s.onSurfaceVariant,
        titleTextStyle: text.bodyLarge!.copyWith(fontWeight: FontWeight.w600),
        subtitleTextStyle: text.bodySmall,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) =>
            st.contains(WidgetState.selected) ? s.onPrimary : s.outline),
        trackColor: WidgetStateProperty.resolveWith((st) =>
            st.contains(WidgetState.selected) ? s.primary : s.surfaceContainerHigh),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: s.primary,
        linearTrackColor: s.surfaceContainerHigh,
        circularTrackColor: s.surfaceContainerHigh,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        headerHeadlineStyle: text.headlineSmall,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: s.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((st) =>
            st.contains(WidgetState.selected) ? s.primary : s.outline),
      ),
    );
  }
}
