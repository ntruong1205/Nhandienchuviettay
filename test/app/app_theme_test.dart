import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/theme/app_theme.dart';

void main() {
  test('AppTheme.light configures seed color, SpellingThemeColors, and Vietnamese line height', () {
    final theme = AppTheme.light();
    final colors = theme.extension<SpellingThemeColors>();

    expect(colors, isNotNull);
    expect(colors!.errorUnderline, const Color(0xFFDC2626));
    expect(colors.activeErrorFill, const Color(0x24DC2626));
    expect(colors.suggestionAccent, const Color(0xFF0F766E));
    expect(colors.subtleSurface, const Color(0xFFF1F5F4));
    expect(AppTheme.editorTextStyle.fontSize, 16);
    expect(AppTheme.editorTextStyle.height, 1.65);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF7FAF9));
  });

  test('SpellingThemeColors supports copyWith and lerp', () {
    const a = SpellingThemeColors.light;
    final b = a.copyWith(errorUnderline: const Color(0xFF000000));
    final mid = a.lerp(b, 0.5);

    expect(b.errorUnderline, const Color(0xFF000000));
    expect(
      mid.errorUnderline,
      Color.lerp(a.errorUnderline, b.errorUnderline, 0.5),
    );
  });
}
