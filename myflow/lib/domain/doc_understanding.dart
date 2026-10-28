// Bộ hiểu tài liệu (DocUnderstanding, mục 8 và 10A–B): chữ OCR của một ảnh → các mục cho hộp duyệt.
// Dart thuần, tất định, chạy trên máy. Xử lý: lịch thi và danh sách hạn (nhiều mục một ảnh), vé và booking,
// giao hàng, hoá đơn và thông báo cắt điện nước, hẹn khám, thiệp mời, poster sự kiện.
import 'doc_classifier.dart';
import 'models.dart';
import 'places.dart';
import 'text_normalize.dart';
import 'vn_datetime_parser.dart';

/// Một mục trích được, trước khi thành [Extraction].
class DocItem {
  const DocItem({
    required this.kind,
    required this.title,
    required this.start,
    this.end,
    this.location,
    this.place,
    required this.confidence,
    this.ask,
    this.quote = '',
    this.approximate = false,
  });

  final EventKind kind;
  final String title;
  final DateTime start;

  /// Null với hạn nộp (một mốc).
  final DateTime? end;
  final String? location;

  /// Điểm đến của chuyến đi (chọn nền khung cảnh, N8).
  final String? place;
  final double confidence;

  /// Câu hỏi lại trên thẻ duyệt khi thiếu hoặc chưa chắc.
  final String? ask;

  /// Đoạn chữ nguồn đã dùng.
  final String quote;
  final bool approximate;

  @override
  String toString() =>
      '$kind "$title" $start–$end @$location ${place ?? ''} (${confidence.toStringAsFixed(2)})';
}

/// Một dòng (hoặc một hàng trực quan khi có toạ độ) sau khi làm sạch.
class DocLine {
  DocLine(this.text, {this.cells = const [], this.height = 0});
  String text;
  final List<OcrBlock> cells;
  final double height;
  bool meta = false;
  DateTime? separator;
}

/// Một đoạn ý: các dòng bị xuống hàng được nối lại.
class DocSegment {
  DocSegment(this.text, this.firstLine, this.anchor);
  String text;
  final int firstLine;
  final DateTime anchor;
  bool get question => text.trimRight().endsWith('?');
}

/// Vai trò của một nhãn trên thẻ vé, phiếu hẹn, hoá đơn ("Suất chiếu", "Ngày khám", "Hạn thanh toán"…).
enum LabelRole {
  time,
  date,
  when,
  ignoreTime,
  end,
  place,
  room,
  duration,
  due,
  title,
  meta,
  session
}

/// Chữ đã làm sạch và chia đoạn, dùng chung cho mọi loại ảnh.
class DocText {
  DocText._(this.lines, this.chat, this.anchor);
  final List<DocLine> lines;
  final bool chat;
  final DateTime anchor;
  late final List<DocSegment> segments = _segments();
  late final Map<LabelRole, List<String>> kv = _kv();

  static final RegExp _stamp = RegExp(r'^\d{1,2}:\d{2}$');
  static final RegExp _trailingStamp = RegExp(r'\s+(\d{1,2}:\d{2})\s*$');

  /// Giờ gửi ở cuối bong bóng chat ("…giúp thầy. 08:05"). Không bỏ giờ thuộc câu ("hạn 18/10/2026 – 23:59",
  /// "lúc 20:00", "khung giờ 15:30 – 17:30").
  static String? _stripStamp(String line) {
    final m = _trailingStamp.firstMatch(line);
    if (m == null) return null;
    final before = norm(line.substring(0, m.start));
    if (before.isEmpty) return null;
    if (RegExp(
            r'(\d{1,2}/\d{1,2}(/\d{2,4})?|[–\-·:]|(luc|truoc|tu|den|toi|khoang|vao|gio|han|chot|tiet|ca))\s*$')
        .hasMatch(before)) {
      return null;
    }
    return line.substring(0, m.start).trimRight();
  }

  static final RegExp _statusBar = RegExp(r'^\d{1,2}:\d{2}(\s|$)');
  static final RegExp _bullet = RegExp(r'^\s*(?:[•●▪◦·*\-–]|\d{1,2}[.)])\s+');

  static const _chrome = {
    'nhap tin nhan',
    'nhap tin nhan...',
    'tin nhan van ban',
    'tra loi',
    'chuyen tiep',
    'hop thu den',
    'thich',
    'binh luan',
    'chia se',
    'trang chu',
    'lich hoc',
    'ca nhan',
    'tong quan',
    'diem',
    'xem chi tiet',
    'thanh toan ngay',
    'doi lich',
    'xac nhan',
    'tin nhan sms',
    'tai khoan chinh thuc',
    'thao tac',
    'trang thai',
  };

  /// Nhãn đã bỏ dấu → vai trò. Nhãn có thể đứng riêng một dòng hoặc kèm dấu hai chấm.
  static const Map<String, LabelRole> labels = {
    'suat chieu': LabelRole.time,
    'gio khoi hanh': LabelRole.time,
    'khoi hanh': LabelRole.time,
    'bat dau': LabelRole.time,
    'gio hen': LabelRole.time,
    'gio thi': LabelRole.time,
    'gio chieu': LabelRole.time,
    'gio': LabelRole.time,
    'gio bat dau': LabelRole.time,
    'thoi gian': LabelRole.when,
    'ngay gio': LabelRole.when,
    'cua mo': LabelRole.ignoreTime,
    'len may bay': LabelRole.ignoreTime,
    'gio len may bay': LabelRole.ignoreTime,
    'don khach': LabelRole.ignoreTime,
    'gio don': LabelRole.ignoreTime,
    'du kien den': LabelRole.end,
    'tra phong': LabelRole.end,
    'gio ket thuc': LabelRole.end,
    'ngay': LabelRole.date,
    'ngay kham': LabelRole.date,
    'ngay hen': LabelRole.date,
    'ngay thi': LabelRole.date,
    'ngay di': LabelRole.date,
    'ngay khoi hanh': LabelRole.date,
    'nhan phong': LabelRole.date,
    'rap': LabelRole.place,
    'diem don': LabelRole.place,
    'noi kham': LabelRole.place,
    'dia diem': LabelRole.place,
    'khu vuc': LabelRole.place,
    'dia chi': LabelRole.place,
    'noi to chuc': LabelRole.place,
    'phong chieu': LabelRole.room,
    'phong kham so': LabelRole.room,
    'phong': LabelRole.room,
    'cong': LabelRole.room,
    'du kien': LabelRole.duration,
    'thoi luong': LabelRole.duration,
    'han thanh toan': LabelRole.due,
    'han nop': LabelRole.due,
    'han chot': LabelRole.due,
    'han dang ky': LabelRole.due,
    'tham du': LabelRole.title,
    'mon thi': LabelRole.title,
    'su kien': LabelRole.title,
    'chuong trinh': LabelRole.title,
    'chuyen bay': LabelRole.title,
    'bai tap': LabelRole.title,
    'ky cuoc': LabelRole.meta,
    'ngay phat hanh': LabelRole.meta,
    'ma khach hang': LabelRole.meta,
    'ma ve': LabelRole.meta,
    'ma dat cho': LabelRole.meta,
    'ghe': LabelRole.meta,
    'so ghe': LabelRole.meta,
    'ma van don': LabelRole.meta,
    'hanh khach': LabelRole.meta,
    'khach dat': LabelRole.meta,
    'so dem': LabelRole.meta,
    'ho ten': LabelRole.meta,
    'sinh vien': LabelRole.meta,
    'lop': LabelRole.meta,
    'thu': LabelRole.meta,
    'kinh moi': LabelRole.meta,
    'don vi van chuyen': LabelRole.meta,
    'cua hang': LabelRole.meta,
    'khu': LabelRole.meta,
    'so': LabelRole.meta,
    'sbd': LabelRole.meta,
    'buoi': LabelRole.session,
  };

