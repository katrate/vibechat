import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists draft text per conversation so users can resume typing
/// where they left off after closing and reopening a chat.
///
/// Each draft stores both the text content and the optional reply-to message ID
/// so the reply bar is restored alongside the draft text.
///
/// Drafts are stored in SharedPreferences under keys prefixed with `draft_`.
/// Each conversation gets its own entry keyed by the conversation key
/// (e.g. `draft_{myUid}_{contactUid}`).
///
/// The typing indicator is NOT broadcast when restoring drafts.
class DraftService {
  static const _prefix = 'draft_';

  /// Returns the storage key for a conversation.
  static String _key(String convoKey) => '$_prefix$convoKey';

  /// Saves the draft data for a given conversation key.
  /// [replyToId] is the message ID being replied to, or null.
  static Future<void> saveDraft(
    String convoKey, {
    required String text,
    int? replyToId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (text.trim().isEmpty && replyToId == null) {
      await prefs.remove(_key(convoKey));
      return;
    }
    final data = {
      'text': text,
      if (replyToId != null) 'replyToId': replyToId,
    };
    await prefs.setString(_key(convoKey), jsonEncode(data));
  }

  /// Loads the draft data for a given conversation key.
  /// Returns an empty string and null reply ID if no draft exists.
  static Future<({String text, int? replyToId})> loadDraft(
      String convoKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(convoKey));
    if (raw == null || raw.isEmpty) return (text: '', replyToId: null);

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final text = decoded['text'] as String? ?? '';
      final replyToId = decoded['replyToId'] as int?;
      return (text: text, replyToId: replyToId);
    } catch (_) {
      // Legacy format: plain string
      return (text: raw, replyToId: null);
    }
  }

  /// Clears the draft for a given conversation key (text + reply context).
  static Future<void> clearDraft(String convoKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(convoKey));
  }

  /// Clears all drafts across all conversations.
  static Future<void> clearAllDrafts() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }
}
