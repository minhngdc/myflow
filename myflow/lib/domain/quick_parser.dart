import 'models.dart';
import 'text_normalize.dart';
import 'vn_datetime_parser.dart';

enum QuickKind { deadline, exam, klass, meeting, event }

String quickKindLabel(QuickKind k) => switch (k) {
      QuickKind.deadline => 'Hạn nộp',
      QuickKind.exam => 'Lịch thi',
      QuickKind.klass => 'Buổi học',
      QuickKind.meeting => 'Buổi hẹn',
      QuickKind.event => 'Sự kiện',
    };

/// Kết quả đọc một câu gõ hoặc nói nhanh (V3, V6).
class QuickResult {
  const QuickResult({
    required this.kind,
    required this.title,
    this.start,
    this.end,
    this.hasDate = false,
    this.hasTime = false,
    this.location,
    required this.confidence,
    this.spans = const [],
  });

  final QuickKind kind;
  final String title;
  final DateTime? start;
  final DateTime? end;
  final bool hasDate;
  final bool hasTime;
  final String? location;
  final double confidence;

  /// Các phần ngày, giờ, nơi trong câu gốc (để tô màu ngay khi gõ và cho chạm bỏ khi đọc nhầm).
  final List<TextSpanHit> spans;

  /// Hạn nộp: một mốc trên lịch, không chiếm giờ.
  bool get isDeadline => kind == QuickKind.deadline;

  EventKind get eventKind => switch (kind) {
        QuickKind.deadline => EventKind.deadline,
        QuickKind.exam => EventKind.exam,
        QuickKind.klass => EventKind.klass,
        QuickKind.meeting => EventKind.meeting,
        _ => EventKind.event,
      };
}

/// Đọc câu tự nhiên kiểu "thứ 6 này 14h nộp báo cáo Marketing" (mục 10B). Mốc là [anchor].
/// Chữ nhận từ giọng nói (V6) đi đúng đường này.
class QuickParser {
  QuickParser(this.parser);
  final VnDateTimeParser parser;

  static final RegExp _task = RegExp(r'\b(nop|han|deadline|bai tap|bao cao|tieu luan|quiz|essay)\b');
  static final RegExp _exam = RegExp(r'\bthi\b');
  static final RegExp _klass = RegExp(r'\b(hoc bu|hoc|lop)\b');
  static final RegExp _meet = RegExp(r'\b(hop|gap|hen|ca phe|an trua|an toi|di an)\b');
  static final RegExp _where = RegExp(r'(?:^|\s)(?:ở|tại)\s+(.+)$', caseSensitive: false);

  // Cụm ngày giờ cần bỏ khỏi tên (trên chữ thường có dấu).
  static final List<RegExp> _strip = [
    RegExp(r'(thứ|thu)\s*([2-7]|hai|ba|tư|năm|sáu|bảy)(\s*(này|tuần này|tuần sau|tuần tới))?', caseSensitive: false),
    RegExp(r'\bt[2-7]\b', caseSensitive: false),
    RegExp(r'(chủ nhật|\bcn\b)(\s*(này|tuần này|tuần sau|tuần tới))?', caseSensitive: false),
    RegExp(r'tuần (sau|tới|này)', caseSensitive: false),
    RegExp(r'(hôm nay|ngày mai|ngày mốt|\bmai\b|\bmốt\b|tối nay|sáng nay|chiều nay)', caseSensitive: false),
    RegExp(r'(ngày\s*)?\d{1,2}[/\-.]\d{1,2}([/\-.]\d{2,4})?', caseSensitive: false),
    RegExp(r'tiết\s*\d{1,2}\s*[-–]\s*\d{1,2}', caseSensitive: false),
    RegExp(r'(trước|lúc|vào|từ|đến)?\s*\d{1,2}\s*(h|giờ|g|:)\s*(\d{2}|rưỡi)?(\s*(sáng|trưa|chiều|tối))?',
        caseSensitive: false),
    RegExp(r'\b(sáng|trưa|chiều|tối)\b', caseSensitive: false),
  ];

