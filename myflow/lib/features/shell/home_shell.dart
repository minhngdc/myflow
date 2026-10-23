import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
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
import '../calendar/week_card_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/groups_screen.dart';
import '../memory/memory_actions.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../today/today_screen.dart';
import '../widgets/ui.dart';
import 'app_drawer.dart';

/// Khung chính (mục 6): 3 tab Hôm nay · Lịch · Nhóm, nút Chụp ở giữa thanh dưới,
/// Hộp duyệt luôn có số đếm ở thanh dưới trên mọi tab, cài đặt nằm ở ảnh đại diện.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  final ShareService _share = ShareService();
  StreamSubscription<List<SharedInput>>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = _share.stream().listen((inputs) {
      _handleShared(inputs);
    }, onError: (Object e) {});
    _initShare();
    _initReminders();
    _initWidgetLaunch();
  }

  StreamSubscription<Uri?>? _widgetSub;

  /// Nút Chụp và Nói trên widget màn hình chính (N4) mở thẳng luồng thêm.
  Future<void> _initWidgetLaunch() async {
    if (!Platform.isAndroid) return;
    try {
      _widgetSub = HomeWidget.widgetClicked.listen(_handleWidgetUri, onError: (Object _) {});
      _handleWidgetUri(await HomeWidget.initiallyLaunchedFromHomeWidget());
    } catch (_) {
      // Máy hoặc môi trường không có widget: bỏ qua.
    }
  }

  Future<void> _handleWidgetUri(Uri? uri) async {
    if (uri == null || !mounted) return;
    await ref.read(appDataProvider.future);
    if (!mounted) return;
    switch (uri.host) {
      case 'capture':
        await showCaptureSheet(context, ref);
      case 'voice':
        await showQuickAddSheet(context, ref, voice: true);
      default:
        ref.read(homeTabProvider.notifier).go(0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appDataProvider.future).then(_onData, onError: (_) {});
    }
  }

  Future<void> _initReminders() async {
    try {
      await ref.read(notificationServiceProvider).requestPermission();
      await _onData(await ref.read(appDataProvider.future));
    } catch (_) {}
  }

  /// Mỗi khi dữ liệu đổi hoặc mở lại app: lên lịch lại nhắc, cập nhật widget, ghi ngày cho streak.
  Future<void> _onData(AppData data) async {
    try {
      final repo = await ref.read(repoProvider.future);
      await ReminderSync(ref.read(notificationServiceProvider)).sync(data, repo.setSetting);
      var changed = await syncStreaks(repo, data);
      // Ghi trạng thái khung cảnh khi đổi, để lần sau chống nhảy trạng thái (10K2, quy tắc 4).
      final now = DateTime.now();
      final mood = data.scene(now).mood;
      if (data.lastScene?.$1 != mood) {
        await repo.setSetting('scene_last', '${mood.name}|${now.toIso8601String()}');
        changed = true;
      }
      if (changed) ref.invalidate(appDataProvider);
    } catch (_) {}
    await HomeWidgetService.update(data);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _widgetSub?.cancel();
    super.dispose();
  }

  Future<void> _initShare() async {
    try {
      final initial = await _share.initial();
      await _handleShared(initial);
    } catch (_) {}
  }

  /// Ảnh hoặc chữ chia sẻ từ app khác (Zalo, Ảnh…) mở thẳng bảng Đang đọc; mã MyFlow mở thẳng màn trả lời.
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
    final codes = texts.where((t) => RegExp(r'MF[ARWD][12]\.').hasMatch(t)).toList();
    for (final c in codes) {
      await handleScannedCode(context, ref, c);
    }
    texts.removeWhere(codes.contains);
    if (!mounted) return;
    await runCapture(context, ref, images: images, texts: texts);
  }

  static const _titles = ['Hôm nay', 'Lịch', 'Nhóm'];

  String? _subtitle(int tab, AppData data) {
    final now = DateTime.now();
    switch (tab) {
      case 0:
        return '${weekdayName(now)}, ${dm(now)}';
      case 1:
        final m = startOfWeek(now);
        return 'Tuần ${isoWeek(now)} · ${m.day}/${m.month}–${dm(addDays(m, 6))}';
      case 2:
        return data.teams.isEmpty ? null : '${data.teams.length} nhóm';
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
            pickAndCapture(context, ref);
          });
        }
        final p = context.flow;
        final now = DateTime.now();
        final week = data.occurrences(startOfWeek(now), addDays(startOfWeek(now), 7));
        final clashes = ConflictDetector().find(week).where((c) => c.b.end.isAfter(now)).length;
        final groupBadge = data.inboxInvites.length +
            ConflictDetector.meetingClashes(data.occurrences(now, addDays(dateOnly(now), 14))).length;
        final sub = _subtitle(tab, data);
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
              if (tab == 1)
                IconButton(
                  tooltip: 'Chia sẻ thẻ lịch tuần',
                  icon: const Icon(LucideIcons.share2),
                  onPressed: () => pushScreen(context, const WeekCardScreen()),
                ),
              if (tab == 2)
                IconButton(
                  tooltip: 'Quét mã của bạn',
                  icon: const Icon(LucideIcons.scanLine),
                  onPressed: () => scanAndHandle(context, ref),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 10, left: 2),
                child: InkResponse(
                  radius: 22,
                  onTap: () => pushScreen(context, const SettingsScreen()),
                  child: Semantics(
                    button: true,
                    label: 'Cài đặt và quyền riêng tư',
                    child: LetterAvatar(data.myName, size: 34, solid: true),
                  ),
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: tab,
            children: const [TodayScreen(), CalendarScreen(), GroupsScreen()],
          ),
          bottomNavigationBar: _BottomBar(
            tab: tab,
            onTab: (i) => ref.read(homeTabProvider.notifier).go(i),
            clashes: clashes,
            groupBadge: groupBadge,
            pending: data.pending.length,
            onCapture: () => showCaptureSheet(context, ref),
            onCaptureLong: () => showQuickAddSheet(context, ref, voice: true),
            onReview: () => pushScreen(context, const ReviewScreen()),
          ),
        );
      },
    );
  }
}

