import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/ocr_pipeline_options.dart';

void main() {
  test('defaults keep the current pipeline behaviour', () {
    const options = OcrPipelineOptions();
    expect(options.deskew, isFalse);
    expect(options.maxLineAspect, 0);
    expect(options.beamWidth, 1);
  });

  test('fromEnvironment falls back to defaults when no define is passed', () {
    final options = OcrPipelineOptions.fromEnvironment();
    expect(options.deskew, isFalse);
    expect(options.maxLineAspect, 0);
    expect(options.beamWidth, 1);
  });
}
