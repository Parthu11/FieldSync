import 'dart:async';

import 'package:field_sync/core/network/connectivity_service.dart';
import 'package:field_sync/core/sync/sync_service.dart';
import 'package:field_sync/features/visits/data/mock_visit_remote.dart';
import 'package:field_sync/features/visits/domain/visit.dart';
import 'package:field_sync/features/visits/domain/visit_remote.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_storage.dart';

void main() {
  late TestStorage storage;
  late TestNetwork network;
  late TestClock clock;
  late SyncService service;

  SyncService createService(VisitRemote remote, {Duration? timeout}) {
    service = SyncService(
      repository: storage.repository,
      remote: remote,
      network: network,
      now: () => clock.now,
      createTimer: clock.createTimer,
      requestTimeout: timeout ?? const Duration(seconds: 8),
    );
    addTearDown(service.dispose);
    return service;
  }

  MockVisitRemote mockRemote({Duration latency = Duration.zero}) {
    return MockVisitRemote(
      storage.database,
      network,
      latency: latency,
      now: () => clock.now,
    );
  }

  setUp(() async {
    storage = await TestStorage.create();
    network = TestNetwork();
    clock = TestClock();
    addTearDown(storage.dispose);
    addTearDown(network.dispose);
  });

  test('temporary failures preserve the full local visit', () async {
    final visit = testVisit('shop', clock.now);
    final remote = mockRemote()..failNextRequest();
    await storage.repository.insert(visit);

    await createService(remote).requestSync();

    final saved = (await storage.repository.find(visit.id))!;
    expect(saved.syncStatus, SyncStatus.failed);
    expect(saved.shopName, visit.shopName);
    expect(saved.outcome, visit.outcome);
    expect(saved.note, visit.note);
    expect(saved.syncedAt, isNull);
    expect(saved.retryCount, 1);
    expect(saved.lastError, 'Temporary mock server error.');
    expect(saved.lastSyncAttempt, clock.now);
    expect(saved.nextRetryAt, clock.now.add(const Duration(seconds: 2)));
    expect(clock.timer!.delay, const Duration(seconds: 2));
  });

  test(
    'a scheduled retry succeeds and clears current failure metadata',
    () async {
      await storage.repository.insert(testVisit('shop', clock.now));
      await createService(mockRemote()..failNextRequest()).requestSync();
      final initialAttempt = clock.now;
      final retryTimer = clock.timer!;
      expect(retryTimer.isActive, isTrue);

      clock.fire();
      await service.requestSync();

      final saved = (await storage.repository.find('shop'))!;
      expect(saved.syncStatus, SyncStatus.synced);
      expect(saved.retryCount, 1);
      expect(saved.nextRetryAt, isNull);
      expect(saved.lastError, isNull);
      expect(
        saved.lastSyncAttempt,
        initialAttempt.add(const Duration(seconds: 2)),
      );
      expect(saved.syncedAt, clock.now);
      expect(clock.timer!.isActive, isFalse);
    },
  );

  test(
    'manual retry bypasses backoff and can target one failed visit',
    () async {
      await storage.repository.insert(testVisit('a', clock.now));
      await storage.repository.insert(testVisit('b', clock.now));
      var calls = 0;
      final remote = TestRemote((visit) async {
        if (++calls <= 2) throw const SyncFailure('Unavailable.');
        return clock.now;
      });
      await createService(remote).requestSync();
      await service.requestSync(force: true, visitId: 'b');

      expect(
        (await storage.repository.find('a'))!.syncStatus,
        SyncStatus.failed,
      );
      expect(
        (await storage.repository.find('b'))!.syncStatus,
        SyncStatus.synced,
      );
      expect(calls, 3);
      await service.requestSync(force: true);
      expect((await storage.repository.unsynced()), isEmpty);
    },
  );

  test(
    'reconnection automatically processes multiple visits across days',
    () async {
      network.setOnline(false);
      await storage.repository.insert(
        testVisit('older', clock.now.subtract(const Duration(days: 2))),
      );
      await storage.repository.insert(testVisit('today', clock.now));
      final uploaded = <String>[];
      final secondRequest = Completer<void>();
      await createService(
        TestRemote((visit) async {
          uploaded.add(visit.id);
          if (uploaded.length == 2) secondRequest.complete();
          return clock.now;
        }),
      ).requestSync();
      expect(uploaded, isEmpty);
      expect(
        (await storage.repository.unsynced()).every(
          (visit) => visit.syncStatus == SyncStatus.pending,
        ),
        isTrue,
      );

      network.setOnline(true);
      await secondRequest.future.timeout(const Duration(seconds: 3));
      await service.requestSync();
      expect(uploaded, ['older', 'today']);
      expect(await storage.repository.unsynced(), isEmpty);
    },
  );

  test('triggers arriving during an upload are served by one worker', () async {
    final inFlight = Completer<DateTime>();
    final started = Completer<void>();
    final uploaded = <String>[];
    await storage.repository.insert(testVisit('first', clock.now));
    createService(
      TestRemote((visit) {
        uploaded.add(visit.id);
        if (visit.id == 'first') {
          started.complete();
          return inFlight.future;
        }
        return Future.value(clock.now);
      }),
    );
    final firstRequest = service.requestSync();
    await started.future;
    await storage.repository.insert(testVisit('second', clock.now));
    final requests = List.generate(8, (_) => service.requestSync(force: true));
    expect(
      requests.every((request) => identical(request, firstRequest)),
      isTrue,
    );
    expect(uploaded, ['first']);

    inFlight.complete(clock.now);
    await Future.wait(requests);
    expect(uploaded, ['first', 'second']);
    expect(await storage.repository.unsynced(), isEmpty);
  });

  test(
    'one server failure does not block the remaining eligible queue',
    () async {
      await storage.repository.insert(testVisit('a', clock.now));
      await storage.repository.insert(testVisit('b', clock.now));
      await createService(mockRemote()..failNextRequest()).requestSync();

      expect(
        (await storage.repository.find('a'))!.syncStatus,
        SyncStatus.failed,
      );
      expect(
        (await storage.repository.find('b'))!.syncStatus,
        SyncStatus.synced,
      );
    },
  );

  test(
    'startup recovers an interrupted upload with one durable receipt',
    () async {
      final visit = testVisit('interrupted', clock.now);
      await storage.repository.insert(visit);
      await storage.repository.markSyncing(visit.id, clock.now);
      final originalReceipt = await mockRemote().upload(visit);
      await (await storage.database.openReceipts()).close();
      await storage.reopenVisits();
      clock.now = clock.now.add(const Duration(hours: 1));

      await createService(mockRemote()).requestSync();

      final saved = (await storage.repository.find(visit.id))!;
      expect(saved.syncStatus, SyncStatus.synced);
      expect(saved.syncedAt, originalReceipt);
      expect(saved.lastSyncAttempt, clock.now);
      final receipts = await (await storage.database.openReceipts()).query(
        'receipts',
      );
      expect(receipts, hasLength(1));
      expect(receipts.single['visit_id'], visit.id);
    },
  );

  test(
    'startup honors the stored deadline and resume processes overdue work',
    () async {
      final visit = testVisit('due', clock.now);
      await storage.repository.insert(visit);
      await storage.repository.markSyncing(visit.id, clock.now);
      final due = clock.now.add(const Duration(seconds: 8));
      await storage.repository.markFailed(
        visit.id,
        retryCount: 3,
        error: 'Unavailable.',
        nextRetry: due,
        now: clock.now,
      );
      await storage.reopenVisits();
      await createService(mockRemote()).requestSync();
      expect(clock.timer!.delay, const Duration(seconds: 8));
      expect(
        (await storage.repository.find(visit.id))!.syncStatus,
        SyncStatus.failed,
      );

      service.setForeground(false);
      expect(clock.timer!.isActive, isFalse);
      clock.now = due;
      service.setForeground(true);
      await service.requestSync();

      expect(
        (await storage.repository.find(visit.id))!.syncStatus,
        SyncStatus.synced,
      );
    },
  );

  test(
    'timed-out requests retain the visit and set a retry deadline',
    () async {
      await storage.repository.insert(testVisit('slow', clock.now));
      final response = Completer<DateTime>();
      await createService(
        TestRemote((_) => response.future),
        timeout: Duration.zero,
      ).requestSync();

      final saved = (await storage.repository.find('slow'))!;
      expect(saved.syncStatus, SyncStatus.failed);
      expect(saved.lastError, 'Sync request timed out.');
      expect(saved.retryCount, 1);
      expect(saved.nextRetryAt, clock.now.add(const Duration(seconds: 2)));
      response.complete(clock.now);
    },
  );

  test('mock detects connection loss during an active request', () async {
    final remote = mockRemote(latency: const Duration(milliseconds: 1));
    final upload = remote.upload(testVisit('in-flight', clock.now));
    network.setOnline(false);
    await expectLater(
      upload,
      throwsA(
        isA<SyncFailure>().having(
          (error) => error.message,
          'message',
          'Connection unavailable.',
        ),
      ),
    );
    expect(
      await (await storage.database.openReceipts()).query('receipts'),
      isEmpty,
    );
  });

  test('retry delay doubles up to the 30 second cap', () {
    expect(
      [
        for (final count in [1, 2, 3, 4, 5, 6, 1000])
          SyncService.retryDelay(count).inSeconds,
      ],
      [2, 4, 8, 16, 30, 30, 30],
    );
  });
}

