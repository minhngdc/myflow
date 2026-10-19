import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_data.dart';
import '../../services/home_widget_service.dart';
import '../../services/notification_service.dart';
import '../../services/share_service.dart';
import '../../state/providers.dart';
import '../calendar/calendar_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/groups_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';
import '../today/today_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  static const _titles = ['Hôm nay', 'Lịch', 'Nhóm', 'Việc'];
  int _tab = 0;
  final ShareService _share = ShareService();
  StreamSubscription<List<SharedInput>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _share.stream().listen((inputs) {
      _handleShared(inputs);
    }, onError: (Object e) {});
    _initShare();
    _initReminders();
  }

  Future<void> _initReminders() async {
    try {
      await ref.read(notificationServiceProvider).requestPermission();
      await _syncReminders(await ref.read(appDataProvider.future));
    } catch (_) {}
  }

  /// Lên lịch lại nhắc nhở và cập nhật widget mỗi khi dữ liệu đổi.
  Future<void> _syncReminders(AppData data) async {
    try {
      await ref.read(homeWidgetServiceProvider).update(data);
    } catch (_) {}
    try {
      final repo = await ref.read(repoProvider.future);
      await ReminderSync(ref.read(notificationServiceProvider))
          .sync(data, repo.setSetting);
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _initShare() async {
    try {
      final initial = await _share.initial();
      await _handleShared(initial);
    } catch (_) {}
  }

  /// Ảnh hoặc chữ chia sẻ từ app khác (Zalo, Ảnh…) vào MyFlow.
  Future<void> _handleShared(List<SharedInput> inputs) async {
    if (inputs.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final capture = ref.read(captureProvider);
    var count = 0;
    try {
      for (final i in inputs) {
        final path = i.imagePath;
        final text = i.text;
        if (path != null) count += await capture.fromImage(path);
        if (text != null) count += await capture.fromText(text);
      }
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('Không đọc được nội dung chia sẻ: $e')));
      return;
    }
    showCaptureResult(messenger, navigator, count);
  }

  void _openReview() {
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => const ReviewScreen()));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppData>>(
        appDataProvider, (_, next) => next.whenData(_syncReminders));
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, st) =>
          Scaffold(body: Center(child: Text('Không mở được dữ liệu: $e'))),
      data: (data) {
        if (!data.onboarded) return const OnboardingScreen();
        final pending = data.pending.length;
        return Scaffold(
          appBar: AppBar(
            title: Text(_titles[_tab]),
            actions: [
              IconButton(
                tooltip: 'Thêm ảnh',
                icon: const Icon(Icons.add_photo_alternate_outlined),
                onPressed: () => pickAndCapture(context, ref),
              ),
              IconButton(
                tooltip: 'Gõ nhanh',
                icon: const Icon(Icons.edit_note),
                onPressed: () => showQuickAddSheet(context, ref),
              ),
              IconButton(
                tooltip: 'Cài đặt',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ],
          ),
          body: IndexedStack(
            index: _tab,
            children: const [
              TodayScreen(),
              CalendarScreen(),
              GroupsScreen(),
              TasksScreen()
            ],
          ),
          floatingActionButton: pending == 0
              ? null
              : FloatingActionButton.extended(
                  onPressed: _openReview,
                  icon: Badge(
                      label: Text('$pending'), child: const Icon(Icons.swipe)),
                  label: const Text('Duyệt nhanh'),
                ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.today_outlined), label: 'Hôm nay'),
              NavigationDestination(
                  icon: Icon(Icons.calendar_view_week_outlined), label: 'Lịch'),
              NavigationDestination(
                  icon: Icon(Icons.groups_outlined), label: 'Nhóm'),
              NavigationDestination(icon: Icon(Icons.checklist), label: 'Việc'),
            ],
          ),
        );
      },
    );
  }
}
