import 'dart:developer' as dev;

/// Centralised logging service for Vibe Space.
///
/// In release builds, verbose logs are suppressed.
/// Use [LoggerService.d], [LoggerService.i], [LoggerService.e] throughout the app.
abstract final class LoggerService {
  // Flip to false in production
  static const bool _verbose = bool.fromEnvironment('VERBOSE_LOGS', defaultValue: true);

  static void d(String tag, String message) {
    if (_verbose) {
      dev.log('[$tag] $message', name: 'VIBE:DEBUG');
    }
  }

  static void i(String tag, String message) {
    dev.log('[$tag] $message', name: 'VIBE:INFO');
  }

  static void e(String tag, String message, [Object? error]) {
    dev.log(
      '[$tag] ERROR: $message',
      name: 'VIBE:ERROR',
      error: error,
    );
  }

  static void w(String tag, String message) {
    dev.log('[$tag] WARN: $message', name: 'VIBE:WARN');
  }
}
