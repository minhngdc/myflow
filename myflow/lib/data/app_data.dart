import '../core/kit.dart';
import '../core/time_utils.dart';
import '../domain/availability_codec.dart';
import '../domain/models.dart';
import '../domain/nudges.dart';
import '../domain/occurrence.dart';
import '../domain/period_table.dart';
import '../domain/scene_state.dart';
import '../domain/shift_parser.dart';
import '../domain/streaks.dart';
import '../domain/tasks.dart';
import '../domain/week_load.dart';

/// Ảnh chụp toàn bộ dữ liệu cho UI. Sau mỗi thay đổi gọi ref.invalidate(appDataProvider).
class AppData {
  AppData({
    required this.events,
    required this.exceptions,
    required this.pending,
    required this.teams,
    required this.settings,
    this.moments = const [],
    this.tasks = const [],
  });

  final List<CalEvent> events;
  final List<EventException> exceptions;
  final List<Extraction> pending;
  final List<Team> teams;
  final Map<String, String> settings;
  final List<Moment> moments;
  final List<TaskItem> tasks;

  List<Occurrence> occurrences(DateTime from, DateTime to) => expandOccurrences(events, exceptions, from, to);

  /// Các lần diễn ra chiếm giờ bận (bỏ hạn nộp).
  List<Occurrence> busyOccurrences(DateTime from, DateTime to) =>
      occurrences(from, to).where((o) => o.event.blocksTime).toList();

  /// Các lần của việc cần làm trong [from, to); [keepOverdue] giữ cả việc quá hạn chưa xong; [undated] thêm việc
  /// chưa có hạn (chỉ cho danh sách Việc).
  List<TaskOcc> taskOccurrences(DateTime from, DateTime to, {bool keepOverdue = false, bool undated = false}) =>
      expandTasks(tasks, from, to, keepOverdue: keepOverdue, undated: undated);

  /// Việc chưa xong: quá hạn trước, rồi theo hạn (trong [days] ngày tới), việc chưa có hạn ở cuối.
  List<TaskOcc> openTasks(DateTime now, {int days = 30, bool undated = true}) =>
      taskOccurrences(dateOnly(now), addDays(dateOnly(now), days), keepOverdue: true, undated: undated)
          .where((o) => !o.done)
          .toList();

  /// Hiện hạn của việc trên Lịch (A06): bật mặc định, tắt được ở thanh lọc của Lịch. Việc không chiếm giờ bận.
  bool get calendarShowsTasks => flag('cal_tasks');

