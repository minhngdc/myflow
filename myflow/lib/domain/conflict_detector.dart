import 'models.dart';

class Conflict {
  const Conflict(this.a, this.b, this.reason);
  final Occurrence a;
  final Occurrence b;
  final String reason; // overlap | meeting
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
