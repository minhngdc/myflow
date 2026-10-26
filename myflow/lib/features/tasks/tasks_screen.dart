import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/quick_parser.dart';
import '../../domain/tasks.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../state/providers.dart';
import '../calendar/event_actions.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import 'task_widgets.dart';

/// Bộ lọc của tab Việc (V15 mục 4.2).
enum TaskFilter { open, today, upcoming, overdue, undated, done }

const _filterLabels = {
  TaskFilter.open: 'Đang làm',
  TaskFilter.today: 'Hôm nay',
  TaskFilter.upcoming: 'Sắp tới',
  TaskFilter.overdue: 'Quá hạn',
  TaskFilter.undated: 'Chưa có hạn',
  TaskFilter.done: 'Đã xong',
};

/// Tab Việc (V15 mục 2): danh sách việc cá nhân, tách khỏi Lịch. Việc chỉ cần tên; hạn tuỳ chọn. Gõ nhanh một câu
/// ("nộp báo cáo thứ 6 14h") là có hạn ngay. Không Timeline, không Kanban, không giao việc.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  TaskFilter _filter = TaskFilter.open;
  final _add = TextEditingController();
  final _focus = FocusNode();
  QuickResult? _parsed;
  bool _ignoreDate = false;

  @override
  void dispose() {
    _add.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onType(AppData data) {
    final t = _add.text.trim();
    setState(() {
      _parsed = t.isEmpty ? null : QuickParser(VnDateTimeParser(periods: data.periods)).parse(t, DateTime.now());
      if (t.isEmpty) _ignoreDate = false;
    });
  }

  /// Hạn đọc được từ câu đang gõ (null nếu không có ngày hoặc người dùng bỏ).
  DateTime? get _due {
    final q = _parsed;
    if (q == null || !q.hasDate || q.start == null || _ignoreDate) return null;
    final s = q.start!;
    return q.hasTime ? s : DateTime(s.year, s.month, s.day, 23, 59);
  }

  Future<void> _quickAdd() async {
    final raw = _add.text.trim();
    if (raw.isEmpty) return;
    final due = _due;
    final title = due != null && (_parsed?.title.trim().isNotEmpty ?? false) ? _parsed!.title.trim() : raw;
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    _add.clear();
    setState(() {
      _parsed = null;
      _ignoreDate = false;
    });
    await saveTask(ref, messenger, TaskItem(id: newId(), title: title, due: due, createdAt: DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) => _body(context, data),
    );
  }

  Widget _body(BuildContext context, AppData data) {
    final p = context.flow;
    final now = DateTime.now();
    final today = dateOnly(now);
    final all = data.taskOccurrences(addDays(today, -90), addDays(today, 180), keepOverdue: true, undated: true);
    final open = all.where((o) => !o.done).toList();
    final done = all.where((o) => o.done).toList()
      ..sort((a, b) => (b.task.completedAt ?? b.due).compareTo(a.task.completedAt ?? a.due));
    final overdue = open.where((o) => o.overdue(now)).toList();
    final todayList = open.where((o) => o.dated && !o.overdue(now) && sameDay(o.due, now)).toList();
    final tomorrow = open.where((o) => o.dated && !o.overdue(now) && sameDay(o.due, addDays(today, 1))).toList();
    final later = open.where((o) => o.dated && !o.overdue(now) && !o.due.isBefore(addDays(today, 2))).toList();
    final upcoming = [...tomorrow, ...later];
    final undated = open.where((o) => !o.dated).toList();
    final counts = {
      TaskFilter.open: open.length,
      TaskFilter.today: todayList.length,
      TaskFilter.upcoming: upcoming.length,
      TaskFilter.overdue: overdue.length,
      TaskFilter.undated: undated.length,
      TaskFilter.done: done.length,
    };
    // Tiến độ hôm nay: việc hạn hôm nay (xong hoặc chưa) và việc chưa hạn đã xong trong ngày.
    final todayAll = all.where((o) => o.dated && sameDay(o.due, now)).toList();
    final todayDone = todayAll.where((o) => o.done).length;

    Widget section(String title, List<TaskOcc> list, {int index = 0}) => list.isEmpty
        ? const SizedBox.shrink()
        : FadeSlideIn(
            index: index,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionHeader(title, count: list.length),
              ListGroup(inset: 52, children: [
                for (final o in list) TaskTile(key: ValueKey(o.task.id + o.key), occ: o, now: now),
              ]),
            ]),
          );

    final List<Widget> list = switch (_filter) {
      TaskFilter.open => [
          section('Quá hạn', overdue),
          section('Hôm nay', todayList, index: 1),
          section('Ngày mai', tomorrow, index: 2),
          section('Sắp tới', later, index: 3),
          section('Chưa có hạn', undated, index: 4),
        ],
      TaskFilter.today => [section('Hạn hôm nay', todayList)],
      TaskFilter.upcoming => [section('Ngày mai', tomorrow), section('Sau đó', later, index: 1)],
      TaskFilter.overdue => [section('Quá hạn', overdue)],
      TaskFilter.undated => [section('Chưa có hạn', undated)],
      TaskFilter.done => [section('Đã xong', done.take(60).toList())],
    };
    final empty = (counts[_filter] ?? 0) == 0;

    return FlowList(top: 2, children: [
      // ---- Thêm nhanh ----
      _QuickAddBar(
        controller: _add,
        focus: _focus,
        due: _due,
        hasParsedDate: (_parsed?.hasDate ?? false) && !_ignoreDate,
        onChanged: () => _onType(data),
        onSubmit: _quickAdd,
        onClearDate: () => setState(() => _ignoreDate = true),
      ),
      const SizedBox(height: 12),
      if (todayAll.isNotEmpty)
        FadeSlideIn(
          child: FlowCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(children: [
              const KitIcon('tasks', size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      todayDone == todayAll.length
                          ? 'Xong hết việc hạn hôm nay'
                          : 'Hôm nay xong $todayDone/${todayAll.length} việc',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
                  const SizedBox(height: 8),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: todayDone / todayAll.length),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => FlowBar(value: v, height: 7, color: p.base(Tone.group)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      // ---- Bộ lọc ----
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final f in TaskFilter.values) ...[
              _FilterChip(
                label: _filterLabels[f]!,
                count: counts[f] ?? 0,
                selected: _filter == f,
                alert: f == TaskFilter.overdue && (counts[f] ?? 0) > 0,
                onTap: () => setState(() => _filter = f),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        child: KeyedSubtree(
          key: ValueKey(_filter),
          child: empty ? _empty(context) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: list),
        ),
      ),
      const SizedBox(height: 18),
      const NoteBox(
        icon: LucideIcons.info,
        child: Text('Việc có hạn hiện thành mốc trên Lịch, không chiếm giờ bận. Muốn dành giờ để làm: mở việc → '
            '“Xếp thời gian làm”.'),
      ),
    ]);
  }

  Widget _empty(BuildContext context) {
    void add() => _focus.requestFocus();
    return switch (_filter) {
      TaskFilter.done => const EmptyState(
          icon: LucideIcons.listChecks,
          sticker: Sticker.noData,
          title: 'Chưa có việc nào xong',
          message: 'Chạm vòng tròn bên trái một việc để đánh dấu xong.'),
      TaskFilter.overdue => const EmptyState(
          icon: LucideIcons.circleCheckBig,
          sticker: Sticker.success,
          tone: Tone.group,
          title: 'Không có việc quá hạn',
          message: 'Mọi việc đều trong hạn. Cứ thong thả nhé.'),
      TaskFilter.undated => EmptyState(
          icon: LucideIcons.inbox,
          sticker: Sticker.ready,
          title: 'Chưa có việc nào không hạn',
          message: 'Gõ tên việc vào ô phía trên rồi nhấn Thêm. Không cần chọn ngày.',
          actions: [OutlinedButton(onPressed: add, child: const Text('Thêm việc'))]),
      _ => EmptyState(
          icon: LucideIcons.circleCheckBig,
          sticker: Sticker.taskDone,
          tone: Tone.group,
          title: _filter == TaskFilter.open ? 'Không còn việc nào đang chờ' : 'Không có việc nào ở đây',
          message: 'Gõ “nộp báo cáo thứ 6 14h” vào ô phía trên: MyFlow tự hiểu hạn.',
          actions: [OutlinedButton(onPressed: add, child: const Text('Thêm việc'))]),
    };
  }
}

/// Ô thêm việc nhanh: gõ tên (có thể kèm ngày giờ), Enter để lưu. Ngày giờ đọc được hiện thành chip, chạm × để bỏ.
class _QuickAddBar extends StatelessWidget {
  const _QuickAddBar({
    required this.controller,
    required this.focus,
    required this.due,
    required this.hasParsedDate,
    required this.onChanged,
    required this.onSubmit,
    required this.onClearDate,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final DateTime? due;
  final bool hasParsedDate;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onClearDate;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: p.cardShadow),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: p.cardBorder),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const SizedBox(width: 8),
              Icon(LucideIcons.circlePlus, size: 22, color: p.base(Tone.klass)),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  maxLength: 110,
                  decoration: const InputDecoration(
                    hintText: 'Thêm việc… vd: nộp báo cáo thứ 6 14h',
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                  ),
                  onChanged: (_) => onChanged(),
                  onSubmitted: (_) => onSubmit(),
                ),
              ),
              ListenableBuilder(
                listenable: controller,
                builder: (_, __) => AnimatedScale(
                  scale: controller.text.trim().isEmpty ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  child: IconButton.filled(
                    tooltip: 'Thêm việc',
                    onPressed: onSubmit,
                    icon: const Icon(LucideIcons.arrowUp, size: 20),
                  ),
                ),
              ),
            ]),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: due == null || !hasParsedDate
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 8, 8),
                      child: Row(children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
                          decoration:
                              BoxDecoration(color: p.soft(Tone.deadline), borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(LucideIcons.hourglass, size: 13, color: p.strong(Tone.deadline)),
                            const SizedBox(width: 5),
                            Text(
                                'Hạn ${dayLabel(due!, now).toLowerCase()}'
                                '${due!.hour == 23 && due!.minute == 59 ? '' : ' · ${hm(due!)}'}',
                                style: TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w800, color: p.strong(Tone.deadline))),
                            InkResponse(
                              radius: 14,
                              onTap: onClearDate,
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(LucideIcons.x, size: 13, color: p.strong(Tone.deadline)),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(child: Muted('Chạm × nếu đọc nhầm', size: 12)),
                      ]),
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.alert = false,
  });
  final String label;
  final int count;
  final bool selected;
  final bool alert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = selected ? p.paper : (alert ? p.strong(Tone.alert) : p.ink2);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $count',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.ink : p.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? p.ink : (alert ? p.base(Tone.alert).withValues(alpha: 0.5) : p.line)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: fg)),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Text('$count',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? p.paper.withValues(alpha: 0.75) : (alert ? p.strong(Tone.alert) : p.ink3))),
            ],
          ]),
        ),
      ),
    );
  }
}