  static String _key(String s) =>
      norm(s).replaceAll(RegExp(r'[:：]\s*$'), '').trim();

  static LabelRole? labelOf(String line) => labels[_key(line)];

  /// Nhãn kèm giá trị trên cùng dòng: "Thời gian: 8 giờ 00 phút…".
  static (LabelRole, String)? inlineLabel(String line) {
    final i = line.indexOf(':');
    if (i <= 0 || i > 22) return null;
    final head = _key(line.substring(0, i));
    final role = labels[head];
    final rest = line.substring(i + 1).trim();
    if (role == null || rest.isEmpty) return null;
    // "14:30" không phải nhãn.
    if (RegExp(r'^\d').hasMatch(line.substring(0, i).trim())) return null;
    return (role, rest);
  }

  factory DocText.from(String text, List<OcrBlock> blocks, DateTime anchor,
      VnDateTimeParser parser) {
    final raw = blocks.isEmpty ? _textLines(text) : _rows(blocks);
    // Thanh trạng thái điện thoại ("21:06", "17:46 4G 58%") ở đầu ảnh chụp màn hình.
    for (var i = 0; i < raw.length && i < 2; i++) {
      if (_statusBar.hasMatch(raw[i].text.trim()) &&
          raw[i].text.trim().length <= 18) {
        raw[i].text = '';
        break;
      }
    }
    final stampLines = raw.where((l) {
      final t = l.text.trim();
      return _stamp.hasMatch(t) ||
          _stripStamp(t) != null ||
          l.cells.any((c) => _stamp.hasMatch(c.text.trim()));
    }).length;
    final n = norm(text);
    final chat = stampLines >= 2 &&
        (n.contains('thanh vien') ||
            n.contains('nhap tin nhan') ||
            n.contains('tin nhan') ||
            stampLines >= 3);
    final out = <DocLine>[];
    for (final l in raw) {
      var t = l.text.trim();
      if (chat) {
        if (_stamp.hasMatch(t)) continue;
        // Ô chữ cái đầu tên người gửi ("QK", "TV") cạnh bong bóng.
        if (RegExp(r'^\p{Lu}{1,3}$', unicode: true).hasMatch(t)) continue;
        t = t.replaceAll(RegExp(r'\s*\|\s*\d{1,2}:\d{2}\s*$'), '').trim();
        t = _stripStamp(t) ?? t;
      }
      if (t.isEmpty) continue;
      final k = _key(t);
      if (RegExp(r'^\d+ thanh vien$').hasMatch(k)) {
        // Dòng trên là tên nhóm chat ("Lớp Kinh tế lượng K46"): không phải nội dung tin, không dùng để đoán môn.
        if (out.isNotEmpty) out.last.meta = true;
        continue;
      }
      if (_chrome.contains(k)) continue;
      l.text = t;
      out.add(l);
    }
    // Mốc ngày trong ảnh: dòng ngăn cách của chat ("Thứ Năm, 15/10/2026"), ngày gửi email, màn khoá.
    final today = DateTime(anchor.year, anchor.month, anchor.day);
    for (var i = 0; i < out.length; i++) {
      final l = out[i];
      // Ngày ngăn cách luôn là ngày đã qua hoặc hôm nay (lúc tin được gửi); ngày đứng ngay dưới nhãn là giá trị.
      var d = _separatorDate(l.text, anchor, parser);
      if (d != null &&
          (d.isAfter(today) || (i > 0 && labelOf(out[i - 1].text) != null))) {
        d = null;
      }
      if (d != null) {
        l.separator = d;
        l.meta = true;
      } else if (_isMeta(l.text)) {
        l.meta = true;
      }
    }
    return DocText._(out, chat, anchor);
  }

  static List<DocLine> _textLines(String text) => text
      .replaceAll('\r', '')
      .split('\n')
      .map((s) => DocLine(s))
      .where((l) => l.text.trim().isNotEmpty)
      .toList();

  /// Gom các dòng OCR có toạ độ thành hàng trực quan (bảng thành một dòng mỗi hàng, ô cách nhau bằng " | ").
  static List<DocLine> _rows(List<OcrBlock> blocks) {
    final hs = blocks.map((b) => b.height).toList()..sort();
    final medianH = hs[hs.length ~/ 2];
    final sorted = [...blocks]..sort((a, b) => a.cy.compareTo(b.cy));
    final rows = <List<OcrBlock>>[];
    for (final b in sorted) {
      if (rows.isNotEmpty) {
        final row = rows.last;
        final cy = row.map((x) => x.cy).reduce((a, b) => a + b) / row.length;
        if ((b.cy - cy).abs() < medianH * 0.55) {
          row.add(b);
          continue;
        }
      }
      rows.add([b]);
    }
    return rows.map((r) {
      r.sort((a, b) => a.left.compareTo(b.left));
      final h = r.map((b) => b.height).reduce((a, b) => a > b ? a : b);
      return DocLine(r.map((b) => b.text.trim()).join(' | '),
          cells: r, height: h);
    }).toList();
  }

  static final RegExp _sepLetters = RegExp(
      r'\b(thu hai|thu ba|thu tu|thu nam|thu sau|thu bay|chu nhat|thu \d|cn|t\d|ngay|thang|nam|hom nay|hom qua|luc|gio|thong bao|tp ho chi minh|ha noi)\b');
  static final RegExp _dayMonthWords = RegExp(r'(\d{1,2})\s+thang\s+(\d{1,2})');

