import '../core/ids.dart';
import '../core/time_utils.dart';
import '../domain/availability_codec.dart';
import '../domain/models.dart';
import 'repo.dart';

/// Dữ liệu mẫu để app chạy được ngay và để demo. Gọi lại từ Cài đặt → Nạp lại dữ liệu mẫu.
Future<void> seedIfNeeded(Repo repo, {bool force = false}) async {
  final s = await repo.settings();
  if (!force && s['seeded'] == '1') return;

  await repo.transaction((repo) => _writeSeedData(repo, s));
}

Future<void> _writeSeedData(Repo repo, Map<String, String> settings) async {
  final monday = startOfWeek(DateTime.now());
  DateTime at(int day, int h, int m) => DateTime(monday.year, monday.month, monday.day + day, h, m);
  final until = at(7 * 15, 0, 0);

  Future<void> weekly(EventKind kind, String title, int day, int sh, int sm, int eh, int em, String? room) =>
      repo.insertEvent(CalEvent(
        id: newId(),
        kind: kind,
        title: title,
        location: room,
        start: at(day, sh, sm),
        end: at(day, eh, em),
        weekly: true,
        until: until,
      ));

  await weekly(EventKind.klass, 'Kinh tế lượng', 0, 7, 0, 9, 30, 'B1-305');
  await weekly(EventKind.klass, 'Marketing căn bản', 1, 12, 30, 15, 0, 'A.101');
  await weekly(EventKind.klass, 'Lập trình di động', 2, 7, 0, 9, 30, 'B2-204');
  await weekly(EventKind.klass, 'Tài chính doanh nghiệp', 3, 12, 30, 15, 0, 'N1-402');
  await weekly(EventKind.klass, 'Tiếng Anh thương mại', 4, 9, 40, 12, 10, 'B1-210');
  await weekly(EventKind.shift, 'Ca tối quán cà phê', 5, 17, 0, 22, 0, null);
  await repo.insertEvent(CalEvent(
    id: newId(),
    kind: EventKind.exam,
    title: 'Thi giữa kỳ Kinh tế lượng',
    location: 'N2-101',
    start: at(12, 8, 0),
    end: at(12, 9, 30),
  ));

  final now = DateTime.now();
  DateTime inDays(int d, int h, int m) => DateTime(now.year, now.month, now.day + d, h, m);
  final tasks = [
    TaskItem(id: newId(), title: 'Quiz Kinh tế lượng', due: inDays(1, 22, 0), estimateMin: 30, priority: 2),
    TaskItem(id: newId(), title: 'Nộp tiểu luận Marketing', due: inDays(2, 23, 59), estimateMin: 240, priority: 3),
    TaskItem(id: newId(), title: 'Bài tập Lập trình di động', due: inDays(4, 23, 59), estimateMin: 180, priority: 2),
    TaskItem(id: newId(), title: 'Đọc chương 3 Tài chính', due: inDays(6, 20, 0), estimateMin: 90, priority: 1),
  ];
  for (final t in tasks) {
    await repo.upsertTask(t);
  }

  // Nhóm mẫu: 3 thành viên chưa cài app, có mã lịch bận/rảnh của tuần này để demo bản đồ giờ rảnh.
  final teamId = newId();
  await repo.insertTeam(teamId, 'Nhóm Marketing');
  List<TimeRange> pattern(List<List<int>> spans) =>
      spans.map((p) => TimeRange(at(p[0], p[1], 0), at(p[0], p[2], 0))).toList();
  final samples = {
    'An': pattern([[0, 7, 12], [2, 7, 12], [4, 13, 17]]),
    'Bình': pattern([[1, 12, 18], [3, 12, 18], [5, 8, 12]]),
    'Chi': pattern([[0, 18, 22], [1, 18, 22], [2, 13, 16], [4, 8, 11]]),
  };
  for (final e in samples.entries) {
    final code = AvailabilityCodec.encode(AvailabilityCodec.busyBits(e.value, monday), monday);
    await repo.upsertMember(Member(id: newId(), teamId: teamId, name: e.key, shareLevel: 'busy', availabilityCode: code));
  }

  await repo.setSetting('seeded', '1');
  if (settings['k'] == null) await repo.setSetting('k', '1.0');
}
