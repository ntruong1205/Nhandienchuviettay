import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/translation/application/translation_session.dart';
import 'package:nhandienchuviettay/features/translation/domain/text_translator.dart';

import 'fake_text_translator.dart';

/// Nhường một vòng event loop thật để các `then` đã hoàn tất được chạy.
Future<void> drain() => Future<void>.delayed(Duration.zero);

void main() {
  group('TranslationSession', () {
    test('công tắc mặc định tắt: đổi văn bản không gọi translate', () async {
      final translator = FakeTextTranslator();
      final session = TranslationSession(translator: translator);

      session.textChanged('Em đi học');
      await drain();

      expect(session.enabled, isFalse);
      expect(session.result, isNull);
      expect(translator.calls, isEmpty);
      session.dispose();
    });

    test('bật công tắc thì dịch văn bản đang có, rồi nhận kết quả', () async {
      final translator = FakeTextTranslator();
      final session = TranslationSession(translator: translator);
      session.textChanged('Em đi học');

      session.setEnabled(true);
      expect(translator.calls, ['Em đi học']);
      expect(session.isTranslating, isTrue);

      translator.complete(0, const TranslationOk('I go to school'));
      await drain();

      expect(session.isTranslating, isFalse);
      expect(
        session.result,
        isA<TranslationOk>().having((r) => r.text, 'text', 'I go to school'),
      );
      session.dispose();
    });

    test('văn bản đổi hai lần: lần dịch muộn của văn bản cũ bị bỏ', () async {
      final translator = FakeTextTranslator();
      final session = TranslationSession(translator: translator)
        ..setEnabled(true);

      session.textChanged('Câu một');
      session.textChanged('Câu hai');
      expect(translator.calls, ['Câu một', 'Câu hai']);

      translator.complete(1, const TranslationOk('Second'));
      await drain();
      expect(
        session.result,
        isA<TranslationOk>().having((r) => r.text, 'text', 'Second'),
      );

      // Lần đầu trả về muộn, sau khi đã có kết quả của lần mới nhất.
      translator.complete(0, const TranslationOk('First'));
      await drain();
      expect(
        session.result,
        isA<TranslationOk>().having((r) => r.text, 'text', 'Second'),
      );
      session.dispose();
    });

    test('văn bản đổi khi đang dịch: không hiện kết quả của lần cũ', () async {
      final translator = FakeTextTranslator();
      final session = TranslationSession(translator: translator)
        ..setEnabled(true);
      session.textChanged('Câu một');

      session.textChanged('Câu hai');
      translator.complete(0, const TranslationOk('First'));
      await drain();

      expect(session.result, isNull);
      expect(session.isTranslating, isTrue);
      session.dispose();
    });

    test('cùng một văn bản được gán lại: không gọi translate thêm', () async {
      final translator = FakeTextTranslator();
      final session = TranslationSession(translator: translator)
        ..setEnabled(true);
      session.textChanged('Em đi học');

      session.textChanged('Em đi học');

      expect(translator.calls, ['Em đi học']);
      session.dispose();
    });

    test(
      'văn bản rỗng hoặc chỉ có khoảng trắng: không gọi translate',
      () async {
        final translator = FakeTextTranslator();
        final session = TranslationSession(translator: translator)
          ..setEnabled(true);

        session.textChanged('');
        session.textChanged('   ');
        await drain();

        expect(translator.calls, isEmpty);
        expect(session.result, isNull);
        expect(session.isTranslating, isFalse);
        session.dispose();
      },
    );

    test('cần tải mô hình: nhận TranslationNeedsModelDownload', () async {
      final translator = FakeTextTranslator(
        respond: (_) async => const TranslationNeedsModelDownload(),
      );
      final session = TranslationSession(translator: translator)
        ..setEnabled(true);

      session.textChanged('Em đi học');
      await drain();

      expect(session.result, isA<TranslationNeedsModelDownload>());
      session.dispose();
    });

    test('dịch lỗi: nhận TranslationFailed', () async {
      final translator = FakeTextTranslator(
        respond: (_) async => TranslationFailed(StateError('lỗi')),
      );
      final session = TranslationSession(translator: translator)
        ..setEnabled(true);

      session.textChanged('Em đi học');
      await drain();

      expect(session.result, isA<TranslationFailed>());
      session.dispose();
    });

    test(
      'translate ném lỗi thay vì trả về: coi như TranslationFailed',
      () async {
        final translator = FakeTextTranslator(
          respond: (_) => Future<TranslationResult>.error(StateError('hỏng')),
        );
        final session = TranslationSession(translator: translator)
          ..setEnabled(true);

        session.textChanged('Em đi học');
        await drain();

        expect(session.result, isA<TranslationFailed>());
        session.dispose();
      },
    );

    test(
      'tắt công tắc: bỏ kết quả và lần dịch đang chạy, không gọi thêm',
      () async {
        final translator = FakeTextTranslator();
        final session = TranslationSession(translator: translator)
          ..setEnabled(true);
        session.textChanged('Em đi học');

        session.setEnabled(false);
        translator.complete(0, const TranslationOk('I go to school'));
        await drain();
        expect(session.enabled, isFalse);
        expect(session.result, isNull);

        session.textChanged('Bạn là học sinh');
        expect(translator.calls, ['Em đi học']);
        session.dispose();
      },
    );

    test('bật lại sau khi tắt: dịch văn bản hiện tại', () async {
      final translator = FakeTextTranslator(
        respond: (text) async => TranslationOk('EN: $text'),
      );
      final session = TranslationSession(translator: translator);
      session.textChanged('Em đi học');
      session.setEnabled(true);
      await drain();
      session.setEnabled(false);

      session.setEnabled(true);
      await drain();

      expect(translator.calls, ['Em đi học', 'Em đi học']);
      expect(
        session.result,
        isA<TranslationOk>().having((r) => r.text, 'text', 'EN: Em đi học'),
      );
      session.dispose();
    });

    test(
      'kết quả đến sau khi dispose: không lỗi và không thông báo thêm',
      () async {
        final translator = FakeTextTranslator();
        final session = TranslationSession(translator: translator);
        var notifications = 0;
        session.addListener(() => notifications++);
        session.setEnabled(true);
        session.textChanged('Em đi học');
        expect(
          notifications,
          1,
          reason: 'chỉ setEnabled thông báo trước khi dispose',
        );

        session.dispose();
        translator.complete(0, const TranslationOk('I go to school'));
        await drain();

        expect(notifications, 1);
      },
    );

    test(
      'translate ném lỗi ngay khi gọi (đồng bộ): coi như TranslationFailed',
      () async {
        final translator = FakeTextTranslator(
          respond: (_) => throw StateError('hỏng ngay'),
        );
        final session = TranslationSession(translator: translator)
          ..setEnabled(true);

        session.textChanged('Em đi học');
        await drain();

        expect(translator.calls, ['Em đi học']);
        expect(session.isTranslating, isFalse);
        expect(session.result, isA<TranslationFailed>());
        session.dispose();
      },
    );
  });
}
