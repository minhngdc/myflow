import '../domain/availability_codec.dart';
import '../domain/models.dart';
import '../domain/occurrence.dart';
import '../domain/period_table.dart';
import '../domain/shift_parser.dart';

/// Ảnh chụp toàn bộ dữ liệu cho UI. Sau mỗi thay đổi gọi ref.invalidate(appDataProvider).
class AppData {
  AppData({
    required this.events,
    required this.exceptions,
    required this.tasks,
    required this.pending,
    required this.teams,
    required this.settings,
    this.projects = const [],
  });

  final List<CalEvent> events;
  final List<EventException> exceptions;
  final List<TaskItem> tasks;
  final List<Extraction> pending;
  final List<Team> teams;
  final Map<String, String> settings;
  final List<Project> projects;

  List<Occurrence> occurrences(DateTime from, DateTime to) => expandOccurrences(events, exceptions, from, to);

  PeriodTable get periods {
    final s = settings['periods'];
    return s == null ? PeriodTable.defaults() : PeriodTable.decode(s);
  }

  /// Việc của mình (bỏ việc con giao cho người khác trong dự án nhóm).
  List<TaskItem> get myTasks => tasks.where((t) => t.isMine).toList();

  double get kFactor => double.tryParse(settings['k'] ?? '') ?? 1.0;
  String get profile => settings['profile'] ?? 'student';
  String get myName => settings['my_name'] ?? 'Mình';
  bool get onboarded => settings['onboarded'] == '1';

  ShiftCodeTable get shiftCodes => ShiftCodeTable.decode(settings['shift_codes']);

  /// Giờ nhận hẹn của mình (phút từ 0h): app chỉ gợi ý và tự trả lời "được" trong khung này.
  int get meetFrom => int.tryParse(settings['meet_from'] ?? '') ?? WeekAvailability.defaultWindowStart;
  int get meetTo => int.tryParse(settings['meet_to'] ?? '') ?? WeekAvailability.defaultWindowEnd;

  /// Lịch điện thoại dùng để ghi (F2); null thì hỏi khi ghi.
  String? get writeCalendarId {
    final v = settings['write_calendar'];
    return (v == null || v.isEmpty) ? null : v;
  }

  /// Mã mời Hỏi giờ đã quét nhưng chưa trả lời ("Đang chờ bạn").
  List<String> get inboxInvites =>
      (settings['inbox_invites'] ?? '').split('\n').where((s) => s.trim().isNotEmpty).toList();

  /// Cờ bật/tắt trong Cài đặt ('1' / '0'), mặc định [def].
  bool flag(String key, {bool def = true}) => settings[key] == null ? def : settings[key] == '1';

  Project? project(String id) {
    for (final p in projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<String> get deviceCalendarIds =>
      (settings['device_calendars'] ?? '').split(',').where((s) => s.isNotEmpty).toList();

  /// Định dạng "B1:B,N:N" (tiền tố mã phòng : mã cơ sở).
  Map<String, String> get campusPrefixes => _pairs(settings['campuses']);

  /// Định dạng "B|N:45,A|B:20" (cặp cơ sở : phút di chuyển).
  Map<String, int> get travelTimes {
    final m = <String, int>{};
    _pairs(settings['travel']).forEach((k, v) {
      final n = int.tryParse(v);
      if (n != null) m[k] = n;
    });
    return m;
  }

  Team? team(String id) {
    for (final t in teams) {
      if (t.id == id) return t;
    }
    return null;
  }

  static Map<String, String> _pairs(String? s) {
    final m = <String, String>{};
    if (s == null) return m;
    for (final part in s.split(',')) {
      final i = part.lastIndexOf(':');
      if (i > 0) m[part.substring(0, i).trim()] = part.substring(i + 1).trim();
    }
    return m;
  }
}
