import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/visit.dart';
import '../visit_providers.dart';
import 'sync_status_badge.dart';

class VisitCard extends StatelessWidget {
  const VisitCard({super.key, required this.visit, required this.onRetry});

  final Visit visit;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(visit.createdAt.toLocal()),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ShopThumbnail(photoPath: visit.photoPath),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(visit.shopName, style: theme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      visit.outcome.label,
                      style: theme.bodyMedium?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (visit.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              visit.note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.bodyMedium,
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SyncStatusBadge(status: visit.syncStatus),
              Text(
                time,
                style: theme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
          if (visit.syncStatus == SyncStatus.failed) ...[
            if (visit.lastError case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  style: theme.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.replay_rounded, size: 18),
              label: const Text('Retry visit'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShopThumbnail extends ConsumerWidget {
  const _ShopThumbnail({required this.photoPath});

  final String? photoPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = photoPath;
    final file = path == null
        ? null
        : ref.watch(visitPhotoFileProvider(path)).value;
    const fallback = ColoredBox(
      color: AppColors.mint,
      child: Icon(Icons.storefront_rounded, color: AppColors.teal, size: 22),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: 42,
        child: file == null
            ? fallback
            : Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: 126,
                semanticLabel: 'Shop photo',
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
