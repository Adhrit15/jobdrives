import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The palette: charcoal ink, warm paper and one electric-lime accent. Lime is only ever a
/// fill behind dark text or a mark on charcoal; it is never used as text on a light background,
/// where it would be unreadable. [Brand.limeDeep] is the readable version for that.
class Brand {
  const Brand._();

  static const ink = Color(0xFF121417);
  static const inkSoft = Color(0xFF1D2025);
  static const inkLine = Color(0xFF2E3238);
  static const paper = Color(0xFFF5F4EF);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFE2E0D8);
  static const muted = Color(0xFF5C6068);
  static const lime = Color(0xFFC8F031);
  static const limeSoft = Color(0xFFEEF8CF);
  static const limeDeep = Color(0xFF3F6A00);
  static const onDarkMuted = Color(0xFFB4B8BF);
}

/// Mobile-first, accessible theme: designed at 360dp width, 48dp minimum tap targets, and
/// Material 3 text styles that scale with the system font size.
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final light = brightness == Brightness.light;
    final scheme = light
        ? const ColorScheme(
            brightness: Brightness.light,
            primary: Brand.ink,
            onPrimary: Colors.white,
            primaryContainer: Brand.limeSoft,
            onPrimaryContainer: Brand.ink,
            secondary: Brand.lime,
            onSecondary: Brand.ink,
            secondaryContainer: Brand.limeSoft,
            onSecondaryContainer: Brand.ink,
            tertiary: Brand.limeDeep,
            onTertiary: Colors.white,
            error: Color(0xFFC8341F),
            onError: Colors.white,
            errorContainer: Color(0xFFFBE3DE),
            onErrorContainer: Color(0xFF6E1A0E),
            surface: Brand.paper,
            onSurface: Brand.ink,
            onSurfaceVariant: Brand.muted,
            surfaceContainerLowest: Brand.card,
            surfaceContainerLow: Color(0xFFFAF9F5),
            surfaceContainer: Color(0xFFF0EEE7),
            surfaceContainerHigh: Color(0xFFEAE8E0),
            surfaceContainerHighest: Color(0xFFE4E2D9),
            outline: Color(0xFFA9A69C),
            outlineVariant: Brand.line,
            inverseSurface: Brand.ink,
            onInverseSurface: Colors.white,
            inversePrimary: Brand.lime,
          )
        : const ColorScheme(
            brightness: Brightness.dark,
            primary: Brand.lime,
            onPrimary: Brand.ink,
            primaryContainer: Color(0xFF2F3A12),
            onPrimaryContainer: Brand.limeSoft,
            secondary: Brand.lime,
            onSecondary: Brand.ink,
            secondaryContainer: Color(0xFF2F3A12),
            onSecondaryContainer: Brand.limeSoft,
            tertiary: Brand.lime,
            onTertiary: Brand.ink,
            error: Color(0xFFFF8A75),
            onError: Brand.ink,
            errorContainer: Color(0xFF5A1A10),
            onErrorContainer: Color(0xFFFFDAD3),
            // A step lighter than the charcoal header and navigation bar, so they stand out.
            surface: Color(0xFF1B1E23),
            onSurface: Color(0xFFF1F1EE),
            onSurfaceVariant: Brand.onDarkMuted,
            surfaceContainerLowest: Color(0xFF0A0B0D),
            surfaceContainerLow: Color(0xFF202328),
            surfaceContainer: Brand.inkSoft,
            surfaceContainerHigh: Color(0xFF24282E),
            surfaceContainerHighest: Color(0xFF2C3036),
            outline: Color(0xFF6B7079),
            outlineVariant: Brand.inkLine,
            inverseSurface: Brand.paper,
            onInverseSurface: Brand.ink,
            inversePrimary: Brand.limeDeep,
          );

    final base = light ? Typography.material2021().black : Typography.material2021().white;
    final textTheme = base
        .copyWith(
          displaySmall: base.displaySmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1.2, height: 1.05),
          headlineLarge: base.headlineLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1, height: 1.1),
          headlineMedium: base.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.8, height: 1.1),
          headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.15),
          titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
          titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.1),
          titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          labelMedium: base.labelMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6),
        )
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    const minTap = Size(64, 52);
    final radius = BorderRadius.circular(14);
    final cardColor = light ? Brand.card : const Color(0xFF262A30);
    final lineColor = light ? Brand.line : const Color(0xFF33373E);
    const buttonText = TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 0.1);

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      dividerTheme: DividerThemeData(color: lineColor, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Brand.ink,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Brand.ink,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Brand.lime,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Brand.ink : Brand.onDarkMuted),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            color: s.contains(WidgetState.selected) ? Colors.white : Brand.onDarkMuted,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: light ? Brand.card : Brand.ink,
        indicatorColor: Brand.lime,
        selectedIconTheme: const IconThemeData(color: Brand.ink),
        selectedLabelTextStyle: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w800),
        unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: lineColor),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardColor,
        selectedColor: Brand.lime,
        checkmarkColor: Brand.ink,
        side: BorderSide(color: lineColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(color: Brand.ink, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: lineColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: lineColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: light ? Brand.ink : Brand.lime, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
        floatingLabelStyle: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w700),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: minTap,
          backgroundColor: Brand.lime,
          foregroundColor: Brand.ink,
          disabledBackgroundColor: light ? const Color(0xFFE4E2D9) : Brand.inkLine,
          disabledForegroundColor: scheme.onSurfaceVariant,
          textStyle: buttonText,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: minTap,
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.onSurface, width: 1.5),
          textStyle: buttonText,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: light ? Brand.ink : Brand.lime,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Brand.lime,
        foregroundColor: Brand.ink,
        elevation: 2,
        extendedTextStyle: buttonText,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: light ? Brand.ink : Brand.lime,
        linearTrackColor: light ? const Color(0xFFE4E2D9) : Brand.inkLine,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Brand.ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        actionTextColor: Brand.lime,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: Brand.onDarkMuted,
        indicatorColor: Brand.lime,
        dividerColor: Colors.transparent,
        labelStyle: TextStyle(fontWeight: FontWeight.w800),
      ),
      badgeTheme: const BadgeThemeData(backgroundColor: Brand.lime, textColor: Brand.ink),
    );
  }
}