  TaskItem? task(String id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Khoảng đệm giữa hai lịch liên tiếp (phút), người dùng chọn 0/10/15/30/45/60. 0 là tắt.
  int get gapMinutes => int.tryParse(settings['gap_minutes'] ?? '') ?? 15;

  PeriodTable get periods {
    final s = settings['periods'];
    return s == null ? PeriodTable.defaults() : PeriodTable.decode(s);
  }

  /// Tên hiện với nhóm khi trả lời Hỏi giờ. Không phải hồ sơ: chỉ là một dòng chữ, sửa được.
  String get myName {
    final n = settings['my_name'];
    return (n == null || n.trim().isEmpty) ? 'Mình' : n.trim();
  }

  bool get onboarded => settings['onboarded'] == '1';

  ShiftCodeTable get shiftCodes => ShiftCodeTable.decode(settings['shift_codes']);

  /// Giờ nhận hẹn của mình (phút từ 0h): app chỉ gợi ý và tự trả lời "được" trong khung này.
  int get meetFrom => int.tryParse(settings['meet_from'] ?? '') ?? WeekAvailability.defaultWindowStart;
  int get meetTo => int.tryParse(settings['meet_to'] ?? '') ?? WeekAvailability.defaultWindowEnd;

  /// Lịch điện thoại dùng để ghi (H4); null thì hỏi khi ghi.
  String? get writeCalendarId {
    final v = settings['write_calendar'];
    return (v == null || v.isEmpty) ? null : v;
  }

  /// Mã mời Hỏi giờ đã quét nhưng chưa trả lời ("Đang chờ bạn").
  List<String> get inboxInvites => _lines('inbox_invites');

  /// Cờ bật/tắt trong Cài đặt ('1' / '0'), mặc định [def].
  bool flag(String key, {bool def = true}) => settings[key] == null ? def : settings[key] == '1';

  /// Avatar đồng hành có hiện không. Tắt được trong Cài đặt.
  bool get mascot => flag('mascot');

  List<String> get deviceCalendarIds =>
      (settings['device_calendars'] ?? '').split(',').where((s) => s.isNotEmpty).toList();

  Team? team(String id) {
    for (final t in teams) {
      if (t.id == id) return t;
    }
    return null;
  }

  CalEvent? event(String id) {
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }

  // ---- Lịch nhớ ----

  /// Tuần nhẹ hay nặng (N5) của tuần chứa [now], theo ngưỡng ngày bận của riêng người dùng.
  WeekLoad weekLoad(DateTime now) {
    final monday = startOfWeek(now);
    return WeekLoad.of(busyOccurrences(monday, addDays(monday, 7)).map((o) => o.range).toList(), monday,
        threshold: theta);
  }

  /// Ngưỡng ngày bận của riêng người dùng (10K2, quy tắc 6): mặc định 0,6, chỉnh bằng nút "không đúng".
  double get theta => double.tryParse(settings['theta_user'] ?? '') ?? 0.6;

  /// Phép đo tuần có căn cứ (10K2): chỉ mục đã duyệt; hạn và thi đếm riêng; so với 4 tuần trước.
  /// [extraBusy]: khung bận từ lịch điện thoại (V5), nếu có.
  WeekMetrics weekMetrics(DateTime now, {List<TimeRange> extraBusy = const []}) {
    final monday = startOfWeek(now);
    final week = busyOccurrences(monday, addDays(monday, 7));
    final load = WeekLoad.of([...week.map((o) => o.range), ...extraBusy], monday, threshold: theta);
    final prev = <double>[];
    for (var k = 1; k <= 4; k++) {
      final m = addDays(monday, -7 * k);
      final occ = busyOccurrences(m, addDays(m, 7));
      if (occ.isEmpty) continue;
      prev.add(WeekLoad.of(occ.map((o) => o.range).toList(), m).average);
    }
    // Hạn: việc chưa xong (kể cả quá hạn trong 7 ngày qua, vẫn là áp lực thật) và lịch thi trong 7 ngày tới.
    final dues = <(String, DateTime)>[
      for (final t in taskOccurrences(addDays(dateOnly(now), -7), addDays(dateOnly(now), 8)))
        if (!t.done && t.dated) (t.task.title, t.due),
      for (final o in occurrences(now, addDays(dateOnly(now), 8)))
        if (o.event.kind == EventKind.exam && o.start.isAfter(now)) (o.event.title, o.start),
    ];
    final in3 = dues.where((d) => d.$2.isBefore(now.add(const Duration(days: 3)))).toList();
    final since = DateTime.tryParse(settings['streak_since'] ?? '') ?? dateOnly(now);
    return WeekMetrics(
      load: load,
      theta: theta,
      chronic: prev.isEmpty ? null : prev.reduce((a, b) => a + b) / prev.length,
      weeksOfData: prev.length,
      items: occurrences(monday, addDays(monday, 7)).where((o) => !o.event.isPrivate).length,
      daysUsing: dateOnly(now).difference(dateOnly(since)).inDays + 1,
      dues3: in3.length,
      dues7: dues.length,
      dueTitles: [
        for (final d in in3) '${d.$1} ${d.$2.isBefore(now) ? '(quá hạn)' : '${shortWeekday(d.$2)} ${dm(d.$2)}'}'
      ],
    );
  }

  // ---- Khung cảnh tuần (N8) ----

  /// Nhân vật N8: 'cat' | 'dog' | 'male' | 'female' (bản cũ 'person' thành 'male').
  String get avatarSpecies => Kit.normSpecies(settings['avatar_species']);

  /// Ảnh đại diện tròn (một trong 16 avatar); mặc định theo nhân vật.
  String get profileAvatar {
    final v = settings['profile_avatar'];
    return Kit.avatars.contains(v) ? v! : Kit.defaultAvatar(avatarSpecies);
  }

  /// Nền nhà của khung N8 (chỉ đổi căn phòng sau nhân vật, không đổi hình nền toàn app).
  String get homeBgId => Kit.normHome(settings['home_bg']);
  bool get sceneOn => flag('scene_on');

  /// Trạng thái lần trước (để chống nhảy trạng thái, 10K2 quy tắc 4).
  (SceneMood, DateTime)? get lastScene {
    final raw = settings['scene_last'];
    if (raw == null || !raw.contains('|')) return null;
    final parts = raw.split('|');
    final mood = SceneMood.values.where((m) => m.name == parts[0]).firstOrNull;
    final at = DateTime.tryParse(parts[1]);
    return mood == null || at == null ? null : (mood, at);
  }

  /// Khung cảnh tuần lúc [now]. [reading]: đang đọc ảnh (OCR).
  SceneResult scene(DateTime now, {bool reading = false, List<TimeRange> extraBusy = const []}) => SceneEngine.compute(
        now: now,
        m: weekMetrics(now, extraBusy: extraBusy),
        upcoming: occurrences(dateOnly(now), addDays(dateOnly(now), 9)),
        home: homeBgId,
        reading: reading,
        previous: lastScene,
      );

  /// Hình lửa của streak Hộp duyệt sạch.
  FlameStage inboxFlame(DateTime now) =>
      Flames.stage(inboxStreak(now), daysLeft: Flames.daysLeft(now, monthly: false), monthly: false);

  /// Hình lửa hội của một nhóm.
  FlameStage meetFlame(Team t, DateTime now) =>
      Flames.stage(meetStreak(t, now), daysLeft: Flames.daysLeft(now, monthly: true), monthly: true);

  /// Ngày đạt "Hộp duyệt sạch" (yyyymmdd).
  Set<String> get cleanDays => _set('inbox_days');

  /// Streak Hộp duyệt sạch (theo tuần).
  StreakResult inboxStreak(DateTime now) {
    final since = DateTime.tryParse(settings['streak_since'] ?? '') ?? dateOnly(now);
    final marks = Streak.inboxWeeks(
      cleanDays: cleanDays,
      pausedWeeks: _set('inbox_pause'),
      since: since,
      now: now,
    );
    return Streak.compute(marks, storedBest: int.tryParse(settings['best_inbox'] ?? '') ?? 0);
  }

  /// Streak Hội gặp đều (theo tháng) của một nhóm; chỉ hiện trên máy mình.
  StreakResult meetStreak(Team t, DateTime now) {
    final ends = events.where((e) => e.teamId == t.id && e.kind == EventKind.meeting).map((e) => e.end).toList();
    final first = ends.isEmpty ? null : ends.reduce((a, b) => a.isBefore(b) ? a : b);
    var since = t.createdAt ?? now;
    if (first != null && first.isBefore(since)) since = first;
    final marks = Streak.meetMonths(
      meetings: ends,
      pausedMonths: _set('meet_pause_${t.id}'),
      since: since,
      now: now,
    );
    return Streak.compute(marks, storedBest: int.tryParse(settings['best_meet_${t.id}'] ?? '') ?? 0);
  }

  /// Nhắc "Hội mình lâu chưa gặp" (N1): tắt chung, tắt từng nhóm, tối đa 1 lần mỗi tuần.
  List<GroupNudge> nudges(DateTime now) {
    if (!flag('nudges')) return const [];
    final week = Nudges.weekKey(now);
    final off = _set('nudge_off');
    final list =
        Nudges.due(teams, occurrences(addDays(dateOnly(now), -400), addDays(dateOnly(now), 60)), now, off: off);
    return list.where((n) => settings['nudge_snooze_${n.team.id}'] != week).toList();
  }

  /// Buổi hẹn, sự kiện vừa qua (3 ngày) chưa có khoảnh khắc và chưa bỏ qua (N3).
  List<Occurrence> momentPrompts(DateTime now) {
    if (!flag('moments')) return const [];
    final skipped = _set('moment_skip');
    final done = {for (final m in moments) m.eventId};
    return occurrences(addDays(dateOnly(now), -3), now)
        .where((o) =>
            isSocial(o.event) &&
            !o.event.isPrivate &&
            o.end.isBefore(now) &&
            !done.contains(o.key) &&
            !skipped.contains(o.key))
        .toList()
        .reversed
        .toList();
  }

  static final RegExp _errand = RegExp(
      r'(giao hàng|đơn |đơn hàng|khám|hoá đơn|hóa đơn|tiêm|bảo hành|sửa |nộp |lấy kết quả)',
      caseSensitive: false);

  /// Buổi có người cùng tham gia (buổi hẹn, đi chơi, xem phim…), không phải việc vặt như nhận hàng hay khám bệnh.
  static bool isSocial(CalEvent e) =>
      e.kind == EventKind.meeting || (e.kind == EventKind.event && !_errand.hasMatch('${e.title} '));

  List<Moment> momentsOn(DateTime day) => moments.where((m) => sameDay(m.day, day)).toList();

  Moment? momentFor(Occurrence o) {
    for (final m in moments) {
      if (m.eventId == o.key) return m;
    }
    return null;
  }

  /// Đếm ngược gần nhất còn tới (cho widget màn hình chính).
  Occurrence? nextCountdown(DateTime now) {
    for (final c in countdowns(now)) {
      if (!c.passed) return c.occurrence;
    }
    return null;
  }

  /// Đếm ngược (V15 mục 8): chỉ sự kiện người dùng gắn "đặc biệt", không tự lấy hạn hay lịch thi.
  /// Sự kiện lặp đếm tới lần kế tiếp; đã qua hẳn thì là "Đã qua", không bao giờ ra số âm.
  List<CountdownItem> countdowns(DateTime now) {
    final today = dateOnly(now);
    final next = <String, Occurrence>{};
    final occ = occurrences(today, addDays(today, 400))..sort((a, b) => a.start.compareTo(b.start));
    for (final o in occ) {
      if (!o.event.pinned || o.event.isPrivate || dateOnly(o.start).isBefore(today)) continue;
      next.putIfAbsent(o.event.id, () => o);
    }
    final ahead = [for (final o in next.values) CountdownItem(o, passed: false)];
    final past = [
      for (final e in events)
        if (e.pinned && !e.isPrivate && !next.containsKey(e.id) && dateOnly(e.start).isBefore(today))
          CountdownItem(Occurrence(e, e.start, e.end, e.location), passed: true)
    ]..sort((a, b) => b.occurrence.start.compareTo(a.occurrence.start));
    return [...ahead, ...past];
  }

  // ---- Giao diện ----

  /// Hình nền toàn app (V15 mục 7.1): `preset:id`, `asset:id` hoặc `file:đường-dẫn`. Phủ appbar, nền các tab và
  /// cài đặt; thẻ nội dung vẫn giữ bề mặt đặc. Bản cũ lưu ở 'hero_bg'.
  String get wallpaper => settings['wallpaper'] ?? settings['hero_bg'] ?? 'preset:sky';

  /// Độ rõ của hình nền: 'soft' | 'medium' | 'vivid'.
  String get wallpaperDim => settings['wallpaper_dim'] ?? 'medium';

  /// Ảnh của thẻ đếm ngược (tuỳ chọn, mặc định theo preset).
  String? eventCover(String eventId) => settings['cover_event_$eventId'];

  Set<String> _set(String key) => (settings[key] ?? '').split(',').where((s) => s.trim().isNotEmpty).toSet();

  List<String> _lines(String key) => (settings[key] ?? '').split('\n').where((s) => s.trim().isNotEmpty).toList();
}

/// Một mục đếm ngược: số ngày còn lại tính theo ngày lịch (không chia mili giây cho 24 giờ).
class CountdownItem {
  const CountdownItem(this.occurrence, {required this.passed});
  final Occurrence occurrence;
  final bool passed;

  CalEvent get event => occurrence.event;

  int daysLeft(DateTime now) {
    final d = occurrence.start;
    final left = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return left < 0 ? 0 : left;
  }

  /// "Hôm nay", "Còn 5 ngày" hoặc "Đã qua" (không bao giờ đếm âm, A16).
  String label(DateTime now) {
    if (passed) return 'Đã qua';
    final n = daysLeft(now);
    return n == 0 ? 'Hôm nay' : 'Còn $n ngày';
  }
}
