import 'package:field_sync/features/visits/domain/visit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_storage.dart';

void main() {
  late TestStorage storage;
  setUp(() async => storage = await TestStorage.create());
  tearDown(() => storage.dispose());

  test(
    'local day uses inclusive midnight and an exclusive next midnight',
    () async {
      final midnight = DateTime(2026, 3, 8);
      final tomorrow = DateTime(2026, 3, 9);
      await storage.repository.insert(
        testVisit(
          'previous',
          midnight.subtract(const Duration(microseconds: 1)),
        ),
      );
      await storage.repository.insert(testVisit('first', midnight));
      await storage.repository.insert(
        testVisit(
          'last',
          tomorrow.subtract(const Duration(microseconds: 1)),
          status: SyncStatus.synced,
        ),
      );
      await storage.repository.insert(testVisit('next', tomorrow));

      final day = await storage.repository.forDay(midnight);
      expect(day.visits.map((visit) => visit.id), ['last', 'first']);
      expect(day.total, 2);
      expect(day.synced, 1);
      expect(day.unsynced, 1);
      expect(day.visits.first.createdAt.isUtc, isTrue);
      expect(day.visits.first.createdAt.toLocal().day, 8);
      expect((await storage.repository.unsynced()).map((visit) => visit.id), [
        'previous',
        'first',
        'next',
      ]);
    },
  );

  test(
    'full visit and retry deadline survive closing and reopening SQLite',
    () async {
      final start = DateTime.utc(2026, 3, 8, 14);
      final attempt = start.add(const Duration(seconds: 1));
      final retry = start.add(const Duration(seconds: 3));
      final visit = testVisit(
        'saved',
        start,
      ).copyWith(photoPath: () => 'shop-photos/saved');
      await storage.repository.insert(visit);
      expect(await storage.repository.markSyncing(visit.id, attempt), isTrue);
      await storage.repository.markFailed(
        visit.id,
        retryCount: 1,
        error: 'Temporary server error',
        nextRetry: retry,
        now: attempt,
      );
      await storage.reopenVisits();

      final restored = (await storage.repository.find(visit.id))!;
      expect(restored.shopName, visit.shopName);
      expect(restored.note, visit.note);
      expect(restored.outcome, visit.outcome);
      expect(restored.photoPath, visit.photoPath);
      expect(restored.createdAt, start);
      expect(restored.syncStatus, SyncStatus.failed);
      expect(restored.retryCount, 1);
      expect(restored.lastSyncAttempt, attempt);
      expect(restored.nextRetryAt, retry);
      expect(restored.lastError, 'Temporary server error');
      expect(await storage.repository.readyToSync(attempt), isEmpty);
      expect(await storage.repository.nextRetryTime(), retry);
      expect((await storage.repository.readyToSync(retry)).single.id, visit.id);
    },
  );

  test(
    'duplicate local UUID is rejected and the first record is preserved',
    () async {
      final visit = testVisit('original', DateTime.utc(2026, 3, 8));
      await storage.repository.insert(visit);
      await expectLater(
        storage.repository.insert(visit.copyWith(shopName: 'Replacement')),
        throwsException,
      );
      expect(
        (await storage.repository.find(visit.id))!.shopName,
        visit.shopName,
      );
    },
  );
}
