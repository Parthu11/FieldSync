import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/visit.dart';

class VisitDaySummary extends StatelessWidget {
  const VisitDaySummary({super.key, required this.day});

  final VisitDay? day;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 19),
      decoration: BoxDecoration(
        color: AppColors.darkTeal,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _Metric('Total visits', day?.total)),
          const _Separator(),
          Expanded(child: _Metric('Synced', day?.synced)),
          const _Separator(),
          Expanded(child: _Metric('Unsynced', day?.unsynced)),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Text(
            value?.toString() ?? '—',
            textAlign: TextAlign.center,
            style: theme.headlineMedium?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.labelMedium?.copyWith(color: AppColors.mint),
          ),
        ],
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 45,
      child: VerticalDivider(width: 1, color: Color(0xFF4C6B68)),
    );
  }
}
