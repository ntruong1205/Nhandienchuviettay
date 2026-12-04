import 'package:flutter/material.dart';

import 'app/handwriting_app.dart';
import 'features/recognition/data/image_picker_photo_source.dart';
import 'features/recognition/data/ml_kit_photo_text_recognizer.dart';
import 'features/spelling/data/vietnamese_spelling_corrector.dart';

void main() {
  runApp(
    HandwritingApp(
      photos: ImagePickerPhotoSource(),
      recognizer: const MlKitPhotoTextRecognizer(),
      corrector: const VietnameseSpellingCorrector(),
    ),
  );
}
