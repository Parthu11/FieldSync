import 'package:flutter/material.dart';

import '../../domain/visit.dart';

class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({super.key, required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, foreground, background) = switch (status) {
      SyncStatus.synced => (
        Icons.check_circle_outline_rounded,
        const Color(0xFF166243),
        const Color(0xFFE3F5E9),
      ),
      SyncStatus.pending => (
        Icons.schedule_rounded,
        const Color(0xFF824B00),
        const Color(0xFFFFEED9),
      ),
      SyncStatus.syncing => (
        Icons.sync_rounded,
        const Color(0xFF174F8E),
        const Color(0xFFE6F0FD),
      ),
      SyncStatus.failed => (
        Icons.error_outline_rounded,
        const Color(0xFF9D2839),
        const Color(0xFFFCE8EC),
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(32),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: foreground, size: 15),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                status.label,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
