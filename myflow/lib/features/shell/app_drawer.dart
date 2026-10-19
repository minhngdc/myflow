import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../state/providers.dart';
import '../calendar/courses_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../change/change_screen.dart';
import '../groups/ask_create_screen.dart';
import '../groups/groups_screen.dart';
import '../groups/my_code_screen.dart';
import '../groups/quick_ask_screen.dart';
import '../groups/swap_screen.dart';
import '../now/now_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../plan/plan_screen.dart';
import '../projects/projects_screen.dart';
import '../review/review_screen.dart';
import '../review/sources_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/widget_preview_screen.dart';
import '../widgets/ui.dart';

/// Menu bên (kiểu danh sách của TickTick): 4 mục chính có số đếm, rồi các công cụ gom theo việc cần làm.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final tab = ref.watch(homeTabProvider);
    final profile = Profile.of(data.profile);
    final now = DateTime.now();
    final today = dateOnly(now);
    final todayCount = data.occurrences(today, addDays(today, 1)).where((o) => o.end.isAfter(now)).length;
    final openTasks = data.myTasks.where((t) => !t.done).length;

    void close() => Navigator.pop(context);
    void goTab(int i) {
      ref.read(homeTabProvider.notifier).go(i);
      close();
    }

    void open(Widget screen) {
      close();
      pushScreen(context, screen);
    }

    Widget item(IconData icon, String label, VoidCallback onTap,
        {bool current = false, int count = 0, bool alert = false, Tone tone = Tone.neutral}) {
      final fg = current ? p.strong(Tone.klass) : p.ink;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: Material(
          color: current ? p.soft(Tone.klass) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(icon,
                      size: 21,
                      color: current ? p.strong(Tone.klass) : (tone == Tone.neutral ? p.ink2 : p.strong(tone))),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15, fontWeight: current ? FontWeight.w800 : FontWeight.w600, color: fg)),
                  ),
                  if (count > 0)
                    alert
                        ? Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            height: 20,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration:
                                BoxDecoration(color: p.base(Tone.alert), borderRadius: BorderRadius.circular(10)),
                            child: Text('$count',
                                style:
                                    const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                          )
                        : Text('$count', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink3)),
                  const SizedBox(width: 14),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 16, 4),
          child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink3)),
        );

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            InkWell(
              onTap: () => open(const SettingsScreen()),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
                child: Row(children: [
                  LetterAvatar(data.myName, size: 46, solid: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(data.myName, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
                      Muted(profile.label, size: 13),
                    ]),
                  ),
                  Icon(LucideIcons.settings, size: 20, color: p.ink3),
                  const SizedBox(width: 8),
                ]),
              ),
            ),
            Divider(color: p.line, indent: 20, endIndent: 20),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  item(LucideIcons.sun, 'Hôm nay', () => goTab(0), current: tab == 0, count: todayCount),
                  item(LucideIcons.calendarDays, 'Lịch', () => goTab(1), current: tab == 1),
                  item(LucideIcons.usersRound, 'Nhóm', () => goTab(2),
                      current: tab == 2, count: data.inboxInvites.length, alert: true),
                  item(LucideIcons.squareCheckBig, 'Việc', () => goTab(3), current: tab == 3, count: openTasks),
                  item(LucideIcons.inbox, 'Hộp duyệt', () => open(const ReviewScreen()),
                      count: data.pending.length, alert: true),
                  label('Thêm vào lịch'),
                  item(LucideIcons.image, 'Chọn ảnh', () {
                    close();
                    pickAndCapture(context, ref);
                  }, tone: Tone.klass),
                  item(LucideIcons.keyboard, 'Gõ nhanh', () {
                    close();
                    showQuickAddSheet(context, ref);
                  }, tone: Tone.klass),
                  item(LucideIcons.refreshCw, 'Dán tin đổi lịch', () => open(const ChangeScreen()), tone: Tone.klass),
                  item(LucideIcons.images, 'Ảnh đã lưu', () => open(const SourcesScreen()), tone: Tone.klass),
                  label('Kịp hạn'),
                  item(LucideIcons.zap, 'Bây giờ làm gì?', () => open(const NowScreen()), tone: Tone.suggest),
                  item(LucideIcons.chartColumn, 'Kế hoạch tuần', () => open(const PlanScreen()), tone: Tone.suggest),
                  item(LucideIcons.target, 'Ôn thi tính lùi', () => open(const PlanScreen(backward: true)),
                      tone: Tone.suggest),
                  label('Nhóm'),
                  item(LucideIcons.calendarPlus, 'Hẹn nhóm', () => open(const AskCreateScreen()), tone: Tone.group),
                  item(LucideIcons.zap, 'Hỏi nhanh', () => open(const QuickAskScreen()), tone: Tone.group),
                  if (profile.usesShifts || data.teams.any((t) => t.kind == 'work'))
                    item(LucideIcons.arrowLeftRight, 'Nhờ đổi ca', () => open(const SwapScreen()), tone: Tone.group),
                  item(LucideIcons.layoutGrid, 'Giờ rảnh của tôi', () => open(const MyCodeScreen()), tone: Tone.group),
                  item(LucideIcons.folderKanban, 'Dự án nhóm', () => open(const ProjectsScreen()), tone: Tone.group),
                  item(LucideIcons.scanLine, 'Quét mã', () {
                    close();
                    scanAndHandle(context, ref);
                  }, tone: Tone.group),
                  label('Lịch & cài đặt'),
                  item(
                      LucideIcons.graduationCap,
                      profile.usesShifts && !profile.usesPhoneCalendar ? 'Ca làm' : 'Môn học',
                      () => open(const CoursesScreen())),
                  item(LucideIcons.smartphone, 'Lịch điện thoại', () => open(const PhoneCalendarScreen())),
                  item(LucideIcons.layoutPanelTop, 'Widget màn hình chính', () => open(const WidgetPreviewScreen())),
                  item(LucideIcons.settings, 'Cài đặt', () => open(const SettingsScreen())),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 20, 14),
              child: Row(children: [
                Icon(LucideIcons.shieldCheck, size: 17, color: p.ink3),
                const SizedBox(width: 8),
                const Expanded(child: Muted('Lịch và ảnh không rời máy của bạn.', size: 12.5)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
