import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum EngineStatus { aiOffline, checking, basicFallback }

final class StatusPill extends StatelessWidget {
  const StatusPill({required this.status, super.key});

  final EngineStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = SpellingThemeColors.of(context);

    final (String label, Color bg, Color fg, Widget leading) = switch (status) {
      EngineStatus.aiOffline => (
        'AI Offline',
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        _StatusDot(color: scheme.primary),
      ),
      EngineStatus.checking => (
        'Đang kiểm tra',
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        SizedBox.square(
          dimension: 12,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: scheme.onSecondaryContainer,
          ),
        ),
      ),
      EngineStatus.basicFallback => (
        'Chế độ cơ bản',
        colors.warningBackground,
        colors.warningForeground,
        _StatusDot(color: colors.warningForeground),
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

final class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 6,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
