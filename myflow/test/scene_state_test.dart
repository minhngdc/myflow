import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/scene_state.dart';
import 'package:myflow/domain/streaks.dart';
import 'package:myflow/domain/week_load.dart';

void main() {
  // Thứ Năm 15/10/2026 10:20 (giờ giả lập của prototype), tuần 12–18/10.
  final now = DateTime(2026, 10, 15, 10, 20);
  final monday = DateTime(2026, 10, 12);

  WeekLoad loads(List<double> xs) =>
      WeekLoad([for (var i = 0; i < 7; i++) DayLoad(DateTime(2026, 10, 12 + i), (xs[i] * 900).round(), 900)]);

  WeekMetrics metrics({
    List<double> load = const [.62, .48, .38, .78, .74, .70, .42],
    double theta = .6,
    double? chronic = .415,
    int weeks = 5,
    int items = 18,
    int days = 40,
    int dues3 = 2,
    int dues7 = 3,
  }) =>
      WeekMetrics(
        load: loads(load),
        theta: theta,
        chronic: chronic,
        weeksOfData: weeks,
        items: items,
        daysUsing: days,
        dues3: dues3,
        dues7: dues7,
        dueTitles: const ['Thi KTL T7 17/10', 'Bài tập KTL CN 18/10'],
      );

  Occurrence occ(EventKind kind, DateTime s, DateTime e, {String title = 'x', String? place, String? team}) {
    final ev = CalEvent(id: '$kind$s', kind: kind, title: title, start: s, end: e, place: place, teamId: team);
    return Occurrence(ev, s, e, null);
  }

  final daLat = occ(EventKind.trip, DateTime(2026, 10, 22, 21, 30), DateTime(2026, 10, 23, 4, 30),
      title: 'Xe khách đi Đà Lạt', place: 'Đà Lạt');

  group('phép đo tuần (10K2)', () {
    test('ví dụ trong tài liệu: 4 ngày > 0,6 và dồn hạn → Chiến; R = 1,42 chưa đủ 1,5', () {
      final m = metrics();
      expect(m.average, closeTo(0.589, 0.002));
      expect(m.heavyDays, 4);
      expect(m.heavyAbsolute, isTrue);
      expect(m.dueCluster, isTrue);
      expect(m.ratio, closeTo(1.42, 0.01));
      expect(m.heavyRelative, isFalse);
      expect(m.heavy, isTrue);
    });

    test('chưa đủ dữ liệu (dưới 3 mục) thì không đoán nặng/nhẹ cả tuần; dồn hạn vẫn là căn cứ', () {
      expect(metrics(items: 2, dues3: 0).heavy, isFalse);
      expect(metrics(items: 2, dues3: 0, load: const [.1, .1, .1, .1, .1, .1, .1]).light, isFalse);
      final r = SceneEngine.compute(now: now, m: metrics(items: 2, dues3: 0), upcoming: const [], home: 'ban_hoc');
      expect(r.mood, SceneMood.normal);
      expect(r.why.first.matched, isFalse);
      expect(r.say, contains('Thêm vài lịch'));
      // A14: người mới (1 ngày dùng app) mà dồn hạn hoặc tuần dày lịch vẫn thấy "Chiến".
      expect(SceneEngine.compute(now: now, m: metrics(items: 1, days: 1), upcoming: const [], home: '').mood,
          SceneMood.busy);
      expect(SceneEngine.compute(now: now, m: metrics(days: 1, dues3: 0), upcoming: const [], home: '').mood,
          SceneMood.busy);
    });

    test('điều kiện tương đối chỉ xét khi có từ 3 tuần dữ liệu', () {
      final m = metrics(load: const [.3, .3, .3, .3, .3, .3, .3], chronic: .15, weeks: 2, dues3: 0);
      expect(m.ratio, isNull);
      expect(m.heavy, isFalse);
      expect(metrics(load: const [.3, .3, .3, .3, .3, .3, .3], chronic: .15, weeks: 3, dues3: 0).heavy, isTrue);
    });

    test('nút "Không nặng vậy" dịch θ +0,05, kẹp trong 0,45–0,75', () {
      expect(WeekMetrics.adjustTheta(.6, 'lighter'), .65);
      expect(WeekMetrics.adjustTheta(.6, 'heavier'), .55);
      expect(WeekMetrics.adjustTheta(.75, 'lighter'), .75);
      expect(WeekMetrics.adjustTheta(.45, 'heavier'), .45);
      expect(WeekMetrics.adjustTheta(.6, 'ok'), .6);
    });

    test('θ riêng cao hơn làm tuần "nặng tuyệt đối" thành không', () {
      expect(metrics(theta: .75, dues3: 0).heavyAbsolute, isFalse);
    });
  });

  group('hàm trạng thái khung cảnh (10P)', () {
    test('Chiến + vé Đà Lạt trong 7 ngày → bong bóng mơ nền núi', () {
      final r = SceneEngine.compute(now: now, m: metrics(), upcoming: [daLat], home: 'ban_hoc');
      expect(r.mood, SceneMood.busy);
      expect(r.dream, SceneBg.mountain);
      expect(r.bg, SceneBg.desk);
      expect(r.say, 'Qua tuần này là tới Đà Lạt.');
      expect(r.why.where((w) => w.matched).length, greaterThanOrEqualTo(3));
    });

    test('thứ tự ưu tiên: đọc ảnh > đêm > đi chơi > chiến > hẹn hội > thong thả > bình thường', () {
      final m = metrics();
      expect(SceneEngine.compute(now: now, m: m, upcoming: const [], home: '', reading: true).mood, SceneMood.reading);
      expect(SceneEngine.compute(now: DateTime(2026, 10, 15, 23, 10), m: m, upcoming: const [], home: '').mood,
          SceneMood.night);
      final tomorrowTrip = occ(EventKind.trip, DateTime(2026, 10, 16, 6), DateTime(2026, 10, 16, 9), place: 'Vũng Tàu');
      final t = SceneEngine.compute(now: now, m: m, upcoming: [tomorrowTrip], home: '');
      expect(t.mood, SceneMood.trip);
      expect(t.bg, SceneBg.beach);
      final meet = occ(EventKind.meeting, DateTime(2026, 10, 15, 19), DateTime(2026, 10, 15, 21), team: 'mkt');
      final light = metrics(load: const [.1, .2, .1, .2, .1, .0, .0], dues3: 0, dues7: 0);
      final h = SceneEngine.compute(now: now, m: light, upcoming: [meet], home: '');
      expect(h.mood, SceneMood.meetup);
      expect(h.bg, SceneBg.cafe);
      expect(SceneEngine.compute(now: now, m: light, upcoming: const [], home: 'phong_tro').mood, SceneMood.chill);
      final normal = metrics(load: const [.4, .4, .4, .4, .4, .4, .4], dues3: 0, dues7: 1);
      expect(SceneEngine.compute(now: now, m: normal, upcoming: const [], home: '').mood, SceneMood.normal);
      // A14: thêm chuyến đi trong 7 ngày khi đang Chiến → Chiến và mơ.
      final dream = SceneEngine.compute(now: now, m: m, upcoming: [daLat], home: '');
      expect((dream.mood, dream.dream), (SceneMood.busy, SceneBg.mountain));
    });

    test('chống nhảy: đang Chiến, tải vừa giảm dưới θ nhưng trên θ − 0,1 thì vẫn Chiến', () {
      final m = metrics(load: const [.55, .58, .3, .57, .2, .1, .1], dues3: 0, dues7: 0);
      expect(m.heavy, isFalse);
      expect(m.stillHeavy, isTrue);
      final r = SceneEngine.compute(
          now: now, m: m, upcoming: const [], home: '', previous: (SceneMood.busy, DateTime(2026, 10, 14)));
      expect(r.mood, SceneMood.busy);
    });

    test('Chiến ↔ Thong thả đổi tối đa một lần mỗi ngày', () {
      final light = metrics(load: const [.1, .1, .1, .1, .1, .1, .1], dues3: 0, dues7: 0);
      final same = SceneEngine.compute(
          now: now, m: light, upcoming: const [], home: '', previous: (SceneMood.chill, DateTime(2026, 10, 15, 8)));
      expect(same.mood, SceneMood.chill);
      final heavyAgain = SceneEngine.compute(
          now: now, m: metrics(), upcoming: const [], home: '', previous: (SceneMood.chill, DateTime(2026, 10, 15, 8)));
      expect(heavyAgain.mood, SceneMood.chill, reason: 'cùng ngày đã đổi một lần');
      final nextDay = SceneEngine.compute(
          now: now, m: metrics(), upcoming: const [], home: '', previous: (SceneMood.chill, DateTime(2026, 10, 14, 8)));
      expect(nextDay.mood, SceneMood.busy);
    });
  });

  group('lửa streak (N2)', () {
    StreakResult s(int cur, {int best = 0, bool done = true, bool saved = false}) => StreakResult(
        current: cur, best: best < cur ? cur : best, freezes: 0, brokeLast: false, savedByFreezeLast: saved, currentDone: done);

    test('hình lửa theo độ dài chuỗi', () {
      expect(Flames.stage(s(1), daysLeft: 5, monthly: false), FlameStage.spark);
      expect(Flames.stage(s(3), daysLeft: 5, monthly: false), FlameStage.orange);
      expect(Flames.stage(s(12), daysLeft: 5, monthly: false), FlameStage.big);
      expect(Flames.stage(s(52), daysLeft: 5, monthly: false), FlameStage.blue);
      expect(Flames.stage(s(6), daysLeft: 9, monthly: true), FlameStage.big);
      expect(Flames.stage(s(12), daysLeft: 9, monthly: true), FlameStage.blue);
    });

    test('sắp hết kỳ mà chưa đạt → nhạt; đứt → than hồng còn kỷ lục; dùng lượt nghỉ → bó củi', () {
      expect(Flames.stage(s(3, done: false), daysLeft: 2, monthly: true), FlameStage.faint);
      expect(Flames.stage(s(0, best: 5), daysLeft: 3, monthly: false), FlameStage.ember);
      expect(Flames.stage(s(0), daysLeft: 3, monthly: false), FlameStage.none);
      expect(Flames.stage(s(4, saved: true), daysLeft: 3, monthly: false), FlameStage.logs);
    });

    test('mốc 4, 12, 26, 52 tuần; 3, 6, 12 tháng', () {
      expect(Flames.isMilestone(4, monthly: false), isTrue);
      expect(Flames.isMilestone(5, monthly: false), isFalse);
      expect(Flames.nextMilestone(3, monthly: false), 4);
      expect(Flames.nextMilestone(4, monthly: true), 6);
      expect(Flames.daysLeft(now, monthly: false), 3);
      expect(Flames.daysLeft(now, monthly: true), 16);
    });
  });

  test('ngày rảnh nhất dùng trong câu của Ghim', () {
    final r = SceneEngine.compute(now: now, m: metrics(), upcoming: const [], home: '');
    expect(r.say, 'Tuần này chiến! Chủ nhật là ngày thở.', reason: 'từ thứ Năm trở đi, CN 42% là ngày rảnh nhất');
    expect(monday.weekday, DateTime.monday);
  });
}
