import '../core/ids.dart';
import '../core/time_utils.dart';
import '../domain/ask_protocol.dart';
import '../domain/availability_codec.dart';
import '../domain/models.dart';
import '../domain/period_table.dart';
import '../domain/streaks.dart';
import '../domain/tasks.dart';
import 'repo.dart';

/// Bảng giờ tiết mẫu kiểu UEH (thí điểm): 1–3 07:10–09:30 … 13–15 17:45–20:05.
const List<List<int>> uehPeriods = [
  [430, 475],
  [475, 520],
  [525, 570],
  [585, 630],
  [630, 675],
  [675, 720],
  [765, 810],
  [810, 855],
  [860, 905],
  [920, 965],
  [965, 1010],
  [1015, 1060],
  [1065, 1110],
  [1110, 1155],
  [1160, 1205],
];

/// Dữ liệu mẫu trung tính để app chạy được ngay và để demo (mục 14, 19): một thời khoá biểu, lịch hẹn nha khoa
/// trùng buổi thi, tin giao hàng, ba nhóm (bạn học, bạn cấp 3, gia đình), lịch sử buổi hẹn và khoảnh khắc.
/// Mọi ngày giờ tính theo hôm nay để luôn còn ở phía trước. Gọi lại từ Cài đặt → Nạp lại dữ liệu mẫu.
Future<void> seedIfNeeded(Repo repo, {bool force = false}) async {
  final s = await repo.settings();
  if (!force && s['seeded'] == '1') return;

  await repo.transaction((repo) => _writeSeedData(repo, s));
}

