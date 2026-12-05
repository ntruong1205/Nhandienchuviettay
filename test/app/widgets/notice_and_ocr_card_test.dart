import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/theme/app_theme.dart';
import 'package:nhandienchuviettay/app/widgets/notice_banner.dart';
import 'package:nhandienchuviettay/app/widgets/original_ocr_card.dart';

void main() {
  testWidgets(
    'NoticeBanner displays message, icon, and optional retry action',
    (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: NoticeBanner(
              message: 'Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.',
              tone: NoticeTone.warning,
              actionLabel: 'Chụp lại',
              onAction: () => retried++,
            ),
          ),
        ),
      );

      expect(
        find.text('Chưa thấy chữ trong ảnh. Hãy chụp rõ hơn.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Chụp lại'));
      expect(retried, 1);
    },
  );

  testWidgets('OriginalOcrCard expands to reveal SelectableText', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: OriginalOcrCard(originalText: 'Em là học xinh.'),
        ),
      ),
    );

    expect(find.byType(SelectableText), findsNothing);
    await tester.tap(find.text('Văn bản OCR gốc'));
    await tester.pumpAndSettle();

    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Em là học xinh.'), findsOneWidget);
  });
}
