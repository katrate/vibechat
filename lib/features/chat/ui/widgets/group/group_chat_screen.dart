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
import '../../../providers/group_provider.dart';
import '../../../providers/reaction_provider.dart';
import '../../widgets/reaction_bar.dart';
import '../../widgets/emoji_picker_dialog.dart';
import '../../widgets/reaction_display.dart';
import '../../../../voice/providers/audio_provider.dart';
import '../../../../auth/providers/auth_provider.dart';
import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/services/draft_service.dart';
import '../../../../../core/services/media_download_service.dart';
import '../../../../../shared/models/group_model.dart';
import '../../../../../shared/models/message_model.dart';
import '../../../../../shared/widgets/vibe_avatar.dart';
import '../sticker_drawer.dart';
import '../control_deck.dart';
import '../voice_bubble_widget.dart';
import '../typing_indicator.dart';

/// Group chat screen.
class GroupChatScreen extends ConsumerStatefulWidget {
  const GroupChatScreen({super.key});

  @override
  ConsumerState<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends ConsumerState<GroupChatScreen> with WidgetsBindingObserver {
  final TextEditingController _textCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _showStickerDrawer = false;
  bool _autoScrolled = false;
  bool _showMemberDrawer = false;
  bool _selectionMode = false;
  bool _isLoadingMore = false;
  bool _isAutoScrolling = false;
  final Set<int> _selectedIds = {};

  bool _isRestoringDraft = false;
  Timer? _draftSaveTimer;
  Timer? _typingStopTimer;

  /// The draft key for group chats: `group_{groupId}`
  String? get _draftConvoKey {
    final group = ref.read(groupChatProvider).selectedGroup;
    if (group == null) return null;
    return 'group_${group.id}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _textCtrl.addListener(_onTextChanged);
    _scrollCtrl.addListener(_onScrollChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreDraft());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _draftSaveTimer?.cancel();
      _saveDraft();
    }
  }

  void _onScrollChanged() {
    if (!_scrollCtrl.hasClients || _isLoadingMore || _isAutoScrolling) return;
    // Trigger loadMore when within 200px of the top
    if (_scrollCtrl.offset <= 200 &&
        _scrollCtrl.position.minScrollExtent <
            _scrollCtrl.position.maxScrollExtent) {
      _isLoadingMore = true;
      ref
          .read(groupChatProvider.notifier)
          .loadMoreMessages()
          .then((_) {
        _isLoadingMore = false;
      }).catchError((_) {
        _isLoadingMore = false;
      });
    }
  }

  void _onTextChanged() {
    ref.read(groupChatProvider.notifier).onUserTyping();
    _typingStopTimer?.cancel();
    _typingStopTimer = Timer(const Duration(seconds: 2), () {
      ref.read(groupChatProvider.notifier).onUserStoppedTyping();
    });
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(seconds: 1), () => _saveDraft());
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
    WidgetsBinding.instance.removeObserver(this);
    _typingStopTimer?.cancel();
    _draftSaveTimer?.cancel();
    _saveDraft();
    ref.read(groupChatProvider.notifier).onUserStoppedTyping();
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _scrollCtrl.removeListener(_onScrollChanged);
    _scrollCtrl.dispose();
    super.dispose();
    Future.microtask(
        () => ref.read(groupChatProvider.notifier).clearSelectedGroup());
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

  void _sendSticker(String sticker) {
    setState(() => _showStickerDrawer = false);
    ref.read(groupChatProvider.notifier).sendSticker(sticker);
    if (_replyingToMessageId != null) {
      setState(() => _replyingToMessageId = null);
    }
    _scrollToBottom();
  }