  /// Dòng chỉ có ngày (và thứ, giờ): mốc thời gian, không phải một mục.
  static DateTime? _separatorDate(
      String line, DateTime anchor, VnDateTimeParser parser) {
    final n = norm(line);
    final rest = n
        .replaceAll(_sepLetters, ' ')
        .replaceAll(RegExp(r'\d{1,2}[/.\-]\d{1,2}([/.\-]\d{2,4})?'), ' ')
        .replaceAll(RegExp(r'\d{1,2}:\d{2}'), ' ')
        .replaceAll(RegExp(r'\d{4}'), ' ')
        .replaceAll(RegExp(r'[^a-z]'), '');
    if (rest.isNotEmpty) return null;
    final d = parser.firstDate(line, anchor);
    if (d != null) return d;
    final m = _dayMonthWords.firstMatch(n);
    if (m != null) {
      final day = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      if (mo >= 1 && mo <= 12 && day >= 1 && day <= 31) {
        return DateTime(anchor.year, mo, day);
      }
    }
    if (n.startsWith('hom nay')) {
      return DateTime(anchor.year, anchor.month, anchor.day);
    }
    return null;
  }

  static final RegExp _metaWords = RegExp(
      r'(dang ngay|ngay phat hanh|ky cuoc|ngay \d{1,2} thang \d{1,2} nam \d{4}$|^tp\b|^thanh pho|hanh trinh|da giao cho|da den buu cuc|da roi kho|hotline|^so:|^ma )');

  static bool _isMeta(String line) => _metaWords.hasMatch(norm(line));

  /// Mốc của dòng [i]: dòng ngăn cách gần nhất phía trên, không có thì lúc chụp.
  DateTime anchorFor(int i) {
    for (var k = i; k >= 0; k--) {
      final s = lines[k].separator;
      if (s != null) {
        // Giữ giờ của lúc chụp nếu cùng ngày, để "tối nay" vẫn đúng.
        if (s.year == anchor.year &&
            s.month == anchor.month &&
            s.day == anchor.day) {
          return anchor;
        }
        return DateTime(s.year, s.month, s.day, 12);
      }
    }
    return anchor;
  }

  /// Dòng trước chưa hết ý ("…nộp trước 23h59" / "CN này…"): nối dòng sau dù viết hoa.
  static final RegExp _dangling = RegExp(
      r'(\b(truoc|luc|vao|ngay|han|tu|den|cua|va|hoac|la)|\d{1,2}h\d{0,2}|\d{1,2}:\d{2}|\d{1,2}/\d{1,2}(/\d{2,4})?|[,–\-])$');

  List<DocSegment> _segments() {
    final out = <DocSegment>[];
    DocSegment? cur;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (l.meta) {
        cur = null;
        continue;
      }
      final t = l.text;
      final isLabel = labelOf(t) != null || inlineLabel(t) != null;
      final prev = cur;
      final joinable = prev != null &&
          (l.cells.length <= 1 || chat) &&
          !_bullet.hasMatch(t) &&
          !isLabel &&
          !RegExp(r'[.!?:;]\s*$').hasMatch(prev.text) &&
          (RegExp(r'^[\p{Ll}0-9(]', unicode: true).hasMatch(t) ||
              _dangling.hasMatch(norm(prev.text)));
      if (joinable) {
        prev.text = '${prev.text} $t';
      } else {
        cur = DocSegment(t, i, anchorFor(i));
        out.add(cur);
      }
    }
    // Một dòng có nhiều câu ("...phòng B2-402. Thứ Năm tuần sau (22/10) lớp nghỉ.") tách thành nhiều đoạn.
    final split = <DocSegment>[];
    for (final s in out) {
      final parts = s.text.split(RegExp(
          r'(?<=[\p{Ll}0-9)\]])[.!](?=\s+[\p{Lu}•])|(?<=\?)\s+(?=\p{Lu})',
          unicode: true));
      for (final p in parts) {
        final t = p.trim();
        if (t.isNotEmpty) split.add(DocSegment(t, s.firstLine, s.anchor));
      }
    }
    return split;
  }

  /// Cặp nhãn → giá trị. Có toạ độ thì ghép theo vị trí (giá trị nằm dưới hoặc bên phải nhãn);
  /// không có thì theo thứ tự dòng (đọc được cả kiểu cột "nhãn, giá trị" lẫn kiểu hàng "nhãn, nhãn, giá trị, giá trị").
  Map<LabelRole, List<String>> _kv() {
    final out = <LabelRole, List<String>>{};
    void add(LabelRole r, String v) {
      final t = v.trim();
      if (t.isNotEmpty) out.putIfAbsent(r, () => []).add(t);
    }

    final hasCells = lines.any((l) => l.cells.length > 1);
    if (hasCells) {
      final cells = <(OcrBlock, int)>[];
      for (var i = 0; i < lines.length; i++) {
        for (final c in lines[i].cells) {
          cells.add((c, i));
        }
      }
      for (final (c, row) in cells) {
        final inline = inlineLabel(c.text);
        if (inline != null) {
          add(inline.$1, inline.$2);
          continue;
        }
        final role = labelOf(c.text);
        if (role == null) continue;
        // Bên phải, cùng hàng.
        final right = lines[row]
            .cells
            .where((x) => x.left > c.right - 2 && labelOf(x.text) == null)
            .toList();
        if (right.isNotEmpty) {
          add(role, right.first.text);
          continue;
        }
        // Bên dưới, cùng cột: lấy các ô liền nhau cho tới nhãn kế tiếp.
        final below = cells
            .where((x) =>
                x.$2 > row &&
                x.$1.top >= c.bottom - 2 &&
                x.$1.top - c.bottom < c.height * 6 &&
                x.$1.left < c.right &&
                x.$1.right > c.left)
            .toList()
          ..sort((a, b) => a.$1.top.compareTo(b.$1.top));
        final parts = <String>[];
        var last = c;
        for (final (x, _) in below) {
          if (labelOf(x.text) != null || inlineLabel(x.text) != null) break;
          if (x.top - last.bottom > c.height * 2.2) break;
          parts.add(x.text);
          last = x;
          if (parts.length >= 3) break;
        }
        if (parts.isNotEmpty) add(role, parts.join(' '));
      }
      return out;
    }

    final pending = <LabelRole>[];
    LabelRole? open;
    var openLines = 0;
    for (final l in lines) {
      if (l.meta && l.separator != null) {
        pending.clear();
        open = null;
        continue;
      }
      final t = l.text;
      final inline = inlineLabel(t);
      if (inline != null) {
        add(inline.$1, inline.$2);
        open = null;
        continue;
      }
      final role = labelOf(t);
      if (role != null) {
        pending.add(role);
        open = null;
        continue;
      }
      if (pending.length >= 2) {
        add(pending.removeAt(0), t);
        continue;
      }
      if (pending.length == 1) {
        open = pending.removeAt(0);
        openLines = 0;
        add(open, t);
        openLines++;
        continue;
      }
      // Giá trị nhiều dòng ngắn ("Thứ Sáu" / "20/11/2026" / "từ 14:00").
      if (open != null &&
          openLines < 3 &&
          (t.length <= 30 || RegExp(r'^\p{Ll}', unicode: true).hasMatch(t))) {
        final list = out[open]!;
        list[list.length - 1] = '${list.last} $t';
        openLines++;
        continue;
      }
      open = null;
    }
    return out;
  }

  String get joined => lines.map((l) => l.text).join('\n');
}

