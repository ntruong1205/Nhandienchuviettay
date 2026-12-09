// Lỗi đang báo là deprecation của 'package:flutter/material.dart' (cùng kết quả với các file lib, nằm trong cơ sở 16 cảnh báo của analyze).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../application/translation_session.dart';
import '../domain/text_translator.dart';

/// Công tắc "Dịch sang tiếng Anh", mặc định tắt. [color] đặt màu chữ khi nền tối.
final class TranslationSwitch extends StatelessWidget {
  const TranslationSwitch({required this.session, this.color, super.key});

  final TranslationSession session;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // Material trong suốt: ListTile không được nằm trong ColoredBox có màu nền (nền tối của màn quét).
    return Material(
      type: MaterialType.transparency,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Dịch sang tiếng Anh',
            style: color == null ? null : TextStyle(color: color),
          ),
          value: session.enabled,
          onChanged: session.setEnabled,
        ),
      ),
    );
  }
}

/// Bản dịch dưới văn bản gốc. Không hiện gì khi công tắc tắt hoặc chưa có chữ để dịch.
final class TranslationResultView extends StatelessWidget {
  const TranslationResultView({
    required this.session,
    this.color,
    this.mutedColor,
    super.key,
  });

  final TranslationSession session;

  /// Màu chữ của bản dịch; null thì theo theme.
  final Color? color;

  /// Màu của nhãn "Bản dịch" và dòng trạng thái; null thì theo theme.
  final Color? mutedColor;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.enabled) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final message = switch (session.result) {
          TranslationOk(:final text) => text,
          TranslationNeedsModelDownload() =>
            'Cần Wi-Fi lần đầu để tải mô hình dịch (tiếng Việt và tiếng Anh).',
          TranslationFailed() => 'Không dịch được.',
          null => session.isTranslating ? 'Đang dịch…' : null,
        };
        if (message == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bản dịch',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: mutedColor ?? theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                message,
                style: theme.textTheme.bodyLarge?.copyWith(color: color),
              ),
            ],
          ),
        );
      },
    );
  }
}
