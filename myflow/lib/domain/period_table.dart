/// Bảng giờ tiết: mỗi phần tử là [phút bắt đầu, phút kết thúc] tính từ 0h.
/// Mặc định chỉ là ví dụ; giờ tiết khác nhau giữa các trường nên người dùng sửa trong Cài đặt.
class PeriodTable {
  const PeriodTable(this.periods);
  final List<List<int>> periods;

  static PeriodTable defaults() => PeriodTable(_build());

  static List<List<int>> _build() {
    final out = <List<int>>[];
    void block(int start, int count) {
      var t = start;
      for (var i = 0; i < count; i++) {
        out.add([t, t + 50]);
        t += 50;
        if (i == 2) t += 10; // nghỉ giữa buổi
      }
    }

    block(7 * 60, 6); // tiết 1–6
    block(12 * 60 + 30, 6); // tiết 7–12
    block(18 * 60, 3); // tiết 13–15
    return out;
  }

  int? startOf(int period) => (period >= 1 && period <= periods.length) ? periods[period - 1][0] : null;
  int? endOf(int period) => (period >= 1 && period <= periods.length) ? periods[period - 1][1] : null;

  String encode() => periods.map((p) => '${p[0]}-${p[1]}').join(',');

  static PeriodTable decode(String s) {
    final list = <List<int>>[];
    for (final part in s.split(',')) {
      final ab = part.split('-');
      if (ab.length != 2) continue;
      final a = int.tryParse(ab[0].trim());
      final b = int.tryParse(ab[1].trim());
      if (a != null && b != null && b > a) list.add([a, b]);
    }
    return list.isEmpty ? PeriodTable.defaults() : PeriodTable(list);
  }
}
