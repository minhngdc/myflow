import 'models.dart';
import 'text_normalize.dart';

/// Bảng mã ca (S/C/T → giờ), người dùng nhập một lần trong Cài đặt (mục 17I).
class ShiftCodeTable {
  const ShiftCodeTable(this.codes, {this.marks = const {}});

  /// Mã ca viết hoa → [phút bắt đầu, phút kết thúc] tính từ 0h. Ca qua đêm có kết thúc nhỏ hơn bắt đầu
  /// ("Đ = 22:00–06:00 (sáng hôm sau)"); ca được tính cho ngày bắt đầu.
  final Map<String, List<int>> codes;

  /// Lịch trực đánh dấu "X": giờ theo thứ (1 = thứ Hai … 7 = Chủ nhật), đọc từ chú thích trong ảnh
  /// ("Ca tối 18:00–21:00 (Thứ 2 đến Thứ 6) · Ca sáng 08:00–11:30 (Thứ 7, Chủ nhật)").
  final Map<int, List<int>> marks;

  /// Bảng mã đọc được trong ảnh thay cho bảng người dùng nhập, mã nào ảnh không có thì giữ của người dùng.
  ShiftCodeTable merge(ShiftCodeTable? fromImage) => fromImage == null
      ? this
      : ShiftCodeTable({...codes, ...fromImage.codes}, marks: fromImage.marks.isEmpty ? marks : fromImage.marks);

  static final RegExp _legendCode = RegExp(
      r'(?<![a-z0-9])(s|c|t|d|đ|ca\s*\d)\s*[=:]\s*(\d{1,2})\s*[:h]\s*(\d{2})?\s*[-–]\s*(\d{1,2})\s*[:h]?\s*(\d{2})?',
      caseSensitive: false);
  static final RegExp _legendNamed = RegExp(
      r'ca\s+(sang|chieu|toi|dem)\s*:?\s*(\d{1,2})\s*[:h]\s*(\d{2})?\s*[-–]\s*(\d{1,2})\s*[:h]?\s*(\d{2})?(?:\s*\(([^)]*)\))?');

  /// Đọc chú thích mã ca trong chữ OCR của ảnh ("Mã ca: S = 07:00–11:00 · C = 13:00–17:00…",
  /// "Ca sáng 7h–11h · Ca chiều 13h–17h", "X = có ca trực / Ca tối 18:00–21:00 (Thứ 2 đến Thứ 6)").
  static ShiftCodeTable? fromLegend(String text) {
    final codes = <String, List<int>>{};
    final lower = text.toLowerCase();
    for (final m in _legendCode.allMatches(lower)) {
      final key = stripDiacritics(m.group(1)!).toUpperCase().replaceAll(' ', '');
      final k = key == 'D' ? 'Đ' : key;
      final s = int.parse(m.group(2)!) * 60 + (int.tryParse(m.group(3) ?? '') ?? 0);
      final e = int.parse(m.group(4)!) * 60 + (int.tryParse(m.group(5) ?? '') ?? 0);
      if (s < 24 * 60 && e <= 24 * 60 && s != e) codes[k] = [s, e];
    }
    final marks = <int, List<int>>{};
    final n = norm(text);
    for (final m in _legendNamed.allMatches(n)) {
      final s = int.parse(m.group(2)!) * 60 + (int.tryParse(m.group(3) ?? '') ?? 0);
      final e = int.parse(m.group(4)!) * 60 + (int.tryParse(m.group(5) ?? '') ?? 0);
      if (s == e) continue;
      final key = switch (m.group(1)) { 'sang' => 'S', 'chieu' => 'C', 'toi' => 'T', _ => 'Đ' };
      codes.putIfAbsent(key, () => [s, e]);
      final days = m.group(6);
      if (days != null) {
        for (final d in _weekdaysIn(days)) {
          marks[d] = [s, e];
        }
      }
    }
    if (codes.isEmpty && marks.isEmpty) return null;
    return ShiftCodeTable(codes, marks: marks);
  }

  /// "Thứ 2 đến Thứ 6" → 1..5; "Thứ 7, Chủ nhật" → 6, 7.
  static List<int> _weekdaysIn(String s) {
    final range = RegExp(r'thu\s*(\d)\s*(?:den|-|–)\s*thu\s*(\d)').firstMatch(s);
    if (range != null) {
      final a = int.parse(range.group(1)!) - 1;
      final b = int.parse(range.group(2)!) - 1;
      return [for (var i = a; i <= b; i++) i];
    }
    return [
      for (final m in RegExp(r'thu\s*(\d)').allMatches(s)) int.parse(m.group(1)!) - 1,
      if (RegExp(r'chu nhat|\bcn\b').hasMatch(s)) 7,
    ];
  }

