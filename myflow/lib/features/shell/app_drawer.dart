import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../state/providers.dart';
import '../calendar/courses_screen.dart';
import '../calendar/week_card_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../change/change_screen.dart';
import '../groups/ask_create_screen.dart';
import '../groups/groups_screen.dart';
import '../groups/my_code_screen.dart';
import '../groups/quick_ask_screen.dart';
import '../memory/streak_sheet.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../review/review_screen.dart';
import '../review/sources_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/widget_preview_screen.dart';
import '../widgets/ui.dart';

/// Menu bên: 3 tab có số đếm, rồi mọi màn gom theo bốn phần của sản phẩm
/// (Vào lịch · Đổi thì sửa · Hẹn nhóm · Lịch nhớ).
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final tab = ref.watch(homeTabProvider);
    final now = DateTime.now();
    final today = dateOnly(now);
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
          child: Text(text.toUpperCase(),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.7, color: p.ink3)),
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
                      const Muted('Chạy trên máy, không cần mạng', size: 13),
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
                  label('Vào lịch'),
                  item(LucideIcons.inbox, 'Hộp duyệt', () => open(const ReviewScreen()),
                      count: data.pending.length, alert: true, tone: Tone.klass),
                  item(LucideIcons.camera, 'Chụp ảnh', () => run(() => takePhotoAndCapture(context, ref)),
                      tone: Tone.klass),
                  item(LucideIcons.images, 'Chọn ảnh', () => run(() => pickAndCapture(context, ref)), tone: Tone.klass),
                  item(LucideIcons.keyboard, 'Gõ nhanh', () => run(() => showQuickAddSheet(context, ref)),
                      tone: Tone.klass),
                  item(LucideIcons.fileImage, 'Ảnh gốc đã đọc', () => open(const SourcesScreen()), tone: Tone.klass),
                  item(LucideIcons.smartphone, 'Lịch điện thoại', () => open(const PhoneCalendarScreen()),
                      tone: Tone.klass),
                  label('Đổi thì sửa'),
                  item(LucideIcons.refreshCw, 'Dán tin đổi lịch', () => open(const ChangeScreen()), tone: Tone.suggest),
                  item(LucideIcons.repeat, 'Môn, ca lặp hằng tuần', () => open(const CoursesScreen()),
                      tone: Tone.suggest),
                  label('Hẹn nhóm không lộ lịch'),
                  item(LucideIcons.calendarPlus, 'Hỏi giờ', () => open(const AskCreateScreen()), tone: Tone.group),
                  item(LucideIcons.zap, 'Hỏi nhanh', () => open(const QuickAskScreen()), tone: Tone.group),
                  item(LucideIcons.layoutGrid, 'Giờ rảnh và mức chia sẻ', () => open(const MyCodeScreen()),
                      tone: Tone.group),
                  item(LucideIcons.scanLine, 'Quét mã của bạn', () => run(() => scanAndHandle(context, ref)),
                      tone: Tone.group),
                  label('Lịch nhớ'),
                  item(LucideIcons.flame, 'Streak', () => run(() => showStreakSheet(context)), tone: Tone.deadline),
                  item(LucideIcons.images, 'Tường ảnh tháng', () {
                    ref.read(calendarViewRequest.notifier).set('month');
                    goTab(1);
                  }, tone: Tone.deadline),
                  item(LucideIcons.share2, 'Thẻ lịch tuần', () => open(const WeekCardScreen()), tone: Tone.deadline),
                  item(LucideIcons.layoutPanelTop, 'Widget màn hình chính', () => open(const WidgetPreviewScreen()),
                      tone: Tone.deadline),
                  const SizedBox(height: 6),
                  item(LucideIcons.settings, 'Cài đặt và quyền riêng tư', () => open(const SettingsScreen())),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 20, 14),
              child: Row(children: [
                Icon(LucideIcons.shieldCheck, size: 17, color: p.ink3),
                const SizedBox(width: 8),
                const Expanded(
                    child: Muted('Ảnh và lịch không rời máy. Chỉ mã bạn chủ động gửi mới đi ra ngoài.', size: 12.5)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
