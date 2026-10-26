import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../state/account.dart';
import '../../state/providers.dart';
import '../calendar/quick_create.dart';
import '../calendar/search_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../change/change_screen.dart';
import '../groups/groups_screen.dart';
import '../groups/my_code_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../pocket/pocket_screen.dart';
import '../review/review_screen.dart';
import '../review/sources_screen.dart';
import '../auth/auth_screen.dart';
import '../settings/account_screen.dart';
import '../settings/appearance_screen.dart';
import '../settings/companion_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';

/// Menu bên (V15): thẻ đầu có avatar và ba số đếm trong ngày, ba lối nhập nhanh, bốn màn chính, rồi các nhóm tính
/// năng. Chỉ giữ lối tắt tạo giá trị; không có Hỏi nhanh, nhắn nhanh mẫu, mã xin dời, Timeline (A18, A19).
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final tab = ref.watch(homeTabProvider);
    final auth = ref.watch(authProvider);
    final now = DateTime.now();
    final today = dateOnly(now);
    final tasks = data.openTasks(now);
    final openTasks = tasks.length;
    final overdue = tasks.where((o) => o.overdue(now)).length;
    final todayCount = data.occurrences(today, addDays(today, 1)).where((o) => o.end.isAfter(now)).length;

    void close() => Navigator.pop(context);
    void goTab(int i) {
      ref.read(homeTabProvider.notifier).go(i);
      close();
    }

    void open(Widget screen) {
      close();
      pushScreen(context, screen);
    }

    void run(void Function() action) {
      close();
      action();
    }

    Widget badge(int count, {bool alert = false}) => Container(
          constraints: const BoxConstraints(minWidth: 24),
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: alert ? p.base(Tone.alert) : p.surface2,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Text('$count',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: alert ? Colors.white : p.ink2)),
        );

    Widget item(IconData icon, String label, VoidCallback onTap,
        {bool current = false, int count = 0, bool alert = false, Tone tone = Tone.neutral}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Material(
          color: current ? p.soft(Tone.klass) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: SizedBox(
              height: 50,
              child: Row(children: [
                const SizedBox(width: 8),
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: current ? p.base(Tone.klass) : p.soft(tone),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon,
                      size: 18, color: current ? p.onAccent : (tone == Tone.neutral ? p.ink2 : p.strong(tone))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                          color: current ? p.strong(Tone.klass) : p.ink)),
                ),
                if (count > 0) badge(count, alert: alert),
                const SizedBox(width: 12),
              ]),
            ),
          ),
        ),
      );
    }

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(26, 18, 16, 6),
          child: Text(text.toUpperCase(),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.9, color: p.ink3)),
        );

    // Ba lối nhập nhanh dạng ô có icon minh hoạ (Tạo, Nói, Ảnh).
    Widget quick(String icon, String text, VoidCallback onTap) => Expanded(
          child: Material(
            color: p.surface2,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: SizedBox(
                height: 70,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  KitIcon(icon, size: 32),
                  const SizedBox(height: 4),
                  Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink)),
                ]),
              ),
            ),
          ),
        );

    Widget stat(String value, String text) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(children: [
              Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
              Text(text,
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.85))),
            ]),
          ),
        );

    return Drawer(
      backgroundColor: p.surface,
      child: SafeArea(
        child: Column(children: [
          // ---- Thẻ đầu: avatar, tên, ba số đếm trong ngày ----
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: Brand.heroGradient,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(color: Color(0x332B86F0), blurRadius: 18, spreadRadius: -4, offset: Offset(0, 8)),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => open(const SettingsScreen()),
                  child: Stack(children: [
                    Positioned(
                      right: -24,
                      top: -30,
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), shape: BoxShape.circle),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(
                            width: 50,
                            height: 50,
                            alignment: Alignment.center,
                            decoration:
                                BoxDecoration(color: Colors.white.withValues(alpha: 0.92), shape: BoxShape.circle),
                            child: MascotScope.of(context)
                                ? const ProfileAvatar(size: 46, ring: false)
                                : Text(data.myName.characters.first.toUpperCase(),
                                    style: TextStyle(
                                        fontSize: 20, fontWeight: FontWeight.w800, color: p.strong(Tone.klass))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(data.myName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                              Text('${weekdayName(now)}, ${dm(now)}',
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontFamily: flowBodyFont,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(alpha: 0.85))),
                            ]),
                          ),
                          const Icon(LucideIcons.settings, size: 20, color: Colors.white),
                          const SizedBox(width: 6),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          stat('$todayCount', 'lịch hôm nay'),
                          const SizedBox(width: 6),
                          overdue > 0 ? stat('$overdue', 'việc quá hạn') : stat('$openTasks', 'việc chờ'),
                          const SizedBox(width: 6),
                          stat('${data.pending.length}', 'chờ duyệt'),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                  child: Row(children: [
                    quick('calendar', 'Tạo', () => run(() => showCreateMenu(context, ref))),
                    const SizedBox(width: 8),
                    quick('voice', 'Nói', () => run(() => showQuickAddSheet(context, ref, voice: true))),
                    const SizedBox(width: 8),
                    quick('ocr', 'Ảnh', () => run(() => showCaptureSheet(context, ref))),
                  ]),
                ),
                label('Màn chính'),
                item(LucideIcons.sun, 'Hôm nay', () => goTab(Tabs.today),
                    current: tab == Tabs.today, count: todayCount, tone: Tone.klass),
                item(LucideIcons.calendarDays, 'Lịch', () => goTab(Tabs.calendar),
                    current: tab == Tabs.calendar, tone: Tone.klass),
                item(LucideIcons.listChecks, 'Việc', () => goTab(Tabs.tasks),
                    current: tab == Tabs.tasks, count: openTasks, alert: overdue > 0, tone: Tone.deadline),
                item(LucideIcons.usersRound, 'Nhóm', () => goTab(Tabs.groups),
                    current: tab == Tabs.groups, count: data.inboxInvites.length, alert: true, tone: Tone.group),
                label('Nhập và đối chiếu'),
                item(LucideIcons.inbox, 'Hộp duyệt', () => open(const ReviewScreen()),
                    count: data.pending.length, alert: true, tone: Tone.klass),
                item(LucideIcons.refreshCw, 'Đối chiếu tin đổi lịch', () => open(const ChangeScreen()),
                    tone: Tone.suggest),
                item(LucideIcons.fileImage, 'Ảnh gốc đã đọc', () => open(const SourcesScreen()), tone: Tone.event),
                item(LucideIcons.smartphone, 'Lịch điện thoại', () => open(const PhoneCalendarScreen()),
                    tone: Tone.event),
                label('Tính năng'),
                item(LucideIcons.layoutGrid, 'Giờ rảnh và mức chia sẻ', () => open(const MyCodeScreen()),
                    tone: Tone.group),
                item(LucideIcons.scanLine, 'Quét mã của bạn', () => run(() => scanAndHandle(context, ref)),
                    tone: Tone.group),
                item(LucideIcons.ticket, 'Túi sự kiện', () => open(const PocketScreen()),
                    count: data.countdowns(now).where((c) => !c.passed).length, tone: Tone.deadline),
                label('Khác'),
                item(LucideIcons.cloud, auth.signedIn ? 'Tài khoản và đồng bộ' : 'Đăng nhập để đồng bộ',
                    () => open(auth.signedIn ? const AccountScreen() : const AuthScreen(pushed: true)),
                    tone: Tone.klass),
                item(LucideIcons.search, 'Tìm lịch và việc', () => open(const SearchScreen())),
                item(LucideIcons.wallpaper, 'Giao diện toàn app', () => open(const AppearanceScreen()),
                    tone: Tone.event),
                item(LucideIcons.smile, 'Bạn đồng hành và Nền nhà', () => open(const CompanionScreen()),
                    tone: Tone.deadline),
                item(LucideIcons.settings, 'Cài đặt và quyền riêng tư', () => open(const SettingsScreen())),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: p.soft(Tone.group), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(LucideIcons.shieldCheck, size: 18, color: p.strong(Tone.group)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Ảnh và lịch không rời máy. Chỉ mã bạn chủ động gửi mới đi ra ngoài.',
                      style: TextStyle(
                          fontFamily: flowBodyFont, fontSize: 12.5, height: 1.35, color: p.strong(Tone.group))),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
