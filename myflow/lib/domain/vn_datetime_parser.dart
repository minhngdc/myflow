import 'period_table.dart';
import 'text_normalize.dart';

/// Loại của một đoạn chữ được nhận ra (để tô màu khi gõ hoặc nói, V3/V6).
enum SpanKind { date, time, place }

/// Một đoạn trong chữ gốc [start, end) được hiểu là ngày, giờ hoặc nơi.
class TextSpanHit {
  const TextSpanHit(this.start, this.end, this.kind);
  final int start;
  final int end;
  final SpanKind kind;

  bool overlaps(TextSpanHit o) => start < o.end && o.start < end;
}

class ParsedWhen {
  const ParsedWhen({
    this.start,
    this.end,
    this.hasDate = false,
    this.hasTime = false,
    this.confidence = 0,
    this.spans = const [],
    this.approximate = false,
  });
  final DateTime? start;
  final DateTime? end;
  final bool hasDate;
  final bool hasTime;
  final double confidence;

  /// Vị trí các cụm ngày và giờ trong chữ gốc.
  final List<TextSpanHit> spans;

  /// Giờ chỉ là mốc gần đúng ("đến sau 7h30", chỉ ghi "buổi sáng"): thẻ duyệt hỏi lại giờ.
  final bool approximate;

  bool get found => start != null;
}

/// Phân tích ngày giờ tiếng Việt (mục 10B).
/// Mốc tính là [anchor]: lúc ảnh được chụp hoặc tin được chia sẻ, không phải lúc app xử lý.
/// Chạy trên chữ thường đã bỏ dấu nhưng giữ nguyên độ dài, nên vị trí khớp dùng lại được để tô chữ gốc.
class VnDateTimeParser {
  VnDateTimeParser({PeriodTable? periods}) : periods = periods ?? PeriodTable.defaults();
  final PeriodTable periods;

  // "tiết 1-3", "tiết 4 – 6", "T7–9" (cổng sinh viên viết tắt tiết).
  static final RegExp _period = RegExp(r'(?:tiet\s*:?\s*|(?<![a-z0-9])t)(\d{1,2})\s*(?:-|–|den|->|toi)\s*(\d{1,2})(?!\d)');
  static final RegExp _time = RegExp(
      r'(?<![\d/.\-])(\d{1,2})\s*(?:gio|h|g|:)\s*(\d{2}|ruoi)?(?:\s*phut)?(?![\d/])(?:\s*kem\s*(\d{1,2}))?(?:\s*(sang|trua|chieu|toi|dem))?');
  static final RegExp _ngayThang = RegExp(r'ngay\s+(\d{1,2})\s+thang\s+(\d{1,2})(?:\s+nam\s+(\d{4}))?');
  static final RegExp _absDate = RegExp(r'(?<![\d.])(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?(?![\d/])');
  static final RegExp _weekday = RegExp(
      r'(?:thu\s*(2|3|4|5|6|7|hai|bay|ba|tu|nam|sau)(?![a-z0-9])|(?<![a-z0-9])t\s*([2-7])(?![a-z0-9–\-])|(chu nhat|(?<![a-z0-9])cn(?![a-z0-9])))(?:\s*,?\s*(tuan nay|tuan sau|tuan toi|nay))?');
  // "đổi sang phòng", "chuyển sang thứ 6": "sang" là động từ, không phải buổi sáng.
  static final RegExp _partOfDay =
      RegExp(r'(?<!(?:doi|chuyen|lui|day|qua|doi lich)\s)(?<![a-z])(sang|trua|chieu|toi)(?![a-z])');
  // Ngày âm lịch trên thiệp ("Nhằm ngày 07 tháng 10 năm Bính Ngọ") không phải ngày diễn ra.
  static final RegExp _lunar = RegExp(r'(?<![a-z])(?:nham|tuc|am lich|al)\s*(?:ngay\s*)?\d{1,2}\s*(?:thang|/)\s*\d{1,2}(?:\s*nam\s*[a-z ]+)?');
  static final RegExp _approx = RegExp(r'(?:den sau|sau|tu khoang|khoang)\s*$');

