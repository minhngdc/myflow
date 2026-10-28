import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_data.dart';
import '../data/db.dart';
import '../data/repo.dart';
import '../data/seed.dart';
import '../domain/models.dart';
import '../features/capture/capture_controller.dart';

final repoProvider = FutureProvider<Repo>((ref) async {
  final db = await AppDb.open();
  final repo = Repo(db);
  await seedIfNeeded(repo);
  return repo;
});

/// Toàn bộ dữ liệu cho UI. Sau khi ghi DB: ref.invalidate(appDataProvider).
final appDataProvider = FutureProvider<AppData>((ref) async {
  final repo = await ref.watch(repoProvider.future);
  return repo.loadAll();
});

final captureProvider = Provider<CaptureController>((ref) => CaptureController(ref));

final repliesProvider = FutureProvider.family<List<ReplyRecord>, String>((ref, askId) async {
  final repo = await ref.watch(repoProvider.future);
  return repo.replies(askId);
});

/// Mã đã phát (H2), đọc lại mỗi khi dữ liệu đổi.
final issuedCodesProvider = FutureProvider<List<IssuedCode>>((ref) async {
  ref.watch(appDataProvider);
  final repo = await ref.watch(repoProvider.future);
  return repo.issuedCodes();
});

/// Bốn tab của khung chính (V15 mục 2).
abstract final class Tabs {
  static const today = 0;
  static const calendar = 1;
  static const tasks = 2;
  static const groups = 3;
}

/// Tab đang mở ở khung chính (xem [Tabs]).
class HomeTab extends Notifier<int> {
  @override
  int build() => 0;

  void go(int i) => state = i;
}

final homeTabProvider = NotifierProvider<HomeTab, int>(HomeTab.new);

/// Sau onboarding: mở ngay bảng chọn ảnh lịch đầu tiên.
class PendingCapture extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) => state = v;
}

final pendingCaptureProvider = NotifierProvider<PendingCapture, bool>(PendingCapture.new);

/// Yêu cầu mở Lịch ở một chế độ xem ('week' | 'day' | 'month' | 'agenda').
class CalendarViewRequest extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? v) => state = v;
}

final calendarViewRequest = NotifierProvider<CalendarViewRequest, String?>(CalendarViewRequest.new);

/// Đang đọc ảnh hoặc chữ chia sẻ (OCR): nhân vật N8 ở Hôm nay chuyển sang tư thế "Đọc ảnh".
class Reading extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) => state = v;
}

final readingProvider = NotifierProvider<Reading, bool>(Reading.new);

/// Ăn mừng 3 giây (N8): hộp duyệt về 0 hoặc chuỗi chạm mốc. Lưu thời điểm hết ăn mừng.
class Celebrate extends Notifier<DateTime?> {
  Timer? _timer;

  @override
  DateTime? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  /// Nhân vật ăn mừng 3 giây rồi tự về trạng thái tính từ dữ liệu.
  void fire() {
    state = DateTime.now().add(const Duration(seconds: 3));
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), clear);
  }

  void clear() {
    _timer?.cancel();
    state = null;
  }

  bool get active => state != null && DateTime.now().isBefore(state!);
}

final celebrateProvider = NotifierProvider<Celebrate, DateTime?>(Celebrate.new);
