import 'dart:math' as math;
import 'dart:typed_data';

/// Beam search over VietOCR token ids.
///
/// Mirrors `beam_search_decode` in `tools/ocr_benchmark_runner.py`:
/// each step ranks all non-banned expansions of the active beams by total
/// log-prob (ties: smaller token id, then earlier beam) and keeps the top
/// [beamWidth]. An expansion emitting [eosId] finishes its hypothesis. The
/// result is the finished (or truncated) hypothesis with the best
/// length-normalised score, `score / ((5 + emitted) / 6) ^ lengthPenalty`,
/// where `emitted` is the number of tokens after [sosId]. The result starts
/// with [sosId] and never contains [eosId].
///
/// [nextLogProbs] must return log-softmax probabilities over the vocabulary
/// (the Python runner applies log-softmax in `score_fn`). Raw logits would
/// give wrong scores. Callers wiring this into the runtime must follow that.
Future<List<int>> beamSearchDecode({
  required Future<Float32List> Function(List<int> prefix) nextLogProbs,
  required int beamWidth,
  required int maxSteps,
  required int sosId,
  required int eosId,
  Set<int> bannedIds = const {0, 1, 3},
  double lengthPenalty = 0.6,
}) async {
  if (beamWidth < 1) {
    throw ArgumentError.value(beamWidth, 'beamWidth', 'must be >= 1');
  }
  var active = <_Hypothesis>[
    _Hypothesis([sosId], 0),
  ];
  final finished = <_Hypothesis>[];
  for (var step = 0; step < maxSteps && active.isNotEmpty; step++) {
    final expansions = <_Expansion>[];
    for (var beam = 0; beam < active.length; beam++) {
      final hypothesis = active[beam];
      final logProbs = await nextLogProbs(List.unmodifiable(hypothesis.ids));
      for (var token = 0; token < logProbs.length; token++) {
        if (bannedIds.contains(token)) {
          continue;
        }
        final logProb = logProbs[token];
        if (!logProb.isFinite) {
          continue;
        }
        expansions.add(_Expansion(hypothesis.score + logProb, token, beam));
      }
    }
    expansions.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) {
        return byScore;
      }
      final byToken = a.token.compareTo(b.token);
      if (byToken != 0) {
        return byToken;
      }
      return a.beam.compareTo(b.beam);
    });
    final next = <_Hypothesis>[];
    for (final expansion in expansions.take(beamWidth)) {
      final ids = active[expansion.beam].ids;
      if (expansion.token == eosId) {
        finished.add(_Hypothesis(ids, expansion.score));
      } else {
        next.add(_Hypothesis([...ids, expansion.token], expansion.score));
      }
    }
    active = next;
  }

  final pool = [...finished, ...active];
  if (pool.isEmpty) {
    return [sosId];
  }
  var best = pool.first;
  var bestNormalised = _normalised(best, lengthPenalty);
  for (final hypothesis in pool.skip(1)) {
    final normalised = _normalised(hypothesis, lengthPenalty);
    if (normalised > bestNormalised) {
      best = hypothesis;
      bestNormalised = normalised;
    }
  }
  return List<int>.of(best.ids);
}

double _normalised(_Hypothesis hypothesis, double lengthPenalty) {
  final emitted = hypothesis.ids.length - 1;
  final lengthFactor = math.pow((5 + emitted) / 6, lengthPenalty).toDouble();
  return hypothesis.score / lengthFactor;
}

final class _Hypothesis {
  _Hypothesis(this.ids, this.score);

  final List<int> ids;
  final double score;
}

final class _Expansion {
  _Expansion(this.score, this.token, this.beam);

  final double score;
  final int token;
  final int beam;
}