/// Bộ hiểu tài liệu.
class DocUnderstanding {
  DocUnderstanding(this.parser);
  final VnDateTimeParser parser;

  static final RegExp roomPattern = RegExp(
      r'(?<![a-z0-9])(?:p\.\s*|phong\s+)?([a-z]{1,2}\d{0,2}\s*[-.]\s*\d{2,4}|[a-z]\d\.\d{3})(?![a-z0-9])|(?:phong may|p\.\s*may)\s*\d{1,2}|san(?: tap)?\s+[a-z](?![a-z])');

  /// Mã phòng trong chữ ("B1-305", "A2.101", "A.116", "P.máy 3", "Sân tập C").
  static String? roomOf(String text) {
    final f = VnDateTimeParser.flat(text);
    for (final m in roomPattern.allMatches(f)) {
      final raw = text.substring(m.start, m.end).trim();
      final g = m.group(1);
      if (g != null) {
        // "T10-12" là tiết, không phải phòng.
        if (RegExp(r'^t\d{1,2}\s*[-.]\s*\d{1,2}$').hasMatch(g)) continue;
        final at = m.start + m.group(0)!.indexOf(g);
        return text
            .substring(at, at + g.length)
            .toUpperCase()
            .replaceAll(' ', '');
      }
      return raw
          .replaceFirst(RegExp(r'^[Pp]\.\s*'), 'Phòng ')
          .replaceAll(RegExp(r'^phòng', caseSensitive: false), 'Phòng');
    }
    return null;
  }

  List<DocItem> extract({
    required String text,
    List<OcrBlock> blocks = const [],
    required DocType type,
    required DateTime anchor,
  }) {
    final doc = DocText.from(text, blocks, anchor, parser);
    final items = switch (type) {
      DocType.exam => _list(doc, EventKind.exam),
      DocType.deadline => _list(doc, EventKind.deadline),
      DocType.timetable || DocType.shift || DocType.change => const <DocItem>[],
      _ => _life(doc, type),
    };
    return _dedupe(items);
  }

  // ---------------------------------------------------------------------------------------------------
  // Danh sách: lịch thi, hạn nộp (nhiều mục một ảnh).

  static final RegExp _noise = RegExp(
      r'(co mat truoc|mang theo|luu y|nhac ca lop|moi thay doi|chao cac|tran trong|hoi lai|duoc thong bao|xem chi tiet)');

  List<DocItem> _list(DocText doc, EventKind kind) {
    final course = _courseOf(doc);
    final out = <DocItem>[];
    for (final s in doc.segments) {
      if (s.question) continue;
      final w = parser.parse(s.text, s.anchor);
      if (!w.hasDate) continue;
      if (kind == EventKind.exam && !w.hasTime) continue;
      final n = norm(s.text);
      if (_noise.hasMatch(n) && w.spans.length < 2) continue;
      var title = _titleBefore(s.text, w.spans);
      if (title.isEmpty) title = _titleAfter(s.text, w.spans);
      if (title.isEmpty) continue;
      if (kind == EventKind.deadline &&
          course != null &&
          !norm(title).contains(norm(course))) {
        title = '$course – $title';
      }
      final start = kind == EventKind.deadline && !w.hasTime
          ? DateTime(w.start!.year, w.start!.month, w.start!.day, 23, 59)
          : w.start!;
      final end = kind == EventKind.deadline
          ? null
          : (w.end ?? start.add(const Duration(minutes: 90)));
      var conf = w.confidence;
      if (title.length < 3) conf -= 0.2;
      out.add(DocItem(
        kind: kind,
        title: title,
        start: start,
        end: end,
        location: kind == EventKind.exam
            ? roomOf(_afterSpans(s.text, w.spans)) ?? roomOf(s.text)
            : null,
        confidence: conf.clamp(0.3, 0.95),
        quote: s.text,
        approximate: w.approximate,
      ));
    }
    return out;
  }

  /// Môn của cả tài liệu: "[Marketing căn bản] Nhắc nộp…", "…của môn Marketing căn bản:".
  static String? _courseOf(DocText doc) {
    for (final l in doc.lines) {
      final b = RegExp(r'^\[([^\]]{3,60})\]').firstMatch(l.text.trim());
      if (b != null) return b.group(1)!.trim();
    }
    for (final l in doc.lines) {
      final m = RegExp(r'(?:của\s+)?môn\s+(\p{Lu}[^:,.;]{2,50})', unicode: true)
          .firstMatch(l.text);
      if (m != null) return m.group(1)!.trim();
    }
    return null;
  }

  static final RegExp _lead = RegExp(r'^(?:[•●▪◦·*\-–]|\d{1,2}[.)]?)\s+');
  static final RegExp _mention =
      RegExp(r'^@\S+(?:\s+(?:lớp|cả lớp|mọi người))?\s*', caseSensitive: false);
  static const _tailWords = [
    'nộp trước',
    'hạn chót',
    'hạn nộp',
    'gửi trước',
    'nộp bài trước',
    'trước',
    'lúc',
    'vào',
    'ngày',
    'hạn',
    'nộp',
    'vào lúc',
    'từ',
    'thời gian',
    'đến',
    'là',
    'deadline',
    'chốt',
    'giờ thi',
  ];

  /// Tên mục = phần chữ trước cụm ngày giờ đầu tiên, đã bỏ số thứ tự, nhắc tên, từ nối ở cuối.
  static String _titleBefore(String text, List<TextSpanHit> spans) {
    if (spans.isEmpty) return '';
    var t = text.substring(0, spans.first.start);
    return _cleanTitle(t);
  }

  static String _titleAfter(String text, List<TextSpanHit> spans) {
    if (spans.isEmpty) return '';
    return _cleanTitle(_afterSpans(text, spans).split(RegExp(r'[,.;]')).first);
  }

  static String _afterSpans(String text, List<TextSpanHit> spans) {
    final end = spans.map((s) => s.end).reduce((a, b) => a > b ? a : b);
    return text.substring(end);
  }

