import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Khoá app bằng mã PIN 4 số. Chỉ lưu bản băm SHA-256 kèm muối trong cài đặt trên máy;
/// không có máy chủ nên quên mã thì chỉ còn cách xoá dữ liệu app.
class AppLock {
  static const int length = 4;

  /// Khoá lại khi app ở nền lâu hơn khoảng này.
  static const Duration relockAfter = Duration(minutes: 1);

  static bool enabled(Map<String, String> settings) => (settings['pin_hash'] ?? '').isNotEmpty;

  static String newSalt() {
    final r = Random.secure();
    return base64Url.encode(List<int>.generate(12, (_) => r.nextInt(256)));
  }

  static String hash(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  static bool verify(Map<String, String> settings, String pin) {
    final h = settings['pin_hash'];
    final salt = settings['pin_salt'] ?? '';
    return h != null && h.isNotEmpty && hash(pin, salt) == h;
  }
}
