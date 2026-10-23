import 'doc_understanding.dart';
import 'models.dart';
import 'period_table.dart';
import 'text_normalize.dart';

class ClassSlot {
  const ClassSlot({
    required this.weekday,
    required this.title,
    this.room,
    required this.startMin,
    required this.endMin,
    required this.confidence,
    this.bbox,
    this.ask,
    this.periods,
  });

  final int weekday; // 1 = thứ 2 … 7 = chủ nhật
  final String title;
  final String? room;
  final int startMin;
  final int endMin;
  final double confidence;
  final List<double>? bbox;

  /// Câu hỏi lại trên thẻ duyệt (ô thiếu tiết, tiết đoán theo vị trí hàng).
  final String? ask;

  /// "1–3" nếu đọc được tiết.
  final String? periods;
}

/// Đọc thời khoá biểu từ các dòng OCR có toạ độ (mục 10C).
/// Bố cục hỗ trợ: lưới (cột là thứ) kiểu cổng sinh viên, kiểu Sáng/Chiều/Tối, kiểu bảng tính có ô gộp theo tiết
/// (tiết suy từ vị trí hàng), và danh sách (mỗi hàng một môn). Bảng giờ tiết in trong ảnh được ưu tiên hơn bảng
/// người dùng nhập.
class TimetableParser {
  TimetableParser({PeriodTable? periods}) : periods = periods ?? PeriodTable.defaults();
  final PeriodTable periods;

  static final RegExp _header = RegExp(r'^(?:thu\s*([2-7])|(chu nhat|cn))\b');
  static final RegExp _weekdayAny = RegExp(r'(?:thu\s*([2-7])|(chu nhat))\b');
  static final RegExp _period =
      RegExp(r'(?:tiet\s*:?\s*|(?<![a-z0-9])t)(\d{1,2})\s*(?:-|–|den|->)\s*(\d{1,2})(?![0-9])');
  static final RegExp _timeRange = RegExp(r'(\d{1,2})\s*[:hg]\s*(\d{2})\s*(?:-|–|den)\s*(\d{1,2})\s*[:hg]\s*(\d{2})');
  static final RegExp _session = RegExp(r'^(sang|chieu|toi)$');
  static final RegExp _letters = RegExp(r'[a-z]');
  static final RegExp _legendGroup = RegExp(
      r'tiet\s*(\d{1,2})(?:\s*[-–]\s*(\d{1,2}))?\s*:\s*(\d{1,2})[:h](\d{2})\s*[-–]\s*(\d{1,2})[:h](\d{2})');

  /// Bảng giờ tiết in trong ảnh ("Tiết 1–3: 07:10–09:30 · Tiết 4–6: 09:45–12:00", "Tiết 1: 07:00–07:50 · …").
  /// Trả về bảng của người dùng đã ghi đè bằng các mốc đọc được; null nếu ảnh không có.
  static PeriodTable? legendPeriods(String text, PeriodTable base) {
    final n = norm(text);
    final ms = _legendGroup.allMatches(n).toList();
    if (ms.isEmpty) return null;
    final list = [for (final p in base.periods) [...p]];
    for (final m in ms) {
      final a = int.parse(m.group(1)!);
      final b = int.tryParse(m.group(2) ?? '') ?? a;
      final s = int.parse(m.group(3)!) * 60 + int.parse(m.group(4)!);
      final e = int.parse(m.group(5)!) * 60 + int.parse(m.group(6)!);
      if (a < 1 || b < a || b > 20 || e <= s) continue;
      while (list.length < b) {
        list.add([list.last[1] + 10, list.last[1] + 60]);
      }
      list[a - 1][0] = s;
      list[b - 1][1] = e;
      if (a == b) list[a - 1] = [s, e];
    }
    return PeriodTable(list);
  }

  List<ClassSlot> parse(List<OcrBlock> blocks) {
    if (blocks.isEmpty) return const [];
    final grid = _parseGrid(blocks);
    if (grid.isNotEmpty) return grid;
    return _parseRows(blocks);
  }

