import 'package:flutter/material.dart';

import '../features/spelling/domain/spelling_corrector.dart';
import 'theme/app_theme.dart';

final class SpellingTextEditingController extends TextEditingController {
  SpellingTextEditingController({super.text});

  List<SpellingSuggestion> _suggestions = const [];
  SpellingSuggestion? _activeSuggestion;

  void updateSuggestions(
    List<SpellingSuggestion> suggestions, {
    SpellingSuggestion? active,
  }) {
    _suggestions = List<SpellingSuggestion>.unmodifiable(suggestions);
    _activeSuggestion = active;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final currentText = text;
    if (currentText.isEmpty || _suggestions.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final colors = SpellingThemeColors.of(context);
    final rawHasComposing =
        withComposing &&
        value.composing.isValid &&
        !value.composing.isCollapsed;
    final compStart = rawHasComposing
        ? value.composing.start.clamp(0, currentText.length)
        : -1;
    final compEnd = rawHasComposing
        ? value.composing.end.clamp(0, currentText.length)
        : -1;
    final hasComposing = rawHasComposing && compStart < compEnd;

    final children = <InlineSpan>[];
    var cursor = 0;

    for (final s in _suggestions) {
      if (s.start < cursor || s.end <= s.start || s.end > currentText.length) {
        continue;
      }
      if (hasComposing && s.start < compEnd && compStart < s.end) {
        // Avoid highlighting over active IME composing text (Telex/VNI).
        continue;
      }

      if (s.start > cursor) {
        _appendPlainOrComposing(
          children: children,
          fullText: currentText,
          from: cursor,
          to: s.start,
          baseStyle: style,
          hasComposing: hasComposing,
          compStart: compStart,
          compEnd: compEnd,
        );
      }

      final isActive =
          _activeSuggestion != null &&
          _activeSuggestion!.start == s.start &&
          _activeSuggestion!.end == s.end;

      children.add(
        TextSpan(
          text: currentText.substring(s.start, s.end),
          style: (style ?? const TextStyle()).copyWith(
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.wavy,
            decorationColor: colors.errorUnderline,
            decorationThickness: 1.8,
            backgroundColor: isActive ? colors.activeErrorFill : null,
          ),
        ),
      );
      cursor = s.end;
    }

    if (cursor < currentText.length) {
      _appendPlainOrComposing(
        children: children,
        fullText: currentText,
        from: cursor,
        to: currentText.length,
        baseStyle: style,
        hasComposing: hasComposing,
        compStart: compStart,
        compEnd: compEnd,
      );
    }

    return TextSpan(style: style, children: children);
  }

  static void _appendPlainOrComposing({
    required List<InlineSpan> children,
    required String fullText,
    required int from,
    required int to,
    required TextStyle? baseStyle,
    required bool hasComposing,
    required int compStart,
    required int compEnd,
  }) {
    if (!hasComposing || compEnd <= from || compStart >= to) {
      children.add(TextSpan(text: fullText.substring(from, to)));
      return;
    }

    final cStart = compStart.clamp(from, to);
    final cEnd = compEnd.clamp(from, to);
    if (cStart > from) {
      children.add(TextSpan(text: fullText.substring(from, cStart)));
    }
    if (cEnd > cStart) {
      children.add(
        TextSpan(
          text: fullText.substring(cStart, cEnd),
          style: (baseStyle ?? const TextStyle()).copyWith(
            decoration: TextDecoration.underline,
          ),
        ),
      );
    }
    if (to > cEnd) {
      children.add(TextSpan(text: fullText.substring(cEnd, to)));
    }
  }
}