Future<void> _writeSeedData(Repo repo, Map<String, String> settings) async {
  final now = DateTime.now();
  final today = dateOnly(now);
  final monday = startOfWeek(now);
  DateTime wk(int day, int h, int m) => DateTime(monday.year, monday.month, monday.day + day, h, m);
  DateTime td(int day, int h, int m) => DateTime(today.year, today.month, today.day + day, h, m);
  final until = wk(7 * 16, 0, 0);

  Future<String> weekly(EventKind kind, String title, int day, int sh, int sm, int eh, int em, String? room,
      {bool private = false, String? sourceId}) async {
    final id = newId();
    await repo.insertEvent(CalEvent(
      id: id,
      kind: kind,
      title: title,
      location: room,
      start: wk(day, sh, sm),
      end: wk(day, eh, em),
      weekly: true,
      until: until,
      isPrivate: private,
      sourceId: sourceId,
    ));
    return id;
  }

  Future<String> once(EventKind kind, String title, DateTime start, DateTime end, String? room,
      {String? teamId, String? sourceId, bool pinned = false, bool lunar = false, String? place}) async {
    final id = newId();
    await repo.insertEvent(CalEvent(
      id: id,
      kind: kind,
      title: title,
      location: room,
      place: place,
      start: start,
      end: end,
      teamId: teamId,
      sourceId: sourceId,
      pinned: pinned,
      lunar: lunar,
    ));
    return id;
  }

  /// Việc cần làm mẫu (V15): hạn tuỳ chọn ([at] null là việc chưa có hạn).
  Future<String> due(String title, DateTime? at, {String? sourceId, Repeat repeat = Repeat.none, String? notes}) async {
    final id = newId();
    await repo.upsertTask(TaskItem(
        id: id, title: title, due: at, repeat: repeat, sourceId: sourceId, notes: notes, createdAt: now));
    return id;
  }

  Future<String> textSource(String text, String docType, double conf, DateTime at) async {
    final id = newId();
    await repo
        .insertSource(SourceDoc(id: id, kind: 'text', anchorAt: at, ocrText: text, docType: docType, typeConf: conf));
    return id;
  }

  Future<void> moment(String? key, DateTime day, String emoji) => repo.upsertMoment(Moment(
        id: newId(),
        eventId: key,
        day: dateOnly(day),
        emoji: emoji,
        createdAt: day,
      ));

  // ---- Nguồn mẫu để mở "Ảnh gốc": thời khoá biểu dựng từ khung chữ ----
  final ttSrc = newId();
  final ttBlocks = _timetableBlocks();
  await repo.insertSource(SourceDoc(
    id: ttSrc,
    kind: 'photo',
    anchorAt: monday.subtract(const Duration(days: 35)),
    ocrText: ttBlocks.map((b) => b.text).join('\n'),
    blocks: ttBlocks,
    docType: 'timetable',
    typeConf: 0.92,
  ));

  // ---- Thời khoá biểu (lặp hằng tuần, một dòng mỗi môn, trỏ về ảnh nguồn) ----
  final qth = await weekly(EventKind.klass, 'Quản trị học', 0, 7, 10, 9, 30, 'B1-201', sourceId: ttSrc);
  await weekly(EventKind.klass, 'Tiếng Anh thương mại', 0, 12, 45, 15, 5, 'N2-105', sourceId: ttSrc);
  await weekly(EventKind.event, 'Riêng tư', 0, 19, 0, 20, 0, null, private: true);
  await weekly(EventKind.klass, 'Tài chính doanh nghiệp', 1, 9, 45, 12, 0, 'B1-305', sourceId: ttSrc);
  await weekly(EventKind.klass, 'Marketing căn bản', 2, 7, 10, 9, 30, 'N2-201', sourceId: ttSrc);
  final ktl = await weekly(EventKind.klass, 'Kinh tế lượng', 3, 12, 45, 15, 5, 'B1-305', sourceId: ttSrc);
  await weekly(EventKind.klass, 'Kỹ năng thuyết trình', 3, 15, 20, 17, 40, 'N2-105', sourceId: ttSrc);

  // ---- Đổi lịch KTL: buổi tới dời phòng, buổi sau nghỉ, học bù Chủ nhật ----
  var nextKtl = wk(3, 12, 45);
  while (nextKtl.add(const Duration(hours: 2, minutes: 20)).isBefore(now)) {
    nextKtl = addDays(nextKtl, 7);
  }
  final changeSrc = newId();
  const changeText = 'Thông báo lớp Kinh tế lượng: buổi học thứ 5 tuần này chuyển sang phòng B2-402. '
      'Thứ 5 tuần sau lớp nghỉ, học bù sáng CN tuần sau, tiết 1-3, phòng N2-201.';
  await repo.insertSource(SourceDoc(
    id: changeSrc,
    kind: 'text',
    anchorAt: now.subtract(const Duration(hours: 2)),
    ocrText: changeText,
    docType: 'change',
    typeConf: 0.93,
  ));
  await repo.insertException(EventException(
    id: newId(),
    eventId: ktl,
    originalDate: dateOnly(nextKtl),
    action: 'move',
    newStart: nextKtl,
    newEnd: nextKtl.add(const Duration(hours: 2, minutes: 20)),
    newLocation: 'B2-402',
    sourceId: changeSrc,
  ));
  final cancelDay = addDays(dateOnly(nextKtl), 7);
  await repo.insertException(EventException(
    id: newId(),
    eventId: ktl,
    originalDate: cancelDay,
    action: 'cancel',
    sourceId: changeSrc,
  ));
  final makeUp = DateTime(cancelDay.year, cancelDay.month, cancelDay.day + 3, 7, 10);
  await repo.insertException(EventException(
    id: newId(),
    eventId: ktl,
    originalDate: cancelDay,
    action: 'extra',
    newStart: makeUp,
    newEnd: makeUp.add(const Duration(hours: 2, minutes: 20)),
    newLocation: 'N2-201',
    sourceId: changeSrc,
  ));

  // ---- Ba nhóm: bạn học, bạn cấp 3, gia đình ----
  final mkt = newId();
  await repo.insertTeam(mkt, 'Nhóm Marketing', createdAt: DateTime(now.year, now.month - 2, 3));
  final friends = newId();
  await repo.insertTeam(friends, 'Hội bạn cấp 3', role: 'member', createdAt: DateTime(now.year, now.month - 8, 1));
  final family = newId();
  await repo.insertTeam(family, 'Gia đình',
      kind: 'family', role: 'member', createdAt: DateTime(now.year, now.month - 8, 1));

  // ---- Thi và lịch hẹn nha khoa trùng giờ (D2), tính theo hôm nay ----
  final examDay = td(2, 0, 0);
  final examSrc0 = await textSource(
      'LỊCH THI GIỮA KỲ · Kinh tế lượng · ${weekdayName(examDay)} ${dmy(examDay)} · 08h00 · Phòng A.116 · SBD 024',
      'exam',
      0.88,
      now.subtract(const Duration(days: 6)));
  await once(EventKind.exam, 'Thi giữa kỳ Kinh tế lượng', td(2, 8, 0), td(2, 9, 30), 'A.116', sourceId: examSrc0);
  final dentalSrc = await textSource(
      'Nha khoa Việt xác nhận lịch hẹn: ${weekdayName(examDay)} ${dm(examDay)}, 7h30 - 9h00. Vui lòng đến trước 10 phút.',
      'event',
      0.84,
      now.subtract(const Duration(days: 1)));
  await once(EventKind.event, 'Khám răng', td(2, 7, 30), td(2, 9, 0), 'Nha khoa Việt', sourceId: dentalSrc);

  // ---- Ảnh và tin trong đời sống (V2): giao hàng, vé, sinh nhật ----
  final shipSrc = await textSource('Shopee: Đơn hàng 2410XK của bạn dự kiến giao hôm nay, 15:30 - 17:30.', 'event',
      0.86, now.subtract(const Duration(hours: 3)));
  await once(EventKind.event, 'Đơn Shopee giao hàng', td(0, 15, 30), td(0, 17, 30), null, sourceId: shipSrc);
  final ticketSrc = await textSource(
      'CGV · Vé xem phim · ${weekdayName(td(3, 0, 0))} ${dm(td(3, 0, 0))} · Suất 19:45 · Rạp 5 · Ghế F7, F8',
      'event',
      0.9,
      now.subtract(const Duration(days: 2)));
  await once(EventKind.event, 'Xem phim với Vy', td(3, 19, 45), td(3, 21, 50), 'CGV Vincom', sourceId: ticketSrc);
  await once(EventKind.event, 'Sinh nhật Hằng', td(6, 18, 0), td(6, 21, 0), 'Nhà hàng Ngon', pinned: true);
  // Vé xe đi Đà Lạt trong 7 ngày tới: tuần dày thì nhân vật "chiến và mơ" về đồi thông (N8).
  final busSrc = await textSource(
      'Phương Trang · Vé xe khách · TP.HCM → Đà Lạt · Khởi hành 22:00 ${dmy(td(7, 0, 0))} · Ghế B12 · Bến xe Miền Đông mới',
      'ticket',
      0.9,
      now.subtract(const Duration(days: 1)));
  await once(EventKind.trip, 'Đi Đà Lạt', td(7, 22, 0), td(8, 5, 30), 'Bến xe Miền Đông mới',
      sourceId: busSrc, pinned: true, place: 'Đà Lạt');

  // ---- Hạn nộp: một mốc trên lịch, không chiếm giờ ----
  await due('Bài tập KTL chương 4', td(3, 23, 59));
  await due('Essay Tiếng Anh thương mại', td(6, 23, 59));
  await due('Nộp minh chứng hoạt động', td(0, 17, 0));
  await due('Báo cáo nhóm Marketing (bản nháp)', td(1, 23, 59));
  await due('Gửi kế hoạch tuần', td(-1, 17, 0));
  await due('Thanh toán tiền điện', td(4, 20, 0), repeat: Repeat.monthly);
  await due('Chuẩn bị đồ cho chuyến đi', td(5, 18, 0));
  // Việc chưa có hạn (V15 mục 4.2): vẫn hiện ở tab Việc, không lên Lịch.
  await due('Mua quà sinh nhật mẹ', null, notes: 'Mẹ thích khăn lụa, màu xanh nhạt');
  await due('Đọc xong “Atomic Habits”', null);
  await due('Gọi điện hỏi thăm ông bà', null);

  // ---- Buổi hẹn nhóm: sắp tới và đã qua (cho streak Hội gặp đều, nhắc rủ, tường ảnh) ----
  await once(EventKind.meeting, 'Họp nhóm Marketing', td(1, 19, 30), td(1, 21, 0), 'Google Meet', teamId: mkt);
  await once(EventKind.meeting, 'Chốt slide Marketing', td(5, 15, 20), td(5, 17, 0), 'Thư viện cơ sở B', teamId: mkt);
  await once(EventKind.event, 'Hẹn sửa laptop', td(5, 16, 0), td(5, 17, 0), 'Trung tâm bảo hành');
  Future<void> pastMeet(String team, String title, DateTime start, int minutes, String? where, String emoji) async {
    final id = await once(EventKind.meeting, title, start, start.add(Duration(minutes: minutes)), where, teamId: team);
    await moment('$id|${start.millisecondsSinceEpoch}', start, emoji);
  }

  await pastMeet(mkt, 'Họp khởi động dự án', DateTime(now.year, now.month - 2, 10, 19, 30), 90, 'Google Meet', '🤩');
  await pastMeet(mkt, 'Làm khảo sát cùng nhau', DateTime(now.year, now.month - 1, 12, 14, 0), 120, 'Thư viện', '😄');
  final thisMonth = today.day - 6;
  if (thisMonth >= 1) {
    await pastMeet(
        mkt, 'Họp nhóm Marketing', DateTime(now.year, now.month, thisMonth, 19, 30), 90, 'Cà phê Cộng', '😌');
  }
  await pastMeet(friends, 'Cà phê họp lớp', td(-47, 18, 0), 150, 'Quán quen gần trường', '🥰');
  await pastMeet(friends, 'Đi Vũng Tàu', td(-110, 7, 0), 600, 'Vũng Tàu', '😂');
  await pastMeet(family, 'Ăn tối cả nhà', td(-9, 18, 30), 120, 'Nhà', '🥰');
  await pastMeet(family, 'Đi chợ hoa', td(-40, 8, 0), 120, 'Chợ hoa', '😄');
  // Buổi vừa qua chưa có khoảnh khắc → app hỏi "Hôm đó thế nào?" (N3).
  await once(EventKind.event, 'Cà phê với Vy', td(-1, 18, 0), td(-1, 19, 30), 'Cộng Cà Phê');
  await moment(null, td(-3, 12, 0), '😴');
  await moment(null, td(-13, 12, 0), '🤩');

  // ---- Lặp hằng năm theo âm lịch (N7) ----
  await once(EventKind.event, 'Giỗ ông nội', td(38, 17, 0), td(38, 20, 0), 'Nhà nội', teamId: family, lunar: true);

  // ---- Thành viên mẫu có mã lịch tuần này (demo bản đồ giờ rảnh, Hỏi giờ, đổi ca) ----
  List<TimeRange> pattern(List<List<int>> spans) =>
      spans.map((p) => TimeRange(wk(p[0], p[1], 0), wk(p[0], p[2], 0))).toList();
  Future<void> member(String team, String name, String level, List<List<int>> busy) async {
    if (level == 'answer') {
      await repo.upsertMember(Member(id: newId(), teamId: team, name: name));
      return;
    }
    final blur = level == 'blur2' ? 2 : (level == 'blur1' ? 1 : 0);
    final code = AvailabilityCodec.encode(
      AvailabilityCodec.busyBits(pattern(busy), monday, blurHours: blur),
      monday,
      level: blur == 0 ? 1 : blur + 1,
    );
    await repo.upsertMember(Member(id: newId(), teamId: team, name: name, shareLevel: level, availabilityCode: code));
  }

  await member(mkt, 'Lan', 'blur2', [
    [0, 7, 12],
    [2, 7, 12],
    [4, 13, 17],
    [5, 8, 10]
  ]);
  await member(mkt, 'Huy', 'busy', [
    [1, 12, 18],
    [3, 12, 18],
    [5, 8, 12],
    [6, 9, 11]
  ]);
  await member(mkt, 'Thảo', 'blur2', [
    [0, 18, 22],
    [1, 18, 22],
    [2, 13, 16],
    [4, 8, 11]
  ]);
  await member(mkt, 'Khoa', 'blur2', [
    [1, 7, 11],
    [3, 7, 11],
    [4, 18, 21],
    [6, 14, 18]
  ]);
  await member(friends, 'Ngọc', 'blur2', [
    [0, 8, 17],
    [1, 8, 17],
    [2, 8, 17],
    [3, 8, 17],
    [4, 8, 17]
  ]);
  await member(friends, 'Tùng', 'blur2', [
    [0, 8, 18],
    [1, 8, 18],
    [2, 8, 18],
    [3, 8, 18],
    [4, 8, 18],
    [2, 19, 21]
  ]);
  await member(friends, 'Vy', 'blur2', [
    [0, 9, 18],
    [1, 9, 18],
    [3, 9, 18],
    [4, 9, 18],
    [5, 9, 12]
  ]);

  await member(family, 'Mẹ', 'answer', const []);
  await member(family, 'Ba', 'answer', const []);
  await member(family, 'Na', 'blur2', [
    [0, 7, 17],
    [1, 7, 17],
    [2, 7, 17],
    [3, 7, 17],
    [4, 7, 17],
  ]);

  // Mã lịch mình đã phát cho Nhóm Marketing (thu hồi được trong Cài đặt).
  await repo.issueCode(
    AvailabilityCodec.encode(List<bool>.filled(WeekAvailability.totalSlots, false), monday, level: 3),
    teamId: mkt,
    level: 'blur2',
    expires: addDays(monday, 7),
  );

  // Lời hỏi của Lan đang chờ mình trả lời.
  final invite = AskInvite(
    id: newId(),
    title: 'Họp chốt slide',
    slots: [
      TimeRange(td(4, 19, 30), td(4, 21, 0)),
      TimeRange(td(5, 15, 20), td(5, 17, 0)),
      TimeRange(td(6, 19, 0), td(6, 20, 30)),
    ],
    options: const ['Thư viện cơ sở B', 'Quán cà phê gần cơ sở N', 'Online (Google Meet)'],
    expires: now.add(const Duration(hours: 22)),
  );

  // ---- Ảnh bảng ca (V1): chạm vào tên mình để lấy đúng hàng; ca sáng trùng giờ thi (D2) ----
  final myName = (settings['my_name'] ?? '').isEmpty ? 'Minh' : settings['my_name']!;
  final shiftMonday = startOfWeek(examDay);
  final shiftBlocks = _shiftBlocks(myName, shiftMonday, examDay.weekday - 1);
  await repo.insertSource(SourceDoc(
    id: newId(),
    kind: 'photo',
    anchorAt: shiftMonday,
    ocrText: shiftBlocks.map((b) => b.text).join('\n'),
    blocks: shiftBlocks,
    docType: 'shift',
    typeConf: 0.9,
  ));

  // ---- Hộp duyệt: vài mục chờ duyệt, mục kém chắc chắn hiện trước ----
  Future<void> pending(String sourceId, String kind, Map<String, dynamic> payload, double conf, {String? docType}) =>
      repo.insertExtraction(Extraction(
        id: newId(),
        sourceId: sourceId,
        kind: kind,
        payload: {...payload, 'doc_type': docType},
        confidence: conf,
        createdAt: now,
      ));
  final ppnc = ttBlocks.firstWhere((b) => b.text.startsWith('Phương pháp'));
  final fri = wk(4, 17, 45);
  await pending(
      ttSrc,
      'event',
      {
        'kind': EventKind.klass.name,
        'title': 'Phương pháp nghiên cứu',
        'location': null,
        'start': fri.millisecondsSinceEpoch,
        'end': wk(4, 20, 5).millisecondsSinceEpoch,
        'weekly': true,
        'until': until.millisecondsSinceEpoch,
        'bbox': [ppnc.left - 4, ppnc.top - 4, ppnc.right + 4, ppnc.bottom + 30],
        'ask': 'Không đọc được phòng. Vuốt lên để thêm phòng.',
      },
      0.58,
      docType: 'timetable');

  final msgSrc = newId();
  await repo.insertSource(SourceDoc(
    id: msgSrc,
    kind: 'text',
    anchorAt: now.subtract(const Duration(hours: 5)),
    ocrText: 'Nhóm lớp TCDN: nộp bài tập nhóm Tài chính doanh nghiệp trước 23h59 thứ 6 nhé cả lớp',
    docType: 'deadline',
    typeConf: 0.84,
  ));
  await pending(
      msgSrc,
      'event',
      {
        'kind': EventKind.deadline.name,
        'title': 'Bài tập nhóm Tài chính doanh nghiệp',
        'location': null,
        'start': td(5, 23, 59).millisecondsSinceEpoch,
        'end': td(5, 23, 59).millisecondsSinceEpoch,
        'weekly': false,
        'quote': 'nộp … trước 23h59 thứ 6',
      },
      0.76,
      docType: 'deadline');

  final posterSrc = newId();
  await repo.insertSource(SourceDoc(
    id: posterSrc,
    kind: 'text',
    anchorAt: now.subtract(const Duration(days: 1)),
    ocrText: 'WORKSHOP KỸ NĂNG PHỎNG VẤN · 18h00 ${weekdayName(td(4, 0, 0))} ${dm(td(4, 0, 0))} · Hội trường A',
    docType: 'event',
    typeConf: 0.81,
  ));
  await pending(
      posterSrc,
      'event',
      {
        'kind': EventKind.event.name,
        'title': 'Workshop kỹ năng phỏng vấn',
        'location': 'Hội trường A',
        'start': td(4, 18, 0).millisecondsSinceEpoch,
        'end': td(4, 20, 0).millisecondsSinceEpoch,
        'weekly': false,
      },
      0.86,
      docType: 'event');

  final examSrc = newId();
  final finalExam = td(58, 13, 30);
  await repo.insertSource(SourceDoc(
    id: examSrc,
    kind: 'text',
    anchorAt: now.subtract(const Duration(days: 2)),
    ocrText: 'LỊCH THI CUỐI KỲ · Marketing căn bản · ${dmy(finalExam)} · 13h30 · Phòng A.204 · SBD 024',
    docType: 'exam',
    typeConf: 0.9,
  ));
  await pending(
      examSrc,
      'event',
      {
        'kind': EventKind.exam.name,
        'title': 'Thi cuối kỳ Marketing căn bản',
        'location': 'A.204',
        'start': finalExam.millisecondsSinceEpoch,
        'end': finalExam.add(const Duration(minutes: 90)).millisecondsSinceEpoch,
        'weekly': false,
      },
      0.91,
      docType: 'exam');

  final qthSrc = newId();
  var nextMonday = addDays(wk(0, 7, 10), 7);
  await repo.insertSource(SourceDoc(
    id: qthSrc,
    kind: 'text',
    anchorAt: now.subtract(const Duration(hours: 1)),
    ocrText: 'Lớp Quản trị học thứ 2 tuần sau nghỉ học nhé',
    docType: 'change',
    typeConf: 0.95,
  ));
  await pending(
      qthSrc,
      'change',
      {
        'action': 'cancel',
        'text': 'Lớp Quản trị học thứ 2 tuần sau nghỉ học nhé',
        'score': 0.9,
        'event_id': qth,
        'event_title': 'Quản trị học',
        'old_start': nextMonday.millisecondsSinceEpoch,
        'old_location': 'B1-201',
        'original': dateOnly(nextMonday).millisecondsSinceEpoch,
      },
      0.9,
      docType: 'change');

  // ---- Streak mẫu: Hộp duyệt sạch 3 tuần, kỷ lục 5; Nhóm Marketing gặp đều ----
  final since = addDays(monday, -7 * 10);
  final clean = <String>[];
  for (var w = -10; w <= -1; w++) {
    if (w == -5 || w == -4) continue; // hai tuần bận: lần nghỉ miễn đứt dùng một tuần, tuần sau đứt chuỗi
    for (var d = 0; d < 6; d++) {
      clean.add(Streak.dayKey(addDays(monday, 7 * w + d)));
    }
  }
  for (var d = 0; d < today.weekday - 1 && d < 3; d++) {
    clean.add(Streak.dayKey(addDays(monday, d)));
  }
  await repo.setSetting('streak_since', since.toIso8601String());
  await repo.setSetting('inbox_days', clean.join(','));
  await repo.setSetting('best_inbox', '5');

  await repo.setSetting('seeded', '1');
  await repo.setSetting('periods', const PeriodTable(uehPeriods).encode());
  await repo.setSetting('shift_codes', 'S=07:00-11:00,C=13:00-17:00,T=18:00-22:00');
  await repo.setSetting('inbox_invites', AskProtocol.encodeInvite(invite));
  await repo.setSetting('inbox_from', 'Lan');
  if ((settings['my_name'] ?? '').isEmpty) await repo.setSetting('my_name', myName);
}