  List<ClassSlot> _parseGrid(List<OcrBlock> blocks) {
    final headers = <int, OcrBlock>{};
    for (final b in blocks) {
      final m = _header.firstMatch(norm(b.text));
      if (m == null || b.text.trim().length > 12) continue;
      final wd = m.group(1) != null ? int.parse(m.group(1)!) - 1 : 7;
      headers.putIfAbsent(wd, () => b);
    }
    if (headers.length < 3) return const [];

    final headerBottom = headers.values.map((b) => b.bottom).reduce((a, b) => a > b ? a : b);
    final cols = headers.entries.toList()..sort((a, b) => a.value.cx.compareTo(b.value.cx));
    final gaps = <double>[];
    for (var i = 1; i < cols.length; i++) {
      gaps.add(cols[i].value.cx - cols[i - 1].value.cx);
    }
    final colWidth = _median(gaps);
    final headerSet = headers.values.toSet();
    final firstColLeft = cols.first.value.cx - colWidth / 2;

    // Bảng giờ tiết in trong ảnh và cột tiết bên trái (bảng tính: "1 | 07:00-07:50").
    final legend = legendPeriods(blocks.map((b) => b.text).join('\n'), periods) ?? periods;
    final rowHeads = _periodRows(blocks, firstColLeft, headerBottom);
    final table = rowHeads.isEmpty ? legend : _tableFromRows(rowHeads, legend);
    final sessions = <String, (double, double)>{};
    for (final b in blocks) {
      final m = _session.firstMatch(norm(b.text));
      if (m != null && b.right < firstColLeft + colWidth * 0.2) sessions[m.group(1)!] = (b.top, b.bottom);
    }

    // Đáy lưới: dòng chú thích dài đầu tiên dưới tiêu đề; mọi thứ bên dưới (thanh điều hướng của app) bỏ qua.
    var gridBottom = double.infinity;
    for (final b in blocks) {
      if (b.top > headerBottom && b.right - b.left > colWidth * 1.6 && b.top < gridBottom) gridBottom = b.top;
    }
    final byCol = <int, List<OcrBlock>>{};
    for (final b in blocks) {
      if (headerSet.contains(b) || b.top < headerBottom - 2 || b.top >= gridBottom) continue;
      // Dòng chú thích kéo dài nhiều cột ("Bảng giờ tiết: …") không phải ô môn.
      if (b.right - b.left > colWidth * 1.6) continue;
      if (RegExp(r'(bang gio tiet|gio hoc cac tiet|ghi chu)').hasMatch(norm(b.text))) continue;
      var bestWd = -1;
      var bestDist = double.infinity;
      for (final c in cols) {
        final d = (b.cx - c.value.cx).abs();
        if (d < bestDist) {
          bestDist = d;
          bestWd = c.key;
        }
      }
      if (bestWd < 0 || bestDist > colWidth * 0.6) continue; // ví dụ cột số tiết bên trái
      byCol.putIfAbsent(bestWd, () => <OcrBlock>[]).add(b);
    }

    final medianH = _median(blocks.map((b) => b.height).toList());
    final out = <ClassSlot>[];
    byCol.forEach((wd, list) {
      list.sort((a, b) => a.top.compareTo(b.top));
      var cell = <OcrBlock>[];
      void flush() {
        if (cell.isEmpty) return;
        for (final part in _splitStacked(cell)) {
          final slot = _cellToSlot(wd, part, headers.length, table, rowHeads, sessions);
          if (slot != null) out.add(slot);
        }
        cell = <OcrBlock>[];
      }

      for (final b in list) {
        if (cell.isNotEmpty && b.top - cell.last.bottom > medianH * 0.8) flush();
        cell.add(b);
      }
      flush();
    });
    out.sort((a, b) => a.weekday != b.weekday ? a.weekday.compareTo(b.weekday) : a.startMin.compareTo(b.startMin));
    return out;
  }

