import 'models.dart';
import 'text_normalize.dart';
import 'vn_datetime_parser.dart';

enum ChangeAction { cancel, move, extra }

class ChangeNotice {
  const ChangeNotice({
    required this.action,
    required this.text,
    this.date,
    this.newStart,
    this.newEnd,
    this.newLocation,
    this.context,
    this.newDate,
  });
  final ChangeAction action;
  final String text;

  /// Cả tin nhắn chứa câu này; dùng để tìm tên môn khi câu không nhắc lại tên.
  final String? context;
  final DateTime? date; // ngày của buổi bị ảnh hưởng (với học bù: ngày học bù)
  final DateTime? newStart;
  final DateTime? newEnd;
  final String? newLocation;

  /// Dời sang ngày khác ("chuyển từ Thứ Ba 27/10 sang Thứ Năm 29/10"): ngày mới, giờ giữ nguyên nếu tin không nói.
  final DateTime? newDate;
}

/// Thành phần điểm khớp, để hiện bảng "Khớp với buổi nào?".
class MatchScore {
  const MatchScore(this.occurrence, this.cover, this.sameDate, this.overlap);
  final Occurrence occurrence;
  final double cover;
  final double sameDate;
  final double overlap;
  double get total => 0.6 * cover + 0.3 * sameDate + 0.1 * overlap;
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
  static final RegExp _move =
      RegExp(r'doi phong|chuyen phong|doi sang|chuyen sang|chuyen tu|doi tu|doi ngay|doi gio|doi lich|doi ca|lui sang');
  static final RegExp _fromTo = RegExp(r'\btu\b(.+?)\bsang\b(.+)');
  static final RegExp _cancel = RegExp(r'nghi hoc|nghi day|tam nghi|huy buoi|huy lop|tam hoan|\bnghi\b');

  static final RegExp _sentence = RegExp(r'(?<!\bp)\.(?=\s)|[;!\n]+');

  /// Một tin có thể chứa nhiều thay đổi ("dời phòng hôm nay. Tuần sau nghỉ, học bù CN").
  /// Mỗi câu thành một thông báo; câu vừa nghỉ vừa học bù được tách làm hai.
  List<ChangeNotice> parseNotices(String text, DateTime anchor, VnDateTimeParser parser) {
    final parts = <String>[];
    for (final sentence in text.split(_sentence)) {
      final t = sentence.trim();
      if (t.isEmpty) continue;
      final low = stripDiacritics(t.toLowerCase());
      final bu = RegExp(r'hoc bu|day bu').firstMatch(low);
      final before = bu == null ? '' : low.substring(0, bu.start);
      if (bu != null && low.length == t.length && _cancel.hasMatch(before) && bu.start > 0) {
        parts.add(t.substring(0, bu.start));
        parts.add(t.substring(bu.start));
      } else {
        parts.add(t);
      }
    }
    final out = <ChangeNotice>[];
    for (final part in parts) {
      final n = parseNotice(part, anchor, parser, context: text);
      if (n != null) out.add(n);
    }
    if (out.isEmpty) {
      final whole = parseNotice(text, anchor, parser);
      if (whole != null) out.add(whole);
    }
    return out;
  }

  ChangeNotice? parseNotice(String text, DateTime anchor, VnDateTimeParser parser, {String? context}) {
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
    DateTime? date = (when.hasDate && s != null) ? DateTime(s.year, s.month, s.day) : null;
    DateTime? newDate;
    final ft = action == ChangeAction.move ? _fromTo.firstMatch(n) : null;
    if (ft != null) {
      final a = parser.parse(ft.group(1)!, anchor);
      final b = parser.parse(ft.group(2)!, anchor);
      if (a.hasDate && b.hasDate && a.start != null && b.start != null) {
        date = DateTime(a.start!.year, a.start!.month, a.start!.day);
        newDate = DateTime(b.start!.year, b.start!.month, b.start!.day);
      }
    }
    return ChangeNotice(
      action: action,
      text: text,
      newDate: newDate,
      date: date,
      newStart: (action != ChangeAction.cancel && when.hasTime) ? s : null,
      newEnd: (action != ChangeAction.cancel && when.hasTime) ? when.end : null,
      newLocation: room,
      context: context,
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

  double _score(ChangeNotice notice, Occurrence o) => scoreParts(notice, o).total;

  MatchScore scoreParts(ChangeNotice notice, Occurrence o) {
    final own = tokens(notice.text).toSet();
    final tt = tokens(o.event.title).where((x) => x.length > 1).toSet();
    var cover = coverage(tt, own);
    final ctx = notice.context;
    if (cover == 0 && ctx != null) cover = coverage(tt, tokens(ctx).toSet()) * 0.9;
    final d = notice.date;
    final sameDate =
        (d != null && d.year == o.start.year && d.month == o.start.month && d.day == o.start.day) ? 1.0 : 0.0;
    final ns = notice.newStart;
    final overlap = (ns != null && notice.action != ChangeAction.extra && _sameClock(ns, o.start)) ? 1.0 : 0.0;
    return MatchScore(o, cover, sameDate, overlap);
  }

  /// Bảng điểm của các buổi ứng viên, cao nhất trước.
  List<MatchScore> table(ChangeNotice notice, List<Occurrence> candidates, {int limit = 3}) {
    final all = candidates.map((o) => scoreParts(notice, o)).toList()..sort((a, b) => b.total.compareTo(a.total));
    return all.take(limit).toList();
  }

  /// Tạo ngoại lệ tương ứng để lưu (chưa có id, nguồn).
  EventException toException(ChangeNotice n, Occurrence o, {required String id, String? sourceId}) {
    final day = DateTime(o.start.year, o.start.month, o.start.day);
    final dur = o.end.difference(o.start);
    if (n.action == ChangeAction.cancel) {
      return EventException(id: id, eventId: o.event.id, originalDate: day, action: 'cancel', sourceId: sourceId);
    }
    if (n.action == ChangeAction.move) {
      final to = n.newDate ?? day;
      DateTime ns = DateTime(to.year, to.month, to.day, o.start.hour, o.start.minute);
      DateTime ne = ns.add(dur);
      final t = n.newStart;
      if (t != null && n.newDate == null) {
        ns = DateTime(to.year, to.month, to.day, t.hour, t.minute);
        final te = n.newEnd;
        ne = te != null ? DateTime(to.year, to.month, to.day, te.hour, te.minute) : ns.add(dur);
      }
      return EventException(
        id: id,
        eventId: o.event.id,
        originalDate: day,
        action: 'move',
        newStart: ns,
        newEnd: ne,
        newLocation: n.newLocation,
        sourceId: sourceId,
      );
    }
    final ns = n.newStart ?? n.date ?? o.start;
    return EventException(
      id: id,
      eventId: o.event.id,
      originalDate: day,
      action: 'extra',
      newStart: ns,
      newEnd: n.newEnd ?? ns.add(dur),
      newLocation: n.newLocation,
      sourceId: sourceId,
    );
  }

  static bool _sameClock(DateTime a, DateTime b) => a.hour == b.hour && a.minute == b.minute;
}
