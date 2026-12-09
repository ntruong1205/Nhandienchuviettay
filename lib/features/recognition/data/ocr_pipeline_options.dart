/// Tùy chọn pipeline OCR.
///
/// Mặc định bật cắt dòng quá rộng tại khoảng trống (maxLineAspect = 16).
/// Tắt bằng `--dart-define=OCR_MAX_LINE_ASPECT=0`.
final class OcrPipelineOptions {
  const OcrPipelineOptions({
    this.deskew = false,
    this.maxLineAspect = 16,
    this.beamWidth = 1,
  });

  /// Đọc tùy chọn từ `--dart-define`: OCR_DESKEW, OCR_MAX_LINE_ASPECT, OCR_BEAM_WIDTH.
  /// Ví dụ tắt cắt dòng: `--dart-define=OCR_MAX_LINE_ASPECT=0`.
  factory OcrPipelineOptions.fromEnvironment() => const OcrPipelineOptions(
    deskew: bool.fromEnvironment('OCR_DESKEW'),
    maxLineAspect: int.fromEnvironment('OCR_MAX_LINE_ASPECT', defaultValue: 16),
    beamWidth: int.fromEnvironment('OCR_BEAM_WIDTH', defaultValue: 1),
  );

  /// Chống nghiêng. Chưa có tác dụng trong runtime: cổng không đạt và chưa port sang Dart
  /// (xem docs/ocr-improvement/ket-qua.md, mục Chống nghiêng).
  final bool deskew;

  /// Cắt dòng có width / height lớn hơn giá trị này tại khoảng trống mực. 0 nghĩa là tắt.
  final int maxLineAspect;

  /// Độ rộng beam search. Mặc định 1 (greedy). Chưa nối vào runtime vì cổng
  /// Task 6 không đạt (xem docs/ocr-improvement/ket-qua.md, mục Beam search).
  final int beamWidth;
}
