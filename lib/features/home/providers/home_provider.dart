import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/models/contact_model.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/logger_service.dart';

final contactsProvider = FutureProvider<List<Contact>>((ref) async {
  ref.watch(currentUserProvider);
  final contacts = await _fetchContacts(ref);
  return contacts.isEmpty ? [Contact.placeholder] : contacts;
});

final incomingRequestsProvider = FutureProvider<List<VibeUser>>((ref) async {
  ref.watch(currentUserProvider);
  return _fetchIncomingRequests(ref);
});

Future<String?> _currentUserUid(Ref ref) async {
  final user = ref.read(currentUserProvider);
  return user?.uid;
}

Future<List<Contact>> _fetchContacts(Ref ref) async {
  final currentUser = await _currentUserUid(ref);
  if (currentUser == null) return [];

  final relations = await Supabase.instance.client
      .from(kTableFriends)
      .select()
      .or('sender_uid.eq.$currentUser,receiver_uid.eq.$currentUser')
      .eq('status', 'ACCEPTED');

  if (relations.isEmpty) return [];

  final uids = relations.map((r) {
    return r['sender_uid'] == currentUser
        ? r['receiver_uid'] as String
        : r['sender_uid'] as String;
  }).toList();

  final users = await Supabase.instance.client
      .from(kTableUsers)
      .select()
      .inFilter('uid', uids);

  // Get all messages to find last message timestamp
  final allMessages = await Supabase.instance.client
      .from(kTableMessages)
      .select('sender_uid, receiver_uid, created_at')
      .or('sender_uid.eq.$currentUser,receiver_uid.eq.$currentUser')
      .order('created_at', ascending: false);
      
  final lastMessageMap = <String, DateTime>{};
  for (final m in allMessages) {
    final otherUid = m['sender_uid'] == currentUser ? m['receiver_uid'] : m['sender_uid'];
    if (otherUid == null) continue;
    final otherUidStr = otherUid.toString();
    if (!lastMessageMap.containsKey(otherUidStr)) {
      if (m['created_at'] != null) {
        lastMessageMap[otherUidStr] = DateTime.parse(m['created_at'].toString());
      }
    }
  }
  
  final List<Map<String, dynamic>> mutableUsers = List.from(users);
  mutableUsers.sort((a, b) {
    final uidA = a['uid'] as String;
    final uidB = b['uid'] as String;
    final timeA = lastMessageMap[uidA] ?? DateTime.fromMillisecondsSinceEpoch(0);
    final timeB = lastMessageMap[uidB] ?? DateTime.fromMillisecondsSinceEpoch(0);
    return timeB.compareTo(timeA);
  });

  return mutableUsers.map((u) => Contact.fromUser(VibeUser.fromSupabaseDto(u))).toList();
}

Future<List<VibeUser>> _fetchIncomingRequests(Ref ref) async {
  final currentUser = await _currentUserUid(ref);
  if (currentUser == null) return [];

  final relations = await Supabase.instance.client
      .from(kTableFriends)
      .select()
      .eq('receiver_uid', currentUser)
      .eq('status', 'PENDING');

  if (relations.isEmpty) return [];

  final uids = relations.map((r) => r['sender_uid'] as String).toList();
  final users = await Supabase.instance.client
      .from(kTableUsers)
      .select()
      .inFilter('uid', uids);

  return users.map(VibeUser.fromSupabaseDto).toList();
}

class FriendRepository {
  FriendRepository();

  final _supabase = Supabase.instance.client;

  Future<List<Contact>> getFriends(Ref ref) async {
    final contacts = await _fetchContacts(ref);
    return contacts.isEmpty ? [Contact.placeholder] : contacts;
  }

  Future<List<VibeUser>> getIncomingRequests(Ref ref) async {
    return _fetchIncomingRequests(ref);
  }

  Future<List<VibeUser>> searchUsers(String query, String? myUid) async {
    if (query.trim().isEmpty) return [];
    try {
      final clean = query.trim();
      if (clean.length > 50) return [];

      final sanitized = clean.replaceAll(RegExp(r'[^a-zA-Z0-9_#*]'), '');
      if (sanitized.isEmpty) return [];

      final results = await _supabase
          .from(kTableUsers)
          .select()
          .or(sanitized.startsWith('#')
              ? 'tag.eq.${sanitized.replaceFirst('#', '')}'
              : 'username.ilike.*$sanitized*,tag.eq.$sanitized')
          .limit(20);

      return results
          .map(VibeUser.fromSupabaseDto)
          .where((u) => u.uid != myUid)
          .toList();
    } catch (e) {
      LoggerService.e('FriendRepository', 'Supabase search error', e);
      return [];
    }
  }

  Future<void> sendFriendRequest(VibeUser target, String? myUid) async {
    if (myUid != null) {
      await _supabase.from(kTableFriends).upsert({
        'sender_uid': myUid,
        'receiver_uid': target.uid,
        'status': 'PENDING',
      });
    }
  }

  Future<void> acceptFriendRequest(VibeUser target, String? myUid) async {
    if (myUid != null) {
      await _supabase
          .from(kTableFriends)
          .update({'status': 'ACCEPTED'})
          .eq('sender_uid', target.uid)
          .eq('receiver_uid', myUid);
    }
  }

  Future<bool> rejectFriendRequest(VibeUser target, String myUid) async {
    try {
      await _supabase
          .from(kTableFriends)
          .delete()
          .eq('sender_uid', target.uid)
          .eq('receiver_uid', myUid)
          .eq('status', 'PENDING');
          
      await _supabase
          .from(kTableFriends)
          .delete()
          .eq('sender_uid', myUid)
          .eq('receiver_uid', target.uid)
          .eq('status', 'PENDING');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> unfriend(VibeUser target, String? myUid) async {
    if (myUid != null) {
      await _supabase
          .from(kTableFriends)
          .delete()
          .or('and(sender_uid.eq.$myUid,receiver_uid.eq.${target.uid}),and(sender_uid.eq.${target.uid},receiver_uid.eq.$myUid)');
    }
  }

  Future<bool> cancelFriendRequest(VibeUser target, String myUid) async {
    try {
      await _supabase
          .from(kTableFriends)
          .delete()
          .eq('sender_uid', myUid)
          .eq('receiver_uid', target.uid)
          .eq('status', 'PENDING');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> syncFriends(String myUid) async {
    try {
      await _supabase
          .from(kTableFriends)
          .select()
          .or('sender_uid.eq.$myUid,receiver_uid.eq.$myUid');
    } catch (e) {
      LoggerService.e('FriendRepository', 'syncFriends error', e);
    }
  }
}

final friendRepositoryProvider = Provider<FriendRepository>((ref) {
  return FriendRepository();
});