/// Khung chữ một ảnh thời khoá biểu dạng lưới (cột là thứ), toạ độ theo pixel ảnh 720px.
List<OcrBlock> _timetableBlocks() {
  OcrBlock b(String t, double x, double y, [double w = 96, double h = 18]) => OcrBlock(t, x, y, x + w, y + h);
  const xs = [80.0, 186.0, 292.0, 398.0, 504.0, 610.0];
  return [
    b('THỜI KHOÁ BIỂU HỌC KỲ 1 · 2026–2027', 12, 8, 520, 22),
    for (var i = 0; i < 6; i++) b('Thứ ${i + 2}', xs[i] + 20, 44, 56),
    b('Sáng', 12, 90, 50),
    b('Quản trị học', xs[0], 80),
    b('B1-201 Tiết 1-3', xs[0], 102),
    b('Tài chính DN', xs[1], 80),
    b('B1-305 Tiết 4-6', xs[1], 102),
    b('Marketing căn bản', xs[2], 80),
    b('N2-201 Tiết 1-3', xs[2], 102),
    b('Chiều', 12, 170, 50),
    b('Tiếng Anh TM', xs[0], 160),
    b('N2-105 Tiết 7-9', xs[0], 182),
    b('Kinh tế lượng', xs[3], 160),
    b('B1-305 Tiết 7-9', xs[3], 182),
    b('Kỹ năng thuyết trình', xs[3], 214),
    b('N2-105 Tiết 10-12', xs[3], 236),
    b('Tối', 12, 280, 50),
    b('Phương pháp nghiên cứu', xs[4], 270),
    b('Tiết 13-15', xs[4], 292),
  ];
}

