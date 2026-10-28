// Việc cần làm (V15 mục 4.2): tách khỏi sự kiện. Chỉ cần tên và trạng thái xong; hạn, ngày bắt đầu, lặp, nhắc,
// ghi chú đều tuỳ chọn. Việc chưa có hạn vẫn hiện trong tab Việc, không chiếm giờ bận trên Lịch.
// Việc lặp (cần có hạn) đánh dấu xong theo từng lần, không dùng một cờ done cho cả chuỗi.
import 'models.dart';

class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    this.start,
    this.due,
    this.repeat = Repeat.none,
    this.until,
    this.notes,
    this.reminderMin,
    this.sourceId,
    this.done = false,
    this.doneKeys = const {},
    required this.createdAt,
    this.completedAt,
  });

  final String id;
  final String title;

  /// Ngày bắt đầu làm (tuỳ chọn).
  final DateTime? start;

  /// Hạn; null là việc chưa có hạn.
  final DateTime? due;
  final Repeat repeat;
  final DateTime? until;
  final String? notes;

  /// Nhắc trước hạn bao nhiêu phút; null là mặc định (1 ngày và 3 giờ trước), âm là không nhắc.
  final int? reminderMin;
  final String? sourceId;

  /// Việc không lặp: đã xong hay chưa.
  final bool done;

  /// Việc lặp: các lần đã xong, khoá là ngày hạn của lần đó (yyyymmdd).
  final Set<String> doneKeys;
  final DateTime createdAt;
  final DateTime? completedAt;

  bool get hasDue => due != null;

  DateTime? get startOrDue => start ?? due;

  TaskItem copyWith({
    String? id,
    String? title,
    DateTime? start,
    bool clearStart = false,
    DateTime? due,
    bool clearDue = false,
    Repeat? repeat,
    DateTime? until,
    bool clearUntil = false,
    String? notes,
    int? reminderMin,
    bool? done,
    Set<String>? doneKeys,
    DateTime? completedAt,
  }) =>
      TaskItem(
        id: id ?? this.id,
        title: title ?? this.title,
        start: clearStart ? null : (start ?? this.start),
        due: clearDue ? null : (due ?? this.due),
        repeat: repeat ?? this.repeat,
        until: clearUntil ? null : (until ?? this.until),
        notes: notes ?? this.notes,
        reminderMin: reminderMin ?? this.reminderMin,
        sourceId: sourceId,
        done: done ?? this.done,
        doneKeys: doneKeys ?? this.doneKeys,
        createdAt: createdAt,
        completedAt: completedAt ?? this.completedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'start_at': start?.millisecondsSinceEpoch,
        'due_at': due?.millisecondsSinceEpoch,
        'repeat': repeat.name,
        'until_at': until?.millisecondsSinceEpoch,
        'notes': notes,
        'reminder_min': reminderMin,
        'source_id': sourceId,
        'done': done ? 1 : 0,
        'done_keys': doneKeys.join(','),
        'created_at': createdAt.millisecondsSinceEpoch,
        'completed_at': completedAt?.millisecondsSinceEpoch,
      };

  factory TaskItem.fromMap(Map<String, Object?> m) {
    DateTime? dt(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
    return TaskItem(
      id: m['id'] as String,
      title: m['title'] as String,
      start: dt(m['start_at']),
      due: dt(m['due_at']),
      repeat: repeatFrom(m['repeat'] as String?),
      until: dt(m['until_at']),
      notes: m['notes'] as String?,
      reminderMin: m['reminder_min'] as int?,
      sourceId: m['source_id'] as String?,
      done: (m['done'] as int? ?? 0) == 1,
      doneKeys: ((m['done_keys'] as String?) ?? '').split(',').where((s) => s.isNotEmpty).toSet(),
      createdAt: dt(m['created_at']) ?? DateTime.now(),
      completedAt: dt(m['completed_at']),
    );
  }
}

