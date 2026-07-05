import 'dart:async';
import 'dart:convert';
import 'package:universal_io/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/chat_provider.dart';
import '../providers/typing_provider.dart';
import '../providers/reaction_provider.dart';
import '../../voice/providers/audio_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/providers/home_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/draft_service.dart';
import '../../../core/services/media_download_service.dart';
import 'widgets/vibe_top_app_bar.dart';
import 'widgets/contact_carousel.dart';
import 'widgets/message_bubble.dart';
import 'widgets/sticker_drawer.dart';
import 'widgets/control_deck.dart';
import 'widgets/onboarding_placeholder.dart';
import 'widgets/typing_indicator.dart';
import 'widgets/reaction_bar.dart';
import 'widgets/emoji_picker_dialog.dart';
import '../../../shared/models/message_model.dart';

/// Main chat screen — orchestrates all chat widgets.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> with WidgetsBindingObserver {
  final TextEditingController _textCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _showStickerDrawer = false;
  bool _autoScrolled = false;
  bool _isLoadingMore = false;
  bool _isAutoScrolling = false;
  bool _selectionMode = false;
  final Set<int> _selectedIds = {};

  int? _editingMessageId;
  int? _replyingToMessageId;

  Timer? _typingStopTimer;
  bool _isRestoringDraft = false;
  Timer? _draftSaveTimer;

  /// The conversation key used for draft storage: `{myUid}_{contactUid}`
  String? get _draftConvoKey {
    final contact = ref.read(chatProvider).selectedContact;
    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null || contact.isPlaceholder) return null;
    return '${currentUser.uid}_${contact.uid}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _textCtrl.addListener(_onTextChanged);
    _scrollCtrl.addListener(_onScrollChanged);
    // Restore draft after the frame renders (contact is already selected)
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreDraft());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Save draft immediately when app goes to background or becomes inactive
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _draftSaveTimer?.cancel();
      _saveDraft();
    }
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients || _isLoadingMore || _isAutoScrolling) return;
    // Trigger loadMore when within 200px of the top
    if (_scrollCtrl.offset <= 200 && _scrollCtrl.position.minScrollExtent < _scrollCtrl.position.maxScrollExtent) {
      _isLoadingMore = true;
      ref.read(chatProvider.notifier).loadMoreMessages().then((_) {
        _isLoadingMore = false;
      }).catchError((_) {
        _isLoadingMore = false;
      });
    }
  }

  void _onTextChanged() {
    // Skip typing indicator broadcast when restoring draft text
    if (!_isRestoringDraft) {
      final notifier = ref.read(typingProvider.notifier);
      notifier.onUserTyping();

      // Debounce: broadcast stop after 2s of no new characters
      _typingStopTimer?.cancel();
      _typingStopTimer = Timer(const Duration(seconds: 2), () {
        notifier.onUserStoppedTyping();
      });
    }

    // Debounce save draft to persistent storage (skip during edit mode)
    if (_editingMessageId == null) {
      _draftSaveTimer?.cancel();
      _draftSaveTimer = Timer(const Duration(seconds: 1), () => _saveDraft());
    }
  }

  Future<void> _saveDraft() async {
    final key = _draftConvoKey;
    if (key == null) return;
    await DraftService.saveDraft(
      key,
      text: _textCtrl.text,
      replyToId: _replyingToMessageId,
    );
  }

  Future<void> _restoreDraft() async {
    final key = _draftConvoKey;
    if (key == null) return;
    final draft = await DraftService.loadDraft(key);
    if (mounted) {
      setState(() {
        _isRestoringDraft = true;
        if (draft.text.isNotEmpty) {
          _textCtrl.text = draft.text;
          _textCtrl.selection = TextSelection.fromPosition(
            TextPosition(offset: _textCtrl.text.length),
          );
        }
        // Restore reply context unconditionally; actual message
        // validation happens later in _buildReplyPrefix() on send.
        _replyingToMessageId = draft.replyToId;
        _isRestoringDraft = false;
      });
    }
  }

  Future<void> _clearDraft() async {
    final key = _draftConvoKey;
    if (key != null) {
      await DraftService.clearDraft(key);
    }
  }

  @override
  void dispose() {
    final notifier = ref.read(chatProvider.notifier);
    WidgetsBinding.instance.removeObserver(this);
    _typingStopTimer?.cancel();
    _draftSaveTimer?.cancel();
    // Save draft before disposing
    _saveDraft();
    ref.read(typingProvider.notifier).onUserStoppedTyping();
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _scrollCtrl.removeListener(_onScrollChanged);
    _scrollCtrl.dispose();
    super.dispose();
    Future.microtask(() => notifier.clearSelectedContact());
  }

  void _scrollToBottom() {
    _isAutoScrolling = true;
    void scrollUntilStable() {
      if (!_scrollCtrl.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) => scrollUntilStable());
        return;
      }
      final target = _scrollCtrl.position.maxScrollExtent;
      if ((_scrollCtrl.offset - target).abs() > 0.5) {
        _scrollCtrl.jumpTo(target);
        WidgetsBinding.instance.addPostFrameCallback((_) => scrollUntilStable());
      } else {
        _isAutoScrolling = false;
        if (mounted) setState(() {});
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => scrollUntilStable());
    });
  }

  void _scrollToMessage(int msgId) {
    final msgs = ref.read(chatProvider).messages;
    final index = msgs.indexWhere((m) => m.id == msgId);
    if (index >= 0 && _scrollCtrl.hasClients) {
      final estimatedOffset = index * 80.0;
      _scrollCtrl.animateTo(
        estimatedOffset.clamp(0, _scrollCtrl.position.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendText() {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    // Stop typing broadcast immediately when message is sent
    _typingStopTimer?.cancel();
    _draftSaveTimer?.cancel();
    ref.read(typingProvider.notifier).onUserStoppedTyping();
    _textCtrl.clear();
    _clearDraft();
    
    if (_editingMessageId != null) {
      ref.read(chatProvider.notifier).editMessage(_editingMessageId!, text);
      setState(() => _editingMessageId = null);
    } else {
      final prefix = _buildReplyPrefix();
      final finalTxt = prefix != null ? '$prefix$text' : text;
      if (_replyingToMessageId != null) {
        setState(() => _replyingToMessageId = null);
      }
      ref.read(chatProvider.notifier).sendTextMessage(finalTxt);
      _scrollToBottom();
    }
  }

  void _showMessageMenu(VibeMessage msg) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131524),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context2) {
        final isOwn = msg.isMe;
        final age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(msg.timestamp));
        final canEdit = isOwn && age.inHours < 2 && msg.type == 'TEXT';
        final canDeleteEveryone = isOwn && age.inHours < 2 && msg.status != 'read';
        final myReaction = ref.read(reactionProvider.notifier).myReaction(msg.id);

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              // Reaction bar
              ReactionBar(
                messageId: msg.id,
                myReaction: myReaction,
                onReaction: (id, emoji) {
                  context2.pop();
                  ref.read(reactionProvider.notifier).toggleReaction(id, emoji);
                },
                onEmojiPicker: () {
                  context2.pop();
                  showDialog(
                    context: context,
                    builder: (_) => EmojiPickerDialog(
                      onEmojiSelected: (emoji) {
                        ref
                            .read(reactionProvider.notifier)
                            .toggleReaction(msg.id, emoji);
                      },
                    ),
                  );
                },
              ),
              const Divider(color: Color(0xFF1E293B), height: 1),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.reply, color: Colors.white),
                title: const Text('Reply', style: TextStyle(color: Colors.white)),
                onTap: () {
                  context.pop();
                  setState(() => _replyingToMessageId = msg.id);
                },
              ),
              if (msg.type == 'IMAGE' || msg.type == 'VIDEO' || msg.type == 'AUDIO')
                ListTile(
                  leading: const Icon(Icons.download, color: AppColors.neonLime),
                  title: const Text('Download', style: TextStyle(color: Colors.white)),
                  onTap: () async {
                    context.pop();
                    final url = msg.textContent ?? '';
                    if (url.isEmpty) return;
                    try {
                      await MediaDownloadService.downloadAndShare(url, 'vibechat_media_${msg.id}');
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Media downloaded!'),
                            backgroundColor: AppColors.neonLime,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Download failed: $e'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    }
                  },
                ),
              if (canEdit)
                ListTile(
                  leading: const Icon(Icons.edit, color: Colors.white),
                  title: const Text('Edit', style: TextStyle(color: Colors.white)),
                  onTap: () {
                    context.pop();
                    setState(() => _editingMessageId = msg.id);
                    _textCtrl.text = msg.textContent ?? '';
                  },
                ),
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.redAccent),
                title: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                onTap: () {
                  context.pop();
                  _showDeleteDialog(msg, canDeleteEveryone);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showDeleteDialog(VibeMessage msg, bool canDeleteEveryone) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Delete Message', style: TextStyle(color: Colors.white)),
          content: const Text('Are you sure you want to delete this message?', style: TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => context.pop(),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () {
                context.pop();
                ref.read(chatProvider.notifier).deleteMessageForMe(msg.id);
              },
              child: const Text('Delete for me', style: TextStyle(color: Colors.redAccent)),
            ),
            if (canDeleteEveryone)
              TextButton(
                onPressed: () {
                  context.pop();
                  ref.read(chatProvider.notifier).deleteMessageForEveryone(msg.id);
                },
                child: const Text('Delete for everyone', style: TextStyle(color: Colors.redAccent)),
              ),
          ],
        );
      },
    );
  }

  void _toggleSelection(int msgId) {
    setState(() {
      if (_selectedIds.contains(msgId)) {
        _selectedIds.remove(msgId);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectedIds.add(msgId);
      }
    });
  }

  Future<void> _deleteSelected() async {
    final msgs = ref.read(chatProvider).messages;
    final selectedMsgs = msgs.where((m) => _selectedIds.contains(m.id)).toList();
    final ids = List<int>.from(_selectedIds);
    _exitSelectionMode();

    // All own messages AND eligible for "delete for everyone"?
    final allOwnAndEligible = selectedMsgs.isNotEmpty && selectedMsgs.every((m) {
      if (!m.isMe) return false;
      final age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(m.timestamp));
      return age.inHours < 2 && m.status != 'read';
    });

    if (allOwnAndEligible) {
      if (!context.mounted) return;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Delete Messages', style: TextStyle(color: Colors.white)),
          content: Text('Delete ${ids.length} selected ${ids.length == 1 ? 'message' : 'messages'}?', style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => ctx.pop(null),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () => ctx.pop('me'),
              child: const Text('Delete for me', style: TextStyle(color: Colors.redAccent)),
            ),
            TextButton(
              onPressed: () => ctx.pop('everyone'),
              child: const Text('Delete for everyone', style: TextStyle(color: Colors.redAccent)),
            ),
          ],
        ),
      );
      if (choice == null) return;
      for (final id in ids) {
        if (choice == 'everyone') {
          await ref.read(chatProvider.notifier).deleteMessageForEveryone(id);
        } else {
          await ref.read(chatProvider.notifier).deleteMessageForMe(id);
        }
      }
    } else {
      for (final id in ids) {
        await ref.read(chatProvider.notifier).deleteMessageForMe(id);
      }
    }
  }

  bool get _hasSelectedMedia {
    final msgs = ref.read(chatProvider).messages;
    return msgs.any((m) => _selectedIds.contains(m.id) && (m.type == 'IMAGE' || m.type == 'VIDEO' || m.type == 'AUDIO'));
  }

  Future<void> _downloadSelectedMedia() async {
    final msgs = ref.read(chatProvider).messages;
    final mediaMsgs = msgs.where((m) => _selectedIds.contains(m.id) && (m.type == 'IMAGE' || m.type == 'VIDEO' || m.type == 'AUDIO')).toList();
    if (mediaMsgs.isEmpty) return;

    _exitSelectionMode();

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Downloading ${mediaMsgs.length} ${mediaMsgs.length == 1 ? 'file' : 'files'}...'),
        backgroundColor: AppColors.electricPurple,
        duration: const Duration(seconds: 1),
      ),
    );

    int success = 0;
    for (final msg in mediaMsgs) {
      final url = msg.textContent ?? '';
      if (url.isNotEmpty) {
        try {
          final ext = _getExtension(url);
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'vibechat_media_$timestamp.$ext';

          if (url.startsWith('data:')) {
            final data = url.split(',').last;
            final bytes = base64Decode(data);
            final dir = await getApplicationDocumentsDirectory();
            final file = File('${dir.path}/$fileName');
            await file.writeAsBytes(bytes);
          } else {
            final response = await http.get(Uri.parse(url));
            if (response.statusCode == 200) {
              final dir = await getApplicationDocumentsDirectory();
              final file = File('${dir.path}/$fileName');
              await file.writeAsBytes(response.bodyBytes);
            }
          }
          success++;
        } catch (e) {
          // Skip failed downloads
        }
      }
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Downloaded $success/${mediaMsgs.length} files'),
        backgroundColor: AppColors.neonLime,
      ),
    );
  }

  String _getExtension(String url) {
    if (url.startsWith('data:')) {
      final mime = url.substring(0, url.indexOf(';')).split('/').last;
      return mime == 'jpeg' ? 'jpg' : mime;
    }
    try {
      final uri = Uri.parse(url);
      final path = uri.path;
      final ext = path.split('.').last;
      if (ext.contains('/') || ext.length > 6) return 'bin';
      return ext.isNotEmpty ? ext : 'bin';
    } catch (_) {
      return 'bin';
    }
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  Future<void> _pickAndSendImage() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: ImageSource.gallery);
    if (xFile == null) return;

    final bytes = await xFile.readAsBytes();

    // Try Supabase Storage first
    try {
      final path = 'chat_media/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await Supabase.instance.client.storage.from('chat_media').uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
      );
      final url = Supabase.instance.client.storage.from('chat_media').getPublicUrl(path);
      ref.read(chatProvider.notifier).sendImage(url);
      return;
    } catch (_) {
      // Fall back to base64 data URI
      final b64 = base64Encode(bytes);
      ref.read(chatProvider.notifier).sendImage('data:image/jpeg;base64,$b64');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image sent inline. Create chat_media bucket in Supabase dashboard for proper uploads.'),
            backgroundColor: Colors.orangeAccent,
          ),
        );
      }
    }
  }

  String? _buildReplyPrefix() {
    if (_replyingToMessageId == null) return null;
    final replyMsg = ref.read(chatProvider).messages.where((m) => m.id == _replyingToMessageId).firstOrNull;
    if (replyMsg == null) return null;
    final cleanSnippet = replyMsg.type == 'STICKER'
        ? (replyMsg.stickerName ?? 'Sticker')
        : (replyMsg.getCleanText()?.replaceAll('\n', ' ') ??
            (replyMsg.type == 'VOICE' ? 'Voice Message' : ''));
    final snippet = cleanSnippet.length > 50 ? '${cleanSnippet.substring(0, 50)}...' : cleanSnippet;
    return '__REPLY:${replyMsg.id}:${replyMsg.sender}:${snippet}__\n';
  }

  void _sendSticker(String sticker) {
    setState(() => _showStickerDrawer = false);
    final prefix = _buildReplyPrefix();
    ref.read(chatProvider.notifier).sendSticker(sticker, replyPrefix: prefix);
    if (_replyingToMessageId != null) {
      setState(() => _replyingToMessageId = null);
    }
    _scrollToBottom();
  }

  String _formatDateDivider(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateToCompare = DateTime(date.year, date.month, date.day);
    
    if (dateToCompare == today) {
      return 'Today';
    } else if (dateToCompare == yesterday) {
      return 'Yesterday';
    } else {
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    }
  }

  Widget _buildDateDivider(String dateStr) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.iceCyan.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.iceCyan.withOpacity(0.5)),
          ),
          child: Text(
            dateStr,
            style: const TextStyle(
              color: AppColors.iceCyan,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final audioState = ref.watch(audioProvider);
    final contactsAsync = ref.watch(contactsProvider);

    final contact = chatState.selectedContact;
    final messages = chatState.messages;

    // Scroll to bottom on first load (messages may already be in state)
    if (!_autoScrolled && chatState.messages.isNotEmpty) {
      _autoScrolled = true;
      _scrollToBottom();
    }

    // Auto-scroll when new messages arrive (not when deleting)
    ref.listen<ChatState>(chatProvider, (prev, next) {
      if (prev != null && next.messages.length > prev.messages.length) {
        _scrollToBottom();
      }
      final ids = next.messages.where((m) => m.id > 0).map((m) => m.id).toList();
      if (ids.isNotEmpty) {
        ref.read(reactionProvider.notifier).loadForMessages(ids);
      }
    });

    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      appBar: VibeTopAppBar(
        activeContact: contact,
        onBack: () {
          ref.read(chatProvider.notifier).clearSelectedContact();
          context.pop();
        },
        onClearHistory: () => ref.read(chatProvider.notifier).clearHistory(),
        onUnfriend: () {
          ref.read(chatProvider.notifier).unfriend(contact);
          context.pop();
        },
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // ── Selection Toolbar ────────────────────────────────
              if (_selectionMode)
                Container(
                  color: const Color(0xFF131524),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                        onTap: _exitSelectionMode,
                        child: const Icon(Icons.close, color: Colors.white54, size: 20),
                      ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_selectedIds.length} selected',
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      const Spacer(),
                      if (_hasSelectedMedia)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                          onTap: _downloadSelectedMedia,
                          child: Container(
                            margin: const EdgeInsets.only(right: 12),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.electricPurple.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.download, color: AppColors.neonLime, size: 20),
                          ),
                        ),
                        ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                        onTap: _deleteSelected,
                        child: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                      ),
                      ),
                    ],
                  ),
                ),

              // ── Contact Carousel ──────────────────────────────────
              contactsAsync.whenData((contacts) {
                if (contacts.length > 1) {
                  return ContactCarousel(
                    contacts: contacts,
                    selectedContact: contact,
                    onSelectContact: (c) {
                      ref.read(chatProvider.notifier).selectContact(c);
                    },
                  );
                }
                return const SizedBox.shrink();
              }).value ?? const SizedBox.shrink(),

              // ── Messages List ─────────────────────────────────────
              Expanded(
                child: messages.isEmpty
                    ? OnboardingPlaceholder(contact: contact)
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: messages.length,
                        itemBuilder: (context, i) {
                      final msg = messages[i];
                          final currentMsgDate = DateTime.fromMillisecondsSinceEpoch(msg.timestamp).toLocal();
                          bool showDateDivider = false;
                          
                          if (i == 0) {
                            showDateDivider = true;
                          } else {
                            final prevMsg = messages[i - 1];
                            final prevMsgDate = DateTime.fromMillisecondsSinceEpoch(prevMsg.timestamp).toLocal();
                            if (currentMsgDate.year != prevMsgDate.year || 
                                currentMsgDate.month != prevMsgDate.month || 
                                currentMsgDate.day != prevMsgDate.day) {
                              showDateDivider = true;
                            }
                          }

                          final bubble = MessageBubble(
                            message: msg,
                            contactAvatar: contact.avatar,
                            selectionMode: _selectionMode,
                            isSelected: _selectedIds.contains(msg.id),
                            onTap: _selectionMode ? () => _toggleSelection(msg.id) : null,
                            onDoubleTap: _selectionMode ? null : () => setState(() {
                              _selectionMode = true;
                              _selectedIds.add(msg.id);
                            }),
                            onPlayAudio: () => ref.read(chatProvider.notifier).playMessageAudio(msg),
                            playbackProgress: audioState.playbackProgress,
                            activePlayPath: audioState.activePlayPath,
                            onLongPress: _selectionMode ? null : () => _showMessageMenu(msg),
                            onReplyTap: (id) => _scrollToMessage(id),
                            onSwipeToReply: () {
                              setState(() => _replyingToMessageId = msg.id);
                            },
                          );

                          if (showDateDivider) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildDateDivider(_formatDateDivider(currentMsgDate)),
                                bubble,
                              ],
                            );
                          }
                          return bubble;
                        },
                      ),
              ),

              // ── Typing Indicator ──────────────────────────────────
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, animation) => SizeTransition(
                  sizeFactor: animation,
                  axisAlignment: -1,
                  child: child,
                ),
                child: ref.watch(typingProvider)
                    ? const TypingIndicator(key: ValueKey('typing'))
                    : const SizedBox.shrink(key: ValueKey('no-typing')),
              ),

              // Sticker drawer spacer (reserved layout space when drawer is shown as overlay)
              if (_showStickerDrawer) const SizedBox(height: 340),

              // ── Control Deck ──────────────────────────────────────
              if (_editingMessageId != null)
                Container(
                  color: const Color(0xFF131524),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.edit, color: AppColors.electricPurple, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Editing message', style: TextStyle(color: AppColors.electricPurple, fontSize: 12))),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                        onTap: () {
                          setState(() => _editingMessageId = null);
                          _textCtrl.clear();
                        },
                        child: const Icon(Icons.close, color: Colors.white54, size: 16),
                      ),
                      ),
                    ],
                  ),
                ),
              if (_replyingToMessageId != null)
                Container(
                  color: const Color(0xFF131524),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.reply, color: AppColors.neonLime, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Replying to message', style: TextStyle(color: AppColors.neonLime, fontSize: 12))),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                        onTap: () {
                          setState(() => _replyingToMessageId = null);
                        },
                        child: const Icon(Icons.close, color: Colors.white54, size: 16),
                      ),
                      ),
                    ],
                  ),
                ),
              ControlDeck(
                isRecording: audioState.isRecording,
                showStickerDrawer: _showStickerDrawer,
                textController: _textCtrl,
                onSendText: _sendText,
                onToggleStickerDrawer: () =>
                    setState(() => _showStickerDrawer = !_showStickerDrawer),
                onPickImage: _pickAndSendImage,
                onRecordStart: () => ref.read(chatProvider.notifier).recordPress(),
                onRecordEnd: () {
                  final prefix = _buildReplyPrefix();
                  ref.read(chatProvider.notifier).recordRelease(replyPrefix: prefix);
                  if (_replyingToMessageId != null) {
                    setState(() => _replyingToMessageId = null);
                  }
                  _scrollToBottom();
                },
                liveAmplitudes: audioState.liveAmplitudes,
                durationSec: audioState.recordingDurationSec,
                onCancelRecord: () {
                  ref.read(chatProvider.notifier).cancelRecording();
                },
              ),
            ],
          ),
          if (_showStickerDrawer)
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: StickerDrawer(onStickerSelected: _sendSticker),
            ),
          ],
        ),
      );
  }
}

