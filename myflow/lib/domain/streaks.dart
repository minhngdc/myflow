import 'models.dart';

/// Trạng thái một kỳ (tuần hoặc tháng) của streak.
enum PeriodMark {
  /// Kỳ đạt.
  achieved,

  /// Kỳ đã qua mà không đạt.
  missed,

  /// Người dùng tự đánh dấu kỳ nghỉ (đi xa, ốm): không tính, không làm đứt chuỗi.
  paused,

  /// Kỳ hiện tại chưa xong và chưa đạt: chưa tính.
  open,
}

class StreakResult {
  const StreakResult({
    required this.current,
    required this.best,
    required this.freezes,
    required this.brokeLast,
    required this.savedByFreezeLast,
    required this.currentDone,
  });

  /// Số kỳ đạt liên tiếp tới giờ.
  final int current;

  /// Kỷ lục, luôn được giữ.
  final int best;

  /// Số lần nghỉ miễn đứt đang có (tối đa 1).
  final int freezes;

  /// Kỳ đã khép gần nhất làm đứt chuỗi (để avatar động viên).
  final bool brokeLast;

  /// Kỳ đã khép gần nhất được giữ nhờ lần nghỉ miễn đứt.
  final bool savedByFreezeLast;

  /// Kỳ hiện tại đã đạt.
  final bool currentDone;
}

/// Streak (N2, mục 10M). Chỉ có hai streak do app tự tính; người dùng không tự tạo.
/// streak = số kỳ đạt liên tiếp, best = max(best, streak). Mỗi [earnEvery] kỳ đạt được thêm
/// 1 lần nghỉ miễn đứt, giữ tối đa [maxFreezes]. Kỳ trượt dùng lần nghỉ nếu có, không thì chuỗi về 0.
class Streak {
  static StreakResult compute(List<PeriodMark> marks, {int storedBest = 0, int earnEvery = 4, int maxFreezes = 1}) {
    var current = 0;
    var best = storedBest;
    var freezes = 0;
    var sinceEarn = 0;
    var brokeLast = false;
    var savedLast = false;
    var currentDone = false;
    for (var i = 0; i < marks.length; i++) {
      final m = marks[i];
      final isLast = i == marks.length - 1;
      switch (m) {
        case PeriodMark.achieved:
          current++;
          sinceEarn++;
          if (sinceEarn >= earnEvery) {
            sinceEarn = 0;
            if (freezes < maxFreezes) freezes++;
          }
          if (current > best) best = current;
          brokeLast = false;
          savedLast = false;
          if (isLast) currentDone = true;
        case PeriodMark.missed:
          if (freezes > 0) {
            freezes--;
            savedLast = true;
            brokeLast = false;
          } else {
            brokeLast = current > 0;
            savedLast = false;
            current = 0;
            sinceEarn = 0;
          }
        case PeriodMark.paused:
        case PeriodMark.open:
          break;
      }
    }
    return StreakResult(
      current: current,
      best: best,
      freezes: freezes,
      brokeLast: brokeLast,
      savedByFreezeLast: savedLast,
      currentDone: currentDone,
    );
  }

  /// Khoá ngày "yyyymmdd".
  static String dayKey(DateTime d) => '${d.year}${_two(d.month)}${_two(d.day)}';

  /// Khoá tháng "yyyymm".
  static String monthKey(DateTime d) => '${d.year}${_two(d.month)}';

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Hộp duyệt sạch: một ngày đạt khi người dùng mở app và không còn mục chờ duyệt quá 24 giờ.
  static bool inboxCleanNow(List<Extraction> pending, DateTime now) =>
      pending.every((x) => now.difference(x.createdAt) < const Duration(hours: 24));

  /// Các tuần của streak Hộp duyệt sạch, từ tuần chứa [since] tới tuần hiện tại.
  /// Tuần đạt khi có ít nhất [minDays] ngày đạt; tuần hiện tại chưa đủ thì là [PeriodMark.open].
  static List<PeriodMark> inboxWeeks({
    required Set<String> cleanDays,
    required Set<String> pausedWeeks,
    required DateTime since,
    required DateTime now,
    int minDays = 5,
  }) {
    final out = <PeriodMark>[];
    var monday = _monday(since);
    final thisMonday = _monday(now);
    while (!monday.isAfter(thisMonday)) {
      final key = dayKey(monday);
      var n = 0;
      for (var i = 0; i < 7; i++) {
        if (cleanDays.contains(dayKey(DateTime(monday.year, monday.month, monday.day + i)))) n++;
      }
      final isCurrent = monday == thisMonday;
      if (pausedWeeks.contains(key)) {
        out.add(PeriodMark.paused);
      } else if (n >= minDays) {
        out.add(PeriodMark.achieved);
      } else {
        out.add(isCurrent ? PeriodMark.open : PeriodMark.missed);
      }
      monday = DateTime(monday.year, monday.month, monday.day + 7);
    }
    return out;
  }

  /// Số ngày đạt trong tuần chứa [now].
  static int cleanDaysThisWeek(Set<String> cleanDays, DateTime now) {
    final m = _monday(now);
    var n = 0;
    for (var i = 0; i < 7; i++) {
      if (cleanDays.contains(dayKey(DateTime(m.year, m.month, m.day + i)))) n++;
    }
    return n;
  }

  /// Hội gặp đều: tháng đạt khi nhóm có ít nhất 1 buổi hẹn đã chốt và đã qua trong tháng.
  /// [meetings] là thời điểm kết thúc các buổi hẹn của nhóm.
  static List<PeriodMark> meetMonths({
    required List<DateTime> meetings,
    required Set<String> pausedMonths,
    required DateTime since,
    required DateTime now,
  }) {
    final met = {
      for (final m in meetings)
        if (m.isBefore(now)) monthKey(m)
    };
    final out = <PeriodMark>[];
    var month = DateTime(since.year, since.month);
    final thisMonth = DateTime(now.year, now.month);
    while (!month.isAfter(thisMonth)) {
      final key = monthKey(month);
      if (pausedMonths.contains(key)) {
        out.add(PeriodMark.paused);
      } else if (met.contains(key)) {
        out.add(PeriodMark.achieved);
      } else {
        out.add(month == thisMonth ? PeriodMark.open : PeriodMark.missed);
      }
      month = DateTime(month.year, month.month + 1);
    }
    return out;
  }

  static DateTime _monday(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));
}