class TestRemote implements VisitRemote {
  TestRemote(this.callback);

  final Future<DateTime> Function(Visit) callback;

  @override
  Future<DateTime> upload(Visit visit) => callback(visit);
}

class TestNetwork implements NetworkAvailability {
  final _changes = StreamController<bool?>.broadcast(sync: true);

  bool _online = true;

  @override
  bool get online => _online;

  @override
  Stream<bool?> get availabilityChanges => _changes.stream;

  void setOnline(bool online) {
    _online = online;
    _changes.add(online);
  }

  Future<void> dispose() => _changes.close();
}

class TestClock {
  DateTime now = DateTime.utc(2026, 3, 8, 14);
  TestTimer? timer;

  Timer createTimer(Duration delay, void Function() callback) {
    return timer = TestTimer(delay, callback);
  }

  void fire() {
    final scheduled = timer!;
    assert(scheduled.isActive);
    now = now.add(scheduled.delay);
    scheduled.fire();
  }
}

class TestTimer implements Timer {
  TestTimer(this.delay, this._callback);

  final Duration delay;
  final void Function() _callback;

  @override
  bool isActive = true;

  @override
  int tick = 0;

  @override
  void cancel() => isActive = false;

  void fire() {
    isActive = false;
    tick++;
    _callback();
  }
}
