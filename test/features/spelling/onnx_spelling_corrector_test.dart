import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/spelling/data/onnx_spelling_corrector.dart';
import 'package:nhandienchuviettay/features/spelling/data/onnx_spelling_engine.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_tokenizer.dart';

void main() {
  final vocab = SpellingVocab.fromJsonStrings(
    wordVocabJson: jsonEncode([
      '<pad>',
      '<unk>',
      'tôi',
      'đi',
      'học',
      'bài',
      '.',
    ]),
    charVocabJson: jsonEncode([
      '<pad>',
      '<unk>',
      't',
      'ô',
      'i',
      'đ',
      'h',
      'ọ',
      'c',
      'j',
      'b',
      'à',
      '.',
    ]),
  );

  test('Suggests corrections with preserved case, punctuation, and ignores <unk>/<pad>', () async {
    final runtime = _FakeRuntime(vocab, (enc) {
      // Tokens: ['tôi', 'đi', 'hocj', '.', 'xyz']
      return const OnnxPrediction(
        errProbs: [0.05, 0.10, 0.92, 0.01, 0.95],
        corrIds: [2, 3, 4, 6, 1], // index 4 predicts <unk> -> must be dropped
      );
    });
    final corrector = OnnxSpellingCorrector(runtime: runtime, threshold: 0.55);
    const text = 'Tôi đi Hocj. xyz';

    final res = await corrector.suggest(text);
    expect(res.length, 1);
    expect(text.substring(res.single.start, res.single.end), 'Hocj');
    expect(res.single.replacement, 'Học');
  });

  test(
    'Uses line-level LRU cache so unchanged lines do not re-run ONNX',
    () async {
      final runtime = _FakeRuntime(vocab, (enc) {
        return OnnxPrediction(
          errProbs: List.filled(enc.wordCount, 0.05),
          corrIds: List<int>.from(enc.wordIds),
        );
      });
      final corrector = OnnxSpellingCorrector(runtime: runtime);

      await corrector.suggest('Tôi đi học.\nTôi đi bài.');
      expect(runtime.runCalls, 2);

      // Edit only line 2; line 1 must hit cache
      await corrector.suggest('Tôi đi học.\nTôi đi hocj.');
      expect(runtime.runCalls, 3);
    },
  );

  test('Runs second pass only when first pass edited a token and respects maxIterations=1', () async {
    var call = 0;
    final runtime = _FakeRuntime(vocab, (enc) {
      call++;
      if (call == 1) {
        return const OnnxPrediction(
          errProbs: [0.1, 0.9, 0.1],
          corrIds: [2, 3, 1],
        );
      }
      // Second pass discovers third token now that second token is clean
      return const OnnxPrediction(
        errProbs: [0.1, 0.1, 0.9],
        corrIds: [2, 3, 4],
      );
    });
    final corrector = OnnxSpellingCorrector(runtime: runtime);

    final fast = await corrector.suggestWithOptions(
      'Tôi di hocj',
      maxIterations: 1,
    );
    expect(fast.length, 1);
    expect(call, 1);

    corrector.clearCache();
    call = 0;
    final thorough = await corrector.suggestWithOptions(
      'Tôi di hocj',
      maxIterations: 2,
    );
    expect(thorough.length, 2);
    expect(call, 2);
  });
}

final class _FakeRuntime implements OnnxSpellingRuntime {
  _FakeRuntime(this._vocab, this._handler);
  final SpellingVocab _vocab;
  final OnnxPrediction Function(EncodedSegment) _handler;
  int runCalls = 0;

  @override
  Future<SpellingVocab> loadVocab() async => _vocab;

  @override
  Future<OnnxPrediction> run(EncodedSegment segment) async {
    runCalls++;
    return _handler(segment);
  }

  @override
  Future<void> dispose() async {}
}
