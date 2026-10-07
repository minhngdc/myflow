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
  });

  final int weekday; // 1 = thứ 2 … 7 = chủ nhật
  final String title;
  final String? room;
  final int startMin;
  final int endMin;
  final double confidence;
  final List<double>? bbox;
}

/// Đọc thời khoá biểu từ các dòng OCR có toạ độ (mục 17C).
/// Hỗ trợ hai bố cục: lưới (cột là thứ) và danh sách (mỗi hàng một môn).
class TimetableParser {
  TimetableParser({PeriodTable? periods}) : periods = periods ?? PeriodTable.defaults();
  final PeriodTable periods;

  static final RegExp _header = RegExp(r'^(?:thu\s*([2-7])|(chu nhat|cn))\b');
  static final RegExp _weekdayAny = RegExp(r'(?:thu\s*([2-7])|(chu nhat))\b');
  static final RegExp _period = RegExp(r'tiet\s*:?\s*(\d{1,2})\s*(?:-|–|den|->)\s*(\d{1,2})');
  static final RegExp _timeRange =
      RegExp(r'(\d{1,2})\s*[:hg]\s*(\d{2})\s*(?:-|–|den)\s*(\d{1,2})\s*[:hg]\s*(\d{2})');
  static final RegExp _room =
      RegExp(r'(?:phong|p\.)\s*:?\s*([a-z]{0,3}\d{0,2}\s*[-.]?\s*\d{2,4})|\b([a-z]{1,2}\d?\s*-\s*\d{3,4})\b');
  static final RegExp _letters = RegExp(r'[a-z]');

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
      if (m == null) continue;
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

    final byCol = <int, List<OcrBlock>>{};
    for (final b in blocks) {
      if (headerSet.contains(b) || b.top < headerBottom - 2) continue;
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
      for (final b in list) {
        if (cell.isNotEmpty && b.top - cell.last.bottom > medianH * 0.8) {
          final slot = _cellToSlot(wd, cell, headers.length);
          if (slot != null) out.add(slot);
          cell = <OcrBlock>[];
        }
        cell.add(b);
      }
      if (cell.isNotEmpty) {
        final slot = _cellToSlot(wd, cell, headers.length);
        if (slot != null) out.add(slot);
      }
    });
    out.sort((a, b) => a.weekday != b.weekday ? a.weekday.compareTo(b.weekday) : a.startMin.compareTo(b.startMin));
    return out;
  }

  ClassSlot? _cellToSlot(int wd, List<OcrBlock> cell, int headerCount) {
    final joined = norm(cell.map((b) => b.text).join(' '));
    final range = _timeOf(joined);
    if (range == null) return null;
    final room = _roomOf(joined);
    final title = _titleOf(cell, skipWeekday: false);
    var conf = 0.55;
    if (room != null) conf += 0.15;
    conf += headerCount >= 5 ? 0.15 : 0.05;
    if (title != null) conf += 0.1;
    return ClassSlot(
      weekday: wd,
      title: title ?? 'Môn học',
      room: room,
      startMin: range[0],
      endMin: range[1],
      confidence: conf > 0.95 ? 0.95 : conf,
      bbox: _bbox(cell),
    );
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
    final out = <ClassSlot>[];
    for (final row in rows) {
      row.sort((a, b) => a.left.compareTo(b.left));
      final joined = norm(row.map((b) => b.text).join(' '));
      final wm = _weekdayAny.firstMatch(joined);
      if (wm == null) continue;
      final wd = wm.group(1) != null ? int.parse(wm.group(1)!) - 1 : 7;
      final range = _timeOf(joined);
      if (range == null) continue;
      final title = _titleOf(row, skipWeekday: true);
      out.add(ClassSlot(
        weekday: wd,
        title: title ?? 'Môn học',
        room: _roomOf(joined),
        startMin: range[0],
        endMin: range[1],
        confidence: title == null ? 0.5 : 0.7,
        bbox: _bbox(row),
      ));
    }
    return out;
  }

  String? _titleOf(List<OcrBlock> cell, {required bool skipWeekday}) {
    for (final b in cell) {
      final n = norm(b.text);
      if (_period.hasMatch(n) || _timeRange.hasMatch(n) || _room.hasMatch(n)) continue;
      if (skipWeekday && _weekdayAny.hasMatch(n)) continue;
      if (_letters.allMatches(n).length >= 3) return b.text.trim();
    }
    return null;
  }

  List<int>? _timeOf(String n) {
    final p = _period.firstMatch(n);
    if (p != null) {
      final s = periods.startOf(int.parse(p.group(1)!));
      final e = periods.endOf(int.parse(p.group(2)!));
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

  String? _roomOf(String n) {
    final m = _room.firstMatch(n);
    if (m == null) return null;
    final raw = m.group(1) ?? m.group(2);
    return raw?.toUpperCase().replaceAll(' ', '');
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
