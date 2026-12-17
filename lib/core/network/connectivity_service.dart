import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

enum NetworkMode { device, online, offline }

class NetworkState {
  const NetworkState(this.mode, this.deviceOnline);

  final NetworkMode mode;
  final bool? deviceOnline;

  bool? get online => switch (mode) {
    NetworkMode.device => deviceOnline,
    NetworkMode.online => true,
    NetworkMode.offline => false,
  };
}

abstract interface class NetworkAvailability {
  bool? get online;
  Stream<bool?> get availabilityChanges;
}

class ConnectivityService implements NetworkAvailability {
  ConnectivityService(this._device) {
    _subscription = _device.onConnectivityChanged.listen(
      (results) {
        _revision++;
        _updateDevice(_hasConnection(results));
      },
      onError: (Object error, StackTrace stackTrace) {
        _revision++;
        _updateDevice(null);
      },
    );
  }

  final Connectivity _device;
  final _changes = StreamController<NetworkState>.broadcast();
  late final StreamSubscription<List<ConnectivityResult>> _subscription;

  NetworkState _state = const NetworkState(NetworkMode.device, null);
  int _revision = 0;

  NetworkState get state => _state;

  @override
  bool? get online => _state.online;

  @override
  Stream<bool?> get availabilityChanges =>
      _changes.stream.map((state) => state.online).distinct();

  Stream<NetworkState> get states => Stream.multi((listener) {
    final subscription = _changes.stream.listen(listener.add);
    listener.add(_state);
    listener.onCancel = subscription.cancel;
  });

  void setMode(NetworkMode mode) =>
      _publish(NetworkState(mode, _state.deviceOnline));

  Future<void> refresh() async {
    final revision = ++_revision;
    bool? available;
    try {
      final results = await _device.checkConnectivity().timeout(
        const Duration(seconds: 2),
      );
      available = _hasConnection(results);
    } catch (_) {
      // An unknown hint still lets the sync request determine availability.
    }
    if (revision == _revision) _updateDevice(available);
  }

  void _updateDevice(bool? online) =>
      _publish(NetworkState(_state.mode, online));

  void _publish(NetworkState state) {
    if (_changes.isClosed ||
        (state.mode == _state.mode &&
            state.deviceOnline == _state.deviceOnline)) {
      return;
    }
    _state = state;
    _changes.add(state);
  }

  static bool _hasConnection(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  Future<void> dispose() async {
    await _subscription.cancel();
    await _changes.close();
  }
}
