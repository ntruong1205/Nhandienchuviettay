import 'dart:io';
import 'dart:math' as math;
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

  test(
    'prepareLineTensor preserves thin 1px vertical strokes under 4x downscale',
    () {
      const w = 240;
      const h = 128;
      final workRgb = Uint8List(w * h * 3)..fillRange(0, w * h * 3, 255);
      const strokeXs = [21, 61, 101, 141, 181];
      for (var y = 0; y < h; y++) {
        for (final x in strokeXs) {
          final base = (y * w + x) * 3;
          workRgb[base] = 0;
          workRgb[base + 1] = 0;
          workRgb[base + 2] = 0;
        }
      }

      final line = HandwritingImagePreprocessor.prepareLineTensor(
        workRgb: workRgb,
        workWidth: w,
        workHeight: h,
        box: const LineBox(left: 0, top: 0, right: w, bottom: h),
      );
      expect(line.width, 60);
      for (final v in line.tensor) {
        expect(v, inInclusiveRange(0.0, 1.0));
      }
      for (final x in strokeXs) {
        final targetCenter = (x / 4.0).floor();
        var minRed = 1.0;
        for (var dx = -1; dx <= 1; dx++) {
          final tx = (targetCenter + dx).clamp(0, line.width - 1);
          final val = line.tensor[16 * line.width + tx];
          if (val < minRed) minRed = val;
        }
        expect(
          minRed,
          lessThan(0.85),
          reason: 'Thin 1px stroke at x=$x was dropped during 4x downscale',
        );
      }
    },
  );

  test('preprocess preserves thin 1px strokes when downscaling images above 1280px', () {
    const w = 2560;
    const h = 128;
    final canvas = img.Image(width: w, height: h);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    const strokeXs = [101, 501, 901];
    for (final x in strokeXs) {
      img.drawLine(
        canvas,
        x1: x,
        y1: 0,
        x2: x,
        y2: h - 1,
        color: img.ColorRgb8(0, 0, 0),
      );
    }
    final pngBytes = Uint8List.fromList(img.encodePng(canvas));

    final page = HandwritingImagePreprocessor.preprocess(pngBytes);
    expect(page, isNotNull);
    expect(page!.workWidth, 1280);
    expect(page.workHeight, 64);

    for (final x in strokeXs) {
      final scaledX = x ~/ 2;
      var minRed = 255;
      for (var dx = -1; dx <= 1; dx++) {
        final tx = (scaledX + dx).clamp(0, page.workWidth - 1);
        final red = page.workRgb[(32 * page.workWidth + tx) * 3];
        minRed = math.min(minRed, red);
      }
      expect(
        minRed,
        lessThan(215),
        reason: 'Thin 1px stroke at x=$x was skipped during >1280px downscale',
      );
    }
  });

  test('extractLineBoxes drops nested descender boxes contained inside a refined line box', () {
    const detW = 160;
    const detH = 120;
    final probMap = Float32List(detW * detH);
    final cleanDark = Float32List(detW * detH);

    // Main line blob (y=10..26) -> does not merge with y=48..54 in raw DBNet pass
    for (var y = 10; y < 26; y++) {
      for (var x = 20; x < 140; x++) {
        probMap[y * detW + x] = 0.9;
        cleanDark[y * detW + x] = 180.0;
      }
    }
    // Descender ink bridging down into the lower region
    for (var y = 26; y < 54; y++) {
      for (var x = 50; x < 56; x++) {
        cleanDark[y * detW + x] = 180.0;
      }
    }
    // Tiny separate DBNet blob at y=48..54 that gets swallowed after ink refinement
    for (var y = 48; y < 54; y++) {
      for (var x = 50; x < 62; x++) {
        probMap[y * detW + x] = 0.9;
        cleanDark[y * detW + x] = 180.0;
      }
    }

    final boxes = HandwritingImagePreprocessor.extractLineBoxes(
      probMap: probMap,
      detWidth: detW,
      detHeight: detH,
      cleanDark: cleanDark,
      workWidth: detW,
      workHeight: detH,
    );

    expect(boxes.length, 1);
  });

  group('splitWideBoxes', () {
    Float32List inkExceptColumns(int w, int h, List<(int, int)> gaps) {
      final map = Float32List(w * h)..fillRange(0, w * h, 180.0);
      for (final (start, end) in gaps) {
        for (var y = 0; y < h; y++) {
          for (var x = start; x < end; x++) {
            map[y * w + x] = 0.0;
          }
        }
      }
      return map;
    }

    List<LineBox> split(
      List<LineBox> boxes,
      Float32List dark, {
      required int detW,
      required int detH,
      required int workW,
      required int workH,
      int maxAspect = 16,
    }) {
      return HandwritingImagePreprocessor.splitWideBoxes(
        boxes: boxes,
        cleanDark: dark,
        detWidth: detW,
        detHeight: detH,
        workWidth: workW,
        workHeight: workH,
        maxAspect: maxAspect,
      );
    }

    test('cuts a 1200x40 line at the ink gap so the pieces share an edge', () {
      final dark = inkExceptColumns(1200, 40, [(600, 630)]);
      final boxes = split(
        [const LineBox(left: 0, top: 0, right: 1200, bottom: 40)],
        dark,
        detW: 1200,
        detH: 40,
        workW: 1200,
        workH: 40,
      );
      expect(boxes, [
        const LineBox(left: 0, top: 0, right: 600, bottom: 40),
        const LineBox(left: 600, top: 0, right: 1200, bottom: 40),
      ]);
      expect(boxes[0].right, boxes[1].left);
    });

    test(
      'keeps a one-word box (80x40) unchanged even with an internal gap',
      () {
        final dark = inkExceptColumns(80, 40, [(40, 70)]);
        const box = LineBox(left: 0, top: 0, right: 80, bottom: 40);
        expect(split([box], dark, detW: 80, detH: 40, workW: 80, workH: 40), [
          box,
        ]);
      },
    );

    test(
      'keeps a very short box within max aspect unchanged even with a gap',
      () {
        final dark = inkExceptColumns(300, 20, [(140, 170)]);
        const box = LineBox(left: 0, top: 0, right: 300, bottom: 20);
        expect(split([box], dark, detW: 300, detH: 20, workW: 300, workH: 20), [
          box,
        ]);
      },
    );

    test(
      'keeps a long box whose gaps are narrower than 0.6 x height whole',
      () {
        final dark = inkExceptColumns(1200, 40, [
          (300, 310),
          (600, 610),
          (900, 910),
        ]);
        const box = LineBox(left: 0, top: 0, right: 1200, bottom: 40);
        expect(
          split([box], dark, detW: 1200, detH: 40, workW: 1200, workH: 40),
          [box],
        );
      },
    );

    test('cut pieces keep the top and bottom of the original box', () {
      // Guards the vertical extent only: pieces keep rows 0..40 when the diacritic
      // at rows 2..5 of column 100 sits in the first piece. Column 100 cannot be a
      // cut by itself (a one-column blank run is below 0.6 * height), so this setup
      // does not test the diacritic against a cut.
      final dark = Float32List(40 * 1200);
      for (var y = 10; y < 30; y++) {
        for (var x = 0; x < 1200; x++) {
          dark[y * 1200 + x] = (x >= 600 && x < 630) || x == 100 ? 0.0 : 180.0;
        }
      }
      for (var y = 2; y < 6; y++) {
        dark[y * 1200 + 100] = 180.0;
      }
      final boxes = split(
        [const LineBox(left: 0, top: 0, right: 1200, bottom: 40)],
        dark,
        detW: 1200,
        detH: 40,
        workW: 1200,
        workH: 40,
      );
      expect(boxes.length, 2);
      expect(boxes[0].left <= 100 && 100 < boxes[0].right, isTrue);
      for (final piece in boxes) {
        expect(piece.top, 0);
        expect(piece.bottom, 40);
      }
    });

    test('rejects a cut that would leave a tiny right piece and keeps the box whole', () {
      // Only blank run is columns 1130..1159 (30 >= 0.6 * 40). A cut there leaves a
      // 70-column right piece, below 2 * height = 80.
      final dark = inkExceptColumns(1200, 40, [(1130, 1160)]);
      const box = LineBox(left: 0, top: 0, right: 1200, bottom: 40);
      expect(split([box], dark, detW: 1200, detH: 40, workW: 1200, workH: 40), [
        box,
      ]);
    });

    test('rejects a cut that would leave a tiny piece and keeps the box whole', () {
      // Only blank run is columns 20..49 (30 >= 0.6 * 40). A cut there leaves a
      // 49-column piece, below 2 * height = 80.
      final dark = inkExceptColumns(1200, 40, [(20, 50)]);
      const box = LineBox(left: 0, top: 0, right: 1200, bottom: 40);
      expect(split([box], dark, detW: 1200, detH: 40, workW: 1200, workH: 40), [
        box,
      ]);
    });

    test('maps work columns onto a half-size detection map', () {
      final dark = inkExceptColumns(600, 20, [(300, 315)]);
      final boxes = split(
        [const LineBox(left: 0, top: 0, right: 1200, bottom: 40)],
        dark,
        detW: 600,
        detH: 20,
        workW: 1200,
        workH: 40,
      );
      expect(boxes, [
        const LineBox(left: 0, top: 0, right: 600, bottom: 40),
        const LineBox(left: 600, top: 0, right: 1200, bottom: 40),
      ]);
    });

    test(
      'keeps reading order and returns boxes unchanged when maxAspect is 0',
      () {
        final dark = inkExceptColumns(1200, 70, [(600, 630)]);
        for (var y = 40; y < 70; y++) {
          for (var x = 0; x < 80; x++) {
            dark[y * 1200 + x] = 180.0;
          }
        }
        for (var y = 40; y < 70; y++) {
          for (var x = 80; x < 1200; x++) {
            dark[y * 1200 + x] = 0.0;
          }
        }
        const first = LineBox(left: 0, top: 0, right: 1200, bottom: 40);
        const second = LineBox(left: 0, top: 50, right: 80, bottom: 70);
        expect(
          split(
            [first, second],
            dark,
            detW: 1200,
            detH: 70,
            workW: 1200,
            workH: 70,
          ),
          [
            const LineBox(left: 0, top: 0, right: 600, bottom: 40),
            const LineBox(left: 600, top: 0, right: 1200, bottom: 40),
            second,
          ],
        );
        expect(
          split(
            [first],
            dark,
            detW: 1200,
            detH: 70,
            workW: 1200,
            workH: 70,
            maxAspect: 0,
          ),
          [first],
        );
      },
    );

    test('long_line.png: second cut lies in the Python ink-free gap and within 4 px of it', () {
      // Python (tools/ocr_benchmark_runner.py, this fixture): preprocess_page gives work 1280x42
      // and det 960x32. extract_line_boxes gives one box (0, 3, 1163, 30). split_wide_boxes
      // (max_aspect=16) cuts at x=387 and x=775. The blank run containing 775 is work columns
      // 707..1047 inclusive, from clean_dark rows 2..22 with det column = x * 960 // 1280.
      const pythonGapStart = 707;
      const pythonGapEnd = 1047;
      const pythonCut = 775;
      final bytes = File('test/fixtures/ocr/long_line.png').readAsBytesSync();
      final page = HandwritingImagePreprocessor.preprocess(bytes)!;
      expect(
        (page.workWidth, page.workHeight, page.detWidth, page.detHeight),
        (1280, 42, 960, 32),
      );
      final post = split(
        [const LineBox(left: 0, top: 3, right: 1163, bottom: 30)],
        page.cleanDark,
        detW: page.detWidth,
        detH: page.detHeight,
        workW: page.workWidth,
        workH: page.workHeight,
      );
      expect(post.length, 3);
      expect(post[0].right, 387);
      final dartCut = post[1].right;
      expect(dartCut, inInclusiveRange(pythonGapStart, pythonGapEnd));
      expect((dartCut - pythonCut).abs(), lessThanOrEqualTo(4));
      // The Dart cut column must be ink-free in Dart's own clean_dark map.
      final detCol = dartCut * page.detWidth ~/ page.workWidth;
      for (var y = 2; y <= 22; y++) {
        expect(
          page.cleanDark[y * page.detWidth + detCol],
          lessThanOrEqualTo(35.0),
        );
      }
    });
  });
}
