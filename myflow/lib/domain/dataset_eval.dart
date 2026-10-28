// Đo OCR và phân loại trên bộ ảnh mẫu có nhãn (gate G1, RQ1). Dart thuần để kiểm thử được.
import 'doc_classifier.dart';
import 'doc_understanding.dart';
import 'text_normalize.dart';

/// Một dòng của docs/dataset/labels.csv.
class LabelRow {
  const LabelRow({
    required this.file,
    required this.type,
    required this.title,
    required this.weekday,
    required this.timeOrPeriod,
    required this.room,
    required this.due,
    required this.split,
    required this.note,
  });

  final String file;

  /// timetable | exam | change | deadline | poster_event | shift_change | shift_schedule | ticket | delivery |
  /// bill | appointment | invite.
  final String type;
  final String title;
  final String weekday;
  final String timeOrPeriod;
  final String room;
  final String due;

  /// dev (dùng để viết luật) | test (giữ riêng để đo).
  final String split;
  final String note;

  /// Chữ thật trong ảnh khi khác tên chuẩn ("chu_trong_anh=Tài chính DN").
  String? get textInImage {
    final m = RegExp(r'chu_trong_anh=([^;]+)').firstMatch(note);
    return m?.group(1)?.trim();
  }

  /// Giá trị một khoá trong ghi chú ("ngay=2026-10-17; …").
  String? noteValue(String key) => RegExp('(?:^|;\\s*)$key=([^;]+)').firstMatch(note)?.group(1)?.trim();

  /// Thời điểm chụp hoặc nhận ảnh (để hiểu "mai", "mốt"), nếu nhãn có ghi.
  DateTime? get anchorAt {
    final v = noteValue('anchor_at');
    return v == null ? null : DateTime.tryParse(v.replaceFirst(' ', 'T'));
  }

  /// Thời điểm bắt đầu kỳ vọng của mục: ngày ở cột hạn hoặc ghi chú "ngay=", giờ đầu tiên ở cột giờ.
  DateTime? get expectedStart {
    final hm = RegExp(r'(\d{1,2}):(\d{2})');
    final ymd = RegExp(r'(\d{4})-(\d{2})-(\d{2})');
    final d1 = ymd.firstMatch(due);
    if (d1 != null) {
      final t = hm.firstMatch(due);
      return DateTime(int.parse(d1.group(1)!), int.parse(d1.group(2)!), int.parse(d1.group(3)!),
          t == null ? 23 : int.parse(t.group(1)!), t == null ? 59 : int.parse(t.group(2)!));
    }
    final d = ymd.firstMatch(noteValue('ngay') ?? '');
    final t = hm.firstMatch(timeOrPeriod);
    if (d == null || t == null) return null;
    return DateTime(int.parse(d.group(1)!), int.parse(d.group(2)!), int.parse(d.group(3)!), int.parse(t.group(1)!),
        int.parse(t.group(2)!));
  }
}

/// Đọc CSV đơn giản (có hỗ trợ ô trong ngoặc kép).
List<LabelRow> parseLabels(String csv) {
  final lines = csv.replaceAll('\r', '').split('\n').where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty) return const [];
  final out = <LabelRow>[];
  for (final line in lines.skip(1)) {
    final c = _cells(line);
    while (c.length < 9) {
      c.add('');
    }
    out.add(LabelRow(
      file: c[0].trim(),
      type: c[1].trim(),
      title: c[2].trim(),
      weekday: c[3].trim(),
      timeOrPeriod: c[4].trim(),
      room: c[5].trim(),
      due: c[6].trim(),
      split: c[7].trim(),
      note: c.sublist(8).join(',').trim(),
    ));
  }
  return out;
}

List<String> _cells(String line) {
  final out = <String>[];
  final sb = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        sb.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (ch == ',' && !quoted) {
      out.add(sb.toString());
      sb.clear();
    } else {
      sb.write(ch);
    }
  }
  out.add(sb.toString());
  return out;
}

/// Loại ảnh trong nhãn → loại mà bộ phân loại của app trả về.
DocType expectedDocType(String labelType) => switch (labelType) {
      'timetable' => DocType.timetable,
      'exam' => DocType.exam,
      'deadline' => DocType.deadline,
      'change' || 'shift_change' => DocType.change,
      'shift_schedule' => DocType.shift,
      'poster_event' => DocType.event,
      'ticket' => DocType.ticket,
      'delivery' => DocType.delivery,
      'bill' => DocType.bill,
      'appointment' => DocType.appointment,
      'invite' => DocType.invite,
      _ => DocType.other,
    };

enum FieldHit { exact, loose, missing }

/// Một trường cần tìm trong chữ OCR.
class FieldCheck {
  const FieldCheck(this.name, this.expected, this.hit);
  final String name;
  final String expected;
  final FieldHit hit;
}

class ImageEval {
  const ImageEval({
    required this.file,
    required this.split,
    required this.expected,
    required this.predicted,
    required this.confidence,
    required this.fields,
    this.millis = 0,
    this.items = const [],
    this.itemsExpected = 0,
    this.itemsFound = 0,
  });
  final String file;
  final String split;
  final DocType expected;
  final DocType predicted;
  final double confidence;
  final List<FieldCheck> fields;
  final int millis;

  /// Mục bộ hiểu tài liệu trích được từ chữ OCR.
  final List<DocItem> items;

