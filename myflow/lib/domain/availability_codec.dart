import 'dart:convert';

import 'models.dart';

/// Lịch bận/rảnh một tuần, ô nửa giờ từ 7h đến 22h: 7 × 30 = 210 bit (mục 17K).
class WeekAvailability {
  const WeekAvailability(this.weekStart, this.busy, this.level, this.expires);

  static const int startMin = 7 * 60;
  static const int endMin = 22 * 60;
  static const int step = 30;
  static const int slotsPerDay = (endMin - startMin) ~/ step;
  static const int totalSlots = 7 * slotsPerDay;

  final DateTime weekStart;
  final List<bool> busy;
  final int level; // 1 bận/rảnh, 2 làm mờ 1 giờ, 3 làm mờ 2 giờ
  final DateTime expires;

  bool isBusy(int day, int slot) => busy[day * slotsPerDay + slot];

  static DateTime slotStart(DateTime weekStart, int day, int slot) =>
      DateTime(weekStart.year, weekStart.month, weekStart.day + day, 0, startMin + slot * step);

  /// Rảnh trong cả khoảng [r]? Khoảng ngoài tuần coi như không biết → trả về false.
  bool isFree(TimeRange r) {
    var any = false;
    for (var d = 0; d < 7; d++) {
      for (var s = 0; s < slotsPerDay; s++) {
        final st = slotStart(weekStart, d, s);
        final cell = TimeRange(st, st.add(const Duration(minutes: step)));
        if (cell.overlaps(r)) {
          any = true;
          if (isBusy(d, s)) return false;
        }
      }
    }
    return any;
  }
}

class AvailabilityCodec {
  static const String prefix = 'MFW1.';

  /// Đổi danh sách giờ bận thành bit; [blurHours] > 0 gộp thành khối 1–2 giờ.
  static List<bool> busyBits(List<TimeRange> busy, DateTime weekStart, {int blurHours = 0}) {
    const n = WeekAvailability.slotsPerDay;
    final bits = List<bool>.filled(7 * n, false);
    for (var d = 0; d < 7; d++) {
      for (var s = 0; s < n; s++) {
        final st = WeekAvailability.slotStart(weekStart, d, s);
        final cell = TimeRange(st, st.add(const Duration(minutes: WeekAvailability.step)));
        bits[d * n + s] = busy.any((b) => b.overlaps(cell));
      }
    }
    if (blurHours > 0) {
      final g = blurHours * 60 ~/ WeekAvailability.step;
      for (var d = 0; d < 7; d++) {
        for (var s0 = 0; s0 < n; s0 += g) {
          var any = false;
          for (var s = s0; s < s0 + g && s < n; s++) {
            if (bits[d * n + s]) any = true;
          }
          for (var s = s0; s < s0 + g && s < n; s++) {
            bits[d * n + s] = any;
          }
        }
      }
    }
    return bits;
  }

  static String encode(List<bool> bits, DateTime weekStart, {int level = 1, int validDays = 7}) {
    final days =
        DateTime.utc(weekStart.year, weekStart.month, weekStart.day).difference(DateTime.utc(2020, 1, 1)).inDays;
    final bytes = <int>[1, (days >> 8) & 0xFF, days & 0xFF, level & 0xFF, validDays & 0xFF];
    for (var i = 0; i < bits.length; i += 8) {
      var b = 0;
      for (var j = 0; j < 8; j++) {
        if (i + j < bits.length && bits[i + j]) b |= (1 << (7 - j));
      }
      bytes.add(b);
    }
    var x = 0;
    for (final b in bytes) {
      x ^= b;
    }
    bytes.add(x);
    return prefix + base64Url.encode(bytes).replaceAll('=', '');
  }

  static WeekAvailability? decode(String code) {
    final c = code.trim();
    final idx = c.indexOf(prefix);
    if (idx < 0) return null;
    var body = c.substring(idx + prefix.length).split(RegExp(r'\s')).first;
    while (body.length % 4 != 0) {
      body += '=';
    }
    List<int> bytes;
    try {
      bytes = base64Url.decode(body);
    } catch (_) {
      return null;
    }
    const n = WeekAvailability.totalSlots;
    if (bytes.length != 5 + (n + 7) ~/ 8 + 1) return null;
    var x = 0;
    for (var i = 0; i < bytes.length - 1; i++) {
      x ^= bytes[i];
    }
    if (x != bytes.last) return null;
    final days = (bytes[1] << 8) | bytes[2];
    final weekStart = DateTime(2020, 1, 1 + days);
    final bits = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      final byte = bytes[5 + i ~/ 8];
      bits[i] = ((byte >> (7 - i % 8)) & 1) == 1;
    }
    return WeekAvailability(
        weekStart, bits, bytes[3], DateTime(weekStart.year, weekStart.month, weekStart.day + bytes[4]));
  }

  /// h(t) = tỷ lệ thành viên rảnh ở ô t (mục 17M).
  static List<double> heat(List<List<bool>> members) {
    final out = List<double>.filled(WeekAvailability.totalSlots, 0);
    if (members.isEmpty) return out;
    for (var i = 0; i < out.length; i++) {
      var free = 0;
      for (final m in members) {
        if (!m[i]) free++;
      }
      out[i] = free / members.length;
    }
    return out;
  }

  /// Gợi ý [count] khung dài [lenSlots] ô có nhiều người rảnh nhất, không trước [after].
  static List<TimeRange> suggest(List<double> heat, DateTime weekStart,
      {int lenSlots = 2, int count = 3, DateTime? after}) {
    const n = WeekAvailability.slotsPerDay;
    final cands = <MapEntry<TimeRange, double>>[];
    for (var d = 0; d < 7; d++) {
      for (var s = 0; s + lenSlots <= n; s++) {
        var score = 1.0;
        for (var k = 0; k < lenSlots; k++) {
          final h = heat[d * n + s + k];
          if (h < score) score = h;
        }
        final st = WeekAvailability.slotStart(weekStart, d, s);
        if (after != null && st.isBefore(after)) continue;
        final r = TimeRange(st, st.add(Duration(minutes: lenSlots * WeekAvailability.step)));
        cands.add(MapEntry(r, score));
      }
    }
    cands.sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.start.compareTo(b.key.start));
    final picked = <TimeRange>[];
    for (final c in cands) {
      if (picked.length >= count) break;
      if (picked.any((p) => p.overlaps(c.key))) continue;
      picked.add(c.key);
    }
    picked.sort((a, b) => a.start.compareTo(b.start));
    return picked;
  }
}
