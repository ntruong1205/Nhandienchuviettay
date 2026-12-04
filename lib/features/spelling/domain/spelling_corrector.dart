final class SpellingSuggestion {
  const SpellingSuggestion({
    required this.start,
    required this.end,
    required this.replacement,
  });

  /// Inclusive UTF-16 offset in the original text.
  final int start;

  /// Exclusive UTF-16 offset in the original text.
  final int end;

  final String replacement;
}

abstract interface class SpellingCorrector {
  /// Returns non-overlapping suggestions ordered by their start offset.
  Future<List<SpellingSuggestion>> suggest(String text);
}
