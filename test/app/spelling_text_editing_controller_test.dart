import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/spelling_text_editing_controller.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';

void main() {
  testWidgets(
    'Renders red wavy underline for suggestions and clamps stale ranges safely',
    (tester) async {
      final controller = SpellingTextEditingController(text: 'Tôi đi hocj.');
      addTearDown(controller.dispose);
      controller.updateSuggestions(const [
        SpellingSuggestion(start: 7, end: 11, replacement: 'học'),
        SpellingSuggestion(
          start: 99,
          end: 120,
          replacement: 'oops',
        ), // out-of-bounds must not throw
      ]);

      late TextSpan built;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              built = controller.buildTextSpan(
                context: context,
                style: const TextStyle(fontSize: 16),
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
      expect(errorSpan.style?.decorationColor, Colors.red);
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
        home: Builder(
          builder: (context) {
            built = controller.buildTextSpan(
              context: context,
              style: const TextStyle(fontSize: 16),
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
