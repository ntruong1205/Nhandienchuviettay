import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/photo_text_recognizer.dart';

final class MlKitPhotoTextRecognizer implements PhotoTextRecognizer {
  MlKitPhotoTextRecognizer();

  TextRecognizer? _recognizer;

  TextRecognizer _ensureRecognizer() {
    return _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
  }

  @override
  Future<String> recognize(String imagePath) async {
    final input = InputImage.fromFilePath(imagePath);
    final result = await _ensureRecognizer().processImage(input);
    return result.text;
  }

  Future<void> dispose() async {
    final recognizer = _recognizer;
    _recognizer = null;
    if (recognizer != null) {
      await recognizer.close();
    }
  }
}
