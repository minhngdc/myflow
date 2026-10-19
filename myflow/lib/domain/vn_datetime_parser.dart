import 'period_table.dart';
import 'text_normalize.dart';

class ParsedWhen {
  const ParsedWhen({this.start, this.end, this.hasDate = false, this.hasTime = false, this.confidence = 0});
  final DateTime? start;
  final DateTime? end;
  final bool hasDate;
  final bool hasTime;
  final double confidence;

  bool get found => start != null;
}

/// Phân tích ngày giờ tiếng Việt (mục 17B).
/// Mốc tính là [anchor]: lúc ảnh được chụp hoặc tin được chia sẻ, không phải lúc app xử lý.
class VnDateTimeParser {
  VnDateTimeParser({PeriodTable? periods}) : periods = periods ?? PeriodTable.defaults();
  final PeriodTable periods;

  static final RegExp _period = RegExp(r'tiet\s*:?\s*(\d{1,2})\s*(?:-|–|den|->|toi)\s*(\d{1,2})');
  static final RegExp _time =
      RegExp(r'(?<![\d/.\-])(\d{1,2})\s*(?:gio|h|g|:)\s*(\d{2})?(?![\d/])(?:\s*(sang|trua|chieu|toi|dem))?');
  static final RegExp _ngayThang = RegExp(r'ngay\s+(\d{1,2})\s+thang\s+(\d{1,2})(?:\s+nam\s+(\d{4}))?');
  static final RegExp _absDate = RegExp(r'(?<!\d)(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?(?!\d)');
  static final RegExp _weekday = RegExp(
      r'(?:thu\s*(2|3|4|5|6|7|hai|bay|ba|tu|nam|sau)\b|t\s*([2-7])\b|(chu nhat|\bcn\b))(?:\s*(tuan nay|tuan sau|tuan toi|nay))?');
  // "đổi sang phòng", "chuyển sang thứ 6": "sang" là động từ, không phải buổi sáng.
  static final RegExp _partOfDay = RegExp(r'(?<!(?:doi|chuyen|lui|day|qua|doi lich)\s)\b(sang|trua|chieu|toi)\b');
  static final RegExp _relative = RegExp(r'(hôm nay|ngày mai|ngày mốt|\bmai\b|\bmốt\b)');

  ParsedWhen parse(String text, DateTime anchor) {
    var t = norm(text);
    // Giữ dấu cho "mai", "mốt" (bỏ dấu thì "một" thành "mot", lẫn với "mốt").
    final lower = text.toLowerCase();
    int? sMin;
    int? eMin;

    final pm = _period.firstMatch(t);
    if (pm != null) {
      sMin = periods.startOf(int.parse(pm.group(1)!));
      eMin = periods.endOf(int.parse(pm.group(2)!));
      t = _mask(t, pm);
    }
    if (sMin == null) {
      final times = _time.allMatches(t).toList();
      final mins = <int>[];
      for (final m in times) {
        final v = _toMinutes(m);
        if (v != null) mins.add(v);
      }
      if (mins.isNotEmpty) {
        sMin = mins[0];
        if (mins.length > 1 && mins[1] > mins[0]) eMin = mins[1];
      }
      for (final m in times) {
        t = _mask(t, m);
      }
      final part = _partOfDay.firstMatch(t)?.group(1);
      if (sMin == null && part != null) {
        sMin = switch (part) { 'sang' => 8 * 60, 'trua' => 12 * 60, 'chieu' => 14 * 60, _ => 19 * 60 };
      }
    }

    DateTime? date;
    var absolute = false;
    final dm = _ngayThang.firstMatch(t) ?? _absDate.firstMatch(t);
    if (dm != null) {
      date = _buildDate(dm, anchor);
      absolute = date != null;
    }
    date ??= _relativeDay(lower, anchor);
    date ??= _weekdayDate(t, anchor);

    final hasDate = date != null;
    final hasTime = sMin != null;
    if (!hasDate && !hasTime) return const ParsedWhen();

    final base = date ?? DateTime(anchor.year, anchor.month, anchor.day);
    final startMin = sMin ?? 0;
    final start = DateTime(base.year, base.month, base.day, startMin ~/ 60, startMin % 60);
    final end = eMin == null ? null : DateTime(base.year, base.month, base.day, eMin ~/ 60, eMin % 60);
    var conf = hasDate && hasTime ? 0.85 : (hasDate ? 0.65 : 0.45);
    if (absolute) conf += 0.1;
    return ParsedWhen(
        start: start, end: end, hasDate: hasDate, hasTime: hasTime, confidence: conf > 0.95 ? 0.95 : conf);
  }

  DateTime? _buildDate(RegExpMatch m, DateTime anchor) {
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final yRaw = m.group(3);
    var y = yRaw == null ? anchor.year : int.parse(yRaw);
    if (y < 100) y += 2000;
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    var date = DateTime(y, mo, d);
    if (date.month != mo) return null;
    // "5/1" chụp vào tháng 10 là tháng 1 năm sau
    if (yRaw == null && date.isBefore(anchor.subtract(const Duration(days: 180)))) {
      date = DateTime(y + 1, mo, d);
    }
    return date;
  }

  DateTime? _relativeDay(String lower, DateTime anchor) {
    final today = DateTime(anchor.year, anchor.month, anchor.day);
    if (norm(lower).contains('toi nay')) return today;
    final m = _relative.firstMatch(lower);
    if (m == null) return null;
    final w = m.group(1)!;
    if (w == 'hôm nay') return today;
    if (w.contains('mốt')) return DateTime(today.year, today.month, today.day + 2);
    return DateTime(today.year, today.month, today.day + 1);
  }

  DateTime? _weekdayDate(String t, DateTime anchor) {
    final m = _weekday.firstMatch(t);
    if (m == null) return null;
    final g1 = m.group(1) ?? m.group(2);
    final wd = g1 != null ? _weekdayIndex(g1) : 7;
    if (wd == null) return null;
    final mod = m.group(4);
    final today = DateTime(anchor.year, anchor.month, anchor.day);
    final nextWeek = mod != null && (mod.contains('sau') || mod.contains('toi'));
    var date = DateTime(today.year, today.month, today.day - (today.weekday - 1) + wd - 1 + (nextWeek ? 7 : 0));
    if (mod == null && date.isBefore(today)) {
      date = DateTime(date.year, date.month, date.day + 7);
    }
    return date;
  }

  static int? _weekdayIndex(String g) {
    const map = {
      '2': 1,
      'hai': 1,
      '3': 2,
      'ba': 2,
      '4': 3,
      'tu': 3,
      '5': 4,
      'nam': 4,
      '6': 5,
      'sau': 5,
      '7': 6,
      'bay': 6,
    };
    return map[g];
  }

  static int? _toMinutes(RegExpMatch m) {
    var h = int.parse(m.group(1)!);
    final mm = m.group(2) == null ? 0 : int.parse(m.group(2)!);
    final suffix = m.group(3);
    if ((suffix == 'chieu' || suffix == 'toi' || suffix == 'dem') && h < 12) h += 12;
    if (h > 23 || mm > 59) return null;
    return h * 60 + mm;
  }

  static String _mask(String s, Match m) => s.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
}
