import 'dart:async';

import '../../features/visits/domain/visit.dart';
import '../../features/visits/domain/visit_remote.dart';
import '../../features/visits/domain/visit_repository.dart';
import '../network/connectivity_service.dart';

class SyncService {
  SyncService({
    required this._repository,
    required this._remote,
    required this._network,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? createTimer,
    this.requestTimeout = const Duration(seconds: 8),
  }) : _now = now ?? DateTime.now,
       _createTimer = createTimer ?? Timer.new {
    _connection = _network.availabilityChanges.listen((online) {
      if (online == false) {
        if (!_storageIssue) _cancelRetry();
      } else {
        unawaited(requestSync());
      }
    });
  }

  final VisitRepository _repository;
  final VisitRemote _remote;
  final NetworkAvailability _network;
  final DateTime Function() _now;
  final Timer Function(Duration, void Function()) _createTimer;
  final Duration requestTimeout;

  late final StreamSubscription<bool?> _connection;
  final _storageChanges = StreamController<bool>.broadcast();
  final _retryIds = <String>{};
  Completer<void>? _worker;
  Timer? _retryTimer;
  bool _queued = false;
  bool _retryAll = false;
  bool _needsRecovery = true;
  bool _storageIssue = false;
  bool _foreground = true;
  bool _disposed = false;

  bool get _canUpload => !_disposed && _foreground && _network.online != false;

  Stream<bool> get storageIssues => Stream.multi((listener) {
    final subscription = _storageChanges.stream.listen(listener.add);
    listener.add(_storageIssue);
    listener.onCancel = subscription.cancel;
  });

  static Duration retryDelay(int failures) => switch (failures) {
    <= 1 => const Duration(seconds: 2),
    2 => const Duration(seconds: 4),
    3 => const Duration(seconds: 8),
    4 => const Duration(seconds: 16),
    _ => const Duration(seconds: 30),
  };

  void setForeground(bool foreground) {
    if (_disposed) return;
    _foreground = foreground;
    if (foreground) {
      unawaited(requestSync());
    } else {
      _cancelRetry();
    }
  }

  Future<void> requestSync({bool force = false, String? visitId}) {
    if (_disposed) return Future<void>.value();
    _queued = true;
    if (force) {
      if (visitId == null) {
        _retryAll = true;
      } else {
        _retryIds.add(visitId);
      }
    }
    _cancelRetry();
    if (_worker case final running?) return running.future;

    final worker = _worker = Completer<void>();
    unawaited(_drain(worker));
    return worker.future;
  }

  Future<void> _drain(Completer<void> worker) async {
    try {
      while (_queued && !_disposed && _foreground) {
        _queued = false;
        final retryAll = _retryAll;
        final retryIds = Set<String>.of(_retryIds);
        _retryAll = false;
        _retryIds.clear();

        if (_needsRecovery) {
          await _repository.recoverInterrupted(_now().toUtc());
          _needsRecovery = false;
        }
        if (_canUpload) {
          final visits = await _repository.readyToSync(
            _now().toUtc(),
            retryAll: retryAll,
            retryIds: retryIds,
          );
          for (final visit in visits) {
            if (!_canUpload) break;
            await _upload(visit);
          }
        }

        if (_canUpload && !_queued) {
          final due = await _repository.nextRetryTime();
          if (_canUpload && !_queued && due != null) {
            _schedule(due.difference(_now()));
          }
        }
        _setStorageIssue(false);
      }
    } catch (_) {
      // A failed status write may leave a claimed row behind.
      _needsRecovery = true;
      _setStorageIssue(true);
      if (!_disposed && _foreground) _schedule(const Duration(seconds: 2));
    } finally {
      _worker = null;
      worker.complete();
    }
  }

  Future<void> _upload(Visit visit) async {
    if (!await _repository.markSyncing(visit.id, _now().toUtc())) return;
    if (_disposed) return;

    DateTime? acceptedAt;
    String? error;
    try {
      acceptedAt = await _remote.upload(visit).timeout(requestTimeout);
    } on TimeoutException {
      error = 'Sync request timed out.';
    } on SyncFailure catch (failure) {
      error = failure.message;
    } catch (_) {
      error = 'Sync request failed temporarily.';
    }

    if (_disposed) return;
    final now = _now().toUtc();
    if (acceptedAt != null) {
      await _repository.markSynced(visit.id, acceptedAt, now);
      return;
    }

    final failures = visit.retryCount + 1;
    await _repository.markFailed(
      visit.id,
      retryCount: failures,
      error: error!,
      nextRetry: now.add(retryDelay(failures)),
      now: now,
    );
  }

  void _setStorageIssue(bool issue) {
    if (_storageIssue == issue || _storageChanges.isClosed) return;
    _storageIssue = issue;
    _storageChanges.add(issue);
  }

  void _schedule(Duration delay) {
    _cancelRetry();
    _retryTimer = _createTimer(
      delay.isNegative ? Duration.zero : delay,
      () => unawaited(requestSync()),
    );
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> dispose() async {
    _disposed = true;
    _cancelRetry();
    await _connection.cancel();
    await _worker?.future;
    await _storageChanges.close();
  }
}
