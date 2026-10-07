import 'package:flutter/material.dart';

/// Màu mang nghĩa: mỗi màu chỉ dùng cho một loại thông tin (xem mục 13 hồ sơ).
class FlowColors {
  static const ink = Color(0xFF1C2430);
  static const paper = Color(0xFFF4F6FA);
  static const klass = Color(0xFF2F6FEB); // buổi học
  static const shift = Color(0xFF1F8A99); // ca làm
  static const deadline = Color(0xFFE8871E); // hạn nộp, lịch thi
  static const group = Color(0xFF2E9E6A); // nhóm, câu trả lời "được"
  static const suggest = Color(0xFF7B5CD6); // gợi ý của app
  static const alert = Color(0xFFD64545); // quá tải, xung đột
}

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: FlowColors.klass, brightness: brightness);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  // TODO(TV1): thêm font Be Vietnam Pro qua google_fonts khi chốt giao diện.
  return base.copyWith(
    scaffoldBackgroundColor: brightness == Brightness.light ? FlowColors.paper : scheme.surface,
  );
}
