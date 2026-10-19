import 'availability_codec.dart';
import 'models.dart';

/// Mục đích buổi hẹn. Mỗi mục đích có khung giờ hợp lý riêng và "giờ đẹp" bên trong khung đó.
enum MeetPurpose { work, study, coffee, meal, hangout }

/// Một khung giờ trong ngày (phút từ 0h) và các đoạn "giờ đẹp" nằm trong nó.
class DayBand {
  const DayBand(this.from, this.to, this.sweet);
  final int from;
  final int to;
  final List<(int, int)> sweet;
}

class MeetPreset {
  const MeetPreset({
    required this.purpose,
    required this.label,
    required this.minutes,
    required this.weekday,
    required this.weekend,
  });

  final MeetPurpose purpose;
  final String label;

  /// Thời lượng mặc định (phút).
  final int minutes;

  /// Khung giờ ngày thường (T2–T6) và cuối tuần (T7, CN). Danh sách rỗng là không gợi ý ngày đó.
  final List<DayBand> weekday;
  final List<DayBand> weekend;

  List<DayBand> bandsFor(DateTime day) => day.weekday >= DateTime.saturday ? weekend : weekday;

  static MeetPreset of(MeetPurpose p) => all.firstWhere((x) => x.purpose == p);

  static const all = <MeetPreset>[
    MeetPreset(
      purpose: MeetPurpose.study,
      label: 'Học nhóm',
      minutes: 90,
      weekday: [
        DayBand(8 * 60, 22 * 60, [(8 * 60 + 30, 11 * 60 + 30), (14 * 60, 17 * 60), (19 * 60, 21 * 60 + 30)])
      ],
      weekend: [
        DayBand(8 * 60, 22 * 60, [(9 * 60, 11 * 60 + 30), (14 * 60, 17 * 60 + 30), (19 * 60, 21 * 60 + 30)])
      ],
    ),
    MeetPreset(
      purpose: MeetPurpose.work,
      label: 'Họp, làm việc',
      minutes: 60,
      weekday: [
        DayBand(8 * 60, 18 * 60, [(9 * 60, 11 * 60 + 30), (14 * 60, 17 * 60)])
      ],
      weekend: [],
    ),
    MeetPreset(
      purpose: MeetPurpose.coffee,
      label: 'Cà phê, gặp gỡ',
      minutes: 60,
      weekday: [
        DayBand(7 * 60 + 30, 21 * 60 + 30, [(9 * 60, 11 * 60), (15 * 60, 18 * 60), (19 * 60, 21 * 60)])
      ],
      weekend: [
        DayBand(8 * 60, 21 * 60 + 30, [(9 * 60, 11 * 60 + 30), (14 * 60, 18 * 60)])
      ],
    ),
    MeetPreset(
      purpose: MeetPurpose.meal,
      label: 'Ăn uống',
      minutes: 90,
      weekday: [
        DayBand(11 * 60, 14 * 60, [(11 * 60 + 30, 13 * 60)]),
        DayBand(17 * 60 + 30, 22 * 60, [(18 * 60 + 30, 20 * 60 + 30)]),
      ],
      weekend: [
        DayBand(11 * 60, 14 * 60, [(11 * 60 + 30, 13 * 60)]),
        DayBand(17 * 60 + 30, 22 * 60 + 30, [(18 * 60 + 30, 21 * 60)]),
      ],
    ),
    MeetPreset(
      purpose: MeetPurpose.hangout,
      label: 'Đi chơi, tụ tập',
      minutes: 120,
      weekday: [
        DayBand(17 * 60 + 30, 23 * 60, [(19 * 60, 22 * 60)])
      ],
      weekend: [
        DayBand(9 * 60, 23 * 60, [(15 * 60, 22 * 60)])
      ],
    ),
  ];
}

/// Một khung giờ được gợi ý.
class SlotSuggestion {
  const SlotSuggestion({
    required this.range,
    required this.free,
    required this.total,
    required this.sweet,
    required this.score,
  });

  final TimeRange range;

  /// Số người chắc chắn rảnh (gồm cả mình) trên tổng số người có lịch để so.
  final int free;
  final int total;

  /// Nằm trọn trong "giờ đẹp" của mục đích đã chọn.
  final bool sweet;
  final double score;

  bool get everyone => free == total;
}

/// Gợi ý giờ hẹn nhóm.
///
/// Lịch lưu đủ 24 giờ, nhưng không phải giờ nào rảnh cũng là giờ hẹn được. Vì vậy:
/// 1. Lọc cứng: khung phải nằm trong khung giờ của mục đích (ví dụ họp chỉ 8h–18h ngày thường),
///    trong giờ nhận hẹn của MỌI người có mã lịch (giao của các khung), không rơi vào giờ nghỉ
///    23h–6h (trừ khi bật "tính cả khuya", khi đó cho tới 24h), mình phải rảnh, và cách hiện tại ít nhất 1 giờ.
/// 2. Chấm điểm: số người rảnh là chính (55%), độ "đẹp" của giờ theo mục đích (30%), có khoảng đệm
///    với lịch liền trước/sau của mình (10%), và không quá xa (5%).
/// 3. Chọn đa dạng: không chồng nhau, tối đa 2 khung mỗi ngày, cách nhau ít nhất 2 giờ.
class MeetSuggester {
  static const int quietStart = 23 * 60;
  static const int lateNightEnd = 24 * 60;

