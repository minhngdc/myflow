import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/availability_codec.dart';
import 'package:myflow/domain/meet_suggester.dart';
import 'package:myflow/domain/models.dart';

void main() {
  final monday = DateTime(2026, 10, 5);
  final now = DateTime(2026, 10, 5, 8); // thứ Hai 8h

  WeekAvailability code(List<TimeRange> busy, {int ws = 7 * 60, int we = 23 * 60}) => AvailabilityCodec.decode(
      AvailabilityCodec.encode(AvailabilityCodec.busyBits(busy, monday), monday, windowStart: ws, windowEnd: we))!;

  int startMin(SlotSuggestion s) => s.range.start.hour * 60 + s.range.start.minute;
  int endMin(SlotSuggestion s) {
    final e = s.range.end.hour * 60 + s.range.end.minute;
    return e == 0 ? 24 * 60 : e;
  }

  test('không bao giờ gợi ý giờ nghỉ 23h–6h dù cả nhóm rảnh cả ngày', () {
    for (final preset in MeetPreset.all) {
      final s = MeetSuggester.suggest(preset: preset, now: now, myBusy: const [], others: [code(const [])]);
      expect(s, isNotEmpty, reason: preset.label);
      for (final x in s) {
        expect(startMin(x), greaterThanOrEqualTo(6 * 60), reason: preset.label);
        expect(endMin(x), lessThanOrEqualTo(23 * 60), reason: preset.label);
      }
    }
  });

  test('họp, làm việc: chỉ ngày thường trong 8h–18h', () {
    final s = MeetSuggester.suggest(preset: MeetPreset.of(MeetPurpose.work), now: now, myBusy: const [], count: 10);
    for (final x in s) {
      expect(x.range.start.weekday, lessThanOrEqualTo(DateTime.friday));
      expect(startMin(x), greaterThanOrEqualTo(8 * 60));
      expect(endMin(x), lessThanOrEqualTo(18 * 60));
    }
  });

  test('bật tính cả khuya thì đi chơi được gợi ý tới 24h, không quá', () {
    // Ai cũng bận tới 22h mọi ngày: chỉ còn khung khuya.
    final busy = [for (var d = 0; d < 7; d++) TimeRange(DateTime(2026, 10, 5 + d, 6), DateTime(2026, 10, 5 + d, 22))];
    final off = MeetSuggester.suggest(
        preset: MeetPreset.of(MeetPurpose.hangout), now: now, myBusy: busy, others: [code(busy)], minutes: 60);
    expect(off.every((x) => endMin(x) <= 23 * 60), isTrue);
    final on = MeetSuggester.suggest(
        preset: MeetPreset.of(MeetPurpose.hangout),
        now: now,
        myBusy: busy,
        others: [code(busy, we: 24 * 60)],
        minutes: 60,
        lateNight: true);
    expect(on, isNotEmpty);
    expect(on.any((x) => endMin(x) > 23 * 60), isTrue);
    expect(on.every((x) => endMin(x) <= 24 * 60 && startMin(x) >= 22 * 60), isTrue);
  });

  test('chỉ gợi ý trong giao giờ nhận hẹn của mọi người', () {
    final s = MeetSuggester.suggest(
      preset: MeetPreset.of(MeetPurpose.study),
      now: now,
      myBusy: const [],
      others: [code(const [], ws: 9 * 60, we: 20 * 60)],
      count: 10,
    );
    for (final x in s) {
      expect(startMin(x), greaterThanOrEqualTo(9 * 60));
      expect(endMin(x), lessThanOrEqualTo(20 * 60));
    }
  });

  test('ưu tiên khung cả nhóm rảnh, rồi tới giờ đẹp; không trùng lịch của mình', () {
    // Bạn kia bận cả buổi chiều thứ Ba; mình có lớp 9h–11h thứ Ba.
    final mine = [TimeRange(DateTime(2026, 10, 6, 9), DateTime(2026, 10, 6, 11))];
    final other = code([TimeRange(DateTime(2026, 10, 6, 13), DateTime(2026, 10, 6, 18))]);
    final s = MeetSuggester.suggest(
        preset: MeetPreset.of(MeetPurpose.study), now: now, myBusy: mine, others: [other], days: 2, count: 3);
    expect(s, isNotEmpty);
    expect(s.first.everyone, isTrue);
    for (final x in s) {
      expect(mine.any((b) => b.overlaps(x.range)), isFalse);
    }
    expect(s.where((x) => x.sweet).length, greaterThanOrEqualTo(2));
  });

  test('không gợi ý quá sát giờ hiện tại và chọn đa dạng trong ngày', () {
    final s = MeetSuggester.suggest(preset: MeetPreset.of(MeetPurpose.coffee), now: now, myBusy: const [], count: 6);
    expect(s.first.range.start.isBefore(now.add(const Duration(hours: 1))), isFalse);
    final perDay = <int, int>{};
    for (final x in s) {
      perDay[x.range.start.day] = (perDay[x.range.start.day] ?? 0) + 1;
    }
    expect(perDay.values.every((n) => n <= 2), isTrue);
    for (var i = 0; i < s.length; i++) {
      for (var j = i + 1; j < s.length; j++) {
        expect(s[i].range.overlaps(s[j].range), isFalse);
      }
    }
  });
}
