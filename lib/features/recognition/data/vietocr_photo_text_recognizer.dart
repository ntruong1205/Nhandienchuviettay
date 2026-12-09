import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../domain/photo_text_recognizer.dart';
import 'handwriting_image_preprocessor.dart';
import 'ocr_pipeline_options.dart';
import 'ocr_timing_metrics.dart';
import 'vietocr_onnx_engine.dart';

typedef ReadFileBytesFn = Future<Uint8List> Function(String path);
typedef OcrMetricsCallback = void Function(OcrTimingSnapshot metrics);

final class VietOcrPhotoTextRecognizer implements PhotoTextRecognizer {
  VietOcrPhotoTextRecognizer({
    required this.runtime,
    this.fallback,
    this.readFileBytes,
    this.useIsolate = true,
    this.onMetrics,
    this.options = const OcrPipelineOptions(),
  });

  final VietOcrOnnxRuntime runtime;
  final PhotoTextRecognizer? fallback;
  final ReadFileBytesFn? readFileBytes;
  final bool useIsolate;
  final OcrMetricsCallback? onMetrics;
  final OcrPipelineOptions options;

  @override
  Future<String> recognize(String imagePath) async {
    final totalWatch = Stopwatch()..start();
    var preprocessMs = 0;
    var detectMs = 0;
    var boxExtractMs = 0;
    var encodeMs = 0;
    var decodeMs = 0;
    var recognizeTotalMs = 0;
    var lineCount = 0;
    var totalDecodeSteps = 0;

    try {
      final preWatch = Stopwatch()..start();
      final bytes = await (readFileBytes != null
          ? readFileBytes!(imagePath)
          : File(imagePath).readAsBytes());

      final page = useIsolate
          ? await Isolate.run(
              () => HandwritingImagePreprocessor.preprocess(bytes),
            )
          : HandwritingImagePreprocessor.preprocess(bytes);
      preWatch.stop();
      preprocessMs = preWatch.elapsedMilliseconds;

      if (page == null) {
        totalWatch.stop();
        _emitMetrics(
          OcrTimingSnapshot(
            preprocessMs: preprocessMs,
            detectMs: 0,
            boxExtractMs: 0,
            encodeMs: 0,
            decodeMs: 0,
            recognizeTotalMs: 0,
            totalMs: totalWatch.elapsedMilliseconds,
            lineCount: 0,
            totalDecodeSteps: 0,
          ),
        );
        return '';
      }

      final detWatch = Stopwatch()..start();
      final probMap = await runtime.runDetector(
        page.detInput,
        page.detHeight,
        page.detWidth,
      );
      detWatch.stop();
      detectMs = detWatch.elapsedMilliseconds;

      final boxWatch = Stopwatch()..start();
      final boxes = HandwritingImagePreprocessor.extractLineBoxes(
        probMap: probMap,
        detWidth: page.detWidth,
        detHeight: page.detHeight,
        cleanDark: page.cleanDark,
        workWidth: page.workWidth,
        workHeight: page.workHeight,
      );
      boxWatch.stop();
      boxExtractMs = boxWatch.elapsedMilliseconds;
      lineCount = boxes.length;

      if (boxes.isEmpty) {
        totalWatch.stop();
        _emitMetrics(
          OcrTimingSnapshot(
            preprocessMs: preprocessMs,
            detectMs: detectMs,
            boxExtractMs: boxExtractMs,
            encodeMs: 0,
            decodeMs: 0,
            recognizeTotalMs: 0,
            totalMs: totalWatch.elapsedMilliseconds,
            lineCount: 0,
            totalDecodeSteps: 0,
          ),
        );
        return '';
      }

      final recWatch = Stopwatch()..start();
      final lines = <String>[];
      final detailedRuntime = runtime is DetailedVietOcrOnnxRuntime
          ? runtime as DetailedVietOcrOnnxRuntime
          : null;

      for (final box in boxes) {
        final pieces = options.maxLineAspect > 0
            ? HandwritingImagePreprocessor.splitWideBoxes(
                boxes: [box],
                cleanDark: page.cleanDark,
                detWidth: page.detWidth,
                detHeight: page.detHeight,
                workWidth: page.workWidth,
                workHeight: page.workHeight,
                maxAspect: options.maxLineAspect,
              )
            : [box];
        final pieceTexts = <String>[];
        for (final piece in pieces) {
          final lineInput = HandwritingImagePreprocessor.prepareLineTensor(
            workRgb: page.workRgb,
            workWidth: page.workWidth,
            workHeight: page.workHeight,
            box: piece,
          );
          final String rawText;
          if (detailedRuntime != null) {
            final details = await detailedRuntime.recognizeLineDetailed(
              lineInput.tensor,
              lineInput.width,
            );
            rawText = details.text;
            encodeMs += details.encodeMs;
            decodeMs += details.decodeMs;
            totalDecodeSteps += details.decodeSteps;
          } else {
            rawText = await runtime.recognizeLine(
              lineInput.tensor,
              lineInput.width,
            );
          }
          final text = rawText.trim();
          if (text.isNotEmpty) {
            pieceTexts.add(text);
          }
        }
        if (pieceTexts.isNotEmpty) {
          lines.add(pieceTexts.join(' '));
        }
      }
      recWatch.stop();
      recognizeTotalMs = recWatch.elapsedMilliseconds;
      totalWatch.stop();

      _emitMetrics(
        OcrTimingSnapshot(
          preprocessMs: preprocessMs,
          detectMs: detectMs,
          boxExtractMs: boxExtractMs,
          encodeMs: encodeMs,
          decodeMs: decodeMs,
          recognizeTotalMs: recognizeTotalMs,
          totalMs: totalWatch.elapsedMilliseconds,
          lineCount: lineCount,
          totalDecodeSteps: totalDecodeSteps,
        ),
      );
      return lines.join('\n');
    } catch (error, stackTrace) {
      debugPrint('[VietOcr] Falling back due to error: $error\n$stackTrace');
      final fallbackRecognizer = fallback;
      if (fallbackRecognizer != null) {
        final fallbackResult = await fallbackRecognizer.recognize(imagePath);
        totalWatch.stop();
        _emitMetrics(
          OcrTimingSnapshot(
            preprocessMs: preprocessMs,
            detectMs: detectMs,
            boxExtractMs: boxExtractMs,
            encodeMs: encodeMs,
            decodeMs: decodeMs,
            recognizeTotalMs: recognizeTotalMs,
            totalMs: totalWatch.elapsedMilliseconds,
            lineCount: lineCount,
            totalDecodeSteps: totalDecodeSteps,
            usedFallback: true,
            errorMessage: '$error',
          ),
        );
        return fallbackResult;
      }
      rethrow;
    }
  }

  void _emitMetrics(OcrTimingSnapshot snapshot) {
    try {
      final callback = onMetrics;
      if (callback != null) {
        callback(snapshot);
      } else if (kDebugMode) {
        debugPrint(snapshot.toLogLine());
      }
    } catch (e) {
      debugPrint('[VietOcrMetrics] Failed to report telemetry: $e');
    }
  }
}
