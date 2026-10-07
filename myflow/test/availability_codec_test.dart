import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/availability_codec.dart';
import 'package:myflow/domain/models.dart';

void main() {
  final monday = DateTime(2026, 10, 5);

  test('mã hoá rồi giải mã giữ nguyên ô bận', () {
    final busy = [TimeRange(DateTime(2026, 10, 5, 7, 0), DateTime(2026, 10, 5, 8, 0))];
    final bits = AvailabilityCodec.busyBits(busy, monday);
    expect(bits[0], isTrue);
    expect(bits[1], isTrue);
    expect(bits[2], isFalse);
    final code = AvailabilityCodec.encode(bits, monday);
    expect(code.startsWith('MFW1.'), isTrue);
    final w = AvailabilityCodec.decode('Mã của mình: $code')!;
    expect(w.weekStart, monday);
    expect(w.busy, bits);
    expect(w.isFree(TimeRange(DateTime(2026, 10, 5, 9, 0), DateTime(2026, 10, 5, 10, 0))), isTrue);
    expect(w.isFree(TimeRange(DateTime(2026, 10, 5, 7, 30), DateTime(2026, 10, 5, 8, 30))), isFalse);
  });

  test('mã bị sửa thì không nhận', () {
    final code = AvailabilityCodec.encode(List<bool>.filled(WeekAvailability.totalSlots, false), monday);
    final broken = '${code.substring(0, code.length - 3)}AAA';
    expect(AvailabilityCodec.decode(broken), isNull);
  });

  test('làm mờ 1 giờ gộp ô bận nửa giờ thành cả giờ', () {
    final busy = [TimeRange(DateTime(2026, 10, 5, 7, 30), DateTime(2026, 10, 5, 8, 0))];
    final bits = AvailabilityCodec.busyBits(busy, monday, blurHours: 1);
    expect(bits[0], isTrue);
    expect(bits[1], isTrue);
  });

  test('gợi ý khung có nhiều người rảnh nhất', () {
    final a = AvailabilityCodec.busyBits([TimeRange(DateTime(2026, 10, 5, 7), DateTime(2026, 10, 5, 22))], monday);
    final heat = AvailabilityCodec.heat([a]);
    final s = AvailabilityCodec.suggest(heat, monday, lenSlots: 2, count: 1);
    expect(s.single.start.weekday, isNot(DateTime.monday));
  });
}
