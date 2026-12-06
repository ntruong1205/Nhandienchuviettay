import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nhandienchuviettay/features/recognition/data/handwriting_image_preprocessor.dart';

void main() {
  test('suppressGridAndNoise erases thin notebook grid lines while preserving thick strokes', () {
    const w = 160;
    const h = 120;
    final gray = Float32List(w * h)..fillRange(0, w * h, 245.0);

    // Draw 1px horizontal and vertical grid lines across the page
    for (var x = 0; x < w; x++) {
      gray[30 * w + x] = 140.0;
      gray[80 * w + x] = 140.0;
    }
    for (var y = 0; y < h; y++) {
      gray[y * w + 40] = 140.0;
      gray[y * w + 100] = 140.0;
    }

    // Draw a 4px thick dark stroke patch at x=60..80, y=50..62
    for (var y = 50; y < 62; y++) {
      for (var x = 60; x < 76; x++) {
        gray[y * w + x] = 35.0;
      }
    }

    final cleanDark = HandwritingImagePreprocessor.suppressGridAndNoise(
      gray,
      w,
      h,
    );

    // Thin grid line away from stroke should be suppressed near 0
    expect(cleanDark[30 * w + 15], lessThan(10.0));
    expect(cleanDark[15 * w + 100], lessThan(10.0));

    // Thick ink stroke center should remain strongly dark
    expect(cleanDark[56 * w + 68], greaterThan(120.0));
  });

  test(
    'extractLineBoxes merges same-row DBNet regions and refines ink bounds',
    () {
      const detW = 160;
      const detH = 120;
      final probMap = Float32List(detW * detH);
      final cleanDark = Float32List(detW * detH);

      // Two adjacent DBNet blobs on the same horizontal row
      for (var y = 40; y < 56; y++) {
        for (var x = 20; x < 55; x++) {
          probMap[y * detW + x] = 0.9;
          cleanDark[y * detW + x] = 180.0;
        }
        for (var x = 65; x < 105; x++) {
          probMap[y * detW + x] = 0.9;
          cleanDark[y * detW + x] = 180.0;
        }
        // Trailing word slightly past second blob within gap threshold
        for (var x = 110; x < 126; x++) {
          cleanDark[y * detW + x] = 180.0;
        }
      }

      final boxes = HandwritingImagePreprocessor.extractLineBoxes(
        probMap: probMap,
        detWidth: detW,
        detHeight: detH,
        cleanDark: cleanDark,
        workWidth: 320,
        workHeight: 240,
      );

      expect(boxes.length, 1);
      final box = boxes.single;
      expect(box.left, lessThanOrEqualTo(40));
      expect(box.right, greaterThanOrEqualTo(250));
      expect(box.top, lessThanOrEqualTo(80));
      expect(box.bottom, greaterThanOrEqualTo(112));
    },
  );

  test('preprocess and prepareLineTensor produce normalized NCHW tensors', () {
    final canvas = img.Image(width: 240, height: 80);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    img.fillRect(
      canvas,
      x1: 20,
      y1: 25,
      x2: 200,
      y2: 50,
      color: img.ColorRgb8(20, 20, 20),
    );
    final pngBytes = Uint8List.fromList(img.encodePng(canvas));

    final page = HandwritingImagePreprocessor.preprocess(pngBytes);
    expect(page, isNotNull);
    expect(page!.detWidth % 32, 0);
    expect(page.detHeight % 32, 0);
    expect(page.detInput.length, 3 * page.detWidth * page.detHeight);

    final line = HandwritingImagePreprocessor.prepareLineTensor(
      workRgb: page.workRgb,
      workWidth: page.workWidth,
      workHeight: page.workHeight,
      box: const LineBox(left: 10, top: 20, right: 210, bottom: 55),
    );
    expect(line.width, inInclusiveRange(32, 1024));
    expect(line.tensor.length, 3 * 32 * line.width);
  });
}
