import 'package:flutter/material.dart';

class ScanCardSection extends StatelessWidget {
  final VoidCallback onScan;
  final VoidCallback onDelete;
  final bool isLoading;

  const ScanCardSection({
    super.key,
    required this.onScan,
    required this.onDelete,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withAlpha(26),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.tap_and_play,
                    color: Color(0xFF10B981),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Scan & Log Attendance',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: isLoading ? null : onScan,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan Card'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF10B981).withAlpha(77),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: isLoading ? null : onDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Erase Card Data'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444).withAlpha(26),
                foregroundColor: const Color(0xFFEF4444),
                side: const BorderSide(
                  color: Color(0xFFEF4444),
                  width: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}