import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../visit_providers.dart';
import '../widgets/demo_sync_sheet.dart';
import '../widgets/visit_card.dart';
import '../widgets/visit_day_summary.dart';
import 'log_visit_screen.dart';

class TodayVisitsScreen extends ConsumerStatefulWidget {
  const TodayVisitsScreen({super.key});

  @override
  ConsumerState<TodayVisitsScreen> createState() => _TodayVisitsScreenState();
}

class _TodayVisitsScreenState extends ConsumerState<TodayVisitsScreen> {
  late DateTime _day;
  late final AppLifecycleListener _lifecycle;
  Timer? _midnight;
  bool _openingVisit = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = DateTime(now.year, now.month, now.day);
    _lifecycle = AppLifecycleListener(onResume: _checkDay);
    _scheduleMidnight(now);
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _checkDay() {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    if (_day != day) setState(() => _day = day);
    _scheduleMidnight(now);
  }

  void _scheduleMidnight(DateTime now) {
    _midnight?.cancel();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _checkDay,
    );
  }

  Future<void> _refresh() async {
    _checkDay();
    unawaited(ref.read(syncServiceProvider).requestSync());
    final provider = visitDayProvider(_day);
    ref.invalidate(provider);
    try {
      await ref.read(provider.future);
    } catch (_) {
      // The provider's error state supplies an inline retry action.
    }
  }

  Future<void> _logVisit() async {
    if (_openingVisit) return;
    _openingVisit = true;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final sync = ref.read(syncServiceProvider);
    final recorder = ref.read(visitRecorderProvider);
    final route = MaterialPageRoute<bool>(
      builder: (_) => LogVisitScreen(
        recorder: recorder,
        onSaved: () => unawaited(sync.requestSync()),
      ),
    );

    try {
      final saved = await Navigator.of(context).push(route);
      if (mounted && saved == true) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Visit saved on this device.')),
          );
      }
      await route.completed;
    } finally {
      _openingVisit = false;
    }
  }

  void _retry({String? visitId}) {
    final network = ref.read(connectivityProvider).state;
    if (network.online == false) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Sync will resume when you’re connected.'),
          ),
        );
      return;
    }
    unawaited(
      ref.read(syncServiceProvider).requestSync(force: true, visitId: visitId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visits = ref.watch(visitDayProvider(_day));
    final network =
        ref.watch(networkStateProvider).value ??
        ref.read(connectivityProvider).state;
    final theme = Theme.of(context).textTheme;
    final date = MaterialLocalizations.of(context).formatFullDate(_day);
    final storageIssue = ref.watch(syncStorageIssueProvider).value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.teal,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.sync_rounded,
                color: Colors.white,
                size: 23,
              ),
            ),
            const SizedBox(width: 9),
            Flexible(child: Text('FieldSync', style: theme.titleLarge)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync demo settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              useSafeArea: true,
              isScrollControlled: true,
              builder: (_) => const DemoSyncSheet(),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _logVisit,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add visit'),
        foregroundColor: Colors.white,
        backgroundColor: AppColors.teal,
        elevation: 2,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalInset = constraints.maxWidth > 680
                ? (constraints.maxWidth - 640) / 2
                : 18.0;
            return RefreshIndicator(
              onRefresh: _refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalInset,
                      16,
                      horizontalInset,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 14,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                date,
                                style: theme.bodyMedium?.copyWith(
                                  color: AppColors.muted,
                                ),
                              ),
                              _ConnectionBadge(network.online),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text('Today’s visits', style: theme.headlineMedium),
                          const SizedBox(height: 18),
                          VisitDaySummary(day: visits.value),
                          if (network.online == false) ...[
                            const SizedBox(height: 14),
                            const _InfoBanner(
                              icon: Icons.cloud_off_outlined,
                              message: "You're offline. Visits are saved on this device and will sync when you're connected.",
                            ),
                          ],
                          if (storageIssue) ...[
                            const SizedBox(height: 14),
                            const _InfoBanner(
                              icon: Icons.info_outline,
                              message: 'Sync couldn’t update local storage. FieldSync will try again.',
                            ),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _retry(),
                              icon: const Icon(Icons.sync_rounded, size: 18),
                              label: const Text('Retry sync'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalInset,
                      0,
                      horizontalInset,
                      96,
                    ),
                    sliver: visits.when(
                      skipLoadingOnReload: true,
                      data: (day) => day.visits.isEmpty
                          ? const SliverToBoxAdapter(child: _EmptyVisits())
                          : SliverList.separated(
                              itemCount: day.visits.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final visit = day.visits[index];
                                return VisitCard(
                                  key: ValueKey(visit.id),
                                  visit: visit,
                                  onRetry: () => _retry(visitId: visit.id),
                                );
                              },
                            ),
                      loading: () => const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(
                            child: CircularProgressIndicator(
                              semanticsLabel: 'Loading visits',
                            ),
                          ),
                        ),
                      ),
                      error: (error, stackTrace) => SliverToBoxAdapter(
                        child: Column(
                          children: [
                            const _InfoBanner(
                              icon: Icons.error_outline,
                              message: 'Couldn’t load visits from this device.',
                            ),
                            TextButton(
                              onPressed: _refresh,
                              child: const Text('Reload visits'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge(this.online);

  final bool? online;

  @override
  Widget build(BuildContext context) {
    final (
      String label,
      IconData icon,
      Color foreground,
      Color background,
    ) = switch (online) {
      true => ('Online', Icons.wifi_rounded, AppColors.teal, AppColors.mint),
      false => (
        'Offline',
        Icons.wifi_off_rounded,
        const Color(0xFF824B00),
        const Color(0xFFFFEED9),
      ),
      null => (
        'Checking connection',
        Icons.more_horiz_rounded,
        AppColors.muted,
        AppColors.surface,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        color: background,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.teal),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

class _EmptyVisits extends StatelessWidget {
  const _EmptyVisits();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Container(
            height: 54,
            width: 54,
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.storefront_outlined, color: AppColors.teal),
          ),
          const SizedBox(height: 12),
          Text('No visits today', style: theme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Tap Add visit to log your first shop visit.',
            textAlign: TextAlign.center,
            style: theme.bodyMedium?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
