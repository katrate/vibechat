import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/vibe_avatar.dart';
import '../../auth/providers/auth_provider.dart';
import '../../home/providers/home_provider.dart';
import '../providers/status_provider.dart';

class StatusCreateScreen extends ConsumerStatefulWidget {
  const StatusCreateScreen({super.key, this.repostData});
  final Map<String, dynamic>? repostData;

  @override
  ConsumerState<StatusCreateScreen> createState() => _StatusCreateScreenState();
}

class _StatusCreateScreenState extends ConsumerState<StatusCreateScreen> {
  String? _mediaBase64;
  String _mediaType = 'image';
  final _textOverlayCtrl = TextEditingController();
  Offset _textPosition = const Offset(20, 100);
  Color _textColor = Colors.white;
  double _textSize = 28;
  bool _showTextEditor = false;
  final List<String> _mentionedUids = [];
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    if (widget.repostData != null) {
      _mediaBase64 = widget.repostData!['mediaUrl'];
      _mediaType = widget.repostData!['mediaType'] ?? 'image';
    }
  }

  @override
  void dispose() {
    _textOverlayCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (xFile == null) return;

    final bytes = await xFile.readAsBytes();
    final b64 = base64Encode(bytes);
    final ext = xFile.path.split('.').last.toLowerCase();
    final mime = ext == 'png' ? 'png' : 'jpeg';

    setState(() {
      _mediaBase64 = 'data:image/$mime;base64,$b64';
      _mediaType = 'image';
    });
  }

  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final xFile = await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 60));
    if (xFile == null) return;

    final bytes = await xFile.readAsBytes();
    final b64 = base64Encode(bytes);

    setState(() {
      _mediaBase64 = 'data:video/mp4;base64,$b64';
      _mediaType = 'video';
    });
  }

  void _showMentionPicker() {
    final contactsAsync = ref.read(contactsProvider.future);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131524),
      builder: (ctx) {
        return FutureBuilder(
          future: contactsAsync,
          builder: (ctx, snap) {
            final contacts = snap.data ?? [];
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Mention friends', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const Divider(color: Colors.white12),
                SizedBox(
                  height: 300,
                  child: ListView.builder(
                    itemCount: contacts.length,
                    itemBuilder: (ctx, i) {
                      final c = contacts[i];
                      final mentionKey = '${c.uid}|${c.name}';
                      final mentioned = _mentionedUids.contains(mentionKey);
                      return ListTile(
                        leading: VibeAvatar(avatar: c.avatar, size: 40, fontSize: 24),
                        title: Text(c.name, style: const TextStyle(color: Colors.white, fontSize: 14)),
                        trailing: mentioned
                            ? const Icon(Icons.check_circle, color: AppColors.neonLime, size: 20)
                            : const Icon(Icons.add_circle_outline, color: Colors.grey, size: 20),
                        onTap: () {
                          setState(() {
                            if (mentioned) {
                              _mentionedUids.remove(mentionKey);
                            } else {
                              _mentionedUids.add(mentionKey);
                            }
                          });
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _postStatus() async {
    if (_mediaBase64 == null) return;
    setState(() => _isUploading = true);

    try {
      final created = await ref.read(statusProvider.notifier).createStatus(
        mediaUrl: _mediaBase64!,
        mediaType: _mediaType,
        textOverlay: _textOverlayCtrl.text,
        textStyleJson: jsonEncode({
          'color': _textColor.toARGB32().toRadixString(16),
          'size': _textSize,
          'x': _textPosition.dx,
          'y': _textPosition.dy,
          if (widget.repostData != null) 'repostData': widget.repostData,
        }),
        mentions: _mentionedUids,
      );

      if (!created && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to post status. Check your connection and try again.'),
            backgroundColor: Colors.redAccent,
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }

      if (_mentionedUids.isNotEmpty && context.mounted) {
        final currentUser = ref.read(currentUserProvider);
        try {
          await Supabase.instance.client.functions.invoke(
            'status-notify',
            method: HttpMethod.post,
            body: {
              'mentioned_uids': _mentionedUids,
              'sender_name': currentUser?.fullDisplayName ?? 'Someone',
            },
          );
        } catch (_) {}
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Status posted!'), duration: Duration(seconds: 2)),
        );
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cosmicVoid,
      appBar: AppBar(
        backgroundColor: AppColors.cosmicVoid,
        title: const Text('Add Status', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        actions: [
          if (_mediaBase64 != null)
            TextButton(
              onPressed: _isUploading ? null : _postStatus,
              child: _isUploading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Share', style: TextStyle(color: AppColors.neonLime, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: _mediaBase64 == null ? _buildPickerGrid() : _buildEditor(),
    );
  }

  Widget _buildPickerGrid() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: _pickMedia,
            child: Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                color: const Color(0xFF1B1D30),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.electricPurple.withValues(alpha: 0.5)),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo, color: AppColors.neonLime, size: 36),
                  SizedBox(height: 8),
                  Text('Photo', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: _pickVideo,
            child: Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                color: const Color(0xFF1B1D30),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.cyberPink.withValues(alpha: 0.5)),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.videocam, color: AppColors.cyberPink, size: 36),
                  SizedBox(height: 8),
                  Text('Video', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor() {
    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  if (_mediaBase64 != null)
                    widget.repostData != null
                        ? _buildRepostFrame()
                        : Image.memory(
                            base64Decode(_mediaBase64!.split(',').last),
                            fit: BoxFit.contain,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (_, __, ___) => const Center(child: Text('Failed to load', style: TextStyle(color: Colors.white))),
                          ),
                  if (_textOverlayCtrl.text.isNotEmpty)
                    Positioned(
                      left: _textPosition.dx,
                      top: _textPosition.dy,
                      child: GestureDetector(
                        onPanUpdate: (d) => setState(() => _textPosition += d.delta),
                        child: Text(
                          _textOverlayCtrl.text,
                          style: TextStyle(
                            color: _textColor,
                            fontSize: _textSize,
                            fontWeight: FontWeight.w900,
                            shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_showTextEditor)
              Container(
                color: const Color(0xFF1B1D30),
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    TextField(
                      controller: _textOverlayCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      decoration: InputDecoration(
                        hintText: 'Type your text...',
                        hintStyle: const TextStyle(color: Colors.white38),
                        filled: true,
                        fillColor: const Color(0xFF131524),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _colorDot(Colors.white),
                        const SizedBox(width: 8),
                        _colorDot(AppColors.neonLime),
                        const SizedBox(width: 8),
                        _colorDot(AppColors.cyberPink),
                        const SizedBox(width: 8),
                        _colorDot(AppColors.electricPurple),
                        const SizedBox(width: 8),
                        _colorDot(Colors.yellowAccent),
                        const SizedBox(width: 8),
                        _colorDot(Colors.orangeAccent),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => setState(() => _textSize = (_textSize - 4).clamp(12, 72)),
                          child: const Icon(Icons.text_decrease, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => setState(() => _textSize = (_textSize + 4).clamp(12, 72)),
                          child: const Icon(Icons.text_increase, color: Colors.white, size: 20),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        Positioned(
          bottom: _showTextEditor ? 180 : 20,
          right: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _toolButton(Icons.text_fields, () => setState(() => _showTextEditor = !_showTextEditor)),
              const SizedBox(height: 12),
              _toolButton(Icons.alternate_email, _showMentionPicker),
            ],
          ),
        ),
      ],
    );
  }

  Widget _colorDot(Color c) {
    return GestureDetector(
      onTap: () => setState(() => _textColor = c),
      child: Container(
        width: 28, height: 28,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(color: _textColor == c ? Colors.white : Colors.transparent, width: 2),
        ),
      ),
    );
  }

  Widget _toolButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFF1B1D30).withValues(alpha: 0.9),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}
