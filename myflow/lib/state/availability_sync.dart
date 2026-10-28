import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/app_data.dart';
import '../data/repo.dart';
import '../services/api/api_client.dart';
import '../services/api/availability_api.dart';
import 'account.dart';
import 'providers.dart';

/// Không có quyền local theo account/group thì tuyệt đối không tính/gửi bitmap.
Future<void> syncAuthorizedAvailability(
    AppData data, Repo repo, ApiClient client, int userId,
    {required bool Function() stillAuthorized}) async {
  final prefix = 'availability_scope_${userId}_';
  for (final setting
      in data.settings.entries.where((e) => e.key.startsWith(prefix))) {
    if (!stillAuthorized()) return;
    final groupId = int.tryParse(setting.key.substring(prefix.length));
    if (groupId == null ||
        data.settings['availability_enabled_${userId}_$groupId'] != '1') {
      continue;
    }
    final ids = (jsonDecode(setting.value) as List).whereType<String>().toSet();
    final api = AvailabilityApi(client, groupId);
    final mine = await api.mine();
    if (!stillAuthorized()) return;
    // Server-side revoke or removed membership cannot be overridden by automatic retry.
    if (mine['consent'] != true) continue;
    final now = DateTime.now().toUtc();
    final start = DateTime.fromMillisecondsSinceEpoch(
        (now.millisecondsSinceEpoch ~/ 1800000 + 1) * 1800000,
        isUtc: true);
    final snapshot = AvailabilitySnapshot.fromLocal(
        data, start, start.add(const Duration(days: 7)),
        consent: true, eventIds: ids);
    if (mine['bitmap'] == snapshot.bitmap &&
        DateTime.tryParse('${mine['window_start']}') == start &&
        (DateTime.tryParse('${mine['expires_at']}')?.isAfter(now) ?? false)) {
      continue;
    }
    final fresh = await repo.loadAll();
    if (!stillAuthorized() ||
        fresh.settings['availability_enabled_${userId}_$groupId'] != '1' ||
        fresh.settings[setting.key] != setting.value) {
      return;
    }
    await api.publish(snapshot, (mine['version'] as num).toInt());
  }
}

/// Debounce mọi thay đổi SQLite; giới hạn retry, không bật quyền trong nền.
final availabilitySyncProvider = Provider<void>((ref) {
  Timer? debounce;
  bool running = false, dirty = false, disposed = false;
  int retry = 0;
  Future<void> sync() async {
    if (disposed) return;
    final userId = ref.read(authProvider).user?.id;
    if (userId == null || running || !ref.read(authProvider).canSync) return;
    running = true;
    dirty = false;
    try {
      final repo = await ref.read(repoProvider.future);
      if (disposed) return;
      final data = await repo.loadAll();
      if (disposed || ref.read(authProvider).user?.id != userId) return;
      await syncAuthorizedAvailability(
          data, repo, ref.read(apiClientProvider), userId,
          stillAuthorized: () =>
              !disposed && ref.read(authProvider).user?.id == userId);
      retry = 0;
    } on ApiException {
      if (!disposed && retry < 3) {
        retry++;
        debounce = Timer(Duration(seconds: 15 * retry), sync);
      }
    } finally {
      running = false;
      if (dirty && !disposed) {
        debounce?.cancel();
        debounce = Timer(const Duration(seconds: 2), sync);
      }
    }
  }

  void schedule() {
    dirty = true;
    debounce?.cancel();
    retry = 0;
    debounce = Timer(const Duration(seconds: 2), sync);
  }

  ref.listen(appDataProvider, (_, next) {
    if (next.hasValue) schedule();
  });
  ref.listen(authProvider, (_, next) {
    if (next.canSync) {
      schedule();
    } else {
      debounce?.cancel();
    }
  });
  ref.onDispose(() {
    disposed = true;
    debounce?.cancel();
  });
});
