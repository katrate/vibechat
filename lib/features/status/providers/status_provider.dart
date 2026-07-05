import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../shared/models/status_model.dart';
import '../data/status_repository.dart';

final statusRepositoryProvider = Provider<StatusRepository>((ref) {
  return StatusRepository();
});

final friendStatusesProvider = FutureProvider<List<StatusModel>>((ref) async {
  final currentUser = ref.watch(currentUserProvider);
  if (currentUser == null) return [];
  final repo = ref.read(statusRepositoryProvider);
  return repo.getFriendStatuses(currentUser.uid);
});

final myStatusesProvider = FutureProvider<List<StatusModel>>((ref) async {
  final currentUser = ref.watch(currentUserProvider);
  if (currentUser == null) return [];
  final repo = ref.read(statusRepositoryProvider);
  return repo.getMyStatuses(currentUser.uid);
});

final hasActiveStatusProvider = Provider<bool>((ref) {
  final myStatuses = ref.watch(myStatusesProvider);
  return myStatuses.valueOrNull?.isNotEmpty ?? false;
});

final statusViewsProvider = FutureProvider.family<List<StatusView>, int>((ref, statusId) async {
  final repo = ref.read(statusRepositoryProvider);
  return repo.getStatusViews(statusId);
});

class StatusNotifier extends StateNotifier<AsyncValue<List<StatusModel>>> {
  StatusNotifier(this._ref) : super(const AsyncData([]));

  final Ref _ref;

  Future<bool> createStatus({
    required String mediaUrl,
    required String mediaType,
    String textOverlay = '',
    String textStyleJson = '{}',
    List<String> mentions = const [],
  }) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return false;

    final repo = _ref.read(statusRepositoryProvider);
    final result = await repo.createStatus(
      userId: currentUser.uid,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      textOverlay: textOverlay,
      textStyleJson: textStyleJson,
      mentions: mentions,
    );
    if (result == null) return false;

    _ref.invalidate(myStatusesProvider);
    _ref.invalidate(friendStatusesProvider);
    return true;
  }

  Future<void> deleteStatus(int statusId) async {
    final repo = _ref.read(statusRepositoryProvider);
    await repo.deleteStatus(statusId);
    _ref.invalidate(myStatusesProvider);
    _ref.invalidate(friendStatusesProvider);
  }
}

final statusProvider = StateNotifierProvider<StatusNotifier, AsyncValue<List<StatusModel>>>((ref) {
  return StatusNotifier(ref);
});
