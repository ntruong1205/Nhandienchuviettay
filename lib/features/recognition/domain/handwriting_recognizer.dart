final class InkPoint {
  const InkPoint({
    required this.x,
    required this.y,
    required this.elapsedMilliseconds,
  });

  final double x;
  final double y;
  final int elapsedMilliseconds;
}

final class InkStroke {
  InkStroke(Iterable<InkPoint> points) : points = List.unmodifiable(points);

  final List<InkPoint> points;
}

final class RecognitionCandidate {
  const RecognitionCandidate({required this.text});

  final String text;
}

abstract interface class HandwritingRecognizer {
  Future<bool> isModelDownloaded();

  Future<void> prepareModel();

  /// Returns the best candidate first, or an empty list for empty input.
  Future<List<RecognitionCandidate>> recognize(List<InkStroke> strokes);

  Future<void> close();
}
