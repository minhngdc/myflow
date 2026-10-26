// Tiện ích thời gian, Dart thuần (domain cũng dùng được).
const List<String> weekdayNames = ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'];

String two(int n) => n.toString().padLeft(2, '0');
String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String dm(DateTime d) => '${two(d.day)}/${two(d.month)}';
String dmy(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';
String weekdayName(DateTime d) => weekdayNames[d.weekday - 1];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Thứ 2 của tuần chứa [d].
DateTime startOfWeek(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Cộng ngày theo lịch (không lệch giờ khi đổi múi giờ).
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n, d.hour, d.minute);

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String minutesText(int m) {
  if (m < 60) return '$m phút';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h giờ' : '$h giờ $r phút';
}

/// Khoảng thời gian dài (quá hạn, còn bao lâu): từ 24 giờ trở lên đổi sang ngày, ví dụ "10 ngày", "1 ngày 5 giờ".
String spanText(int m) {
  if (m < 24 * 60) return minutesText(m);
  final d = m ~/ (24 * 60);
  final h = (m % (24 * 60)) ~/ 60;
  return d >= 3 || h == 0 ? '$d ngày' : '$d ngày $h giờ';
}

const List<String> weekdayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
String shortWeekday(DateTime d) => weekdayShort[d.weekday - 1];

/// "Hôm nay", "Ngày mai", "Hôm qua", hoặc "Thứ 4, 22/10".
String dayLabel(DateTime d, DateTime now) {
  final diff = dateOnly(d).difference(dateOnly(now)).inDays;
  if (diff == 0) return 'Hôm nay';
  if (diff == 1) return 'Ngày mai';
  if (diff == -1) return 'Hôm qua';
  return '${weekdayName(d)}, ${dm(d)}';
}

/// Ngày + giờ ngắn gọn: "Hôm nay 14:00", "Mai 09:45", "T6 24/10 · 14:00".
String whenLabel(DateTime d, DateTime now) {
  final diff = dateOnly(d).difference(dateOnly(now)).inDays;
  if (diff == 0) return 'Hôm nay ${hm(d)}';
  if (diff == 1) return 'Mai ${hm(d)}';
  if (diff == -1) return 'Hôm qua ${hm(d)}';
  return '${shortWeekday(d)} ${dm(d)} · ${hm(d)}';
}

/// Nhãn hạn bên phải dòng việc: "Hôm nay", "Mai", "T4", "22/10".
String dueShort(DateTime d, DateTime now) {
  final diff = dateOnly(d).difference(dateOnly(now)).inDays;
  if (diff == 0) return 'Hôm nay';
  if (diff == 1) return 'Mai';
  if (diff == -1) return 'Hôm qua';
  if (diff > 1 && diff < 7) return shortWeekday(d);
  return dm(d);
}

/// "còn 25 phút", "còn 2 giờ", "còn 3 ngày".
String untilText(int minutes) => 'còn ${spanText(minutes < 1 ? 1 : minutes)}';

/// Buổi trong ngày theo giờ bắt đầu.
String partOfDay(DateTime d) {
  final h = d.hour;
  if (h < 5) return 'Khuya';
  if (h < 11) return 'Sáng';
  if (h < 13) return 'Trưa';
  if (h < 18) return 'Chiều';
  if (h < 22) return 'Tối';
  return 'Khuya';
}

/// "Tối nay", "Sáng mai", "Tối Thứ 4, 22/10" (gợi ý giờ hẹn).
String slotDayLabel(DateTime d, DateTime now) {
  final diff = dateOnly(d).difference(dateOnly(now)).inDays;
  final day = diff == 0 ? 'nay' : (diff == 1 ? 'mai' : '${weekdayName(d)}, ${dm(d)}');
  return '${partOfDay(d)} $day';
}

/// Phút từ 0h → "07:00" (1440 → "24:00").
String hmMin(int m) => '${two(m ~/ 60)}:${two(m % 60)}';

/// [whenLabel] để đặt giữa câu: "hôm nay 14:00", "mai 09:45", nhưng giữ "T6 24/10 · 14:00".
String whenInline(DateTime d, DateTime now) {
  final s = whenLabel(d, now);
  return s.startsWith('T') || s.startsWith('C') ? s : s[0].toLowerCase() + s.substring(1);
}

/// Mốc 30 phút kế tiếp tính từ [now] (giờ mặc định khi tạo nhanh).
DateTime nextHalfHour(DateTime now) {
  final m = (now.hour * 60 + now.minute + 29) ~/ 30 * 30;
  return DateTime(now.year, now.month, now.day).add(Duration(minutes: m.clamp(0, 23 * 60 + 30)));
}
