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

/// Tab đang mở ở khung chính (0 Hôm nay, 1 Lịch, 2 Nhóm).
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

/// Yêu cầu mở Lịch ở một chế độ xem ('week' | 'day' | 'month'), ví dụ từ menu "Tường ảnh tháng".
class CalendarViewRequest extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? v) => state = v;
}

final calendarViewRequest = NotifierProvider<CalendarViewRequest, String?>(CalendarViewRequest.new);

/// Ăn mừng 3 giây (N8): hộp duyệt về 0 hoặc chuỗi chạm mốc. Lưu thời điểm hết ăn mừng.
class Celebrate extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void fire() => state = DateTime.now().add(const Duration(seconds: 3));

  void clear() => state = null;

  bool get active => state != null && DateTime.now().isBefore(state!);
}

final celebrateProvider = NotifierProvider<Celebrate, DateTime?>(Celebrate.new);
