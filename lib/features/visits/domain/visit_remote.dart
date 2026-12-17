import 'visit.dart';

abstract interface class VisitRemote {
  /// Uses the visit UUID as the request's idempotency key.
  Future<DateTime> upload(Visit visit);
}

class SyncFailure implements Exception {
  const SyncFailure(this.message);

  final String message;
}
