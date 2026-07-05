import 'dart:convert';
import 'package:universal_io/io.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/logger_service.dart';

enum MediaType { image, video, audio, unknown }

class MediaPreviewScreen extends StatefulWidget {
  const MediaPreviewScreen({
    super.key,
    required this.mediaUrl,
    this.mediaType,
    this.tag,
  });

  final String mediaUrl;
  final MediaType? mediaType;
  final String? tag;

  static Future<void> show(
    BuildContext context,
    String mediaUrl, {
    MediaType? mediaType,
    String? tag,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (context, _, __) => MediaPreviewScreen(
          mediaUrl: mediaUrl,
          mediaType: mediaType,
          tag: tag,
        ),
        transitionsBuilder: (context, animation, _, child) {
          return FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
            child: ScaleTransition(
              scale: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }

  @override
  State<MediaPreviewScreen> createState() => _MediaPreviewScreenState();
}

class _MediaPreviewScreenState extends State<MediaPreviewScreen> {
  bool _downloading = false;
  String? _savedPath;
  VideoPlayerController? _videoController;
  AudioPlayer? _audioPlayer;
  bool _isPlaying = false;
  bool _initialized = false;

  MediaType get _detectedType =>
      widget.mediaType ?? _detectMediaType(widget.mediaUrl);

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    if (_initialized) return;
    _initialized = true;

    final type = _detectedType;
    if (type == MediaType.video && !widget.mediaUrl.startsWith('data:')) {
      try {
        _videoController = VideoPlayerController.networkUrl(
          Uri.parse(widget.mediaUrl),
        );
        await _videoController!.initialize();
        _videoController!.setLooping(true);
        if (mounted) setState(() {});
      } catch (e) {
        LoggerService.e('MediaPreview', 'Video init error', e);
      }
    } else if (type == MediaType.audio && !widget.mediaUrl.startsWith('data:')) {
      try {
        _audioPlayer = AudioPlayer();
        await _audioPlayer!.setUrl(widget.mediaUrl);
        _audioPlayer!.playerStateStream.listen((state) {
          if (mounted) {
            setState(() => _isPlaying = state.playing);
          }
        });
        if (mounted) setState(() {});
      } catch (e) {
        LoggerService.e('MediaPreview', 'Audio init error', e);
      }
    }
  }

  @override
  void dispose() {
    _videoController?.pause();
    _videoController?.dispose();
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    super.dispose();
  }

  static MediaType _detectMediaType(String url) {
    final lower = url.toLowerCase();
    if (lower.startsWith('data:image/')) return MediaType.image;
    if (lower.startsWith('data:video/')) return MediaType.video;
    if (lower.startsWith('data:audio/')) return MediaType.audio;

    final ext = _getExtension(url).toLowerCase();
    const imageExts = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg', 'ico', 'tiff', 'tif', 'heic', 'heif'];
    const videoExts = ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'm4v', 'flv', 'wmv', 'ts', 'ogv'];
    const audioExts = ['mp3', 'wav', 'ogg', 'aac', 'flac', 'wma', 'm4a', 'opus', 'aiff', 'alac', 'amr'];

    if (imageExts.contains(ext)) return MediaType.image;
    if (videoExts.contains(ext)) return MediaType.video;
    if (audioExts.contains(ext)) return MediaType.audio;
    return MediaType.unknown;
  }

  @override
  Widget build(BuildContext context) {
    final type = _detectedType;

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.95),
      body: Stack(
        children: [
          Center(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
              onTap: () {
                if (type == MediaType.video && _videoController != null) {
                  setState(() {
                    if (_videoController!.value.isPlaying) {
                      _videoController!.pause();
                    } else {
                      _videoController!.play();
                    }
                  });
                }
              },
              child: InteractiveViewer(
                maxScale: type == MediaType.image ? 5.0 : 1.0,
                child: _buildMedia(type),
              ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 8,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 28),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 8,
            child: _buildDownloadButton(),
          ),
          if (_savedPath != null)
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 40,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.electricPurple.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Saved to downloads',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDownloadButton() {
    if (_downloading) {
      return Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black54),
        child: const Padding(
          padding: EdgeInsets.all(10),
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    return IconButton(
      icon: const Icon(Icons.download, color: Colors.white, size: 28),
      onPressed: _downloadMedia,
    );
  }

  Widget _buildMedia(MediaType type) {
    switch (type) {
      case MediaType.image:
        return _buildImage();
      case MediaType.video:
        return _buildVideo();
      case MediaType.audio:
        return _buildAudio();
      case MediaType.unknown:
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.insert_drive_file, color: Colors.white38, size: 64),
            SizedBox(height: 12),
            Text(
              'Unknown media type',
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
          ],
        );
    }
  }

  Widget _buildImage() {
    final url = widget.mediaUrl;
    if (url.startsWith('data:image/')) {
      try {
        final data = url.split(',').last;
        final bytes = base64Decode(data);
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white24, size: 64),
          ),
        );
      } catch (_) {
        return const Icon(Icons.broken_image, color: Colors.white24, size: 64);
      }
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.contain,
          placeholder: (_, __) => const Center(
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
          ),
          errorWidget: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white24, size: 64),
        ),
      );
    }
    return const Icon(Icons.broken_image, color: Colors.white24, size: 64);
  }

  Widget _buildVideo() {
    if (_videoController == null || !_videoController!.value.isInitialized) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
            SizedBox(height: 12),
            Text('Loading video...', style: TextStyle(color: Colors.white54)),
          ],
        ),
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: _videoController!.value.aspectRatio,
            child: VideoPlayer(_videoController!),
          ),
        ),
        Icon(
          _videoController!.value.isPlaying ? Icons.pause_circle : Icons.play_circle,
          color: Colors.white.withValues(alpha: 0.7),
          size: 56,
        ),
      ],
    );
  }

  Widget _buildAudio() {
    return Container(
      width: 300,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppColors.surface1.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.electricPurple.withValues(alpha: 0.3),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _isPlaying ? Icons.audiotrack : Icons.music_note,
              color: Colors.white,
              size: 40,
            ),
          ),
          const SizedBox(height: 20),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
            onTap: () {
              if (_audioPlayer != null) {
                if (_isPlaying) {
                  _audioPlayer!.pause();
                } else {
                  _audioPlayer!.play();
                }
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.electricPurple,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                _isPlaying ? Icons.pause : Icons.play_arrow,
                color: Colors.white,
                size: 32,
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadMedia() async {
    setState(() => _downloading = true);
    try {
      final url = widget.mediaUrl;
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
        } else {
          throw Exception('Download failed: HTTP ${response.statusCode}');
        }
      }

      setState(() {
        _savedPath = fileName;
        _downloading = false;
      });

      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _savedPath = null);
      });
    } catch (e) {
      setState(() => _downloading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }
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
