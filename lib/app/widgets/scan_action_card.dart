import 'package:flutter/material.dart';

final class ScanActionCard extends StatelessWidget {
  const ScanActionCard({
    required this.busy,
    required this.onScanPressed,
    super.key,
  });

  final bool busy;
  final VoidCallback onScanPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : onScanPressed,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Chụp ảnh chữ viết tay'),
            ),
            const SizedBox(height: 8),
            Text(
              'Đặt giấy phẳng, đủ sáng, giữ thẳng máy.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