  static const Map<String, int> _hourWords = {
    'mot': 1, 'hai': 2, 'ba': 3, 'bon': 4, 'nam': 5, 'sau': 6, 'bay': 7, 'tam': 8, 'chin': 9, 'muoi': 10,
    'muoi mot': 11, 'muoi hai': 12,
  };
  static final RegExp _hourWord =
      RegExp(r'(?<![a-z])(muoi mot|muoi hai|mot|hai|ba|bon|nam|sau|bay|tam|chin|muoi)(\s+gio)(?![a-z])');

  /// Chữ thường, bỏ dấu, giữ nguyên độ dài (để vị trí khớp trỏ đúng chữ gốc).
  static String flat(String s) {
    final lower = s.toLowerCase();
    final sb = StringBuffer();
    for (final ch in lower.split('')) {
      sb.write(stripDiacritics(ch).length == 1 ? stripDiacritics(ch) : ch);
    }
    return sb.toString();
  }

  ParsedWhen parse(String text, DateTime anchor) {
    var t = flat(text);
    // Giọng nói đôi khi ra chữ: "bảy giờ tối" → "7 giờ tối" (giữ độ dài bằng cách đệm khoảng trắng).
    t = t.replaceAllMapped(_hourWord, (m) {
      final n = '${_hourWords[m.group(1)]}';
      return n.padRight(m.group(1)!.length) + m.group(2)!;
    });
    final spans = <TextSpanHit>[];
    for (final m in _lunar.allMatches(t)) {
      t = _mask(t, m);
    }
    final t0 = t;
    int? sMin;
    int? eMin;
    var approximate = false;

    final pm = _period.firstMatch(t);
    if (pm != null) {
      sMin = periods.startOf(int.parse(pm.group(1)!));
      eMin = periods.endOf(int.parse(pm.group(2)!));
      if (sMin != null) spans.add(TextSpanHit(pm.start, pm.end, SpanKind.time));
      t = _mask(t, pm);
    }
    if (sMin == null) {
      final times = _time.allMatches(t).toList();
      final mins = <int>[];
      for (final m in times) {
        final v = _toMinutes(m);
        if (v == null) continue;
        if (mins.isEmpty && _approx.hasMatch(t.substring(0, m.start))) approximate = true;
        mins.add(v);
        spans.add(TextSpanHit(m.start, m.end, SpanKind.time));
      }
      if (mins.isNotEmpty) {
        sMin = mins[0];
        if (mins.length > 1 && mins[1] > mins[0]) eMin = mins[1];
      }
      for (final m in times) {
        t = _mask(t, m);
      }
      final part = _partOfDay.firstMatch(t);
      if (part != null && sMin == null) {
        sMin = switch (part.group(1)) { 'sang' => 8 * 60, 'trua' => 12 * 60, 'chieu' => 14 * 60, _ => 19 * 60 };
        approximate = true;
        spans.add(TextSpanHit(part.start, part.end, SpanKind.time));
      }
    }

    DateTime? date;
    var absolute = false;
    for (final dm in _dateMatches(t)) {
      final d = _buildDate(dm, anchor);
      if (d == null) continue;
      date = d;
      absolute = true;
      spans.add(TextSpanHit(dm.start, dm.end, SpanKind.date));
      t = _mask(t, dm);
      break;
    }
    if (date == null) {
      final rel = _relativeDay(text, t0, anchor);
      if (rel != null) {
        date = rel.$1;
        spans.add(TextSpanHit(rel.$2, rel.$3, SpanKind.date));
      }
    }
    final wm = _weekday.firstMatch(t);
    if (wm != null) {
      final wd = _weekdayDate(wm, anchor);
      if (date == null && wd != null) date = wd;
      // "Thứ Bảy 17/10/2026": thứ đi kèm ngày cũng được tô như một cụm ngày.
      if (wd != null || date != null) spans.add(TextSpanHit(wm.start, wm.end, SpanKind.date));
    }

    final hasDate = date != null;
    final hasTime = sMin != null;
    if (!hasDate && !hasTime) return ParsedWhen(spans: spans);

    final base = date ?? DateTime(anchor.year, anchor.month, anchor.day);
    final startMin = sMin ?? 0;
    final start = DateTime(base.year, base.month, base.day, startMin ~/ 60, startMin % 60);
    final end = eMin == null ? null : DateTime(base.year, base.month, base.day, eMin ~/ 60, eMin % 60);
    var conf = hasDate && hasTime ? 0.85 : (hasDate ? 0.65 : 0.45);
    if (absolute) conf += 0.1;
    if (approximate) conf -= 0.15;
    spans.sort((a, b) => a.start.compareTo(b.start));
    return ParsedWhen(
      start: start,
      end: end,
      hasDate: hasDate,
      hasTime: hasTime,
      confidence: conf > 0.95 ? 0.95 : conf,
      spans: spans,
      approximate: approximate,
    );
  }