  static String _cleanTitle(String raw) {
    var t = raw.replaceAll('|', ' – ').replaceAll(RegExp(r'\s+'), ' ').trim();
    t = t.replaceFirst(_lead, '').replaceFirst(_mention, '');
    t = t.replaceFirst(
        RegExp(r'^(?:thông báo|nhắc|lưu ý|cả lớp lưu ý|mọi người)\s*:?\s*',
            caseSensitive: false),
        '');
    // "Báo cáo nhóm: nộp bằng cách…" → "Báo cáo nhóm".
    final colon = t.indexOf(':');
    if (colon > 2 && colon < 48) t = t.substring(0, colon);
    var changed = true;
    while (changed) {
      changed = false;
      t = t.replaceAll(RegExp(r'[\s,;:–\-(]+$'), '').trim();
      final low = t.toLowerCase();
      for (final w in _tailWords) {
        if (low.endsWith(' $w') || low == w) {
          t = t.substring(0, t.length - w.length).trim();
          changed = true;
          break;
        }
      }
    }
    if (t.length > 70) {
      final cut = t.indexOf(',');
      t = cut > 8 ? t.substring(0, cut) : '${t.substring(0, 68)}…';
    }
    return t.trim();
  }

  // ---------------------------------------------------------------------------------------------------
  // Ảnh đời sống: một sự kiện chính kèm các mốc hạn phụ.

  static final RegExp _ignoreTimeWords = RegExp(
      r'(cua mo|don khach|len may bay|co mat|den truoc|den som|truoc gio|hanh trinh|dang ngay|phat hanh|ky cuoc|hoan ve|giao lai|neu vang|doi/huy|doi huy|truoc 24 gio|phut va mang|truoc gio thi)');
  static final RegExp _dueWords = RegExp(
      r'(han thanh toan|han nop|han chot|han dang ky|dang ky truoc|dang ky tham gia truoc|nhan truoc|mien phi huy|huy phong truoc|qua han|truoc \d{1,2}[:h]\d{0,2}\s*(?:ngay)?\s*\d{1,2}/\d{1,2}|truoc \d{1,2}/\d{1,2})');
  static final RegExp _transport = RegExp(
      r'(xe khach|xe giuong nam|dat ve|khoi hanh|chuyen bay|may bay|tau hoa|ve tau|diem don|nha xe|xe )');
  static final RegExp _hotel =
      RegExp(r'(khach san|dat phong|nhan phong|homestay|resort)');
  static final RegExp _minutes = RegExp(r'(\d{2,3})\s*phut');

  List<DocItem> _life(DocText doc, DocType type) {
    final n = norm(doc.joined);
    final out = <DocItem>[];
    final title = _lifeTitle(doc, type, n);

    // Mốc hạn (hoá đơn, tủ nhận hàng, hạn đăng ký, huỷ phòng miễn phí).
    final dues = <(DocSegment, ParsedWhen)>[];
    for (final s in doc.segments) {
      if (s.question) continue;
      if (!_dueWords.hasMatch(norm(s.text))) continue;
      final w = parser.parse(s.text, s.anchor);
      if (w.hasDate) dues.add((s, w));
    }
    for (final v in doc.kv[LabelRole.due] ?? const <String>[]) {
      final w = parser.parse(v, doc.anchor);
      if (w.hasDate) dues.insert(0, (DocSegment(v, 0, doc.anchor), w));
    }

    final outage =
        RegExp(r'(ngung cap dien|ngung cung cap dien|cat dien|mat dien|cup nuoc|ngung cap nuoc)')
                .hasMatch(n) &&
            !RegExp(r'(hoa don|han thanh toan)').hasMatch(n);
    final locker = type == DocType.delivery &&
        RegExp(r'(tu nhan hang|buu kien|nhan truoc)').hasMatch(n);
    final dueOnly = (type == DocType.bill && !outage) || locker;

    if (dueOnly && dues.isNotEmpty) {
      final (s, w) = dues.first;
      final at = w.hasTime
          ? w.start!
          : DateTime(w.start!.year, w.start!.month, w.start!.day, 23, 59);
      out.add(DocItem(
        kind: EventKind.deadline,
        title: title,
        start: at,
        location: locker ? _lockerPlace(doc) : null,
        confidence: (0.55 + (w.hasDate ? 0.2 : 0) + (w.hasTime ? 0.1 : 0.05))
            .clamp(0.3, 0.92),
        quote: s.text,
      ));
      return out;
    }

    final main = _mainWhen(doc, type);
    if (main != null) {
      final (w, quote) = main;
      var start = w.start!;
      DateTime? end = w.end;
      // Thời lượng: "(dự kiến 90 phút)", "Dự kiến: 30 phút", "118 phút".
      if (end == null) {
        final durLines = doc.lines.map((l) => norm(l.text)).where((l) =>
            RegExp(r'(du kien|thoi luong|phim)').hasMatch(l) &&
            !_ignoreTimeWords.hasMatch(l));
        final durText =
            [...?doc.kv[LabelRole.duration], quote, ...durLines].join(' ');
        final dm = _minutes.firstMatch(norm(durText));
        if (dm != null) {
          final mins = int.parse(dm.group(1)!);
          if (mins >= 10 && mins <= 300) {
            end = start.add(Duration(minutes: mins));
          }
        }
      }
      // Kết thúc theo nhãn: "Dự kiến đến 04:30 ngày 31/10", "Trả phòng Chủ Nhật 22/11/2026 trước 12:00".
      for (final v in doc.kv[LabelRole.end] ?? const <String>[]) {
        final e = parser.parse(v, start);
        if (e.start != null && e.start!.isAfter(start)) {
          end = e.hasTime
              ? e.start
              : DateTime(e.start!.year, e.start!.month, e.start!.day, 12);
          break;
        }
      }
      end ??= _endHint(doc, quote, start);
      end ??= start.add(Duration(minutes: _defaultMinutes(type, n)));
      final dest = (type == DocType.ticket &&
              (_transport.hasMatch(n) || _hotel.hasMatch(n)))
          ? Places.destination(doc.joined)
          : null;
      final trip = dest != null;
      var conf = 0.5 +
          (w.hasDate ? 0.2 : 0) +
          (w.hasTime ? 0.15 : 0) +
          (title.length >= 4 ? 0.07 : 0);
      if (w.approximate) conf -= 0.2;
      String? ask;
      if (!w.hasTime) {
        ask = 'Chưa rõ giờ. Vuốt lên để chọn giờ.';
      } else if (w.approximate) {
        ask =
            'Ảnh chỉ ghi buổi hoặc giờ gần đúng. Kiểm lại giờ trước khi nhận.';
      }
      out.add(DocItem(
        kind: trip ? EventKind.trip : EventKind.event,
        title: trip ? _tripTitle(doc, title, dest) : title,
        start: start,
        end: end,
        location: _lifeLocation(doc, type, quote),
        place: dest?.name,
        confidence: conf.clamp(0.3, 0.93),
        ask: ask,
        quote: quote,
        approximate: w.approximate || !w.hasTime,
      ));
    }

    // Hạn phụ: đăng ký trước, huỷ miễn phí trước.
    for (final (s, w) in dues) {
      final at = w.hasTime
          ? w.start!
          : DateTime(w.start!.year, w.start!.month, w.start!.day, 23, 59);
      if (out.any((x) => x.start == at)) continue;
      final ns = norm(s.text);
      final what = ns.contains('dang ky')
          ? 'Đăng ký'
          : (ns.contains('huy')
              ? 'hạn huỷ miễn phí'
              : (ns.contains('thanh toan') ? 'thanh toán' : 'hạn'));
      out.add(DocItem(
        kind: EventKind.deadline,
        title: '${out.isEmpty ? title : _short(title)} – $what',
        start: at,
        confidence: (0.55 + (w.hasTime ? 0.15 : 0.05)).clamp(0.3, 0.9),
        quote: s.text,
      ));
    }
    return out;
  }

