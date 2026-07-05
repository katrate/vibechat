import 'package:universal_io/io.dart';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'logger_service.dart';

class MediaDownloadService {
  static Future<String> downloadMedia(String url, String fileName) async {
    try {
      final bytes = await _fetchBytes(url);
      final dir = await getApplicationDocumentsDirectory();
      final sanitized = fileName.replaceAll(RegExp(r'[^\w\-_.]'), '_');
      final filePath = '${dir.path}/$sanitized';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      LoggerService.i('MediaDownloadService', 'Downloaded to $filePath');
      return filePath;
    } catch (e) {
      LoggerService.e('MediaDownloadService', 'Download failed', e);
      rethrow;
    }
  }

  static Future<Uint8List> _fetchBytes(String url) async {
    if (url.startsWith('data:image/')) {
      final data = url.split(',').last;
      return Uint8List.fromList(_base64Decode(data));
    }
    final response = await http.get(Uri.parse(url));
    if (response.statusCode == 200) {
      return response.bodyBytes;
    }
    throw Exception('Failed to download: HTTP ${response.statusCode}');
  }

  static List<int> _base64Decode(String data) {
    final normalized = data.replaceAll('-', '+').replaceAll('_', '/');
    switch (normalized.length % 4) {
      case 0:
      case 2:
        return _decodeBase64('$normalized==');
      case 3:
        return _decodeBase64('$normalized=');
      default:
        return _decodeBase64(normalized);
    }
  }

  static List<int> _decodeBase64(String padded) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    final result = <int>[];
    for (var i = 0; i < padded.length; i += 4) {
      if (padded[i + 2] == '=') {
        final a = chars.indexOf(padded[i]);
        final b = chars.indexOf(padded[i + 1]);
        result.add((a << 2) | (b >> 4));
        break;
      }
      if (padded[i + 3] == '=') {
        final a = chars.indexOf(padded[i]);
        final b = chars.indexOf(padded[i + 1]);
        final c = chars.indexOf(padded[i + 2]);
        result.add((a << 2) | (b >> 4));
        result.add(((b & 0x0f) << 4) | (c >> 2));
        break;
      }
      final a = chars.indexOf(padded[i]);
      final b = chars.indexOf(padded[i + 1]);
      final c = chars.indexOf(padded[i + 2]);
      final d = chars.indexOf(padded[i + 3]);
      result.add((a << 2) | (b >> 4));
      result.add(((b & 0x0f) << 4) | (c >> 2));
      result.add(((c & 0x03) << 6) | d);
    }
    return result;
  }

  static Future<void> downloadAndShare(String url, String fileName) async {
    try {
      final path = await downloadMedia(url, fileName);
      LoggerService.i('MediaDownloadService', 'File saved: $path');
    } catch (e) {
      LoggerService.e('MediaDownloadService', 'Download and share failed', e);
      rethrow;
    }
  }
}
