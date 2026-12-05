import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_tokenizer.dart';

void main() {
  test('Preserves exact UTF-16 offsets with NFD diacritics and emoji', () {
    // '📖' is 2 UTF-16 code units; 'e\u0302' (NFD ê) is 2 UTF-16 code units.
    const text = '📖 e\u0302m là hocj.';
    final segments = VietnameseTokenizer.segment(text);
    expect(segments.length, 1);

    final tokens = segments.single.tokens;
    expect(tokens.map((t) => t.normalized).toList(), [
      '📖',
      'êm',
      'là',
      'hocj',
      '.',
    ]);

    final hocj = tokens[3];
    expect(text.substring(hocj.start, hocj.end), 'hocj');
    final dot = tokens[4];
    expect(text.substring(dot.start, dot.end), '.');
  });

  test(
    'Normalizes Vietnamese tone placement to new style matching training data',
    () {
      expect(VietnameseTokenizer.normalizeToken('Hòa'), 'hoà');
      expect(VietnameseTokenizer.normalizeToken('Thúy'), 'thuý');
      expect(VietnameseTokenizer.normalizeToken('Khỏe'), 'khoẻ');
    },
  );

  test('Splits by newline and chunks segments exceeding maxLen without losing offsets', () {
    final line1 = List.generate(5, (i) => 'từ$i').join(' ');
    const line2 = 'Tôi đi hocj.';
    final text = '$line1\n$line2';

    final segments = VietnameseTokenizer.segment(text, maxLen: 3);
    // line1 (5 tokens) -> 2 chunks (3 + 2); line2 (4 tokens) -> 2 chunks (3 + 1)
    expect(segments.length, 4);
    for (final seg in segments) {
      expect(seg.tokens.length, lessThanOrEqualTo(3));
      for (final tok in seg.tokens) {
        expect(text.substring(tok.start, tok.end), tok.raw);
      }
    }
    final hocjTok = segments[2].tokens[2];
    expect(text.substring(hocjTok.start, hocjTok.end), 'hocj');
  });

  test('Preserves uppercase, title case, and lowercase on replacement', () {
    expect(VietnameseTokenizer.preserveCase('HOCJ', 'học'), 'HỌC');
    expect(VietnameseTokenizer.preserveCase('Hocj', 'học'), 'Học');
    expect(VietnameseTokenizer.preserveCase('hocj', 'học'), 'học');
    expect(VietnameseTokenizer.preserveCase('Em', 'em'), 'Em');
  });

  test('Encodes wordIds and charIds with maxWordLen clamping', () {
    final vocab = SpellingVocab.fromJsonStrings(
      wordVocabJson: jsonEncode(['<pad>', '<unk>', 'tôi', 'đi']),
      charVocabJson: jsonEncode(['<pad>', '<unk>', 't', 'ô', 'i', 'đ']),
    );
    final enc = VietnameseTokenizer.encode(
      ['tôi', 'xyz'],
      vocab,
      maxWordLen: 2,
    );
    expect(enc.wordCount, 2);
    expect(enc.maxCharLen, 2);
    expect(enc.wordIds, [2, 1]);
    expect(enc.charIds, [2, 3, 1, 1]); // 'tô' clamped to 2, 'xy' -> <unk>,<unk>
  });
}
