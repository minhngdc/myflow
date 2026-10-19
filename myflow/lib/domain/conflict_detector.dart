import 'models.dart';

class Conflict {
  const Conflict(this.a, this.b, this.reason, {this.needMin});
  final Occurrence a;
  final Occurrence b;
  final String reason; // overlap | travel | meeting
  final int? needMin;
}

/// Báo trùng (B2) và không kịp di chuyển giữa hai cơ sở (B4).
class ConflictDetector {
  ConflictDetector({this.campusByPrefix = const {}, this.travelMin = const {}, this.bufferMin = 10});

  /// Tiền tố mã phòng → mã cơ sở, ví dụ {'B1': 'B', 'N': 'N'} (người dùng nhập trong Cài đặt).
  final Map<String, String> campusByPrefix;

  /// 'B|N' → số phút di chuyển (người dùng nhập, không gọi API bản đồ).
  final Map<String, int> travelMin;
  final int bufferMin;

  List<Conflict> find(List<Occurrence> occ) {
    final s = [...occ]..sort((a, b) => a.start.compareTo(b.start));
    final out = <Conflict>[];
    for (var i = 0; i < s.length; i++) {
      for (var j = i + 1; j < s.length && s[j].start.isBefore(s[i].end); j++) {
        out.add(Conflict(s[i], s[j], 'overlap'));
      }
      if (i + 1 < s.length) {
        final a = s[i];
        final b = s[i + 1];
        final ca = campusOf(a.location);
        final cb = campusOf(b.location);
        if (ca != null && cb != null && ca != cb && _sameDay(a.end, b.start)) {
          final need = travelMin['$ca|$cb'] ?? travelMin['$cb|$ca'];
          final gap = b.start.difference(a.end).inMinutes;
          if (need != null && gap >= 0 && gap < need + bufferMin) {
            out.add(Conflict(a, b, 'travel', needMin: need));
          }
        }
      }
    }
    return out;
  }

  /// C8: buổi hẹn nhóm đã chốt bị lịch mới của mình đè lên (ca mới, học bù…).
  /// Trả về cặp (buổi hẹn, việc đè).
  static List<Conflict> meetingClashes(List<Occurrence> occ) {
    final meetings = occ.where((o) => o.event.kind == EventKind.meeting && o.event.teamId != null).toList();
    final out = <Conflict>[];
    for (final m in meetings) {
      for (final o in occ) {
        if (identical(o, m) || o.event.id == m.event.id) continue;
        if (o.start.isBefore(m.end) && m.start.isBefore(o.end)) out.add(Conflict(m, o, 'meeting'));
      }
    }
    return out;
  }

  String? campusOf(String? location) {
    if (location == null) return null;
    final u = location.toUpperCase();
    String? best;
    var bestLen = 0;
    campusByPrefix.forEach((prefix, campus) {
      final p = prefix.toUpperCase();
      if (u.startsWith(p) && p.length > bestLen) {
        best = campus;
        bestLen = p.length;
      }
    });
    return best;
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
