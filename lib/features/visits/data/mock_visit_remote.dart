import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/connectivity_service.dart';
import '../domain/visit.dart';
import '../domain/visit_remote.dart';

class MockVisitRemote implements VisitRemote {
  MockVisitRemote(
    this._database,
    this._network, {
    DateTime Function()? now,
    this.latency = const Duration(milliseconds: 750),
  }) : _now = now ?? DateTime.now;

  final AppDatabase _database;
  final NetworkAvailability _network;
  final DateTime Function() _now;
  final Duration latency;
  bool _failNext = false;

  void failNextRequest() => _failNext = true;

  void restoreSuccess() => _failNext = false;

  @override
  Future<DateTime> upload(Visit visit) async {
    _requireConnection();
    final fail = _failNext;
    _failNext = false;
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    _requireConnection();
    if (fail) throw const SyncFailure('Temporary mock server error.');

    final db = await _database.openReceipts();
    final acceptedAt = await db.transaction((txn) async {
      await txn.insert('receipts', {
        'visit_id': visit.id,
        'accepted_at': _now().microsecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final rows = await txn.query(
        'receipts',
        columns: ['accepted_at'],
        where: 'visit_id = ?',
        whereArgs: [visit.id],
      );
      return rows.single['accepted_at'] as int;
    });
    return DateTime.fromMicrosecondsSinceEpoch(acceptedAt, isUtc: true);
  }

  void _requireConnection() {
    if (_network.online == false) {
      throw const SyncFailure('Connection unavailable.');
    }
  }
}
