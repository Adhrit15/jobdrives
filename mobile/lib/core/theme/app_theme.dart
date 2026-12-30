import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The palette: a blue-black night, translucent glass over it, and three accents that mean something:
/// lime for jobs and the main action, aqua for walk-in drives, coral for hiring.
class Brand {
  const Brand._();

  static const ink = Color(0xFF080C12);
  static const inkSoft = Color(0xFF121A25);
  static const inkLine = Color(0xFF263141);
  static const lime = Color(0xFFC8F031);
  static const limeSoft = Color(0xFFEEF8CF);
  static const mint = Color(0xFF6FF0B0);
  static const aqua = Color(0xFF4ADFD3);
  static const coral = Color(0xFFFF9270);
  static const amber = Color(0xFFFFC25C);
  static const onDarkMuted = Color(0xFFAEBAC9);
  static const glassLine = Color(0x24FFFFFF);

  static LinearGradient glass([double strength = 1]) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Colors.white.withValues(alpha: 0.095 * strength),
      Colors.white.withValues(alpha: 0.04 * strength),
    ],
  );
}

/// Mobile-first, accessible theme: designed at 360dp width, 48dp minimum tap targets, and
/// Material 3 text styles that scale with the system font size.
class AppTheme {
  const AppTheme._();

  static const _display = 'RobotoCondensed';

  static ThemeData dark() {
    const scheme = ColorScheme(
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
      surface: Brand.inkSoft,
      onSurface: Color(0xFFF2F6FA),
      onSurfaceVariant: Brand.onDarkMuted,
      surfaceContainerLowest: Color(0xFF05080C),
      surfaceContainerLow: Color(0xFF16202C),
      surfaceContainer: Brand.inkSoft,
      surfaceContainerHigh: Color(0xFF1A2532),
      surfaceContainerHighest: Color(0xFF22303F),
      outline: Color(0xFF6C7C90),
      outlineVariant: Brand.inkLine,
      inverseSurface: Color(0xFFF2F6FA),
      onInverseSurface: Brand.ink,
      inversePrimary: Color(0xFF3F6A00),
    );

    final base = Typography.material2021().white.apply(fontFamily: 'Roboto');
    TextStyle? display(TextStyle? t, double size, double height) => t?.copyWith(
      fontFamily: _display,
      fontSize: size,
      height: height,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * 0.018,
    );
    final textTheme = base
        .copyWith(
          displayLarge: display(base.displayLarge, 76, 1),
          displaySmall: display(base.displaySmall, 44, 1.02),
          headlineLarge: display(base.headlineLarge, 38, 1.05),
          headlineMedium: display(base.headlineMedium, 34, 1.06),
          headlineSmall: display(base.headlineSmall, 27, 1.1),
          titleLarge: display(base.titleLarge, 23, 1.15),
          titleMedium: base.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.1),
          titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          bodyLarge: base.bodyLarge?.copyWith(letterSpacing: 0.05),
          bodyMedium: base.bodyMedium?.copyWith(fontSize: 14.5, letterSpacing: 0.05),
          labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          labelMedium: base.labelMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.3),
        )
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    const minTap = Size(64, 52);
    final radius = BorderRadius.circular(14);
    // Translucent, so the moving background shows through.
    const cardColor = Color(0x12FFFFFF);
    const menuColor = Color(0xFF16202C);
    const lineColor = Brand.glassLine;
    const smooth = Duration(milliseconds: 260);
    const buttonText = TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700, fontSize: 16);

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      textTheme: textTheme,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: menuColor,
      splashColor: Brand.lime.withValues(alpha: 0.10),
      highlightColor: Colors.white.withValues(alpha: 0.04),
      hoverColor: Colors.white.withValues(alpha: 0.05),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      dividerTheme: DividerThemeData(color: lineColor, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        height: 68,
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
        backgroundColor: Colors.transparent,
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
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: lineColor),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardColor,
        selectedColor: Brand.lime,
        checkmarkColor: Brand.ink,
        side: BorderSide(color: lineColor),
        shape: const StadiumBorder(),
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
          borderSide: const BorderSide(color: Brand.lime, width: 2),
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
        style:
            FilledButton.styleFrom(
              minimumSize: minTap,
              backgroundColor: Brand.lime,
              foregroundColor: Brand.ink,
              disabledBackgroundColor: Brand.inkLine,
              disabledForegroundColor: scheme.onSurfaceVariant,
              textStyle: buttonText,
              shadowColor: Brand.mint,
              animationDuration: smooth,
              shape: RoundedRectangleBorder(borderRadius: radius),
            ).copyWith(
              elevation: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.hovered) || s.contains(WidgetState.focused) ? 12 : 0,
              ),
              // The fill slides from lime to mint under the pointer.
              backgroundBuilder: (_, states, child) {
                if (states.contains(WidgetState.disabled)) return child ?? const SizedBox.shrink();
                final over = states.contains(WidgetState.hovered) || states.contains(WidgetState.focused);
                return AnimatedContainer(
                  duration: smooth,
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      begin: Alignment(over ? -2.4 : -1, 0),
                      end: Alignment(over ? 1 : 2.4, 0),
                      colors: const [Brand.lime, Brand.mint],
                    ),
                  ),
                  child: child,
                );
              },
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              minimumSize: minTap,
              foregroundColor: scheme.onSurface,
              backgroundColor: cardColor,
              textStyle: buttonText,
              animationDuration: smooth,
              shape: RoundedRectangleBorder(borderRadius: radius),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (s) => BorderSide(
                  color: s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
                      ? Brand.lime
                      : const Color(0x52FFFFFF),
                ),
              ),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: Brand.lime,
          textStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Brand.lime,
        foregroundColor: Brand.ink,
        elevation: 6,
        hoverElevation: 14,
        extendedTextStyle: buttonText,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: Brand.lime, linearTrackColor: const Color(0x1FFFFFFF)),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF22303F),
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        actionTextColor: Brand.lime,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: menuColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: menuColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: lineColor),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Brand.lime : cardColor,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Brand.ink : scheme.onSurface,
          ),
          side: const WidgetStatePropertyAll(BorderSide(color: lineColor)),
          animationDuration: smooth,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: menuColor,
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
