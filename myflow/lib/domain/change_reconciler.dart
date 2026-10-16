import 'models.dart';
import 'text_normalize.dart';
import 'vn_datetime_parser.dart';

enum ChangeAction { cancel, move, extra }

class ChangeNotice {
  const ChangeNotice({required this.action, required this.text, this.date, this.newStart, this.newEnd, this.newLocation});
  final ChangeAction action;
  final String text;
  final DateTime? date; // ngày của buổi bị ảnh hưởng (với học bù: ngày học bù)
  final DateTime? newStart;
  final DateTime? newEnd;
  final String? newLocation;
}

class ReconcileResult {
  const ReconcileResult(this.match, this.score, this.accepted);
  final Occurrence? match;
  final double score;
  final bool accepted;
}

/// Đối chiếu thông báo nghỉ / dời / học bù với buổi đã có (mục 17D).
/// sim = 0.6·độ phủ tên môn + 0.3·cùng ngày + 0.1·trùng giờ; nhận nếu ≥ theta.
/// Ghi chú: độ phủ tên môn (token tên môn có trong thông báo) là biến thể của Jaccard,
/// hợp hơn vì thông báo dài hơn tên môn nhiều.
class ChangeReconciler {
  ChangeReconciler({this.theta = 0.6});
  final double theta;

  static final RegExp _room = RegExp(r'(?:phong|p\.)\s*:?\s*([a-z]{0,3}\d{0,2}\s*[-.]?\s*\d{2,4})');
  static final RegExp _extra = RegExp(r'hoc bu|day bu');
  static final RegExp _move = RegExp(r'doi phong|chuyen phong|doi sang|chuyen sang|doi gio|doi lich|doi ca');
  static final RegExp _cancel = RegExp(r'nghi hoc|nghi day|tam nghi|huy buoi|huy lop|tam hoan|\bnghi\b');

  ChangeNotice? parseNotice(String text, DateTime anchor, VnDateTimeParser parser) {
    final n = norm(text);
    ChangeAction? action;
    if (_extra.hasMatch(n)) {
      action = ChangeAction.extra;
    } else if (_move.hasMatch(n)) {
      action = ChangeAction.move;
    } else if (_cancel.hasMatch(n)) {
      action = ChangeAction.cancel;
    }
    if (action == null) return null;
    final when = parser.parse(text, anchor);
    final rm = _room.firstMatch(n);
    final room = rm?.group(1)?.toUpperCase().replaceAll(' ', '');
    final s = when.start;
    return ChangeNotice(
      action: action,
      text: text,
      date: (when.hasDate && s != null) ? DateTime(s.year, s.month, s.day) : null,
      newStart: (action != ChangeAction.cancel && when.hasTime) ? s : null,
      newEnd: (action != ChangeAction.cancel && when.hasTime) ? when.end : null,
      newLocation: room,
    );
  }

  ReconcileResult reconcile(ChangeNotice notice, List<Occurrence> candidates) {
    final ranked = rank(notice, candidates);
    if (ranked.isEmpty) return const ReconcileResult(null, 0, false);
    final best = ranked.first;
    final score = _score(notice, best);
    return ReconcileResult(best, score, score >= theta);
  }

  /// Ba buổi gần khớp nhất để người dùng chọn khi tự động đối chiếu chưa đủ tin cậy.
  List<Occurrence> rank(ChangeNotice notice, List<Occurrence> candidates, {int limit = 3}) {
    final sorted = [...candidates]..sort((a, b) => _score(notice, b).compareTo(_score(notice, a)));
    return sorted.take(limit).toList();
  }

  double _score(ChangeNotice notice, Occurrence o) {
    final nt = tokens(notice.text).toSet();
    final tt = tokens(o.event.title).where((x) => x.length > 1).toSet();
    final cover = coverage(tt, nt);
    final d = notice.date;
    final sameDate = (d != null && d.year == o.start.year && d.month == o.start.month && d.day == o.start.day) ? 1.0 : 0.0;
    final ns = notice.newStart;
    final overlap = (ns != null && notice.action != ChangeAction.extra && _sameClock(ns, o.start)) ? 1.0 : 0.0;
    return 0.6 * cover + 0.3 * sameDate + 0.1 * overlap;
  }

  /// Tạo ngoại lệ tương ứng để lưu (chưa có id, nguồn).
  EventException toException(ChangeNotice n, Occurrence o, {required String id, String? sourceId}) {
    final day = DateTime(o.start.year, o.start.month, o.start.day);
    final dur = o.end.difference(o.start);
    if (n.action == ChangeAction.cancel) {
      return EventException(id: id, eventId: o.event.id, originalDate: day, action: 'cancel', sourceId: sourceId);
    }
    if (n.action == ChangeAction.move) {
      DateTime ns = o.start;
      DateTime ne = o.end;
      final t = n.newStart;
      if (t != null) {
        ns = DateTime(day.year, day.month, day.day, t.hour, t.minute);
        final te = n.newEnd;
        ne = te != null ? DateTime(day.year, day.month, day.day, te.hour, te.minute) : ns.add(dur);
      }
      return EventException(
        id: id, eventId: o.event.id, originalDate: day, action: 'move',
        newStart: ns, newEnd: ne, newLocation: n.newLocation, sourceId: sourceId,
      );
    }
    final ns = n.newStart ?? n.date ?? o.start;
    return EventException(
      id: id, eventId: o.event.id, originalDate: day, action: 'extra',
      newStart: ns, newEnd: n.newEnd ?? ns.add(dur), newLocation: n.newLocation, sourceId: sourceId,
    );
  }

  static bool _sameClock(DateTime a, DateTime b) => a.hour == b.hour && a.minute == b.minute;
}
