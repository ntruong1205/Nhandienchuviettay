import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:nhandienchuviettay/features/translation/data/ml_kit_text_translator.dart';
import 'package:nhandienchuviettay/features/translation/domain/text_translator.dart';

/// Điểm nối ML Kit giả: ghi lại mọi lệnh và ném lỗi theo cấu hình của test.
final class FakeTranslationBackend implements OnDeviceTranslationBackend {
  bool modelDownloaded = true;
  bool downloadSucceeds = true;
  Object? downloadError;
  Object? checkError;
  Object? translateError;
  String translated = 'I go to school';

  final List<String> log = [];
  int closeCount = 0;

  @override
  Future<bool> isModelDownloaded(String bcpCode) async {
    log.add('check:$bcpCode');
    final error = checkError;
    if (error != null) throw error;
    return modelDownloaded;
  }

  @override
  Future<bool> downloadModel(String bcpCode) async {
    log.add('download:$bcpCode');
    final error = downloadError;
    if (error != null) throw error;
    return downloadSucceeds;
  }

  @override
  Future<String> translateText(String text) async {
    log.add('translate:$text');
    final error = translateError;
    if (error != null) throw error;
    return translated;
  }

  @override
  Future<void> close() async {
    closeCount++;
  }
}

void main() {
  late FakeTranslationBackend backend;
  late int factoryCalls;
  late MlKitTextTranslator translator;

  setUp(() {
    backend = FakeTranslationBackend();
    factoryCalls = 0;
    translator = MlKitTextTranslator(
      backendFactory: () {
        factoryCalls++;
        return backend;
      },
    );
  });

  test('ngôn ngữ mặc định là tiếng Việt sang tiếng Anh (hai hằng số)', () {
    expect(kTranslationSourceLanguage, TranslateLanguage.vietnamese);
    expect(kTranslationTargetLanguage, TranslateLanguage.english);
  });

  test(
    'văn bản rỗng hoặc chỉ có khoảng trắng: Ok("") và không chạm ML Kit',
    () async {
      final empty = await translator.translate('');
      final blank = await translator.translate('   \n ');

      expect(empty, isA<TranslationOk>().having((r) => r.text, 'text', ''));
      expect(blank, isA<TranslationOk>().having((r) => r.text, 'text', ''));
      expect(factoryCalls, 0);
      expect(backend.log, isEmpty);
    },
  );

  test('mô hình đã có sẵn: dịch thẳng, không tải lại', () async {
    final result = await translator.translate('Em đi học');

    expect(
      result,
      isA<TranslationOk>().having((r) => r.text, 'text', 'I go to school'),
    );
    expect(backend.log, ['check:vi', 'check:en', 'translate:Em đi học']);
  });

  test('mô hình chưa có, tải được: tải rồi dịch', () async {
    backend.modelDownloaded = false;

    final result = await translator.translate('Em đi học');

    expect(result, isA<TranslationOk>());
    expect(backend.log, [
      'check:vi',
      'download:vi',
      'check:en',
      'download:en',
      'translate:Em đi học',
    ]);
  });

  test('tải mô hình ném lỗi (không mạng): TranslationNeedsModelDownload, không dịch', () async {
    backend.modelDownloaded = false;
    backend.downloadError = StateError('không có mạng');

    final result = await translator.translate('Em đi học');

    expect(result, isA<TranslationNeedsModelDownload>());
    expect(backend.log, ['check:vi', 'download:vi']);
  });

  test('tải mô hình trả về false: TranslationNeedsModelDownload', () async {
    backend.modelDownloaded = false;
    backend.downloadSucceeds = false;

    final result = await translator.translate('Em đi học');

    expect(result, isA<TranslationNeedsModelDownload>());
    expect(backend.log.where((line) => line.startsWith('translate')), isEmpty);
  });

  test('dịch ném lỗi khác: TranslationFailed giữ nguyên lỗi gốc', () async {
    final cause = StateError('engine hỏng');
    backend.translateError = cause;

    final result = await translator.translate('Em đi học');

    expect(result, isA<TranslationFailed>());
    expect((result as TranslationFailed).error, same(cause));
  });

  test(
    'kiểm tra mô hình ném lỗi: TranslationFailed, không nhầm thành cần tải',
    () async {
      backend.checkError = StateError('không đọc được trạng thái');

      final result = await translator.translate('Em đi học');

      expect(result, isA<TranslationFailed>());
      expect(backend.log, ['check:vi']);
    },
  );

  test('mô hình đã kiểm tra xong thì các lần sau không kiểm tra lại', () async {
    await translator.translate('Một');
    await translator.translate('Hai');

    expect(backend.log.where((line) => line.startsWith('check')), hasLength(2));
    expect(
      backend.log.where((line) => line.startsWith('translate')),
      hasLength(2),
    );
  });

  test('tải lỗi rồi thử lại: lần sau tải lại thay vì bỏ qua', () async {
    backend.modelDownloaded = false;
    backend.downloadError = StateError('không có mạng');
    await translator.translate('Một');

    backend.downloadError = null;
    final retried = await translator.translate('Hai');

    expect(retried, isA<TranslationOk>());
    expect(backend.log.where((line) => line == 'download:vi'), hasLength(2));
  });

  test('dispose trước khi dùng: không tạo điểm nối ML Kit', () async {
    await translator.dispose();

    expect(factoryCalls, 0);
    expect(backend.closeCount, 0);
  });

  test('dispose sau khi dùng: đóng điểm nối đúng một lần', () async {
    await translator.translate('Em đi học');

    await translator.dispose();

    expect(factoryCalls, 1);
    expect(backend.closeCount, 1);
  });
}
