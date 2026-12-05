import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

final class OriginalOcrCard extends StatelessWidget {
  const OriginalOcrCard({required this.originalText, super.key});

  final String originalText;

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);

    return Card.outlined(
      color: Colors.white,
      child: ExpansionTile(
        title: const Text('Văn bản OCR gốc'),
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
