import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import '../calendar/event_actions.dart';
import '../calendar/quick_create.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/ui.dart';

/// Lựa chọn nhắc cho việc (phút trước hạn); null là mặc định 1 ngày và 3 giờ trước.
const taskReminderChoices = <int?, String>{
  null: '1 ngày và 3 giờ trước',
  -1: 'Không nhắc',
  0: 'Đúng hạn',
  30: '30 phút trước',
  60: '1 giờ trước',
  180: '3 giờ trước',
  1440: '1 ngày trước',
};

/// Chi tiết và biểu mẫu việc cần làm (V15 mục 4.2): chỉ tên là bắt buộc; hạn, lặp, nhắc, ghi chú tuỳ chọn.
/// Đánh dấu xong, sửa, xoá kèm Hoàn tác. "Xếp thời gian làm" tạo một sự kiện riêng để giữ giờ (việc tự nó không
/// chiếm giờ bận). Không bắt tạo dự án hay danh sách.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, this.task, this.occ, this.draft});

  /// Việc đang xem/sửa; null là tạo mới.
  final TaskItem? task;

  /// Lần đang xem của việc lặp (để đánh dấu xong đúng lần đó).
  final TaskOcc? occ;
  final TaskItem? draft;

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  late final TaskItem _base;
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late DateTime? _due;
  late Repeat _repeat;
  late int? _reminder;
  String? _error;

  bool get _editing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _base = widget.task ??
        widget.draft ??
        TaskItem(id: newId(), title: '', due: DateTime(now.year, now.month, now.day, 18), createdAt: now);
    _title = TextEditingController(text: _base.title);
    _notes = TextEditingController(text: _base.notes ?? '');
    _due = (widget.occ?.dated ?? false) ? widget.occ!.due : _base.due;
    _repeat = _base.repeat;
    _reminder = _base.reminderMin;
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime cur) async {
    final d =
        await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    return DateTime(
        d.year, d.month, d.day, (t ?? TimeOfDay.fromDateTime(cur)).hour, (t ?? TimeOfDay.fromDateTime(cur)).minute);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Hãy nhập tên việc.');
      return;
    }
    if (_repeat != Repeat.none && _due == null) {
      setState(() => _error = 'Việc lặp cần có hạn để biết lặp từ ngày nào.');
      return;
    }
    final notes = _notes.text.trim();
    // Với việc lặp, sửa hạn ở một lần là dời cả chuỗi theo cùng độ lệch.
    final occ = widget.occ;
    final cur = _due;
    final baseDue = _base.due;
    final due = (occ != null && occ.dated && cur != null && baseDue != null && _base.repeat != Repeat.none)
        ? baseDue.add(cur.difference(occ.due))
        : cur;
    final next = TaskItem(
      id: _base.id,
      title: title,
      due: due,
      repeat: _repeat,
      until: _base.until,
      notes: notes.isEmpty ? null : notes,
      reminderMin: _reminder,
      sourceId: _base.sourceId,
      done: _base.done,
      doneKeys: _base.doneKeys,
      createdAt: _base.createdAt,
      completedAt: _base.completedAt,
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    await saveTask(ref, messenger, next, before: widget.task);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    final occ = widget.occ ??
        (widget.task == null ? null : TaskOcc(_base, _base.createdAt, _base.due ?? TaskOcc.noDue, _base.done));
    final due = _due;
    Widget row(IconData icon, String label, String value, VoidCallback onTap, {VoidCallback? onClear}) => ListRow(
          lead: LeadIcon(icon, size: 36),
          title: label,
          subtitle: value,
          dense: true,
          onTap: onTap,
          trailing: onClear == null
              ? null
              : IconButton(tooltip: 'Bỏ', icon: const Icon(LucideIcons.x, size: 18), onPressed: onClear),
          chevron: onClear == null,
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Việc cần làm' : 'Việc mới'),
        actions: [
          if (_editing)
            IconButton(
              tooltip: 'Xoá việc',
              icon: const Icon(LucideIcons.trash2),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                if (!await confirmDialog(context, 'Xoá “${_base.title}”?',
                    message: _base.repeat == Repeat.none ? null : 'Xoá cả chuỗi việc lặp này.',
                    ok: 'Xoá',
                    danger: true)) {
                  return;
                }
                if (!context.mounted) return;
                Navigator.pop(context);
                await deleteTask(ref, messenger, _base);
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(onPressed: _save, child: const Text('Lưu')),
          ),
        ],
      ),
      body: FlowList(bottom: 40, children: [
        if (_editing && occ != null) ...[
          FlowCard(
            tone: occ.done ? Tone.group : (occ.overdue(now) ? Tone.alert : Tone.deadline),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(occ.done ? 'Đã xong' : (occ.overdue(now) ? 'Quá hạn' : 'Chưa xong'),
                      style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                  Muted(occ.dated ? 'Hạn ${weekdayName(occ.due)} ${dmy(occ.due)} · ${hm(occ.due)}' : 'Chưa có hạn',
                      size: 13),
                ]),
              ),
              ToneButton(
                label: occ.done ? 'Chưa xong' : 'Xong',
                icon: occ.done ? LucideIcons.rotateCcw : LucideIcons.check,
                tone: Tone.group,
                small: true,
                soft: occ.done,
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(context);
                  await toggleTaskDone(ref, messenger, occ);
                },
              ),
            ]),
          ),
        ],
        TextField(
          controller: _title,
          autofocus: !_editing && _base.title.isEmpty,
          maxLength: 110,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(labelText: 'Tên việc', hintText: 'Gửi báo cáo, thanh toán tiền điện…'),
          onChanged: (_) => _error == null ? null : setState(() => _error = null),
        ),
        ListGroup(inset: 60, children: [
          row(
            LucideIcons.hourglass,
            'Hạn (tuỳ chọn)',
            due == null ? 'Chưa có hạn · chạm để đặt' : '${weekdayName(due)} ${dmy(due)} · ${hm(due)}',
            () async {
              final d = await _pick(due ?? DateTime(now.year, now.month, now.day, 18));
              if (d != null) setState(() => _due = d);
            },
            onClear: due == null
                ? null
                : () => setState(() {
                      _due = null;
                      _repeat = Repeat.none;
                    }),
          ),
        ]),
        if (due == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (label, at) in [
                ('Hôm nay', DateTime(now.year, now.month, now.day, 18)),
                ('Mai', DateTime(now.year, now.month, now.day + 1, 18)),
                ('Cuối tuần', DateTime(now.year, now.month, now.day + (7 - now.weekday), 18)),
              ])
                ActionChip(
                  avatar: const Icon(LucideIcons.plus, size: 15),
                  label: Text(label),
                  onPressed: () => setState(() => _due = at),
                ),
            ]),
          ),
        const SizedBox(height: 12),
        DropdownButtonFormField<Repeat>(
          key: ValueKey('repeat-${due == null}'),
          initialValue: due == null ? Repeat.none : _repeat,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: due == null ? 'Lặp lại (cần có hạn)' : 'Lặp lại',
              prefixIcon: const Icon(LucideIcons.repeat, size: 18)),
          items: [for (final r in Repeat.values) DropdownMenuItem(value: r, child: Text(repeatLabels[r]!))],
          onChanged: due == null ? null : (v) => setState(() => _repeat = v ?? Repeat.none),
        ),
        if (_repeat != Repeat.none)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Muted('Mỗi lần đánh dấu xong riêng; xong một lần không kết thúc chuỗi.', size: 12.5),
          ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int?>(
          initialValue: taskReminderChoices.containsKey(_reminder) ? _reminder : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nhắc', prefixIcon: Icon(LucideIcons.bell, size: 18)),
          items: [for (final e in taskReminderChoices.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _reminder = v),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Ghi chú', alignLabelWithHint: true),
        ),
        if (_editing) ...[
          const SizedBox(height: 14),
          ListGroup(children: [
            ListRow(
              lead: const LeadIcon(LucideIcons.calendarClock, tone: Tone.klass, size: 36),
              title: 'Xếp thời gian làm',
              subtitle: 'Giữ một khung giờ trên Lịch để làm việc này',
              chevron: true,
              dense: true,
              onTap: () {
                final at = due != null && due.isAfter(now.add(const Duration(hours: 3)))
                    ? due.subtract(const Duration(hours: 2))
                    : nextHalfHour(now);
                showQuickCreate(context, ref, start: at, title: 'Làm: ${_title.text.trim()}');
              },
            ),
          ]),
        ],
        if (_base.sourceId != null) ...[
          const SectionHeader('Nguồn'),
          ListGroup(children: [
            ListRow(
              lead: const LeadIcon(LucideIcons.image),
              title: 'Đọc từ ảnh hoặc tin nhắn',
              subtitle: 'Chạm để mở bản gốc có khung chữ đã đọc',
              chevron: true,
              onTap: () => pushScreen(context, SourceViewerScreen(sourceId: _base.sourceId!)),
            ),
          ]),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Icon(LucideIcons.circleAlert, size: 17, color: p.strong(Tone.alert)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(_error!, style: TextStyle(color: p.strong(Tone.alert), fontWeight: FontWeight.w700))),
            ]),
          ),
        const SizedBox(height: 16),
        ToneButton(label: _editing ? 'Lưu thay đổi' : 'Thêm việc', icon: LucideIcons.check, onPressed: _save),
      ]),
    );
  }
}
