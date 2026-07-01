import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/chat_provider.dart';
import '../providers/typing_provider.dart';
import '../../voice/providers/audio_provider.dart';
import '../../home/providers/home_provider.dart';
import '../../../core/theme/app_colors.dart';
import 'widgets/vibe_top_app_bar.dart';
import 'widgets/contact_carousel.dart';
import 'widgets/message_bubble.dart';
import 'widgets/sticker_drawer.dart';
import 'widgets/control_deck.dart';
import 'widgets/onboarding_placeholder.dart';
import 'widgets/typing_indicator.dart';
import '../../../shared/models/message_model.dart';

/// Main chat screen — orchestrates all chat widgets.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _textCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _showStickerDrawer = false;
  bool _autoScrolled = false;

  int? _editingMessageId;
  int? _replyingToMessageId;

  Timer? _typingStopTimer;

  @override
  void initState() {
    super.initState();
    _textCtrl.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final notifier = ref.read(typingProvider.notifier);
    notifier.onUserTyping();

    // Debounce: broadcast stop after 2s of no new characters
    _typingStopTimer?.cancel();
    _typingStopTimer = Timer(const Duration(seconds: 2), () {
      notifier.onUserStoppedTyping();
    });
  }

  @override
  void dispose() {
    final notifier = ref.read(chatProvider.notifier);
    _typingStopTimer?.cancel();
    ref.read(typingProvider.notifier).onUserStoppedTyping();
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
    Future.microtask(() => notifier.clearSelectedContact());
  }

  void _scrollToBottom() {
    void scrollUntilStable() {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if ((_scrollCtrl.offset - target).abs() > 0.5) {
        _scrollCtrl.jumpTo(target);
        WidgetsBinding.instance.addPostFrameCallback((_) => scrollUntilStable());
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
    ref.read(typingProvider.notifier).onUserStoppedTyping();
    _textCtrl.clear();
    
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
      builder: (context) {
        final isOwn = msg.isMe;
        final age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(msg.timestamp));
        final canEdit = isOwn && age.inHours < 2 && msg.type == 'TEXT';
        final canDeleteEveryone = isOwn && (age.inHours < 2 || msg.status != 'read');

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
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.reply, color: Colors.white),
                title: const Text('Reply', style: TextStyle(color: Colors.white)),
                onTap: () {
                  context.pop();
                  setState(() => _replyingToMessageId = msg.id);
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

    // Auto-scroll when new messages arrive
    ref.listen<ChatState>(chatProvider, (prev, next) {
      if (prev?.messages.length != next.messages.length) {
        _scrollToBottom();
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
                            onPlayAudio: () => ref.read(chatProvider.notifier).playMessageAudio(msg),
                            playbackProgress: audioState.playbackProgress,
                            activePlayPath: audioState.activePlayPath,
                            onLongPress: () => _showMessageMenu(msg),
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

              // ── Sticker Drawer ────────────────────────────────────
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: _showStickerDrawer
                    ? StickerDrawer(onStickerSelected: _sendSticker)
                    : const SizedBox.shrink(),
              ),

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
                      GestureDetector(
                        onTap: () {
                          setState(() => _editingMessageId = null);
                          _textCtrl.clear();
                        },
                        child: const Icon(Icons.close, color: Colors.white54, size: 16),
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
                      GestureDetector(
                        onTap: () {
                          setState(() => _replyingToMessageId = null);
                        },
                        child: const Icon(Icons.close, color: Colors.white54, size: 16),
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
        ],
      ),
    );
  }
}


