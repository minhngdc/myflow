import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Gửi chữ hoặc ảnh sang app khác (Zalo, Messenger…) qua bảng Chia sẻ của hệ thống.
/// MyFlow không gửi, không lưu và không đọc lại tin: hệ điều hành chuyển thẳng sang app người dùng chọn.
class OutboundShare {
  /// Trả về false nếu máy không mở được bảng Chia sẻ; khi đó chữ đã được chép vào bộ nhớ tạm.
  static Future<bool> text(String text, {String? subject}) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text, subject: subject));
      return true;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      return false;
    }
  }

  /// Gửi một ảnh (thẻ lịch tuần) kèm chú thích.
  static Future<bool> image(String path, {String? text}) async {
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'image/png')], text: text));
      return true;
    } catch (_) {
      return false;
    }
  }
}
