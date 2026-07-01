import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/home/providers/home_provider.dart';
import '../../core/services/logger_service.dart';

final syncProvider = Provider<SyncService>((ref) {
  final service = SyncService(ref);
  ref.onDispose(service.stop);
  return service;
});

class SyncService {
  SyncService(this._ref);

  final Ref _ref;
  Timer? _timer;
  bool _isSyncing = false;

  void start() {
    if (_timer != null && _timer!.isActive) return;
    LoggerService.i('SyncService', 'Background sync started (2s interval)');
    _timer = Timer.periodic(
      const Duration(milliseconds: 2000),
      (_) => _syncCycle(),
    );
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    LoggerService.i('SyncService', 'Background sync stopped');
  }

  Future<void> _syncCycle() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final currentUser = _ref.read(currentUserProvider);
      if (currentUser == null) return;

      _ref.invalidate(contactsProvider);
      _ref.invalidate(incomingRequestsProvider);
    } catch (e) {
      LoggerService.e('SyncService', 'Sync cycle error', e);
    } finally {
      _isSyncing = false;
    }
  }
}

final syncWatcher = Provider<void>((ref) {
  final currentUser = ref.watch(currentUserProvider);
  final syncService = ref.watch(syncProvider);

  if (currentUser != null) {
    syncService.start();
  } else {
    syncService.stop();
  }
});
