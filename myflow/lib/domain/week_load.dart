import 'models.dart';

/// Tải một ngày: phút bận trong khung thức / số phút thức.
class DayLoad {
  const DayLoad(this.day, this.busyMin, this.awakeMin);
  final DateTime day;
  final int busyMin;
  final int awakeMin;

  double get load => awakeMin == 0 ? 0 : busyMin / awakeMin;
  int get freeMin => awakeMin - busyMin;
}

/// Tuần nhẹ hay nặng (N5, mục 10K).
/// load_d = giờ bận trong khung thức / giờ thức; tuần nặng khi có từ [heavyDays] ngày load_d > [threshold].
class WeekLoad {
  WeekLoad(this.days, {this.threshold = 0.6, this.heavyDays = 3});

  final List<DayLoad> days;
  final double threshold;
  final int heavyDays;

  static const int wakeStartMin = 7 * 60;
  static const int wakeEndMin = 22 * 60;

  /// [busy] là các khoảng bận (đã bỏ hạn nộp), [monday] là đầu tuần.
  factory WeekLoad.of(List<TimeRange> busy, DateTime monday,
      {int wakeStart = wakeStartMin, int wakeEnd = wakeEndMin, double threshold = 0.6, int heavyDays = 3}) {
    final out = <DayLoad>[];
    for (var i = 0; i < 7; i++) {
      final day = DateTime(monday.year, monday.month, monday.day + i);
      final from = day.add(Duration(minutes: wakeStart));
      final to = day.add(Duration(minutes: wakeEnd));
      final parts = <List<DateTime>>[];
      for (final r in busy) {
        if (!r.start.isBefore(to) || !r.end.isAfter(from)) continue;
        parts.add([r.start.isBefore(from) ? from : r.start, r.end.isAfter(to) ? to : r.end]);
      }
      parts.sort((a, b) => a[0].compareTo(b[0]));
      var total = 0;
      DateTime? curS;
      DateTime? curE;
      for (final p in parts) {
        if (curE == null || p[0].isAfter(curE)) {
          if (curS != null) total += curE!.difference(curS).inMinutes;
          curS = p[0];
          curE = p[1];
        } else if (p[1].isAfter(curE)) {
          curE = p[1];
        }
      }
      if (curS != null) total += curE!.difference(curS).inMinutes;
      out.add(DayLoad(day, total, wakeEnd - wakeStart));
    }
    return WeekLoad(out, threshold: threshold, heavyDays: heavyDays);
  }

  List<DayLoad> get packed => days.where((d) => d.load > threshold).toList();
  bool get heavy => packed.length >= heavyDays;
  double get average => days.isEmpty ? 0 : days.fold<double>(0, (s, d) => s + d.load) / days.length;

  /// "nhẹ" | "vừa" | "nặng".
  String get level => heavy ? 'nặng' : (average < 0.3 && packed.isEmpty ? 'nhẹ' : 'vừa');

  /// Ngày rảnh nhất từ [from] trở đi (gợi ý khung đầu tiên cho Hỏi giờ). Hoà thì lấy ngày sớm hơn.
  DayLoad lightest({DateTime? from}) {
    final pool = from == null
        ? days
        : days.where((d) => !d.day.isBefore(DateTime(from.year, from.month, from.day))).toList();
    final list = pool.isEmpty ? days : pool;
    var best = list.first;
    for (final d in list) {
      if (d.load < best.load) best = d;
    }
    return best;
  }

  DayLoad get heaviest {
    var best = days.first;
    for (final d in days) {
      if (d.load > best.load) best = d;
    }
    return best;
  }
}
