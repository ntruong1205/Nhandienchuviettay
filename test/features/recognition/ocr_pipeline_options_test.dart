import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_pipeline_options.dart';

void main() {
  test(
    'const defaults: deskew off, line splitting at aspect 16, beam width 1',
    () {
      const options = OcrPipelineOptions();
      expect(options.deskew, isFalse);
      expect(options.maxLineAspect, 16);
      expect(options.beamWidth, 1);
    },
  );

  test(
    'fromEnvironment falls back to the same defaults when no define is passed',
    () {
      final options = OcrPipelineOptions.fromEnvironment();
      expect(options.deskew, isFalse);
      expect(options.maxLineAspect, 16);
      expect(options.beamWidth, 1);
    },
  );
}
