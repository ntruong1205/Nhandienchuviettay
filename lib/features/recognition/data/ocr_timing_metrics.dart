final class OcrTimingSnapshot {
  const OcrTimingSnapshot({
    required this.preprocessMs,
    required this.detectMs,
    required this.boxExtractMs,
    required this.encodeMs,
    required this.decodeMs,
    required this.recognizeTotalMs,
    required this.totalMs,
    required this.lineCount,
    required this.totalDecodeSteps,
    this.usedFallback = false,
    this.errorMessage,
  });

  final int preprocessMs;
  final int detectMs;
  final int boxExtractMs;
  final int encodeMs;
  final int decodeMs;
  final int recognizeTotalMs;
  final int totalMs;
  final int lineCount;
  final int totalDecodeSteps;
  final bool usedFallback;
  final String? errorMessage;

  String toLogLine() {
    final base =
        '[VietOcrMetrics] total=${totalMs}ms pre=${preprocessMs}ms '
        'det=${detectMs}ms box=${boxExtractMs}ms enc=${encodeMs}ms '
        'dec=${decodeMs}ms rec=${recognizeTotalMs}ms lines=$lineCount '
        'steps=$totalDecodeSteps fallback=$usedFallback';
    final err = errorMessage;
    if (err == null || err.isEmpty) {
      return base;
    }
    return '$base err=$err';
  }
}
