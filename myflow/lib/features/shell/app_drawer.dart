import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/profile.dart';
import '../../core/theme.dart';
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
import '../onboarding/onboarding_screen.dart';
import '../phonecal/phone_calendar_screen.dart';
import '../plan/plan_screen.dart';
import '../projects/projects_screen.dart';
import '../review/review_screen.dart';
import '../review/sources_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/widget_preview_screen.dart';
import '../widgets/ui.dart';
import 'home_shell.dart';

/// Menu ☰: mọi màn của app, xếp theo 6 trụ (giống drawer của prototype).
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final tab = ref.watch(homeTabProvider);
    final profile = Profile.of(data.profile);
    final now = DateTime.now();

    void close() => Navigator.pop(context);
    void goTab(int i) {
      ref.read(homeTabProvider.notifier).go(i);
      close();
    }

    void open(Widget screen) {
      close();
      pushScreen(context, screen);
    }

    Widget item(IconData icon, String label, String code, VoidCallback onTap, {bool current = false, int count = 0}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: Material(
          color: current ? p.soft(Tone.klass) : Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Icon(icon, size: 22, color: current ? p.strong(Tone.klass) : p.ink2),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: current ? FontWeight.w600 : FontWeight.w500,
                            color: current ? p.strong(Tone.klass) : p.ink2)),
                  ),
                  if (count > 0)
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.base(Tone.alert), borderRadius: BorderRadius.circular(10)),
                      child: Text('$count',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.onAccent)),
                    )
                  else
                    Text(code, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: p.ink3)),
                  const SizedBox(width: 14),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(28, 14, 16, 4),
          child: Text(text.toUpperCase(),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: p.ink3)),
        );

    return Drawer(
      width: 320,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    LetterAvatar(data.myName, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(data.myName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          Muted('${profile.label} · ${profile.defaultSource}', size: 12.5),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    const ToneChip('Chạy không cần mạng', icon: LucideIcons.wifiOff, tone: Tone.group),
                    ToneChip('Tuần ${isoWeek(now)}', outline: true),
                  ]),
                ],
              ),
            ),
            Divider(color: p.line),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  item(LucideIcons.sun, 'Hôm nay', 'F1', () => goTab(0), current: tab == 0),
                  item(LucideIcons.calendarRange, 'Lịch', 'B2', () => goTab(1), current: tab == 1),
                  item(LucideIcons.users, 'Nhóm', 'C', () => goTab(2), current: tab == 2),
                  item(LucideIcons.listChecks, 'Việc', 'E', () => goTab(3), current: tab == 3),
                  label('Chụp là vào lịch'),
                  item(LucideIcons.inbox, 'Hộp duyệt nhanh', 'A4', () => open(const ReviewScreen()),
                      count: data.pending.length),
                  item(LucideIcons.scanText, 'Đọc ảnh mới', 'A1', () {
                    close();
                    pickAndCapture(context, ref);
                  }),
                  item(LucideIcons.image, 'Ảnh gốc & bảng ca', 'A6', () => open(const SourcesScreen())),
                  item(LucideIcons.keyboard, 'Gõ nhanh', 'A5', () {
                    close();
                    showQuickAddSheet(context, ref);
                  }),
                  item(LucideIcons.calendar, 'Lịch điện thoại', 'A7', () => open(const PhoneCalendarScreen())),
                  label('Thay đổi & xung đột'),
                  item(LucideIcons.refreshCw, 'Đối chiếu thay đổi', 'B1', () => open(const ChangeScreen())),
                  item(LucideIcons.graduationCap, 'Môn học & ca làm', 'B3', () => open(const CoursesScreen())),
                  label('Nhóm riêng tư'),
                  item(LucideIcons.vote, 'Hỏi giờ', 'C1', () => open(const AskCreateScreen())),
                  item(LucideIcons.reply, 'Trả lời Hỏi giờ', 'C1', () {
                    close();
                    openInbox(context, ref);
                  }, count: data.inboxInvites.length),
                  item(LucideIcons.layoutGrid, 'Giờ rảnh & mức chia sẻ', 'C4', () => open(const MyCodeScreen())),
                  item(LucideIcons.zap, 'Hỏi nhanh', 'C7', () => open(const QuickAskScreen())),
                  item(LucideIcons.arrowLeftRight, 'Nhờ đổi ca', 'C9', () => open(const SwapScreen())),
                  label('Việc nhóm'),
                  item(LucideIcons.folderOpen, 'Dự án nhóm', 'D1', () => open(const ProjectsScreen())),
                  label('Kịp hạn'),
                  item(LucideIcons.timer, 'Bây giờ làm gì?', 'E1', () => open(const NowScreen())),
                  item(LucideIcons.chartColumn, 'Kế hoạch tuần', 'E2', () => open(const PlanScreen())),
                  label('Hồ sơ'),
                  item(LucideIcons.flag, 'Bắt đầu', 'F3', () => open(const OnboardingScreen(replay: true))),
                  item(LucideIcons.settings, 'Cài đặt & riêng tư', 'F4', () => open(const SettingsScreen())),
                  item(LucideIcons.layoutGrid, 'Widget', 'F5', () => open(const WidgetPreviewScreen())),
                ],
              ),
            ),
            Divider(color: p.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(children: [
                Icon(LucideIcons.lock, size: 18, color: p.ink2),
                const SizedBox(width: 8),
                const Expanded(
                    child: Muted('Ảnh và lịch không rời máy. Chỉ mã bạn chủ động gửi mới đi ra ngoài.', size: 12)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
