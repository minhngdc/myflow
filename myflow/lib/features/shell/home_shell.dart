import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../data/app_data.dart';
import '../../services/home_widget_service.dart';
import '../../services/notification_service.dart';
import '../../services/share_service.dart';
import '../../state/providers.dart';
import '../calendar/calendar_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/groups_screen.dart';
import '../plan/plan_screen.dart';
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
          drawer: _MenuDrawer(
            tab: _tab,
            pending: pending,
            onTab: (i) {
              Navigator.pop(context);
              setState(() => _tab = i);
            },
            onReview: () {
              Navigator.pop(context);
              _openReview();
            },
            onPlan: () {
              Navigator.pop(context);
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PlanScreen()));
            },
            onSettings: () {
              Navigator.pop(context);
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
          ),
          appBar: AppBar(
            title: Text(_titles[_tab]),
            actions: [
              IconButton(
                tooltip: 'Thêm ảnh',
                icon: const Icon(LucideIcons.imagePlus),
                onPressed: () => pickAndCapture(context, ref),
              ),
              IconButton(
                tooltip: 'Gõ nhanh',
                icon: const Icon(LucideIcons.squarePen),
                onPressed: () => showQuickAddSheet(context, ref),
              ),
              IconButton(
                tooltip: 'Cài đặt',
                icon: const Icon(LucideIcons.settings),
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
                      label: Text('$pending'),
                      child: const Icon(LucideIcons.layers)),
                  label: const Text('Duyệt nhanh'),
                ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(LucideIcons.calendarDays),
                  selectedIcon: Icon(LucideIcons.calendarDays),
                  label: 'Hôm nay'),
              NavigationDestination(
                  icon: Icon(LucideIcons.calendarRange),
                  selectedIcon: Icon(LucideIcons.calendarRange),
                  label: 'Lịch'),
              NavigationDestination(
                  icon: Icon(LucideIcons.users),
                  selectedIcon: Icon(LucideIcons.users),
                  label: 'Nhóm'),
              NavigationDestination(
                  icon: Icon(LucideIcons.listChecks),
                  selectedIcon: Icon(LucideIcons.listChecks),
                  label: 'Việc'),
            ],
          ),
        );
      },
    );
  }
}

/// Menu chính: các tab, hộp duyệt, kế hoạch tuần và cài đặt.
class _MenuDrawer extends StatelessWidget {
  const _MenuDrawer({
    required this.tab,
    required this.pending,
    required this.onTab,
    required this.onReview,
    required this.onPlan,
    required this.onSettings,
  });
  final int tab;
  final int pending;
  final ValueChanged<int> onTab;
  final VoidCallback onReview;
  final VoidCallback onPlan;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(IconData icon, String label,
            {bool selected = false,
            int count = 0,
            required VoidCallback onTap}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: ListTile(
            selected: selected,
            selectedTileColor: theme.colorScheme.primaryContainer,
            selectedColor: theme.colorScheme.primary,
            leading: Icon(icon),
            title: Text(label),
            trailing: count > 0
                ? Text('$count',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant))
                : null,
            onTap: onTap,
          ),
        );
    return Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(children: [
                Image.asset('assets/images/logo.png',
                    height: 56, semanticLabel: 'MyFlow'),
              ]),
            ),
            item(LucideIcons.calendarDays, 'Hôm nay',
                selected: tab == 0, onTap: () => onTab(0)),
            item(LucideIcons.calendarRange, 'Lịch',
                selected: tab == 1, onTap: () => onTab(1)),
            item(LucideIcons.users, 'Nhóm',
                selected: tab == 2, onTap: () => onTab(2)),
            item(LucideIcons.listChecks, 'Việc',
                selected: tab == 3, onTap: () => onTab(3)),
            const Divider(height: 24, indent: 20, endIndent: 20),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text('Công cụ',
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: Brand.slate)),
            ),
            item(LucideIcons.layers, 'Duyệt nhanh',
                count: pending, onTap: onReview),
            item(LucideIcons.chartColumn, 'Kế hoạch tuần', onTap: onPlan),
            item(LucideIcons.settings, 'Cài đặt', onTap: onSettings),
          ],
        ),
      ),
    );
  }
}
