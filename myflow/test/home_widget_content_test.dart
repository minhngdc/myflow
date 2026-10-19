import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/data/app_data.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/services/home_widget_service.dart';

AppData _data(List<CalEvent> e) => AppData(
    events: e, exceptions: const [], tasks: const [], pending: const [], teams: const [], settings: const {});

void main() {
  final now = DateTime(2026, 3, 2, 8);

  test('widget hiện lớp kế tiếp kèm phòng', () {
    final c = widgetContent(
        _data([
          CalEvent(id: '1', kind: EventKind.klass, title: 'Giải tích', location: 'B1-203',
              start: DateTime(2026, 3, 2, 9), end: DateTime(2026, 3, 2, 11)),
        ]),
        now);
    expect(c.label, 'Lớp kế tiếp');
    expect(c.title, 'Giải tích');
    expect(c.place, contains('B1-203'));
  });

  test('widget hiện ca kế tiếp, bỏ qua sự kiện khác', () {
    final c = widgetContent(
        _data([
          CalEvent(id: '0', kind: EventKind.event, title: 'Tiệc',
              start: DateTime(2026, 3, 2, 8, 30), end: DateTime(2026, 3, 2, 9)),
          CalEvent(id: '1', kind: EventKind.shift, title: 'Ca sáng',
              start: DateTime(2026, 3, 3, 7), end: DateTime(2026, 3, 3, 12)),
        ]),
        now);
    expect(c.label, 'Ca kế tiếp');
    expect(c.title, 'Ca sáng');
  });

  test('không có gì sắp tới', () {
    expect(widgetContent(_data(const []), now).title, contains('Không có'));
  });
}
