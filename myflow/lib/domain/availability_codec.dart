import 'dart:convert';

import 'models.dart';

/// Lịch bận/rảnh một tuần, ô nửa giờ từ 6h đến 24h: 7 × 36 = 252 bit (mục 17K, mở rộng từ 7h–22h).
///
/// Lịch trong app vẫn đủ 24 giờ; lưới này chỉ là phần được chia sẻ với nhóm. Đêm 0h–6h không bao giờ
/// được gợi ý hẹn nên không cần gửi đi. Mã còn mang theo "giờ nhận hẹn" của người gửi để máy trưởng
/// nhóm chỉ gợi ý trong khung mọi người đều chấp nhận.
class WeekAvailability {
  const WeekAvailability(
    this.weekStart,
    this.busy,
    this.level,
    this.expires, {
    this.known,
    this.windowStart = defaultWindowStart,
    this.windowEnd = defaultWindowEnd,
  });

  static const int startMin = 6 * 60;
  static const int endMin = 24 * 60;
  static const int step = 30;
  static const int slotsPerDay = (endMin - startMin) ~/ step;
  static const int totalSlots = 7 * slotsPerDay;

  /// Giờ nhận hẹn mặc định khi người dùng chưa đặt.
  static const int defaultWindowStart = 7 * 60;
  static const int defaultWindowEnd = 23 * 60;

  final DateTime weekStart;
  final List<bool> busy;
  final int level; // 1 bận/rảnh, 2 làm mờ 1 giờ, 3 làm mờ 2 giờ
  final DateTime expires;

  /// Ô nào mã có thông tin (mã MFW1 cũ chỉ có 7h–22h). null là biết hết.
  final List<bool>? known;

  /// Giờ nhận hẹn của người gửi, tính bằng phút từ 0h.
  final int windowStart;
  final int windowEnd;

  bool isKnown(int index) => known == null || known![index];
  bool isBusy(int day, int slot) => busy[day * slotsPerDay + slot];

  static DateTime slotStart(DateTime weekStart, int day, int slot) =>
      DateTime(weekStart.year, weekStart.month, weekStart.day + day, 0, startMin + slot * step);

  /// Chỉ số ô chứa thời điểm [t] trong tuần bắt đầu [weekStart]; -1 nếu nằm ngoài lưới.
  static int indexOf(DateTime weekStart, DateTime t) {
    final day = DateTime(t.year, t.month, t.day).difference(DateTime(weekStart.year, weekStart.month, weekStart.day));
    final d = (day.inHours / 24).round();
    if (d < 0 || d > 6) return -1;
    final m = t.hour * 60 + t.minute;
    if (m < startMin || m >= endMin) return -1;
    return d * slotsPerDay + (m - startMin) ~/ step;
  }

  /// Rảnh trong cả khoảng [r]? Trả về null nếu có ô ngoài tuần, ngoài lưới hoặc mã không có thông tin.
  bool? freeAt(TimeRange r) {
    var t = r.start;
    var any = false;
    while (t.isBefore(r.end)) {
      final i = indexOf(weekStart, t);
      if (i < 0 || !isKnown(i)) return null;
      any = true;
      if (busy[i]) return false;
      // Nhảy tới đầu ô kế tiếp.
      final m = t.hour * 60 + t.minute;
      t = t.add(Duration(minutes: step - (m - startMin) % step));
    }
    return any ? true : null;
  }

  /// Như [freeAt] nhưng coi "không biết" là bận (dùng khi phải trả lời chắc chắn).
  bool isFree(TimeRange r) => freeAt(r) ?? false;

  /// Khoảng [r] có nằm trong giờ nhận hẹn của người này không.
  bool acceptsTime(TimeRange r) {
    final s = r.start.hour * 60 + r.start.minute;
    var e = r.end.hour * 60 + r.end.minute;
    if (e == 0 && r.end.isAfter(r.start)) e = 24 * 60;
    return s >= windowStart && e <= windowEnd;
  }
}

class AvailabilityCodec {
  static const String prefix = 'MFW2.';
  static const String legacyPrefix = 'MFW1.';
  static const List<String> prefixes = [prefix, legacyPrefix];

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

