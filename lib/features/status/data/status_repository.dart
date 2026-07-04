import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/logger_service.dart';
import '../../../shared/models/status_model.dart';

class StatusRepository {
  StatusRepository();

  final _supabase = Supabase.instance.client;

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
        return StatusModel.fromSupabaseDto(r).copyWith(
          viewed: viewedIds.contains(id),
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
          .select('''
            *,
            view_count: vibe_status_views(count)
          ''')
          .eq('user_id', myUid)
          .gte('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: false);

      return rows.map((r) => StatusModel.fromSupabaseDto(r).copyWith(
        viewCount: (r['view_count'] as Map?)?.values.first ?? 0,
      )).toList();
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
      final res = await _supabase.from(kTableStatuses).insert({
        'user_id': userId,
        'media_url': mediaUrl,
        'media_type': mediaType,
        'text_overlay': textOverlay,
        'text_style_json': textStyleJson,
        'mentions': mentions,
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