  /// [ignored]: các phần người dùng đã chạm bỏ vì app đọc nhầm (ví dụ "Mai" là tên bạn, không phải ngày mai).
  /// Phần bị bỏ không còn được hiểu là ngày giờ, và được giữ lại trong tên.
  QuickResult parse(String text, DateTime anchor, {List<TextSpanHit> ignored = const []}) {
    // Che phần bị bỏ bằng khoảng trắng (giữ độ dài để vị trí các phần khác không lệch).
    var masked = text;
    for (final s in ignored) {
      if (s.start < 0 || s.end > masked.length || s.start >= s.end) continue;
      masked = masked.replaceRange(s.start, s.end, ' ' * (s.end - s.start));
    }
    final n = norm(text);
    final kind = _task.hasMatch(n)
        ? QuickKind.deadline
        : _exam.hasMatch(n)
            ? QuickKind.exam
            : _klass.hasMatch(n)
                ? QuickKind.klass
                : _meet.hasMatch(n)
                    ? QuickKind.meeting
                    : QuickKind.event;
    final when = parser.parse(masked, anchor);
    final spans = <TextSpanHit>[...when.spans];

    // Phần bị bỏ được giữ nguyên trong tên: thay tạm bằng ký tự đánh dấu để các luật bỏ ngày giờ không chạm vào.
    final valid = [
      for (final s in ignored)
        if (s.start >= 0 && s.end <= text.length && s.start < s.end && s.kind != SpanKind.place) s,
    ]..sort((a, b) => a.start.compareTo(b.start));
    var base = text;
    for (final s in valid) {
      base = base.replaceRange(s.start, s.end, '\u0001' * (s.end - s.start));
    }
    var title = base;
    String? location;
    final wm = _where.firstMatch(masked);
    final placeIgnored = ignored.any((s) => s.kind == SpanKind.place);
    if (wm != null && kind != QuickKind.deadline && !placeIgnored) {
      final g = wm.group(1)!;
      final gStart = wm.end - g.length;
      // Nơi kết thúc trước cụm ngày giờ đứng sau nó ("ở thư viện lúc 7h tối").
      var gEnd = wm.end;
      for (final s in when.spans) {
        if (s.start >= gStart && s.start < gEnd) gEnd = s.start;
      }
      // Bỏ từ nối đứng trước cụm giờ ("ở thư viện lúc 7 giờ").
      final raw = text.substring(gStart, gEnd).replaceFirst(
          RegExp(r'[\s,]+(lúc|vào|từ|trước|khoảng|tầm|ngày)?\s*$', caseSensitive: false), '');
      gEnd = gStart + raw.length;
      var loc = raw;
      for (final r in _strip) {
        loc = loc.replaceAll(r, ' ');
      }
      location = _clean(loc);
      if (location.isNotEmpty) spans.add(TextSpanHit(gStart, gEnd, SpanKind.place));
      title = base.substring(0, wm.start) + base.substring(gEnd);
    }
    // Tên = câu bỏ các phần ngày giờ (phần người dùng đã bỏ thì giữ lại).
    for (final r in _strip) {
      title = title.replaceAll(r, ' ');
    }
    var k = 0;
    title = title.replaceAllMapped(RegExp('\u0001+'),
        (m) => k < valid.length ? text.substring(valid[k].start, valid[k++].end) : '');
    title = _clean(title);
    if (title.isEmpty) title = '(chưa có tên)';
    title = title[0].toUpperCase() + title.substring(1);

    final s = when.start;
    DateTime? start;
    DateTime? end;
    if (s != null) {
      if (kind == QuickKind.deadline) {
        start = when.hasTime ? s : DateTime(s.year, s.month, s.day, 23, 59);
        end = start;
      } else {
        start = s;
        end = when.end ?? s.add(Duration(minutes: kind == QuickKind.exam ? 90 : 60));
      }
    }
    var conf = 0.4 + (when.hasDate ? 0.25 : 0) + (when.hasTime ? 0.2 : 0) + (kind != QuickKind.event ? 0.1 : 0);
    if (when.approximate) conf -= 0.1;
    if (conf > 0.95) conf = 0.95;
    spans.sort((a, b) => a.start.compareTo(b.start));
    return QuickResult(
      kind: kind,
      title: title,
      start: start,
      end: end,
      hasDate: when.hasDate,
      hasTime: when.hasTime,
      location: (location == null || location.isEmpty) ? null : location,
      confidence: conf,
      spans: spans,
    );
  }

  static String _clean(String s) => s
      .replaceAll(RegExp(r'[,.;:]+\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[,.;:\-–]+\s*'), '');
}