  static String encode(
    List<bool> bits,
    DateTime weekStart, {
    int level = 1,
    int validDays = 7,
    int windowStart = WeekAvailability.defaultWindowStart,
    int windowEnd = WeekAvailability.defaultWindowEnd,
  }) {
    final days =
        DateTime.utc(weekStart.year, weekStart.month, weekStart.day).difference(DateTime.utc(2020, 1, 1)).inDays;
    final bytes = <int>[
      2,
      (days >> 8) & 0xFF,
      days & 0xFF,
      level & 0xFF,
      validDays & 0xFF,
      (windowStart ~/ 30).clamp(0, 48),
      (windowEnd ~/ 30).clamp(0, 48),
    ];
    bytes.addAll(_pack(bits));
    bytes.add(_xor(bytes));
    return prefix + base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Tìm và giải mã MFW2 (mới) hoặc MFW1 (cũ, lưới 7h–22h) trong một đoạn chữ.
  static WeekAvailability? decode(String code) {
    final c = code.trim();
    for (final pf in prefixes) {
      final idx = c.indexOf(pf);
      if (idx < 0) continue;
      final bytes = _bytes(c.substring(idx + pf.length));
      if (bytes == null || bytes.isEmpty || _xor(bytes.sublist(0, bytes.length - 1)) != bytes.last) return null;
      return pf == prefix ? _decodeV2(bytes) : _decodeV1(bytes);
    }
    return null;
  }

  /// Chuỗi mã sạch (bỏ chữ xung quanh) để lưu.
  static String? extract(String text) {
    for (final pf in prefixes) {
      final idx = text.indexOf(pf);
      if (idx >= 0) return pf + text.substring(idx + pf.length).trim().split(RegExp(r'\s')).first;
    }
    return null;
  }

  static WeekAvailability? _decodeV2(List<int> bytes) {
    const n = WeekAvailability.totalSlots;
    if (bytes.length != 7 + (n + 7) ~/ 8 + 1) return null;
    final weekStart = DateTime(2020, 1, 1 + ((bytes[1] << 8) | bytes[2]));
    final bits = _unpack(bytes, 7, n);
    var ws = bytes[5] * 30;
    var we = bytes[6] * 30;
    if (we <= ws) {
      ws = WeekAvailability.defaultWindowStart;
      we = WeekAvailability.defaultWindowEnd;
    }
    return WeekAvailability(
        weekStart, bits, bytes[3], DateTime(weekStart.year, weekStart.month, weekStart.day + bytes[4]),
        windowStart: ws, windowEnd: we);
  }

  /// Mã cũ: 210 ô 7h–22h. Đặt vào lưới mới, các ô 6h–7h và 22h–24h coi là không biết.
  static WeekAvailability? _decodeV1(List<int> bytes) {
    const oldPerDay = 30;
    const oldTotal = 7 * oldPerDay;
    if (bytes.length != 5 + (oldTotal + 7) ~/ 8 + 1) return null;
    final weekStart = DateTime(2020, 1, 1 + ((bytes[1] << 8) | bytes[2]));
    final old = _unpack(bytes, 5, oldTotal);
    const n = WeekAvailability.slotsPerDay;
    const offset = (7 * 60 - WeekAvailability.startMin) ~/ WeekAvailability.step;
    final busy = List<bool>.filled(WeekAvailability.totalSlots, true);
    final known = List<bool>.filled(WeekAvailability.totalSlots, false);
    for (var d = 0; d < 7; d++) {
      for (var s = 0; s < oldPerDay; s++) {
        busy[d * n + s + offset] = old[d * oldPerDay + s];
        known[d * n + s + offset] = true;
      }
    }
    return WeekAvailability(
        weekStart, busy, bytes[3], DateTime(weekStart.year, weekStart.month, weekStart.day + bytes[4]),
        known: known, windowStart: 7 * 60, windowEnd: 22 * 60);
  }

  /// h(t) = tỷ lệ người rảnh ở ô t (mục 17M). Ô "không biết" tính là không rảnh.
  static List<double> heat(List<WeekAvailability> people) {
    final out = List<double>.filled(WeekAvailability.totalSlots, 0);
    if (people.isEmpty) return out;
    for (var i = 0; i < out.length; i++) {
      var free = 0;
      for (final w in people) {
        if (w.isKnown(i) && !w.busy[i]) free++;
      }
      out[i] = free / people.length;
    }
    return out;
  }

  static List<int> _pack(List<bool> bits) {
    final out = <int>[];
    for (var i = 0; i < bits.length; i += 8) {
      var b = 0;
      for (var j = 0; j < 8; j++) {
        if (i + j < bits.length && bits[i + j]) b |= (1 << (7 - j));
      }
      out.add(b);
    }
    return out;
  }

  static List<bool> _unpack(List<int> bytes, int offset, int n) =>
      List<bool>.generate(n, (i) => ((bytes[offset + i ~/ 8] >> (7 - i % 8)) & 1) == 1);

  static int _xor(List<int> bytes) {
    var x = 0;
    for (final b in bytes) {
      x ^= b;
    }
    return x;
  }

  static List<int>? _bytes(String rest) {
    var body = rest.split(RegExp(r'\s')).first;
    while (body.length % 4 != 0) {
      body += '=';
    }
    try {
      return base64Url.decode(body);
    } catch (_) {
      return null;
    }
  }
}