/// Khung chữ một ảnh bảng ca tuần [monday] của quán; hàng có tên [me] là của mình, ca sáng rơi vào [clashDay].
List<OcrBlock> _shiftBlocks(String me, DateTime monday, int clashDay) {
  OcrBlock b(String t, double x, double y, [double w = 30]) => OcrBlock(t, x, y, x + w, y + 20);
  const days = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  double col(int i) => 130.0 + i * 64;
  final rows = <String, List<String>>{
    'An': ['S', 'S', '–', 'C', 'T', '–', '–'],
    'Bình': ['T', '–', 'S', 'S', '–', 'C', 'C'],
    me: [
      for (var i = 0; i < 7; i++)
        i == clashDay ? 'S' : (i == (clashDay + 2) % 7 ? 'C' : (i == (clashDay + 5) % 7 ? 'T' : '–'))
    ],
    'Lan': ['C', 'C', '–', 'T', 'S', '–', 'S'],
    'Đức': ['–', 'S', 'C', '–', 'T', 'T', '–'],
    'Huy': ['T', '–', '–', 'S', 'C', 'C', 'T'],
  };
  final out = <OcrBlock>[
    b('Quán Mây · CN Q3', 8, 10, 110),
    for (var i = 0; i < 7; i++)
      b('${days[i]} ${two(addDays(monday, i).day)}/${two(addDays(monday, i).month)}', col(i) - 8, 10, 52),
  ];
  var y = 50.0;
  rows.forEach((name, cells) {
    out.add(b(name, 8, y, 80));
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] != '–') out.add(b(cells[i], col(i) + 4, y, 18));
    }
    y += 40;
  });
  return out;
}
