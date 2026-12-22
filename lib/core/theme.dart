import 'package:flutter/material.dart';

class AppColors {
  static const cobalt = Color(0xFF1129A6);
  static const cobaltDeep = Color(0xFF0A1A6E);
  static const cobaltSoft = Color(0xFFE8ECFF);
  static const cream = Color(0xFFFFF7E7);
  static const paper = Color(0xFFFFFBF2);
  static const orange = Color(0xFFF35B12);
  static const orangeDeep = Color(0xFFC43D05);
  static const orangeSoft = Color(0xFFFFE3D1);
  static const sage = Color(0xFFA8B88C);
  static const aubergine = Color(0xFF321529);
  static const aubergineLight = Color(0xFF4A2340);
  static const peach = Color(0xFFF6AF84);
  static const ink = Color(0xFF14224A);
  static const inkSoft = Color(0xFF5A627B);
  static const hairline = Color(0xFFE7DFD0);
  static const red = Color(0xFFB3261E);
  static const green = Color(0xFF2F6B4F);

  static const darkBackground = Color(0xFF0B1026);
  static const darkSurface = Color(0xFF151C3B);
  static const darkCard = Color(0xFF1C2347);
  static const darkInk = Color(0xFFF7F0DE);
  static const darkMuted = Color(0xFFADB4CC);
}

class AppTheme {
  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.cobalt,
      onPrimary: AppColors.cream,
      primaryContainer: AppColors.cobaltSoft,
      onPrimaryContainer: AppColors.cobaltDeep,
      secondary: AppColors.orange,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.orangeSoft,
      onSecondaryContainer: AppColors.orangeDeep,
      tertiary: AppColors.sage,
      onTertiary: AppColors.aubergine,
      tertiaryContainer: Color(0xFFE5EAD9),
      onTertiaryContainer: AppColors.aubergine,
      error: AppColors.red,
      onError: Colors.white,
      surface: AppColors.paper,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkSoft,
      outline: AppColors.hairline,
      outlineVariant: Color(0xFFF1E9DA),
      surfaceContainerHighest: Color(0xFFF4EDE0),
      shadow: Color(0x2611224A),
    );
    return _base(scheme);
  }

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFB9C5FF),
      onPrimary: AppColors.cobaltDeep,
      primaryContainer: AppColors.cobalt,
      onPrimaryContainer: AppColors.cream,
      secondary: Color(0xFFFF9A62),
      onSecondary: Color(0xFF431800),
      secondaryContainer: Color(0xFF6E2B08),
      onSecondaryContainer: Color(0xFFFFD9C5),
      tertiary: AppColors.sage,
      onTertiary: AppColors.aubergine,
      tertiaryContainer: Color(0xFF34412A),
      onTertiaryContainer: Color(0xFFE7EDDB),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
      surface: AppColors.darkBackground,
      onSurface: AppColors.darkInk,
      onSurfaceVariant: AppColors.darkMuted,
      outline: Color(0xFF3B4467),
      outlineVariant: Color(0xFF293256),
      surfaceContainerHighest: AppColors.darkCard,
      shadow: Colors.black54,
    );
    return _base(scheme);
  }

  static ThemeData _base(ColorScheme scheme) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'NunitoSans',
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SoftPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
    final text = base.textTheme
        .apply(
          fontFamily: 'NunitoSans',
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        )
        .copyWith(
          displayLarge: TextStyle(
            fontFamily: 'Fraunces',
            fontSize: 48,
            height: 1.02,
            fontWeight: FontWeight.w600,
            letterSpacing: -1.4,
            color: scheme.onSurface,
          ),
          displayMedium: TextStyle(
            fontFamily: 'Fraunces',
            fontSize: 38,
            height: 1.05,
            fontWeight: FontWeight.w600,
            letterSpacing: -1,
            color: scheme.onSurface,
          ),
          headlineLarge: TextStyle(
            fontFamily: 'Fraunces',
            fontSize: 30,
            height: 1.1,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            color: scheme.onSurface,
          ),
          headlineMedium: TextStyle(
            fontFamily: 'Fraunces',
            fontSize: 25,
            height: 1.15,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
          headlineSmall: TextStyle(
            fontFamily: 'NunitoSans',
            fontSize: 22,
            height: 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: scheme.onSurface,
          ),
          titleLarge: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: scheme.onSurface,
          ),
          titleMedium: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
          titleSmall: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
            color: scheme.onSurface,
          ),
          bodyLarge: TextStyle(
            fontSize: 17,
            height: 1.42,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface,
          ),
          bodyMedium: TextStyle(
            fontSize: 15,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface,
          ),
          bodySmall: TextStyle(
            fontSize: 13,
            height: 1.35,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          ),
          labelLarge: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
            color: scheme.onPrimary,
          ),
          labelMedium: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: scheme.onSurfaceVariant,
          ),
        );
    return base.copyWith(
      textTheme: text,
      iconTheme: IconThemeData(color: scheme.onSurface, size: 24),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 68,
        titleTextStyle: text.headlineSmall,
      ),
      cardTheme: CardThemeData(
        color: scheme.brightness == Brightness.dark
            ? AppColors.darkCard
            : Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(56, 56),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          backgroundColor: scheme.secondary,
          foregroundColor: scheme.onSecondary,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, 56),
          textStyle: text.labelLarge?.copyWith(color: scheme.primary),
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.outline, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.primary,
          textStyle: text.labelMedium?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w800,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.onSurface,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.brightness == Brightness.dark
            ? AppColors.darkSurface
            : const Color(0xFFF8F1E4),
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.brightness == Brightness.dark
            ? AppColors.darkCard
            : Colors.white,
        selectedColor: scheme.primary,
        disabledColor: scheme.outlineVariant,
        labelStyle: text.labelMedium,
        secondaryLabelStyle: text.labelMedium?.copyWith(
          color: scheme.onPrimary,
        ),
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        showCheckmark: false,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        modalBackgroundColor: scheme.surface,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.brightness == Brightness.dark
            ? const Color(0xFFEDE5D3)
            : AppColors.ink,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.brightness == Brightness.dark
              ? AppColors.ink
              : AppColors.cream,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        backgroundColor: scheme.brightness == Brightness.dark
            ? AppColors.darkSurface
            : Colors.white,
        indicatorColor: scheme.secondaryContainer,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.secondary, size: 25);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return text.labelMedium?.copyWith(
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
          );
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.secondary,
        linearTrackColor: scheme.outlineVariant,
        circularTrackColor: scheme.outlineVariant,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurfaceVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.outlineVariant,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.secondary,
        thumbColor: scheme.secondary,
        inactiveTrackColor: scheme.outlineVariant,
        overlayColor: scheme.secondary.withValues(alpha: 0.15),
        trackHeight: 5,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.secondary,
        selectionColor: scheme.secondary.withValues(alpha: 0.25),
        selectionHandleColor: scheme.secondary,
      ),
    );
  }
}

