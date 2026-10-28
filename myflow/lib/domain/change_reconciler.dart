import 'doc_understanding.dart';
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
    this.otherRooms = const [],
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

  /// Phòng khác được nhắc trong cùng đoạn chat (D2: hai nguồn mâu thuẫn). Còn phòng nào khác phòng mới và
  /// phòng cũ của buổi khớp thì app cảnh báo, không tự ghi đè.
  final List<String> otherRooms;

  ChangeNotice withRooms(List<String> rooms) => ChangeNotice(
        action: action,
        text: text,
        date: date,
        newStart: newStart,
        newEnd: newEnd,
        newLocation: newLocation,
        context: context,
        newDate: newDate,
        otherRooms: rooms,
      );
}

/// Phòng mâu thuẫn với phòng mới của [n] (đã bỏ phòng cũ của buổi khớp).
List<String> contestedRooms(ChangeNotice n, Occurrence? match) {
  final old = (match?.location ?? '').toUpperCase().replaceAll(' ', '');
  return n.otherRooms.where((r) => r != old && r != n.newLocation).toList();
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

/// Đối chiếu thông báo nghỉ / dời / học bù với buổi đã có (mục 10D).
/// sim = 0.6·độ phủ tên môn + 0.3·cùng ngày + 0.1·trùng giờ; nhận nếu ≥ theta và hơn hẳn buổi của môn khác.
/// Ghi chú: độ phủ tên môn (token tên môn có trong thông báo, hiểu cả tên viết tắt) là biến thể của Jaccard,
/// hợp hơn vì thông báo dài hơn tên môn nhiều.
class ChangeReconciler {
  ChangeReconciler({this.theta = 0.6, this.margin = 0.12});
  final double theta;

  /// Chênh tối thiểu giữa buổi tốt nhất và buổi tốt nhất của môn khác.
  final double margin;

  static final RegExp _room =
      RegExp(r'(?:phong|p\.)\s*:?\s*([a-z]{0,3}\d{0,2}\s*[-.]?\s*\d{2,4})');
  static final RegExp _anyRoom =
      RegExp(r'(?<![a-z0-9])([a-z]\d{1,2}\s*-\s*\d{3})(?![0-9])');
  static final RegExp _extra = RegExp(r'hoc bu|day bu');
  static final RegExp _move = RegExp(
      r'doi phong|chuyen phong|doi sang|chuyen sang|chuyen tu|doi tu|doi ngay|doi gio|doi lich|doi ca|lui sang|doi buoi|chuyen ngay|chuyen lich');
  static bool looksLikeChange(String text) => RegExp(
          r'doi phong|doi gio|doi ngay|doi lich|chuyen (?:phong|sang|tu)|doi (?:sang|tu)|lui (?:sang|ngay)|nghi hoc|nghi day|huy (?:buoi|lop)|hoc bu|day bu')
      .hasMatch(norm(text));
  static final RegExp _fromTo = RegExp(r'\btu\b(.+?)\bsang\b(.+)');
  static final RegExp _cancel =
      RegExp(r'nghi hoc|nghi day|tam nghi|huy buoi|huy lop|tam hoan|\bnghi\b');
  static final RegExp _bullet = RegExp(r'^\s*[•●\-–*]');

  static final RegExp _sentence = RegExp(r'(?<!\bp)\.(?=\s)|[;!\n]+');

  /// Một tin có thể chứa nhiều thay đổi ("dời phòng hôm nay. Tuần sau nghỉ, học bù CN").
  /// Mỗi câu thành một thông báo; câu vừa nghỉ vừa học bù được tách làm hai. Ảnh chụp chat được làm sạch trước
  /// (bỏ giờ gửi, câu hỏi, tên nhóm); "mai, mốt" neo theo ngày ngăn cách trong ảnh nếu có.
  List<ChangeNotice> parseNotices(
      String text, DateTime anchor, VnDateTimeParser parser,
      {List<OcrBlock> blocks = const []}) {
    final doc = DocText.from(text, blocks, anchor, parser);
    final segs = doc.segments.where((s) => !s.question).toList();
    final context = segs.map((s) => s.text).join('\n');
    final rooms = <String>{
      for (final m in _anyRoom.allMatches(norm(context)))
        m.group(1)!.toUpperCase().replaceAll(' ', ''),
    };

    final parts = <(String, DateTime)>[];
    for (final seg in segs) {
      for (final sentence in seg.text.split(_sentence)) {
        final t = sentence.trim();
        if (t.isNotEmpty) _splitBu(t, seg.anchor, parts);
      }
    }
    final out = <ChangeNotice>[];
    for (final (part, a) in parts) {
      final n = parseNotice(part, a, parser,
          context: context, implicit: _bullet.hasMatch(part));
      if (n == null) continue;
      // Học bù chưa có ngày ("học bù thì cô sẽ báo sau") chưa làm gì được.
      if (n.action == ChangeAction.extra && n.date == null) continue;
      // Tin nhắc lại cùng thay đổi ("Mọi người nhớ CN 25/10 học bù nha") chỉ tính một lần.
      final dup = out.any((o) =>
          o.action == n.action &&
          o.date == n.date &&
          o.newDate == n.newDate &&
          (o.newLocation == null ||
              n.newLocation == null ||
              o.newLocation == n.newLocation) &&
          (_subject(o.text) == null ||
              _subject(n.text) == null ||
              _subject(o.text) == _subject(n.text)) &&
          (o.newStart == null ||
              n.newStart == null ||
              o.newStart == n.newStart));
      if (dup) continue;
      // Câu không ngày cho cùng hành động đã có ngày ("thứ Hai nghỉ thôi" sau "thứ Hai tuần sau nghỉ").
      if (n.date == null && out.any((o) => o.action == n.action)) continue;
      out.add(n);
    }
    if (out.isEmpty && segs.isEmpty) {
      final whole = parseNotice(text, anchor, parser);
      if (whole != null) out.add(whole);
    }
    // Phòng nhắc tới trong tin mà không thuộc thông báo nào: có thể là nguồn khác nói phòng khác.
    final own = {
      for (final n in out)
        if (n.newLocation != null) n.newLocation!
    };
    return [
      for (final n in out)
        n.action == ChangeAction.move && n.newLocation != null
            ? n.withRooms(rooms.where((r) => !own.contains(r)).toList())
            : n,
    ];
  }

  static String? _subject(String text) =>
      RegExp(r'\bmon\s+(.+?)(?=\s+(?:thu|ngay|doi|chuyen|nghi|hoc bu)|$)')
          .firstMatch(norm(text))
          ?.group(1)
          ?.trim();

  static void _splitBu(
      String t, DateTime anchor, List<(String, DateTime)> parts) {
    final low = stripDiacritics(t.toLowerCase());
    final bu = RegExp(r'hoc bu|day bu').firstMatch(low);
    final before = bu == null ? '' : low.substring(0, bu.start);
    if (bu != null &&
        low.length == t.length &&
        _cancel.hasMatch(before) &&
        bu.start > 0) {
      parts.add((t.substring(0, bu.start), anchor));
      parts.add((t.substring(bu.start), anchor));
    } else {
      parts.add((t, anchor));
    }
  }

  /// [implicit]: dòng gạch đầu dòng trong tin nhắc lịch ("• Mốt (thứ Sáu) PTDL học 7h sáng") có ngày và giờ
  /// mà không có chữ "đổi/dời" thì coi là đổi giờ; nếu buổi đã đúng giờ đó thì bỏ qua ([isNoop]).
  ChangeNotice? parseNotice(
      String text, DateTime anchor, VnDateTimeParser parser,
      {String? context, bool implicit = false}) {
    final n = norm(text);
    ChangeAction? action;
    if (_extra.hasMatch(n)) {
      action = ChangeAction.extra;
    } else if (_move.hasMatch(n)) {
      action = ChangeAction.move;
    } else if (_cancel.hasMatch(n)) {
      action = ChangeAction.cancel;
    }
    final when = parser.parse(text, anchor);
    if (action == null && implicit && when.hasDate && when.hasTime) {
      action = ChangeAction.move;
    }
    if (action == null) return null;
    final destination = action == ChangeAction.move && n.contains(' sang ')
        ? n.split(' sang ').last
        : n;
    final rm = _room.firstMatch(destination) ??
        _anyRoom.firstMatch(destination) ??
        _room.firstMatch(n) ??
        _anyRoom.firstMatch(n);
    final room = rm?.group(1)?.toUpperCase().replaceAll(' ', '');
    final s = when.start;
    DateTime? date =
        (when.hasDate && s != null) ? DateTime(s.year, s.month, s.day) : null;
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

  /// Nhận buổi điểm cao nhất nếu ≥ θ và hơn hẳn buổi tốt nhất của môn khác (chênh ≥ [margin]).
  /// Tin "thứ Hai nghỉ" khi thứ Hai có hai môn thì không tự chọn mà hỏi người dùng (mục 10D).
  ReconcileResult reconcile(ChangeNotice notice, List<Occurrence> candidates) {
    final ranked = rank(notice, candidates, limit: candidates.length);
    if (ranked.isEmpty) return const ReconcileResult(null, 0, false);
    final best = ranked.first;
    final score = _score(notice, best);
    var ok = score >= theta;
    for (final o in ranked.skip(1)) {
      if (o.event.id == best.event.id) continue;
      if (score - _score(notice, o) < margin) ok = false;
      break;
    }
    return ReconcileResult(best, score, ok);
  }

  /// Buổi đã đúng như tin báo (đã áp từ tin trước): không tạo ngoại lệ trùng.
  bool isNoop(ChangeNotice n, Occurrence o) {
    if (n.action != ChangeAction.move || n.newDate != null) return false;
    final s = n.newStart;
    final sameTime =
        s == null || (s.hour == o.start.hour && s.minute == o.start.minute);
    final room = n.newLocation;
    final sameRoom = room == null ||
        room == (o.location ?? '').toUpperCase().replaceAll(' ', '');
    return sameTime && sameRoom;
  }

  /// Ba buổi gần khớp nhất để người dùng chọn khi tự động đối chiếu chưa đủ tin cậy.
  List<Occurrence> rank(ChangeNotice notice, List<Occurrence> candidates,
      {int limit = 3}) {
    final sorted = [...candidates]
      ..sort((a, b) => _score(notice, b).compareTo(_score(notice, a)));
    return sorted.take(limit).toList();
  }

  /// Điểm khớp; hoà thì buổi gần ngày trong tin hơn đứng trước.
  double _score(ChangeNotice notice, Occurrence o) {
    final d = notice.date;
    final days = d == null ? 0 : o.start.difference(d).inHours.abs() ~/ 24;
    return scoreParts(notice, o).total - days * 0.0005;
  }

  /// Độ phủ tên môn, hiểu tên viết tắt: "KTL", "KT lượng" (Kinh tế lượng), "Marketing CB", "Tài chính DN".
  static double titleCover(String title, Set<String> words) {
    final t = tokens(title).toList();
    if (t.isEmpty) return 0;
    var covered = 0;
    var i = 0;
    while (i < t.length) {
      if (words.contains(t[i])) {
        covered++;
        i++;
        continue;
      }
      var hit = false;
      for (var k = t.length - i; k >= 2; k--) {
        final ini = t.sublist(i, i + k).map((w) => w[0]).join();
        if (words.contains(ini)) {
          covered += k;
          i += k;
          hit = true;
          break;
        }
      }
      if (!hit) i++;
    }
    return covered / t.length;
  }

  MatchScore scoreParts(ChangeNotice notice, Occurrence o) {
    final own = tokens(notice.text).toSet();
    var cover = titleCover(o.event.title, own);
    final ctx = notice.context;
    if (cover == 0 && ctx != null) {
      cover = titleCover(o.event.title, tokens(ctx).toSet()) * 0.9;
    }
    final d = notice.date;
    var sameDate = (d != null &&
            d.year == o.start.year &&
            d.month == o.start.month &&
            d.day == o.start.day)
        ? 1.0
        : 0.0;
    // Học bù là một buổi mới: buổi gốc chỉ cần nằm trong ±7 ngày.
    if (notice.action == ChangeAction.extra &&
        d != null &&
        o.start.difference(d).inDays.abs() <= 7) {
      sameDate = 1.0;
    }
    final ns = notice.newStart;
    final overlap = (ns != null &&
            notice.action != ChangeAction.extra &&
            _sameClock(ns, o.start))
        ? 1.0
        : 0.0;
    return MatchScore(o, cover, sameDate, overlap);
  }

  /// Bảng điểm của các buổi ứng viên, cao nhất trước.
  List<MatchScore> table(ChangeNotice notice, List<Occurrence> candidates,
      {int limit = 3}) {
    final all = candidates.map((o) => scoreParts(notice, o)).toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    return all.take(limit).toList();
  }

  /// Tạo ngoại lệ tương ứng để lưu (chưa có id, nguồn).
  EventException toException(ChangeNotice n, Occurrence o,
      {required String id, String? sourceId}) {
    final day = DateTime(o.start.year, o.start.month, o.start.day);
    final dur = o.end.difference(o.start);
    if (n.action == ChangeAction.cancel) {
      return EventException(
          id: id,
          eventId: o.event.id,
          originalDate: day,
          action: 'cancel',
          sourceId: sourceId);
    }
    if (n.action == ChangeAction.move) {
      final to = n.newDate ?? day;
      DateTime ns =
          DateTime(to.year, to.month, to.day, o.start.hour, o.start.minute);
      DateTime ne = ns.add(dur);
      final t = n.newStart;
      if (t != null && n.newDate == null) {
        ns = DateTime(to.year, to.month, to.day, t.hour, t.minute);
        final te = n.newEnd;
        ne = te != null
            ? DateTime(to.year, to.month, to.day, te.hour, te.minute)
            : ns.add(dur);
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

  static bool _sameClock(DateTime a, DateTime b) =>
      a.hour == b.hour && a.minute == b.minute;
}
