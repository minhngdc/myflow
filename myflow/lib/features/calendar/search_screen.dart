import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import '../../domain/text_normalize.dart';
import '../../state/providers.dart';
import '../tasks/task_widgets.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';
import 'event_detail_screen.dart';

/// Tìm trong lịch và việc đã lưu trên máy: tên, địa điểm, ghi chú. Gõ không dấu vẫn ra ("kinh te" → "Kinh tế").
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).value;
    final q = norm(_q.text);
    bool hit(String? s) => s != null && norm(s).contains(q);
    final now = DateTime.now();
    final events = <CalEvent>[
      if (q.isNotEmpty && data != null)
        ...data.events.where((e) => !e.isPrivate && (hit(e.title) || hit(e.location) || hit(e.notes))),
    ];
    final tasks = <String, TaskOcc>{};
    if (q.isNotEmpty && data != null) {
      for (final o in data.taskOccurrences(addDays(dateOnly(now), -60), addDays(dateOnly(now), 120),
          keepOverdue: true, undated: true)) {
        if (hit(o.task.title) || hit(o.task.notes)) tasks.putIfAbsent(o.task.id, () => o);
      }
    }
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Tên sự kiện, địa điểm, ghi chú…',
            prefixIcon: Icon(LucideIcons.search, size: 19),
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          if (_q.text.isNotEmpty)
            IconButton(tooltip: 'Xoá chữ', icon: const Icon(LucideIcons.x), onPressed: () => setState(_q.clear)),
        ],
      ),
      body: FlowList(top: 8, children: [
        if (q.isEmpty)
          const EmptyState(
              icon: LucideIcons.search,
              sticker: Sticker.ready,
              title: 'Tìm trong lịch và việc',
              message: 'Gõ có dấu hay không dấu đều được.')
        else if (events.isEmpty && tasks.isEmpty)
          const EmptyState(icon: LucideIcons.searchX, sticker: Sticker.noData, title: 'Không tìm thấy mục nào')
        else ...[
          if (events.isNotEmpty) ...[
            SectionHeader('Sự kiện', count: events.length, first: true),
            ListGroup(inset: 64, children: [
              for (final e in events)
                ListRow(
                  lead: LeadIcon(kindIcon(e.kind), tone: kindTone(e.kind)),
                  title: e.title,
                  subtitle: '${e.recurring ? 'Lặp · ' : ''}${weekdayName(e.start)} ${dmy(e.start)} · ${hm(e.start)}'
                      '${e.location == null ? '' : ' · ${e.location}'}',
                  chevron: true,
                  onTap: () => pushScreen(context, EventDetailScreen(eventId: e.id)),
                ),
            ]),
          ],
          if (tasks.isNotEmpty) ...[
            SectionHeader('Việc', count: tasks.length),
            ListGroup(inset: 52, children: [for (final o in tasks.values) TaskTile(occ: o, now: now)]),
          ],
        ],
      ]),
    );
  }
}
