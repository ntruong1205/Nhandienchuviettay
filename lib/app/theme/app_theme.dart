import 'package:flutter/material.dart';

@immutable
final class SpellingThemeColors extends ThemeExtension<SpellingThemeColors> {
  const SpellingThemeColors({
    required this.errorUnderline,
    required this.activeErrorFill,
    required this.suggestionAccent,
    required this.warningBackground,
    required this.warningForeground,
    required this.successBackground,
    required this.successForeground,
    required this.subtleSurface,
  });

  final Color errorUnderline;
  final Color activeErrorFill;
  final Color suggestionAccent;
  final Color warningBackground;
  final Color warningForeground;
  final Color successBackground;
  final Color successForeground;
  final Color subtleSurface;

  static const SpellingThemeColors light = SpellingThemeColors(
    errorUnderline: Color(0xFFDC2626),
    activeErrorFill: Color(0x24DC2626),
    suggestionAccent: Color(0xFF0F766E),
    warningBackground: Color(0xFFFEF3C7),
    warningForeground: Color(0xFF92400E),
    successBackground: Color(0xFFDCFCE7),
    successForeground: Color(0xFF166534),
    subtleSurface: Color(0xFFF1F5F4),
  );

  static SpellingThemeColors of(BuildContext context) {
    return Theme.of(context).extension<SpellingThemeColors>() ?? light;
  }

  @override
  SpellingThemeColors copyWith({
    Color? errorUnderline,
    Color? activeErrorFill,
    Color? suggestionAccent,
    Color? warningBackground,
    Color? warningForeground,
    Color? successBackground,
    Color? successForeground,
    Color? subtleSurface,
  }) {
    return SpellingThemeColors(
      errorUnderline: errorUnderline ?? this.errorUnderline,
      activeErrorFill: activeErrorFill ?? this.activeErrorFill,
      suggestionAccent: suggestionAccent ?? this.suggestionAccent,
      warningBackground: warningBackground ?? this.warningBackground,
      warningForeground: warningForeground ?? this.warningForeground,
      successBackground: successBackground ?? this.successBackground,
      successForeground: successForeground ?? this.successForeground,
      subtleSurface: subtleSurface ?? this.subtleSurface,
    );
  }

  @override
  SpellingThemeColors lerp(
    covariant ThemeExtension<SpellingThemeColors>? other,
    double t,
  ) {
    if (other is! SpellingThemeColors) {
      return this;
    }
    return SpellingThemeColors(
      errorUnderline: Color.lerp(errorUnderline, other.errorUnderline, t)!,
      activeErrorFill: Color.lerp(activeErrorFill, other.activeErrorFill, t)!,
      suggestionAccent: Color.lerp(
        suggestionAccent,
        other.suggestionAccent,
        t,
      )!,
      warningBackground: Color.lerp(
        warningBackground,
        other.warningBackground,
        t,
      )!,
      warningForeground: Color.lerp(
        warningForeground,
        other.warningForeground,
        t,
      )!,
      successBackground: Color.lerp(
        successBackground,
        other.successBackground,
        t,
      )!,
      successForeground: Color.lerp(
        successForeground,
        other.successForeground,
        t,
      )!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
    );
  }
}

abstract final class AppTheme {
  static const Color seedColor = Color(0xFF116358);
  static const Color scaffoldSurface = Color(0xFFF7FAF9);
  static const Color borderColor = Color(0xFFCBD5D2);

  static const TextStyle editorTextStyle = TextStyle(
    fontSize: 16,
    height: 1.65,
  );

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(seedColor: seedColor);
    const borderRadius = BorderRadius.all(Radius.circular(12));

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldSurface,
      appBarTheme: const AppBarTheme(
        backgroundColor: scaffoldSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: const OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      extensions: const [SpellingThemeColors.light],
    );
  }
}
