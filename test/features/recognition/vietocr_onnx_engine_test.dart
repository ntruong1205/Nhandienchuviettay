import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/recognition/data/vietocr_onnx_engine.dart';

void main() {
  String buildValidVocabRaw({
    String lineEnding = '\n',
    bool trailingNewline = true,
  }) {
    final tokens = <String>[
      '<pad>',
      '<sos>',
      '<eos>',
      '*',
      for (var i = 4; i < 232; i++) String.fromCharCode(0x21 + (i - 4) % 90),
      ' ',
    ];
    return tokens.join(lineEnding) + (trailingNewline ? lineEnding : '');
  }

  test('parseVocab preserves trailing space token at index 232 with CRLF', () {
    // Review Focus #2
    final vocab = FlutterVietOcrOnnxRuntime.parseVocab(
      buildValidVocabRaw(lineEnding: '\r\n', trailingNewline: true),
    );
    expect(vocab.length, 233);
    expect(vocab[0], '<pad>');
    expect(vocab[1], '<sos>');
    expect(vocab[2], '<eos>');
    expect(vocab[3], '*');
    expect(vocab[232], ' ');
  });

  test('parseVocab throws FormatException when length != 233 or token 232 is not space', () {
    // Review Focus #2
    expect(
      () => FlutterVietOcrOnnxRuntime.parseVocab('<pad>\n<sos>\n<eos>\n'),
      throwsFormatException,
    );
    final badSpace = buildValidVocabRaw().replaceFirst(RegExp(r' \n$'), 'x\n');
    expect(
      () => FlutterVietOcrOnnxRuntime.parseVocab(badSpace),
      throwsFormatException,
    );
  });

  test('decodeTokenIds skips pad/sos/mask(3), preserves space(232), and stops at eos(2)', () {
    // Review Focus #1
    final vocab = FlutterVietOcrOnnxRuntime.parseVocab(buildValidVocabRaw());
    vocab[10] = 'a';
    vocab[11] = 'b';
    vocab[12] = 'c';
    final decoded = FlutterVietOcrOnnxRuntime.decodeTokenIds(<int>[
      1,
      10,
      3,
      232,
      0,
      1,
      11,
      999,
      -1,
      2,
      12,
    ], vocab);
    expect(decoded, 'a b');
  });
}