  /// Ngày giờ chính: ưu tiên nhãn ("Suất chiếu", "Ngày khám"), sau đó đoạn có ngày và giờ hợp nghĩa nhất.
  (ParsedWhen, String)? _mainWhen(DocText doc, DocType type) {
    final kv = doc.kv;
    final dateV = [...?kv[LabelRole.when], ...?kv[LabelRole.date]];
    final timeV =
        kv[LabelRole.time] ?? kv[LabelRole.session] ?? const <String>[];
    if (dateV.isNotEmpty || timeV.isNotEmpty) {
      final text = [
        if (dateV.isNotEmpty) dateV.first,
        if (timeV.isNotEmpty) timeV.first
      ].join(' ');
      final w = parser.parse(text, doc.anchor);
      if (w.hasDate) {
        if (w.hasTime) return (w, text);
        // Giờ nằm ở đoạn khác ("Tiệc cưới được tổ chức vào lúc / 17:30 / Chủ Nhật, ngày 15.11.2026").
        final t = _bestTime(doc, null);
        if (t != null) {
          final s = w.start!;
          return (
            ParsedWhen(
              start: DateTime(s.year, s.month, s.day, t.$1 ~/ 60, t.$1 % 60),
              end: t.$2 == null
                  ? null
                  : DateTime(s.year, s.month, s.day, t.$2! ~/ 60, t.$2! % 60),
              hasDate: true,
              hasTime: true,
              confidence: w.confidence,
              approximate: t.$3,
            ),
            '$text ${t.$4}'
          );
        }
        return (w, text);
      }
    }

    // Chấm điểm từng đoạn.
    DocSegment? best;
    ParsedWhen? bestW;
    var bestScore = -99.0;
    for (var i = 0; i < doc.segments.length; i++) {
      final s = doc.segments[i];
      if (s.question) continue;
      final ns = norm(s.text);
      if (_dueWords.hasMatch(ns) && type != DocType.event) continue;
      final w = parser.parse(s.text, s.anchor);
      if (!w.hasDate && !w.hasTime) continue;
      var score = (w.hasDate ? 2.0 : 0.0) + (w.hasTime ? 1.2 : 0.0);
      if (_ignoreTimeWords.hasMatch(ns)) score -= 2.5;
      if (RegExp(
              r'(du kien giao|khung gio|to chuc|thoi gian|lich hen|luc|kham|bat dau|dien ra|tiec|khoi hanh|ngung|sinh nhat)')
          .hasMatch(ns)) {
        score += 0.8;
      }
      if (score > bestScore) {
        bestScore = score;
        best = s;
        bestW = w;
      }
    }
    if (best == null || bestW == null || !bestW.hasDate) {
      if (best != null && bestW != null && bestW.hasTime) {
        return (bestW, best.text);
      }
      return null;
    }
    if (bestW.hasTime) return (bestW, best.text);
    final t = _bestTime(doc, best);
    if (t == null) return (bestW, best.text);
    final s = bestW.start!;
    return (
      ParsedWhen(
        start: DateTime(s.year, s.month, s.day, t.$1 ~/ 60, t.$1 % 60),
        end: t.$2 == null
            ? null
            : DateTime(s.year, s.month, s.day, t.$2! ~/ 60, t.$2! % 60),
        hasDate: true,
        hasTime: true,
        confidence: bestW.confidence,
        approximate: t.$3,
      ),
      '${best.text} ${t.$4}'
    );
  }

  /// Giờ ở một đoạn khác (không phải giờ mở cửa, giờ đón khách…): (bắt đầu, kết thúc, gần đúng, chữ).
  (int, int?, bool, String)? _bestTime(DocText doc, DocSegment? near) {
    final i0 = near == null ? -1 : doc.segments.indexOf(near);
    (int, int?, bool, String)? best;
    var bestD = 1 << 30;
    for (var i = 0; i < doc.segments.length; i++) {
      final s = doc.segments[i];
      final ns = norm(s.text);
      if (_ignoreTimeWords.hasMatch(ns) || _dueWords.hasMatch(ns) || s.question) {
        continue;
      }
      final w = parser.parse(s.text, s.anchor);
      if (!w.hasTime || w.start == null) continue;
      if (w.hasDate && near != null) continue;
      final d = i0 < 0 ? i : (i - i0).abs();
      if (d < bestD) {
        bestD = d;
        final st = w.start!.hour * 60 + w.start!.minute;
        final en = w.end == null ? null : w.end!.hour * 60 + w.end!.minute;
        best = (st, en, w.approximate, s.text);
      }
    }
    return best;
  }

  /// "Ăn tới khoảng 9h tối", "xong lúc 21:00" ở đoạn kế bên: giờ kết thúc.
  DateTime? _endHint(DocText doc, String quote, DateTime start) {
    final i = doc.segments
        .indexWhere((s) => quote.contains(s.text) || s.text.contains(quote));
    final from = i < 0 ? 0 : i;
    final to = i < 0 ? doc.segments.length - 1 : i + 2;
    for (var k = from; k < doc.segments.length && k <= to; k++) {
      final ns = norm(doc.segments[k].text);
      final m = RegExp(
              r'(?:toi|den|xong|ket thuc)\s*(?:luc|khoang)?\s*(\d{1,2})\s*(?:h|gio|:)\s*(\d{2})?\s*(sang|trua|chieu|toi|dem)?')
          .firstMatch(ns);
      if (m == null) continue;
      var h = int.parse(m.group(1)!);
      final mm = int.tryParse(m.group(2) ?? '') ?? 0;
      final suf = m.group(3);
      if ((suf == 'chieu' || suf == 'toi' || suf == 'dem') && h < 12) h += 12;
      if (h > 23) continue;
      final e = DateTime(start.year, start.month, start.day, h, mm);
      if (e.isAfter(start) && e.difference(start).inHours <= 8) return e;
    }
    return null;
  }

