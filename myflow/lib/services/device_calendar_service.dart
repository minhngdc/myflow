import 'package:device_calendar/device_calendar.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/models.dart';

/// Đọc khung bận (A7) và ghi sự kiện (F2) với lịch có sẵn trên điện thoại.
/// Chỉ lấy giờ bắt đầu, kết thúc; không lưu tiêu đề hay nội dung sự kiện.
class DeviceCalendarService {
  final DeviceCalendarPlugin _plugin = DeviceCalendarPlugin();
  static tz.Location? _local;

  Future<bool> hasPermission() async {
    final r = await _plugin.hasPermissions();
    return r.isSuccess && (r.data ?? false);
  }

  Future<bool> ensurePermission() async {
    if (await hasPermission()) return true;
    final r = await _plugin.requestPermissions();
    return r.isSuccess && (r.data ?? false);
  }

  Future<List<Calendar>> calendars() async {
    final r = await _plugin.retrieveCalendars();
    return r.data?.toList() ?? <Calendar>[];
  }

  Future<List<Calendar>> writableCalendars() async =>
      (await calendars()).where((c) => c.id != null && c.isReadOnly != true).toList();

  Future<List<TimeRange>> busy(List<String> calendarIds, DateTime from, DateTime to) async {
    final out = <TimeRange>[];
    for (final id in calendarIds) {
      final r = await _plugin.retrieveEvents(id, RetrieveEventsParams(startDate: from, endDate: to));
      for (final e in r.data ?? <Event>[]) {
        final s = e.start;
        final en = e.end;
        if (s == null || en == null || e.allDay == true) continue;
        out.add(TimeRange(
          DateTime.fromMillisecondsSinceEpoch(s.millisecondsSinceEpoch),
          DateTime.fromMillisecondsSinceEpoch(en.millisecondsSinceEpoch),
        ));
      }
    }
    return out;
  }

  /// Múi giờ của máy: tìm vùng có cùng độ lệch hiện tại, ưu tiên Việt Nam (không cần plugin thêm).
  static tz.Location localLocation() {
    final cached = _local;
    if (cached != null) return cached;
    tzdata.initializeTimeZones();
    final offset = DateTime.now().timeZoneOffset;
    final now = DateTime.now().millisecondsSinceEpoch;
    tz.Location? pick;
    if (offset == const Duration(hours: 7)) pick = tz.getLocation('Asia/Ho_Chi_Minh');
    if (pick == null) {
      final name = DateTime.now().timeZoneName;
      for (final l in tz.timeZoneDatabase.locations.values) {
        final z = l.timeZone(now);
        if (Duration(milliseconds: z.offset) == offset && (z.abbreviation == name || pick == null)) {
          pick = l;
          if (z.abbreviation == name) break;
        }
      }
    }
    return _local = pick ?? tz.UTC;
  }

  /// Ghi một sự kiện; [weeklyUntil] khác null thì ghi một dòng lặp hằng tuần (từ rrule), không phải nhiều dòng.
  Future<bool> addEvent(String calendarId, String title, DateTime start, DateTime end,
      {String? location, DateTime? weeklyUntil}) async {
    final loc = localLocation();
    final event = Event(
      calendarId,
      title: title,
      start: tz.TZDateTime.from(start, loc),
      end: tz.TZDateTime.from(end, loc),
      location: location,
      recurrenceRule:
          weeklyUntil == null ? null : RecurrenceRule(RecurrenceFrequency.Weekly, interval: 1, endDate: weeklyUntil),
    );
    final r = await _plugin.createOrUpdateEvent(event);
    return r?.isSuccess ?? false;
  }

  /// Ghi nhiều sự kiện MyFlow sang lịch [calendarId]. Trả về số dòng ghi được.
  Future<int> exportEvents(String calendarId, List<CalEvent> events) async {
    var n = 0;
    for (final e in events) {
      if (e.isPrivate) continue;
      final ok = await addEvent(calendarId, e.title, e.start, e.end,
          location: e.location, weeklyUntil: e.weekly ? (e.until ?? e.start.add(const Duration(days: 7 * 15))) : null);
      if (ok) n++;
    }
    return n;
  }

  /// Ghi vào lịch đầu tiên cho phép ghi (dùng khi chưa chọn lịch ghi).
  Future<bool> addToFirstWritable(String title, DateTime start, DateTime end, {String? location}) async {
    if (!await ensurePermission()) return false;
    for (final c in await writableCalendars()) {
      return addEvent(c.id!, title, start, end, location: location);
    }
    return false;
  }
}