  static ShiftCodeTable defaults() => const ShiftCodeTable({
        'S': [7 * 60, 11 * 60],
        'C': [13 * 60, 17 * 60],
        'T': [18 * 60, 22 * 60],
      });

  static final RegExp _hm = RegExp(r'^(\d{1,2})[:h](\d{2})?$');

  /// Định dạng "S=07:00-11:00,C=13:00-17:00".
  static ShiftCodeTable decode(String? s) {
    if (s == null || s.trim().isEmpty) return defaults();
    final m = <String, List<int>>{};
    for (final part in s.split(',')) {
      final kv = part.split('=');
      if (kv.length != 2) continue;
      final range = kv[1].split('-');
      if (range.length != 2) continue;
      final a = _min(range[0].trim());
      final b = _min(range[1].trim());
      final k = kv[0].trim().toUpperCase();
      if (k.isNotEmpty && a != null && b != null && b != a) m[k] = [a, b];
    }
    return m.isEmpty ? defaults() : ShiftCodeTable(m);
  }

  static int? _min(String t) {
    final m = _hm.firstMatch(t);
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final mm = int.tryParse(m.group(2) ?? '0') ?? 0;
    if (h > 24 || mm > 59) return null;
    return h * 60 + mm;
  }

  String encode() => codes.entries.map((e) => '${e.key}=${_fmt(e.value[0])}-${_fmt(e.value[1])}').join(',');

  static String _fmt(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  static final RegExp _range = RegExp(r'(\d{1,2})\s*[:h]\s*(\d{2})?\s*[-–]\s*(\d{1,2})\s*[:h]?\s*(\d{2})?');

  /// Ô của bảng ca → giờ; null nếu ô trống hoặc nghỉ. [weekday] dùng cho ô đánh dấu "X" của lịch trực.
  /// Ca qua đêm trả về kết thúc lớn hơn 24 giờ (ví dụ [22:00, 30:00]) để ca tính cho ngày bắt đầu.
  List<int>? lookup(String cell, {int? weekday}) {
    final t = cell.trim();
    if (t.isEmpty) return null;
    if (t.toUpperCase().startsWith('Đ') && t.length <= 2 && codes['Đ'] != null) return _overnight(codes['Đ']!);
    final key = stripDiacritics(t).toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (key.isEmpty || key == 'OFF' || key == 'NGHI') return null;
    if (key == 'X') {
      final m = weekday == null ? null : marks[weekday];
      return m == null ? null : _overnight(m);
    }
    final hit = codes[key] ?? (key == 'D' ? codes['Đ'] : null);
    if (hit != null) return _overnight(hit);
    final r = _range.firstMatch(norm(t));
    if (r != null) {
      final s = int.parse(r.group(1)!) * 60 + (int.tryParse(r.group(2) ?? '0') ?? 0);
      final e = int.parse(r.group(3)!) * 60 + (int.tryParse(r.group(4) ?? '0') ?? 0);
      if (e != s && s < 24 * 60) return _overnight([s, e]);
    }
    return null;
  }

  static List<int> _overnight(List<int> r) => r[1] > r[0] ? r : [r[0], r[1] + 24 * 60];
}

/// Một ca đọc được từ hàng của mình.
class ShiftSlot {
  const ShiftSlot({required this.date, required this.startMin, required this.endMin, required this.code, this.bbox});
  final DateTime date;
  final int startMin;
  final int endMin;
  final String code;
  final List<double>? bbox;

  DateTime get start => DateTime(date.year, date.month, date.day).add(Duration(minutes: startMin));

  /// Ca qua đêm kết thúc sáng hôm sau.
  DateTime get end => DateTime(date.year, date.month, date.day).add(Duration(minutes: endMin));
}

/// Một hàng của bảng ca (tên người + các ô).
class ShiftRow {
  const ShiftRow(this.label, this.cells, this.top, this.bottom);
  final String label;

