import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

final class LineRecognitionDetails {
  const LineRecognitionDetails({
    required this.text,
    required this.decodeSteps,
    required this.encodeMs,
    required this.decodeMs,
  });

  final String text;
  final int decodeSteps;
  final int encodeMs;
  final int decodeMs;
}

abstract interface class VietOcrOnnxRuntime {
  Future<Float32List> runDetector(Float32List input, int height, int width);

  Future<String> recognizeLine(Float32List lineTensor, int width);

  Future<void> dispose();
}

abstract interface class DetailedVietOcrOnnxRuntime
    implements VietOcrOnnxRuntime {
  Future<LineRecognitionDetails> recognizeLineDetailed(
    Float32List lineTensor,
    int width,
  );
}

final class FlutterVietOcrOnnxRuntime implements DetailedVietOcrOnnxRuntime {
  FlutterVietOcrOnnxRuntime({
    this.detectorAssetPath = 'assets/models/ocr/ch_PP-OCRv4_det_infer.onnx',
    this.encoderAssetPath = 'assets/models/ocr/vietocr_encoder_fp16.onnx',
    this.decoderAssetPath = 'assets/models/ocr/vietocr_decoder_fp16.onnx',
    this.vocabAssetPath = 'assets/models/ocr/vietocr_vocab.txt',
    this.sessionInitTimeout = const Duration(seconds: 20),
    this.inferenceTimeout = const Duration(seconds: 15),
    this.maxDecodeSteps = 128,
  });

  final String detectorAssetPath;
  final String encoderAssetPath;
  final String decoderAssetPath;
  final String vocabAssetPath;
  final Duration sessionInitTimeout;
  final Duration inferenceTimeout;
  final int maxDecodeSteps;

  static const int _padId = 0;
  static const int _sosId = 1;
  static const int _eosId = 2;
  static const int _maskId = 3;

  static final OrtSessionOptions _sessionOptions = OrtSessionOptions(
    providers: const [OrtProvider.CPU],
    intraOpNumThreads: 2,
    interOpNumThreads: 1,
    useArena: true,
    sessionConfigs: const {'mlas.disable_kleidiai': '1'},
  );

  final OnnxRuntime _ort = OnnxRuntime();

  List<String>? _vocab;
  Future<List<String>>? _vocabFuture;
  OrtSession? _detSession;
  Future<OrtSession>? _detFuture;
  OrtSession? _encSession;
  Future<OrtSession>? _encFuture;
  OrtSession? _decSession;
  Future<OrtSession>? _decFuture;
  bool _disposed = false;

  Future<List<String>> _loadVocab() {
    final existing = _vocab;
    if (existing != null) {
      return Future.value(existing);
    }
    return _vocabFuture ??= _loadVocabInternal();
  }

  @visibleForTesting
  static List<String> parseVocab(String raw) {
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    if (lines.length != 233 ||
        lines[_padId] != '<pad>' ||
        lines[_sosId] != '<sos>' ||
        lines[_eosId] != '<eos>' ||
        lines[232] != ' ') {
      throw FormatException(
        'Invalid VietOCR vocab (length=${lines.length}, expected 233 with <pad>/<sos>/<eos> and trailing space)',
      );
    }
    return lines;
  }

  @visibleForTesting
  static String decodeTokenIds(List<int> ids, List<String> vocab) {
    final startIndex = ids.isNotEmpty && ids.first == _sosId ? 1 : 0;
    final buffer = StringBuffer();
    for (var i = startIndex; i < ids.length; i++) {
      final id = ids[i];
      if (id == _eosId) {
        break;
      }
      if (id == _padId || id == _sosId || id == _maskId) {
        continue;
      }
      if (id >= 0 && id < vocab.length) {
        buffer.write(vocab[id]);
      }
    }
    return buffer.toString();
  }

  Future<List<String>> _loadVocabInternal() async {
    try {
      final raw = await rootBundle.loadString(vocabAssetPath);
      final lines = parseVocab(raw);
      _vocab = lines;
      return lines;
    } catch (_) {
      _vocabFuture = null;
      rethrow;
    }
  }

  Future<OrtSession> _ensureDetectorSession() {
    if (_disposed) {
      return Future.error(StateError('FlutterVietOcrOnnxRuntime is disposed'));
    }
    final existing = _detSession;
    if (existing != null) {
      return Future.value(existing);
    }
    return _detFuture ??= _createSession(
      detectorAssetPath,
      onCreated: (s) => _detSession = s,
      onClearFuture: () => _detFuture = null,
    );
  }

  Future<OrtSession> _ensureEncoderSession() {
    if (_disposed) {
      return Future.error(StateError('FlutterVietOcrOnnxRuntime is disposed'));
    }
    final existing = _encSession;
    if (existing != null) {
      return Future.value(existing);
    }
    return _encFuture ??= _createSession(
      encoderAssetPath,
      onCreated: (s) => _encSession = s,
      onClearFuture: () => _encFuture = null,
    );
  }

  Future<OrtSession> _ensureDecoderSession() {
    if (_disposed) {
      return Future.error(StateError('FlutterVietOcrOnnxRuntime is disposed'));
    }
    final existing = _decSession;
    if (existing != null) {
      return Future.value(existing);
    }
    return _decFuture ??= _createSession(
      decoderAssetPath,
      onCreated: (s) => _decSession = s,
      onClearFuture: () => _decFuture = null,
    );
  }

