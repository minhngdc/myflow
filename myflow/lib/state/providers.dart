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
