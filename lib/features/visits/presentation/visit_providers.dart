import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/sync/sync_service.dart';
import '../data/app_photo_store.dart';
import '../data/mock_visit_remote.dart';
import '../data/sqlite_visit_repository.dart';
import '../domain/visit.dart';
import '../domain/visit_recorder.dart';
import '../domain/visit_repository.dart';

final databaseProvider = Provider<AppDatabase>(
  (ref) => AppDatabase(databaseFactory),
);

final visitRepositoryProvider = Provider<VisitRepository>((ref) {
  final repository = SqliteVisitRepository(ref.watch(databaseProvider));
  ref.onDispose(() => unawaited(repository.dispose()));
  return repository;
});

final connectivityProvider = Provider<ConnectivityService>((ref) {
  final network = ConnectivityService(Connectivity());
  ref.onDispose(() => unawaited(network.dispose()));
  return network;
});

final mockRemoteProvider = Provider<MockVisitRemote>(
  (ref) => MockVisitRemote(
    ref.watch(databaseProvider),
    ref.watch(connectivityProvider),
  ),
);

final syncServiceProvider = Provider<SyncService>((ref) {
  final sync = SyncService(
    repository: ref.watch(visitRepositoryProvider),
    remote: ref.watch(mockRemoteProvider),
    network: ref.watch(connectivityProvider),
  );
  ref.onDispose(() => unawaited(sync.dispose()));
  return sync;
});

final photoStoreProvider = Provider<AppPhotoStore>((ref) => AppPhotoStore());

final visitPhotoFileProvider = FutureProvider.autoDispose.family<File, String>(
  (ref, path) => ref.watch(photoStoreProvider).resolve(path),
);

final visitRecorderProvider = Provider<VisitRecorder>(
  (ref) => VisitRecorder(
    ref.watch(visitRepositoryProvider),
    now: DateTime.now,
    newId: const Uuid().v4,
    photos: ref.watch(photoStoreProvider),
  ),
);

final visitDayProvider = FutureProvider.autoDispose.family<VisitDay, DateTime>((
  ref,
  day,
) {
  final repository = ref.watch(visitRepositoryProvider);
  final subscription = repository.changes.listen((_) => ref.invalidateSelf());
  ref.onDispose(() => unawaited(subscription.cancel()));
  return repository.forDay(day);
});

final networkStateProvider = StreamProvider<NetworkState>(
  (ref) => ref.watch(connectivityProvider).states,
);

final syncStorageIssueProvider = StreamProvider<bool>(
  (ref) => ref.watch(syncServiceProvider).storageIssues,
);
