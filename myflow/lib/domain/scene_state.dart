// Khung cảnh tuần (N8, mục 10P) và phép đo tuần có căn cứ (N5, mục 10K2). Dart thuần, tất định, có test.
import 'models.dart';
import 'places.dart';
import 'streaks.dart';
import 'week_load.dart';

/// Trạng thái nhân vật, xét từ trên xuống, dòng khớp đầu tiên thắng (bảng ở mục 7).
enum SceneMood { reading, night, trip, busy, meetup, chill, normal, celebrate, milestone }

String sceneMoodLabel(SceneMood m) => switch (m) {
      SceneMood.reading => 'Đọc ảnh',
      SceneMood.night => 'Đêm',
      SceneMood.trip => 'Đi chơi',
      SceneMood.busy => 'Chiến',
      SceneMood.meetup => 'Hẹn hội',
      SceneMood.chill => 'Thong thả',
      SceneMood.normal => 'Bình thường',
      SceneMood.celebrate => 'Ăn mừng',
      SceneMood.milestone => 'Mốc lửa',
    };

/// Nền khung cảnh: các Nền nhà người dùng chọn, cộng cảnh tự đổi theo dịp (quán khi hẹn hội, điểm đến khi đi chơi).
enum SceneBg { desk, office, room, cafe, beach, mountain, city, library, park, autumn, winter, abstract }

/// Nền nhà theo id đã lưu (nhận cả id bản cũ 'ban_hoc', 'van_phong', 'phong_tro').
SceneBg homeBg(String? id) => switch (id) {
      'van_phong' || 'office' => SceneBg.office,
      'phong_tro' || 'bedroom' => SceneBg.room,
      'library' => SceneBg.library,
      'park' => SceneBg.park,
      'autumn' => SceneBg.autumn,
      'winter' => SceneBg.winter,
      'gradient' => SceneBg.abstract,
      _ => SceneBg.desk,
    };

SceneBg placeBg(String? place) => switch (Places.byName(place)?.scene) {
      PlaceScene.mountain => SceneBg.mountain,
      PlaceScene.city => SceneBg.city,
      _ => SceneBg.beach, // không khớp điểm đến thì nền biển (mục 10P)
    };

/// Một dòng của bảng "Vì sao nhân vật thế này?": điều kiện và số liệu dẫn tới (nguyên tắc 2: mọi mục ghi rõ nguồn).
class WhyLine {
  const WhyLine(this.rule, this.detail, this.matched, {this.kind = 'load'});
  final String rule;
  final String detail;
  final bool matched;

  /// load | data | due | relative | trip | meetup | night
  final String kind;
}

/// Số đo một tuần (10K2).
class WeekMetrics {
  const WeekMetrics({
    required this.load,
    required this.theta,
    required this.chronic,
    required this.weeksOfData,
    required this.items,
    required this.daysUsing,
    required this.dues3,
    required this.dues7,
    required this.dueTitles,
  });

  final WeekLoad load;

  /// Ngưỡng ngày bận của riêng người dùng (mặc định 0,6, dịch ±0,05 mỗi lần sửa, kẹp 0,45–0,75).
  final double theta;

  /// Tải trung bình của 4 tuần trước (chỉ tính tuần có dữ liệu); null nếu chưa có.
  final double? chronic;
  final int weeksOfData;

  /// Số mục đã duyệt trong tuần (buổi, ca, hẹn, hạn, thi).
  final int items;
  final int daysUsing;

  /// Số hạn và lịch thi trong 3 và 7 ngày tới (đếm riêng, không quy ra giờ).
  final int dues3;
  final int dues7;
  final List<String> dueTitles;

  double get average => load.average;
  int get heavyDays => load.days.where((d) => d.load > theta).length;

  /// Tỉ lệ tải tuần này so với thường lệ (ý tưởng ACWR, chỉ để nói "bận hơn thường lệ").
  double? get ratio => (chronic == null || chronic! <= 0.01 || weeksOfData < 3) ? null : average / chronic!;

  /// Đủ dữ liệu để nói về độ bận cả tuần: từ 3 mục đã duyệt trong tuần. Không bắt chờ đủ 7 ngày dùng app, để
  /// người mới thêm một tuần dày lịch là thấy nhân vật đổi ngay (A14).
  bool get enoughData => items >= 3;
  bool get heavyAbsolute => heavyDays >= 3;

  /// Dồn hạn tự nó đã là căn cứ (có tên việc, có ngày), không cần đủ dữ liệu cả tuần.
  bool get dueCluster => dues3 >= 2;
  bool get heavyRelative => (ratio ?? 0) >= 1.5;
  bool get heavy => dueCluster || (enoughData && (heavyAbsolute || heavyRelative));
  bool get light => enoughData && average < 0.35 && dues7 == 0;

