import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../shared/models/message_model.dart';

/// Local message cache backed by SharedPreferences.
///
/// Key format: `msg_cache_{myUid}_{contactUid}`
/// Each value is a JSON-encoded list of message DTOs.
///
/// Only messages within the last 2 days are kept in persistent storage.
/// Older messages are evicted on save. The in-memory session cache
/// retains all messages loaded during the current session.
///
/// The cache is cleared entirely on logout via [clearAll].
class MessageCacheService {
  static const _prefix = 'msg_cache_';

  /// Messages older than this are evicted from persistent storage.
  static const _maxAge = Duration(days: 2);

  // ── Session cache (in-memory, survives navigation) ──────────────

  static final Map<String, List<VibeMessage>> _sessionCache = {};
  static final Map<String, int> _sessionLatestTs = {};

  /// Returns cached messages for [key] from the in-memory session cache,
  /// or null if not yet loaded this session.
  static List<VibeMessage>? loadSession(String key) => _sessionCache[key];

  /// Returns the latest timestamp for [key] from the in-memory cache.
  static int? getSessionLatestTs(String key) => _sessionLatestTs[key];

  /// Stores [messages] for [key] in the in-memory session cache.
  static void saveSession(String key, List<VibeMessage> messages) {
    _sessionCache[key] = List.from(messages);
    if (messages.isNotEmpty) {
      _sessionLatestTs[key] =
          messages.map((m) => m.timestamp).reduce((a, b) => a > b ? a : b);
    }
  }

  /// Updates (inserts or replaces) a single message in the session cache.
  static void updateSession(String key, VibeMessage message) {
    final existing = _sessionCache[key];
    if (existing == null) return;
    final updated = existing.map((m) => m.id == message.id ? message : m).toList();
    saveSession(key, updated);
  }

  /// Removes a single message from the session cache by [msgId].
  static void removeFromSession(String key, int msgId) {
    final existing = _sessionCache[key];
    if (existing == null) return;
    final updated = existing.where((m) => m.id != msgId).toList();
    saveSession(key, updated);
  }

  /// Removes an entire conversation from the session cache.
  static void removeSession(String key) {
    _sessionCache.remove(key);
    _sessionLatestTs.remove(key);
  }

  /// Deletes all in-memory session cache — called on logout.
  static void clearSessionCache() {
    _sessionCache.clear();
    _sessionLatestTs.clear();
  }

  /// Filters out messages older than [_maxAge].
  static List<VibeMessage> _withinAge(List<VibeMessage> msgs) {
    final cutoff = DateTime.now().subtract(_maxAge).millisecondsSinceEpoch;
    return msgs.where((m) => m.timestamp >= cutoff).toList();
  }

  // ── Read ──────────────────────────────────────────────────────────────────

  /// Returns all cached messages for a conversation, or [] if none.
  static Future<List<VibeMessage>> load(String myUid, String contactUid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _buildKey(myUid, contactUid);
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => VibeMessage.fromCacheDto(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Returns the timestamp (ms) of the newest cached message, or null.
  static Future<int?> latestTimestamp(String myUid, String contactUid) async {
    final msgs = await load(myUid, contactUid);
    if (msgs.isEmpty) return null;
    return msgs.map((m) => m.timestamp).reduce((a, b) => a > b ? a : b);
  }

  // ── Write ─────────────────────────────────────────────────────────────────

  /// Merges [newMessages] into the existing cache, deduplicates by id,
  /// sorts by timestamp, and persists.
  static Future<void> merge(
    String myUid,
    String contactUid,
    List<VibeMessage> newMessages,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _buildKey(myUid, contactUid);

    // Load existing
    final existing = await load(myUid, contactUid);

    // Merge: prefer new version of a message if id matches
    final Map<int, VibeMessage> byId = {for (final m in existing) m.id: m};
    for (final m in newMessages) {
      if (m.id > 0) {
        byId[m.id] = m; // overwrite with latest version
      }
    }

    final merged = byId.values.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Keep only last 2 days in persistent storage
    final pruned = _withinAge(merged);
    final encoded = jsonEncode(pruned.map((m) => m.toCacheDto()).toList());
    await prefs.setString(key, encoded);
  }

  /// Replaces a single message in cache (e.g., status update).
  static Future<void> updateOne(
    String myUid,
    String contactUid,
    VibeMessage updated,
  ) async {
    if (updated.id <= 0) return;
    final existing = await load(myUid, contactUid);
    final updatedList = existing.map((m) {
      return m.id == updated.id ? updated : m;
    }).toList();
    await _save(myUid, contactUid, updatedList);
  }

  /// Removes a message from cache by id.
  static Future<void> removeOne(
    String myUid,
    String contactUid,
    int msgId,
  ) async {
    final existing = await load(myUid, contactUid);
    final updatedList = existing.where((m) => m.id != msgId).toList();
    await _save(myUid, contactUid, updatedList);
  }

  // ── Clear ─────────────────────────────────────────────────────────────────

  /// Deletes the persistent cache for a specific conversation.
  static Future<void> removeConversation(String myUid, String contactUid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_buildKey(myUid, contactUid));
  }

  /// Deletes ALL cached messages — called on logout.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static String _buildKey(String myUid, String contactUid) =>
      '$_prefix${myUid}_$contactUid';

  static Future<void> _save(
    String myUid,
    String contactUid,
    List<VibeMessage> msgs,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _buildKey(myUid, contactUid);
    final pruned = _withinAge(msgs);
    final encoded = jsonEncode(pruned.map((m) => m.toCacheDto()).toList());
    await prefs.setString(key, encoded);
  }
}
