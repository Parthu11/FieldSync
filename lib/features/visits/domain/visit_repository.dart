import 'visit.dart';

abstract interface class VisitRepository {
  Stream<void> get changes;

  Future<void> insert(Visit visit);
  Future<VisitDay> forDay(DateTime localDay);
  Future<Visit?> find(String id);
  Future<List<Visit>> unsynced();
  Future<List<Visit>> readyToSync(
    DateTime now, {
    bool retryAll = false,
    Set<String> retryIds = const {},
  });
  Future<DateTime?> nextRetryTime();
  Future<int> recoverInterrupted(DateTime now);
  Future<bool> markSyncing(String id, DateTime now);
  Future<void> markSynced(String id, DateTime acceptedAt, DateTime now);
  Future<void> markFailed(
    String id, {
    required int retryCount,
    required String error,
    required DateTime nextRetry,
    required DateTime now,
  });
}
