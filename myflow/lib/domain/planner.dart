import 'dart:math' as math;

import 'models.dart';

class ScoredTask {
  const ScoredTask(this.task, this.score, this.fits);
  final TaskItem task;
  final double score;
  final bool fits;
}

class DeadlineCheck {
  const DeadlineCheck(this.task, this.requiredMin, this.availableMin);
  final TaskItem task;
  final int
      requiredMin; // tổng thời gian còn phải làm của các việc có hạn ≤ hạn này
  final int availableMin; // tổng giờ trống từ bây giờ tới hạn này
  int get deficitMin => math.max(0, requiredMin - availableMin);
  bool get overloaded => deficitMin > 0;
}

class StudyBlock {
  const StudyBlock(this.task, this.range);
  final TaskItem task;
  final TimeRange range;
}

class StudyPlan {
  const StudyPlan(this.blocks, this.unplaced);
  final List<StudyBlock> blocks;

  /// Việc → số khối chưa xếp được vì không đủ giờ trống.
  final Map<TaskItem, int> unplaced;
}

/// Bây giờ làm gì (mục 17F) và kiểm tra kịp hạn theo EDF (mục 17G).
class Planner {
  Planner(
      {this.dayStartMin = 7 * 60,
      this.dayEndMin = 22 * 60,
      this.minSlotMin = 20});
  final int dayStartMin;
  final int dayEndMin;
  final int minSlotMin;

  /// Khoảng trống trong giờ thức, dài ít nhất [minSlotMin] phút.
  List<TimeRange> freeSlots(List<TimeRange> busy, DateTime from, DateTime to) {
    final sorted = [...busy]..sort((a, b) => a.start.compareTo(b.start));
    final out = <TimeRange>[];
    var day = DateTime(from.year, from.month, from.day);
    while (day.isBefore(to)) {
      final dayStart = day.add(Duration(minutes: dayStartMin));
      final dayEnd0 = day.add(Duration(minutes: dayEndMin));
      var cursor = from.isAfter(dayStart) ? from : dayStart;
      final dayEnd = to.isBefore(dayEnd0) ? to : dayEnd0;
      for (final b in sorted) {
        if (!b.end.isAfter(cursor) || !b.start.isBefore(dayEnd)) continue;
        if (b.start.isAfter(cursor)) _push(out, cursor, b.start);
        if (b.end.isAfter(cursor)) cursor = b.end;
      }
      if (dayEnd.isAfter(cursor)) _push(out, cursor, dayEnd);
      day = DateTime(day.year, day.month, day.day + 1);
    }
    return out;
  }

  void _push(List<TimeRange> out, DateTime s, DateTime e) {
    if (e.difference(s).inMinutes >= minSlotMin) out.add(TimeRange(s, e));
  }