  static int _defaultMinutes(DocType type, String n) => switch (type) {
        DocType.appointment => 60,
        DocType.invite => n.contains('tiec') ? 180 : 120,
        DocType.delivery => 120,
        DocType.ticket =>
          n.contains('phim') ? 120 : (n.contains('chuyen bay') ? 120 : 150),
        _ => 120,
      };

  // ---- Tên mục ----

  static final RegExp _appTitles = RegExp(
      r'^(ve cua toi|ve dien tu|chi tiet don hang|the len may bay|dat phong cua toi|hoa don dien|cong sinh vien|thong bao|live concert|xac nhan dat ve thanh cong|dat phong thanh cong.*|nhac lich kham|phieu hen tai kham|tran trong kinh moi|giay moi|dang giao hang|ve dien tu|xe hoa mai|may xanh airways|hanh trinh don hang)$');

  String _lifeTitle(DocText doc, DocType type, String n) {
    final lines = doc.lines.where((l) => !l.meta).toList();
    String? lineWith(RegExp re) {
      for (final l in lines) {
        final k = norm(l.text);
        if (re.hasMatch(k) && !_appTitles.hasMatch(k)) return l.text.trim();
      }
      return null;
    }

    String? kvTitle() {
      final v = doc.kv[LabelRole.title];
      if (v == null || v.isEmpty) return null;
      var t = v.first
          .split(RegExp(r'\s+(?:học kỳ|năm học|HK\d)', caseSensitive: false))
          .first;
      t = t.replaceAll(RegExp(r'[.,;]\s*$'), '').trim();
      return t.isEmpty ? null : _sentenceCase(t);
    }

    switch (type) {
      case DocType.ticket:
        if (n.contains('phim') || n.contains('suat chieu')) {
          final name = _prominent(doc,
              exclude: RegExp(r'(phim|rap|suat|ghe|ma ve|phong chieu|ngay)'));
          return name == null ? 'Xem phim' : 'Xem phim $name';
        }
        if (_hotel.hasMatch(n)) {
          final h = lineWith(RegExp(r'^(khach san|resort|homestay)\b'));
          return '${h ?? 'Khách sạn'} – nhận phòng';
        }
        final flight = RegExp(r'\b([A-Z]{2}\d{2,4})\b').firstMatch(doc.joined);
        if (n.contains('chuyen bay') && flight != null) {
          return 'Chuyến bay ${flight.group(1)}';
        }
        if (_transport.hasMatch(n)) return 'Vé xe';
        return _prominent(doc) ?? 'Sự kiện có vé';
      case DocType.delivery:
        if (RegExp(r'(tu nhan hang|buu kien)').hasMatch(n)) {
          final tu = RegExp(r'tủ\s+([A-Z]\d{1,3})', caseSensitive: false)
              .firstMatch(doc.joined);
          return tu == null
              ? 'Nhận bưu kiện'
              : 'Nhận bưu kiện tại tủ ${tu.group(1)}';
        }
        final product = _prominent(doc,
            exclude: RegExp(
                r'(giao|don hang|van chuyen|cua hang|shipper|khung gio|du kien|hom nay|ma van don)'));
        final shop =
            RegExp(r'\[([^\]]{2,30})\]').firstMatch(doc.joined)?.group(1);
        if (product != null && product.split(' ').length >= 2) {
          return 'Giao hàng: $product';
        }
        return shop == null ? 'Nhận hàng' : 'Nhận hàng $shop';
      case DocType.bill:
        final isBill = RegExp(r'(hoa don|han thanh toan)').hasMatch(n);
        if (!isBill &&
            RegExp(r'(ngung cap dien|ngung cung cap dien|cat dien|mat dien)')
                .hasMatch(n)) {
          return 'Tạm ngừng cấp điện';
        }
        if (!isBill && RegExp(r'(cup nuoc|ngung cap nuoc)').hasMatch(n)) {
          return 'Tạm ngừng cấp nước';
        }
        final h = lineWith(RegExp(r'^hoa don.*(ky|thang)\s*\d')) ??
            lineWith(RegExp(r'^hoa don'));
        return 'Thanh toán ${_lowerFirst(h ?? 'hoá đơn')}';
      case DocType.appointment:
        final what = RegExp(
                r'lịch\s+((?:KHÁM|TÁI KHÁM|TIÊM|XÉT NGHIỆM)[\p{Lu} ]{0,20})',
                unicode: true)
            .firstMatch(doc.joined);
        final kind = what != null
            ? _sentenceCase(what.group(1)!.trim())
            : (n.contains('tai kham')
                ? 'Tái khám'
                : (n.contains('tiem') ? 'Tiêm chủng' : 'Khám bệnh'));
        final org = _orgName(doc);
        return org == null ? kind : '$kind – $org';
      case DocType.invite:
        final k = kvTitle();
        if (k != null) return k;
        if (n.contains('thanh hon') || n.contains('tiec cuoi')) {
          return 'Tiệc cưới';
        }
        final b = lineWith(RegExp(r'^sinh nhat'));
        if (b != null) return b;
        return _prominent(doc) ?? 'Lời mời';
      default:
        return kvTitle() ?? _prominent(doc) ?? 'Sự kiện';
    }
  }

  /// Dòng nổi bật nhất: chữ to nhất nếu có toạ độ, không thì dòng đầu đủ nghĩa.
  String? _prominent(DocText doc, {RegExp? exclude}) {
    bool ok(DocLine l) {
      final k = norm(l.text);
      if (l.meta || _appTitles.hasMatch(k) || DocText.labelOf(l.text) != null) {
        return false;
      }
      if (exclude != null && exclude.hasMatch(k)) return false;
      if (RegExp(r'\d{1,2}[:/]\d{2}').hasMatch(k)) return false;
      if (RegExp(r'[a-z]').allMatches(k).length < 4) return false;
      return true;
    }

    final cands = doc.lines.where(ok).toList();
    if (cands.isEmpty) return null;
    if (cands.any((l) => l.height > 0)) {
      cands.sort((a, b) => b.height.compareTo(a.height));
    }
    final first = cands.first;
    var t = first.text.split('|').first.trim();
    bool caps(String x) =>
        x == x.toUpperCase() && RegExp(r'\p{Lu}', unicode: true).hasMatch(x);
    if (caps(t)) {
      // Tiêu đề in hoa bị xuống dòng ("ĐÊM NHẠC" / "CUỐI THU"): nối dòng kế nếu cũng in hoa.
      final i = doc.lines.indexOf(first);
      if (i >= 0 && i + 1 < doc.lines.length) {
        final next = doc.lines[i + 1].text.trim();
        if (caps(next) &&
            next.length <= 24 &&
            DocText.labelOf(next) == null &&
            !_appTitles.hasMatch(norm(next))) {
          t = '$t $next';
        }
      }
      t = _titleCase(t);
    }
    return t;
  }

