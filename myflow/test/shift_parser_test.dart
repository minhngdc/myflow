import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/shift_parser.dart';

void main() {
  // Bảng ca tuần 12–18/10/2026: cột tên rộng 90px, mỗi cột ngày rộng 40px.
  final anchor = DateTime(2026, 10, 14, 9);
  OcrBlock b(String t, double x, double y, [double w = 30]) => OcrBlock(t, x, y, x + w, y + 14);
  double col(int i) => 100.0 + i * 50;

  final header = [
    b('Quán Mây · CN Q3', 0, 10, 90),
    for (var i = 0; i < 7; i++) b(['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'][i], col(i), 10),
  ];
  List<OcrBlock> row(String name, double y, List<String> cells) => [
        b(name, 0, y, 60),
        for (var i = 0; i < cells.length; i++)
          if (cells[i].isNotEmpty) b(cells[i], col(i), y, 20),
      ];

  final blocks = [
    ...header,
    ...row('An', 40, ['S', 'S', '–', 'C', 'T', '–', '–']),
    ...row('Minh', 70, ['–', 'T', 'T', '–', '–', 'S', 'C']),
    ...row('Lan', 100, ['C', 'C', '–', 'T', 'S', '–', 'S']),
  ];

  test('tên quán chứa "CN" không bị nhầm thành cột ngày', () {
    final p = ShiftTableParser();
    final t = p.table(blocks, anchor)!;
    expect(t.$1.length, 7);
    expect(t.$1.first.date, DateTime(2026, 10, 12));
    expect(t.$1.last.date, DateTime(2026, 10, 18));
    expect(t.$2.map((r) => r.label), ['An', 'Minh', 'Lan']);
  });

  test('chạm vào hàng của mình → đúng các ca của mình, đổi mã sang giờ', () {
    final p = ShiftTableParser();
    final (cols, rows) = p.table(blocks, anchor)!;
    final mine = p.rowAt(rows, 75)!;
    expect(rows[mine].label, 'Minh');
    final slots = p.parseRow(cols, rows[mine]);
    expect(slots.length, 4);
    expect(slots[0].start, DateTime(2026, 10, 13, 18));
    expect(slots[0].end, DateTime(2026, 10, 13, 22));
    expect(slots[2].start, DateTime(2026, 10, 17, 7));
    expect(slots[3].code, 'C');
  });

  test('tìm hàng theo tên dù khác dấu hoặc hoa thường', () {
    final p = ShiftTableParser();
    final (_, rows) = p.table(blocks, anchor)!;
    expect(p.findRowByName(rows, 'minh'), 1);
    expect(p.findRowByName(rows, 'Đức'), isNull);
  });

  test('khối gộp nhiều ô được tách theo bề rộng', () {
    final merged = [
      ...header,
      b('Huy', 0, 40, 60),
      b('T – – S C C T', col(0) - 5, 40, 340),
    ];
    final p = ShiftTableParser();
    final (cols, rows) = p.table(merged, anchor)!;
    final slots = p.parseRow(cols, rows.single);
    expect(slots.map((s) => s.date.day), [12, 15, 16, 17, 18]);
  });

  test('tiêu đề có ngày dd/mm thì lấy đúng ngày', () {
    final withDates = [
      for (var i = 0; i < 4; i++) b('T${i + 2} ${19 + i}/10', col(i), 10, 40),
      ...row('Minh', 40, ['S', '', 'C', '']),
    ];
    final p = ShiftTableParser();
    final (cols, rows) = p.table(withDates, anchor)!;
    expect(cols.first.date, DateTime(2026, 10, 19));
    expect(p.parseRow(cols, rows.single).map((s) => s.date.day), [19, 21]);
  });

  test('bảng mã ca sửa được, mã lạ hoặc ô trống bị bỏ qua', () {
    final c = ShiftCodeTable.decode('S=06:00-10:00, C=14:00-18:00');
    expect(c.lookup('s'), [360, 600]);
    expect(c.lookup('OFF'), isNull);
    expect(c.lookup('X'), isNull);
    expect(c.lookup('7h-11h'), [420, 660]);
    expect(ShiftCodeTable.decode(c.encode()).codes, c.codes);
    expect(ShiftCodeTable.decode('').codes.keys, ['S', 'C', 'T']);
  });
}
