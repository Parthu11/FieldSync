import 'dart:async';

import '../../../core/database/app_database.dart';
import '../domain/visit.dart';
import '../domain/visit_repository.dart';

class SqliteVisitRepository implements VisitRepository {
  SqliteVisitRepository(this._database);

  static const _waiting = "sync_status IN ('pending', 'failed')";
  final AppDatabase _database;
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  Future<void> dispose() => _changes.close();

  @override
  Future<void> insert(Visit visit) async {
    final db = await _database.openVisits();
    await db.insert('visits', {
      'id': visit.id,
      'shop_name': visit.shopName,
      'outcome': visit.outcome.name,
      'note': visit.note,
      'photo_path': visit.photoPath,
      'created_at': visit.createdAt.microsecondsSinceEpoch,
      'updated_at': visit.updatedAt.microsecondsSinceEpoch,
      'sync_status': visit.syncStatus.name,
      'retry_count': visit.retryCount,
      'last_sync_attempt': visit.lastSyncAttempt?.microsecondsSinceEpoch,
      'next_retry_at': visit.nextRetryAt?.microsecondsSinceEpoch,
      'synced_at': visit.syncedAt?.microsecondsSinceEpoch,
      'last_error': visit.lastError,
    });
    _notify();
  }

  @override
  Future<VisitDay> forDay(DateTime localDay) async {
    final day = localDay.toLocal();
    final start = DateTime(day.year, day.month, day.day);
    // Local calendar arithmetic also handles 23- and 25-hour days.
    final end = DateTime(day.year, day.month, day.day + 1);
    final db = await _database.openVisits();
    final rows = await db.query(
      'visits',
      where: 'created_at >= ? AND created_at < ?',
      whereArgs: [start.microsecondsSinceEpoch, end.microsecondsSinceEpoch],
      orderBy: 'created_at DESC, id DESC',
    );
    return VisitDay(rows.map(_fromRow).toList());
  }

  @override
  Future<Visit?> find(String id) async {
    final db = await _database.openVisits();
    final rows = await db.query('visits', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _fromRow(rows.single);
  }

  @override
  Future<List<Visit>> unsynced() async {
    final db = await _database.openVisits();
    final rows = await db.query(
      'visits',
      where: "sync_status != 'synced'",
      orderBy: 'created_at, id',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<Visit>> readyToSync(
    DateTime now, {
    bool retryAll = false,
    Set<String> retryIds = const {},
  }) async {
    final db = await _database.openVisits();
    final whereArgs = <Object>[now.microsecondsSinceEpoch];
    var requested = '';
    if (retryAll) {
      requested = " OR sync_status = 'failed'";
    } else if (retryIds.isNotEmpty) {
      final placeholders = List.filled(retryIds.length, '?').join(', ');
      requested = " OR (sync_status = 'failed' AND id IN ($placeholders))";
      whereArgs.addAll(retryIds);
    }
    final rows = await db.query(
      'visits',
      where:
          "sync_status = 'pending' OR (sync_status = 'failed' "
          'AND (next_retry_at IS NULL OR next_retry_at <= ?))$requested',
      whereArgs: whereArgs,
      orderBy: 'created_at, id',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<DateTime?> nextRetryTime() async {
    final db = await _database.openVisits();
    final rows = await db.rawQuery(
      "SELECT MIN(next_retry_at) AS due FROM visits WHERE sync_status = 'failed'",
    );
    return _time(rows.single['due']);
  }

  @override
  Future<int> recoverInterrupted(DateTime now) => _update({
    'sync_status': SyncStatus.pending.name,
    'updated_at': now.microsecondsSinceEpoch,
    'next_retry_at': null,
    'last_error': null,
  }, where: "sync_status = 'syncing'");

  @override
  Future<bool> markSyncing(String id, DateTime now) async {
    final changed = await _update(
      {
        'sync_status': SyncStatus.syncing.name,
        'updated_at': now.microsecondsSinceEpoch,
        'last_sync_attempt': now.microsecondsSinceEpoch,
        'next_retry_at': null,
        'last_error': null,
      },
      where: 'id = ? AND $_waiting',
      args: [id],
    );
    return changed == 1;
  }

  @override
  Future<void> markSynced(String id, DateTime acceptedAt, DateTime now) async {
    await _update(
      {
        'sync_status': SyncStatus.synced.name,
        'updated_at': now.microsecondsSinceEpoch,
        'synced_at': acceptedAt.microsecondsSinceEpoch,
        'next_retry_at': null,
        'last_error': null,
      },
      where: "id = ? AND sync_status = 'syncing'",
      args: [id],
    );
  }

  @override
  Future<void> markFailed(
    String id, {
    required int retryCount,
    required String error,
    required DateTime nextRetry,
    required DateTime now,
  }) async {
    await _update(
      {
        'sync_status': SyncStatus.failed.name,
        'updated_at': now.microsecondsSinceEpoch,
        'retry_count': retryCount,
        'last_error': error,
        'next_retry_at': nextRetry.microsecondsSinceEpoch,
      },
      where: "id = ? AND sync_status = 'syncing'",
      args: [id],
    );
  }

  Future<int> _update(
    Map<String, Object?> values, {
    required String where,
    List<Object>? args,
  }) async {
    final db = await _database.openVisits();
    final count = await db.update(
      'visits',
      values,
      where: where,
      whereArgs: args,
    );
    if (count > 0) _notify();
    return count;
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  static DateTime? _time(Object? value) => value == null
      ? null
      : DateTime.fromMicrosecondsSinceEpoch(value as int, isUtc: true);

  static Visit _fromRow(Map<String, Object?> row) {
    return Visit(
      id: row['id'] as String,
      shopName: row['shop_name'] as String,
      outcome: VisitOutcome.values.byName(row['outcome'] as String),
      note: row['note'] as String,
      photoPath: row['photo_path'] as String?,
      createdAt: _time(row['created_at'])!,
      updatedAt: _time(row['updated_at'])!,
      syncStatus: SyncStatus.values.byName(row['sync_status'] as String),
      retryCount: row['retry_count'] as int,
      lastSyncAttempt: _time(row['last_sync_attempt']),
      nextRetryAt: _time(row['next_retry_at']),
      syncedAt: _time(row['synced_at']),
      lastError: row['last_error'] as String?,
    );
  }
}
