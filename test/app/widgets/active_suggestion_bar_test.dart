import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/theme/app_theme.dart';
import 'package:nhandienchuviettay/app/widgets/active_suggestion_bar.dart';

void main() {
  testWidgets('Calls onApply and onIgnore with accessible touch targets', (
    tester,
  ) async {
    var applied = 0;
    var ignored = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ActiveSuggestionBar(
            originalText: 'hocj',
            replacement: 'học',
            onApply: () => applied++,
            onIgnore: () => ignored++,
          ),
        ),
      ),
    );

    final applySize = tester.getSize(
      find.widgetWithText(FilledButton, 'Áp dụng'),
    );
    final ignoreSize = tester.getSize(
      find.widgetWithText(TextButton, 'Bỏ qua'),
    );
    expect(applySize.height, greaterThanOrEqualTo(40));
    expect(ignoreSize.height, greaterThanOrEqualTo(40));

    await tester.tap(find.text('Áp dụng'));
    await tester.tap(find.text('Bỏ qua'));
    expect(applied, 1);
    expect(ignored, 1);
  });

  testWidgets(
    'Does not overflow on narrow 320dp screen with long Vietnamese phrase',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: ActiveSuggestionBar(
                originalText:
                    'một cụm từ sai chính tả rất dài trong văn bản OCR',
                replacement:
                    'một cụm từ đúng chính tả rất dài trong văn bản OCR',
                onApply: () {},
                onIgnore: () {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Áp dụng'), findsOneWidget);
      expect(find.text('Bỏ qua'), findsOneWidget);
    },
  );
}
