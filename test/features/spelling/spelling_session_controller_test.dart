import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nhandienchuviettay/features/spelling/application/spelling_session_controller.dart';
import 'package:nhandienchuviettay/features/spelling/domain/spelling_corrector.dart';

void main() {
  test(
    'Debounces rapid typing and drops stale responses when newer text arrives',
    () async {
      final firstCompleter = Completer<List<SpellingSuggestion>>();
      final secondCompleter = Completer<List<SpellingSuggestion>>();
      var call = 0;

      final controller = SpellingSessionController(
        corrector: _CallbackCorrector((text) {
          call++;
          return call == 1 ? firstCompleter.future : secondCompleter.future;
        }),
        debounce: const Duration(milliseconds: 30),
      );
      addTearDown(controller.dispose);

      controller.onTextChanged('Tôi đi hocj');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(call, 1);

      // User keeps typing while request 1 is still in flight
      controller.onTextChanged('Tôi đi học bài');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(call, 2);

      // Stale request 1 finishes late -> must be ignored
      firstCompleter.complete(const [
        SpellingSuggestion(start: 7, end: 11, replacement: 'học'),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(controller.suggestions, isEmpty);

      // Latest request 2 finishes -> applied
      secondCompleter.complete(const [
        SpellingSuggestion(start: 11, end: 14, replacement: 'bài'),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(controller.suggestions.length, 1);
      expect(controller.suggestions.single.start, 11);
    },
  );

  test('Optimistically shifts untouched suggestions on edit and finds active suggestion at cursor', () async {
    final controller = SpellingSessionController(
      corrector: _CallbackCorrector(
        (text) async => const [
          SpellingSuggestion(start: 10, end: 14, replacement: 'học'),
        ],
      ),
      debounce: const Duration(seconds: 5),
    );
    addTearDown(controller.dispose);

    await controller.checkNow('Chào bạn, hocj nhé.');
    expect(controller.suggestions.single.start, 10);

    // Insert 2 chars at index 0 -> suggestion shifts from 10..14 to 12..16 without flicker
    controller.onTextChanged('À Chào bạn, hocj nhé.');
    expect(controller.suggestions.single.start, 12);
    expect(controller.suggestions.single.end, 16);

    final active = controller.suggestionAtCursor(
      const TextSelection.collapsed(offset: 14),
    );
    expect(active?.replacement, 'học');
    expect(
      controller.suggestionAtCursor(const TextSelection.collapsed(offset: 2)),
      isNull,
    );
  });

  test(
    'ignoreSuggestion immediately removes the suggestion from active list',
    () async {
      final controller = SpellingSessionController(
        corrector: _CallbackCorrector(
          (text) async => const [
            SpellingSuggestion(start: 0, end: 4, replacement: 'Minh'),
          ],
        ),
      );
      addTearDown(controller.dispose);

      await controller.checkNow('Mihn đi học.');
      controller.ignoreSuggestion(
        controller.suggestions.single,
        'Mihn đi học.',
      );
      expect(controller.suggestions, isEmpty);
    },
  );

  test('Clears stale suggestions when checkNow begins or fails', () async {
    var shouldThrow = false;
    final pending = Completer<List<SpellingSuggestion>>();
    var call = 0;
    final controller = SpellingSessionController(
      corrector: _CallbackCorrector((text) {
        call++;
        if (call == 1) {
          return Future.value(const [
            SpellingSuggestion(start: 0, end: 4, replacement: 'Minh'),
          ]);
        }
        if (shouldThrow) {
          return Future<List<SpellingSuggestion>>.error(StateError('boom'));
        }
        return pending.future;
      }),
    );
    addTearDown(controller.dispose);

    await controller.checkNow('Mihn đi học.');
    expect(controller.suggestions.length, 1);

    // While new checkNow is in flight, old suggestions must not linger
    final future = controller.checkNow('Câu mới khác hẳn.');
    expect(controller.suggestions, isEmpty);
    pending.complete(const [
      SpellingSuggestion(start: 0, end: 3, replacement: 'Câu'),
    ]);
    await future;
    expect(controller.suggestions.length, 1);

    shouldThrow = true;
    await controller.checkNow('Văn bản mới nữa.');
    expect(controller.suggestions, isEmpty);
    expect(controller.notice, 'Không kiểm tra được chính tả. Hãy thử lại.');
  });

  test('Clears isChecking immediately when onTextChanged or applySuggestion supersedes in-flight check', () async {
    final pending = Completer<List<SpellingSuggestion>>();
    final controller = SpellingSessionController(
      corrector: _CallbackCorrector((_) => pending.future),
      debounce: const Duration(seconds: 5),
    );
    addTearDown(controller.dispose);

    unawaited(controller.checkNow('Tôi đi hocj.'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.isChecking, isTrue);

    controller.onTextChanged('Tôi đi học.');
    expect(controller.isChecking, isFalse);

    // Applying a suggestion while a new check is in flight also clears isChecking
    final pending2 = Completer<List<SpellingSuggestion>>();
    var call2 = 0;
    final controller2 = SpellingSessionController(
      corrector: _CallbackCorrector((_) {
        call2++;
        if (call2 == 1) {
          return Future.value(const [
            SpellingSuggestion(start: 6, end: 14, replacement: 'học sinh'),
          ]);
        }
        return pending2.future;
      }),
      debounce: const Duration(seconds: 5),
    );
    addTearDown(controller2.dispose);

    await controller2.checkNow('Em là học xinh.');
    final s = controller2.suggestions.single;
    unawaited(controller2.checkNow('Em là học xinh.'));
    await Future<void>.delayed(Duration.zero);
    expect(controller2.isChecking, isTrue);

    controller2.applySuggestion(s, 'Em là học xinh.');
    expect(controller2.isChecking, isFalse);
  });
}

final class _CallbackCorrector implements SpellingCorrector {
  _CallbackCorrector(this._fn);
  final Future<List<SpellingSuggestion>> Function(String) _fn;
  @override
  Future<List<SpellingSuggestion>> suggest(String text) => _fn(text);
}