  /// Các cụm ngày tuyệt đối theo thứ tự xuất hiện ("ngày 14 tháng 11 năm 2026", "17/10", "15.11.2026").
  static List<RegExpMatch> _dateMatches(String t) {
    final all = [..._ngayThang.allMatches(t), ..._absDate.allMatches(t)]..sort((a, b) => a.start.compareTo(b.start));
    return all;
  }

  /// Ngày tuyệt đối đầu tiên trong chữ (dùng cho mốc trong ảnh, ví dụ "Thứ Tư, 14/10/2026").
  DateTime? firstDate(String text, DateTime anchor) {
    final t = flat(text);
    for (final m in _dateMatches(t)) {
      final d = _buildDate(m, anchor);
      if (d != null) return d;
    }
    return null;
  }

  DateTime? _buildDate(RegExpMatch m, DateTime anchor) {
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final yRaw = m.group(3);
    var y = yRaw == null ? anchor.year : int.parse(yRaw);
    if (y < 100) y += 2000;
    if (yRaw != null && yRaw.length == 3) return null;
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    var date = DateTime(y, mo, d);
    if (date.month != mo) return null;
    // "5/1" chụp vào tháng 10 là tháng 1 năm sau
    if (yRaw == null && date.isBefore(anchor.subtract(const Duration(days: 180)))) {
      date = DateTime(y + 1, mo, d);
    }
    return date;
  }

  static final RegExp _relAccent = RegExp(r'(hôm nay|ngày mai|ngày mốt|\bmai\b|\bmốt\b)', caseSensitive: false);
  static final RegExp _relFlat = RegExp(r'(?<![a-z])(hom nay|toi nay|sang nay|chieu nay|trua nay|ngay mai)(?![a-z])');
  static final RegExp _sentenceStart = RegExp(r'(^|[.!?•\n:(]\s*)$');

  /// "mai", "mốt", "hôm nay"… Giữ dấu cho "mai", "mốt" (bỏ dấu thì "một" thành "mot", lẫn với "mốt").
  /// Tin SMS không dấu ("HOM NAY", "ngay mai") vẫn hiểu.
  (DateTime, int, int)? _relativeDay(String original, String t, DateTime anchor) {
    final today = DateTime(anchor.year, anchor.month, anchor.day);
    final f = _relFlat.firstMatch(t);
    final a = _relAccent.allMatches(original).where((m) {
      final w = m.group(1)!;
      if (w.toLowerCase() != 'mai') return true;
      // "Mai" viết hoa giữa câu là tên người hoặc tên riêng ("với Mai", "Thanh Mai", "Xe Hoa Mai").
      if (w == 'Mai' && !_sentenceStart.hasMatch(original.substring(0, m.start))) return false;
      return true;
    }).toList();
    final m = a.isEmpty ? null : a.first;
    if (f != null && (m == null || f.start <= m.start)) {
      final w = f.group(1)!;
      final add = w == 'ngay mai' ? 1 : 0;
      return (DateTime(today.year, today.month, today.day + add), f.start, f.end);
    }
    if (m == null) return null;
    final w = m.group(1)!.toLowerCase();
    if (w == 'hôm nay') return (today, m.start, m.end);
    if (w.contains('mốt')) return (DateTime(today.year, today.month, today.day + 2), m.start, m.end);
    return (DateTime(today.year, today.month, today.day + 1), m.start, m.end);
  }

  DateTime? _weekdayDate(RegExpMatch m, DateTime anchor) {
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
    final rawMin = m.group(2);
    var mm = rawMin == null ? 0 : (rawMin == 'ruoi' ? 30 : int.parse(rawMin));
    final kem = m.group(3);
    final suffix = m.group(4);
    if ((suffix == 'chieu' || suffix == 'toi' || suffix == 'dem') && h < 12) h += 12;
    if (suffix == 'trua' && h < 6) h += 12;
    if (h > 23 || mm > 59) return null;
    var total = h * 60 + mm;
    if (kem != null) total -= int.parse(kem);
    return total < 0 ? null : total;
  }

  static String _mask(String s, Match m) => s.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
}