  static String? _orgName(DocText doc) {
    for (final l in doc.lines) {
      final m = RegExp(
              r'((?:Nha khoa|Phòng khám|Bệnh viện|PHÒNG KHÁM|NHA KHOA|BỆNH VIỆN)[^\]–\-,.:\n]{2,40})')
          .firstMatch(l.text);
      if (m != null) {
        var t = m.group(1)!.trim();
        if (t == t.toUpperCase()) t = _titleCase(t);
        return t;
      }
    }
    return null;
  }

  String? _lockerPlace(DocText doc) {
    final m = RegExp(r'(tủ\s+[A-Z]\d{1,3}[^.]*?)(?:\.|$)', caseSensitive: false)
        .firstMatch(doc.joined.replaceAll('\n', ' '));
    if (m == null) return null;
    final t = m.group(1)!.split(RegExp(r'\.\s')).first;
    return t.length > 60 ? null : _sentenceCase(t);
  }

  String _tripTitle(DocText doc, String title, Place? dest) {
    if (dest == null) return title;
    final n = norm(doc.joined);
    if (_hotel.hasMatch(n)) return title;
    if (n.contains('chuyen bay') || n.contains('may bay')) {
      return '$title đi ${dest.name}';
    }
    if (n.contains('xe')) return 'Xe khách đi ${dest.name}';
    return 'Đi ${dest.name}';
  }

  /// Nơi: nhãn ("Rạp", "Điểm đón", "Nơi khám", "Địa điểm", "Khu vực"), "tại …" trong câu chính.
  String? _lifeLocation(DocText doc, DocType type, String quote) {
    final kv = doc.kv;
    final place = kv[LabelRole.place];
    final room = kv[LabelRole.room];
    String? pick;
    if (place != null && place.isNotEmpty) {
      pick = place.first;
      if (room != null &&
          room.isNotEmpty &&
          !norm(pick).contains(norm(room.first))) {
        final r = room.first;
        pick = '$pick – ${RegExp(r'^\d+$').hasMatch(r) ? 'Cổng $r' : r}';
      }
    } else if (room != null && room.isNotEmpty) {
      final r = room.first;
      pick = RegExp(r'^\d+$').hasMatch(r)
          ? (type == DocType.appointment ? 'Phòng khám số $r' : 'Cổng $r')
          : r;
    }
    final at =
        RegExp(r'(?:^|\s)(?:tại|ở)\s+([^.;\n]{3,70})', caseSensitive: false);
    if (pick == null) {
      final m = at.firstMatch(quote);
      if (m != null) pick = m.group(1);
    }
    if (pick == null) {
      for (var i = 0; i < doc.lines.length && pick == null; i++) {
        final m = at.firstMatch(doc.lines[i].text);
        if (m == null) continue;
        pick = m.group(1);
        // Địa chỉ ở dòng kế ("Sảnh Mẫu Đơn · 45 đường Hoa Lan").
        if (i + 1 < doc.lines.length) {
          final next = doc.lines[i + 1].text.trim();
          if (RegExp(r'(đường|sảnh|tầng|phường|quận|số \d)',
                      caseSensitive: false)
                  .hasMatch(next) &&
              !_ignoreTimeWords.hasMatch(norm(next))) {
            pick = '$pick · $next';
          }
        }
      }
    }
    if (pick == null &&
        type == DocType.ticket &&
        _hotel.hasMatch(norm(doc.joined))) {
      for (var i = 0; i < doc.lines.length; i++) {
        if (!RegExp(r'^(khach san|resort|homestay)\b')
            .hasMatch(norm(doc.lines[i].text))) {
          continue;
        }
        final city = Places.findAll(
            doc.lines.skip(i).take(2).map((l) => l.text).join(' '));
        pick = city.isEmpty
            ? doc.lines[i].text
            : '${doc.lines[i].text} · ${city.first.name}';
        break;
      }
    }
    if (pick == null) {
      for (final l in doc.lines) {
        final m = RegExp(
                r'^((?:Trung tâm|Nhà hát|Nhà văn hóa|Nhà văn hoá|Sân vận động|Cung|Hội trường)\s+[^,.;|]{2,50})')
            .firstMatch(l.text.trim());
        if (m != null) {
          pick = m.group(1);
          break;
        }
      }
    }
    if (pick == null) {
      // "Nhà hàng Sen Vàng" trong lời mời không có chữ "tại".
      final m = RegExp(
              r'((?:Nhà hàng|Quán|Rạp|Trung tâm|Hội trường|Sảnh)\s+[^,.;\n|]{2,40})')
          .firstMatch(quote);
      if (m != null) pick = m.group(1);
    }
    if (pick == null) return null;
    pick = pick
        .replaceAll('|', ' – ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'[.,;]$'), '');
    return pick.length > 80 ? '${pick.substring(0, 78)}…' : pick;
  }

  static String _short(String t) =>
      t.replaceAll(RegExp(r'\s*–\s*nhận phòng$'), '');

  static String _sentenceCase(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    final lower = t == t.toUpperCase() ? t.toLowerCase() : t;
    return lower[0].toUpperCase() + lower.substring(1);
  }

  static String _titleCase(String s) => s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');

  static String _lowerFirst(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  /// Gộp mục trùng (cùng loại, cùng lúc): giữ tên dài hơn, nguồn đầu tiên (mục 10E).
  static List<DocItem> _dedupe(List<DocItem> items) {
    final out = <DocItem>[];
    for (final x in items) {
      final i = out.indexWhere((y) => y.kind == x.kind && y.start == x.start);
      if (i < 0) {
        out.add(x);
        continue;
      }
      final y = out[i];
      final better = _junkTitle(y.title) && !_junkTitle(x.title) ? x : y;
      out[i] = DocItem(
        kind: better.kind,
        title: better.title,
        start: better.start,
        end: better.end ?? x.end ?? y.end,
        location: y.location ?? x.location,
        place: y.place ?? x.place,
        confidence: y.confidence > x.confidence ? y.confidence : x.confidence,
        ask: better.ask,
        quote: y.quote,
        approximate: better.approximate,
      );
    }
    return out;
  }

  static bool _junkTitle(String t) {
    final n = norm(t);
    return n.length < 4 ||
        RegExp(r'^(khong|ok|da|u|vay|nha|dung)\b').hasMatch(n);
  }
}
