enum VisitOutcome {
  orderCollected('Order Collected'),
  followUpRequired('Follow-up Required'),
  notInterested('Not Interested'),
  shopClosed('Shop Closed'),
  productDemonstration('Product Demonstration'),
  other('Other');

  const VisitOutcome(this.label);

  final String label;
}

enum SyncStatus {
  pending('Pending'),
  syncing('Syncing'),
  synced('Synced'),
  failed('Failed');

  const SyncStatus(this.label);

  final String label;
}

class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.photoPath,
    this.syncStatus = SyncStatus.pending,
    this.retryCount = 0,
    this.lastSyncAttempt,
    this.nextRetryAt,
    this.syncedAt,
    this.lastError,
  });

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String note;
  final String? photoPath;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;
  final int retryCount;
  final DateTime? lastSyncAttempt;
  final DateTime? nextRetryAt;
  final DateTime? syncedAt;
  final String? lastError;

  // Nullable fields take a setter so callers can explicitly clear them.
  Visit copyWith({
    String? shopName,
    VisitOutcome? outcome,
    String? note,
    String? Function()? photoPath,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
    int? retryCount,
    DateTime? Function()? lastSyncAttempt,
    DateTime? Function()? nextRetryAt,
    DateTime? Function()? syncedAt,
    String? Function()? lastError,
  }) {
    return Visit(
      id: id,
      shopName: shopName ?? this.shopName,
      outcome: outcome ?? this.outcome,
      note: note ?? this.note,
      photoPath: photoPath == null ? this.photoPath : photoPath(),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastSyncAttempt: lastSyncAttempt == null
          ? this.lastSyncAttempt
          : lastSyncAttempt(),
      nextRetryAt: nextRetryAt == null ? this.nextRetryAt : nextRetryAt(),
      syncedAt: syncedAt == null ? this.syncedAt : syncedAt(),
      lastError: lastError == null ? this.lastError : lastError(),
    );
  }
}

class VisitDay {
  VisitDay(List<Visit> visits)
    : visits = List.unmodifiable(visits),
      synced = visits
          .where((visit) => visit.syncStatus == SyncStatus.synced)
          .length;

  final List<Visit> visits;
  final int synced;

  int get total => visits.length;
  int get unsynced => total - synced;
}