  Future<OrtSession> _createSession(
    String assetPath, {
    required void Function(OrtSession session) onCreated,
    required VoidCallback onClearFuture,
  }) async {
    try {
      final session = await _ort
          .createSessionFromAsset(assetPath, options: _sessionOptions)
          .timeout(sessionInitTimeout);
      onCreated(session);
      return session;
    } catch (error, stackTrace) {
      debugPrint('[VietOcr] Failed to load $assetPath: $error\n$stackTrace');
      onClearFuture();
      rethrow;
    }
  }

  @override
  Future<Float32List> runDetector(
    Float32List input,
    int height,
    int width,
  ) async {
    final session = await _ensureDetectorSession();
    OrtValue? inputTensor;
    Map<String, OrtValue>? outputs;
    try {
      inputTensor = await OrtValue.fromList(input, [1, 3, height, width]);
      final inputName = session.inputNames.isNotEmpty
          ? session.inputNames.first
          : 'x';
      outputs = await session
          .run({inputName: inputTensor})
          .timeout(inferenceTimeout);
      final probTensor = outputs.values.first;
      final flat = await probTensor.asFlattenedList();
      final result = Float32List(flat.length);
      for (var i = 0; i < flat.length; i++) {
        result[i] = (flat[i] as num).toDouble();
      }
      return result;
    } finally {
      if (outputs != null) {
        for (final value in outputs.values) {
          try {
            await value.dispose();
          } catch (_) {}
        }
      }
      try {
        await inputTensor?.dispose();
      } catch (_) {}
    }
  }

  @override
  Future<String> recognizeLine(Float32List lineTensor, int width) async {
    final details = await recognizeLineDetailed(lineTensor, width);
    return details.text;
  }

  @override
  Future<LineRecognitionDetails> recognizeLineDetailed(
    Float32List lineTensor,
    int width,
  ) async {
    final vocabFuture = _loadVocab();
    final encFuture = _ensureEncoderSession();
    final decFuture = _ensureDecoderSession();
    final vocab = await vocabFuture;
    final encSession = await encFuture;
    final decSession = await decFuture;

    OrtValue? imgTensor;
    OrtValue? memoryTensor;
    Map<String, OrtValue>? encOutputs;
    try {
      final encWatch = Stopwatch()..start();
      imgTensor = await OrtValue.fromList(lineTensor, [1, 3, 32, width]);
      final encInputName = encSession.inputNames.isNotEmpty
          ? encSession.inputNames.first
          : 'image';
      encOutputs = await encSession
          .run({encInputName: imgTensor})
          .timeout(inferenceTimeout);
      memoryTensor = encOutputs.values.first;
      encWatch.stop();
      try {
        await imgTensor.dispose();
      } catch (_) {}
      imgTensor = null;

      final decTokName = decSession.inputNames.isNotEmpty
          ? decSession.inputNames[0]
          : 'tokens';
      final decMemName = decSession.inputNames.length > 1
          ? decSession.inputNames[1]
          : 'memory';

      final decWatch = Stopwatch()..start();
      var decodeSteps = 0;
      final ids = <int>[_sosId];
      for (var step = 0; step < maxDecodeSteps; step++) {
        decodeSteps++;
        OrtValue? tokTensor;
        Map<String, OrtValue>? decOutputs;
        try {
          tokTensor = await OrtValue.fromList(Int64List.fromList(ids), [
            ids.length,
            1,
          ]);
          decOutputs = await decSession
              .run({decTokName: tokTensor, decMemName: memoryTensor})
              .timeout(inferenceTimeout);
          final logits = await decOutputs.values.first.asFlattenedList();
          if (logits.isEmpty) {
            break;
          }
          var bestId = 0;
          var bestLogit = (logits[0] as num).toDouble();
          for (var i = 1; i < logits.length; i++) {
            final v = (logits[i] as num).toDouble();
            if (v > bestLogit) {
              bestLogit = v;
              bestId = i;
            }
          }
          if (bestId == _eosId) {
            break;
          }
          ids.add(bestId);
        } finally {
          if (decOutputs != null) {
            for (final value in decOutputs.values) {
              try {
                await value.dispose();
              } catch (_) {}
            }
          }
          try {
            await tokTensor?.dispose();
          } catch (_) {}
        }
      }
      decWatch.stop();

      return LineRecognitionDetails(
        text: decodeTokenIds(ids, vocab),
        decodeSteps: decodeSteps,
        encodeMs: encWatch.elapsedMilliseconds,
        decodeMs: decWatch.elapsedMilliseconds,
      );
    } finally {
      if (encOutputs != null) {
        for (final value in encOutputs.values) {
          try {
            await value.dispose();
          } catch (_) {}
        }
      } else {
        try {
          await memoryTensor?.dispose();
        } catch (_) {}
      }
      try {
        await imgTensor?.dispose();
      } catch (_) {}
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final sessions = [_detSession, _encSession, _decSession];
    _detSession = null;
    _encSession = null;
    _decSession = null;
    _detFuture = null;
    _encFuture = null;
    _decFuture = null;
    for (final session in sessions) {
      if (session != null) {
        try {
          await session.close();
        } catch (_) {}
      }
    }
  }
}