class PrepPalette {
  static const background = Color(0xFF2B1224);
  static const surface = Color(0xFF3A1B30);
  static const card = Color(0xFF48233C);
  static const cardAlt = Color(0xFF553049);
  static const ink = Color(0xFFFFEBDD);
  static const muted = Color(0xFFD8B9AE);
  static const peach = Color(0xFFF7B58B);
  static const sage = Color(0xFFB6C49B);
  static const sageDeep = Color(0xFF6F8058);
  static const line = Color(0xFF765064);
  static const cream = Color(0xFFFFF3E3);
  static const warning = Color(0xFFFFC69D);
}

ThemeData prepTheme() {
  final base = AppTheme.dark();
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: PrepPalette.peach,
    onPrimary: PrepPalette.background,
    primaryContainer: PrepPalette.cardAlt,
    onPrimaryContainer: PrepPalette.ink,
    secondary: PrepPalette.sage,
    onSecondary: PrepPalette.background,
    secondaryContainer: PrepPalette.cardAlt,
    onSecondaryContainer: PrepPalette.ink,
    tertiary: PrepPalette.peach,
    onTertiary: PrepPalette.background,
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    surface: PrepPalette.background,
    onSurface: PrepPalette.ink,
    onSurfaceVariant: PrepPalette.muted,
    outline: PrepPalette.line,
    outlineVariant: Color(0xFF5B394D),
    surfaceContainerHighest: PrepPalette.card,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: PrepPalette.background,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: PrepPalette.background,
      foregroundColor: PrepPalette.ink,
      titleTextStyle: base.textTheme.headlineLarge?.copyWith(
        color: PrepPalette.cream,
      ),
    ),
    cardTheme: base.cardTheme.copyWith(color: PrepPalette.card),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(56, 56),
        backgroundColor: PrepPalette.peach,
        foregroundColor: PrepPalette.background,
        textStyle: base.textTheme.labelLarge?.copyWith(
          color: PrepPalette.background,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
    textTheme: base.textTheme.apply(
      bodyColor: PrepPalette.ink,
      displayColor: PrepPalette.ink,
    ),
  );
}

class _SoftPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SoftPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: Tween<double>(begin: 0.6, end: 1).animate(curved),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.025, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