/// Một lần cụ thể của việc (việc lặp có nhiều lần, mỗi lần đánh dấu xong riêng). Việc chưa có hạn có một lần duy
/// nhất với [due] là mốc [noDue] (xếp cuối khi sắp theo hạn, không bao giờ quá hạn).
class TaskOcc {
  const TaskOcc(this.task, this.start, this.due, this.done);
  final TaskItem task;
  final DateTime start;
  final DateTime due;
  final bool done;

  static final DateTime noDue = DateTime(9999, 12, 31, 23, 59);

  /// Có hạn thật (không phải việc chưa có hạn).
  bool get dated => task.due != null;

  String get key => occKey(due);

  bool overdue(DateTime now) => dated && !done && due.isBefore(now);

  static String occKey(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
}

/// Các lần của việc có hạn trong [from, to). Việc không lặp chưa xong mà quá hạn vẫn được giữ nếu [keepOverdue].
/// [undated]: thêm cả việc chưa có hạn (chỉ dùng cho danh sách Việc, không dùng cho Lịch).
List<TaskOcc> expandTasks(List<TaskItem> tasks, DateTime from, DateTime to,
    {bool keepOverdue = false, bool undated = false}) {
  final out = <TaskOcc>[];
  for (final t in tasks) {
    final tDue = t.due;
    if (tDue == null) {
      if (undated) out.add(TaskOcc(t, t.start ?? t.createdAt, TaskOcc.noDue, t.done));
      continue;
    }
    final first = t.start ?? tDue;
    final span = tDue.difference(first);
    if (t.repeat == Repeat.none) {
      final overlaps = first.isBefore(to) && !tDue.isBefore(from);
      if (overlaps || (keepOverdue && !t.done && tDue.isBefore(from))) {
        out.add(TaskOcc(t, first, tDue, t.done));
      }
      continue;
    }
    for (final due in repeatDates(tDue, t.repeat, from.subtract(span), to, until: t.until)) {
      if (due.isBefore(from) && !(keepOverdue && !t.doneKeys.contains(TaskOcc.occKey(due)))) continue;
      out.add(TaskOcc(t, due.subtract(span), due, t.doneKeys.contains(TaskOcc.occKey(due))));
    }
  }
  out.sort((a, b) => a.due.compareTo(b.due));
  return out;
}

/// Các mốc của quy tắc lặp bắt đầu từ [first], nằm trong [from, to). Tháng không có ngày đó (31, 29/02) thì bỏ qua.
Iterable<DateTime> repeatDates(DateTime first, Repeat repeat, DateTime from, DateTime to, {DateTime? until}) sync* {
  if (repeat == Repeat.none) {
    if (!first.isBefore(from) && first.isBefore(to)) yield first;
    return;
  }
  var k = 0;
  if (repeat == Repeat.daily || repeat == Repeat.weekly) {
    final step = repeat == Repeat.daily ? 1 : 7;
    if (first.isBefore(from)) {
      final days = DateTime(from.year, from.month, from.day).difference(DateTime(first.year, first.month, first.day));
      k = days.inDays ~/ step;
    }
    if (k > 0) k -= 1;
  }
  for (var guard = 0; guard < 6000; guard++, k++) {
    DateTime d;
    switch (repeat) {
      case Repeat.daily:
        d = DateTime(first.year, first.month, first.day + k, first.hour, first.minute);
      case Repeat.weekly:
        d = DateTime(first.year, first.month, first.day + 7 * k, first.hour, first.minute);
      case Repeat.monthly:
        d = DateTime(first.year, first.month + k, first.day, first.hour, first.minute);
        if (d.day != first.day) continue;
      case Repeat.yearly:
        d = DateTime(first.year + k, first.month, first.day, first.hour, first.minute);
        if (d.month != first.month) continue;
      case Repeat.none:
        return;
    }
    if (!d.isBefore(to)) return;
    if (until != null && d.isAfter(until)) return;
    if (!d.isBefore(from)) yield d;
  }
}
