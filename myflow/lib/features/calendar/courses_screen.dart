import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';
import 'event_detail_screen.dart';

/// Danh sách môn lặp tuần, ca làm, lịch thi và buổi hẹn; chạm để xem chi tiết và lịch sử thay đổi.
class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Môn học & ca làm')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final now = DateTime.now();
          final weekly = data.events.where((e) => e.weekly && !e.isPrivate).toList()
            ..sort((a, b) => a.start.weekday != b.start.weekday
                ? a.start.weekday.compareTo(b.start.weekday)
                : (a.start.hour * 60 + a.start.minute).compareTo(b.start.hour * 60 + b.start.minute));
          final once = data.events.where((e) => !e.weekly && e.end.isAfter(now)).toList()
            ..sort((a, b) => a.start.compareTo(b.start));
          Widget row(CalEvent e) {
            final n = data.exceptions.where((x) => x.eventId == e.id).length;
            return ListRow(
              lead: LeadIcon(kindIcon(e.kind), tone: kindTone(e.kind)),
              title: e.title,
              subtitle: e.weekly
                  ? '${weekdayName(e.start)} · ${hm(e.start)}–${hm(e.end)}${e.location == null ? '' : ' · ${e.location}'}'
                  : '${weekdayName(e.start)} ${dm(e.start)} · ${hm(e.start)}–${hm(e.end)}${e.location == null ? '' : ' · ${e.location}'}',
              trailing: n > 0 ? ToneChip('$n thay đổi', tone: Tone.suggest) : null,
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: e.id)),
            );
          }

          if (weekly.isEmpty && once.isEmpty) {
            return const EmptyState(
              icon: LucideIcons.graduationCap,
              tone: Tone.klass,
              title: 'Chưa có môn hay ca nào',
              message: 'Chia sẻ ảnh thời khoá biểu hoặc bảng ca vào MyFlow để bắt đầu.',
            );
          }
          return FlowList(bottom: 32, children: [
            if (weekly.isNotEmpty) ...[
              SectionHeader('Lặp hằng tuần · ${weekly.length}', first: true),
              ListGroup(children: [for (final e in weekly) row(e)]),
            ],
            if (once.isNotEmpty) ...[
              SectionHeader('Một lần · sắp tới · ${once.length}'),
              ListGroup(children: [for (final e in once) row(e)]),
            ],
            const SizedBox(height: 12),
            NoteBox.text(
              'Mỗi môn lặp lưu một dòng kèm quy tắc lặp, không phải hàng chục dòng. '
              'Đổi phòng, nghỉ, học bù là các dòng ngoại lệ riêng, hoàn tác được.',
              icon: LucideIcons.calendarSync,
            ),
          ]);
        },
      ),
    );
  }
}
