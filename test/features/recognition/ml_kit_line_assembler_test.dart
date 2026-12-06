import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/ml_kit_photo_text_recognizer.dart';

void main() {
  test('Merges horizontally split lines on the same row and preserves vertical order', () {
    final result = MlKitPhotoTextRecognizer.assembleLines([
      (
        text: 'học ở trường',
        boundingBox: const Rect.fromLTWH(500, 102, 220, 40),
      ),
      (text: 'hôm nay', boundingBox: const Rect.fromLTWH(100, 100, 160, 42)),
      (text: 'tôi đi', boundingBox: const Rect.fromLTWH(280, 105, 180, 38)),
      (text: 'buổi sáng', boundingBox: const Rect.fromLTWH(110, 210, 190, 40)),
      (text: '   ', boundingBox: const Rect.fromLTWH(10, 10, 20, 20)),
    ]);

    expect(result, 'hôm nay tôi đi học ở trường\nbuổi sáng');
  });
}