  Future<void> _pickAndSendImage() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: ImageSource.gallery);
    if (xFile == null) return;
    final bytes = await xFile.readAsBytes();
    try {
      final path = 'chat_media/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await Supabase.instance.client.storage.from('chat_media').uploadBinary(
            path,
            bytes,
            fileOptions:
                const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      final url = Supabase.instance.client.storage
          .from('chat_media')
          .getPublicUrl(path);
      ref.read(groupChatProvider.notifier).sendImage(url);
    } catch (_) {
      final b64 = base64Encode(bytes);
      ref
          .read(groupChatProvider.notifier)
          .sendImage('data:image/jpeg;base64,$b64');
    }
  }

  // ── Selection Mode ────────────────────────────────────────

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

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  bool get _hasSelectedMedia {
    final msgs = ref.read(groupChatProvider).messages;
    return msgs.any((m) =>
        _selectedIds.contains(m.id) &&
        (m.type == 'IMAGE' || m.type == 'VIDEO' || m.type == 'AUDIO'));
  }

  Future<void> _deleteSelected() async {
    final msgs = ref.read(groupChatProvider).messages;
    final selectedMsgs =
        msgs.where((m) => _selectedIds.contains(m.id)).toList();
    final ids = List<int>.from(_selectedIds);
    _exitSelectionMode();

    if (!context.mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Delete Messages',
            style: TextStyle(color: Colors.white)),
        content: Text(
            'Delete ${ids.length} selected ${ids.length == 1 ? 'message' : 'messages'}?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => ctx.pop(null),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.grey))),
          TextButton(
              onPressed: () => ctx.pop('me'),
              child: const Text('Delete for me',
                  style: TextStyle(color: Colors.redAccent))),
          TextButton(
              onPressed: () => ctx.pop('everyone'),
              child: const Text('Delete for everyone',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (choice == null) return;
    for (final id in ids) {
      if (choice == 'everyone') {
        await ref
            .read(groupChatProvider.notifier)
            .deleteMessageForEveryone(id);
      } else {
        await ref.read(groupChatProvider.notifier).deleteMessageForMe(id);
      }
    }
  }

  Future<void> _downloadSelectedMedia() async {
    final msgs = ref.read(groupChatProvider).messages;
    final mediaMsgs = msgs
        .where((m) =>
            _selectedIds.contains(m.id) &&
            (m.type == 'IMAGE' || m.type == 'VIDEO' || m.type == 'AUDIO'))
        .toList();
    if (mediaMsgs.isEmpty) return;

    _exitSelectionMode();

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Downloading ${mediaMsgs.length} ${mediaMsgs.length == 1 ? 'file' : 'files'}...'),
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
        } catch (e) {}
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

  void _showMessageMenu(VibeMessage msg) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131524),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context2) {
        final isOwn = msg.isMe;
        final age = DateTime.now()
            .difference(DateTime.fromMillisecondsSinceEpoch(msg.timestamp));
        final canEdit = isOwn && age.inHours < 2 && msg.type == 'TEXT';
        final canDeleteEveryone = true;
        final myReaction =
            ref.read(reactionProvider.notifier).myReaction(msg.id);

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
                  ref
                      .read(reactionProvider.notifier)
                      .toggleReaction(id, emoji);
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
                title:
                    const Text('Reply', style: TextStyle(color: Colors.white)),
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
                  title:
                      const Text('Edit', style: TextStyle(color: Colors.white)),
                  onTap: () {
                    context.pop();
                    setState(() => _editingMessageId = msg.id);
                    _textCtrl.text = msg.textContent ?? '';
                  },
                ),
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.redAccent),
                title: const Text('Delete',
                    style: TextStyle(color: Colors.redAccent)),
                  onTap: () {
                    context.pop();
                    _showDeleteDialog(msg);
                  },
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showDeleteDialog(VibeMessage msg) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title:
            const Text('Delete Message', style: TextStyle(color: Colors.white)),
        content: const Text('Are you sure?',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => context.pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              context.pop();
              ref.read(groupChatProvider.notifier).deleteMessageForMe(msg.id);
            },
            child: const Text('Delete for me',
                style: TextStyle(color: Colors.redAccent)),
          ),
          TextButton(
            onPressed: () {
              context.pop();
              ref
                  .read(groupChatProvider.notifier)
                  .deleteMessageForEveryone(msg.id);
            },
            child: const Text('Delete for everyone',
                style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  int? _editingMessageId;
  int? _replyingToMessageId;

  String? _buildReplyPrefix() {
    if (_replyingToMessageId == null) return null;
    final replyMsg = ref
        .read(groupChatProvider)
        .messages
        .where((m) => m.id == _replyingToMessageId)
        .firstOrNull;
    if (replyMsg == null) return null;
    final cleanSnippet = replyMsg.type == 'STICKER'
        ? (replyMsg.stickerName ?? 'Sticker')
        : (replyMsg.getCleanText()?.replaceAll('\n', ' ') ??
            (replyMsg.type == 'VOICE' ? 'Voice Message' : ''));
    final snippet = cleanSnippet.length > 50
        ? '${cleanSnippet.substring(0, 50)}...'
        : cleanSnippet;
    return '__REPLY:${replyMsg.id}:${replyMsg.sender}:${snippet}__\n';
  }

  String _formatDateDivider(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateToCompare = DateTime(date.year, date.month, date.day);
    if (dateToCompare == today) return 'Today';
    if (dateToCompare == yesterday) return 'Yesterday';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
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
    final groupState = ref.watch(groupChatProvider);
    final audioState = ref.watch(audioProvider);
    final group = groupState.selectedGroup;
    final messages = groupState.messages;

    if (group == null) {
      return Scaffold(
        backgroundColor: AppColors.cosmicVoid,
        body: const Center(
            child: Text('No group selected',
                style: TextStyle(color: Colors.white))),
      );
    }

    if (!_autoScrolled && messages.isNotEmpty) {
      _autoScrolled = true;
      _scrollToBottom();
    }

    // Auto-scroll when new messages arrive
    ref.listen<GroupChatState>(groupChatProvider, (prev, next) {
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
      appBar: _buildGroupAppBar(group, groupState.members),
      body: Stack(
        children: [
          Column(
            children: [
              if (groupState.members.isNotEmpty)
                _buildMembersRow(groupState.members),

              // ── Selection Toolbar ────────────────────────────────
              if (_selectionMode)
                Container(
                  color: const Color(0xFF131524),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _exitSelectionMode,
                          child: const Icon(Icons.close,
                              color: Colors.white54, size: 20),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_selectedIds.length} selected',
                        style:
                            const TextStyle(color: Colors.white, fontSize: 14),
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
                                color: AppColors.electricPurple
                                    .withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.download,
                                  color: AppColors.neonLime, size: 20),
                            ),
                          ),
                        ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _deleteSelected,
                          child: const Icon(Icons.delete_outline,
                              color: Colors.redAccent, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),

              // Messages list
              Expanded(
                child: messages.isEmpty
                    ? _buildEmptyGroupPlaceholder(group)
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        itemCount: messages.length,
                        itemBuilder: (context, i) {
                          final msg = messages[i];
                          final currentMsgDate =
                              DateTime.fromMillisecondsSinceEpoch(msg.timestamp)
                                  .toLocal();
                          bool showDateDivider = false;

                          if (i == 0) {
                            showDateDivider = true;
                          } else {
                            final prevMsg = messages[i - 1];
                            final prevMsgDate =
                                DateTime.fromMillisecondsSinceEpoch(
                                        prevMsg.timestamp)
                                    .toLocal();
                            if (currentMsgDate.year != prevMsgDate.year ||
                                currentMsgDate.month != prevMsgDate.month ||
                                currentMsgDate.day != prevMsgDate.day) {
                              showDateDivider = true;
                            }
                          }

                          // Build reply bar
                          Widget replyBar = const SizedBox.shrink();
                          if (_replyingToMessageId == msg.id) {
                            replyBar = Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              margin: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                color:
                                    AppColors.electricPurple.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(8),
                                border: const Border(
                                    left: BorderSide(
                                        color: AppColors.electricPurple,
                                        width: 3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Replying',
                                      style: TextStyle(
                                          color: AppColors.electricPurple,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => setState(
                                        () => _replyingToMessageId = null),
                                    child: const Icon(Icons.close,
                                        size: 14, color: Colors.white54),
                                  ),
                                ],
                              ),
                            );
                          }

                          final gs = groupState.groupStatuses[msg.id];
                          final reactionsMap = ref.watch(reactionProvider);
                          final msgReactions = reactionsMap[msg.id] ?? [];
                          final currentUser = ref.read(currentUserProvider);
                          final grouped = <String, int>{};
                          String? myEmoji;
                          for (final r in msgReactions) {
                            grouped[r.emoji] = (grouped[r.emoji] ?? 0) + 1;
                            if (currentUser != null &&
                                r.userId == currentUser.uid) {
                              myEmoji = r.emoji;
                            }
                          }
                          final reactionData = grouped.entries
                              .map((e) =>
                                  (e.key, e.value, e.key == myEmoji))
                              .toList();

                          final bubble = _GroupMessageBubbleWidget(
                            message: msg,
                            reactions: reactionData,
                            onReactionTap: (emoji) {
                              ref
                                  .read(reactionProvider.notifier)
                                  .toggleReaction(msg.id, emoji);
                            },
                            groupTickStatus: gs,
                            onTickTap: msg.isMe
                                ? () => _showMessageStatusSheet(msg)
                                : null,
                            onPlayAudio: () => ref
                                .read(groupChatProvider.notifier)
                                .playMessageAudio(msg),
                            playbackProgress: audioState.playbackProgress,
                            activePlayPath: audioState.activePlayPath,
                            selectionMode: _selectionMode,
                            isSelected: _selectedIds.contains(msg.id),
                            onTap: () {
                              if (_selectionMode) {
                                _toggleSelection(msg.id);
                              } else {
                                setState(() {
                                  _selectionMode = true;
                                  _selectedIds.add(msg.id);
                                });
                              }
                            },
                            onLongPress: _selectionMode
                                ? null
                                : () => _showMessageMenu(msg),
                            onSwipeToReply: _selectionMode
                                ? null
                                : () => setState(
                                    () => _replyingToMessageId = msg.id),
                          );

                          if (showDateDivider) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildDateDivider(
                                    _formatDateDivider(currentMsgDate)),
                                replyBar,
                                bubble,
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [replyBar, bubble],
                          );
                        },
                      ),
              ),

              // Typing indicator
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: groupState.typingUsers.isNotEmpty
                    ? TypingIndicator(
                        key: const ValueKey('group-typing'),
                        typerNames:
                            groupState.typingUsers.values.toList(),
                      )
                    : const SizedBox.shrink(key: ValueKey('no-typing')),
              ),

              // Sticker drawer spacer (reserved layout space when drawer is shown as overlay)
              if (_showStickerDrawer) const SizedBox(height: 340),

              // Edit bar
              if (_editingMessageId != null)
                Container(
                  color: const Color(0xFF131524),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.edit,
                          color: AppColors.electricPurple, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(
                          child: Text('Editing message',
                              style: TextStyle(
                                  color: AppColors.electricPurple,
                                  fontSize: 12))),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _editingMessageId = null);
                            _textCtrl.clear();
                          },
                          child: const Icon(Icons.close,
                              color: Colors.white54, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Reply Bar ────────────────────────────────────────
              if (_replyingToMessageId != null)
                Container(
                  color: const Color(0xFF131524),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.reply,
                          color: AppColors.neonLime, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(
                          child: Text('Replying to message',
                              style: TextStyle(
                                  color: AppColors.neonLime, fontSize: 12))),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _replyingToMessageId = null);
                          },
                          child: const Icon(Icons.close,
                              color: Colors.white54, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ControlDeck(
                isRecording: audioState.isRecording,
                showStickerDrawer: _showStickerDrawer,
                textController: _textCtrl,
                onSendText: () {
                  _typingStopTimer?.cancel();
                  _draftSaveTimer?.cancel();
                  ref.read(groupChatProvider.notifier).onUserStoppedTyping();
                  setState(() {
                    final prefix = _buildReplyPrefix();
                    final text = _textCtrl.text.trim();
                    if (text.isEmpty) return;
                    _textCtrl.clear();
                    _clearDraft();
                    if (_editingMessageId != null) {
                      ref
                          .read(groupChatProvider.notifier)
                          .editMessage(_editingMessageId!, text);
                      _editingMessageId = null;
                    } else {
                      final finalTxt = prefix != null ? '$prefix$text' : text;
                      if (_replyingToMessageId != null)
                        _replyingToMessageId = null;
                      ref
                          .read(groupChatProvider.notifier)
                          .sendTextMessage(finalTxt);
                    }
                    _scrollToBottom();
                  });
                },
                onToggleStickerDrawer: () =>
                    setState(() => _showStickerDrawer = !_showStickerDrawer),
                onPickImage: _pickAndSendImage,
                onRecordStart: () =>
                    ref.read(groupChatProvider.notifier).recordPress(),
                onRecordEnd: () {
                  ref
                      .read(groupChatProvider.notifier)
                      .recordRelease(replyPrefix: _buildReplyPrefix());
                  if (_replyingToMessageId != null) _replyingToMessageId = null;
                  _scrollToBottom();
                },
                liveAmplitudes: audioState.liveAmplitudes,
                durationSec: audioState.recordingDurationSec,
                onCancelRecord: () {
                  ref.read(groupChatProvider.notifier).cancelRecording();
                },
              ),
            ],
          ),
          if (_showMemberDrawer) _buildMemberDrawer(group, groupState.members),
          if (_showStickerDrawer)
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: StickerDrawer(onStickerSelected: _sendSticker),
            ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildGroupAppBar(
      VibeGroup group, List<VibeGroupMember> members) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(72),
      child: Container(
        color: AppColors.cosmicVoid,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: SafeArea(
          bottom: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                          color: Color(0xFF1E293B), shape: BoxShape.circle),
                      child: const Icon(Icons.arrow_back,
                          color: AppColors.neonLime, size: 18),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        group.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.white),
                      ),
                      Text(
                        '${group.memberCount} members',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(
                        () => _showMemberDrawer = !_showMemberDrawer),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                          color: Color(0xFF1E293B), shape: BoxShape.circle),
                      child: const Icon(Icons.group,
                          color: AppColors.iceCyan, size: 18),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMembersRow(List<VibeGroupMember> members) {
    final displayMembers = members.take(8).toList();
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: displayMembers.length + (members.length > 8 ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          if (i >= displayMembers.length) {
            return Center(
              child: Text(
                '+${members.length - 8}',
                style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                    fontWeight: FontWeight.bold),
              ),
            );
          }
          final member = displayMembers[i];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                VibeAvatar(avatar: member.avatar, size: 20, fontSize: 12),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(member.username,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyGroupPlaceholder(VibeGroup group) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(group.avatar, style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 16),
            Text(group.name,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 20)),
            if (group.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(group.description,
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                  textAlign: TextAlign.center),
            ],
            const SizedBox(height: 24),
            const Text('Say something to start the conversation! 💬',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberDrawer(VibeGroup group, List<VibeGroupMember> members) {
    final currentUser = ref.read(currentUserProvider);
    final isCreator = currentUser?.uid == group.createdBy;
    final myUid = currentUser?.uid ?? '';

    return Positioned(
      right: 0,
      top: 72,
      bottom: 0,
      width: MediaQuery.of(context).size.width * 0.7,
      child: GestureDetector(
        onTap: () {},
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xFF131524),
            borderRadius: BorderRadius.only(topLeft: Radius.circular(24)),
            boxShadow: [
              BoxShadow(color: Colors.black54, blurRadius: 20, spreadRadius: 2)
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Members (${members.length})',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16)),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isCreator)
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () => _showAddMembersDialog(group, members),
                              child: Container(
                                margin: const EdgeInsets.only(right: 12),
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: AppColors.neonLime.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.person_add,
                                    color: AppColors.neonLime, size: 18),
                              ),
                            ),
                          ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _showMemberDrawer = false),
                            child: const Icon(Icons.close,
                                color: Colors.white54),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(color: Color(0xFF1E293B), height: 1),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: members.length,
                  itemBuilder: (context, i) {
                    final member = members[i];
                    final isMemberCreator = member.uid == group.createdBy;
                    final canRemove = isCreator && member.uid != myUid && !isMemberCreator;
                    return MouseRegion(
                      cursor: canRemove
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      child: GestureDetector(
                        onTap: canRemove
                            ? () => _showRemoveMemberConfirm(member)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              VibeAvatar(
                                  avatar: member.avatar,
                                  size: 36,
                                  fontSize: 18),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            member.displayName,
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (canRemove) ...[
                                          const SizedBox(width: 6),
                                          const Icon(Icons.remove_circle_outline,
                                              size: 14,
                                              color: Colors.redAccent),
                                        ],
                                      ],
                                    ),
                                    if (isMemberCreator)
                                      const Text('Group Creator',
                                          style: TextStyle(
                                              color: AppColors.iceCyan,
                                              fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              // ── Leave / Delete Group Button ───────────────────────
              const Divider(color: Color(0xFF1E293B), height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: isCreator ? () => _confirmDeleteGroup() : () => _confirmLeaveGroup(),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.redAccent.withOpacity(0.4)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isCreator ? Icons.delete_forever : Icons.exit_to_app,
                            color: Colors.redAccent, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            isCreator ? 'Delete Group' : 'Leave Group',
                            style: const TextStyle(
                                color: Colors.redAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddMembersDialog(
      VibeGroup group, List<VibeGroupMember> members) async {
    final currentUser = ref.read(currentUserProvider);
    if (currentUser == null) return;

    // Get friend UIDs and existing member UIDs
    final repo = ref.read(groupRepositoryProvider);
    final friendUids = await repo.getFriendUids(currentUser.uid);
    final existingUids = members.map((m) => m.uid).toSet();

    // Fetch friend details
    final friendDetails = await Supabase.instance.client
        .from(kTableUsers)
        .select()
        .inFilter('uid', friendUids);

    final availableFriends = friendDetails
        .where((f) => !existingUids.contains(f['uid'] as String))
        .toList();

    if (availableFriends.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All your friends are already in this group'),
          backgroundColor: Colors.grey,
        ),
      );
      return;
    }

    final selectedUids = <String>{};
    var _searchQuery = '';

    List<Map<String, dynamic>> _getFilteredFriends() {
      if (_searchQuery.isEmpty) return availableFriends;
      return availableFriends.where((f) {
        final username = (f['username'] as String? ?? '').toLowerCase();
        final tag = (f['tag'] as String? ?? '').toLowerCase();
        return username.contains(_searchQuery) || tag.contains(_searchQuery);
      }).toList();
    }

    if (!context.mounted) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Add Members',
              style: TextStyle(color: Colors.white, fontSize: 16)),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.max,
              children: [
                // Search bar
                TextField(
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search friends...',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 20),
                    filled: true,
                    fillColor: const Color(0xFF1B1D30),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onChanged: (value) {
                    setDialogState(() => _searchQuery = value.toLowerCase());
                  },
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _getFilteredFriends().isEmpty
                      ? Center(
                          child: Text(
                            _searchQuery.isEmpty
                                ? 'No friends to add'
                                : 'No friends match "$_searchQuery"',
                            style: const TextStyle(color: Colors.white54, fontSize: 13),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: _getFilteredFriends().length,
                          itemBuilder: (context, i) {
                            final f = _getFilteredFriends()[i];
                            final uid = f['uid'] as String;
                            final name =
                                '${f['username'] as String}#${f['tag'] as String}';
                            final avatar = f['avatar'] as String? ?? '👤';
                            final isSelected = selectedUids.contains(uid);
                            return CheckboxListTile(
                              value: isSelected,
                              activeColor: AppColors.neonLime,
                              checkColor: Colors.black,
                              onChanged: (_) {
                                setDialogState(() {
                                  if (isSelected) {
                                    selectedUids.remove(uid);
                                  } else {
                                    selectedUids.add(uid);
                                  }
                                });
                              },
                              secondary: Text(avatar,
                                  style: const TextStyle(fontSize: 24)),
                              title: Text(name,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 13)),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => ctx.pop(false),
              child: const Text('Cancel',
                  style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: selectedUids.isEmpty
                  ? null
                  : () async {
                      await ref
                          .read(groupChatProvider.notifier)
                          .addMembers(selectedUids.toList());
                      if (ctx.mounted) ctx.pop(true);
                    },
              child: Text(
                'Add (${selectedUids.length})',
                style: TextStyle(
                  color: selectedUids.isEmpty
                      ? Colors.grey
                      : AppColors.neonLime,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Members added!'),
          backgroundColor: AppColors.neonLime,
        ),
      );
    }
  }

  void _showRemoveMemberConfirm(VibeGroupMember member) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Remove Member',
            style: TextStyle(color: Colors.white)),
        content: Text('Remove ${member.displayName} from this group?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => ctx.pop(),
            child: const Text('Cancel',
                style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              ctx.pop();
              ref
                  .read(groupChatProvider.notifier)
                  .removeMember(member.uid);
            },
            child: const Text('Remove',
                style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteGroup() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Delete Group',
            style: TextStyle(color: Colors.white)),
        content: const Text(
            'This will permanently delete the group and all messages for everyone. Are you sure?',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => ctx.pop(),
            child: const Text('Cancel',
                style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              ctx.pop();
              await ref
                  .read(groupChatProvider.notifier)
                  .deleteGroup();
              if (context.mounted) {
                setState(() => _showMemberDrawer = false);
                context.pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Group deleted'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            child: const Text('Delete',
                style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  void _confirmLeaveGroup() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Leave Group',
            style: TextStyle(color: Colors.white)),
        content: const Text(
            'Are you sure you want to leave this group?',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => ctx.pop(),
            child: const Text('Cancel',
                style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              ctx.pop();
              await ref
                  .read(groupChatProvider.notifier)
                  .leaveGroup();
              if (context.mounted) {
                setState(() => _showMemberDrawer = false);
                context.pop(); // Navigate back to home
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Left group'),
                    backgroundColor: Colors.grey,
                  ),
                );
              }
            },
            child: const Text('Leave',
                style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }
  /// Shows a bottom sheet with per-member delivery/read status for a message.
  Future<void> _showMessageStatusSheet(VibeMessage msg) async {
    final members = ref.read(groupChatProvider).members;
    final currentUser = ref.read(currentUserProvider);
    final statusRows = await ref
        .read(groupChatProvider.notifier)
        .getDetailedGroupMessageStatus(msg.id);

    if (!context.mounted) return;

    // Build a map of userId -> status
    final statusMap = {for (final row in statusRows) row['user_id'] as String: row['status'] as String};

    // Filter out the sender (current user) from the list — only show other members' statuses
    final displayMembers = currentUser != null
        ? members.where((m) => m.uid != currentUser.uid).toList()
        : members;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131524),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const Text('Message Status',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
                  const SizedBox(height: 16),
                  ...displayMembers.map((member) {
                    final mStatus = statusMap[member.uid] ?? 'pending';
                    IconData mIcon;
                    Color mColor;
                    String mLabel;

                    switch (mStatus) {
                      case 'read':
                        mIcon = Icons.done_all;
                        mColor = Colors.blue;
                        mLabel = 'Read';
                        break;
                      case 'delivered':
                        mIcon = Icons.done_all;
                        mColor = Colors.grey;
                        mLabel = 'Delivered';
                        break;
                      case 'sent':
                        mIcon = Icons.done;
                        mColor = Colors.grey;
                        mLabel = 'Sent';
                        break;
                      default:
                        mIcon = Icons.access_time;
                        mColor = Colors.grey;
                        mLabel = 'Pending';
                        break;
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          VibeAvatar(avatar: member.avatar, size: 24, fontSize: 14),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              member.displayName,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(mIcon, size: 16, color: mColor),
                          const SizedBox(width: 4),
                          Text(mLabel,
                              style: TextStyle(
                                  color: mColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500)),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Group Message Bubble ──────────────────────────────────────────────

class _GroupMessageBubbleWidget extends StatelessWidget {
  const _GroupMessageBubbleWidget({
    required this.message,
    required this.onPlayAudio,
    required this.playbackProgress,
    required this.activePlayPath,
    this.groupTickStatus,
    this.onTickTap,
    this.onLongPress,
    this.onSwipeToReply,
    this.selectionMode = false,
    this.isSelected = false,
    this.onTap,
    this.reactions = const [],
    this.onReactionTap,
  });

  final VibeMessage message;
  final VoidCallback onPlayAudio;
  final double playbackProgress;
  final String? activePlayPath;
  final String? groupTickStatus;
  final VoidCallback? onTickTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSwipeToReply;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onTap;
  final List<(String emoji, int count, bool isMe)> reactions;
  final void Function(String emoji)? onReactionTap;

  String _formatTime(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp).toLocal();
    final hour =
        date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final ampm = date.hour >= 12 ? 'PM' : 'AM';
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final isMe = message.isMe;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: _SwipeToReplyWrapper(
              enabled: !selectionMode,
              onSwipe: onSwipeToReply,
                                child: GestureDetector(
                onTap: selectionMode ? onTap : null,
                onDoubleTap: selectionMode ? null : () => onTap?.call(),
                onLongPress: selectionMode ? null : onLongPress,
                onSecondaryTapDown: (_) => onLongPress?.call(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        constraints: const BoxConstraints(maxWidth: 280),
                        decoration: BoxDecoration(
                            color: isMe
                                ? AppColors.bubbleMe
                                : AppColors.bubbleThem,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(isMe ? 16 : 4),
                              bottomRight: Radius.circular(isMe ? 4 : 16),
                            ),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.neonLime
                                  : (isMe
                                      ? AppColors.neonLime.withOpacity(0.4)
                                      : AppColors.electricPurple
                                          .withOpacity(0.4)),
                            )),
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: isMe
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            _buildReplyPreview(),
                            _buildMessageContent(),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(_formatTime(message.timestamp),
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.white
                                            .withOpacity(0.6))),
                                if (isMe) ...[
                                  const SizedBox(width: 4),
                                  _buildGroupTick()
                                ],
                              ],
                            ),
                            // Reactions badge inside the bubble
                            if (reactions.isNotEmpty)
                              ReactionDisplay(
                                reactions: reactions,
                                onReactionTap: onReactionTap,
                              ),
                          ],
                        ),
                      ),
                      if (isSelected)
                        Positioned(
                          top: -6,
                          right: -6,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              color: AppColors.neonLime,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check,
                                size: 14, color: Colors.black),
                          ),
                        ),
                    ],
                  ),
              ),
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 6),
            VibeAvatar(avatar: message.senderAvatar, size: 28, fontSize: 14),
          ],
        ],
      ),
    );
  }

  Widget _buildReplyPreview() {
    if (!message.hasReply()) return const SizedBox.shrink();
    final snippet = message.getReplySnippet() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.2),
        borderRadius: BorderRadius.circular(6),
        border: const Border(
            left: BorderSide(color: AppColors.electricPurple, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message.getReplySender() ?? '',
              style: const TextStyle(
                  color: AppColors.electricPurple,
                  fontWeight: FontWeight.bold,
                  fontSize: 11)),
          const SizedBox(height: 2),
          Text(snippet,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  /// Renders the message status tick based on aggregate group status.
  Widget _buildGroupTick() {
    // If we don't have the aggregate status yet, default to 'sent' for
    // messages confirmed in Supabase (id > 0). Only truly local
    // unconfirmed messages (id == 0) should show 'pending'.
    final status = groupTickStatus ?? (message.id > 0 ? 'sent' : 'pending');
    Color color;
    IconData icon;

    switch (status) {
      case 'read':
        color = Colors.blue;
        icon = Icons.done_all;
        break;
      case 'delivered':
        color = Colors.grey;
        icon = Icons.done_all;
        break;
      case 'sent':
        color = Colors.grey;
        icon = Icons.done_all;
        break;
      default: // pending
        color = Colors.grey;
        icon = Icons.access_time;
        break;
    }

    return GestureDetector(
      onTap: onTickTap,
      child: Icon(icon, size: 12, color: color),
    );
  }

  Widget _buildMessageContent() {
    switch (message.type) {
      case 'STICKER':
        final name = message.stickerName ?? '';
        final colors = [
          AppColors.cyberPink,
          AppColors.iceCyan,
          AppColors.neonLime,
          AppColors.electricPurple
        ];
        int hash = name.hashCode;
        final color = colors[hash.abs() % colors.length];
        return Container(
          decoration: BoxDecoration(
            color: color.withOpacity(0.2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color, width: 2),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(name,
              style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  color: Colors.white)),
        );
      case 'VOICE':
        return VoiceBubbleWidget(
          message: message,
          isMe: message.isMe,
          isPlaying: activePlayPath == message.audioPath,
          playbackProgress:
              activePlayPath == message.audioPath ? playbackProgress : 0.0,
          onPlay: onPlayAudio,
        );
      case 'IMAGE':
      case 'VIDEO':
      case 'AUDIO':
        final url = message.textContent ?? '';
        final dataUri = url.startsWith('data:image/');
        final isNetwork =
            url.startsWith('http://') || url.startsWith('https://');
        if (dataUri || isNetwork) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: dataUri
                ? Image.memory(base64Decode(url.split(',').last),
                    width: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image,
                        color: Colors.white38, size: 40))
                : Image.network(url,
                    width: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image,
                        color: Colors.white38, size: 40)),
          );
        }
        return Text(message.textContent ?? '',
            style: const TextStyle(fontSize: 14, color: Colors.white));
      default:
        return Text(message.getCleanText() ?? message.textContent ?? '',
            style: const TextStyle(fontSize: 14, color: Colors.white));
    }
  }
}