  static List<SlotSuggestion> suggest({
    required MeetPreset preset,
    required DateTime now,
    required List<TimeRange> myBusy,
    List<WeekAvailability> others = const [],
    int? minutes,
    int myWindowStart = WeekAvailability.defaultWindowStart,
    int myWindowEnd = WeekAvailability.defaultWindowEnd,
    bool lateNight = false,
    int days = 7,
    int count = 5,
  }) {
    final len = minutes ?? preset.minutes;
    final total = 1 + others.length;
    // Giao giờ nhận hẹn của mọi người.
    var winStart = myWindowStart;
    var winEnd = myWindowEnd;
    for (final o in others) {
      if (o.windowStart > winStart) winStart = o.windowStart;
      if (o.windowEnd < winEnd) winEnd = o.windowEnd;
    }
    if (lateNight) winEnd = lateNightEnd;

    final earliest = _ceilHalfHour(now.add(const Duration(hours: 1)));
    final today = DateTime(now.year, now.month, now.day);
    final cands = <SlotSuggestion>[];
    for (var d = 0; d < days; d++) {
      final day = DateTime(today.year, today.month, today.day + d);
      for (final band in preset.bandsFor(day)) {
        var from = band.from > winStart ? band.from : winStart;
        var to = band.to < winEnd ? band.to : winEnd;
        // Buổi tối được kéo tới 24h khi bật khuya; không bao giờ quá 24h.
        if (lateNight && band.to >= 21 * 60) to = winEnd;
        if (!lateNight && to > quietStart) to = quietStart;
        if (from < 6 * 60) from = 6 * 60;
        for (var m = from; m + len <= to; m += 30) {
          final start = day.add(Duration(minutes: m));
          if (start.isBefore(earliest)) continue;
          final range = TimeRange(start, start.add(Duration(minutes: len)));
          if (myBusy.any((b) => b.overlaps(range))) continue;
          var free = 1;
          for (final o in others) {
            if (o.freeAt(range) == true) free++;
          }
          final sweet = band.sweet.any((s) => m >= s.$1 && m + len <= s.$2);
          final comfort = sweet ? 1.0 : _comfort(band, m, len);
          final buffer = _buffer(range, myBusy);
          final daysAhead = d;
          final soon = daysAhead <= 3 ? 1.0 : (1 - 0.06 * (daysAhead - 3)).clamp(0.5, 1.0);
          final score = 0.55 * (free / total) + 0.30 * comfort + 0.10 * buffer + 0.05 * soon;
          cands.add(SlotSuggestion(range: range, free: free, total: total, sweet: sweet, score: score));
        }
      }
    }
    cands.sort((a, b) => b.score != a.score ? b.score.compareTo(a.score) : a.range.start.compareTo(b.range.start));
    final picked = <SlotSuggestion>[];
    for (final c in cands) {
      if (picked.length >= count) break;
      final sameDay = picked.where((p) => _sameDay(p.range.start, c.range.start)).toList();
      if (sameDay.length >= 2) continue;
      if (sameDay.any((p) => (p.range.start.difference(c.range.start).inMinutes).abs() < 120)) continue;
      if (picked.any((p) => p.range.overlaps(c.range))) continue;
      picked.add(c);
    }
    picked.sort((a, b) => a.range.start.compareTo(b.range.start));
    return picked;
  }

  /// Ngoài giờ đẹp: 0,6 khi ở giữa khung, giảm dần còn 0,35 sát mép khung.
  static double _comfort(DayBand band, int m, int len) {
    var nearest = 1 << 30;
    for (final s in band.sweet) {
      final dist = m + len <= s.$1 ? s.$1 - (m + len) : (m >= s.$2 ? m - s.$2 : 0);
      if (dist < nearest) nearest = dist;
    }
    final v = 0.6 - nearest / 600;
    return v < 0.35 ? 0.35 : v;
  }

  /// 1 khi cách lịch liền trước và liền sau của mình từ 30 phút; 0,5 khi sát nhau.
  static double _buffer(TimeRange r, List<TimeRange> busy) {
    var gap = 240;
    for (final b in busy) {
      if (!b.end.isAfter(r.start)) {
        final g = r.start.difference(b.end).inMinutes;
        if (g < gap) gap = g;
      } else if (!b.start.isBefore(r.end)) {
        final g = b.start.difference(r.end).inMinutes;
        if (g < gap) gap = g;
      }
    }
    if (gap >= 30) return 1;
    return 0.5 + gap / 60;
  }

  static DateTime _ceilHalfHour(DateTime t) {
    final m = t.minute == 0 || t.minute == 30 ? t.minute : (t.minute < 30 ? 30 : 60);
    return DateTime(t.year, t.month, t.day, t.hour).add(Duration(minutes: m));
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
