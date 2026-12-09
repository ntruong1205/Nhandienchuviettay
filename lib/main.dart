import 'package:flutter/material.dart';

import 'app/handwriting_app.dart';
import 'app/handwriting_ocr_dependencies.dart';

export 'app/handwriting_ocr_dependencies.dart'
    show buildVietOcrRecognizer, logOcrMetrics;

void main() {
  final dependencies = HandwritingOcrDependencies.production();
  runApp(
    HandwritingApp(
      photos: dependencies.photos,
      recognizer: dependencies.recognizer,
      corrector: dependencies.corrector,
      translator: dependencies.translator,
    ),
  );
}
