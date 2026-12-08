import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/spelling/data/hybrid_offline_spelling_corrector.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_spelling_corrector.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';

void main() {
  test('Merges rule phrase and AI token suggestions without overlap, preferring phrase rules', () async {
    // Text: 'Em là học xinh đi hocj.'
    // Rule covers 'học xinh' (6..14); AI overlaps 'xinh' (10..14) AND finds 'hocj' (18..22).
    const text = 'Em là học xinh đi hocj.';
    final hybrid = HybridOfflineSpellingCorrector.withCustomAi(
      ruleCorrector: const VietnameseSpellingCorrector(),
      aiSuggest: (t, {maxIterations}) async => const [
        SpellingSuggestion(start: 10, end: 14, replacement: 'sinh'),
        SpellingSuggestion(start: 18, end: 22, replacement: 'học'),
      ],
    );

    final res = await hybrid.suggest(text);
    expect(res.length, 2);
    expect(text.substring(res[0].start, res[0].end), 'học xinh');
    expect(res[0].replacement, 'học sinh');
    expect(text.substring(res[1].start, res[1].end), 'hocj');
    expect(res[1].replacement, 'học');
  });

  test('Falls back cleanly to rule corrector when AI throws', () async {
    const text = 'Em là học xinh.';
    final hybrid = HybridOfflineSpellingCorrector.withCustomAi(
      ruleCorrector: const VietnameseSpellingCorrector(),
      aiSuggest: (t, {maxIterations}) async =>
          throw StateError('ONNX load failed'),
    );

    final res = await hybrid.suggest(text);
    expect(hybrid.isAiAvailable, isFalse);
    expect(res.single.replacement, 'học sinh');
  });

  test('Filters out suggestions whose original text is in the ignore list (case/NFC insensitive)', () async {
    const text = 'Hòa đi hocj.';
    final hybrid = HybridOfflineSpellingCorrector.withCustomAi(
      ruleCorrector: const VietnameseSpellingCorrector(),
      aiSuggest: (t, {maxIterations}) async => const [
        SpellingSuggestion(start: 0, end: 3, replacement: 'Hoà'),
        SpellingSuggestion(start: 7, end: 11, replacement: 'học'),
      ],
    );
    hybrid.ignoreWord('hoà');

    final res = await hybrid.suggest(text);
    expect(res.length, 1);
    expect(text.substring(res.single.start, res.single.end), 'hocj');
  });

  test('Ignoring a phrase rule also suppresses overlapping AI sub-token suggestions', () async {
    const text = 'Em là học xinh đi hocj.';
    final hybrid = HybridOfflineSpellingCorrector.withCustomAi(
      ruleCorrector: const VietnameseSpellingCorrector(),
      aiSuggest: (t, {maxIterations}) async => const [
        SpellingSuggestion(start: 10, end: 14, replacement: 'sinh'),
        SpellingSuggestion(start: 18, end: 22, replacement: 'học'),
      ],
    );
    hybrid.ignoreWord('học xinh');

    final res = await hybrid.suggest(text);
    expect(res.length, 1);
    expect(text.substring(res.single.start, res.single.end), 'hocj');
  });

  test('Times out stalled AI check and falls back to rule corrector', () async {
    const text = 'Em là học xinh.';
    final neverCompletes = Completer<List<SpellingSuggestion>>();
    final hybrid = HybridOfflineSpellingCorrector.withCustomAi(
      ruleCorrector: const VietnameseSpellingCorrector(),
      aiTimeout: const Duration(milliseconds: 30),
      aiSuggest: (_, {maxIterations}) => neverCompletes.future,
    );

    final res = await hybrid.suggest(text);
    expect(hybrid.isAiAvailable, isFalse);
    expect(res.single.replacement, 'học sinh');
  });
}
