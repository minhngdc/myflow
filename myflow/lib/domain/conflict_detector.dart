import 'models.dart';

class Conflict {
  const Conflict(this.a, this.b, this.reason);
  final Occurrence a;
  final Occurrence b;
  final String reason; // overlap | meeting
}

/// Hai buổi sát nhau: [minutes] phút giữa lúc [a] kết thúc và [b] bắt đầu.
class Gap {
  const Gap(this.a, this.b, this.minutes);
  final Occurrence a;
  final Occurrence b;
  final int minutes;
}

/// Báo trùng giữa các nguồn (D2): thi đè ca làm, hẹn đè giờ học. Chỉ cảnh báo, không tự xoá gì.
/// Hạn nộp là một mốc, không chiếm giờ nên không tính trùng.
class ConflictDetector {
  List<Conflict> find(List<Occurrence> occ) {
    final s = occ.where((o) => o.event.blocksTime).toList()..sort((a, b) => a.start.compareTo(b.start));
    final out = <Conflict>[];
    for (var i = 0; i < s.length; i++) {
      for (var j = i + 1; j < s.length && s[j].start.isBefore(s[i].end); j++) {
        out.add(Conflict(s[i], s[j], 'overlap'));
      }
    }
    return out;
  }

  /// Khoảng đệm (V14 mục 7): hai buổi liên tiếp cách nhau không âm nhưng ít hơn [minutes] phút. Chỉ nói khoảng
  /// cách, không khẳng định kịp hay không vì app không biết quãng đường. [minutes] = 0 là tắt.
  static List<Gap> gaps(List<Occurrence> occ, int minutes) {
    if (minutes <= 0) return const [];
    final s = occ.where((o) => o.event.blocksTime && !o.event.allDay).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final out = <Gap>[];
    for (var i = 0; i + 1 < s.length; i++) {
      final a = s[i], b = s[i + 1];
      if (a.start.year != b.start.year || a.start.month != b.start.month || a.start.day != b.start.day) continue;
      final g = b.start.difference(a.end).inMinutes;
      if (g >= 0 && g < minutes) out.add(Gap(a, b, g));
    }
    return out;
  }

  /// H6: buổi hẹn nhóm đã chốt bị lịch mới của mình đè lên (ca mới, học bù…).
  /// Trả về cặp (buổi hẹn, mục đè).
  static List<Conflict> meetingClashes(List<Occurrence> occ) {
    final meetings = occ.where((o) => o.event.kind == EventKind.meeting && o.event.teamId != null).toList();
    final out = <Conflict>[];
    for (final m in meetings) {
      for (final o in occ) {
        if (identical(o, m) || o.event.id == m.event.id || !o.event.blocksTime) continue;
        if (o.start.isBefore(m.end) && m.start.isBefore(o.end)) out.add(Conflict(m, o, 'meeting'));
      }
    }
    return out;
  }
}
