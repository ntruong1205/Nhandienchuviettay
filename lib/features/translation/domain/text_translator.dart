/// Kết quả dịch một đoạn văn bản. Lớp cơ sở kín: chỉ ba trường hợp dưới đây.
sealed class TranslationResult {
  const TranslationResult();
}

/// Dịch xong; [text] là bản dịch (chuỗi rỗng khi văn bản đầu vào rỗng).
final class TranslationOk extends TranslationResult {
  const TranslationOk(this.text);

  final String text;
}

/// Chưa có mô hình dịch trên máy và không tải được (thường do không có mạng).
final class TranslationNeedsModelDownload extends TranslationResult {
  const TranslationNeedsModelDownload();
}

/// Dịch lỗi vì lý do khác.
final class TranslationFailed extends TranslationResult {
  const TranslationFailed(this.error);

  final Object error;
}

/// Dịch văn bản. Triển khai không ném lỗi ra ngoài: lỗi được trả về dưới dạng [TranslationFailed].
abstract interface class TextTranslator {
  Future<TranslationResult> translate(String text);
}
