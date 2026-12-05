import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/spelling_text_editing_controller.dart';
import 'package:nhandienchuviettay/app/theme/app_theme.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';

void main() {
  testWidgets(
    'Renders theme red wavy underline, active error tint, and clamps stale ranges safely',
    (tester) async {
      final controller = SpellingTextEditingController(text: 'Tôi đi hocj.');
      addTearDown(controller.dispose);
      const active = SpellingSuggestion(start: 7, end: 11, replacement: 'học');
      controller.updateSuggestions(const [
        active,
        SpellingSuggestion(start: 99, end: 120, replacement: 'oops'),
      ], active: active);

      late TextSpan built;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              built = controller.buildTextSpan(
                context: context,
                style: AppTheme.editorTextStyle,
                withComposing: true,
              );
              return const SizedBox();
            },
          ),
        ),
      );

      final children = built.children!.cast<TextSpan>();
      final errorSpan = children.firstWhere((s) => s.text == 'hocj');
      expect(errorSpan.style?.decoration, TextDecoration.underline);
      expect(errorSpan.style?.decorationStyle, TextDecorationStyle.wavy);
      expect(errorSpan.style?.decorationColor, const Color(0xFFDC2626));
      expect(errorSpan.style?.backgroundColor, const Color(0x24DC2626));
    },
  );

  testWidgets('Preserves active IME composing text without throwing', (
    tester,
  ) async {
    final controller = SpellingTextEditingController();
    addTearDown(controller.dispose);
    controller.value = const TextEditingValue(
      text: 'Tôi đi hocj',
      selection: TextSelection.collapsed(offset: 11),
      composing: TextRange(start: 7, end: 11),
    );
    controller.updateSuggestions(const [
      SpellingSuggestion(start: 7, end: 11, replacement: 'học'),
    ]);

    late TextSpan built;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) {
            built = controller.buildTextSpan(
              context: context,
              style: AppTheme.editorTextStyle,
              withComposing: true,
            );
            return const SizedBox();
          },
        ),
      ),
    );

    expect(built.toPlainText(), 'Tôi đi hocj');
  });
}