  /// U(t,s) = 0.3·ưu tiên + 0.5·độ gấp + 0.2·độ vừa khít (trọng số là giả định ban đầu).
  List<ScoredTask> nowWhat(List<TaskItem> tasks, TimeRange slot, DateTime now,
      {double k = 1.0, int top = 3}) {
    final len = slot.duration.inMinutes.toDouble();
    if (len <= 0) return const [];
    final scored = <ScoredTask>[];
    for (final t in tasks) {
      if (t.done) continue;
      if (t.due != null && t.due!.isBefore(now)) continue; // đã quá hạn: bỏ qua
      final d = t.estimateMin * k;
      final fits = d <= len;
      final due = t.due;
      final hoursLeft =
          due == null ? 24.0 * 14 : due.difference(now).inMinutes / 60.0;
      final urgency = math.exp(-math.max(0.0, hoursLeft) / 48.0);
      final fit = fits
          ? 1 - (len - d) / len
          : 0.2; // dài hơn khoảng trống: gợi ý làm một phần
      final u = 0.3 * (t.priority / 3.0) + 0.5 * urgency + 0.2 * fit;
      scored.add(ScoredTask(t, u, fits));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(top).toList();
  }

  /// R(D_i) ≤ A(now, D_i) với mọi hạn D_i, xếp theo hạn sớm nhất.
  List<DeadlineCheck> edf(
      List<TaskItem> tasks, List<TimeRange> busy, DateTime now,
      {double k = 1.0}) {
    final open = tasks
        .where((t) => !t.done && t.due != null && t.due!.isAfter(now))
        .toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final out = <DeadlineCheck>[];
    var required = 0.0;
    for (final t in open) {
      required += t.estimateMin * k;
      final free = freeSlots(busy, now, t.due!)
          .fold<int>(0, (s, r) => s + r.duration.inMinutes);
      out.add(DeadlineCheck(t, required.round(), free));
    }
    return out;
  }

  /// Xếp khối [blockMin] phút vào khoảng trống theo EDF: việc có hạn sớm được xếp trước,
  /// mỗi khối nằm trọn trong giờ trống và kết thúc trước hạn. Việc không đủ chỗ được báo trong [StudyPlan.unplaced].
  StudyPlan scheduleBlocks(
      List<TaskItem> tasks, List<TimeRange> busy, DateTime now,
      {double k = 1.0, int blockMin = 25, int horizonDays = 14}) {
    final open = tasks
        .where((t) => !t.done && t.due != null && t.due!.isAfter(now))
        .toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final free = freeSlots(busy, now, now.add(Duration(days: horizonDays)));
    final blocks = <StudyBlock>[];
    final unplaced = <TaskItem, int>{};
    for (final t in open) {
      final need = (t.estimateMin * k / blockMin).ceil();
      final got = _place(free, blocks, t, need, blockMin, t.due!);
      if (got < need) unplaced[t] = need - got;
    }
    blocks.sort((a, b) => a.range.start.compareTo(b.range.start));
    return StudyPlan(blocks, unplaced);
  }

  /// Chia [totalBlocks] khối ôn cho một kỳ thi, tính lùi từ ngày thi: ngày sát kỳ thi được xếp trước,
  /// mỗi ngày tối đa [perDay] khối (tăng dần nếu chưa đủ chỗ). Không xếp vào ngày thi.
  StudyPlan examBlocks(
      TaskItem exam, DateTime examStart, List<TimeRange> busy, DateTime now,
      {int totalBlocks = 8, int blockMin = 25, int perDay = 2}) {
    final examDay = DateTime(examStart.year, examStart.month, examStart.day);
    final free = freeSlots(busy, now, examDay);
    final blocks = <StudyBlock>[];
    var cap = perDay;
    while (blocks.length < totalBlocks && cap <= perDay + 6) {
      for (var d = examDay.subtract(const Duration(days: 1));
          !d.isBefore(DateTime(now.year, now.month, now.day)) &&
              blocks.length < totalBlocks;
          d = DateTime(d.year, d.month, d.day - 1)) {
        final onDay = blocks.where((b) => _sameDay(b.range.start, d)).length;
        final room = math.min(cap - onDay, totalBlocks - blocks.length);
        if (room <= 0) continue;
        for (var placed = 0; placed < room; placed++) {
          final r = _takeFromEnd(free, d, blockMin);
          if (r == null) break;
          blocks.add(StudyBlock(exam, r));
        }
      }
      cap++;
    }
    blocks.sort((a, b) => a.range.start.compareTo(b.range.start));
    final missing = totalBlocks - blocks.length;
    return StudyPlan(blocks, missing > 0 ? {exam: missing} : const {});
  }

  int _place(List<TimeRange> free, List<StudyBlock> out, TaskItem t, int need,
      int blockMin, DateTime due) {
    var got = 0;
    while (got < need) {
      TimeRange? slot;
      for (final r in free) {
        final end = r.end.isAfter(due) ? due : r.end;
        if (end.difference(r.start).inMinutes >= blockMin) {
          slot = r;
          break;
        }
      }
      if (slot == null) break;
      final start = slot.start;
      final block = TimeRange(start, start.add(Duration(minutes: blockMin)));
      out.add(StudyBlock(t, block));
      free.remove(slot);
      if (slot.end.difference(block.end).inMinutes >= minSlotMin) {
        free.insert(0, TimeRange(block.end, slot.end));
        free.sort((a, b) => a.start.compareTo(b.start));
      }
      got++;
    }
    return got;
  }

  /// Lấy một khối ở cuối khoảng trống muộn nhất của ngày [day] (sát kỳ thi hơn), cập nhật [free].
  TimeRange? _takeFromEnd(List<TimeRange> free, DateTime day, int blockMin) {
    TimeRange? slot;
    for (final r in free) {
      if (_sameDay(r.start, day) &&
          r.duration.inMinutes >= blockMin &&
          (slot == null || r.start.isAfter(slot.start))) {
        slot = r;
      }
    }
    if (slot == null) return null;
    final block =
        TimeRange(slot.end.subtract(Duration(minutes: blockMin)), slot.end);
    free.remove(slot);
    final rest = TimeRange(slot.start, block.start);
    if (rest.duration.inMinutes >= minSlotMin) free.add(rest);
    return block;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// k ← (1−λ)k + λ·(thực tế / ước lượng), mục 17H.
  static double updateK(double k, int actualMin, int estimateMin,
          {double lambda = 0.3}) =>
      (1 - lambda) * k + lambda * (actualMin / math.max(1, estimateMin));
}