  /// Còn nặng khi thoát: biên 0,1 để không nhảy qua lại (quy tắc 4).
  bool get stillHeavy =>
      dues3 >= 2 ||
      (enoughData && (load.days.where((d) => d.load > theta - 0.1).length >= 3 || (ratio ?? 0) >= 1.4));

  /// Ngưỡng mới sau một lần người dùng sửa (quy tắc 6).
  static double adjustTheta(double theta, String label) {
    final t = switch (label) { 'lighter' => theta + 0.05, 'heavier' => theta - 0.05, _ => theta };
    return double.parse(t.clamp(0.45, 0.75).toStringAsFixed(2));
  }
}

/// Kết quả hàm trạng thái.
class SceneResult {
  const SceneResult({
    required this.mood,
    required this.bg,
    this.dream,
    this.trip,
    required this.why,
    required this.say,
  });
  final SceneMood mood;
  final SceneBg bg;

  /// Nền chuyến đi trong bong bóng suy nghĩ ("Chiến và mơ").
  final SceneBg? dream;
  final Occurrence? trip;
  final List<WhyLine> why;

  /// Câu của avatar (rỗng ở trạng thái Bình thường).
  final String say;
}

/// state = f(now, events, load, inbox, ocr_running) (mục 10P), kèm chống nhảy trạng thái (10K2, quy tắc 4).
class SceneEngine {
  /// [upcoming]: các lần diễn ra từ đầu hôm nay tới 8 ngày sau. [previous]: trạng thái lần trước và ngày đổi.
  static SceneResult compute({
    required DateTime now,
    required WeekMetrics m,
    required List<Occurrence> upcoming,
    required String home,
    bool reading = false,
    (SceneMood, DateTime)? previous,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrowEnd = today.add(const Duration(days: 2));
    final trips = upcoming.where((o) => o.event.kind == EventKind.trip && o.end.isAfter(now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final tripSoon = trips.where((o) => o.start.isBefore(tomorrowEnd)).firstOrNull;
    final tripWeek = trips.where((o) => o.start.isBefore(today.add(const Duration(days: 8)))).firstOrNull;
    final meetup = upcoming
        .where((o) =>
            o.event.kind == EventKind.meeting &&
            o.event.teamId != null &&
            o.start.year == now.year &&
            o.start.month == now.month &&
            o.start.day == now.day &&
            o.end.isAfter(now))
        .firstOrNull;
    final night = now.hour >= 23 || now.hour < 4;

    final why = <WhyLine>[
      WhyLine(
        'Đủ dữ liệu để đoán cả tuần (≥ 3 mục trong tuần)',
        '${m.items} mục đã duyệt tuần này · ${m.daysUsing} ngày dùng app',
        m.enoughData,
        kind: 'data',
      ),
      WhyLine(
        'Nặng tuyệt đối: từ 3 ngày bận trên ${(m.theta * 100).round()}% giờ thức',
        '${m.heavyDays} ngày${m.heavyDays == 0 ? '' : ': ${m.load.days.where((d) => d.load > m.theta).map((d) => _short(d.day)).join(', ')}'}',
        m.enoughData && m.heavyAbsolute,
      ),
      WhyLine(
        'Dồn hạn: từ 2 việc quá hạn, sắp hạn hoặc thi trong 3 ngày tới',
        m.dues3 == 0 ? 'Không có hạn hay thi trong 3 ngày tới' : m.dueTitles.take(3).join(' · '),
        m.dueCluster,
        kind: 'due',
      ),
      WhyLine(
        'Nặng tương đối: từ 1,5 lần mức thường lệ',
        m.ratio == null
            ? 'Cần từ 3 tuần dữ liệu mới so (đang có ${m.weeksOfData})'
            : 'Tuần này ${(m.average * 100).round()}% so với ${(m.chronic! * 100).round()}% trung bình 4 tuần trước '
                '(${m.ratio!.toStringAsFixed(2).replaceAll('.', ',')} lần)',
        m.enoughData && m.heavyRelative,
        kind: 'relative',
      ),
      WhyLine(
        tripWeek == null ? 'Không có chuyến đi trong 7 ngày tới' : 'Chuyến đi trong 7 ngày tới',
        tripWeek == null ? 'Chụp vé có điểm đến là nhân vật bắt đầu mơ về chuyến đi' : tripWeek.event.title,
        tripWeek != null,
        kind: 'trip',
      ),
      WhyLine(meetup == null ? 'Hôm nay không có buổi hẹn nhóm' : 'Hôm nay có buổi hẹn nhóm',
          meetup?.event.title ?? 'Chốt một buổi Hỏi giờ là nhân vật nâng ly', meetup != null,
          kind: 'meetup'),
    ];

    SceneMood mood;
    if (reading) {
      mood = SceneMood.reading;
    } else if (night) {
      mood = SceneMood.night;
    } else if (tripSoon != null) {
      mood = SceneMood.trip;
    } else if (m.heavy) {
      mood = SceneMood.busy;
    } else if (meetup != null) {
      mood = SceneMood.meetup;
    } else if (m.light) {
      mood = SceneMood.chill;
    } else {
      mood = SceneMood.normal;
    }

    // Chống nhảy: đang Chiến thì chỉ thoát khi không điều kiện nào còn khớp với biên 0,1;
    // Chiến ↔ Thong thả đổi tối đa một lần mỗi ngày.
    final prev = previous;
    if (prev != null && !reading && !night && tripSoon == null && meetup == null) {
      final (pm, at) = prev;
      final sameDay = at.year == now.year && at.month == now.month && at.day == now.day;
      if (pm == SceneMood.busy && mood != SceneMood.busy && m.stillHeavy) mood = SceneMood.busy;
      if (sameDay && ((pm == SceneMood.busy && mood == SceneMood.chill) || (pm == SceneMood.chill && mood == SceneMood.busy))) {
        mood = pm;
      }
    }

    final dream = mood == SceneMood.busy && tripWeek != null ? placeBg(tripWeek.event.place) : null;
    final bg = switch (mood) {
      SceneMood.trip => placeBg(tripSoon?.event.place),
      SceneMood.meetup => SceneBg.cafe,
      _ => homeBg(home),
    };
    final lightest = m.load.lightest(from: now);
    final say = switch (mood) {
      SceneMood.reading => 'Để mình đọc xíu…',
      SceneMood.night => 'Mai tính tiếp nha.',
      SceneMood.trip => 'Đi vui nha, lịch để mình giữ.',
      SceneMood.busy when dream != null => 'Qua tuần này là tới ${tripWeek!.event.place ?? 'chuyến đi'}.',
      SceneMood.busy => 'Tuần này chiến! ${_long(lightest.day)} là ngày thở.',
      SceneMood.meetup => 'Tối nay gặp hội nè.',
      SceneMood.chill => 'Tuần này thong thả nha.',
      SceneMood.celebrate => 'Xếp xong hết rồi!',
      SceneMood.milestone => 'Giữ lửa nha!',
      SceneMood.normal => m.enoughData ? 'Tuần này vừa sức, cứ từ từ nha.' : 'Thêm vài lịch là mình hiểu tuần của bạn.',
    };
    return SceneResult(
      mood: mood,
      bg: bg,
      dream: dream,
      trip: tripSoon ?? tripWeek,
      why: why,
      say: say,
    );
  }

  static String _short(DateTime d) => const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'][d.weekday - 1];
  static String _long(DateTime d) =>
      const ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'][d.weekday - 1];
}

/// Hình ngọn lửa (N2, bảng ở mục 7): hàm của độ dài chuỗi và số ngày còn lại trong kỳ.
enum FlameStage { none, spark, orange, big, blue, faint, logs, ember }

class Flames {
  /// [monthly]: Lửa hội (kỳ là tháng); ngược lại Hộp duyệt sạch (kỳ là tuần).
  static FlameStage stage(StreakResult s, {required int daysLeft, required bool monthly, bool pausedNow = false}) {
    if (s.current == 0) return s.best > 0 ? FlameStage.ember : FlameStage.none;
    if (pausedNow || s.savedByFreezeLast) return FlameStage.logs;
    if (!s.currentDone && daysLeft <= 2) return FlameStage.faint;
    final n = s.current;
    if (n >= (monthly ? 12 : 52)) return FlameStage.blue;
    if (n >= (monthly ? 6 : 12)) return FlameStage.big;
    if (n >= 3) return FlameStage.orange;
    return FlameStage.spark;
  }

  static const weekMilestones = {4, 12, 26, 52};
  static const monthMilestones = {3, 6, 12};

  static bool isMilestone(int n, {required bool monthly}) =>
      (monthly ? monthMilestones : weekMilestones).contains(n);

  /// Mốc kế tiếp để hiện "còn N kỳ nữa".
  static int nextMilestone(int n, {required bool monthly}) {
    final list = (monthly ? monthMilestones : weekMilestones).toList()..sort();
    for (final m in list) {
      if (m > n) return m;
    }
    return list.last;
  }

  /// Số ngày còn lại của kỳ hiện tại (tuần tính tới hết Chủ nhật, tháng tới hết tháng).
  static int daysLeft(DateTime now, {required bool monthly}) {
    final today = DateTime(now.year, now.month, now.day);
    if (monthly) return DateTime(now.year, now.month + 1, 1).difference(today).inDays - 1;
    return 7 - now.weekday;
  }
}
