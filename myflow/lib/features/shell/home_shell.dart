import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
<<<<<<< Updated upstream
import 'package:lucide_icons_flutter/lucide_icons.dart';
=======
import 'package:home_widget/home_widget.dart';
import '../../core/app_icons.dart';
>>>>>>> Stashed changes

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
import '../groups/groups_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';
import '../today/today_screen.dart';
import '../widgets/ui.dart';
import 'app_drawer.dart';
import 'package:google_fonts/google_fonts.dart';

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
    // Chờ khung chính dựng xong (lần mở app từ nút Chia sẻ).
    await ref.read(appDataProvider.future);
    if (!mounted) return;
    final texts = <String>[];
    final images = <String>[];
    for (final i in inputs) {
      if (i.imagePath != null) images.add(i.imagePath!);
      if (i.text != null && i.text!.trim().isNotEmpty) texts.add(i.text!);
    }
    // Mã MyFlow dán qua Chia sẻ → xử lý như quét mã.
    final codes = texts.where((t) => RegExp(r'MF[ARWD]1\.').hasMatch(t)).toList();
    for (final c in codes) {
      await handleScannedCode(context, ref, c);
    }
    texts.removeWhere(codes.contains);
    if (!mounted) return;
    await runCapture(context, ref, images: images, texts: texts);
  }

  static const _titles = ['Hôm nay', 'Lịch', 'Nhóm', 'Việc'];

  String? _sub0(int tab, AppData data) {
    final now = DateTime.now();
    switch (tab) {
      case 0:
        return '${weekdayName(now)}, ${dmy(now)}';
      case 1:
        final m = startOfWeek(now);
        return 'Tuần ${isoWeek(now)} · ${dm(m)}–${dm(addDays(m, 6))}';
      case 3:
        return 'Theo hạn · đã nhân hệ số k ${data.kFactor.toStringAsFixed(1).replaceAll('.', ',')}';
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
        if (!data.onboarded) return const OnboardingScreen();
        if (ref.read(pendingCaptureProvider)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !ref.read(pendingCaptureProvider)) return;
            ref.read(pendingCaptureProvider.notifier).set(false);
            final profile = data.profile;
            if (profile == 'office') {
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
        final sub = _sub0(tab, data);
        Widget nav(IconData icon, IconData sel, String label, int badge) => NavigationDestination(
              icon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: Icon(icon)),
              selectedIcon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: Icon(sel)),
              label: label,
            );
        return Scaffold(
          drawer: AppDrawer(data: data),
          appBar: AppBar(
            leading: Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Mở menu',
                icon: const Icon(AppIcons.menu),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
<<<<<<< Updated upstream
            titleSpacing: 2,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_titles[tab]),
                if (sub != null) Text(sub, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.ink2)),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Thêm ảnh hoặc chữ',
                icon: const Icon(LucideIcons.imagePlus),
                onPressed: () => showCaptureSheet(context, ref),
              ),
=======
            titleSpacing: 0,
            title: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a), child: c),
              ),
              layoutBuilder: (cur, prev) =>
                  Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
              child: Column(
                key: ValueKey(tab),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_titles[tab], style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                  if (sub != null)
                    Text(sub, style: GoogleFonts.quicksand(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.ink2)),
                ],
              ),
            ),
            actions: [
              IconButton(
                tooltip: data.pending.isEmpty ? 'Hộp duyệt' : 'Hộp duyệt, ${data.pending.length} mục chờ',
                icon: Badge(
                  isLabelVisible: data.pending.isNotEmpty,
                  backgroundColor: p.base(Tone.klass),
                  label: Text('${data.pending.length}'),
                  child: const Icon(AppIcons.inbox),
                ),
                onPressed: () => pushScreen(context, const ReviewScreen()),
              ),
              if (tab != Tabs.groups)
                IconButton(
                  tooltip: 'Tìm lịch và việc',
                  icon: const Icon(AppIcons.search),
                  onPressed: () => pushScreen(context, const SearchScreen()),
                )
              else
                IconButton(
                  tooltip: 'Quét mã của bạn',
                  icon: const Icon(AppIcons.scanLine),
                  onPressed: () => scanAndHandle(context, ref),
                ),
>>>>>>> Stashed changes
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  tooltip: 'Cài đặt',
                  onPressed: () => pushScreen(context, const SettingsScreen()),
                  icon: LetterAvatar(data.myName),
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: tab,
            children: const [TodayScreen(), CalendarScreen(), GroupsScreen(), TasksScreen()],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'review-fab',
            onPressed: () => pushScreen(context, const ReviewScreen()),
            icon: Badge(
              isLabelVisible: pending > 0,
              label: Text('$pending'),
              child: const Icon(LucideIcons.inbox),
            ),
            label: const Text('Hộp duyệt'),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => ref.read(homeTabProvider.notifier).go(i),
            destinations: [
              nav(LucideIcons.sun, LucideIcons.sun, 'Hôm nay', 0),
              nav(LucideIcons.calendarRange, LucideIcons.calendarRange, 'Lịch', clashes),
              nav(LucideIcons.users, LucideIcons.users, 'Nhóm', groupBadge),
              nav(LucideIcons.listChecks, LucideIcons.listChecks, 'Việc', 0),
            ],
          ),
        );
      },
    );
  }
}

