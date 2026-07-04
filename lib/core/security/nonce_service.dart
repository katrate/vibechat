import 'dart:math';

class NonceService {
  static String generateNonce() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static int timestamp() => DateTime.now().millisecondsSinceEpoch;
}
