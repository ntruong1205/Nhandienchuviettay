import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/theme/app_theme.dart';
import 'package:nhandienchuviettay/app/widgets/scan_action_card.dart';
import 'package:nhandienchuviettay/app/widgets/status_pill.dart';

void main() {
  testWidgets('StatusPill renders labels and spinner for all 3 engine states', (
    tester,
  ) async {
    Widget wrap(EngineStatus status) => MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: StatusPill(status: status)),
    );

    await tester.pumpWidget(wrap(EngineStatus.aiOffline));
    expect(find.text('AI Offline'), findsOneWidget);

    await tester.pumpWidget(wrap(EngineStatus.checking));
    expect(find.text('Đang kiểm tra'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(wrap(EngineStatus.basicFallback));
    expect(find.text('Chế độ cơ bản'), findsOneWidget);
  });

  testWidgets(
    'ScanActionCard triggers callback when idle and disables button while busy',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ScanActionCard(busy: false, onScanPressed: () => taps++),
          ),
        ),
      );

      expect(
        find.text('Đặt giấy phẳng, đủ sáng, giữ thẳng máy.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      expect(taps, 1);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ScanActionCard(busy: true, onScanPressed: () => taps++),
          ),
        ),
      );
      await tester.tap(find.text('Chụp ảnh chữ viết tay'));
      expect(taps, 1);
    },
  );
}
