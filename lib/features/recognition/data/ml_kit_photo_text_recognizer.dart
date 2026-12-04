import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/photo_text_recognizer.dart';

final class MlKitPhotoTextRecognizer implements PhotoTextRecognizer {
  const MlKitPhotoTextRecognizer();

  @override
  Future<String> recognize(String imagePath) async {
    final input = InputImage.fromFilePath(imagePath);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(input);
      return result.text;
    } finally {
      await recognizer.close();
    }
  }
}
