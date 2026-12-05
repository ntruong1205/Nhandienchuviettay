import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum NoticeTone { success, warning, error }

final class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    required this.message,
    required this.tone,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String message;
  final NoticeTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = SpellingThemeColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    final (IconData icon, Color bg, Color fg) = switch (tone) {
      NoticeTone.success => (
        Icons.check_circle_outline,
        colors.successBackground,
        colors.successForeground,
      ),
      NoticeTone.warning => (
        Icons.info_outline,
        colors.warningBackground,
        colors.warningForeground,
      ),
      NoticeTone.error => (
        Icons.error_outline,
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: fg),
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  minimumSize: const Size(48, 36),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
