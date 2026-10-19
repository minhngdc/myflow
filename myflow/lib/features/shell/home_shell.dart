import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../services/home_widget_service.dart';
import '../../services/notification_service.dart';
import '../../services/share_service.dart';
import '../../state/providers.dart';
import '../calendar/calendar_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/groups_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';
import '../today/today_screen.dart';
import '../widgets/ui.dart';
import 'app_drawer.dart';

/// Khung chính: 4 tab (Hôm nay · Lịch · Nhóm · Việc), nút "+" tròn để thêm nhanh,
/// hộp duyệt có số đếm ở thanh trên của mọi tab.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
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
      await _onData(await ref.read(appDataProvider.future));
    } catch (_) {}
  }

  /// Lên lịch lại nhắc nhở và widget mỗi khi dữ liệu đổi.
  Future<void> _onData(AppData data) async {
    try {
      final repo = await ref.read(repoProvider.future);
      await ReminderSync(ref.read(notificationServiceProvider)).sync(data, repo.setSetting);
    } catch (_) {}
    await HomeWidgetService.update(data);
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
    await ref.read(appDataProvider.future);
    if (!mounted) return;
    final texts = <String>[];
    final images = <String>[];
    for (final i in inputs) {
      if (i.imagePath != null) images.add(i.imagePath!);
      if (i.text != null && i.text!.trim().isNotEmpty) texts.add(i.text!);
    }
    // Mã MyFlow dán qua Chia sẻ → xử lý như quét mã.
    final codes = texts.where((t) => RegExp(r'MF[ARWD][12]\.').hasMatch(t)).toList();
    for (final c in codes) {
      await handleScannedCode(context, ref, c);
    }
    texts.removeWhere(codes.contains);
    if (!mounted) return;
    await runCapture(context, ref, images: images, texts: texts);
  }

  static const _titles = ['Hôm nay', 'Lịch', 'Nhóm', 'Việc'];

  String? _subtitle(int tab, AppData data) {
    final now = DateTime.now();
    switch (tab) {
      case 0:
        return '${weekdayName(now)}, ${dm(now)}';
      case 2:
        return data.teams.isEmpty ? null : '${data.teams.length} nhóm';
      case 3:
        final open = data.myTasks.where((t) => !t.done).length;
        return open == 0 ? 'Đã xong hết' : '$open việc chưa xong';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppData>>(appDataProvider, (_, next) => next.whenData(_onData));
    final async = ref.watch(appDataProvider);
    final tab = ref.watch(homeTabProvider);
    return async.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, st) => Scaffold(body: ErrorView(e)),
      data: (data) {
        if (ref.read(pendingCaptureProvider)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !ref.read(pendingCaptureProvider)) return;
            ref.read(pendingCaptureProvider.notifier).set(false);
            if (data.profile == 'office') {
              pushScreen(context, const PhoneCalendarScreen());
            } else {
              pickAndCapture(context, ref);
            }
          });
        }
        final p = context.flow;
        final pending = data.pending.length;
        final now = DateTime.now();
        final week = data.occurrences(startOfWeek(now), addDays(startOfWeek(now), 7));
        final clashes =
            ConflictDetector().find(week).where((c) => c.reason == 'overlap' && c.b.end.isAfter(now)).length;
        final groupBadge = data.inboxInvites.length +
            ConflictDetector.meetingClashes(data.occurrences(now, addDays(dateOnly(now), 14))).length;
        final overdue = data.myTasks.where((t) => !t.done && t.due != null && t.due!.isBefore(now)).length;
        final sub = _subtitle(tab, data);
        Widget nav(IconData icon, String label, int badge) => NavigationDestination(
              icon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: Icon(icon)),
              label: label,
            );
        return Scaffold(
          drawer: AppDrawer(data: data),
          appBar: AppBar(
            leading: Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Mở menu',
                icon: const Icon(LucideIcons.menu),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_titles[tab], style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                if (sub != null)
                  Text(sub,
                      style: TextStyle(
                          fontFamily: flowBodyFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: p.ink3)),
              ],
            ),
            actions: [
              IconButton(
                tooltip: pending == 0 ? 'Hộp duyệt' : 'Hộp duyệt: $pending mục chờ',
                icon: Badge(
                  isLabelVisible: pending > 0,
                  label: Text('$pending'),
                  child: const Icon(LucideIcons.inbox),
                ),
                onPressed: () => pushScreen(context, const ReviewScreen()),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10, left: 2),
                child: InkResponse(
                  radius: 22,
                  onTap: () => pushScreen(context, const SettingsScreen()),
                  child: Semantics(
                    button: true,
                    label: 'Cài đặt',
                    child: LetterAvatar(data.myName, size: 34, solid: true),
                  ),
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: tab,
            children: const [TodayScreen(), CalendarScreen(), GroupsScreen(), TasksScreen()],
          ),
          floatingActionButton: FloatingActionButton(
            heroTag: 'add-fab',
            tooltip: tab == 2 ? 'Hẹn nhóm' : 'Thêm nhanh',
            onPressed: () => tab == 2 ? showGroupActions(context, ref) : showQuickAddSheet(context, ref),
            child: Icon(tab == 2 ? LucideIcons.calendarPlus : LucideIcons.plus, size: 28),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => ref.read(homeTabProvider.notifier).go(i),
              destinations: [
                nav(LucideIcons.sun, 'Hôm nay', 0),
                nav(LucideIcons.calendarDays, 'Lịch', clashes),
                nav(LucideIcons.usersRound, 'Nhóm', groupBadge),
                nav(LucideIcons.squareCheckBig, 'Việc', overdue),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Số tuần ISO 8601.
int isoWeek(DateTime d) {
  final thursday = DateTime(d.year, d.month, d.day - (d.weekday - 1) + 3);
  final firstThursday = DateTime(thursday.year, 1, 4);
  final weekOneMonday = DateTime(firstThursday.year, 1, 4 - (firstThursday.weekday - 1));
  return 1 + DateTime(thursday.year, thursday.month, thursday.day).difference(weekOneMonday).inDays ~/ 7;
}
