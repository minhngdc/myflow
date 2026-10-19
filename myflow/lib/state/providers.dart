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

/// Mã lịch đã phát (F4), đọc lại mỗi khi dữ liệu đổi.
final issuedCodesProvider = FutureProvider<List<IssuedCode>>((ref) async {
  ref.watch(appDataProvider);
  final repo = await ref.watch(repoProvider.future);
  return repo.issuedCodes();
});

/// Tab đang mở ở khung chính (0 Hôm nay, 1 Lịch, 2 Nhóm, 3 Việc).
class HomeTab extends Notifier<int> {
  @override
  int build() => 0;

  void go(int i) => state = i;
}

final homeTabProvider = NotifierProvider<HomeTab, int>(HomeTab.new);

/// Sau onboarding: mở ngay bảng chọn ảnh đầu tiên (thời khoá biểu, bảng ca).
class PendingCapture extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) => state = v;
}

final pendingCaptureProvider = NotifierProvider<PendingCapture, bool>(PendingCapture.new);

/// Phiên này đã mở khoá PIN chưa (đặt PIN mới cũng tính là đã mở). Về nền lâu thì khoá lại.
class AppUnlocked extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) => state = v;
}

final appUnlockedProvider = NotifierProvider<AppUnlocked, bool>(AppUnlocked.new);
