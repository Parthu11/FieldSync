import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/sync/sync_service.dart';
import 'core/theme/app_theme.dart';
import 'features/visits/presentation/screens/today_visits_screen.dart';
import 'features/visits/presentation/visit_providers.dart';

class FieldSyncApp extends ConsumerStatefulWidget {
  const FieldSyncApp({super.key});

  @override
  ConsumerState<FieldSyncApp> createState() => _FieldSyncAppState();
}

class _FieldSyncAppState extends ConsumerState<FieldSyncApp> {
  late final AppLifecycleListener _lifecycle;
  late final SyncService _sync;
  int _lifecycleRevision = 0;

  @override
  void initState() {
    super.initState();
    _sync = ref.read(syncServiceProvider);
    _sync.setForeground(false);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          unawaited(_resume());
        } else {
          _lifecycleRevision++;
          _sync.setForeground(false);
        }
      },
    );
    unawaited(_resume());
  }

  Future<void> _resume() async {
    final revision = ++_lifecycleRevision;
    await ref.read(connectivityProvider).refresh();
    if (mounted && revision == _lifecycleRevision) {
      _sync.setForeground(true);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FieldSync',
      theme: fieldSyncTheme(),
      debugShowCheckedModeBanner: false,
      home: const TodayVisitsScreen(),
    );
  }
}
