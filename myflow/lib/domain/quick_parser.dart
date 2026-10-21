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

/// Kết quả đọc một câu gõ nhanh (A5).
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
  });

  final QuickKind kind;
  final String title;
  final DateTime? start;
  final DateTime? end;
  final bool hasDate;
  final bool hasTime;
  final String? location;
  final double confidence;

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

/// Đọc câu tự nhiên kiểu "thứ 6 này 14h nộp báo cáo Marketing" (mục 17B). Mốc là [anchor].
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
    RegExp(r'(trước|lúc|vào|từ|đến)?\s*\d{1,2}\s*(h|giờ|g|:)\s*(\d{2})?(\s*(sáng|trưa|chiều|tối))?',
        caseSensitive: false),
    RegExp(r'\b(sáng|trưa|chiều|tối)\b', caseSensitive: false),
  ];

  QuickResult parse(String text, DateTime anchor) {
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
    final when = parser.parse(text, anchor);

    var title = text;
    String? location;
    final wm = _where.firstMatch(text);
    if (wm != null && kind != QuickKind.deadline) {
      var loc = wm.group(1)!;
      for (final r in _strip) {
        loc = loc.replaceAll(r, ' ');
      }
      location = _clean(loc);
      title = text.substring(0, wm.start);
    }
    for (final r in _strip) {
      title = title.replaceAll(r, ' ');
    }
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
    if (conf > 0.95) conf = 0.95;
    return QuickResult(
      kind: kind,
      title: title,
      start: start,
      end: end,
      hasDate: when.hasDate,
      hasTime: when.hasTime,
      location: (location == null || location.isEmpty) ? null : location,
      confidence: conf,
    );
  }

  static String _clean(String s) => s
      .replaceAll(RegExp(r'[,.;:]+\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[,.;:\-–]+\s*'), '');
}
