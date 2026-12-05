import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/spelling/data/vietnamese_spelling_corrector.dart';

void main() {
  const corrector = VietnameseSpellingCorrector();

  test(
    'Uses Vietnamese phrase context and preserves whitespace and case',
    () async {
      const text = '📖 Em là HỌC\tXINH. Bạn ấy rất xinh, tôi mua sữa.';
      final suggestions = await corrector.suggest(text);

      final suggestion = suggestions.single;
      expect(text.substring(suggestion.start, suggestion.end), 'HỌC\tXINH');
      expect(suggestion.replacement, 'HỌC\tSINH');
    },
  );

  test('Corrects all words of a known phrase as a single suggestion', () async {
    const text = 'Toi  di\nhoc.';
    final suggestions = await corrector.suggest(text);

    final suggestion = suggestions.single;
    expect(text.substring(suggestion.start, suggestion.end), 'Toi  di\nhoc');
    expect(suggestion.replacement, 'Tôi  đi\nhọc');
  });

  test('Keeps correct text, punctuation boundaries and larger words', () async {
    expect(await corrector.suggest('Học sinh. Bạn ấy rất xinh.'), isEmpty);
    expect(
      await corrector.suggest('Nhiều lỗi đánh máy như ahọc xinh2.'),
      isEmpty,
    );
    expect(await corrector.suggest('Em vẫn học. Xinh quá!'), isEmpty);
  });
}