/// Thanh dưới: Hôm nay · Lịch · [Chụp] · Nhóm · Hộp duyệt.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tab,
    required this.onTab,
    required this.clashes,
    required this.groupBadge,
    required this.pending,
    required this.onCapture,
    required this.onCaptureLong,
    required this.onReview,
  });
  final int tab;
  final ValueChanged<int> onTab;
  final int clashes;
  final int groupBadge;
  final int pending;
  final VoidCallback onCapture;
  final VoidCallback onCaptureLong;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: p.isDark ? Border(top: BorderSide(color: p.line)) : null,
        boxShadow: [
          BoxShadow(color: p.ink.withValues(alpha: p.isDark ? 0.0 : 0.06), blurRadius: 20, offset: const Offset(0, -4))
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 74,
          child: Row(children: [
            _NavItem(
                key: const ValueKey('nav-0'),
                icon: LucideIcons.sun,
                label: 'Hôm nay',
                selected: tab == 0,
                onTap: () => onTab(0)),
            _NavItem(
                key: const ValueKey('nav-1'),
                icon: LucideIcons.calendarDays,
                label: 'Lịch',
                selected: tab == 1,
                badge: clashes,
                onTap: () => onTab(1)),
            Expanded(
              child: Center(
                child: Semantics(
                  button: true,
                  label: 'Chụp hoặc thêm vào lịch. Giữ để nói nhanh',
                  child: Tooltip(
                    message: 'Chạm để chụp · Giữ để nói',
                    child: GestureDetector(
                      onLongPress: () {
                        HapticFeedback.heavyImpact();
                        onCaptureLong();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.surface,
                          boxShadow: [
                            BoxShadow(
                                color: p.base(Tone.klass).withValues(alpha: 0.38),
                                blurRadius: 18,
                                offset: const Offset(0, 6)),
                          ],
                        ),
                        child: Stack(clipBehavior: Clip.none, children: [
                          Material(
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: Ink(
                              decoration: const BoxDecoration(gradient: Brand.heroGradient, shape: BoxShape.circle),
                              child: InkWell(
                                key: const ValueKey('nav-capture'),
                                customBorder: const CircleBorder(),
                                onTap: onCapture,
                                child: SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: Icon(LucideIcons.camera, size: 25, color: p.onAccent),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: IgnorePointer(
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: Brand.yellow,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: p.surface, width: 2),
                                ),
                                child: const Icon(LucideIcons.mic, size: 10, color: Brand.navy),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _NavItem(
                key: const ValueKey('nav-2'),
                icon: LucideIcons.usersRound,
                label: 'Nhóm',
                selected: tab == 2,
                badge: groupBadge,
                onTap: () => onTab(2)),
            _NavItem(
                key: const ValueKey('nav-review'),
                icon: LucideIcons.inbox,
                label: 'Hộp duyệt',
                selected: false,
                badge: pending,
                badgeTone: Tone.klass,
                onTap: onReview),
          ]),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
    this.badgeTone = Tone.alert,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;
  final Tone badgeTone;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = selected ? p.strong(Tone.klass) : p.ink3;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: badge > 0 ? '$label, $badge' : label,
        child: InkResponse(
          onTap: onTap,
          radius: 36,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 56,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? p.soft(Tone.klass) : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              alignment: Alignment.center,
              child: Badge(
                isLabelVisible: badge > 0,
                backgroundColor: p.base(badgeTone),
                label: Text('$badge'),
                child: Icon(icon, size: 22, color: fg),
              ),
            ),
            const SizedBox(height: 3),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: fg)),
          ]),
        ),
      ),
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
