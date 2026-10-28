import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/change_reconciler.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/occurrence.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

void main() {
  final ktl = CalEvent(
    id: 'ktl',
    kind: EventKind.klass,
    title: 'Kinh tế lượng',
    location: 'B1-305',
    start: DateTime(2026, 10, 5, 7, 0),
    end: DateTime(2026, 10, 5, 9, 30),
    weekly: true,
    until: DateTime(2027, 1, 1),
  );
  final vm = CalEvent(
    id: 'vm',
    kind: EventKind.klass,
    title: 'Kinh tế vi mô',
    start: DateTime(2026, 10, 7, 7, 0),
    end: DateTime(2026, 10, 7, 9, 30),
    weekly: true,
  );
  final parser = VnDateTimeParser();
  final r = ChangeReconciler();

  test('đổi phòng từ A sang B lấy phòng mới; không gộp hai môn cùng ngày', () {
    final notices = r.parseNotices(
        'Môn Kinh tế lượng ngày 29/10/2026 đổi từ phòng B1-305 sang phòng B2-402. Môn Marketing căn bản ngày 29/10/2026 đổi phòng sang C2-208.',
        DateTime(2026, 10, 28),
        parser);
    expect(notices, hasLength(2));
    expect(notices.map((n) => n.newLocation), ['B2-402', 'C2-208']);
    final cancelled = r.parseNotices(
        'Môn Kinh tế lượng ngày 29/10/2026 nghỉ học. Môn Marketing căn bản ngày 29/10/2026 nghỉ học.',
        DateTime(2026, 10, 28),
        parser);
    expect(cancelled, hasLength(2));
  });

  test('thông báo nghỉ khớp đúng buổi và đúng môn', () {
    final anchor = DateTime(2026, 10, 6, 20, 0);
    final n = r.parseNotice(
        'Lớp Kinh tế lượng thứ 2 tuần sau nghỉ học nhé', anchor, parser)!;
    expect(n.action, ChangeAction.cancel);
    final occ = expandOccurrences(
        [ktl, vm], const [], DateTime(2026, 10, 5), DateTime(2026, 10, 20));
    final res = r.reconcile(n, occ);
    expect(res.accepted, isTrue);
    expect(res.match!.event.id, 'ktl');
    expect(res.match!.start, DateTime(2026, 10, 12, 7, 0));

    final x = r.toException(n, res.match!, id: 'x1');
    final after = expandOccurrences(
        [ktl], [x], DateTime(2026, 10, 12), DateTime(2026, 10, 13));
    expect(after, isEmpty);
  });

  test('dời phòng giữ giờ, đổi địa điểm', () {
    final anchor = DateTime(2026, 10, 5, 6, 0);
    final n = r.parseNotice(
        'Kinh tế lượng thứ 2 tuần này đổi sang phòng B2-204', anchor, parser)!;
    expect(n.action, ChangeAction.move);
    expect(n.newLocation, 'B2-204');
    final occ = expandOccurrences(
        [ktl, vm], const [], DateTime(2026, 9, 28), DateTime(2026, 10, 13));
    final res = r.reconcile(n, occ);
    expect(res.match!.event.id, 'ktl');
    final x = r.toException(n, res.match!, id: 'x2');
    final after = expandOccurrences(
        [ktl], [x], DateTime(2026, 10, 5), DateTime(2026, 10, 6));
    expect(after.single.location, 'B2-204');
    expect(after.single.start, DateTime(2026, 10, 5, 7, 0));
    expect(after.single.changed, isTrue);
  });

  test('tin không phải thông báo đổi lịch thì bỏ qua', () {
    expect(r.parseNotice('Nhớ mang laptop', DateTime(2026, 10, 5), parser),
        isNull);
  });

  test('khi không đủ điểm tự khớp, trả ba buổi gợi ý theo điểm', () {
    final notice = r.parseNotice(
        'Lớp Kinh tế lượng thứ 2 tuần này đổi phòng B2-204',
        DateTime(2026, 10, 5),
        parser)!;
    final occ = expandOccurrences(
        [ktl, vm], const [], DateTime(2026, 10, 5), DateTime(2026, 10, 12));
    final choices = r.rank(notice, occ);
    expect(choices, hasLength(2));
    expect(choices.first.event.id, 'ktl');
  });

  test('một tin có dời phòng, nghỉ và học bù → ba thay đổi đúng buổi', () {
    final anchor = DateTime(2026, 10, 5, 8, 12);
    const text =
        'Kinh tế lượng: buổi thứ 2 hôm nay (5/10) chuyển sang phòng B2-402. '
        'Thứ 2 tuần sau (12/10) lớp nghỉ, học bù sáng CN 18/10, tiết 1-3, phòng N2-201.';
    final ns = r.parseNotices(text, anchor, parser);
    expect(ns.map((n) => n.action),
        [ChangeAction.move, ChangeAction.cancel, ChangeAction.extra]);
    expect(ns[0].newLocation, 'B2-402');
    expect(ns[1].date, DateTime(2026, 10, 12));
    expect(ns[2].date, DateTime(2026, 10, 18));
    expect(ns[2].newLocation, 'N2-201');

    final occ = expandOccurrences(
        [ktl, vm], const [], DateTime(2026, 9, 28), DateTime(2026, 10, 26));
    final cancel = r.reconcile(ns[1], occ);
    expect(cancel.accepted, isTrue);
    expect(cancel.match!.start, DateTime(2026, 10, 12, 7));
    final scores = r.table(ns[1], occ);
    expect(scores.first.sameDate, 1.0);
    expect(scores.first.total, greaterThan(scores[1].total));
  });
}
