import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

final class OriginalOcrCard extends StatelessWidget {
  const OriginalOcrCard({
    required this.originalText,
    this.imagePath,
    super.key,
  });

  final String originalText;

  /// Ảnh vừa chụp để hiện thu nhỏ bên cạnh văn bản. Null (chế độ quét trực tiếp) thì không hiện ảnh.
  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);
    final path = imagePath;

    return Card.outlined(
      color: Colors.white,
      child: ExpansionTile(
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
              originalText,
              style: AppTheme.editorTextStyle.copyWith(fontSize: 15),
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
