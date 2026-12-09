import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_beam_search.dart';

const int _sos = 1;
const int _eos = 2;
const int _vocabSize = 8;

typedef _Table = Map<String, Map<int, double>>;

String _key(List<int> prefix) => prefix.join(',');

Future<Float32List> Function(List<int>) _scorer(_Table table) {
  return (prefix) async {
    // Prefixes missing from the table end the sequence (eos has probability 1).
    final probs = table[_key(prefix)] ?? {_eos: 1.0};
    final logProbs = Float32List.fromList(
      List<double>.filled(_vocabSize, double.negativeInfinity),
    );
    probs.forEach((token, probability) {
      logProbs[token] = math.log(probability);
    });
    return logProbs;
  };
}

Future<List<int>> _greedyReference(
  Future<Float32List> Function(List<int>) scorer,
  int maxSteps,
) async {
  final ids = <int>[_sos];
  for (var step = 0; step < maxSteps; step++) {
    final logProbs = await scorer(ids);
    var best = 0;
    for (var token = 1; token < logProbs.length; token++) {
      if (logProbs[token] > logProbs[best]) {
        best = token;
      }
    }
    if (best == _eos) {
      break;
    }
    ids.add(best);
  }
  return ids;
}

Future<List<int>> _decode(
  _Table table, {
  required int beamWidth,
  double lengthPenalty = 0.6,
}) {
  return beamSearchDecode(
    nextLogProbs: _scorer(table),
    beamWidth: beamWidth,
    maxSteps: 8,
    sosId: _sos,
    eosId: _eos,
    lengthPenalty: lengthPenalty,
  );
}

final _mainTable = <String, Map<int, double>>{
  '1': {4: 0.55, 5: 0.45},
  '1,4': {2: 0.26, 6: 0.25, 7: 0.25, 5: 0.24},
  '1,5': {
    2: 0.9,
    for (final t in [0, 1, 3, 4, 5, 6, 7]) t: 0.1 / 7,
  },
};

void main() {
  test(
    'beam width 1 is greedy and beam width 2 finds the better branch',
    () async {
      expect(await _decode(_mainTable, beamWidth: 1), [1, 4]);
      expect(await _decode(_mainTable, beamWidth: 2), [1, 5]);
    },
  );

  test('beam width 1 matches the greedy reference ids', () async {
    expect(
      await _decode(_mainTable, beamWidth: 1),
      await _greedyReference(_scorer(_mainTable), 8),
    );
  });

  test('eos at the first step returns only sos', () async {
    final table = <String, Map<int, double>>{
      '1': {2: 0.7, 4: 0.3},
    };
    for (final width in [1, 2, 3]) {
      expect(await _decode(table, beamWidth: width), [
        1,
      ], reason: 'width $width');
    }
  });

  test('banned ids are never chosen even when most probable', () async {
    final table = <String, Map<int, double>>{
      '1': {0: 0.6, 3: 0.3, 4: 0.1},
      '1,4': {2: 1.0},
    };
    for (final width in [1, 2, 3]) {
      final ids = await _decode(table, beamWidth: width);
      expect(ids, [1, 4], reason: 'width $width');
      expect(ids.toSet().intersection({0, 3}), isEmpty);
    }
  });

  test(
    'equal-score branches are deterministic and prefer the smaller token',
    () async {
      final table = <String, Map<int, double>>{
        '1': {6: 0.5, 7: 0.5},
        '1,6': {2: 1.0},
        '1,7': {2: 1.0},
      };
      final results = <String>{};
      for (var run = 0; run < 5; run++) {
        results.add((await _decode(table, beamWidth: 2)).join(','));
      }
      expect(results, {'1,6'});
      expect(await _decode(table, beamWidth: 1), [1, 6]);
    },
  );

  test(
    'length penalty lets a longer hypothesis win only when enabled',
    () async {
      // Raw scores: [1,4] = -1.0217 (1 token), [1,5,6] = -1.0498 (2 tokens).
      // Penalty 0.6 divides by ((5 + tokens) / 6) ^ 0.6: 1.0 and about 1.0969.
      final table = <String, Map<int, double>>{
        '1': {4: 0.6, 5: 0.4},
        '1,4': {2: 0.6, 6: 0.4},
        '1,5': {6: 0.875, 7: 0.125},
        '1,5,6': {2: 1.0},
      };
      expect(await _decode(table, beamWidth: 2, lengthPenalty: 0), [1, 4]);
      expect(await _decode(table, beamWidth: 2), [1, 5, 6]);
    },
  );

  test('cross-beam tie keeps the smaller token first at each step', () async {
    // Every step ties on score. Token order (4 before 5, then 6 before 7)
    // decides, so the surviving branch is [1, 5, 6], not [1, 4, 7].
    final table = <String, Map<int, double>>{
      '1': {4: 0.5, 5: 0.5},
      '1,4': {7: 1.0},
      '1,5': {6: 1.0},
    };
    expect(await _decode(table, beamWidth: 2), [1, 5, 6]);
  });

  test('max steps exhaustion returns the best active hypothesis', () async {
    // No eos is ever emitted; maxSteps: 2 stops the decode and returns the
    // active hypothesis without error.
    final table = <String, Map<int, double>>{
      '1': {4: 1.0},
      '1,4': {4: 1.0},
      '1,4,4': {4: 1.0},
    };
    for (final width in [1, 3]) {
      final ids = await beamSearchDecode(
        nextLogProbs: _scorer(table),
        beamWidth: width,
        maxSteps: 2,
        sosId: _sos,
        eosId: _eos,
      );
      expect(ids, [1, 4, 4], reason: 'width $width');
    }
  });

  test(
    'beam width larger than the usable tokens matches a small beam',
    () async {
      // Only tokens 4 and 5 have finite log-probs after sos (banned ids excluded).
      final table = <String, Map<int, double>>{
        '1': {4: 0.6, 5: 0.4},
        '1,4': {2: 1.0},
        '1,5': {2: 1.0},
      };
      expect(await _decode(table, beamWidth: 10), [1, 4]);
      expect(await _decode(table, beamWidth: 2), [1, 4]);
    },
  );

  test('rejects a non-positive beam width', () async {
    await expectLater(_decode(_mainTable, beamWidth: 0), throwsArgumentError);
  });
}
