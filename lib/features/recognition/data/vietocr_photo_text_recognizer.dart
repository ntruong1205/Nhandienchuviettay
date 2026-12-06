import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../domain/photo_text_recognizer.dart';
import 'handwriting_image_preprocessor.dart';
import 'vietocr_onnx_engine.dart';

typedef ReadFileBytesFn = Future<Uint8List> Function(String path);

final class VietOcrPhotoTextRecognizer implements PhotoTextRecognizer {
  VietOcrPhotoTextRecognizer({
    required this.runtime,
    this.fallback,
    this.readFileBytes,
    this.useIsolate = true,
  });

  final VietOcrOnnxRuntime runtime;
  final PhotoTextRecognizer? fallback;
  final ReadFileBytesFn? readFileBytes;
  final bool useIsolate;

  @override
  Future<String> recognize(String imagePath) async {
    try {
      final bytes = await (readFileBytes != null
          ? readFileBytes!(imagePath)
          : File(imagePath).readAsBytes());

      final page = useIsolate
          ? await Isolate.run(
              () => HandwritingImagePreprocessor.preprocess(bytes),
            )
          : HandwritingImagePreprocessor.preprocess(bytes);
      if (page == null) {
        return '';
      }

      final probMap = await runtime.runDetector(
        page.detInput,
        page.detHeight,
        page.detWidth,
      );
      final boxes = HandwritingImagePreprocessor.extractLineBoxes(
        probMap: probMap,
        detWidth: page.detWidth,
        detHeight: page.detHeight,
        cleanDark: page.cleanDark,
        workWidth: page.workWidth,
        workHeight: page.workHeight,
      );
      if (boxes.isEmpty) {
        return '';
      }

      final lines = <String>[];
      for (final box in boxes) {
        final lineInput = HandwritingImagePreprocessor.prepareLineTensor(
          workRgb: page.workRgb,
          workWidth: page.workWidth,
          workHeight: page.workHeight,
          box: box,
        );
        final text = (await runtime.recognizeLine(
          lineInput.tensor,
          lineInput.width,
        )).trim();
        if (text.isNotEmpty) {
          lines.add(text);
        }
      }
      return lines.join('\n');
    } catch (error, stackTrace) {
      debugPrint('[VietOcr] Falling back due to error: $error\n$stackTrace');
      final fallbackRecognizer = fallback;
      if (fallbackRecognizer != null) {
        return fallbackRecognizer.recognize(imagePath);
      }
      rethrow;
    }
  }
}
