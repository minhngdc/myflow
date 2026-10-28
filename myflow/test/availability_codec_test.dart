import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/availability_codec.dart';
import 'package:myflow/domain/models.dart';

void main() {
  final monday = DateTime(2026, 10, 5);
  // Ô 0 là 6:00, ô 2 là 7:00 (lưới 6h–24h).
  const at7 = 2;

  test('mã hoá rồi giải mã giữ nguyên ô bận và giờ nhận hẹn', () {
    final busy = [TimeRange(DateTime(2026, 10, 5, 7, 0), DateTime(2026, 10, 5, 8, 0))];
    final bits = AvailabilityCodec.busyBits(busy, monday);
    expect(bits[at7], isTrue);
    expect(bits[at7 + 1], isTrue);
    expect(bits[at7 + 2], isFalse);
    final code = AvailabilityCodec.encode(bits, monday, windowStart: 8 * 60, windowEnd: 22 * 60);
    expect(code.startsWith('MFW2.'), isTrue);
    final w = AvailabilityCodec.decode('Mã của mình: $code')!;
    expect(w.weekStart, monday);
    expect(w.busy, bits);
    expect(w.windowStart, 8 * 60);
    expect(w.windowEnd, 22 * 60);
    expect(w.isFree(TimeRange(DateTime(2026, 10, 5, 9, 0), DateTime(2026, 10, 5, 10, 0))), isTrue);
    expect(w.isFree(TimeRange(DateTime(2026, 10, 5, 7, 30), DateTime(2026, 10, 5, 8, 30))), isFalse);
  });

  test('lưới mới phủ tới 24h: biết được 22h–24h', () {
    final busy = [TimeRange(DateTime(2026, 10, 6, 22, 30), DateTime(2026, 10, 6, 23, 30))];
    final w = AvailabilityCodec.decode(AvailabilityCodec.encode(AvailabilityCodec.busyBits(busy, monday), monday))!;
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 6, 21, 0), DateTime(2026, 10, 6, 22, 0))), isTrue);
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 6, 22, 0), DateTime(2026, 10, 6, 23, 0))), isFalse);
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 6, 23, 30), DateTime(2026, 10, 7, 0, 0))), isTrue);
    // Đêm không có trong mã: không biết.
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 6, 2, 0), DateTime(2026, 10, 6, 3, 0))), isNull);
  });

  test('vẫn đọc được mã MFW1 cũ (7h–22h), ô ngoài khoảng đó là không biết', () {
    // Dựng mã MFW1: 210 bit, ô đầu (7:00) bận.
    final old = List<bool>.filled(210, false)..[0] = true;
    final days = DateTime.utc(2026, 10, 5).difference(DateTime.utc(2020, 1, 1)).inDays;
    final bytes = <int>[1, (days >> 8) & 0xFF, days & 0xFF, 1, 7];
    for (var i = 0; i < old.length; i += 8) {
      var b = 0;
      for (var j = 0; j < 8; j++) {
        if (i + j < old.length && old[i + j]) b |= (1 << (7 - j));
      }
      bytes.add(b);
    }
    bytes.add(bytes.fold<int>(0, (x, b) => x ^ b));
    final code = 'MFW1.${base64Url.encode(bytes).replaceAll('=', '')}';
    final w = AvailabilityCodec.decode(code)!;
    expect(w.weekStart, monday);
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 5, 7), DateTime(2026, 10, 5, 7, 30))), isFalse);
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 5, 9), DateTime(2026, 10, 5, 10))), isTrue);
    expect(w.freeAt(TimeRange(DateTime(2026, 10, 5, 22), DateTime(2026, 10, 5, 23))), isNull);
    expect(AvailabilityCodec.extract('chép giúp: $code nhé'), code);
  });

  test('mã bị sửa thì không nhận', () {
    final code = AvailabilityCodec.encode(List<bool>.filled(WeekAvailability.totalSlots, false), monday);
    final broken = '${code.substring(0, code.length - 3)}AAA';
    expect(AvailabilityCodec.decode(broken), isNull);
  });

  test('làm mờ 1 giờ gộp ô bận nửa giờ thành cả giờ', () {
    final busy = [TimeRange(DateTime(2026, 10, 5, 7, 30), DateTime(2026, 10, 5, 8, 0))];
    final bits = AvailabilityCodec.busyBits(busy, monday, blurHours: 1);
    expect(bits[at7], isTrue);
    expect(bits[at7 + 1], isTrue);
  });
}