// ── Swipe to Reply Wrapper ────────────────────────────────────────────────

class _SwipeToReplyWrapper extends StatefulWidget {
  const _SwipeToReplyWrapper(
      {required this.child, this.onSwipe, this.enabled = true});
  final Widget child;
  final VoidCallback? onSwipe;
  final bool enabled;

  @override
  State<_SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<_SwipeToReplyWrapper> {
  double _dragOffset = 0.0;
  final double _maxDrag = 60.0;
  bool _isDragging = false;
  bool _triggered = false;

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    setState(() {
      _isDragging = true;
      _triggered = false;
    });
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    setState(() {
      _dragOffset += details.delta.dx;
      if (_dragOffset < 0) _dragOffset = 0;
      if (_dragOffset >= _maxDrag) {
        _dragOffset = _maxDrag;
        if (!_triggered) {
          _triggered = true;
          widget.onSwipe?.call();
        }
      }
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_dragOffset > _maxDrag * 0.5 && !_triggered) {
      widget.onSwipe?.call();
    }
    setState(() {
      _isDragging = false;
      _dragOffset = 0.0;
    });
  }

  void _onHorizontalDragCancel() {
    setState(() {
      _isDragging = false;
      _dragOffset = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (widget.enabled && widget.onSwipe != null)
          ? _onHorizontalDragStart
          : null,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      child: Stack(
        children: [
          Positioned(
            left: 20,
            top: 0,
            bottom: 0,
            child: Opacity(
              opacity: (_dragOffset / _maxDrag).clamp(0.0, 1.0),
              child: const Icon(Icons.reply, color: Colors.white54, size: 24),
            ),
          ),
          AnimatedContainer(
            duration:
                _isDragging ? Duration.zero : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(_dragOffset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
