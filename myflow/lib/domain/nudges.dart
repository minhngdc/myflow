import 'models.dart';

/// Một lời nhắc "Hội mình lâu chưa gặp" (N1).
class GroupNudge {
  const GroupNudge({required this.team, required this.gapDays, required this.thresholdDays, required this.lastMet});
  final Team team;
  final int gapDays;
  final int thresholdDays;
  final DateTime lastMet;
}

/// Nhắc rủ theo buổi hẹn cuối của nhóm (mục 10L).
/// gap_g = hôm nay − ngày buổi hẹn đã chốt và đã qua gần nhất của nhóm g. Nhắc khi gap_g > T_g,
/// T_g mặc định [defaultThreshold] ngày, hoặc theo nhịp trung bình của nhóm khi đã có từ 3 buổi.
/// Chỉ dùng dữ liệu trên máy của chính người dùng.
class Nudges {
  static List<GroupNudge> due(List<Team> teams, List<Occurrence> meetings, DateTime now,
      {int defaultThreshold = 30, Set<String> off = const {}}) {
    final today = DateTime(now.year, now.month, now.day);
    final out = <GroupNudge>[];
    for (final t in teams) {
      if (off.contains(t.id)) continue;
      final past = meetings
          .where((o) => o.event.teamId == t.id && o.event.kind == EventKind.meeting && o.end.isBefore(now))
          .map((o) => DateTime(o.start.year, o.start.month, o.start.day))
          .toSet()
          .toList()
        ..sort();
      if (past.isEmpty) continue;
      final upcoming = meetings.any((o) => o.event.teamId == t.id && o.event.kind == EventKind.meeting && o.end.isAfter(now));
      if (upcoming) continue;
      final threshold = thresholdFor(past, defaultThreshold);
      final gap = today.difference(past.last).inDays;
      if (gap > threshold) {
        out.add(GroupNudge(team: t, gapDays: gap, thresholdDays: threshold, lastMet: past.last));
      }
    }
    out.sort((a, b) => b.gapDays.compareTo(a.gapDays));
    return out;
  }

  /// Nhịp trung bình giữa các buổi (từ 3 buổi trở lên), kẹp trong 7–90 ngày.
  static int thresholdFor(List<DateTime> pastDays, int defaultThreshold) {
    if (pastDays.length < 3) return defaultThreshold;
    var sum = 0;
    for (var i = 1; i < pastDays.length; i++) {
      sum += pastDays[i].difference(pastDays[i - 1]).inDays;
    }
    final avg = (sum / (pastDays.length - 1)).round();
    return avg.clamp(7, 90);
  }

  /// Khoá tuần (thứ 2 đầu tuần, yyyymmdd): tối đa 1 nhắc mỗi nhóm mỗi tuần.
  static String weekKey(DateTime d) {
    final m = DateTime(d.year, d.month, d.day - (d.weekday - 1));
    return '${m.year}${m.month.toString().padLeft(2, '0')}${m.day.toString().padLeft(2, '0')}';
  }
}