  /// Số dòng nhãn có ngày giờ cụ thể, và số dòng có mục trích ra đúng ngày giờ (sự kiện đúng hoàn toàn, RQ1).
  final int itemsExpected;
  final int itemsFound;

  bool get typeOk => expected == predicted;
  int get exact => fields.where((f) => f.hit == FieldHit.exact).length;
  int get loose => fields.where((f) => f.hit != FieldHit.missing).length;
}

/// So chữ OCR của một ảnh với các dòng nhãn của ảnh đó.
/// "exact": thấy đúng cả dấu (không phân biệt hoa thường, khoảng trắng); "loose": chỉ thấy khi bỏ dấu.
ImageEval evaluateImage({
  required String file,
  required String ocrText,
  required List<LabelRow> rows,
  required Classification classification,
  int millis = 0,
  List<DocItem> items = const [],
}) {
  final fields = <FieldCheck>[];
  final seen = <String>{};
  void check(String name, String value) {
    final v = value.trim();
    if (v.isEmpty || !seen.add('$name|${v.toLowerCase()}')) return;
    fields.add(FieldCheck(name, v, findIn(ocrText, v)));
  }

  for (final r in rows) {
    if (!r.title.startsWith('Lịch phân ca') && !r.title.startsWith('Đổi ca') && !r.title.startsWith('Ca ')) {
      final title = r.textInImage ?? r.title.split(' - ').first;
      check('Tên', title);
    }
    check('Phòng', r.room);
    for (final t in RegExp(r'\d{1,2}:\d{2}').allMatches(r.timeOrPeriod)) {
      check('Giờ', t.group(0)!);
    }
    final period = RegExp(r'tiết\s*(\d{1,2})\s*-\s*(\d{1,2})').firstMatch(r.timeOrPeriod);
    if (period != null) check('Tiết', '${period.group(1)}-${period.group(2)}');
    final d = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(r.due);
    if (d != null) check('Hạn', '${d.group(3)}/${d.group(2)}');
    final dt = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(r.due);
    if (dt != null) check('Giờ hạn', '${dt.group(1)}:${dt.group(2)}');
  }
  var expectedN = 0;
  var found = 0;
  for (final r in rows) {
    final want = r.expectedStart;
    if (want == null) continue;
    expectedN++;
    if (items.any((x) => x.start == want)) found++;
  }
  return ImageEval(
    file: file,
    split: rows.isEmpty ? '' : rows.first.split,
    expected: rows.isEmpty ? DocType.other : expectedDocType(rows.first.type),
    predicted: classification.type,
    confidence: classification.confidence,
    fields: fields,
    millis: millis,
    items: items,
    itemsExpected: expectedN,
    itemsFound: found,
  );
}

/// Tìm [value] trong [text]: đúng dấu, chỉ đúng khi bỏ dấu, hoặc không thấy.
/// Giờ "23:59" cũng khớp "23h59"; tiết "4-6" khớp "4 - 6", "4–6"; ngày "18/10" khớp "18/10/2026".
FieldHit findIn(String text, String value) {
  String squash(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[–—]'), '-')
      .replaceAllMapped(RegExp(r'(\d)\s*h\s*(\d{2})'), (m) => '${m.group(1)}:${m.group(2)}')
      .replaceAll(RegExp(r'\s*-\s*'), '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final t = squash(text);
  final v = squash(value);
  if (t.contains(v)) return FieldHit.exact;
  // Giờ có số 0 đầu: "07:30" khớp "7:30", "7h30".
  final noZero = v.replaceAllMapped(RegExp(r'\b0(\d):'), (m) => '${m.group(1)}:');
  if (noZero != v && t.contains(noZero)) return FieldHit.exact;
  if (norm(t).contains(norm(v)) || (noZero != v && norm(t).contains(norm(noZero)))) return FieldHit.loose;
  return FieldHit.missing;
}

/// Tổng hợp nhiều ảnh.
class EvalSummary {
  EvalSummary(this.items);
  final List<ImageEval> items;

  int get images => items.length;
  int get typeOk => items.where((e) => e.typeOk).length;
  int get fields => items.fold(0, (s, e) => s + e.fields.length);
  int get exact => items.fold(0, (s, e) => s + e.exact);
  int get loose => items.fold(0, (s, e) => s + e.loose);
  double get exactRate => fields == 0 ? 0 : exact / fields;
  double get looseRate => fields == 0 ? 0 : loose / fields;
  double get typeRate => images == 0 ? 0 : typeOk / images;
  int get avgMillis => images == 0 ? 0 : items.fold(0, (s, e) => s + e.millis) ~/ images;
  int get eventsExpected => items.fold(0, (s, e) => s + e.itemsExpected);
  int get eventsFound => items.fold(0, (s, e) => s + e.itemsFound);
  double get eventRate => eventsExpected == 0 ? 0 : eventsFound / eventsExpected;

  /// Độ đúng loại theo từng loại nhãn: loại → (đúng, tổng).
  Map<DocType, (int, int)> get byType {
    final m = <DocType, (int, int)>{};
    for (final e in items) {
      final cur = m[e.expected] ?? (0, 0);
      m[e.expected] = (cur.$1 + (e.typeOk ? 1 : 0), cur.$2 + 1);
    }
    return m;
  }
}