<<<<<<< Updated upstream
=======
/// IndexedStack giữ trạng thái từng tab, đổi tab thì tab mới hiện mờ dần và nhích nhẹ lên (tắt khi giảm chuyển động).
class _FadeIndexedStack extends StatefulWidget {
  const _FadeIndexedStack({required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<_FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<_FadeIndexedStack> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..value = 1;
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(_FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        builder: (_, child) => Opacity(
          opacity: 0.2 + 0.8 * _t.value,
          child: Transform.translate(offset: Offset(0, 10 * (1 - _t.value)), child: child),
        ),
        child: IndexedStack(
          index: widget.index,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              TickerMode(enabled: i == widget.index, child: widget.children[i]),
          ],
        ),
      );
}

/// Thanh dưới nổi (V15 mục 2, 9): viên thuốc bo tròn cách mép, kính mờ, bóng mềm. Hôm nay · Lịch · [+] · Việc ·
/// Nhóm. Mục đang mở có nền chỉ báo và nhãn đậm; mọi mục ≥ 48dp, có nhãn cho trình đọc màn hình.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tab,
    required this.onTab,
    required this.clashes,
    required this.overdue,
    required this.groupBadge,
    required this.onCapture,
    required this.onCaptureLong,
  });
  final int tab;
  final ValueChanged<int> onTab;
  final int clashes;
  final int overdue;
  final int groupBadge;
  final VoidCallback onCapture;
  final VoidCallback onCaptureLong;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final r = BorderRadius.circular(30);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: r,
            boxShadow: [
              BoxShadow(
                  color: p.ink.withValues(alpha: p.isDark ? 0.45 : 0.12),
                  blurRadius: 28,
                  spreadRadius: -4,
                  offset: const Offset(0, 12)),
              BoxShadow(
                  color: p.ink.withValues(alpha: p.isDark ? 0.2 : 0.05), blurRadius: 3, offset: const Offset(0, 1)),
            ],
          ),
          child: ClipRRect(
            borderRadius: r,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: p.isDark ? 0.88 : 0.84),
                  borderRadius: r,
                  border: Border.all(color: p.line.withValues(alpha: p.isDark ? 1 : 0.8)),
                ),
                child: Row(children: [
                  _NavItem(
                      key: const ValueKey('nav-0'),
                      icon: AppIcons.sun,
                      label: 'Hôm nay',
                      selected: tab == Tabs.today,
                      onTap: () => onTab(Tabs.today)),
                  _NavItem(
                      key: const ValueKey('nav-1'),
                      icon: AppIcons.calendarDays,
                      label: 'Lịch',
                      selected: tab == Tabs.calendar,
                      badge: clashes,
                      onTap: () => onTab(Tabs.calendar)),
                  Expanded(child: Center(child: _CreateButton(onTap: onCapture, onLong: onCaptureLong))),
                  _NavItem(
                      key: const ValueKey('nav-2'),
                      icon: AppIcons.listChecks,
                      label: 'Việc',
                      selected: tab == Tabs.tasks,
                      badge: overdue,
                      onTap: () => onTab(Tabs.tasks)),
                  _NavItem(
                      key: const ValueKey('nav-3'),
                      icon: AppIcons.usersRound,
                      label: 'Nhóm',
                      selected: tab == Tabs.groups,
                      badge: groupBadge,
                      onTap: () => onTab(Tabs.groups)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nút "+" ở giữa: chạm mở menu Tạo, giữ để nói nhanh. Nhấn thì lún nhẹ.
class _CreateButton extends StatefulWidget {
  const _CreateButton({required this.onTap, required this.onLong});
  final VoidCallback onTap;
  final VoidCallback onLong;

  @override
  State<_CreateButton> createState() => _CreateButtonState();
}

class _CreateButtonState extends State<_CreateButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Semantics(
      button: true,
      label: 'Tạo sự kiện hoặc việc. Giữ để nói nhanh',
      child: Tooltip(
        message: 'Chạm để tạo · Giữ để nói',
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onLongPress: () {
            setState(() => _down = false);
            HapticFeedback.heavyImpact();
            widget.onLong();
          },
          child: AnimatedScale(
            scale: _down ? 0.9 : 1,
            duration: const Duration(milliseconds: 120),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: p.base(Tone.klass).withValues(alpha: 0.42), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: Material(
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: const BoxDecoration(gradient: Brand.heroGradient, shape: BoxShape.circle),
                  child: InkWell(
                    key: const ValueKey('nav-capture'),
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.onTap();
                    },
                    child: SizedBox(width: 52, height: 52, child: Icon(AppIcons.plus, size: 27, color: p.onAccent)),
                  ),
                ),
              ),
            ),
          ),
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
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = selected ? p.strong(Tone.klass) : p.ink3;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: badge > 0 ? '$label, $badge' : label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 30,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: selected ? 54 : 36,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? p.soft(Tone.klass) : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              alignment: Alignment.center,
              child: Badge(
                isLabelVisible: badge > 0,
                backgroundColor: p.base(Tone.alert),
                label: Text('$badge'),
                child: AnimatedScale(
                  scale: selected ? 1.08 : 1,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutBack,
                  child: Icon(icon, size: 22, color: fg),
                ),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: GoogleFonts.quicksand(
                  fontSize: 11, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: fg),
              child: Text(label, maxLines: 1),
            ),
          ]),
        ),
      ),
    );
  }
}

>>>>>>> Stashed changes
/// Số tuần ISO 8601.
int isoWeek(DateTime d) {
  final thursday = DateTime(d.year, d.month, d.day - (d.weekday - 1) + 3);
  final firstThursday = DateTime(thursday.year, 1, 4);
  final weekOneMonday = DateTime(firstThursday.year, 1, 4 - (firstThursday.weekday - 1));
  return 1 + DateTime(thursday.year, thursday.month, thursday.day).difference(weekOneMonday).inDays ~/ 7;
}
