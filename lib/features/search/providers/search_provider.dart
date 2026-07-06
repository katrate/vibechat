import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../home/providers/home_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/models/user_model.dart';
import '../../../core/services/logger_service.dart';

/// State for the search / friend discovery screen.
class SearchState {
  const SearchState({
    this.query = '',
    this.results = const [],
    this.incomingRequests = const [],
    this.outgoingRequests = const [],
    this.isLoading = false,
  });

  final String query;
  final List<VibeUser> results;
  final List<VibeUser> incomingRequests;
  final List<VibeUser> outgoingRequests;
  final bool isLoading;

  SearchState copyWith({
    String? query,
    List<VibeUser>? results,
    List<VibeUser>? incomingRequests,
    List<VibeUser>? outgoingRequests,
    bool? isLoading,
  }) {
    return SearchState(
      query: query ?? this.query,
      results: results ?? this.results,
      incomingRequests: incomingRequests ?? this.incomingRequests,
      outgoingRequests: outgoingRequests ?? this.outgoingRequests,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// Notifier for the search screen — searches users and manages friend requests.
class SearchNotifier extends StateNotifier<SearchState> {
  SearchNotifier(this._ref) : super(const SearchState()) {
    _reloadOnAuth();
  }

  final Ref _ref;

  void _reloadOnAuth() {
    _ref.listen(currentUserProvider, (_, next) {
      if (next != null) {
        loadRequests();
      } else {
        state = const SearchState();
      }
    });
    loadRequests();
  }

  Future<void> loadRequests() async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;

    try {
      final incomingSnapshot = await Supabase.instance.client
          .from(kTableFriends)
          .select()
          .eq('receiver_uid', currentUser.uid)
          .eq('status', 'PENDING');
          
      final outgoingSnapshot = await Supabase.instance.client
          .from(kTableFriends)
          .select()
          .eq('sender_uid', currentUser.uid)
          .eq('status', 'PENDING');

      final incomingUids = incomingSnapshot
          .map((r) => r['sender_uid'] as String).toSet();
      final outgoingUids = outgoingSnapshot
          .map((r) => r['receiver_uid'] as String).toSet();

      final allUids = [...incomingUids, ...outgoingUids];
      if (allUids.isEmpty) {
        state = state.copyWith(incomingRequests: [], outgoingRequests: []);
        return;
      }

      final users = await Supabase.instance.client
          .from(kTableUsers)
          .select()
          .inFilter('uid', allUids.toList());

      final incoming = users
          .map(VibeUser.fromSupabaseDto)
          .where((u) => incomingUids.contains(u.uid))
          .toList();
      final outgoing = users
          .map(VibeUser.fromSupabaseDto)
          .where((u) => outgoingUids.contains(u.uid))
          .toList();

      state = state.copyWith(
        incomingRequests: incoming,
        outgoingRequests: outgoing,
      );
    } catch (e) {
      LoggerService.e('SearchNotifier', 'loadRequests error', e);
    }
  }

  Future<void> searchPeople(String query) async {
    state = state.copyWith(query: query, isLoading: true);

    if (query.trim().isEmpty) {
      state = state.copyWith(results: [], isLoading: false);
      return;
    }

    // Ensure requests are loaded
    await loadRequests();

    final currentUser = _ref.read(currentUserProvider);
    final repo = _ref.read(friendRepositoryProvider);
    final results = await repo.searchUsers(query, currentUser?.uid);

    // Enrich results with friend status from loaded request data
    final enriched = _enrichFromState(results);
    state = state.copyWith(results: enriched, isLoading: false);
  }

  /// Enrich search results using already-loaded incoming/outgoing request data.
  List<VibeUser> _enrichFromState(List<VibeUser> users) {
    final incomingUids = state.incomingRequests.map((r) => r.uid).toSet();
    final outgoingUids = state.outgoingRequests.map((r) => r.uid).toSet();
    final contacts = _ref.read(contactsProvider).valueOrNull ?? [];
    final contactUids = contacts.map((c) => c.uid).toSet();

    return users.map((u) {
      if (contactUids.contains(u.uid)) {
        return u.copyWith(friendStatus: 'ACCEPTED');
      }
      if (incomingUids.contains(u.uid)) {
        return u.copyWith(friendStatus: 'RECEIVED');
      }
      if (outgoingUids.contains(u.uid)) {
        return u.copyWith(friendStatus: 'SENT');
      }
      return u;
    }).toList();
  }

  Future<void> sendFriendRequest(VibeUser target) async {
    final currentUser = _ref.read(currentUserProvider);
    final repo = _ref.read(friendRepositoryProvider);
    await repo.sendFriendRequest(target, currentUser?.uid);

    final updated = state.results.map((u) {
      return u.uid == target.uid ? u.copyWith(friendStatus: 'SENT') : u;
    }).toList();
    state = state.copyWith(results: updated);
    await loadRequests();
    _ref.invalidate(contactsProvider);
  }

  Future<void> acceptFriendRequest(VibeUser target) async {
    final currentUser = _ref.read(currentUserProvider);
    final repo = _ref.read(friendRepositoryProvider);
    await repo.acceptFriendRequest(target, currentUser?.uid);
    await loadRequests();
    _ref.invalidate(contactsProvider);
    _ref.invalidate(incomingRequestsProvider);
  }

  Future<void> rejectFriendRequest(VibeUser target) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final repo = _ref.read(friendRepositoryProvider);
    final ok = await repo.rejectFriendRequest(target, currentUser.uid);
    if (!ok) {
      LoggerService.e('SearchNotifier', 'rejectFriendRequest failed for ${target.uid}');
    }
    await loadRequests();
    _ref.invalidate(incomingRequestsProvider);
  }

  Future<void> cancelFriendRequest(VibeUser target) async {
    final currentUser = _ref.read(currentUserProvider);
    if (currentUser == null) return;
    final repo = _ref.read(friendRepositoryProvider);
    final ok = await repo.cancelFriendRequest(target, currentUser.uid);
    if (!ok) {
      LoggerService.e('SearchNotifier', 'cancelFriendRequest failed for ${target.uid}');
    }
    final updated = state.results.map((u) {
      return u.uid == target.uid ? u.copyWith(friendStatus: 'NONE') : u;
    }).toList();
    state = state.copyWith(results: updated);
    await loadRequests();
    _ref.invalidate(contactsProvider);
  }
}

final searchProvider = StateNotifierProvider<SearchNotifier, SearchState>(
  (ref) => SearchNotifier(ref),
);
