import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../services/home_widget_service.dart';
import '../../services/notification_service.dart';
import '../../services/share_service.dart';
import '../../state/account.dart';
import '../../state/availability_sync.dart';
import '../../state/providers.dart';
import '../calendar/calendar_screen.dart';
import '../calendar/quick_create.dart';
import '../calendar/search_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/groups_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../tasks/tasks_screen.dart';
import '../today/today_screen.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import 'app_drawer.dart';

/// Khung chính (V15 mục 2): 4 tab Hôm nay · Lịch · Việc · Nhóm, nút "+ Tạo" ở giữa thanh dưới (Sự kiện hoặc Việc;
/// Nói nhanh, Chụp/Ảnh là cách nhập; giữ để nói). Hộp duyệt có số đếm trên thanh trên, cài đặt nằm ở ảnh đại diện.
/// Hình nền toàn app nằm phía sau (xem widgets/wallpaper.dart).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  final ShareService _share = ShareService();
  StreamSubscription<List<SharedInput>>? _sub;

  /// Độ mờ mép trên (0 khi ở đầu trang, 1 khi đã cuộn).
  final ValueNotifier<double> _edge = ValueNotifier(0);

  Timer? _syncTimer;

  /// Dấu vân tay lịch và việc ở lần đồng bộ gần nhất (không đổi thì không gọi máy chủ).
  int? _syncedSig;
  bool _askedSync = false;

  static int _sig(AppData d) => Object.hashAll([
        for (final e in d.events) Object.hash(e.id, e.title, e.start, e.end, e.location, e.notes, e.repeat, e.until),
        for (final t in d.tasks) Object.hash(t.id, t.title, t.due, t.done, t.notes, t.completedAt),
      ]);

  /// Tự đồng bộ nền sau khi dữ liệu đổi (đợi 6 giây cho các thao tác liên tiếp gộp lại). Chỉ khi người dùng đã bật
  /// và phiên còn hạn; mất mạng thì im lặng, lần sau thử lại.
  void _maybeSync(AppData d) {
    if (d.settings['sync_on'] != '1' || !ref.read(authProvider).canSync) return;
    if (_sig(d) == _syncedSig) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 6), () async {
      if (!mounted) return;
      final now = await ref.read(appDataProvider.future);
      if (_sig(now) == _syncedSig) return;
      await ref.read(syncProvider.notifier).run(quiet: true);
      if (!mounted) return;
      _syncedSig = _sig(await ref.read(appDataProvider.future));
    });
  }

  /// Sau lần đăng nhập đầu: hỏi một lần có bật đồng bộ không (mặc định không tải lịch lên, V15 mục 4.3).
  Future<void> _askSync(AppData d) async {
    if (_askedSync || !ref.read(authProvider).canSync || (d.settings['sync_asked'] ?? '') == '1') return;
    _askedSync = true;
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('sync_asked', '1');
    if (!mounted) return;
    final on = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (MascotScope.of(ctx)) const Center(child: KitSticker(Sticker.ready, size: 110)),
            Text('Đồng bộ lịch và việc với tài khoản?', style: ctx.text.titleLarge),
            const SizedBox(height: 6),
            const Muted('Sao lưu và dùng chung giữa các máy. Lịch riêng tư, ảnh nguồn và giọng nói không bao giờ '
                'gửi đi. Đổi lại bất kỳ lúc nào trong Cài đặt → Tài khoản.'),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bật đồng bộ')),
            const SizedBox(height: 6),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          ]),
        ),
      ),
    );
    if (on == true) {
      await repo.setSetting('sync_on', '1');
      ref.invalidate(appDataProvider);
      final r = await ref.read(syncProvider.notifier).run();
      if (mounted) showFlowSnack(context, r?.summary ?? ref.read(syncProvider).error ?? 'Chưa đồng bộ được.');
    }
  }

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
      case 'create':
        await showCreateMenu(context, ref);
      case 'voice':
        await showQuickAddSheet(context, ref, voice: true);
      default:
        ref.read(homeTabProvider.notifier).go(Tabs.today);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appDataProvider.future).then(_onData, onError: (_) {});
    }
  }

  /// Để màn đầu tiên hiện xong trước đã: xin quyền và lên lịch nhắc đều gọi sang luồng chính của Android.
  void _initReminders() {
    _startTimer = Timer(const Duration(seconds: 2), _startReminders);
  }

  Timer? _startTimer;

  Future<void> _startReminders() async {
    if (!mounted) return;
    _started = true;
    try {
      await ref.read(notificationServiceProvider).requestPermission();
      await _onData(await ref.read(appDataProvider.future));
    } catch (_) {}
  }

  /// Mỗi khi dữ liệu đổi hoặc mở lại app: lên lịch lại nhắc, cập nhật widget, ghi ngày cho streak.
  /// Chỉ đồng bộ nhắc, widget sau khi màn đầu đã hiện (xem [_initReminders]).
  bool _started = false;

  Future<void> _onData(AppData data) async {
    if (!_started) return;
    _maybeSync(data);
    unawaited(_askSync(data));
    try {
      final repo = await ref.read(repoProvider.future);
      await ReminderSync(ref.read(notificationServiceProvider)).sync(data, repo.setSetting);
      var changed = false;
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
    _startTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _widgetSub?.cancel();
    _syncTimer?.cancel();
    _edge.dispose();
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
    final codes = texts.where((t) => RegExp(r'MF[ARWD][12]\.|MFG\.').hasMatch(t)).toList();
    for (final c in codes) {
      await handleScannedCode(context, ref, c);
    }
    texts.removeWhere(codes.contains);
    if (!mounted) return;
    await runCapture(context, ref, images: images, texts: texts);
  }

  static const _titles = ['Hôm nay', 'Lịch', 'Việc', 'Nhóm'];

  String? _subtitle(int tab, AppData data) {
    final now = DateTime.now();
    switch (tab) {
      case Tabs.today:
        return null;
      case Tabs.calendar:
        final m = startOfWeek(now);
        return 'Tuần ${isoWeek(now)} · ${m.day}/${m.month}–${dm(addDays(m, 6))}';
      case Tabs.tasks:
        final open = data.openTasks(now, days: 180).length;
        return open == 0 ? 'Không còn việc đang chờ' : '$open việc đang chờ';
      case Tabs.groups:
        return data.teams.isEmpty ? null : '${data.teams.length} nhóm';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(availabilitySyncProvider);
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
        final overdue = data.openTasks(now, undated: false).where((o) => o.overdue(now)).length;
        final sub = _subtitle(tab, data);
        return Scaffold(
          extendBody: true,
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
                    Text(sub,
                        style: TextStyle(
                            fontFamily: flowBodyFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: p.ink2)),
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
                  child: const Icon(LucideIcons.inbox),
                ),
                onPressed: () => pushScreen(context, const ReviewScreen()),
              ),
              if (tab != Tabs.groups)
                IconButton(
                  tooltip: 'Tìm lịch và việc',
                  icon: const Icon(LucideIcons.search),
                  onPressed: () => pushScreen(context, const SearchScreen()),
                )
              else
                IconButton(
                  tooltip: 'Quét mã của bạn',
                  icon: const Icon(LucideIcons.scanLine),
                  onPressed: () => scanAndHandle(context, ref),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12, left: 2),
                child: InkResponse(
                  radius: 22,
                  onTap: () => pushScreen(context, const SettingsScreen()),
                  child: Semantics(
                    button: true,
                    label: 'Cài đặt và quyền riêng tư',
                    child: MascotScope.of(context)
                        ? const ProfileAvatar(size: 36)
                        : LetterAvatar(data.myName, size: 34, solid: true),
                  ),
                ),
              ),
            ],
          ),
          // Mép trên mờ dần: thẻ cuộn lên "chìm" dưới thanh trên thay vì bị cắt ngang.
          // Mép trên chỉ mờ dần khi nội dung đã cuộn lên dưới thanh trên; đứng yên ở đầu trang thì không che chữ.
          body: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
                _edge.value = (n.metrics.pixels / 24).clamp(0.0, 1.0);
              }
              return false;
            },
            child: ValueListenableBuilder<double>(
              valueListenable: _edge,
              builder: (_, f, child) => ShaderMask(
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.fromRGBO(0, 0, 0, 1 - f), const Color(0xFF000000)],
                  stops: [0, 18 / r.height.clamp(18, double.infinity)],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: child,
              ),
              child: _FadeIndexedStack(
                index: tab,
                children: const [TodayScreen(), CalendarScreen(), TasksScreen(), GroupsScreen()],
              ),
            ),
          ),
          bottomNavigationBar: _BottomBar(
            tab: tab,
            onTab: (i) {
              if (i != tab) HapticFeedback.selectionClick();
              _edge.value = 0;
              ref.read(homeTabProvider.notifier).go(i);
            },
            clashes: clashes,
            overdue: overdue,
            groupBadge: groupBadge,
            onCapture: () => tab == Tabs.tasks
                ? showQuickCreate(context, ref, start: nextHalfHour(DateTime.now()), task: true)
                : showCreateMenu(context, ref, day: tab == Tabs.calendar ? null : DateTime.now()),
            onCaptureLong: () => showQuickAddSheet(context, ref, voice: true),
          ),
        );
      },
    );
  }
}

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
                      icon: LucideIcons.sun,
                      label: 'Hôm nay',
                      selected: tab == Tabs.today,
                      onTap: () => onTab(Tabs.today)),
                  _NavItem(
                      key: const ValueKey('nav-1'),
                      icon: LucideIcons.calendarDays,
                      label: 'Lịch',
                      selected: tab == Tabs.calendar,
                      badge: clashes,
                      onTap: () => onTab(Tabs.calendar)),
                  Expanded(child: Center(child: _CreateButton(onTap: onCapture, onLong: onCaptureLong))),
                  _NavItem(
                      key: const ValueKey('nav-2'),
                      icon: LucideIcons.listChecks,
                      label: 'Việc',
                      selected: tab == Tabs.tasks,
                      badge: overdue,
                      onTap: () => onTab(Tabs.tasks)),
                  _NavItem(
                      key: const ValueKey('nav-3'),
                      icon: LucideIcons.usersRound,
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
                    child: SizedBox(width: 52, height: 52, child: Icon(LucideIcons.plus, size: 27, color: p.onAccent)),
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
              style: TextStyle(
                  fontFamily: flowFont,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: fg),
              child: Text(label, maxLines: 1),
            ),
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