  /// Chữ từng cột theo thứ tự cột ngày ('' nếu trống).
  final List<String> cells;
  final double top;
  final double bottom;
}

/// Cột ngày ở hàng tiêu đề.
class ShiftColumn {
  const ShiftColumn(this.label, this.cx, this.date);
  final String label;
  final double cx;
  final DateTime date;
}

class _Tok {
  _Tok(this.text, this.cx, this.left, this.right, this.top, this.bottom);
  final String text;
  final double cx;
  final double left;
  final double right;
  final double top;
  final double bottom;
}

/// Đọc bảng ca từ các dòng OCR có toạ độ (mục 17I). Người dùng chạm vào tên mình,
/// app chỉ lấy đúng hàng đó; ca của người khác không được lưu.
class ShiftTableParser {
  ShiftTableParser({ShiftCodeTable? codes}) : codes = codes ?? ShiftCodeTable.defaults();
  final ShiftCodeTable codes;

  static final RegExp _day = RegExp(r'^(?:t|thu)\s*([2-7])$|^(?:cn|chu nhat)$');
  static final RegExp _date = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})$');

  /// Gom các khối thành hàng theo trục dọc.
  List<List<OcrBlock>> rows(List<OcrBlock> blocks) {
    if (blocks.isEmpty) return const [];
    final hs = blocks.map((b) => b.height).toList()..sort();
    final medianH = hs[hs.length ~/ 2];
    final sorted = [...blocks]..sort((a, b) => a.cy.compareTo(b.cy));
    final out = <List<OcrBlock>>[];
    for (final b in sorted) {
      if (out.isNotEmpty && (b.cy - _cy(out.last)).abs() < medianH * 0.6) {
        out.last.add(b);
      } else {
        out.add([b]);
      }
    }
    for (final r in out) {
      r.sort((a, b) => a.left.compareTo(b.left));
    }
    return out;
  }

  static double _cy(List<OcrBlock> row) => row.map((b) => b.cy).reduce((a, b) => a + b) / row.length;

  /// Tách khối gộp nhiều cột ("S S – C") thành từng ô, ước lượng vị trí theo bề rộng.
  List<_Tok> _tokens(List<OcrBlock> row, double colWidth) {
    final out = <_Tok>[];
    for (final b in row) {
      final parts = b.text.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
      final w = b.right - b.left;
      if (parts.length > 1 && colWidth > 0 && w > colWidth * 1.2) {
        final step = w / parts.length;
        for (var i = 0; i < parts.length; i++) {
          final l = b.left + i * step;
          out.add(_Tok(parts[i], l + step / 2, l, l + step, b.top, b.bottom));
        }
      } else {
        out.add(_Tok(b.text.trim(), b.cx, b.left, b.right, b.top, b.bottom));
      }
    }
    return out;
  }

  static final RegExp _dayTok = RegExp(
      r'(?:thu\s*[2-7]|t\s*[2-7]|chu nhat|cn)(?:\s*\(?\s*\d{1,2}\s*[/\-.]\s*\d{1,2}\s*\)?)?|\d{1,2}\s*[/\-.]\s*\d{1,2}');

  /// Các ô thứ/ngày trong một khối; null nếu khối còn chữ khác (ví dụ tên quán).
  List<String>? _dayTokens(String text) {
    final n = norm(text);
    final ms = _dayTok.allMatches(n).toList();
    if (ms.isEmpty) return null;
    final rest = n.replaceAll(_dayTok, ' ').replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (rest.isNotEmpty) return null;
    return ms.map((m) => m.group(0)!).toList();
  }

  /// Tìm hàng tiêu đề (≥ 3 ô là thứ hoặc ngày) và trả về cột ngày.
  (int, List<ShiftColumn>)? header(List<List<OcrBlock>> rs, DateTime anchor) {
    for (var i = 0; i < rs.length; i++) {
      final cols = <ShiftColumn>[];
      for (final b in rs[i]) {
        final toks = _dayTokens(b.text);
        if (toks == null) continue;
        final step = (b.right - b.left) / toks.length;
        for (var k = 0; k < toks.length; k++) {
          final d = _dateOf(toks[k], anchor);
          if (d != null) cols.add(ShiftColumn(toks[k].toUpperCase(), b.left + step * (k + 0.5), d));
        }
      }
      if (cols.length >= 3) {
        cols.sort((a, b) => a.cx.compareTo(b.cx));
        return (i, cols);
      }
    }
    return null;
  }

  DateTime? _dateOf(String tok, DateTime anchor) {
    final t =
        tok.replaceAll(RegExp(r'[()]'), ' ').replaceAllMapped(RegExp(r'\s*([/\-.])\s*'), (m) => m.group(1)!).trim();
    final parts = t.split(RegExp(r'\s+'));
    final dm = _date.firstMatch(parts.last);
    if (dm != null) {
      final d = int.parse(dm.group(1)!);
      final m = int.parse(dm.group(2)!);
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        var date = DateTime(anchor.year, m, d);
        if (date.isBefore(anchor.subtract(const Duration(days: 180)))) date = DateTime(anchor.year + 1, m, d);
        return date;
      }
    }
    final dayPart = (dm != null ? parts.sublist(0, parts.length - 1) : parts).join(' ');
    final w = _day.firstMatch(dayPart);
    if (w == null) return null;
    final weekday = w.group(1) != null ? int.parse(w.group(1)!) - 1 : 7;
    final monday = DateTime(anchor.year, anchor.month, anchor.day - (anchor.weekday - 1));
    return DateTime(monday.year, monday.month, monday.day + weekday - 1);
  }

  /// Chữ ở hàng tiêu đề không phải thứ/ngày, thường là tên chỗ làm ("Quán Mây · CN Q3").
  String? headerLabel(List<OcrBlock> blocks, DateTime anchor) {
    final rs = rows(blocks);
    final h = header(rs, anchor);
    if (h == null) return null;
    final rest = rs[h.$1].where((b) => _dayTokens(b.text) == null).map((b) => b.text.trim()).join(' ').trim();
    return rest.isEmpty ? null : rest;
  }

  /// Các hàng dữ liệu (dưới tiêu đề) để hiện bảng cho người dùng chạm.
  (List<ShiftColumn>, List<ShiftRow>)? table(List<OcrBlock> blocks, DateTime anchor) {
    final rs = rows(blocks);
    final h = header(rs, anchor);
    if (h == null) return null;
    final (hi, cols) = h;
    final colWidth = _colWidth(cols);
    final out = <ShiftRow>[];
    for (var i = hi + 1; i < rs.length; i++) {
      final toks = _tokens(rs[i], colWidth);
      final cells = List<String>.filled(cols.length, '');
      final label = <String>[];
      for (final t in toks) {
        if (t.cx < cols.first.cx - colWidth * 0.6) {
          label.add(t.text);
          continue;
        }
        var best = -1;
        var dist = double.infinity;
        for (var c = 0; c < cols.length; c++) {
          final d = (t.cx - cols[c].cx).abs();
          if (d < dist) {
            dist = d;
            best = c;
          }
        }
        if (best >= 0 && dist <= colWidth * 0.6) {
          cells[best] = cells[best].isEmpty ? t.text : '${cells[best]} ${t.text}';
        }
      }
      if (label.isEmpty && cells.every((c) => c.isEmpty)) continue;
      final top = rs[i].map((b) => b.top).reduce((a, b) => a < b ? a : b);
      final bottom = rs[i].map((b) => b.bottom).reduce((a, b) => a > b ? a : b);
      out.add(ShiftRow(label.join(' '), cells, top, bottom));
    }
    return (cols, out);
  }

  double _colWidth(List<ShiftColumn> cols) {
    if (cols.length < 2) return 100;
    final gaps = <double>[];
    for (var i = 1; i < cols.length; i++) {
      gaps.add(cols[i].cx - cols[i - 1].cx);
    }
    gaps.sort();
    return gaps[gaps.length ~/ 2];
  }

  /// Chỉ số hàng có tên gần giống [name] nhất (để gợi ý sẵn hàng của mình).
  int? findRowByName(List<ShiftRow> rows, String name) {
    final target = norm(name);
    if (target.isEmpty) return null;
    var best = -1;
    var bestScore = 0.0;
    for (var i = 0; i < rows.length; i++) {
      final l = norm(rows[i].label);
      final s = l == target ? 1.0 : (l.split(' ').contains(target) ? 0.9 : diceSimilarity(l, target));
      if (s > bestScore) {
        bestScore = s;
        best = i;
      }
    }
    return bestScore >= 0.6 ? best : null;
  }

  /// Hàng chứa điểm chạm [y] (toạ độ ảnh gốc).
  int? rowAt(List<ShiftRow> rows, double y) {
    for (var i = 0; i < rows.length; i++) {
      if (y >= rows[i].top - 4 && y <= rows[i].bottom + 4) return i;
    }
    return null;
  }

  /// Đổi một hàng thành các ca theo cột ngày.
  List<ShiftSlot> parseRow(List<ShiftColumn> cols, ShiftRow row) {
    final out = <ShiftSlot>[];
    for (var c = 0; c < cols.length && c < row.cells.length; c++) {
      final v = codes.lookup(row.cells[c], weekday: cols[c].date.weekday);
      if (v == null) continue;
      out.add(ShiftSlot(date: cols[c].date, startMin: v[0], endMin: v[1], code: row.cells[c]));
    }
    return out;
  }
}
