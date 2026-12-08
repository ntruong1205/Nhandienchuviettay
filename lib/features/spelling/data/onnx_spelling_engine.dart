import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'vietnamese_tokenizer.dart';

final class OnnxPrediction {
  const OnnxPrediction({required this.errProbs, required this.corrIds});

  final List<double> errProbs;
  final List<int> corrIds;
}

abstract interface class OnnxSpellingRuntime {
  Future<SpellingVocab> loadVocab();

  Future<OnnxPrediction> run(EncodedSegment segment);

  Future<void> dispose();
}

final class FlutterOnnxSpellingRuntime implements OnnxSpellingRuntime {
  FlutterOnnxSpellingRuntime({
    this.modelAssetPath = 'assets/models/spelling_best_int8.onnx',
    this.wordVocabAssetPath = 'assets/models/word_vocab.json',
    this.charVocabAssetPath = 'assets/models/char_vocab.json',
    this.sessionInitTimeout = const Duration(seconds: 15),
    this.inferenceTimeout = const Duration(seconds: 6),
  });

  final String modelAssetPath;
  final String wordVocabAssetPath;
  final String charVocabAssetPath;
  final Duration sessionInitTimeout;
  final Duration inferenceTimeout;

  static final OrtSessionOptions _sessionOptions = OrtSessionOptions(
    providers: const [OrtProvider.CPU],
    intraOpNumThreads: 2,
    interOpNumThreads: 1,
    useArena: true,
    sessionConfigs: const {'mlas.disable_kleidiai': '1'},
  );

  final OnnxRuntime _ort = OnnxRuntime();
  SpellingVocab? _vocab;
  Future<SpellingVocab>? _vocabFuture;
  OrtSession? _session;
  Future<OrtSession>? _sessionFuture;
  bool _disposed = false;

  @override
  Future<SpellingVocab> loadVocab() {
    final existing = _vocab;
    if (existing != null) {
      return Future.value(existing);
    }
    return _vocabFuture ??= _loadVocabInternal();
  }

  Future<SpellingVocab> _loadVocabInternal() async {
    final results = await Future.wait([
      rootBundle.loadString(wordVocabAssetPath),
      rootBundle.loadString(charVocabAssetPath),
    ]);
    final vocab = SpellingVocab.fromJsonStrings(
      wordVocabJson: results[0],
      charVocabJson: results[1],
    );
    _vocab = vocab;
    return vocab;
  }

  Future<OrtSession> _ensureSession() {
    if (_disposed) {
      return Future.error(StateError('FlutterOnnxSpellingRuntime is disposed'));
    }
    final existing = _session;
    if (existing != null) {
      return Future.value(existing);
    }
    return _sessionFuture ??= _createAndWarmSession();
  }

  Future<OrtSession> _createAndWarmSession() async {
    OrtSession? session;
    try {
      session = await _ort
          .createSessionFromAsset(modelAssetPath, options: _sessionOptions)
          .timeout(sessionInitTimeout);
      _session = session;
      await _runOnSession(
        session,
        EncodedSegment(
          wordIds: Int64List.fromList([SpellingVocab.unkId]),
          charIds: Int64List.fromList([SpellingVocab.unkId]),
          wordCount: 1,
          maxCharLen: 1,
        ),
      );
      return session;
    } catch (error, stackTrace) {
      debugPrint('[OnnxSpelling] Session init failed: $error\n$stackTrace');
      _sessionFuture = null;
      _session = null;
      if (session != null) {
        try {
          await session.close();
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<OnnxPrediction> run(EncodedSegment segment) async {
    final session = await _ensureSession();
    return _runOnSession(session, segment);
  }

  Future<OnnxPrediction> _runOnSession(
    OrtSession session,
    EncodedSegment segment,
  ) async {
    OrtValue? wordTensor;
    OrtValue? charTensor;
    Map<String, OrtValue>? outputs;
    try {
      wordTensor = await OrtValue.fromList(segment.wordIds, [
        1,
        segment.wordCount,
      ]);
      charTensor = await OrtValue.fromList(segment.charIds, [
        1,
        segment.wordCount,
        segment.maxCharLen,
      ]);
      outputs = await session
          .run({'word_ids': wordTensor, 'char_ids': charTensor})
          .timeout(inferenceTimeout);
      final errList = await outputs['err_probs']!.asFlattenedList();
      final corrList = await outputs['corr_ids']!.asFlattenedList();
      return OnnxPrediction(
        errProbs: errList.map((e) => (e as num).toDouble()).toList(),
        corrIds: corrList.map((e) => (e as num).toInt()).toList(),
      );
    } finally {
      if (outputs != null) {
        for (final value in outputs.values) {
          try {
            await value.dispose();
          } catch (_) {}
        }
      }
      try {
        await wordTensor?.dispose();
      } catch (_) {}
      try {
        await charTensor?.dispose();
      } catch (_) {}
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final session = _session;
    _session = null;
    if (session != null) {
      await session.close();
    }
  }
}
