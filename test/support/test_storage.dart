import 'dart:io';

import 'package:field_sync/core/database/app_database.dart';
import 'package:field_sync/features/visits/data/sqlite_visit_repository.dart';
import 'package:field_sync/features/visits/domain/visit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class TestStorage {
  TestStorage._(this.directory)
    : database = AppDatabase(databaseFactoryFfi, directory: directory.path);

  static Future<TestStorage> create() async {
    sqfliteFfiInit();
    return TestStorage._(await Directory.systemTemp.createTemp('field_sync_'));
  }

  final Directory directory;
  final AppDatabase database;
  late SqliteVisitRepository repository = SqliteVisitRepository(database);

  Future<void> reopenVisits() async {
    await repository.dispose();
    await (await database.openVisits()).close();
    repository = SqliteVisitRepository(database);
  }

  Future<void> dispose() async {
    await repository.dispose();
    await (await database.openVisits()).close();
    await (await database.openReceipts()).close();
    await directory.delete(recursive: true);
  }
}

Visit testVisit(
  String id,
  DateTime at, {
  SyncStatus status = SyncStatus.pending,
}) {
  return Visit(
    id: id,
    shopName: 'Market $id',
    outcome: VisitOutcome.followUpRequired,
    note: 'Ask for the owner.',
    createdAt: at,
    updatedAt: at,
    syncStatus: status,
  );
}
