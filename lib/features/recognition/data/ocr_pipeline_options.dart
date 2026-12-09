/// Tùy chọn pipeline OCR. Giá trị mặc định giữ nguyên hành vi hiện tại.
final class OcrPipelineOptions {
  const OcrPipelineOptions({
    this.deskew = false,
    this.maxLineAspect = 0,
    this.beamWidth = 1,
  });

  /// Đọc tùy chọn từ `--dart-define`: OCR_DESKEW, OCR_MAX_LINE_ASPECT, OCR_BEAM_WIDTH.
  factory OcrPipelineOptions.fromEnvironment() => const OcrPipelineOptions(
    deskew: bool.fromEnvironment('OCR_DESKEW'),
    maxLineAspect: int.fromEnvironment('OCR_MAX_LINE_ASPECT'),
    beamWidth: int.fromEnvironment('OCR_BEAM_WIDTH', defaultValue: 1),
  );

  /// Chống nghiêng. Chưa được dùng cho đến Task 4.
  final bool deskew;

  /// Cắt dòng có width / height lớn hơn giá trị này. 0 nghĩa là tắt.
  final int maxLineAspect;

  /// Độ rộng beam search. Chưa được dùng cho đến Task 6.
  final int beamWidth;
}
