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
