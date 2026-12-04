import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/app/handwriting_app.dart';

void main() {
  testWidgets('Shows the handwriting app home screen', (tester) async {
    await tester.pumpWidget(const HandwritingApp());

    expect(find.text('Nhận diện chữ viết tay'), findsOneWidget);
  });
}
