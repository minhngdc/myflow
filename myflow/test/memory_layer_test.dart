import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/dataset_eval.dart';
import 'package:myflow/domain/doc_classifier.dart';
import 'package:myflow/domain/lunar_calendar.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/nudges.dart';
import 'package:myflow/domain/occurrence.dart';
import 'package:myflow/domain/streaks.dart';
import 'package:myflow/domain/week_load.dart';

void main() {
  group('Âm lịch (N7)', () {
    test('Tết Nguyên đán các năm', () {
      expect(LunarCalendar.toSolar(const LunarDate(1, 1, 2024)), DateTime(2024, 2, 10));
      expect(LunarCalendar.toSolar(const LunarDate(1, 1, 2025)), DateTime(2025, 1, 29));
      expect(LunarCalendar.toSolar(const LunarDate(1, 1, 2026)), DateTime(2026, 2, 17));
      expect(LunarCalendar.toSolar(const LunarDate(1, 1, 2027)), DateTime(2027, 2, 6));
    });

    test('Trung thu 2026 là 25/9; đổi qua lại khớp nhau', () {
      expect(LunarCalendar.toSolar(const LunarDate(15, 8, 2026)), DateTime(2026, 9, 25));
      expect(LunarCalendar.fromSolar(DateTime(2026, 9, 25)), const LunarDate(15, 8, 2026));
      final d = DateTime(2026, 10, 21);
      expect(LunarCalendar.toSolar(LunarCalendar.fromSolar(d)), d);
    });

    test('nhãn ngày âm', () {
      expect(LunarCalendar.label(const LunarDate(15, 7, 2026)), 'Rằm tháng 7');
      expect(LunarCalendar.label(const LunarDate(3, 1, 2026)), 'Mùng 3 tháng Giêng');
    });

    test('sự kiện lặp âm lịch rơi đúng ngày dương mỗi năm', () {
      final start = DateTime(2026, 2, 17, 18); // Mùng 1 Tết 2026
      final e = CalEvent(
          id: 'tet', kind: EventKind.event, title: 'Tết', start: start, end: start.add(const Duration(hours: 2)), lunar: true);
      final occ = expandOccurrences([e], const [], DateTime(2026, 1, 1), DateTime(2028, 1, 1));
      expect(occ.map((o) => o.start), [DateTime(2026, 2, 17, 18), DateTime(2027, 2, 6, 18)]);
    });
  });

  group('Streak (N2)', () {
    const a = PeriodMark.achieved;
    const m = PeriodMark.missed;
    const o = PeriodMark.open;
    const z = PeriodMark.paused;

    test('đếm kỳ đạt liên tiếp, giữ kỷ lục', () {
      final r = Streak.compute([a, a, m, a, a, a]);
      expect(r.current, 3);
      expect(r.best, 3);
      expect(Streak.compute([a, a, m, a], storedBest: 7).best, 7);
    });

    test('4 kỳ đạt được 1 lần nghỉ miễn đứt, giữ tối đa 1', () {
      final r = Streak.compute([a, a, a, a, m, a]);
      expect(r.current, 5);
      expect(r.freezes, 0);
      expect(Streak.compute([a, a, a, a, a, a, a, a]).freezes, 1);
    });

    test('hai kỳ trượt liền: một kỳ dùng lần nghỉ, kỳ sau đứt chuỗi', () {
      final r = Streak.compute([a, a, a, a, a, m, m, a, a, a, o]);
      expect(r.current, 3);
      expect(r.best, 5);
    });

    test('kỳ nghỉ tự đánh dấu và kỳ đang mở không làm đứt chuỗi', () {
      final r = Streak.compute([a, a, z, a, o]);
      expect(r.current, 3);
      expect(r.currentDone, isFalse);
      expect(Streak.compute([a, m]).brokeLast, isTrue);
    });

    test('Hộp duyệt sạch: tuần đạt khi có từ 5/7 ngày', () {
      final monday = DateTime(2026, 10, 5);
      final days = {for (var i = 0; i < 5; i++) Streak.dayKey(monday.add(Duration(days: i)))};
      final marks = Streak.inboxWeeks(
          cleanDays: days, pausedWeeks: const {}, since: monday, now: DateTime(2026, 10, 14, 9));
      expect(marks, [a, o]);
      final four = days.take(4).toSet();
      expect(Streak.inboxWeeks(cleanDays: four, pausedWeeks: const {}, since: monday, now: DateTime(2026, 10, 14)),
          [m, o]);
    });

    test('ngày đạt: không còn mục chờ duyệt quá 24 giờ (nhận hay bỏ như nhau)', () {
      final now = DateTime(2026, 10, 15, 10);
      Extraction x(DateTime at) =>
          Extraction(id: 'x', sourceId: 's', kind: 'event', payload: const {}, confidence: 0.9, createdAt: at);
      expect(Streak.inboxCleanNow([x(now.subtract(const Duration(hours: 3)))], now), isTrue);
      expect(Streak.inboxCleanNow([x(now.subtract(const Duration(hours: 30)))], now), isFalse);
    });

    test('Hội gặp đều: tháng đạt khi có buổi hẹn đã chốt và đã qua', () {
      final marks = Streak.meetMonths(
        meetings: [DateTime(2026, 8, 10), DateTime(2026, 9, 12), DateTime(2026, 10, 30)],
        pausedMonths: const {},
        since: DateTime(2026, 8, 1),
        now: DateTime(2026, 10, 21),
      );
      expect(marks, [a, a, o]);
    });
  });

  group('Nhắc "lâu chưa gặp" (N1)', () {
    Occurrence meet(String team, DateTime at) {
      final e = CalEvent(
          id: '$team${at.millisecondsSinceEpoch}',
          kind: EventKind.meeting,
          title: 'Gặp',
          start: at,
          end: at.add(const Duration(hours: 2)),
          teamId: team);
      return Occurrence(e, e.start, e.end, null);
    }

    final now = DateTime(2026, 10, 21, 10);
    const t1 = Team(id: 'c3', name: 'Hội bạn cấp 3');
    const t2 = Team(id: 'mkt', name: 'Nhóm Marketing');

    test('quá 30 ngày chưa gặp thì nhắc; có buổi hẹn sắp tới thì thôi', () {
      final list = Nudges.due([t1, t2], [meet('c3', DateTime(2026, 9, 4)), meet('mkt', DateTime(2026, 10, 15))], now);
      expect(list.single.team.id, 'c3');
      expect(list.single.gapDays, 47);
      final withNext = Nudges.due([t1], [meet('c3', DateTime(2026, 9, 4)), meet('c3', DateTime(2026, 10, 25))], now);
      expect(withNext, isEmpty);
    });

    test('từ 3 buổi trở lên thì theo nhịp trung bình của nhóm; tắt được từng nhóm', () {
      final past = [DateTime(2026, 9, 1), DateTime(2026, 9, 11), DateTime(2026, 9, 21)];
      expect(Nudges.thresholdFor(past, 30), 10);
      final list = Nudges.due([t1], past.map((d) => meet('c3', d)).toList(), now);
      expect(list.single.thresholdDays, 10);
      expect(Nudges.due([t1], past.map((d) => meet('c3', d)).toList(), now, off: {'c3'}), isEmpty);
    });
  });

  group('Tuần nhẹ hay nặng (N5)', () {
    final monday = DateTime(2026, 10, 12);
    TimeRange r(int d, int sh, int eh) =>
        TimeRange(DateTime(2026, 10, 12 + d, sh), DateTime(2026, 10, 12 + d, eh));

    test('load_d = giờ bận trong 7h–22h / 15 giờ; gộp khoảng chồng nhau', () {
      final w = WeekLoad.of([r(0, 8, 12), r(0, 10, 14), r(0, 5, 6)], monday);
      expect(w.days.first.busyMin, 6 * 60);
      expect(w.days.first.load, closeTo(0.4, 1e-9));
    });

    test('tuần nặng khi có từ 3 ngày trên 60%; ngày rảnh nhất', () {
      final heavy = WeekLoad.of([r(0, 7, 17), r(1, 7, 17), r(3, 8, 18)], monday);
      expect(heavy.heavy, isTrue);
      expect(heavy.level, 'nặng');
      expect(heavy.lightest(from: DateTime(2026, 10, 14)).day, DateTime(2026, 10, 14));
      expect(WeekLoad.of([r(0, 7, 17)], monday).heavy, isFalse);
    });
  });

  group('Bộ đo OCR trên ảnh mẫu (G1)', () {
    test('đọc nhãn CSV và đổi loại nhãn sang loại của app', () {
      final rows = parseLabels('file,loai,mon_hoac_tieu_de,thu,tiet_hoac_gio,phong,han,split,ghi_chu\n'
          'tkb_01.png,timetable,Tài chính doanh nghiệp,3,tiết 4-6,B2-402,,dev,tuan=1-15; chu_trong_anh=Tài chính DN\n');
      expect(rows.single.textInImage, 'Tài chính DN');
      expect(expectedDocType('poster_event'), DocType.event);
      expect(expectedDocType('shift_schedule'), DocType.shift);
    });

    test('phân biệt chữ đúng dấu, chỉ đúng khi bỏ dấu, và không thấy', () {
      expect(findIn('Phòng B2-402, tiết 4 - 6', 'B2-402'), FieldHit.exact);
      expect(findIn('Hạn nộp 23h59 ngày 18/10/2026', '23:59'), FieldHit.exact);
      expect(findIn('Kinh te luong', 'Kinh tế lượng'), FieldHit.loose);
      expect(findIn('Marketing', 'Quản trị học'), FieldHit.missing);
      expect(findIn('Ca 1 · 7:30', '07:30'), FieldHit.exact);
    });

    test('chấm một ảnh: loại đúng và đếm trường', () {
      final rows = parseLabels('file,loai,mon_hoac_tieu_de,thu,tiet_hoac_gio,phong,han,split,ghi_chu\n'
          'exam_01.png,exam,Kinh tế lượng,6,07:30,A1-302,,dev,\n');
      const text = 'LỊCH THI GIỮA KỲ\nKinh tế lượng  Ca 1  07:30  Phòng A1-302  SBD';
      final e = evaluateImage(file: 'exam_01.png', ocrText: text, rows: rows, classification: DocClassifier().classify(text));
      expect(e.typeOk, isTrue);
      expect(e.exact, e.fields.length);
    });

    test('nhãn thật trong docs/dataset đọc được và đủ cột', () {
      final f = File('docs/dataset/labels.csv');
      if (!f.existsSync()) return; // Bộ ảnh mẫu chưa có trên máy này.
      final rows = parseLabels(f.readAsStringSync());
      expect(rows, isNotEmpty);
      for (final r in rows) {
        expect(r.file, endsWith('.png'));
        expect(expectedDocType(r.type), isNot(DocType.other), reason: r.file);
        expect(['dev', 'test'], contains(r.split), reason: r.file);
      }
    });
  });
}
