import 'dart:io';

import 'package:flutter/material.dart';

import '../../features/translation/application/translation_session.dart';
import '../../features/translation/domain/text_translator.dart';
import '../../features/translation/presentation/translation_views.dart';
import '../theme/app_theme.dart';

final class OriginalOcrCard extends StatefulWidget {
  const OriginalOcrCard({
    required this.originalText,
    this.imagePath,
    this.translator,
    super.key,
  });

  final String originalText;

  /// Ảnh vừa chụp để hiện thu nhỏ bên cạnh văn bản. Null (chế độ quét trực tiếp) thì không hiện ảnh.
  final String? imagePath;

  /// Bộ dịch cho công tắc "Dịch sang tiếng Anh" (dịch [originalText], không dịch bản đã sửa); null thì không có công tắc.
  final TextTranslator? translator;

  @override
  State<OriginalOcrCard> createState() => _OriginalOcrCardState();
}

final class _OriginalOcrCardState extends State<OriginalOcrCard> {
  TranslationSession? _translation;

  @override
  void initState() {
    super.initState();
    _attachTranslation();
  }

  @override
  void didUpdateWidget(OriginalOcrCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.translator, widget.translator)) {
      _translation?.dispose();
      _attachTranslation();
    } else {
      _translation?.textChanged(widget.originalText);
    }
  }

  @override
  void dispose() {
    _translation?.dispose();
    super.dispose();
  }

  void _attachTranslation() {
    final translator = widget.translator;
    if (translator == null) {
      _translation = null;
      return;
    }
    _translation = TranslationSession(translator: translator)
      ..textChanged(widget.originalText);
  }

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);
    final path = widget.imagePath;
    final translation = _translation;

    final tile = ExpansionTile(
      title: const Text('Văn bản OCR gốc'),
      leading: path == null ? null : _PhotoThumbnail(path: path),
      shape: const Border(),
      collapsedShape: const Border(),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.subtleSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            widget.originalText,
            style: AppTheme.editorTextStyle.copyWith(fontSize: 15),
          ),
        ),
      ],
    );

    // Công tắc dịch nằm ngoài ExpansionTile để dùng được khi thẻ thu gọn.
    // Không có translator thì giữ nguyên cấu trúc cũ (chỉ có tile).
    if (translation == null) {
      return Card.outlined(color: Colors.white, child: tile);
    }
    return Card.outlined(
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile,
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TranslationSwitch(session: translation),
                TranslationResultView(session: translation),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ảnh thu nhỏ luôn hiện trên tiêu đề thẻ (thẻ mặc định thu gọn); chạm để xem lớn.
final class _PhotoThumbnail extends StatelessWidget {
  const _PhotoThumbnail({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);

    // onTap nằm trên chính nút ngữ nghĩa (excludeSemantics bỏ hành động của con);
    // container: true tách nút khỏi tiêu đề ListTile. Chạm bằng ngón vẫn đi qua GestureDetector.
    return Semantics(
      label: 'Ảnh vừa chụp, chạm để phóng to',
      button: true,
      container: true,
      excludeSemantics: true,
      onTap: () => _showPhoto(context, path),
      child: GestureDetector(
        onTap: () => _showPhoto(context, path),
        child: SizedBox(
          key: const Key('ocr-photo-thumbnail'),
          width: 56,
          height: 56,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ColoredBox(
              color: colors.subtleSurface,
              child: Image.file(
                File(path),
                cacheWidth: 160,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: _brokenImage,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showPhoto(BuildContext context, String path) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InteractiveViewer(
              child: Image.file(
                File(path),
                cacheWidth: 480,
                fit: BoxFit.contain,
                errorBuilder: _brokenImage,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    ),
  );
}

Widget _brokenImage(
  BuildContext context,
  Object error,
  StackTrace? stackTrace,
) {
  return const Center(child: Icon(Icons.broken_image_outlined));
}