  /// Hai môn xếp dọc sát nhau trong một ô ("Kinh tế lượng / B1-305 / T7–9" rồi "Kỹ năng thuyết trình / …"):
  /// tách sau dòng tiết nếu dòng kế là tên môn.
  List<List<OcrBlock>> _splitStacked(List<OcrBlock> cell) {
    final out = <List<OcrBlock>>[];
    var cur = <OcrBlock>[];
    for (var i = 0; i < cell.length; i++) {
      cur.add(cell[i]);
      final n = norm(cell[i].text);
      final marker = _period.hasMatch(n) || _timeRange.hasMatch(n);
      if (marker && i + 1 < cell.length && _isTitle(norm(cell[i + 1].text))) {
        out.add(cur);
        cur = <OcrBlock>[];
      }
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  bool _isTitle(String n) =>
      !_period.hasMatch(n) &&
      !_timeRange.hasMatch(n) &&
      DocUnderstanding.roomOf(n) == null &&
      _letters.allMatches(n).length >= 3;

  /// Cột tiết bên trái của bảng tính: số tiết và khung giờ cùng hàng → tâm dọc của từng tiết.
  List<(int, double, int, int)> _periodRows(List<OcrBlock> blocks, double left, double headerBottom) {
    final out = <(int, double, int, int)>[];
    final times = blocks.where((b) => b.right <= left + 4 && b.top >= headerBottom - 2).toList();
    for (final t in times) {
      final m = _timeRange.firstMatch(norm(t.text));
      if (m == null) continue;
      int? num;
      for (final b in times) {
        if (identical(b, t)) continue;
        final v = int.tryParse(b.text.trim());
        if (v != null && v >= 1 && v <= 20 && (b.cy - t.cy).abs() < t.height * 0.6) num = v;
      }
      final inline = RegExp(r'^\s*(\d{1,2})\s+\d{1,2}[:h]').firstMatch(t.text);
      num ??= inline == null ? null : int.parse(inline.group(1)!);
      if (num == null) continue;
      final s = int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
      final e = int.parse(m.group(3)!) * 60 + int.parse(m.group(4)!);
      if (e > s) out.add((num, t.cy, s, e));
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  PeriodTable _tableFromRows(List<(int, double, int, int)> rows, PeriodTable base) {
    final list = [for (final p in base.periods) [...p]];
    for (final (n, _, s, e) in rows) {
      while (list.length < n) {
        list.add([list.last[1] + 10, list.last[1] + 60]);
      }
      list[n - 1] = [s, e];
    }
    return PeriodTable(list);
  }

  ClassSlot? _cellToSlot(int wd, List<OcrBlock> cell, int headerCount, PeriodTable table,
      List<(int, double, int, int)> rowHeads, Map<String, (double, double)> sessions) {
    final joined = norm(cell.map((b) => b.text).join(' '));
    final title = _titleOf(cell);
    if (title == null) return null;
    final room = _roomOf(cell);
    var conf = 0.55;
    if (room != null) conf += 0.15;
    conf += headerCount >= 5 ? 0.15 : 0.05;
    conf += 0.1;
    String? ask;
    String? periodLabel;
    List<int>? range;
    final p = _period.firstMatch(joined);
    if (p != null) {
      final a = int.parse(p.group(1)!);
      final b = int.parse(p.group(2)!);
      final s = table.startOf(a);
      final e = table.endOf(b);
      if (s != null && e != null && e > s) {
        range = [s, e];
        periodLabel = '$a–$b';
      }
    }
    if (range == null) {
      final t = _timeRange.firstMatch(joined);
      if (t != null) {
        final s = int.parse(t.group(1)!) * 60 + int.parse(t.group(2)!);
        final e = int.parse(t.group(3)!) * 60 + int.parse(t.group(4)!);
        if (e > s) range = [s, e];
      }
    }
    // Bảng tính ô gộp: ô chỉ có tên và phòng, tiết suy từ vị trí so với cột tiết bên trái.
    if (range == null && rowHeads.length >= 3) {
      final cy = cell.map((b) => b.cy).reduce((a, b) => a + b) / cell.length;
      final span = _spanFromRows(cy, rowHeads);
      if (span != null) {
        final s = table.startOf(span.$1);
        final e = table.endOf(span.$2);
        if (s != null && e != null && e > s) {
          range = [s, e];
          periodLabel = '${span.$1}–${span.$2}';
          conf -= 0.12;
          ask = 'Ô gộp không ghi tiết; app đoán tiết $periodLabel theo vị trí hàng. Kiểm lại trước khi nhận.';
        }
      }
    }
    // Lưới Sáng/Chiều/Tối mà ô không ghi tiết: tạm lấy đầu buổi, độ tin cậy thấp để vào hộp duyệt.
    if (range == null && sessions.isNotEmpty) {
      final cy = cell.map((b) => b.cy).reduce((a, b) => a + b) / cell.length;
      String? ses;
      var best = double.infinity;
      sessions.forEach((k, v) {
        final mid = (v.$1 + v.$2) / 2;
        final d = (mid - cy).abs();
        if (d < best) {
          best = d;
          ses = k;
        }
      });
      final from = switch (ses) { 'sang' => 7 * 60, 'chieu' => 12 * 60, _ => 17 * 60 + 30 };
      for (var i = 0; i < table.periods.length; i++) {
        if (table.periods[i][0] >= from) {
          final last = (i + 2).clamp(0, table.periods.length - 1);
          range = [table.periods[i][0], table.periods[last][1]];
          break;
        }
      }
      conf = 0.45;
      final label = switch (ses) { 'sang' => 'Sáng', 'chieu' => 'Chiều', _ => 'Tối' };
      ask = 'Ô ghi buổi $label nhưng không ghi tiết. Vuốt lên để chọn tiết.';
    }
    if (range == null) return null;
    return ClassSlot(
      weekday: wd,
      title: title,
      room: room,
      startMin: range[0],
      endMin: range[1],
      confidence: conf > 0.95 ? 0.95 : conf,
      bbox: _bbox(cell),
      ask: ask,
      periods: periodLabel,
    );
  }

  /// Tâm dọc của ô gộp → khoảng tiết: nằm đúng một hàng thì ô 3 tiết quanh hàng đó, nằm giữa hai hàng thì 2 tiết.
  static (int, int)? _spanFromRows(double cy, List<(int, double, int, int)> rows) {
    if (rows.length < 2 || cy < rows.first.$2 - 4 || cy > rows.last.$2 + 4) return null;
    final first = rows.first.$1;
    final last = rows.last.$1;
    for (var i = 0; i + 1 < rows.length; i++) {
      final (n0, y0, _, _) = rows[i];
      final (n1, y1, _, _) = rows[i + 1];
      if (cy < y0 - 4 || cy > y1 + 4 || y1 <= y0) continue;
      final f = ((cy - y0) / (y1 - y0)).clamp(0.0, 1.0);
      var (a, b) = f < 0.25 ? (n0 - 1, n0 + 1) : (f > 0.75 ? (n1 - 1, n1 + 1) : (n0, n1));
      if (a < first) {
        b += first - a;
        a = first;
      }
      if (b > last) {
        a -= b - last;
        b = last;
      }
      return (a, b);
    }
    return null;
  }

  List<ClassSlot> _parseRows(List<OcrBlock> blocks) {
    final medianH = _median(blocks.map((b) => b.height).toList());
    final sorted = [...blocks]..sort((a, b) => a.cy.compareTo(b.cy));
    final rows = <List<OcrBlock>>[];
    for (final b in sorted) {
      if (rows.isNotEmpty && (b.cy - rows.last.first.cy).abs() < medianH * 0.6) {
        rows.last.add(b);
      } else {
        rows.add([b]);
      }
    }
    final table = legendPeriods(blocks.map((b) => b.text).join('\n'), periods) ?? periods;
    final out = <ClassSlot>[];
    for (final row in rows) {
      row.sort((a, b) => a.left.compareTo(b.left));
      final joined = norm(row.map((b) => b.text).join(' '));
      final wm = _weekdayAny.firstMatch(joined);
      if (wm == null) continue;
      final wd = wm.group(1) != null ? int.parse(wm.group(1)!) - 1 : 7;
      final range = _timeOf(joined, table);
      if (range == null) continue;
      final title = _titleOf(row, skipWeekday: true);
      out.add(ClassSlot(
        weekday: wd,
        title: title ?? 'Môn học',
        room: _roomOf(row),
        startMin: range[0],
        endMin: range[1],
        confidence: title == null ? 0.5 : 0.7,
        bbox: _bbox(row),
      ));
    }
    return out;
  }

  /// Tên môn: nối các dòng chữ liền nhau trước dòng phòng/tiết ("Quản trị" + "học", "Triết học" + "Mác–" + "Lênin").
  String? _titleOf(List<OcrBlock> cell, {bool skipWeekday = false}) {
    final parts = <String>[];
    for (final b in cell) {
      final n = norm(b.text);
      final isMeta = _period.hasMatch(n) || _timeRange.hasMatch(n) || DocUnderstanding.roomOf(b.text) != null;
      if (skipWeekday && _weekdayAny.hasMatch(n)) continue;
      if (isMeta) {
        if (parts.isNotEmpty) break;
        continue;
      }
      if (_letters.allMatches(n).isEmpty && !RegExp(r'^\d$').hasMatch(n)) continue;
      parts.add(b.text.trim());
    }
    if (parts.isEmpty) return null;
    final t = parts
        .join(' ')
        .replaceAllMapped(RegExp(r'\s*([–-])\s+'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return _letters.allMatches(norm(t)).length >= 3 ? t : null;
  }

  List<int>? _timeOf(String n, PeriodTable table) {
    final p = _period.firstMatch(n);
    if (p != null) {
      final s = table.startOf(int.parse(p.group(1)!));
      final e = table.endOf(int.parse(p.group(2)!));
      if (s != null && e != null && e > s) return [s, e];
    }
    final t = _timeRange.firstMatch(n);
    if (t != null) {
      final s = int.parse(t.group(1)!) * 60 + int.parse(t.group(2)!);
      final e = int.parse(t.group(3)!) * 60 + int.parse(t.group(4)!);
      if (e > s) return [s, e];
    }
    return null;
  }

  static String? _roomOf(List<OcrBlock> cell) {
    for (final b in cell) {
      final r = DocUnderstanding.roomOf(b.text);
      if (r != null) return r;
    }
    return null;
  }

  static List<double> _bbox(List<OcrBlock> cell) {
    var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
    for (final x in cell) {
      if (x.left < l) l = x.left;
      if (x.top < t) t = x.top;
      if (x.right > r) r = x.right;
      if (x.bottom > b) b = x.bottom;
    }
    return [l, t, r, b];
  }

  static double _median(List<double> xs) {
    if (xs.isEmpty) return 0;
    final s = [...xs]..sort();
    return s[s.length ~/ 2];
  }
}
