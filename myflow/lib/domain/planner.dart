import 'dart:math' as math;

import 'models.dart';

class ScoredTask {
  const ScoredTask(this.task, this.score, this.fits, {this.priority = 0, this.urgency = 0, this.fit = 0});
  final TaskItem task;
  final double score;
  final bool fits;

  /// Ba thành phần của U (đã nhân trọng số), để hiện "ưu tiên · độ gấp · độ vừa".
  final double priority;
  final double urgency;
  final double fit;
}

/// Một khối làm việc đặt vào khoảng trống (E2, xếp theo EDF).
class PlannedBlock {
  const PlannedBlock(this.task, this.start, this.end);
  final TaskItem task;
  final DateTime start;
  final DateTime end;
  int get minutes => end.difference(start).inMinutes;
}

class BlockPlan {
  const BlockPlan(this.blocks, this.unplaced);
  final List<PlannedBlock> blocks;

  /// Việc → số phút chưa xếp được trước hạn.
  final Map<TaskItem, int> unplaced;
}

/// Mốc ôn tập tính lùi từ một kỳ thi hoặc hạn lớn (E3).
class Milestone {
  const Milestone(this.due, this.minutes, this.index);
  final DateTime due;
  final int minutes;
  final int index;
}

class DeadlineCheck {
  const DeadlineCheck(this.task, this.requiredMin, this.availableMin);
  final TaskItem task;
  final int requiredMin; // tổng thời gian còn phải làm của các việc có hạn ≤ hạn này
  final int availableMin; // tổng giờ trống từ bây giờ tới hạn này
  int get deficitMin => math.max(0, requiredMin - availableMin);
  bool get overloaded => deficitMin > 0;
}

/// Bây giờ làm gì (mục 17F) và kiểm tra kịp hạn theo EDF (mục 17G).
class Planner {
  Planner({this.dayStartMin = 7 * 60, this.dayEndMin = 22 * 60, this.minSlotMin = 20});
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
  List<ScoredTask> nowWhat(List<TaskItem> tasks, TimeRange slot, DateTime now, {double k = 1.0, int top = 3}) {
    final len = slot.duration.inMinutes.toDouble();
    if (len <= 0) return const [];
    final scored = <ScoredTask>[];
    for (final t in tasks) {
      if (t.done) continue;
      if (t.due != null && t.due!.isBefore(now)) continue; // đã quá hạn: bỏ qua
      final d = t.estimateMin * k;
      final fits = d <= len;
      final due = t.due;
      final hoursLeft = due == null ? 24.0 * 14 : due.difference(now).inMinutes / 60.0;
      final urgency = math.exp(-math.max(0.0, hoursLeft) / 48.0);
      final fit = fits ? 1 - (len - d) / len : 0.2; // dài hơn khoảng trống: gợi ý làm một phần
      final pp = 0.3 * (t.priority / 3.0);
      final uu = 0.5 * urgency;
      final ff = 0.2 * fit;
      scored.add(ScoredTask(t, pp + uu + ff, fits, priority: pp, urgency: uu, fit: ff));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(top).toList();
  }

  /// R(D_i) ≤ A(now, D_i) với mọi hạn D_i, xếp theo hạn sớm nhất.
  List<DeadlineCheck> edf(List<TaskItem> tasks, List<TimeRange> busy, DateTime now, {double k = 1.0}) {
    final open = tasks.where((t) => !t.done && t.due != null && t.due!.isAfter(now)).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final out = <DeadlineCheck>[];
    var required = 0.0;
    for (final t in open) {
      required += t.estimateMin * k;
      final free = freeSlots(busy, now, t.due!).fold<int>(0, (s, r) => s + r.duration.inMinutes);
      out.add(DeadlineCheck(t, required.round(), free));
    }
    return out;
  }

  /// Xếp từng việc theo hạn sớm nhất vào khoảng trống sớm nhất, khối ≥ [minBlock] phút.
  BlockPlan scheduleBlocks(List<TaskItem> tasks, List<TimeRange> busy, DateTime now,
      {double k = 1.0, int minBlock = 25, int horizonDays = 14}) {
    final open = tasks.where((t) => !t.done && t.due != null && t.due!.isAfter(now)).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final horizon = DateTime(now.year, now.month, now.day + horizonDays);
    final slots = freeSlots(busy, now, horizon).map((r) => [r.start, r.end]).toList();
    final blocks = <PlannedBlock>[];
    final unplaced = <TaskItem, int>{};
    for (final t in open) {
      var left = (t.estimateMin * k).round();
      for (final s in slots) {
        if (left <= 0) break;
        final start = s[0];
        final end = s[1].isAfter(t.due!) ? t.due! : s[1];
        final room = end.difference(start).inMinutes;
        if (room < minBlock && room < left) continue;
        if (room <= 0) continue;
        final take = room < left ? room : left;
        final blockEnd = start.add(Duration(minutes: take));
        blocks.add(PlannedBlock(t, start, blockEnd));
        s[0] = blockEnd;
        left -= take;
      }
      if (left > 0) unplaced[t] = left;
    }
    blocks.sort((a, b) => a.start.compareTo(b.start));
    return BlockPlan(blocks, unplaced);
  }

  /// Chia [totalMin] phút ôn thành các mốc tính lùi từ [target]: mỗi mốc cách nhau
  /// khoảng [everyDays] ngày, mốc cuối 1 ngày trước, mốc cuối nhẹ hơn (ôn lại).
  static List<Milestone> backward(DateTime target, int totalMin, DateTime now,
      {int everyDays = 14, int maxMilestones = 6}) {
    final last = DateTime(target.year, target.month, target.day - 1, 21);
    if (!last.isAfter(now)) return [Milestone(target, totalMin, 0)];
    final days = last.difference(now).inDays;
    var n = (days / everyDays).ceil();
    if (n < 1) n = 1;
    if (n > maxMilestones) n = maxMilestones;
    final weights = List<double>.generate(n, (i) => i == n - 1 && n > 1 ? 0.6 : 1.0);
    final sum = weights.fold<double>(0, (a, b) => a + b);
    final out = <Milestone>[];
    var given = 0;
    for (var i = 0; i < n; i++) {
      final back = (n - 1 - i) * days / n;
      final d = last.subtract(Duration(minutes: (back * 24 * 60).round()));
      final due = DateTime(d.year, d.month, d.day, 21);
      final m = i == n - 1 ? totalMin - given : (totalMin * weights[i] / sum).round();
      given += m;
      out.add(Milestone(due, m, i));
    }
    return out;
  }

  /// k ← (1−λ)k + λ·(thực tế / ước lượng), mục 17H.
  static double updateK(double k, int actualMin, int estimateMin, {double lambda = 0.3}) =>
      (1 - lambda) * k + lambda * (actualMin / math.max(1, estimateMin));
}
