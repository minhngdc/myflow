import '../core/time_utils.dart';
import '../domain/availability_codec.dart';
import '../domain/models.dart';
import '../domain/nudges.dart';
import '../domain/occurrence.dart';
import '../domain/period_table.dart';
import '../domain/scene_state.dart';
import '../domain/shift_parser.dart';
import '../domain/streaks.dart';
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
  });

  final List<CalEvent> events;
  final List<EventException> exceptions;
  final List<Extraction> pending;
  final List<Team> teams;
  final Map<String, String> settings;
  final List<Moment> moments;

  List<Occurrence> occurrences(DateTime from, DateTime to) => expandOccurrences(events, exceptions, from, to);

  /// Các lần diễn ra chiếm giờ bận (bỏ hạn nộp).
  List<Occurrence> busyOccurrences(DateTime from, DateTime to) =>
      occurrences(from, to).where((o) => o.event.blocksTime).toList();

  /// Hạn nộp trong khoảng [from, to).
  List<Occurrence> deadlines(DateTime from, DateTime to) =>
      occurrences(from, to).where((o) => o.event.isDeadline).toList();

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

  /// Ghim (mascot) có hiện không. Tắt được trong Cài đặt.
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
    final dues = occurrences(now, addDays(dateOnly(now), 8))
        .where((o) => (o.event.isDeadline || o.event.kind == EventKind.exam) && o.start.isAfter(now))
        .toList();
    final in3 = dues.where((o) => o.start.isBefore(now.add(const Duration(days: 3)))).toList();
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
      dueTitles: [for (final o in in3) '${o.event.title} ${shortWeekday(o.start)} ${dm(o.start)}'],
    );
  }

  // ---- Khung cảnh tuần (N8) ----

  /// Nhân vật: 'cat' | 'dog' | 'person'.
  String get avatarSpecies => settings['avatar_species'] ?? 'cat';
  int get avatarColor => int.tryParse(settings['avatar_color'] ?? '') ?? 0;

  /// Nền "nhà": 'ban_hoc' | 'van_phong' | 'phong_tro'.
  String get homeBgId => settings['home_bg'] ?? 'ban_hoc';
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
    final list = Nudges.due(teams, occurrences(addDays(dateOnly(now), -400), addDays(dateOnly(now), 60)), now,
        off: off);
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

  static final RegExp _errand = RegExp(r'(giao hàng|đơn |đơn hàng|khám|hoá đơn|hóa đơn|tiêm|bảo hành|sửa |nộp |lấy kết quả)',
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

  /// Ngày quan trọng gần nhất để đếm ngược (N4): mục đã ghim, hoặc lịch thi trong 60 ngày tới.
  Occurrence? nextCountdown(DateTime now) {
    final list = occurrences(now, addDays(dateOnly(now), 366))
        .where((o) => o.start.isAfter(now) && (o.event.pinned || (o.event.kind == EventKind.exam && o.start.difference(now).inDays <= 60)))
        .toList();
    return list.isEmpty ? null : list.first;
  }

  Set<String> _set(String key) => (settings[key] ?? '').split(',').where((s) => s.trim().isNotEmpty).toSet();

  List<String> _lines(String key) => (settings[key] ?? '').split('\n').where((s) => s.trim().isNotEmpty).toList();
}
