import 'package:flutter/material.dart';

class StatusCard extends StatelessWidget {
  final String status;
  final bool isLoading;
  final AnimationController pulseController;
  final VoidCallback? onStop;

  const StatusCard({
    super.key,
    required this.status,
    required this.isLoading,
    required this.pulseController,
    this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF6366F1).withAlpha(26),
            const Color(0xFF8B5CF6).withAlpha(13),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF6366F1).withAlpha(51),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          if (isLoading)
            Row(
              children: [
                FadeTransition(
                  opacity: pulseController,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withAlpha(51),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.nfc,
                      color: Color(0xFF6366F1),
                      size: 24,
                    ),
                  ),
                ),
                if (onStop != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8.0),
                    child: IconButton(
                      onPressed: onStop,
                      icon: const Icon(
                        Icons.stop_circle_outlined,
                        color: Color(0xFFEF4444),
                        size: 32,
                      ),
                      tooltip: 'Stop scanning',
                    ),
                  ),
              ],
            )
          else
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withAlpha(26),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.info_outline,
                color: Color(0xFF6366F1),
                size: 24,
              ),
            ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              status,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Colors.white,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}