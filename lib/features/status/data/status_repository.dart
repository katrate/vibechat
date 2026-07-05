import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/logger_service.dart';
import '../../../shared/models/status_model.dart';

class StatusRepository {
  StatusRepository();

  final _supabase = Supabase.instance.client;

  // Local cache of viewed status IDs — needed because the Supabase RLS policy
  // for vibe_status_views SELECT only allows viewing views for your own
  // statuses. For friend statuses, markAsViewed inserts successfully but
  // the subsequent read is blocked, so we track it here instead.
  static final Set<int> _locallyViewedIds = {};

  /// Mark statuses as viewed in the local cache immediately (no DB call).
  /// Used by the home screen to grey out the status ring right when the user
  /// taps it, before the viewer even opens.
  static void markStatusesViewedLocally(Set<int> statusIds) {
    _locallyViewedIds.addAll(statusIds);
  }

  Future<List<StatusModel>> getFriendStatuses(String myUid) async {
    try {
      final friendIds = await _supabase
          .from(kTableFriends)
          .select()
          .or('sender_uid.eq.$myUid,receiver_uid.eq.$myUid')
          .eq('status', 'ACCEPTED');

      final friendUids = friendIds.map((r) {
        return r['sender_uid'] == myUid
            ? r['receiver_uid'] as String
            : r['sender_uid'] as String;
      }).toList();

      if (friendUids.isEmpty) return [];

      final rows = await _supabase
          .from(kTableStatuses)
          .select()
          .inFilter('user_id', friendUids)
          .gte('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: false);

      if (rows.isEmpty) return [];

      final statusIds = rows.map((r) => (r['id'] as num).toInt()).toList();

      final allViews = await _supabase
          .from(kTableStatusViews)
          .select()
          .inFilter('status_id', statusIds);

      final viewedIds = allViews
          .where((v) => v['viewer_id'] == myUid)
          .map((v) => (v['status_id'] as num).toInt())
          .toSet();

      final countMap = <int, int>{};
      for (final v in allViews) {
        final sid = (v['status_id'] as num).toInt();
        countMap[sid] = (countMap[sid] ?? 0) + 1;
      }

      return rows.map((r) {
        final id = (r['id'] as num).toInt();
        // Also check local cache since RLS blocks reading views for friend statuses
        final isViewedFromDb = viewedIds.contains(id);
        final isViewedLocally = _locallyViewedIds.contains(id);
        return StatusModel.fromSupabaseDto(r).copyWith(
          viewed: isViewedFromDb || isViewedLocally,
          viewCount: countMap[id] ?? 0,
        );
      }).toList();
    } catch (e) {
      LoggerService.e('StatusRepository', 'getFriendStatuses error', e);
      return [];
    }
  }

  Future<List<StatusModel>> getMyStatuses(String myUid) async {
    try {
      final rows = await _supabase
          .from(kTableStatuses)
          .select()
          .eq('user_id', myUid)
          .gte('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: false);

      if (rows.isEmpty) return [];

      // Manually count views like getFriendStatuses does, avoids fragile
      // PostgREST subquery that can silently fail without error.
      final statusIds = rows.map((r) => (r['id'] as num).toInt()).toList();
      final allViews = await _supabase
          .from(kTableStatusViews)
          .select()
          .inFilter('status_id', statusIds);

      final countMap = <int, int>{};
      for (final v in allViews) {
        final sid = (v['status_id'] as num).toInt();
        countMap[sid] = (countMap[sid] ?? 0) + 1;
      }

      return rows.map((r) {
        final id = (r['id'] as num).toInt();
        return StatusModel.fromSupabaseDto(r).copyWith(
          viewCount: countMap[id] ?? 0,
        );
      }).toList();
    } catch (e) {
      LoggerService.e('StatusRepository', 'getMyStatuses error', e);
      return [];
    }
  }

  Future<StatusModel?> createStatus({
    required String userId,
    required String mediaUrl,
    required String mediaType,
    String textOverlay = '',
    String textStyleJson = '{}',
    List<String> mentions = const [],
  }) async {
    try {
      final expiresAt = DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String();
      final res = await _supabase.from(kTableStatuses).insert({
        'user_id': userId,
        'media_url': mediaUrl,
        'media_type': mediaType,
        'text_overlay': textOverlay,
        'text_style_json': textStyleJson,
        'mentions': mentions,
        'expires_at': expiresAt,
      }).select();

      if (res.isNotEmpty) {
        return StatusModel.fromSupabaseDto(res.first);
      }
      return null;
    } catch (e) {
      LoggerService.e('StatusRepository', 'createStatus error', e);
      return null;
    }
  }

  Future<void> markAsViewed(int statusId, String viewerId) async {
    try {
      await _supabase.from(kTableStatusViews).insert({
        'status_id': statusId,
        'viewer_id': viewerId,
      });
      _locallyViewedIds.add(statusId);
    } catch (e) {
      LoggerService.e('StatusRepository', 'markAsViewed error', e);
    }
  }

  Future<List<StatusView>> getStatusViews(int statusId) async {
    try {
      final rows = await _supabase
          .from(kTableStatusViews)
          .select('''
            *,
            viewer:viewer_id(username, avatar)
          ''')
          .eq('status_id', statusId)
          .order('viewed_at', ascending: false);

      return rows.map((r) {
        final viewer = r['viewer'] as Map<String, dynamic>?;
        return StatusView.fromSupabaseDto({
          ...r,
          'username': viewer?['username'] ?? '',
          'avatar': viewer?['avatar'] ?? '👤',
        });
      }).toList();
    } catch (e) {
      LoggerService.e('StatusRepository', 'getStatusViews error', e);
      return [];
    }
  }

  Future<void> deleteStatus(int statusId) async {
    try {
      await _supabase.from(kTableStatuses).delete().eq('id', statusId);
    } catch (e) {
      LoggerService.e('StatusRepository', 'deleteStatus error', e);
    }
  }
}
