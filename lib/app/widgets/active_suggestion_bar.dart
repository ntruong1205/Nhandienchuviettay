import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

final class ActiveSuggestionBar extends StatelessWidget {
  const ActiveSuggestionBar({
    required this.originalText,
    required this.replacement,
    required this.onApply,
    required this.onIgnore,
    super.key,
  });

  final String originalText;
  final String replacement;
  final VoidCallback? onApply;
  final VoidCallback? onIgnore;

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: originalText,
                      style: TextStyle(
                        color: colors.errorUnderline.withValues(alpha: 0.85),
                        decoration: TextDecoration.lineThrough,
                        decorationColor: colors.errorUnderline,
                      ),
                    ),
                    TextSpan(
                      text: ' → ',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextSpan(
                      text: replacement,
                      style: TextStyle(
                        color: colors.suggestionAccent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onIgnore,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('Bỏ qua'),
            ),
            const SizedBox(width: 4),
            FilledButton.tonal(
              onPressed: onApply,
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    );
  }
}
